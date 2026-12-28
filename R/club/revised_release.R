# A fixed production release with a separately approved forward evaluation.
# Pin the independent refit and every report before reading serialized models.
phase19_revised_manifest <- "fd5f516ff4c1813e70c3392ea71f7d6882c0169467b33a1c9d69ebebe9815a54"
phase19_revised_id <- "club-v3-4a1b78ff0cbfc6cee30c3b9a"

phase19_revised_inputs <- function(contract) {
  if (!identical(contract$code_sha256,phase19_production_code_identity()) ||
      !identical(contract$live_sha256,phase19_club_release_file_sha256(
        file.path(.phase19_club_project_root,"R/club/live_predictions.R"))))
    phase19_club_release_abort("model_code_parent_changed","Model or live calibration code changed")
  paths <- phase19_club_fixed_history_paths()
  generation <- file.path(paths$generations,contract$history_generation_id)
  files <- phase19_club_release_inventory(generation)
  inventory <- stats::setNames(vapply(file.path(generation,files),phase19_club_release_file_sha256,""),files)
  if (phase19_club_release_file_sha256(paths$current)!="502aa9987f3e8a12602c019cbff7fb69133a894025a30a1af270d78a563baeda" ||
      phase19_production_hash(inventory,"release-history")!="cc518c5c179d6f32024416ec6d0cd6e4f2b0c7485693e38f2da98f747719167d")
    phase19_club_release_abort("history_changed","The promoted historical generation changed")
  protocol <- phase19_load_club_evaluation_protocol()
  if (!identical(protocol$status,"ready") || !identical(protocol$protocol_sha256,contract$protocol_sha256) ||
      !identical(protocol$gate_registry_sha256,contract$gate_registry_sha256) ||
      !identical(protocol$seed_registry_sha256,contract$seed_registry_sha256))
    phase19_club_release_abort("protocol_changed","Revised production policy no longer matches")
  protocol
}

phase19_validate_revised_release <- function(root,load_models=TRUE) {
  root <- phase19_club_release_real_root(root)
  path <- function(x) file.path(root,x)
  hash <- phase19_club_release_file_sha256
  if (!identical(hash(path("release_manifest.csv")),phase19_revised_manifest))
    phase19_club_release_abort("release_checksum_invalid","Unrecognized revised release manifest")
  m <- utils::read.csv(path("release_manifest.csv"),colClasses="character",stringsAsFactors=FALSE)
  if (!setequal(phase19_club_release_inventory(root),c(m$relative_path,"release_manifest.csv")) ||
      !all(m$release_id==phase19_revised_id) || !all(m$forecast_domain=="club") ||
      !all(vapply(path(m$relative_path),hash,"")==m$sha256) ||
      !all(as.character(file.size(path(m$relative_path)))==m$bytes))
    phase19_club_release_abort("release_checksum_invalid","Revised production artifacts changed")
  contract <- jsonlite::read_json(path("model_contract.json"),simplifyVector=TRUE)
  stopifnot(contract$schema_version=="phase19-club-release-v3",contract$release_id==phase19_revised_id,
    contract$authority_mode=="production",contract$forecast_domain=="club",!contract$fixture_authority,
    contract$production_eligible,contract$selected_model_id=="club_elo_nb",contract$promotion_status=="promoted",
    contract$primary_probability_view=="calibrated_1x2",
    contract$model_sha256==hash(path(contract$model_artifact)),
    contract$calibrator_sha256==hash(path(contract$calibrator_artifact)),
    contract$final_refit_sha256==hash(path("model/refit.rds")))
  result <- list(model_contract=contract,release_manifest=m,release_root=root)
  if(!load_models) return(result)
  protocol <- phase19_revised_inputs(contract)
  bundle <- readRDS(path("production_evidence.rds"))$evidence
  refit <- readRDS(path("model/refit.rds"))
  cal <- readRDS(path(contract$calibrator_artifact))
  fit <- readRDS(path(contract$model_artifact))
  phase19_validate_club_goal_fit(fit)
  phase19_validate_club_calibrator(cal$calibrator,require_fitted=TRUE)
  fresh <- phase19_load_current_ucl_club_snapshot()
  phase19_production_validate_frozen_current(refit$current,fresh)
  decision <- phase19_production_decision(bundle$decision$metrics,protocol)
  stopifnot(identical(decision,bundle$decision),decision$decision_sha256==contract$promotion_decision_sha256,
    nrow(decision$gates)==24L,all(decision$gates$passed),all(decision$gates$required),
    identical(refit$model,fit,ignore.environment=TRUE),identical(refit[c("calibrator","bands")],cal),
    fit$model_id==contract$selected_model_id,fit$fit_sha256==contract$fit_sha256,
    fit$training_snapshot_sha256==contract$history_snapshot_sha256,
    fit$current_snapshot_sha256==contract$current_ucl_snapshot_sha256,
    cal$calibrator$calibrator_sha256==contract$fitted_calibrator_sha256,
    all(refit$selection$gates$passed),refit$selection$primary_probability_view==contract$primary_probability_view)
  c(result,list(model=fit,calibrator=cal$calibrator,bands=cal$bands,rating_parameters=fit$rating_parameters,
    training=c(list(status="ready"),refit$training),ratings=refit$ratings,evidence=bundle))
}

phase19_resolve_revised_release <- function(selected,preflight=NULL) {
  root <- phase19_club_release_production_root()
  if(!identical(selected$trusted_root,root) || !identical(selected$release_id,phase19_revised_id) ||
     !identical(selected$manifest_sha256,phase19_revised_manifest) ||
     (!is.null(preflight) && (!identical(preflight$model_contract$release_id,selected$release_id) ||
       !identical(preflight$release_root,selected$release_root))))
    phase19_club_release_abort("release_preflight_stale","Unexpected production selector or preflight")
  result <- phase19_validate_revised_release(selected$release_root)
  fresh <- phase19_read_club_selector(file.path(root,"approved_release.csv"),root,"club")
  if (!identical(selected$selector,fresh$selector))
    phase19_club_release_abort("selector_changed_during_resolution","Production selector changed")
  c(result,list(release_id=selected$release_id,selector=fresh$selector,forecast_domain="club",
    release_manifest_path=selected$release_manifest_path,metadata=result$model_contract))
}

phase19_activate_revised_release <- function(stage) {
  root <- phase19_club_release_production_root()
  lock <- file.path(root,".approved_release_v2.lock")
  if (!dir.create(lock,showWarnings=FALSE)) stop("Production selector is locked")
  on.exit(unlink(lock,recursive=TRUE),add=TRUE)
  pointer <- file.path(root,"approved_release.csv")
  previous <- phase19_read_club_selector(pointer,root,"club")
  if(identical(previous$release_id,phase19_revised_id)) return(phase19_resolve_revised_release(previous))
  original <- readBin(pointer,"raw",file.size(pointer))
  stopifnot(identical(dirname(phase19_club_release_real_root(stage)),root),
    phase19_club_release_file_sha256(pointer)==phase19_club_release_file_sha256(file.path(stage,"reports/evaluation_selector.csv")) ||
      (previous$release_id=="club-v3-e94f610c9aab0aa31fed9838" &&
       previous$manifest_sha256=="83524dfd224b66a21670cb51eec5daa85eb8ce858eb21fa7c3fe9f0fb3fce3a5"))
  phase19_validate_revised_release(stage)
  final <- file.path(root,phase19_revised_id)
  if (!dir.exists(final)) stopifnot(file.rename(stage,final))
  phase19_validate_revised_release(final)
  stopifnot(identical(previous,phase19_read_club_selector(pointer,root,"club")))
  phase19_club_release_write_selector(root,phase19_revised_id,paste0(phase19_revised_id,"/release_manifest.csv"),
                                    phase19_revised_manifest)
  tryCatch(phase19_resolve_production_club_release(),error=function(e) {
    tmp <- tempfile(tmpdir=root)
    writeBin(original,tmp)
    stopifnot(file.rename(tmp,pointer))
    stop(e)
  })
}
