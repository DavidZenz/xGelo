#!/usr/bin/env Rscript
# Run in the frozen evaluation checkout with the baseline selector present.
source("scripts/build_revised_club_release.R",local=TRUE)

stage_revised <- function(v,paths,project) {
  stopifnot(length(paths)==2L,all(vapply(paths,club_review_sha,"")==
    "b42495787351abfbaa7049715c928ed4ebeb5bca8a4bd8f80c6a04470c205cd4"))
  refit <- readRDS(paths[1])
  stopifnot(identical(refit,readRDS(paths[2]),ignore.environment=TRUE),
    identical(refit$current,v$current),identical(refit$training$snapshot_sha256,v$snapshot$snapshot_sha256))
  phase19_validate_club_goal_fit(refit$model)
  phase19_validate_club_calibrator(refit$calibrator,require_fitted=TRUE)
  phase19_production_validate_frozen_current(refit$current,v$current)
  protocol <- v$protocol
  reports <- revised_diagnostics
  file <- function(name) file.path(reports,name)
  approval <- file.path(revised_root,"promotion.json")
  owner <- jsonlite::read_json(approval)
  stopifnot(club_review_sha(approval)=="073d3ce315ea6afc0bf0c5abd9d2d236061d78f095ac7363c93c5a5a6d1a06d0",
    owner$decision=="approved",owner$evaluation_sha256==club_review_sha(file("audit.json")),
    owner$review_manifest_sha256==revised_authority()$inventory,
    club_review_sha(file("experimental_gates.csv"))=="69fc863944600f0d14eddb88dcf3fe05c49c84be9f7533f5168502347923a594",
    system2("python3",c("-B","scripts/verify_club_revised_results.py"))==0L)
  result <- revised_evaluate(v)[[1]]
  metrics <- phase19_club_evaluation_metrics_from_summaries(result$summaries,result$bootstrap)
  for(k in names(metrics)[is.na(metrics)]) metrics[[k]] <- result$gates$value[match(k,result$gates$gate_id)]
  decision <- phase19_production_decision(metrics,protocol)
  stopifnot(identical(decision$gates,result$gates),decision$promotion_status=="promoted",
    decision$selected_model_id=="club_elo_nb",nrow(decision$gates)==24L,all(decision$gates$passed),
    owner$evaluation_sha256==club_review_sha(file("audit.json")))
  # The old inventory pins its baseline pointer and the original evaluation
  # engine. Check the target code independently in the publication checkout.
  runtime <- callr::r(function() {
    source("scripts/prepare_club_model_review.R")
    list(engine=phase19_production_code_identity(),live=club_review_sha("R/club/live_predictions.R"))
  },wd=project)
  stopifnot(runtime$engine=="2133526b65c3d2ca2bf05972239958d7aeb9c4a347fcd41dcb06e9560626a311",
    runtime$live=="fcedfff6508321414203e996620b817c3820961e543532f58fac71ccaa83c628")
  root <- phase19_club_release_production_root()
  id <- paste0("club-v3-",substr(phase19_production_hash(list(owner,decision$decision_sha256,
    club_review_sha(paths[1]),runtime),"revised-release"),1,24))
  stage <- tempfile(".stage-",tmpdir=root)
  stopifnot(dir.create(stage),dir.create(file.path(stage,"reports")),dir.create(file.path(stage,"model")))
  path <- function(name) file.path(stage,name)
  copy <- function(from,to) stopifnot(file.copy(from,path(to)))
  for(n in c("audit.json","bootstrap.csv","fold_metrics.csv","selection.csv","reproducibility.csv",
             "assessment_probabilities.csv")) copy(file(n),file.path("reports",n))
  copy(file("experimental_gates.csv"),"reports/promotion_gates.csv")
  copy(approval,"reports/promotion.json")
  copy(file.path(root,"approved_release.csv"),"reports/evaluation_selector.csv")
  copy(paths[1],"model/refit.rds")
  saveRDS(refit$model,path("model/approved_model.rds"))
  saveRDS(refit[c("calibrator","bands")],path("model/calibrator.rds"))
  recipe <- c(phase19_production_recipe(),list(derived_1x2="fixed_odds_partial_draw_pool_v1"))
  evidence <- list(recipe=recipe,decision=decision,fold_summaries=result$summaries,
    paired_bootstrap=result$bootstrap,evaluation_sha256=owner$evaluation_sha256,
    fold_results=lapply(1:8,function(i) {
      fold <- readRDS(file.path(revised_checkpoint,sprintf("A%02d.rds",i)))
      fold$summary <- result$summaries[i,]
      fold
    }))
  saveRDS(list(evidence=evidence),path("production_evidence.rds"))
  contract <- list(schema_version="phase19-club-release-v3",forecast_domain="club",entity_kind="club",
    authority_mode="production",fixture_authority=FALSE,production_eligible=TRUE,release_id=id,
    selected_model_id=decision$selected_model_id,candidate_id="club_elo_nb",incumbent_id="club_venue_nb",
    promotion_status=decision$promotion_status,diagnostic_gate_outcome=decision$diagnostic_gate_outcome,
    authority_eligibility=decision$authority_eligibility,history_generation_id=v$snapshot$accepted_generation_id,
    history_snapshot_sha256=v$snapshot$snapshot_sha256,current_ucl_snapshot_sha256=v$current$snapshot_sha256,
    protocol_sha256=protocol$protocol_sha256,policy_review_sha256=protocol$policy_review$review_sha256,
    fold_registry_sha256=club_review_sha(file.path(revised_root,"fold_registry.csv")),
    fold_review_sha256=club_review_sha(file.path(revised_root,"owner_review.json")),
    gate_registry_sha256=protocol$gate_registry_sha256,seed_registry_sha256=protocol$seed_registry_sha256,
    evaluation_set_sha256=owner$evaluation_sha256,promotion_decision_sha256=decision$decision_sha256,
    model_artifact="model/approved_model.rds",calibrator_artifact="model/calibrator.rds",
    model_sha256=club_review_sha(path("model/approved_model.rds")),
    calibrator_sha256=club_review_sha(path("model/calibrator.rds")),score_support_g=40L,
    primary_probability_view=refit$selection$primary_probability_view,feature_contract_sha256=protocol$feature_contract_sha256,
    unavailable_feature_ids=refit$model$unavailable_feature_ids,labels_embedded=FALSE,
    final_refit_sha256=club_review_sha(paths[1]),production_recipe_sha256=phase19_production_hash(recipe),
    code_sha256=runtime$engine,live_sha256=runtime$live,evaluation_code_sha256=phase19_production_code_identity(),
    fit_sha256=refit$model$fit_sha256,
    fitted_calibrator_sha256=refit$calibrator$calibrator_sha256,derived_1x2=recipe$derived_1x2)
  phase19_club_release_write_json(contract,path("model_contract.json"))
  writeLines(c("# Champions League club forecasts",paste("Production release",id),
    "The promoted Elo negative-binomial model uses 16,277 historical results available before 27 October 2026 UTC. All 36 current clubs have connected history.",
    paste("The latest reviewed rolling fold supplies prior-only tuning and calibration",refit$origin),
    "Fixed odds bands pool draw rates halfway and blend 5% raw Elo probabilities into the group estimates. Only regulation home, draw and away probabilities change. Raw score grids use goals 0 through 40 with one renormalization.",
    "Both runs passed all 24 gates. The calibration gap of 0.009657 narrowly met the 0.010000 limit on 340 matches across four domestic leagues. CL accuracy is uncertain.",
    "No assessment results update the fit or ratings. The model omits current xG, injuries, lineups, suspensions and player data. Ratings decay from the frozen historical state.",
    "Tournament projections require the separate approved tournament policy and validated current source."),path("reports/model_card.md"))
  files <- sort(list.files(stage,recursive=TRUE),method="radix")
  manifest <- data.frame(schema_version="phase19-club-release-manifest-v3",forecast_domain="club",
    release_id=id,relative_path=files,bytes=file.size(path(files)),sha256=vapply(path(files),club_review_sha,""))
  write.csv(manifest,path("release_manifest.csv"),row.names=FALSE)
  cat(stage,id,club_review_sha(path("release_manifest.csv")),"\n")
}
if(sys.nframe()==0L) {
  set.seed(19)
  v <- revised_parents()
  paths <- vapply(1:2,function(i) {
    path <- tempfile()
    callr::r(function(p) {
      set.seed(19)
      source("scripts/build_revised_club_release.R")
      saveRDS(club_final_revised(revised_parents()),p)
    },args=list(p=path))
    path
  },"")
  stage_revised(v,paths,normalizePath(commandArgs(trailingOnly=TRUE)[[1]],mustWork=TRUE))
}
