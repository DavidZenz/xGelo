#!/usr/bin/env Rscript
# Development and exact membership preparation only. Never joins fresh outcomes.
source("scripts/club_forward_experiment.R", local=TRUE)
revised_root <- "data/club/production_protocol/review/calibration-revised-2026-12-22"
revised_cache <- "data/club/local_raw/revised-2026-12-22"
revised_diagnostics <- "outputs/club_model/diagnostics/revised-2026-12-22"

revised_band <- function(p,away=1.75,home=2.25) {
  study_check(p)
  stopifnot(all(p>0),away>1,home>1)
  # Fixed boundaries on the raw home/away win probability ratio.
  1L + (p[,1]*away >= p[,3]) + (p[,1] >= home*p[,3])
}

revised_fit <- function(train,temperature,away=1.75,home=2.25,prior=.5,pool=.5,continuous=.05) {
  p <- as.matrix(train[c("p_home_raw","p_draw_raw","p_away_raw")])
  q <- study_temperature(p,temperature)
  cl <- c("home","draw","away")
  stopifnot(nrow(train)>=60L, !anyDuplicated(train$fixture_id),
    all(train$evidence_role=="inner_out_of_fold"), all(train$observed_class %in% cl),
    all(c(pool,prior,continuous)>=0),all(c(pool,prior,continuous)<=1))
  y <- outer(train$observed_class,cl,"==")*1
  stopifnot(all(colSums(y)>=10L))
  group <- revised_band(p,away,home)
  counts <- tabulate(group,nbins=3L)
  if (any(counts<10L)) stop("Insufficient independent support per odds band")
  rates <- rowsum((1-prior)*y+prior*q,group)/counts
  draw <- (1-pool)*rates[,2]+pool*mean(y[,2])
  rates[,c(1,3)] <- rates[,c(1,3)]*(1-draw)/(1-rates[,2])
  rates[,2] <- draw
  study_check(rates)
  if (any(diff(rates[,1]-rates[,3])<=0)) stop("Unordered strength bands")
  list(rates=rates,away=away,home=home,continuous=continuous,counts=counts,
       diagnostic_only=TRUE,promotion_eligible=FALSE)
}

revised_predict <- function(model,p) {
  group <- revised_band(p,model$away,model$home)
  answer <- (1-model$continuous)*model$rates[group,,drop=FALSE]+model$continuous*p
  dimnames(answer) <- list(rownames(p),forward_prob)
  study_check(answer)
  answer
}

# Reconstruct the second development window from the EARLIER approved
# training and selection IDs, with no reads of any 2026/27 assessment labels.
revised_prior <- function() {
  forward_require_review()
  registry <- forward_read(file.path(forward_root,"fold_registry.csv"))
  ids <- forward_read(file.path(forward_root,"role_inventory.csv.gz"))
  f <- registry[registry$fold_id=="forward__rolling_origin_league_season__austria__2026-27",]
  stopifnot(nrow(f)==1L)
  snapshot <- phase19_load_club_training_snapshot()
  current <- phase19_load_current_ucl_club_snapshot()
  protocol <- phase19_load_club_evaluation_protocol()
  stopifnot(snapshot$status=="ready",current$status=="ready",protocol$status=="ready")
  role <- function(key) phase19_production_rows(snapshot,
    strsplit(ids$fixture_ids[ids$fold_id==f$fold_id & ids$role==key],"|",fixed=TRUE)[[1]])
  roles <- list(fit=role("fit"),temperature=role("temperature"),selection=role("selection"))
  inner <- forward_inner_fold(list(fold=f,roles=roles),snapshot,protocol)
  stopifnot(!anyDuplicated(unlist(lapply(roles,`[[`,"match_id"))),
    max(roles$selection$evidence_available_at_utc)<f$assessment_start_utc,
    max(roles$selection$completion_not_before_utc)<f$assessment_start_utc,
    max(roles$selection$event_date)<"2026-07-01")
  tuning <- phase19_production_tune(roles$fit,protocol)
  targets <- rbind(roles$temperature,roles$selection)
  cutoff <- f$training_cutoff_exclusive
  rating <- phase19_production_rating(roles$fit,tuning$parameters,cutoff,targets)
  difference <- rating$forward_difference
  rating$forward_difference <- numeric()
  reference <- forward_read("outputs/club_model/diagnostics/forward-2026-12-22/selection.csv")
  one <- function(id,which_model) {
    reg <- protocol$candidate_registry[protocol$candidate_registry$model_id==id,,drop=FALSE]
    ref <- reference[reference$fold_id==f$fold_id & reference$model==which_model,]
    fit <- phase19_production_fit(roles$fit,rating,tuning$parameters,reg,snapshot,current,protocol,cutoff,"")
    stopifnot(nrow(ref)==1L,identical(fit$fit_sha256,ref$fit_sha256))
    raw <- phase19_production_prediction(fit,targets,difference,cutoff)
    take <- seq_len(nrow(roles$temperature))
    src <- phase19_production_temperature_source(raw[take,],roles$temperature,inner,id)
    cal <- phase19_fit_club_calibrator(src,inner,reg,protocol)
    phase19_validate_club_calibrator(cal,require_fitted=TRUE)
    stopifnot(identical(cal$calibrator_sha256,ref$calibrator_sha256))
    list(train=src,raw=as.matrix(raw[-take,forward_prob]),temperature=cal$temperature)
  }
  elo <- one("club_elo_nb","candidate")
  venue <- one("club_venue_nb","incumbent")
  c(elo,list(test=roles$selection,venue=venue$raw,venue_temperature=venue$temperature))
}

revised_development <- function() {
  forward_require_review()
  d <- study_inputs()
  ref <- Filter(function(f) f$fold$fold_family=="rolling_origin_league_season" &&
    f$fold$assessment_season_id=="2025-26",d$folds)[[1]]
  priors <- list(early=study_prior(d,ref),late=revised_prior())
  stopifnot(!length(intersect(priors$early$test$match_id,priors$late$test$match_id)))
  revised_compare(priors)
}

revised_compare <- function(priors) {
  grid <- expand.grid(away=c(1.5,1.75,2),home=c(1.75,2,2.25,2.5),continuous=c(.05,.1,.2),
                      prior=c(0,.5,1),pool=c(.5,1))
  details <- list()
  search <- do.call(rbind,lapply(names(priors),function(key) {
    p <- priors[[key]]
    test <- p$test
    stopifnot(max(test$event_date)<"2026-07-01",max(test$evidence_available_at_utc)<"2026-07-31T00:00:00Z",
              !anyDuplicated(test$match_id),
              !length(intersect(test$match_id,p$train$fixture_id)))
    classes <- phase19_production_class(test)
    by_league <- split(seq_len(nrow(test)),test$competition_id)
    metrics <- function(probs) {
      df <- as.data.frame(probs)
      scores <- phase19_production_scores(df,classes)
      c(rps=mean(vapply(by_league,function(i)mean(scores$rps[i]),numeric(1))),
        ece=mean(vapply(by_league,function(i)phase19_production_calibration_error(df[i,],classes[i]),numeric(1))),
        pooled_rps=mean(scores$rps),brier=mean(scores$brier),loss=mean(scores$log_loss),
        pooled_ece=phase19_production_calibration_error(df,classes))
    }
    venue <- metrics(study_temperature(p$venue,p$venue_temperature))
    raw <- metrics(p$raw)
    compare <- function(probs) {
      m <- metrics(probs)
      unname(c(m[1]-venue[1],m[2]-venue[2],m[3]-raw[3],m[4]/raw[4]-1,m[5]/raw[5]-1,m[6]-raw[6]))
    }
    scored <- t(vapply(seq_len(nrow(grid)),function(i) {
      fit <- do.call(revised_fit,c(list(train=p$train,temperature=p$temperature),as.list(grid[i,])))
      compare(revised_predict(fit,p$raw))
    },numeric(6)))
    old <- study_fit_bands(p$train,p$temperature)
    comparisons <- rbind(temperature=compare(study_temperature(p$raw,p$temperature)),
      previous=compare(study_predict_bands(old,p$raw)),
      revised=compare(revised_predict(revised_fit(p$train,p$temperature),p$raw)))
    fields <- c("rps_gap","calibration_gap","prior_rps_delta","prior_brier_change",
                "prior_log_loss_change","prior_calibration_delta")
    colnames(scored) <- colnames(comparisons) <- fields
    details[[key]] <<- data.frame(window=key,method=rownames(comparisons),fit_rows=nrow(p$train),
      selection_rows=nrow(test),first=min(test$event_date),last=max(test$event_date),comparisons)
    data.frame(window=key,id=seq_len(nrow(grid)),grid,scored)
  }))
  search$prior_ok <- with(search,is.finite(rps_gap) & prior_rps_delta<=.015 &
    prior_brier_change<=.01 & prior_log_loss_change<=.01 & prior_calibration_delta<=.01)
  eligible <- split(search,search$id)
  eligible <- Filter(function(x) nrow(x)==2 && all(x$prior_ok),eligible)
  worst <- vapply(eligible,function(x)max(x$calibration_gap),numeric(1))
  selected <- eligible[[which.min(worst)]]
  stopifnot(all(selected$away==1.75 & selected$home==2.25 & selected$continuous==.05 &
                  selected$prior==.5 & selected$pool==.5))
  if(file.exists(file.path(revised_root,"review_manifest.csv"))) stop("Sealed development outputs")
  dir.create(revised_diagnostics,showWarnings=FALSE,recursive=TRUE)
  write.csv(search,file.path(revised_diagnostics,"search.csv"),row.names=FALSE)
  write.csv(do.call(rbind,details),file.path(revised_diagnostics,"development.csv"),row.names=FALSE)
  print(selected)
  message(length(eligible)," settings passed both prior performance screens")
}

revised_inventory <- function() {
  forward_require_review()
  read <- function(name) forward_read(file.path(revised_root,name))
  index <- read("assessment_index.csv")
  teams <- read("identities.csv")
  old <- forward_read(file.path(forward_parent,"forward_fixtures.csv"))
  historical <- forward_read(forward_history())
  key <- function(home,away) paste(home,away,sep="/")
  pairs <- key(index$home_club_id,index$away_club_id)
  stopifnot(nrow(index)==340L,nrow(teams)==72L,!anyDuplicated(index$match_id),
    !anyDuplicated(teams$proposed_club_id),!anyDuplicated(pairs),
    !length(intersect(pairs,key(old$home_id,old$away_id))),
    min(index$event_date)>max(historical$event_date),min(index$event_date)>="2026-07-31",
    setequal(c(index$home_club_id,index$away_club_id),teams$proposed_club_id),
    all(index$home_club_id!=index$away_club_id),all(index$event_date<="2026-12-20"),
    !any(grepl("goal|score|outcome",names(index))))
  cz <- phase18_read_openfootball_source(file.path(revised_cache,"2026-27_cz1.txt"),
    list(competition_id="czech-republic",season_id="2026-27"),strict=TRUE)
  games <- phase18_select_openfootball_history(cz,"czech-republic")$rows
  full <- rbind(read("excluded_early.csv"),index[index$competition_id=="czech-republic",])
  lookup <- function(x) teams$proposed_club_id[match(x,teams$source_name)]
  stopifnot(nrow(games)==71L,identical(games$source_match_id,full$source_match_id),
    identical(games$event_date,full$event_date),all(lookup(games$home_name)==full$home_club_id),
    all(lookup(games$away_name)==full$away_club_id))
  folds <- list()
  for(comp in sort(unique(index$competition_id),method="radix")) {
    assessment <- index[index$competition_id==comp,]
    # The reviewed convention is midnight UTC even for timed matches.
    dated <- assessment
    dated$kickoff_utc <- ""
    dated$kickoff_precision <- "date"
    for (held in c(FALSE,TRUE)) {
      x <- forward_roles(historical,dated,held)
      x$roles$assessment <- assessment[order(assessment$match_id,method="radix"),]
      x$fold$fold_id <- sub("^forward__","revised__",x$fold$fold_id)
      folds[[x$fold$fold_id]] <- x
    }
  }
  folds
}

revised_prepare <- function() {
  if(file.exists(file.path(revised_root,"review_manifest.csv"))) stop("Sealed inventory")
  folds <- revised_inventory()
  registry <- do.call(rbind,lapply(folds,`[[`,"fold"))
  inventory <- do.call(rbind,lapply(folds,function(x)
    do.call(rbind,lapply(names(x$roles),function(role) {
      rows <- x$roles[[role]]
      data.frame(fold_id=x$fold$fold_id,role=role,fixture_count=nrow(rows),
        first_match=min(rows$event_date),last_match=max(rows$event_date),
        latest_evidence=max(rows$evidence_available_at_utc),
        fixture_ids=paste(rows$match_id,collapse="|"))
    }))))
  stopifnot(nrow(registry)==8L,nrow(inventory)==32L,sum(registry$assessment)==680L)
  write.csv(registry,file.path(revised_root,"fold_registry.csv"),row.names=FALSE)
  con <- gzfile(file.path(revised_root,"role_inventory.csv.gz"),"wt")
  tryCatch(write.csv(inventory,con,row.names=FALSE),finally=close(con))
}

if(sys.nframe()==0L) {
  set.seed(19)
  args <- commandArgs(trailingOnly=TRUE)
  if(identical(args,"--develop")) revised_development()
  else if(identical(args,"--prepare")) revised_prepare()
  else stop("Choose --develop or --prepare")
}
