#!/usr/bin/env Rscript
# Build from the reviewed inputs in the evaluation checkout, before switching
# the approved_release pointer. The original receipt and audit stay immutable.
source("scripts/evaluate_club_revised.R",local=TRUE)

club_final_revised <- function(v) {
  snapshot <- v$snapshot
  current <- v$current
  protocol <- v$protocol
  roles <- revised_roles()
  registry <- revised_read("fold_registry.csv")
  rolling <- which(registry$fold_family=="rolling_origin_league_season")
  i <- tail(rolling[order(registry$assessment_start_utc[rolling],registry$fold_id[rolling],method="radix")],1)
  x <- roles[[i]]
  a <- readRDS(file.path(revised_checkpoint,sprintf("A%02d.rds",i)))
  b <- readRDS(file.path(revised_checkpoint,sprintf("B%02d.rds",i)))
  stopifnot(identical(a,b),identical(x$fold,a$fold),all(a$candidate$choice$gates$passed),
    a$candidate$choice$primary_probability_view=="calibrated_1x2",
    a$candidate$choice$latest_selection_evidence<snapshot$cutoff_utc)
  for(role in c("fit","temperature","selection"))
    x$roles[[role]] <- phase19_production_rows(snapshot,x$roles[[role]]$match_id)
  f <- x$fold
  inner <- forward_inner_fold(x,snapshot,protocol)
  tuning <- phase19_production_tune(x$roles$fit,protocol)
  stopifnot(identical(tuning,a$tuning))
  reg <- protocol$candidate_registry[protocol$candidate_registry$model_id=="club_elo_nb",,drop=FALSE]
  keys <- c("match_id","event_date","kickoff_precision","kickoff_utc","home_club_id","away_club_id")
  targets <- rbind(x$roles$temperature[keys],x$roles$selection[keys],x$roles$assessment[keys])
  cutoff <- f$training_cutoff_exclusive
  rating <- phase19_production_rating(x$roles$fit,tuning$parameters,cutoff,targets)
  diff <- rating$forward_difference
  rating$forward_difference <- numeric()
  prior <- phase19_production_fit(x$roles$fit,rating,tuning$parameters,reg,snapshot,current,protocol,cutoff,f$held_out_competition_id)
  stopifnot(identical(prior$fit_sha256,a$candidate$fit_sha256))
  raw <- phase19_production_prediction(prior,targets,diff,cutoff)
  take <- seq_len(nrow(x$roles$temperature))
  src <- phase19_production_temperature_source(raw[take,],x$roles$temperature,inner,"club_elo_nb")
  cal <- phase19_fit_club_calibrator(src,inner,reg,protocol)
  phase19_validate_club_calibrator_source(cal,src,inner,reg,protocol,require_production=TRUE)
  bands <- revised_fit(src,cal$temperature)
  choice <- environment(revised_predict_fold)$forward_select(raw[length(take)+seq_len(nrow(x$roles$selection)),],cal,bands,x$roles$selection,
    protocol,f$assessment_start_utc)
  stopifnot(identical(cal$calibrator_sha256,a$candidate$calibrator_sha256),
            identical(bands,a$candidate$bands),identical(choice,a$candidate$choice))
  # Full history is the same accepted corpus used in both independently checked runs.
  history <- phase18_history_canonical_table(snapshot$matches,c("source_id","source_match_id","match_id"))
  stopifnot(nrow(history)==16277L,all(history$counts_for_model=="TRUE"),all(history$status=="completed"),
    all(history$completion_not_before_utc<snapshot$cutoff_utc),all(history$evidence_available_at_utc<snapshot$cutoff_utc),
    !length(intersect(history$match_id,revised_read("assessment_index.csv")$match_id)))
  rated <- phase19_production_rating(history,tuning$parameters,snapshot$cutoff_utc)
  fit <- phase19_production_fit(history,rated,tuning$parameters,reg,snapshot,current,protocol,snapshot$cutoff_utc)
  phase19_validate_club_goal_fit(fit)
  stopifnot(fit$converged,fit$promotion_eligible,fit$fit_row_count==nrow(history),
    all(rated$state$prior_match_count[match(current$clubs$club_id,rated$state$club_id)]>0))
  list(model=fit,calibrator=cal,bands=bands[c("rates","away","home","continuous","counts")],
       current=current,ratings=rated$state,origin=f$fold_id,selection=choice,
       training=snapshot[c("accepted_generation_id","snapshot_sha256","club_registry_sha256","cutoff_utc")])
}
