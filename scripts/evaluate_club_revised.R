#!/usr/bin/env Rscript
# Private evaluation only. No installation, selector or dashboard writes.
source("scripts/fit_club_revised.R",local=TRUE)
revised_sources <- function() {
  pins <- revised_read("sources.csv")
  paths <- file.path(revised_cache,c("2026-27_cz1.txt","pl.json","bl1.json","ere.json"))
  licenses <- file.path(revised_cache,ifelse(pins$licence=="CC0-1.0","LICENSE.md","licence.html"))
  stopifnot(identical(pins$competition,c("czech-republic","england","germany","netherlands")),
    all(vapply(paths,club_review_sha,"")==pins$source_sha256),
    all(vapply(licenses,club_review_sha,"")==pins$licence_sha256))
  setNames(paths,pins$competition)
}

revised_labels <- function(index) {
  paths <- revised_sources()
  labels <- do.call(rbind,lapply(names(paths),function(comp) {
    path <- paths[[comp]]
    rows <- index[index$competition_id==comp,]
    if(comp=="czech-republic") {
      raw <- phase18_read_openfootball_source(path,list(competition_id=comp,season_id="2026-27"),strict=TRUE)
      games <- phase18_select_openfootball_history(raw,comp)$rows
      games <- games[match(rows$source_match_id,games$source_match_id),]
      stopifnot(identical(games$source_match_id,rows$source_match_id),
                identical(games$event_date,rows$event_date))
      goals <- vapply(seq_len(nrow(games)),function(i) {
        s <- phase18_history_parse_score(games$score_text[i],games$score_semantics[i])
        stopifnot(s$valid,s$completion_method=="regulation")
        as.integer(s$regulation)
      },integer(2))
    } else {
      games <- jsonlite::read_json(path)
      ids <- vapply(games,function(g)as.character(g$matchID),"")
      stopifnot(!anyDuplicated(ids))
      goals <- vapply(seq_len(nrow(rows)),function(i) {
        g <- games[[match(rows$source_match_id[i],ids)]]
        final <- Filter(function(s)identical(s$resultTypeKind,"After90Minutes"),g$matchResults)
        stopifnot(isTRUE(g$matchIsFinished),identical(g$matchDateTimeUTC,rows$kickoff_utc[i]),
                  length(final)==1L)
        c(final[[1]]$pointsTeam1,final[[1]]$pointsTeam2)
      },integer(2))
    }
    data.frame(match_id=rows$match_id,regulation_home_goals=goals[1,],regulation_away_goals=goals[2,])
  }))
  stopifnot(nrow(labels)==340L,!anyDuplicated(labels$match_id),!anyNA(labels),
            setequal(labels$match_id,index$match_id),all(labels[,-1]>=0))
  labels
}

revised_integrity <- function(first,second,audit,parents) {
  protocol <- parents$protocol
  models <- do.call(rbind,lapply(first,function(x) rbind(x$candidate$checks,x$incumbent$checks)))
  stopifnot(nrow(models)==16L,!anyNA(models))
  paths <- revised_sources()
  checks <- c(apply(models,2,all),
    current_ucl_club_coverage=audit$current_club_count==36L && audit$missing_current_club_count==0L,
    common_rating_component_coverage=isTRUE(audit$coverage_passed),
    byte_reproducibility=identical(serialize(first,NULL),serialize(second,NULL)),
    seed_integrity=identical(phase19_seed_registry_sha256(protocol$seed_registry),protocol$seed_registry_sha256),
    source_integrity=length(paths)==4L && parents$snapshot$status=="ready",
    license_integrity=length(paths)==4L,
    checksum_integrity=identical(revised_authority()$inventory,club_review_sha(file.path(revised_root,"review_manifest.csv"))) && identical(phase19_production_hash(first),phase19_production_hash(second)),
    domain_integrity=parents$snapshot$model_domain=="club" && parents$current$model_domain=="club" &&
      protocol$forecast_domain=="club")
  checks["feature_integrity"] <- checks["feature_integrity"] &&
    identical(phase19_feature_contract_sha256(protocol$feature_contract),protocol$feature_contract_sha256)
  stopifnot(all(checks))
  lapply(as.list(checks),as.numeric)
}


revised_score_run <- function(run,labels,index,integrity,protocol) {
  summaries <- do.call(rbind,lapply(run,function(x) {
    ids <- sort(index$match_id[index$competition_id==x$fold$assessment_competition_id],method="radix")
    forward_score(x,ids,labels)
  }))
  seed <- phase19_club_evaluation_seed(protocol,"club_paired_bootstrap_v1")$seed[[1L]]
  bootstrap <- phase19_club_evaluation_bootstrap(summaries$rps_delta,seed,10000L)
  metrics <- phase19_club_evaluation_metrics_from_summaries(summaries,bootstrap)
  # All integrity checks abort above on failure, before calculating any gate.
  # These are experimental gate results only. The release installer is never called.
  stopifnot(setequal(names(metrics)[is.na(metrics)],names(integrity)))
  metrics[names(integrity)] <- integrity
  gates <- phase19_apply_club_promotion_gates(metrics,protocol,"production")
  stopifnot(nrow(gates)==24L,all(gates$required))
  list(summaries=summaries,bootstrap=bootstrap,gates=gates)
}

revised_evaluate <- function(parents,cache=revised_checkpoint) {
  stopifnot(identical(parents,readRDS(file.path(cache,"parents.rds"))))
  snapshot <- parents$snapshot
  current <- parents$current
  protocol <- parents$protocol
  roles <- revised_roles()
  code <- function() c(revised_authority(),list(
    scorer=club_review_sha("scripts/evaluate_club_revised.R"),
    verifier=club_review_sha("scripts/verify_club_revised_results.py")))
  locked <- code()
  read_run <- function(tag) {
      paths <- file.path(cache,sprintf("%s%02d.rds",tag,seq_along(roles)))
      values <- lapply(paths,readRDS)
      names(values) <- vapply(values,function(x)x$fold$fold_id,"")
      stopifnot(identical(names(values),names(roles)))
      for(i in seq_along(values)){
         r <- values[[i]]
         stopifnot(identical(r$fold,roles[[i]]$fold),
           all(c(r$tuning$fit_ids,r$tuning$selection_ids)%in%roles[[i]]$roles$fit$match_id),
           !length(intersect(r$tuning$fit_ids,r$tuning$selection_ids)),
           nrow(r$tuning$table)==27)
         m <- r$candidate
         raw <- as.matrix(m$raw_predictions[forward_prob])
         expected <- if(m$choice$primary_probability_view=="calibrated_1x2")
           revised_predict(m$bands,raw) else raw
         stopifnot(identical(as.matrix(m$predictions[forward_prob]),expected),
                   identical(m$predictions$fixture_id,m$raw_predictions$fixture_id))
         for (a in r[c("candidate","incumbent")]) {
           stopifnot(identical(a$choice$selection_fixture_ids,roles[[i]]$roles$selection$match_id),
                     identical(a$predictions$fixture_id,roles[[i]]$roles$assessment$match_id),
                     identical(a$choice$primary_probability_view=="calibrated_1x2",all(a$choice$gates$passed)))
         }
      }
      values
  }
  first <- read_run("A")
  second <- read_run("B")
  frozen <- readRDS(file.path(cache,"frozen.rds"))
  stopifnot(all(vapply(parents,function(p) identical(p$status,"ready") &&
    identical(p$authority_mode,"production") && identical(p$fixture_authority,FALSE),logical(1))),
    snapshot$model_domain=="club",current$model_domain=="club",protocol$forecast_domain=="club")
  phase19_validate_feature_contract(protocol$feature_contract)
  phase19_validate_seed_registry(protocol$seed_registry)
  audit <- phase19_club_rating_component_audit(snapshot,current,snapshot$matches)
  stopifnot(audit$current_club_count==36L,audit$missing_current_club_count==0L,audit$coverage_passed)
  hashes <- function(x) vapply(x,phase19_production_hash,"",tag="revised-execution")
  file_hash <- function(tag) vapply(seq_along(roles),function(i)
    club_review_sha(file.path(cache,sprintf("%s%02d.rds",tag,i))),"")
  replay <- data.frame(fold_id=names(roles),execution_sha256=hashes(first),
    run_a_rds_sha256=file_hash("A"),run_b_rds_sha256=file_hash("B"))
  stopifnot(length(first)==8L,identical(first,second),identical(frozen,revised_authority()),
    identical(hashes(first),hashes(second)),all(replay$run_a_rds_sha256==replay$run_b_rds_sha256))
  integrity <- revised_integrity(first,second,audit,parents)
  # Only after all fitted artifacts agree may observed scores enter either run.
  index <- revised_read("assessment_index.csv")
  results <- lapply(list(first,second),function(run)
    revised_score_run(run,revised_labels(index),index,integrity,protocol))
  stopifnot(identical(results[[1]],results[[2]]),identical(locked,code()))
  root <- revised_diagnostics
  summaries <- results[[1]]$summaries
  bootstrap <- results[[1]]$bootstrap
  gates <- results[[1]]$gates
  seed <- bootstrap$seed[[1]]
  write.csv(replay,file.path(root,"reproducibility.csv"),row.names=FALSE)
  write.csv(summaries,file.path(root,"fold_metrics.csv"),row.names=FALSE)
  write.csv(gates,file.path(root,"experimental_gates.csv"),row.names=FALSE)
  jsonlite::write_json(list(scope="experiment_only",release_authorized=FALSE,code=locked,
    training=snapshot$snapshot_sha256,current=current$snapshot_sha256,protocol=protocol$protocol_sha256,
    fold_hashes=as.list(hashes(first)),runs=2,bootstrap_seed=seed,failed=gates$gate_id[!gates$passed]),
    file.path(root,"audit.json"),auto_unbox=TRUE,pretty=TRUE)
  print(gates[,c("gate_id","value","threshold","passed")])

  write.csv(bootstrap,file.path(root,"bootstrap.csv"),row.names=FALSE)
  write.csv(do.call(rbind,lapply(first,function(x) do.call(rbind,lapply(c("candidate","incumbent"),function(k){
    a <- x[[k]]
    data.frame(fold_id=x$fold$fold_id,model=k,view=a$choice$primary_probability_view,
      fit_sha256=a$fit_sha256,temperature=a$temperature,calibrator_sha256=a$calibrator_sha256,
      failed_prior_checks=paste(a$choice$gates$gate_id[!a$choice$gates$passed],collapse="|"))
  })))),file.path(root,"selection.csv"),row.names=FALSE)

  predictions <- do.call(rbind,lapply(first,function(x) do.call(rbind,lapply(c("candidate","incumbent"),function(k) {
     p <- x[[k]]$predictions
     data.frame(fold_id=x$fold$fold_id,model=k,fixture_id=p$fixture_id,
                lapply(p[forward_prob],function(z)sprintf("%.17g",z)))
  }))))
  stopifnot(nrow(predictions)==1360L,!anyDuplicated(predictions[c("fold_id","model","fixture_id")]))
  write.csv(predictions,file.path(root,"assessment_probabilities.csv"),row.names=FALSE)
  stopifnot(system2("python3",c("-B","scripts/verify_club_revised_results.py"))==0L)
  invisible(results)
}

if(sys.nframe()==0L) {
  set.seed(19)
  revised_evaluate(revised_parents())
}
