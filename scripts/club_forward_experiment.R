#!/usr/bin/env Rscript
# Private experiment only. Never installs a model or writes dashboard inputs.
source("scripts/prepare_club_forward_folds.R",local=TRUE)
source("scripts/club_calibration_study.R",local=TRUE)

forward_digest <- "8d51167a698caab6e8eece18729b7549778ffb6dd7e8a74aa9f0b7f33d585cfc"
forward_prob <- c("p_home","p_draw","p_away")

forward_verify <- function() {
  path <- file.path(forward_root,"review_manifest.csv")
  stopifnot(identical(club_review_sha(path), forward_digest))
  files <- forward_read(path)
  stopifnot(nrow(files)==9,all(file.size(files$artifact_path)==as.numeric(files$bytes)),
            all(vapply(files$artifact_path,club_review_sha,"")==files$sha256))
  forward_verify_parent()
  invisible(TRUE)
}

forward_require_review <- function() {
  forward_verify()
  receipt <- file.path(forward_root,"owner_review.json")
  if (!file.exists(receipt)) stop("Exact forward folds await separate owner review")
  review <- jsonlite::read_json(receipt)
  stopifnot(identical(review$schema_version,"club-forward-fold-review-v1"),
            identical(review$decision,"approved"),
            identical(review$approval_basis,"explicit_owner_decision"),
            is.character(review$reviewer),length(review$reviewer)==1L,nzchar(review$reviewer),
            length(review$reviewed_at_utc)==1L,
            is.finite(phase19_fold_parse_utc(review$reviewed_at_utc,"review")),
            identical(review$review_manifest_sha256,forward_digest))
}

forward_replay <- function() {
  forward_verify()
  stopifnot(system2("python3","scripts/verify_club_forward_folds.py")==0L)
  folds <- forward_inventory_exact()
  temp <- tempfile()
  forward_write(folds,temp)
  for (name in c("fold_registry.csv","assessment_index.csv","role_inventory.csv.gz"))
    stopifnot(identical(forward_read(file.path(temp,name)),forward_read(file.path(forward_root,name))))
  folds
}

# Adapt only the accepted historical roles to the canonical temperature fit.
# The separate assessment inventory is never presented as accepted training data.
forward_inner_fold <- function(x,snapshot,protocol) {
  f <- x$fold
  held <- f$held_out_competition_id
  parent <- phase19_fold_policy_parents(protocol)
  row <- data.frame(schema_version="phase19-club-fold-v1",
    hash_encoding_version=phase18_canonical_encoding_v2(),forecast_domain="club",
    authority_mode=protocol$authority_mode,fixture_authority=protocol$fixture_authority,
    fold_id=f$fold_id,fold_family=f$fold_family,assessment_competition_id=f$assessment_competition_id,
    assessment_season_id="2026-27",assessment_start_utc=f$selection_start,
    assessment_end_utc=max(phase19_fold_boundary_utc(x$roles$selection)),
    training_cutoff_exclusive=f$training_cutoff_exclusive,calibration_cutoff_exclusive=f$selection_start,
    held_out_competition_id=held,fit_excluded_competition_id=held,tuning_excluded_competition_id=held,
    calibration_excluded_competition_id=held,eligibility_status="eligible",support_reason_code="",
    accepted_generation_id=snapshot$accepted_generation_id,corpus_manifest_sha256=snapshot$corpus_manifest_sha256,
    snapshot_sha256=snapshot$snapshot_sha256,protocol_sha256=parent$protocol_sha256,
    policy_review_sha256=parent$policy_review_sha256,
    calibration_recipe_sha256=phase19_expected_calibration_recipe()$recipe_sha256,row_sha256="")
  mapping <- c(training="fit",calibration="temperature",declared="selection")
  for (role in names(mapping)) {
    ids <- x$roles[[mapping[[role]]]]$match_id
    row[[paste0(role,"_fixture_ids")]] <- phase19_fold_id_text(ids,role)
    row[[paste0(role,"_fixture_count")]] <- length(ids)
    row[[paste0(role,"_fixture_sha256")]] <- phase19_fold_id_sha256(ids,role)
  }
  row <- row[phase19_fold_registry_schema()]
  row$row_sha256 <- phase19_fold_row_sha256(row)
  phase19_validate_fold_role_evidence(x$roles$fit,row,"fit")
  phase19_validate_fold_role_evidence(x$roles$temperature,row,"calibration")
  row
}

forward_transform <- function(raw,calibrator,bands) {
  if (is.null(bands)) return(phase19_production_transform(raw,calibrator))
  stopifnot(identical(bands$temperature,calibrator$temperature),
            identical(bands$continuous,.1),length(bands$cuts)==2L)
  raw[forward_prob] <- as.data.frame(study_predict_bands(bands,as.matrix(raw[forward_prob])))
  raw
}

forward_select <- function(raw,calibrator,bands,rows,protocol,cutoff) {
  stopifnot(identical(raw$fixture_id,rows$match_id),!anyDuplicated(rows$match_id),
            all(phase19_fold_boundary_utc(rows)<cutoff),all(rows$completion_not_before_utc<cutoff),
            all(rows$evidence_available_at_utc<cutoff),
            all(vapply(raw$distribution_sha256,phase19_is_sha256,logical(1))),
            length(raw$distribution_sha256)==nrow(rows))
  study_check(as.matrix(raw[forward_prob]))
  if (is.null(bands)) return(phase19_production_select_view(raw,calibrator,rows,protocol))
  transformed <- forward_transform(raw,calibrator,bands)
  stopifnot(identical(raw[setdiff(names(raw),forward_prob)],transformed[setdiff(names(raw),forward_prob)]))
  classes <- phase19_production_class(rows)
  a <- phase19_production_scores(raw,classes)
  b <- phase19_production_scores(transformed,classes)
  relative <- function(x,y) if(mean(y)>0) mean(x)/mean(y)-1 else if(mean(x)==0) 0 else Inf
  metrics <- list(rps_delta=mean(b$rps)-mean(a$rps),
    brier_relative_regression=relative(b$brier,a$brier),
    log_loss_relative_regression=relative(b$log_loss,a$log_loss),
    calibration_delta=phase19_production_calibration_error(transformed,classes)-
      phase19_production_calibration_error(raw,classes),
    declared_fixture_coverage=1,probability_integrity=TRUE,distribution_integrity=TRUE,cutoff_integrity=TRUE)
  gate <- phase19_club_calibration_gate_decision(metrics,protocol)
  list(primary_probability_view=gate$primary_probability_view,metrics=metrics,gates=gate$gates,
       selection_fixture_ids=rows$match_id,latest_selection_evidence=max(rows$evidence_available_at_utc),
       selection_sha256=phase19_production_hash(list(raw,classes,bands,gate),"forward-selection"))
}

forward_predict <- function(x,snapshot,current,protocol) {
  forward_require_review()
  f <- x$fold
  roles <- x$roles
  for (role in c("fit","temperature","selection"))
    roles[[role]] <- phase19_production_rows(snapshot,roles[[role]]$match_id)
  x$roles <- roles
  inner <- forward_inner_fold(x,snapshot,protocol)
  held <- f$held_out_competition_id
  stopifnot(!held %in% roles$selection$competition_id,
    min(phase19_fold_boundary_utc(roles$selection))==f$selection_start,
    !any(c("regulation_home_goals","regulation_away_goals","score_text") %in% names(roles$assessment)))
  tuning <- phase19_production_tune(roles$fit,protocol)
  keys <- c("match_id","event_date","kickoff_precision","kickoff_utc","home_club_id","away_club_id")
  targets <- rbind(roles$temperature[keys],roles$selection[keys],roles$assessment[keys])
  cutoff <- f$training_cutoff_exclusive
  rating <- phase19_production_rating(roles$fit,tuning$parameters,cutoff,targets)
  difference <- rating$forward_difference
  rating$forward_difference <- numeric()
  one <- function(id) {
    candidate <- protocol$candidate_registry[protocol$candidate_registry$model_id==id,,drop=FALSE]
    fit <- phase19_production_fit(roles$fit,rating,tuning$parameters,candidate,snapshot,current,protocol,cutoff,held)
    stopifnot(identical(fit$training_fixture_sha256,inner$training_fixture_sha256),
              identical(fit$excluded_competition_id,held),
              identical(fit$active_features,phase19_club_goal_active_features(id)),
              fit$converged,fit$max_evidence_available_at_utc<cutoff,fit$max_completion_not_before_utc<cutoff,
              fit$support_min==0,fit$support_max==40,fit$theta>0,
              identical(fit$tail_policy,"truncate_0_40_then_joint_renormalize_once"))
    pred <- phase19_production_prediction(fit,targets,difference,cutoff)
    stopifnot(all(is.finite(pred$expected_home_goals) & pred$expected_home_goals>0),
              all(is.finite(pred$expected_away_goals) & pred$expected_away_goals>0),
              identical(pred$fixture_id,targets$match_id),!anyDuplicated(pred$fixture_id),
              all(vapply(pred$distribution_sha256,phase19_is_sha256,logical(1))))
    study_check(as.matrix(pred[forward_prob]))
    subset_role <- function(role) pred[match(roles[[role]]$match_id,pred$fixture_id),,drop=FALSE]
    src <- phase19_production_temperature_source(subset_role("temperature"),roles$temperature,inner,id)
    cal <- phase19_fit_club_calibrator(src,inner,candidate,protocol)
    phase19_validate_club_calibrator_source(cal,src,inner,candidate,protocol,require_production=TRUE)
    bands <- if (id=="club_elo_nb") study_fit_bands(src,cal$temperature,breaks=c(.2,.7),continuous=.1)
    choice <- forward_select(subset_role("selection"),cal,bands,roles$selection,protocol,f$assessment_start_utc)
    raw <- subset_role("assessment")
    chosen <- if (choice$primary_probability_view=="calibrated_1x2") forward_transform(raw,cal,bands) else raw
    study_check(as.matrix(chosen[forward_prob]))
    stopifnot(identical(chosen$fixture_id,roles$assessment$match_id),
              identical(chosen$distribution_sha256,raw$distribution_sha256))
    checks <- c(
      probability_integrity=all(abs(rowSums(chosen[forward_prob])-1)<1e-10),
      distribution_integrity=forward_grid_check(raw,fit$theta),
      identity_integrity=identical(chosen$fixture_id,roles$assessment$match_id) &&
        identical(fit$training_fixture_sha256,inner$training_fixture_sha256),
      cutoff_integrity=fit$max_evidence_available_at_utc<cutoff &&
        fit$max_completion_not_before_utc<cutoff &&
        cal$max_evidence_available_at_utc<inner$calibration_cutoff_exclusive &&
        choice$latest_selection_evidence<f$assessment_start_utc &&
        !length(intersect(choice$selection_fixture_ids,chosen$fixture_id)),
      feature_integrity=identical(fit$active_features,phase19_club_goal_active_features(id)),
      model_card_integrity=isTRUE(fit$converged) && identical(fit$model_id,id))
    stopifnot(all(checks))
    list(fit_sha256=fit$fit_sha256,temperature=cal$temperature,calibrator_sha256=cal$calibrator_sha256,
         checks=checks,bands=bands,choice=choice,raw_predictions=raw,predictions=chosen)
  }
  list(fold=f,inner_sha256=inner$row_sha256,tuning=tuning,candidate=one("club_elo_nb"),
       incumbent=one("club_venue_nb"))
}

# Independently reconstruct each full score grid from the frozen NB means.
forward_grid_check <- function(raw,theta) {
  for (i in seq_len(nrow(raw))) {
    grid <- outer(dnbinom(0:40,size=theta,mu=raw$expected_home_goals[i]),
                  dnbinom(0:40,size=theta,mu=raw$expected_away_goals[i]))
    stopifnot(is.finite(sum(grid)),sum(grid)>0,all(grid>=0))
    grid <- grid/sum(grid)
    probabilities <- c(sum(grid[lower.tri(grid)]),sum(diag(grid)),sum(grid[upper.tri(grid)]))
    stopifnot(max(abs(probabilities-as.numeric(raw[i,forward_prob])))<1e-10)
  }
  invisible(TRUE)
}

forward_labels <- function() {
  forward_require_review()
  pins <- forward_read(file.path(forward_parent,"forward_sources.csv"))
  pins <- pins[pins$status=="pending",]
  labels <- do.call(rbind,lapply(seq_len(nrow(pins)),function(i) {
    pin <- pins[i,]
    path <- file.path(forward_cache,paste0(pin$sha256,".txt"))
    stopifnot(identical(club_review_sha(path),pin$sha256))
    raw <- phase18_read_openfootball_source(path,
      list(competition_id=pin$competition,season_id="2026-27"),strict=TRUE)
    selected <- phase18_select_openfootball_history(raw,pin$competition)
    stopifnot(identical(selected$selected_rows_sha256,pin$selected_sha256))
    rows <- selected$rows
    values <- vapply(seq_len(nrow(rows)),function(j) {
      score <- phase18_history_parse_score(rows$score_text[j],rows$score_semantics[j])
      stopifnot(score$valid,score$completion_method=="regulation")
      as.integer(score$regulation)
    },integer(2))
    data.frame(match_id=paste("forward",pin$competition,rows$source_match_id,sep="_"),
               regulation_home_goals=values[1,],regulation_away_goals=values[2,])
  }))
  stopifnot(nrow(labels)==498,!anyDuplicated(labels$match_id),!anyNA(labels),
            setequal(labels$match_id,forward_read(file.path(forward_root,"assessment_index.csv"))$match_id))
  labels
}

forward_score <- function(result,ids,labels) {
  rows <- labels[match(ids,labels$match_id),]
  stopifnot(identical(rows$match_id,ids),!anyDuplicated(ids))
  classes <- phase19_production_class(rows)
  for (name in c("candidate","incumbent")) {
    p <- result[[name]]$predictions
    stopifnot(identical(p$fixture_id,ids))
    scores <- phase19_production_scores(p,classes)
    stopifnot(isTRUE(all.equal(scores,club_diag_scores(p,classes),tolerance=1e-12)),
              abs(phase19_production_calibration_error(p,classes)-club_diag_ece(p,classes))<1e-12)
    result[[name]]$scores <- scores
  }
  f <- result$fold
  f$assessment_season_id <- "2026-27"
  summary <- phase19_production_summary(f,list(assessment=rows),result)
  summary$elo_view <- result$candidate$choice$primary_probability_view
  summary$venue_view <- result$incumbent$choice$primary_probability_view
  summary
}

forward_execute <- function(snapshot,current,protocol) {
  forward_require_review()
  folds <- forward_replay()
  # Each child process receives only the accepted history and fixture metadata.
  predictions <- lapply(folds,function(x) {
    message("Fitting ",x$fold$fold_id)
    forward_predict(x,snapshot,current,protocol)
  })
  forward_verify()
  predictions
}

forward_integrity <- function(first,second,audit,parents) {
  protocol <- parents$protocol
  models <- do.call(rbind,lapply(first,function(x) rbind(x$candidate$checks,x$incumbent$checks)))
  stopifnot(nrow(models)==40L,!anyNA(models))
  pins <- forward_read(file.path(forward_parent,"forward_sources.csv"))
  pins <- pins[pins$status=="pending",]
  cached <- function(ids,suffix) {
    paths <- file.path(forward_cache,paste0(ids,suffix))
    length(ids)==10L && all(vapply(paths,club_review_sha,"")==ids)
  }
  checks <- c(apply(models,2,all),
    current_ucl_club_coverage=audit$current_club_count==36L && audit$missing_current_club_count==0L,
    common_rating_component_coverage=isTRUE(audit$coverage_passed),
    byte_reproducibility=identical(serialize(first,NULL),serialize(second,NULL)),
    seed_integrity=identical(phase19_seed_registry_sha256(protocol$seed_registry),protocol$seed_registry_sha256),
    source_integrity=cached(pins$sha256,".txt") && parents$snapshot$status=="ready",
    license_integrity=cached(pins$license_sha256,".md"),
    checksum_integrity=forward_verify() && identical(phase19_production_hash(first),phase19_production_hash(second)),
    domain_integrity=parents$snapshot$model_domain=="club" && parents$current$model_domain=="club" &&
      protocol$forecast_domain=="club")
  checks["feature_integrity"] <- checks["feature_integrity"] &&
    identical(phase19_feature_contract_sha256(protocol$feature_contract),protocol$feature_contract_sha256)
  stopifnot(all(checks))
  lapply(as.list(checks),as.numeric)
}

forward_evaluate <- function() {
  forward_require_review()
  snapshot <- phase19_load_club_training_snapshot()
  current <- phase19_load_current_ucl_club_snapshot()
  protocol <- phase19_load_club_evaluation_protocol()
  parents <- list(snapshot=snapshot,current=current,protocol=protocol)
  stopifnot(all(vapply(parents,function(p) identical(p$status,"ready") &&
    identical(p$authority_mode,"production") && identical(p$fixture_authority,FALSE),logical(1))),
    snapshot$model_domain=="club",current$model_domain=="club",protocol$forecast_domain=="club")
  phase19_validate_feature_contract(protocol$feature_contract)
  phase19_validate_seed_registry(protocol$seed_registry)
  audit <- phase19_club_rating_component_audit(snapshot,current,snapshot$matches)
  stopifnot(audit$current_club_count==36L,audit$missing_current_club_count==0L,audit$coverage_passed)
  code <- function() list(runner=club_review_sha("scripts/club_forward_experiment.R"),
    engine=phase19_production_code_identity(),inventory=forward_digest,
    review=club_review_sha(file.path(forward_root,"owner_review.json")))
  frozen <- code()
  run <- function() callr::r(function(snapshot,current,protocol) {
    set.seed(19)
    source("scripts/club_forward_experiment.R")
    forward_execute(snapshot,current,protocol)
  },args=parents,show=TRUE)
  first <- run()
  second <- run()
  hashes <- function(x) vapply(x,phase19_production_hash,"",tag="forward-execution")
  stopifnot(length(first)==20,identical(hashes(first),hashes(second)),
            identical(frozen,code()),identical(first,second))
  integrity <- forward_integrity(first,second,audit,parents)
  # No labels are joined until both complete sets of predictions agree.
  labels <- forward_labels()
  index <- forward_read(file.path(forward_root,"assessment_index.csv"))
  registry <- forward_read(file.path(forward_root,"fold_registry.csv"))
  stopifnot(identical(names(first),registry$fold_id))
  summaries <- do.call(rbind,lapply(first,function(x) {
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
  stopifnot(nrow(gates)==24L,all(gates$required),identical(frozen,code()))
  forward_require_review()
  root <- file.path("outputs/club_model/diagnostics/forward-2026-12-22")
  dir.create(root,recursive=TRUE,showWarnings=FALSE)
  write.csv(summaries,file.path(root,"fold_metrics.csv"),row.names=FALSE)
  write.csv(gates,file.path(root,"experimental_gates.csv"),row.names=FALSE)
  jsonlite::write_json(list(scope="experiment_only",release_authorized=FALSE,code=frozen,
    training=snapshot$snapshot_sha256,current=current$snapshot_sha256,protocol=protocol$protocol_sha256,
    fold_hashes=as.list(hashes(first)),runs=2,bootstrap_seed=seed,failed=gates$gate_id[!gates$passed]),
    file.path(root,"audit.json"),auto_unbox=TRUE,pretty=TRUE)
  print(gates[,c("gate_id","value","threshold","passed")])
  invisible(gates)
}

if (sys.nframe()==0L) {
  set.seed(19)
  args <- commandArgs(trailingOnly=TRUE)
  if (identical(args,"--verify")) {
    stopifnot(length(forward_replay())==20L)
  } else if (identical(args,"--evaluate")) {
    forward_evaluate()
  } else stop("Choose --verify or --evaluate")
}
