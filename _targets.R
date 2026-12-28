# xGelo Pipeline Definition
# This file defines an executable targets pipeline for the xGelo forecasting system.

phase10_library <- file.path("data", "cache", "phase10-library")
phase11_library <- file.path("data", "cache", "phase11-library")
local_phase_libraries <- c(phase11_library, phase10_library)
local_phase_libraries <- local_phase_libraries[dir.exists(local_phase_libraries)]
target_library_paths <- unique(c(
  if (length(local_phase_libraries)) normalizePath(local_phase_libraries) else character(),
  .libPaths()
))
.libPaths(target_library_paths)

library(targets)

# Keep target import hashing in a clean child environment.  The legacy release
# helpers remain available through the global parent, while their historical
# mutual references cannot contaminate the independent club graph's import
# validation.
phase19_target_runtime_envir <- new.env(parent = globalenv())

# Phase 19 club authority is intentionally sourced before the legacy national
# pipeline.  Its targets below form a closed club-domain graph and never
# consume national benchmark or release targets.
source("R/common/phase18_canonical_hash.R")
source("R/release/domain_contract.R")
source("R/competition/source_contracts.R")
source("R/competition/ucl_source_acceptance.R")
source("R/competition/edition_registry.R")
source("R/club/identity.R")
source("R/club/identity_bootstrap.R")
source("R/competition/football_data_org_adapter.R")
source("R/competition/ucl_source_bundle.R")
source("R/competition/ucl_source_refresh.R")
source("R/club/history_contract.R")
source("R/club/model_contract.R")
source("R/club/evaluation_protocol.R")
source("R/club/clubelo.R")
source("R/club/rating.R")
source("R/club/goal_model.R")
source("R/club/calibration.R")
source("R/club/evaluation.R")
source("R/club/release.R")
source("R/club/production_runner.R")

tar_option_set(
  envir = phase19_target_runtime_envir,
  library = target_library_paths,
  packages = c(
    "dplyr",
    "jsonlite",
    "lubridate",
    "MASS",
    "Matrix",
    "glmnet",
    "ranger",
    "pROC",
    "tidymodels",
    "ggplot2",
    "DBI",
    "duckdb"
  )
)

source("R/elo/preprocess.R")
source("R/competition/source_contracts.R")
source("R/competition/team_identity.R")
source("R/elo/runner_optimized.R")
source("R/elo/validation.R")
source("R/xg/features.R")
source("R/xg/model.R")
source("R/xg/data_prep.R")
source("R/xg/backtest.R")
source("R/xg/calibration.R")
source("R/integration/team_match_xg.R")
source("R/integration/rolling_form.R")
source("R/transfermarkt/squad_strength.R")
source("R/forecast/features.R")
source("R/forecast/xg_usage_audit.R")
source("R/forecast/goal_ability.R")
source("R/forecast/poisson.R")
source("R/forecast/monte_carlo.R")
source("R/forecast/output.R")
source("R/forecast/tournament.R")
source("R/forecast/calibration.R")
source("R/benchmark/euro2024.R")
source("R/benchmark/euro2024_tournament.R")
source("R/pipeline/validation.R")
source("R/visualization/auc.R")
source("R/visualization/calibration.R")
source("R/visualization/worldcup_dashboard.R")
source("R/evaluation/proper_scores.R")
source("R/evaluation/worldcup_ledger.R")
source("R/evaluation/worldcup_retrospective.R")
source("R/visualization/worldcup_retrospective.R")
source("R/benchmark/registry.R")
source("R/benchmark/challenger_preflight.R")
source("R/benchmark/cutoffs.R")
source("R/benchmark/weights.R")
source("R/benchmark/contracts.R")
source("R/benchmark/baselines.R")
source("R/forecast/tournament_formats.R")
source("R/evaluation/benchmark_scores.R")
source("R/evaluation/promotion.R")
source("R/benchmark/runner.R")
source("R/benchmark/challenger_protocol.R")
source("R/forecast/penalized_poisson.R")
source("R/forecast/dynamic_goal_ability.R")
source("R/forecast/score_dependence.R")
source("R/benchmark/challengers.R")
source("R/evaluation/challenger_selection.R")
source("R/benchmark/challenger_runner.R")
source("R/forecast/hybrid_rf.R")
source("R/forecast/context_features.R")
source("R/forecast/structural_prior.R")
source("R/forecast/external_market.R")
source("R/benchmark/hybrid_protocol.R")
source("R/benchmark/hybrid_adapters.R")
source("R/benchmark/hybrid_runner.R")
source("R/calibration/inner_oof.R")
source("R/calibration/probability_calibration.R")
source("R/release/freeze_manifest.R")
source("R/release/final_fit.R")
source("R/release/final_evaluation.R")
source("R/release/promotion_report.R")
source("R/release/release_bundle.R")
source("R/release/release_install.R")
source("R/release/release_contract.R")

# Keep the legacy validator's lazy dependency loader intact while avoiding a
# targets import cycle between the loader and the validator it services.
benchmark_runner_require_validation_dependencies <- function() {
  runner_env <- environment(get("validate_rolling_benchmark_bundle", envir = .GlobalEnv))
  if (!exists("benchmark_output_coverage", envir = runner_env, mode = "function", inherits = TRUE)) {
    sys.source("R/benchmark/baselines.R", envir = runner_env)
  }
  if (!exists("benchmark_output_coverage", envir = runner_env, mode = "function", inherits = TRUE)) {
    stop("benchmark_output_coverage is required for standalone bundle validation", call. = FALSE)
  }
  invisible(TRUE)
}

xgelo_feature_cutoff_date <- function(default = Sys.Date() - 1L) {
  value <- Sys.getenv("XGELO_FEATURE_CUTOFF_DATE", unset = "")
  if (!nzchar(value)) return(as.Date(default))
  parsed <- as.Date(value)
  if (is.na(parsed)) {
    stop("XGELO_FEATURE_CUTOFF_DATE must parse as an ISO date, for example 2026-06-10", call. = FALSE)
  }
  parsed
}

xgelo_model_training_cutoff_date <- function(default = Sys.Date()) {
  value <- Sys.getenv("XGELO_MODEL_TRAINING_CUTOFF_DATE", unset = "")
  if (!nzchar(value)) return(as.Date(default))
  parsed <- as.Date(value)
  if (is.na(parsed)) {
    stop("XGELO_MODEL_TRAINING_CUTOFF_DATE must parse as an ISO date, for example 2026-06-12", call. = FALSE)
  }
  parsed
}

# Phase 19 targets carry typed status objects through every edge.  A blocked
# prerequisite is data, not an exception: downstream targets preserve its
# stable reason and must not fit, publish, or advance a selector.
phase19_targets_blocked <- function(reason_code, upstream = NULL) {
  list(
    schema_version = "phase19-club-target-state-v1",
    forecast_domain = "club", authority_mode = "production",
    fixture_authority = FALSE, production_eligible = FALSE,
    status = "blocked", reason_code = as.character(reason_code),
    upstream_reason = if (is.null(upstream)) "" else {
      value <- upstream$reason_code
      if (is.null(value) || !length(value)) "" else as.character(value[[1L]])
    }
  )
}

phase19_targets_state <- function(loader, fallback_reason) {
  result <- tryCatch(loader(), error = function(error) NULL)
  if (is.null(result) || !is.list(result)) {
    return(phase19_targets_blocked(fallback_reason))
  }
  status <- if (!is.null(result$status) && length(result$status)) {
    as.character(result$status[[1L]])
  } else "blocked"
  if (!identical(status, "ready")) {
    reason <- result$reason_code
    if (is.null(reason) || !length(reason) || !nzchar(as.character(reason[[1L]]))) {
      reason <- fallback_reason
    }
    return(phase19_targets_blocked(reason, result))
  }
  list(
    schema_version = "phase19-club-target-state-v1",
    forecast_domain = "club", authority_mode = "production",
    fixture_authority = FALSE, production_eligible = TRUE,
    status = "ready", reason_code = "", authority = result
  )
}

phase19_targets_first_blocked <- function(...) {
  states <- list(...)
  for (state in states) {
    if (is.list(state) && identical(as.character(state$status[[1L]]), "blocked")) {
      reason <- state$reason_code
      if (!is.null(reason) && length(reason) && nzchar(as.character(reason[[1L]]))) {
        return(as.character(reason[[1L]]))
      }
    }
  }
  ""
}

phase19_targets_file_inventory <- function(root, filenames = character()) {
  paths <- file.path(root, filenames)
  if (!length(paths) || any(!file.exists(paths)) || any(dir.exists(paths))) {
    stop("Phase 19 immutable authority file inventory is incomplete", call. = FALSE)
  }
  unname(paths)
}

phase19_targets_identity_state <- function(current) {
  reason <- phase19_targets_first_blocked(current)
  if (nzchar(reason)) return(phase19_targets_blocked(reason, current))
  list(
    schema_version = "phase19-club-target-state-v1",
    forecast_domain = "club", authority_mode = "production",
    fixture_authority = FALSE, production_eligible = TRUE,
    status = "ready", reason_code = "", authority = current$authority
  )
}

phase19_targets_protocol_state <- function(history, current, identity, files) {
  reason <- phase19_targets_first_blocked(history, current, identity)
  if (nzchar(reason)) return(phase19_targets_blocked(reason))
  phase19_targets_state(phase19_load_club_evaluation_protocol,
                        "protocol_policy_not_approved")
}

phase19_targets_fold_state <- function(history, current, identity, protocol,
                                       registry_file, review_file) {
  reason <- phase19_targets_first_blocked(history, current, identity, protocol)
  if (nzchar(reason)) return(phase19_targets_blocked(reason))
  phase19_targets_state(phase19_load_club_fold_protocol,"fold_inventory_not_approved")
}

phase19_targets_fold_files <- function(kind) {
  root<-phase19_club_fold_runtime_root()
  files<-if(dir.exists(root))list.files(root,recursive=TRUE,full.names=TRUE)else character()
  wanted<-if(identical(kind,"registry"))c("fold_registry.csv","protocol_current.json","protocol_state.json")else c("fold_review.json","protocol_current.json")
  files<-files[basename(files)%in%wanted]
  if(!length(files))files<-file.path("data/club/model_protocol",if(identical(kind,"registry"))"fold_registry.csv"else"fold_review.json")
  unname(files)
}

phase19_targets_roster_state <- function(current) {
  reason<-phase19_targets_first_blocked(current)
  if(nzchar(reason))return(phase19_targets_blocked(reason))
  list(status="ready",reason_code="",forecast_domain="club",authority_mode="production",
    fixture_authority=FALSE,production_eligible=TRUE,
    roster_identity=phase19_production_roster_identity(current$authority),club_count=current$authority$club_count)
}

phase19_targets_production_state <- function(history,roster,protocol,folds) {
  reason<-phase19_targets_first_blocked(history,roster,protocol,folds)
  if(nzchar(reason))return(phase19_targets_blocked(reason))
  accepted<-tryCatch(phase19_resolve_production_club_release(),error=function(error)NULL)
  if(is.null(accepted) && file.exists(file.path(phase19_club_release_production_root(),"approved_release.csv")))
    return(phase19_targets_blocked("selected_club_release_invalid"))
  if(!is.null(accepted) && accepted$model_contract$schema_version %in% c("phase19-club-release-v2","phase19-club-release-v3")) {
    bundle<-readRDS(file.path(accepted$release_root,"production_evidence.rds"))
    result<-list(status="ready",reason_code="",release=accepted,evidence=bundle$evidence,
      decision=bundle$evidence$decision,execution_mode="approved_release_reused")
  } else {
    result<-tryCatch(phase19_run_club_production_pipeline(),error=function(error)error)
    if(inherits(result,"error"))return(phase19_targets_blocked(
      if(is.null(result$reason_code))"production_execution_failed"else result$reason_code))
    if(!identical(result$status,"ready"))return(phase19_targets_blocked(result$reason_code,result))
    result$execution_mode<-"new_evaluated_release"
  }
  result$forecast_domain<-"club";result$authority_mode<-"production";result$fixture_authority<-FALSE
  result$production_eligible<-TRUE
  result
}

phase19_targets_production_projection <- function(execution,role) {
  reason<-phase19_targets_first_blocked(execution)
  if(nzchar(reason))return(phase19_targets_blocked(reason))
  evidence<-execution$evidence;release<-execution$release
  authority<-switch(role,
    rating=list(engine=evidence$recipe$rating_engine,parameters=release$rating_parameters,
      final_fit_sha256=release$model$fit_sha256),
    candidates=lapply(evidence$fold_results,function(fold) {
      if (identical(release$model_contract$schema_version,"phase19-club-release-v3"))
        return(list(candidate=fold$candidate$fit_sha256,incumbent=fold$incumbent$fit_sha256))
      list(candidate=fold$candidate$fit,incumbent=fold$incumbent$fit)
    }),
    predictions=lapply(evidence$fold_results,function(fold)list(candidate=fold$candidate$predictions,incumbent=fold$incumbent$predictions)),
    scores=lapply(evidence$fold_results,function(fold) {
      if (identical(release$model_contract$schema_version,"phase19-club-release-v3"))
        return(list(candidate=fold$summary[startsWith(names(fold$summary),"candidate_")],
                    incumbent=fold$summary[startsWith(names(fold$summary),"incumbent_")],summary=fold$summary))
      list(candidate=fold$candidate$scores,incumbent=fold$incumbent$scores,summary=fold$summary)
    }),
    evaluation=evidence,decision=evidence$decision,release=release)
  artifact_files<-switch(role,evaluation=file.path(release$release_root,c("production_evidence.rds","reports/fold_metrics.csv","reports/promotion_gates.csv")),
    release=list.files(release$release_root,recursive=TRUE,full.names=TRUE),character())
  list(status="ready",reason_code="",forecast_domain="club",authority_mode="production",fixture_authority=FALSE,
    production_eligible=TRUE,authority=authority,artifact_files=artifact_files)
}

phase19_targets_passthrough_block <- function(...) {
  reason <- phase19_targets_first_blocked(...)
  if (nzchar(reason)) phase19_targets_blocked(reason) else {
    phase19_targets_blocked("fold_inventory_not_approved")
  }
}

# Phase 20 uses one fixed production facade. Its helpers close over a base-only
# namespace and never inherit the national pipeline or serialize model tokens.
ucl20_target_runtime_envir <- local({
  candidates <- character()
  for (frame in rev(sys.frames())) for (field in c("ofile", "file")) {
    if (!base::exists(field, frame, inherits = FALSE)) next
    value <- get(field, frame, inherits = FALSE)
    if (!is.character(value) || length(value) != 1L || is.na(value) || basename(value) != "_targets.R") next
    if (!grepl("^/", value) && base::exists("owd", frame, inherits = FALSE))
      candidates <- c(candidates, file.path(get("owd", frame, inherits = FALSE), value))
    candidates <- c(candidates, value)
  }
  candidates <- candidates[file.exists(candidates)]
  if (!length(candidates)) {
    script <- targets::tar_path_script()
    if (is.character(script) && length(script) == 1L && !is.na(script) &&
        identical(basename(script), "_targets.R") && file.exists(script))
      candidates <- script
  }
  if (!length(candidates)) stop("Cannot bind the fixed Phase20 target script", call. = FALSE)
  root <- dirname(normalizePath(candidates[[1L]], winslash = "/", mustWork = TRUE))
  namespace <- new.env(parent = baseenv())
  sys.source(file.path(root, "R/competition/ucl_production_runtime.R"), namespace)
  if (!identical(namespace$.ucl_runtime_bound_root, root)) stop("CL target/facade roots differ", call. = FALSE)
  namespace
})

phase20_ucl_target_safe_path <- function(relative) {
  if (!is.character(relative) || length(relative) != 1L || is.na(relative) || !nzchar(relative) ||
      grepl("^/|\\\\|(^|/)\\.\\.?(/|$)", relative)) stop("Unsafe CL target dependency path", call. = FALSE)
  cursor <- .ucl_runtime_bound_root
  for (part in strsplit(relative, "/", fixed = TRUE)[[1L]]) {
    cursor <- file.path(cursor, part); link <- Sys.readlink(cursor)
    if (length(link) == 1L && !is.na(link) && nzchar(link)) stop("Unsafe CL target dependency symlink", call. = FALSE)
  }
  cursor
}

phase20_ucl_target_walk <- function(relative) {
  path <- phase20_ucl_target_safe_path(relative)
  if (!file.exists(path) && !dir.exists(path)) return(character())
  if (!dir.exists(path)) return(relative)
  children <- list.files(path, all.files = TRUE, no.. = TRUE)
  unlist(lapply(children, function(name) phase20_ucl_target_walk(paste0(relative, "/", name))), use.names = FALSE)
}

phase20_ucl_target_registry <- function() {
  path <- phase20_ucl_target_safe_path("tests/fixtures/phase20/ucl_target_graph_v2.json")
  registry <- jsonlite::read_json(path, simplifyVector = FALSE)
  if (!identical(registry$schema_version, "ucl-fixed-target-graph-v2") ||
      !identical(registry$edition_id, "ucl_2026_27") || registry$controls$simulations != 10000L ||
      registry$controls$seed != 20260921L || !isTRUE(registry$controls$write) || isTRUE(registry$controls$replay_check))
    stop("CL target graph/control registry is invalid", call. = FALSE)
  registry
}

phase20_ucl_target_inventory <- function() {
  code <- unique(c("_targets.R", "tests/fixtures/phase20/ucl_target_graph_v2.json", .ucl_runtime_dependencies()))
  if (any(!file.exists(vapply(code, phase20_ucl_target_safe_path, character(1)))))
    stop("Fixed CL target code dependency is missing", call. = FALSE)
  selectors <- c("data/competition/registries/ucl_source_current.json", "data/club/registries/current.json",
    "data/club/history_current.json", "data/club/fold_protocol_runtime/protocol_current.json", "outputs/releases/club/approved_release.csv")
  roots <- c("data/competition/provider_acceptance/football_data_org_v4/ucl_2026_27",
    "data/club/model_protocol", "data/club/production_protocol", "data/club/local_raw",
    "data/competition/rules/ucl_2026_27_rules_and_draw_evidence.json",
    "data/competition/rules/reviews/ucl-forecast-policy-v1", "data/competition/rules/reviews/ucl-tournament-joint-view-v1",
    "data/competition/rules/reviews/ucl-2026-27-draw-readiness-2026-11-05",
    "data/club/history_sources.csv", "data/club/history_source_scopes.csv", "data/club/history_native_file_inventory.csv")
  read_pointer <- function(relative) {
    path <- phase20_ucl_target_safe_path(relative)
    if (!file.exists(path)) return(NULL)
    jsonlite::read_json(path, simplifyVector = TRUE)
  }
  safe_id <- function(value) {
    if (!is.character(value) || length(value) != 1L || is.na(value) ||
        !grepl("^[A-Za-z0-9][A-Za-z0-9._:-]{0,150}$", value) || grepl("..", value, fixed = TRUE))
      stop("Unsafe CL target generation reference", call. = FALSE)
    value
  }
  source <- read_pointer(selectors[[1L]])
  if (!is.null(source)) for (field in c("transaction_generation_path", "accepted_generation_path")) {
    value <- source[[field]]
    if (identical(value, "") && field == "accepted_generation_path") next
    if (!is.character(value) || length(value) != 1L || is.na(value) ||
        !grepl("^(accepted|transactions)/[A-Za-z0-9][A-Za-z0-9._:-]{0,150}$", value) || grepl("..", value, fixed = TRUE))
      stop("Unsafe CL source generation reference", call. = FALSE)
    roots <- c(roots, paste0("data/competition/ucl_source_generations/", value))
  }
  identity <- read_pointer(selectors[[2L]])
  if (!is.null(identity)) roots <- c(roots, paste0("data/club/registries/generations/", safe_id(identity$generation)))
  history <- read_pointer(selectors[[3L]])
  if (!is.null(history)) roots <- c(roots, paste0("data/club/history_generations/", safe_id(history$accepted_generation_id)))
  folds <- read_pointer(selectors[[4L]])
  if (!is.null(folds)) roots <- c(roots, paste0("data/club/fold_protocol_runtime/generations/", safe_id(folds$generation_id)))
  selector_path <- phase20_ucl_target_safe_path(selectors[[5L]])
  if (file.exists(selector_path)) {
    selected <- utils::read.csv(selector_path, stringsAsFactors = FALSE)
    if (nrow(selected) != 1L || !all(c("release_id", "release_manifest_path") %in% names(selected)) ||
        !identical(selected$release_manifest_path[[1L]], paste0(safe_id(selected$release_id[[1L]]), "/release_manifest.csv")))
      stop("Unsafe CL model selector dependency", call. = FALSE)
    roots <- c(roots, paste0("outputs/releases/club/", selected$release_id[[1L]]))
  }
  requested <- unique(c(code, selectors, roots))
  relative <- sort(unique(unlist(lapply(requested, phase20_ucl_target_walk), use.names = FALSE)), method = "radix")
  files <- vapply(relative, phase20_ucl_target_safe_path, character(1), USE.NAMES = FALSE)
  missing <- sort(requested[!vapply(requested, function(path) file.exists(phase20_ucl_target_safe_path(path)), logical(1))], method = "radix")
  payload <- list(schema_version = "ucl-target-input-inventory-v2", edition_id = "ucl_2026_27", files = files,
    file_sha256 = stats::setNames(vapply(files, function(path) digest::digest(file = path, algo = "sha256", serialize = FALSE), character(1)), relative),
    missing = missing, production_eligible = FALSE, authority_mode = "dependency_inventory_only")
  payload$inventory_sha256 <- digest::digest(payload, algo = "sha256")
  payload
}

phase20_ucl_target_cutoff <- function() format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")

phase20_ucl_target_plain <- function(value) {
  if (is.environment(value) || is.function(value) || is.language(value) || isS4(value) ||
      typeof(value) %in% c("externalptr", "weakref", "promise")) return(FALSE)
  if (is.list(value) && !all(vapply(value, phase20_ucl_target_plain, logical(1)))) return(FALSE)
  attrs <- attributes(value)
  is.null(attrs) || all(vapply(attrs, phase20_ucl_target_plain, logical(1)))
}

phase20_ucl_target_snapshot <- function(status, cutoff, inventory, reason_codes = character(),
    tables = list(), publication = NULL, validated = FALSE, build = list()) {
  lineage <- list()
  if (length(tables)) {
    metadata <- tables$simulation_metadata
    keep <- c("source_bundle_id", "ruleset_sha256", "model_release_id", "model_sha256", "calibrator_sha256", "information_cutoff_utc")
    if (!is.data.frame(metadata) || nrow(metadata) != 1L || !all(c(keep, "draw_artifact_sha256") %in% names(metadata)))
      stop("CL target publication lineage is incomplete", call. = FALSE)
    lineage <- as.list(metadata[1L, keep, drop = FALSE])
    lineage$assumptions_policy_sha256 <- metadata$draw_artifact_sha256[[1L]]
  }
  result <- list(schema_version = "ucl-target-execution-snapshot-v2", edition_id = "ucl_2026_27", status = status,
    reason_codes = as.character(reason_codes), information_cutoff_utc = cutoff,
    input_inventory_sha256 = inventory$inventory_sha256, input_file_sha256 = inventory$file_sha256,
    persisted_output_validated_at_execution = isTRUE(validated), publication = publication, lineage = lineage,
    forecast_scope = if (length(tables)) "unconditioned_regulations_prior" else NA_character_,
    tables = tables, table_sha256 = if (length(tables)) vapply(tables, .ucl_runtime_load()$phase20_ucl_runtime$.ucl_out_artifact_hash, character(1)) else character(),
    human_needed = isTRUE(build$human_needed), human_needed_reason = if (is.null(build$human_needed_reason)) NA_character_ else as.character(build$human_needed_reason),
    production_blocked_reason = if (is.null(build$production_blocked_reason)) NA_character_ else as.character(build$production_blocked_reason),
    original_parent_reason = if (is.null(build$original_parent_reason)) NA_character_ else as.character(build$original_parent_reason),
    normalization_error = isTRUE(build$normalization_error), production_eligible = FALSE, fixture_authority = FALSE,
    authority_mode = "non_authoritative_target_snapshot")
  if (!phase20_ucl_target_plain(result)) stop("CL targets cannot serialize an opaque authority object", call. = FALSE)
  result$snapshot_sha256 <- digest::digest(result, algo = "sha256")
  result
}

phase20_ucl_target_execute <- function(inventory, files, information_cutoff_utc) {
  on.exit(rm(list = ls(.ucl_runtime_cache, all.names = TRUE), envir = .ucl_runtime_cache), add = TRUE)
  actual <- phase20_ucl_target_inventory()
  if (!identical(actual, inventory) || !identical(as.character(files), inventory$files))
    stop("CL target dependency inventory changed or was substituted", call. = FALSE)
  instant <- as.numeric(as.POSIXct(information_cutoff_utc, format = "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"))
  if (!is.character(information_cutoff_utc) || length(information_cutoff_utc) != 1L || is.na(instant) ||
      abs(instant - as.numeric(Sys.time())) > 60) stop("CL target cutoff must be current UTC", call. = FALSE)
  controls <- phase20_ucl_target_registry()$controls
  build <- ucl_build_production_outcomes(simulations = controls$simulations, seed = controls$seed,
    information_cutoff_utc = information_cutoff_utc, write = TRUE, replay_check = FALSE)
  if (!is.list(build) || !is.character(build$status) || length(build$status) != 1L ||
      !build$status %in% c("production_blocked", "production_human_needed", "unresolved_draw_procedure", "mechanics_complete", "production_ready") ||
      length(build$unexpected_failures) || isTRUE(build$normalization_error))
    stop("CL fixed target execution failed unexpectedly", call. = FALSE)
  if (!identical(actual, phase20_ucl_target_inventory())) stop("CL target parents changed during execution", call. = FALSE)
  if (!identical(build$status, "production_ready") || !isTRUE(build$production_eligible)) {
    reason <- unique(c(build$blocked_reason_codes, build$production_blocked_reason, build$human_needed_reason, build$original_parent_reason))
    reason <- unique(unlist(strsplit(as.character(reason[!is.na(reason) & nzchar(reason)]), ";", fixed = TRUE), use.names = FALSE))
    return(phase20_ucl_target_snapshot(build$status, information_cutoff_utc, actual, reason, build = build))
  }
  persisted <- ucl_read_production_outcomes()
  if (!identical(persisted$status, "available") || !ucl_validate_production_outcome_read_result(persisted) ||
      !identical(persisted$publication, build$publication) ||
      !identical(persisted$information_cutoff_utc, information_cutoff_utc) ||
      persisted$tables$simulation_metadata$simulation_count[[1L]] != controls$simulations ||
      persisted$tables$simulation_metadata$seed[[1L]] != controls$seed)
    return(phase20_ucl_target_snapshot("production_blocked", information_cutoff_utc, actual, "persisted_output_not_independently_validated"))
  if (!identical(actual, phase20_ucl_target_inventory())) stop("CL target parents changed during readback", call. = FALSE)
  phase20_ucl_target_snapshot("production_ready", information_cutoff_utc, actual,
    tables = persisted$tables, publication = persisted$publication, validated = TRUE, build = build)
}

phase20_ucl_target_project <- function(execution, view) {
  if (!is.list(execution) || !identical(execution$schema_version, "ucl-target-execution-snapshot-v2") ||
      !phase20_ucl_target_plain(execution) || !identical(execution$snapshot_sha256,
        digest::digest(execution[setdiff(names(execution), "snapshot_sha256")], algo = "sha256")))
    stop("Invalid plain CL target execution snapshot", call. = FALSE)
  projections <- phase20_ucl_target_registry()$projection_tables
  if (!view %in% names(projections)) stop("Unknown CL target projection", call. = FALSE)
  selected <- unlist(projections[[view]], use.names = FALSE)
  list(schema_version = "ucl-target-projection-v2", edition_id = "ucl_2026_27", view_id = view, status = execution$status,
    reason_codes = execution$reason_codes, information_cutoff_utc = execution$information_cutoff_utc,
    execution_snapshot_sha256 = execution$snapshot_sha256, input_inventory_sha256 = execution$input_inventory_sha256,
    publication = execution$publication, lineage = execution$lineage,
    all_table_sha256 = execution$table_sha256, tables = execution$tables[intersect(selected, names(execution$tables))],
    table_sha256 = execution$table_sha256[intersect(selected, names(execution$table_sha256))],
    persisted_output_validated_at_execution = execution$persisted_output_validated_at_execution,
    forecast_scope = execution$forecast_scope, human_needed = execution$human_needed,
    human_needed_reason = execution$human_needed_reason, original_parent_reason = execution$original_parent_reason,
    production_blocked_reason = execution$production_blocked_reason,
    normalization_error = execution$normalization_error, production_eligible = FALSE, fixture_authority = FALSE,
    authority_mode = "non_authoritative_target_snapshot")
}

# Close every helper over the same base-parent fixed facade, not globalenv().
for (ucl20_target_export_name in ls(pattern = "^phase20_ucl_target_", envir = environment())) {
  ucl20_target_export <- get(ucl20_target_export_name, envir = environment(), inherits = FALSE)
  environment(ucl20_target_export) <- ucl20_target_runtime_envir
  assign(ucl20_target_export_name, ucl20_target_export, envir = ucl20_target_runtime_envir)
  assign(ucl20_target_export_name, ucl20_target_export, envir = environment())
}

list(
  tar_target(
    team_map,
    read.csv("data/raw/team_name_map.csv", stringsAsFactors = FALSE)
  ),
  tar_target(
    eloratings_fallback_files,
    download_eloratings_fallback_files()
  ),
  tar_target(
    espn_scoreboard_files,
    download_espn_scoreboard_files()
  ),
  tar_target(
    elo_matches,
    {
      eloratings_fallback_files
      espn_scoreboard_files
      preprocess_martj42()
    }
  ),
  tar_target(
    martj42_historical_normalized_file,
    {
      elo_matches
      phase13_load_martj42_historical_results(
        results_path = "data/processed/elo_matches.csv",
        identity_registry_path = "data/competition/registries/team_identity.csv",
        identity_map_path = "data/competition/registries/martj42_identity_map.csv",
        edition_lookup_path = "data/competition/registries/martj42_edition_lookup.csv",
        source_dataset = "martj42",
        source_artifact_id = "martj42-results",
        output_path = "data/processed/martj42_historical_normalized.csv"
      )
    },
    format = "file"
  ),
  tar_target(
    elo_result,
    compute_elo_optimized(elo_matches, team_map, home_advantage = 60)
  ),
  tar_target(
    elo_ratings_file,
    {
      write.csv(elo_result$ratings_history, "data/processed/elo_ratings.csv", row.names = FALSE)
      write.csv(elo_result$current_ratings, "data/processed/elo_current.csv", row.names = FALSE)
      "data/processed/elo_ratings.csv"
    },
    format = "file"
  ),
  tar_target(
    xg_split,
    prepare_and_split_data(
      events_dir = "data/raw/statsbomb/events",
      competitions_file = "data/raw/statsbomb/competitions.json",
      domestic_only = TRUE,
      competition_name = "La Liga",
      allow_unmapped_sample = TRUE
    )
  ),
  tar_target(
    xg_model,
    train_and_save_xg_model(xg_split$train_data)
  ),
  tar_target(
    xg_backtest,
    backtest_xg_model(xg_model, xg_split$test_data)
  ),
  tar_target(
    xg_calibration,
    calibrate_xg_model(xg_model, xg_split$test_data)
  ),
  tar_target(
    team_match_xg_file,
    {
      xg_model
      compute_team_match_xg(use_own_model = TRUE)
      "data/processed/team_match_xg.csv"
    },
    format = "file"
  ),
  tar_target(
    rolling_form_file,
    {
      team_match_xg_file
      elo_ratings_file
      compute_rolling_form()
      "data/processed/rolling_form.csv"
    },
    format = "file"
  ),
  tar_target(
    transfermarkt_squad_strength_file,
    {
      snapshot_path <- "data/raw/transfermarkt/transfermarkt-datasets.duckdb"
      use_transfermarkt <- isTRUE(getOption("xgelo.use_transfermarkt", file.exists(snapshot_path)))
      if (!use_transfermarkt || !file.exists(snapshot_path)) {
        NA_character_
      } else {
        compute_transfermarkt_squad_strength_snapshots(
          snapshot_path = snapshot_path,
          as_of_dates = sort(unique(c(
            seq(as.Date("2000-01-01"), Sys.Date(), by = "6 months"),
            as.Date("2024-06-14"),
            xgelo_feature_cutoff_date(),
            xgelo_model_training_cutoff_date(),
            Sys.Date()
          ))),
          output_path = "data/processed/transfermarkt_squad_strength.csv"
        )
        write_transfermarkt_snapshot_metadata()
        "data/processed/transfermarkt_squad_strength.csv"
      }
    }
  ),
  tar_target(
    transfermarkt_value_audit_file,
    {
      snapshot_path <- "data/raw/transfermarkt/transfermarkt-datasets.duckdb"
      if (
        is.na(transfermarkt_squad_strength_file) ||
          !file.exists(transfermarkt_squad_strength_file) ||
          !file.exists(snapshot_path)
      ) {
        NA_character_
      } else {
        groups <- read.csv("data/raw/worldcup_2026_groups.csv", stringsAsFactors = FALSE)
        audit_transfermarkt_value_divergence(
          squad_strength = transfermarkt_squad_strength_file,
          snapshot_path = snapshot_path,
          teams = groups$team,
          cutoff_date = xgelo_feature_cutoff_date(),
          output_path = "data/processed/transfermarkt_value_audit.csv"
        )
        "data/processed/transfermarkt_value_audit.csv"
      }
    },
    format = "file"
  ),
  tar_target(
    home_goal_model,
    {
      elo_ratings_file
      train_home_goal_model()
    }
  ),
  tar_target(
    away_goal_model,
    {
      elo_ratings_file
      train_away_goal_model()
    }
  ),
  tar_target(
    hybrid_goal_training_features_file,
    {
      if (is.na(transfermarkt_squad_strength_file) || !file.exists(transfermarkt_squad_strength_file)) {
        NA_character_
      } else {
        matches <- read.csv("data/processed/elo_matches.csv", stringsAsFactors = FALSE)
        matches$date <- as.Date(matches$date)
        training <- matches[
          matches$date < xgelo_model_training_cutoff_date() &
            !is.na(matches$home_score) &
            !is.na(matches$away_score) &
            !is.na(matches$home_team_canonical) &
            !is.na(matches$away_team_canonical),
          ,
          drop = FALSE
        ]
        training$match_id <- make.unique(as.character(training$match_id), sep = "__")
        elo <- read.csv("data/processed/elo_ratings.csv", stringsAsFactors = FALSE)
        rolling <- if (file.exists("data/processed/rolling_form.csv")) read.csv("data/processed/rolling_form.csv", stringsAsFactors = FALSE) else NULL
        squad <- read.csv(transfermarkt_squad_strength_file, stringsAsFactors = FALSE)
        ability <- suppressWarnings(compute_goal_ability_features(training, matches))
        features <- build_forecast_feature_table(
          matches = training,
          elo_ratings = elo,
          rolling_form = rolling,
          squad_strength = squad,
          goal_ability = ability
        )
        assert_no_feature_leakage(features)
        validate_forecast_feature_evidence(
          features,
          read.csv("data/benchmark/phase09/feature_contract.csv", stringsAsFactors = FALSE),
          derived_mappings = c(
            elo_difference_for_team = "elo_diff",
            venue_advantage_for_team = "elo_diff"
          )
        )
        output_path <- "data/processed/goal_training_features_hybrid.csv"
        write.csv(features, output_path, row.names = FALSE)
        output_path
      }
    },
    format = "file"
  ),
  tar_target(
    home_goal_model_hybrid,
    {
      if (is.na(hybrid_goal_training_features_file) || !file.exists(hybrid_goal_training_features_file)) {
        NA_character_
      } else {
        train_home_goal_model(
          feature_table_path = hybrid_goal_training_features_file,
          model_path = "models/home_goal_model_hybrid.rds",
          predictors = hybrid_goal_predictors(),
          model_version = "hybrid"
        )
      }
    }
  ),
  tar_target(
    away_goal_model_hybrid,
    {
      if (is.na(hybrid_goal_training_features_file) || !file.exists(hybrid_goal_training_features_file)) {
        NA_character_
      } else {
        train_away_goal_model(
          feature_table_path = hybrid_goal_training_features_file,
          model_path = "models/away_goal_model_hybrid.rds",
          predictors = hybrid_goal_predictors(),
          model_version = "hybrid"
        )
      }
    }
  ),
  tar_target(
    xg_feature_usage_audit_file,
    {
      if (
        is.na(hybrid_goal_training_features_file) ||
          !file.exists(hybrid_goal_training_features_file) ||
          !file.exists("models/home_goal_model_hybrid.rds") ||
          !file.exists("models/away_goal_model_hybrid.rds")
      ) {
        NA_character_
      } else {
        audit_xg_feature_usage(
          feature_table = hybrid_goal_training_features_file,
          home_model = "models/home_goal_model_hybrid.rds",
          away_model = "models/away_goal_model_hybrid.rds",
          rolling_form = "data/processed/rolling_form.csv",
          forecast_features = if (file.exists("data/processed/worldcup_2026_forecast_features_hybrid.csv")) {
            "data/processed/worldcup_2026_forecast_features_hybrid.csv"
          } else {
            NULL
          },
          output_path = "data/processed/xg_feature_usage_audit.csv"
        )
        "data/processed/xg_feature_usage_audit.csv"
      }
    },
    format = "file"
  ),
  tar_target(
    worldcup_forecast_features_file,
    {
      if (is.na(transfermarkt_squad_strength_file) || !file.exists(transfermarkt_squad_strength_file)) {
        NA_character_
      } else {
        groups <- load_worldcup_2026_groups()
        fixtures <- make_worldcup_group_fixtures(groups)
        matches <- read.csv("data/processed/elo_matches.csv", stringsAsFactors = FALSE)
        elo <- read.csv("data/processed/elo_ratings.csv", stringsAsFactors = FALSE)
        rolling <- if (file.exists("data/processed/rolling_form.csv")) read.csv("data/processed/rolling_form.csv", stringsAsFactors = FALSE) else NULL
        squad <- read.csv(transfermarkt_squad_strength_file, stringsAsFactors = FALSE)
        features <- build_worldcup_forecast_feature_table(
          groups = groups,
          fixtures = fixtures,
          history_matches = matches,
          elo_ratings = elo,
          rolling_form = rolling,
          squad_strength = squad,
          feature_cutoff_date = xgelo_feature_cutoff_date(),
          output_path = "data/processed/worldcup_2026_forecast_features_hybrid.csv"
        )
        assert_worldcup_forecast_features(
          features,
          fixtures = fixtures,
          teams = groups$team,
          predictors = hybrid_goal_predictors(),
          cutoff_date = xgelo_feature_cutoff_date()
        )
        "data/processed/worldcup_2026_forecast_features_hybrid.csv"
      }
    },
    format = "file"
  ),
  tar_target(
    forecasts,
    {
      home_goal_model
      away_goal_model
      fixtures <- data.frame(
        home_team = c("Spain", "Germany", "France"),
        away_team = c("Italy", "Netherlands", "England"),
        date = as.Date(c("2026-06-10", "2026-06-11", "2026-06-12")),
        venue = c("home", "home", "neutral"),
        stringsAsFactors = FALSE
      )
      generate_batch_forecasts(fixtures)
    }
  ),
  tar_target(
    forecast_calibration,
    {
      forecasts
      calibrate_model(n_sample = 100, n_sim = 1000)
    }
  ),
  tar_target(
    euro2024_benchmark,
    {
      elo_ratings_file
      rolling_form_file
      transfermarkt_squad_strength_file
      run_euro2024_benchmark(output_dir = "outputs/benchmarks/euro2024_transfermarkt_regularized")
    }
  ),
  tar_target(
    validation,
    {
      forecast_calibration
      run_validation_checks()
    }
  ),
  tar_target(
    auc_chart,
    {
      xg_backtest
      generate_auc_chart()
    }
  ),
  tar_target(
    calibration_plots,
    {
      forecast_calibration
      xg_calibration
      run_calibration_plots()
    }
  ),
  tar_target(
    worldcup_dashboard_file,
    {
      phase12_approved_release
      elo_ratings_file
      dashboard <- build_worldcup_dashboard(
        n_match_sim = 5000,
        n_tournaments = 5000,
        feature_cutoff_date = xgelo_feature_cutoff_date(),
        release_root = "outputs/releases",
        approved_release = phase12_approved_release
      )
      dashboard$paths$html
    },
    format = "file"
  ),
  tar_target(
    worldcup_pages_file,
    {
      worldcup_dashboard_file
      publish_worldcup_dashboard_pages()
    },
    format = "file"
  ),
  tar_target(
    benchmark_phase09_registry_files,
    file.path("data/benchmark/phase09", c(
      "tournaments.csv", "fixtures.csv", "teams.csv", "formats.csv",
      "route_rules.csv", "corrections.csv", "boundaries.csv", "panels.csv",
      "panel_fixtures.csv", "model_registry.csv", "score_support_audit.csv",
      "feature_contract.csv", "seed_registry.csv", "promotion_protocol.json"
    )),
    format = "file"
  ),
  tar_target(
    benchmark_phase09_registries,
    {
      benchmark_phase09_registry_files
      registry_dir <- "data/benchmark/phase09"
      registries <- load_benchmark_registries(registry_dir)
      inputs <- benchmark_runner_load_inputs(registry_dir)
      protocol <- load_promotion_protocol(file.path(registry_dir, "promotion_protocol.json"))
      validate_promotion_protocol(protocol, registry_dir = registry_dir)
      list(registries = registries, inputs = inputs, protocol = protocol)
    }
  ),
  tar_target(
    benchmark_phase09_boundaries,
    {
      context <- benchmark_phase09_registries
      inventory <- benchmark_runner_boundary_inventory(context$registries$boundaries)
      validate_score_support_audit(
        context$inputs$score_support_audit,
        context$inputs$model_registry,
        inventory
      )
      list(context = context, boundary_inventory = inventory)
    }
  ),
  tar_target(
    benchmark_phase09_predictions,
    {
      execution <- benchmark_phase09_boundaries
      score_support_audit <- execution$context$inputs$score_support_audit
      selected_g <- unique(as.integer(score_support_audit$selected_g))
      feature_input <- hybrid_goal_training_features_file
      if (length(feature_input) != 1L || is.na(feature_input) || !file.exists(feature_input)) {
        stop("Phase 9 benchmark requires the canonical hybrid goal training feature file")
      }
      history <- read.csv(feature_input, stringsAsFactors = FALSE)
      validate_forecast_feature_evidence(
        history,
        execution$context$inputs$feature_contract,
        derived_mappings = c(
          elo_difference_for_team = "elo_diff",
          venue_advantage_for_team = "elo_diff"
        )
      )
      date_column <- if ("date" %in% names(history)) "date" else "actual_completion_date"
      history <- history[
        as.Date(history[[date_column]]) <= max(as.Date(execution$context$registries$fixtures$actual_completion_date)),
        , drop = FALSE
      ]
      guard_benchmark_purpose(history, "baseline_reproduction")
      bundle <- benchmark_default_execution_engine(
        history = history,
        registries = execution$context$registries,
        inputs = execution$context$inputs,
        boundary_inventory = execution$boundary_inventory,
        protocol = execution$context$protocol,
        run_id = "phase09-baselines-frozen",
        purpose = "baseline_reproduction",
        branch_order = execution$context$inputs$model_registry$model_id,
        selected_g = selected_g
      )
      additional_inputs <- benchmark_runner_additional_input_specs(
        "data/benchmark/phase09", feature_input
      )
      list(
        bundle = bundle, execution = execution,
        score_support_audit = score_support_audit,
        additional_inputs = additional_inputs
      )
    }
  ),
  tar_target(
    benchmark_phase09_stage_probabilities,
    {
      benchmark_phase09_predictions$bundle$feature_coverage
      benchmark_phase09_predictions$bundle$stage_probabilities
    }
  ),
  tar_target(
    benchmark_phase09_scores,
    {
      benchmark_phase09_predictions$bundle$fixture_predictions
      benchmark_phase09_predictions$bundle$score_distributions
      list(
        fixture_scores = benchmark_phase09_predictions$bundle$fixture_scores,
        benchmark_summaries = benchmark_phase09_predictions$bundle$benchmark_summaries
      )
    }
  ),
  tar_target(
    benchmark_phase09_comparisons,
    {
      benchmark_phase09_scores
      feature_coverage <- benchmark_phase09_predictions$bundle$feature_coverage
      list(
        paired_comparisons = benchmark_phase09_predictions$bundle$paired_comparisons,
        promotion_decisions = benchmark_phase09_predictions$bundle$promotion_decisions,
        feature_coverage = feature_coverage
      )
    }
  ),
  tar_target(
    benchmark_phase09_bundle_files,
    {
      benchmark_phase09_stage_probabilities
      benchmark_phase09_scores
      benchmark_phase09_comparisons
      execution <- benchmark_phase09_predictions$execution
      result <- write_rolling_benchmark_bundle(
        benchmark_phase09_predictions$bundle,
        "outputs/benchmarks/rolling_tournaments/phase09-baselines-frozen",
        execution$context$inputs$score_support_audit,
        execution$context$inputs$model_registry,
        execution$boundary_inventory,
        additional_inputs = benchmark_phase09_predictions$additional_inputs,
        panel_fixtures = execution$context$inputs$panel_fixtures,
        feature_contract = execution$context$inputs$feature_contract
      )
      unname(result$paths)
    },
    format = "file"
  ),
  tar_target(
    benchmark_phase10_registry_files,
    c(
      file.path("data/benchmark/phase10", c(
        "model_registry.csv", "feature_contract.csv", "tuning_editions.csv",
        "tuning_grid.csv", "ablation_registry.csv", "selection_protocol.json",
        "storage_preflight.csv", "glmnet_provenance.csv"
      )),
      file.path("data/benchmark/phase09", c(
        "tournaments.csv", "fixtures.csv", "teams.csv", "formats.csv",
        "route_rules.csv", "corrections.csv", "boundaries.csv", "panels.csv",
        "panel_fixtures.csv", "model_registry.csv", "score_support_audit.csv",
        "feature_contract.csv", "seed_registry.csv"
      )),
      file.path(
        "outputs/benchmarks/rolling_tournaments/phase09-baselines-frozen",
        c(
          "run_manifest.csv", "manifests/checksum_manifest.csv",
          "scores/fixture_scores.csv"
        )
      ),
      "data/processed/goal_training_features_hybrid.csv"
    ),
    format = "file"
  ),
  tar_target(
    benchmark_phase10_registries,
    {
      benchmark_phase10_registry_files
      phase09_dir <- "data/benchmark/phase09"
      phase10_dir <- "data/benchmark/phase10"
      environment <- require_challenger_environment(
        file.path(phase10_dir, "glmnet_provenance.csv")
      )
      protocol <- load_and_validate_challenger_protocol(phase10_dir)
      phase09_registries <- load_benchmark_registries(phase09_dir)
      phase09_inputs <- benchmark_runner_load_inputs(phase09_dir)
      parent <- load_phase09_parent_bundle(
        "outputs/benchmarks/rolling_tournaments/phase09-baselines-frozen"
      )
      feature_input <- "data/processed/goal_training_features_hybrid.csv"
      feature_input_sha256 <- benchmark_runner_file_sha256(feature_input)
      list(
        environment = environment, protocol = protocol,
        phase09_registries = phase09_registries, phase09_inputs = phase09_inputs,
        parent = parent, feature_input = feature_input,
        feature_input_sha256 = feature_input_sha256
      )
    }
  ),
  tar_target(
    benchmark_phase10_predictions,
    {
      context <- benchmark_phase10_registries
      history <- read.csv(context$feature_input, stringsAsFactors = FALSE)
      validate_forecast_feature_evidence(
        history, context$phase09_inputs$feature_contract,
        derived_mappings = c(
          elo_difference_for_team = "elo_diff",
          venue_advantage_for_team = "elo_diff"
        )
      )
      history <- .phase10_runner_prepare_history(history, context$protocol)
      date_column <- if ("date" %in% names(history)) "date" else "actual_completion_date"
      history <- history[
        as.Date(history[[date_column]]) <= max(as.Date(
          context$phase09_registries$fixtures$actual_completion_date
        )),
        , drop = FALSE
      ]
      guard_benchmark_purpose(history, "candidate_selection")
      tracks <- lapply(c("frozen", "updating"), function(track_id) {
        benchmark_runner_track_fixtures(
          context$phase09_registries$fixtures,
          context$phase09_registries$tournaments,
          context$phase09_registries$boundaries,
          context$phase09_registries$teams,
          history, track_id, context$phase09_inputs$feature_contract
        )
      })
      fixtures <- do.call(rbind, tracks)
      run_statistical_challenger_benchmark(
        history = history, fixtures = fixtures,
        seed_registry = context$phase09_inputs$seed_registry,
        synthetic = FALSE, publish = FALSE
      )
    }
  ),
  tar_target(
    benchmark_phase10_scores,
    {
      benchmark_phase10_predictions$fixture_predictions
      benchmark_phase10_predictions$score_distributions
      list(
        fixture_scores = benchmark_phase10_predictions$fixture_scores,
        benchmark_summaries = benchmark_phase10_predictions$benchmark_summaries
      )
    }
  ),
  tar_target(
    benchmark_phase10_comparisons,
    {
      benchmark_phase10_scores
      list(
        all_baseline_paired_comparisons =
          benchmark_phase10_predictions$all_baseline_paired_comparisons,
        shortlist = benchmark_phase10_predictions$shortlist
      )
    }
  ),
  tar_target(
    benchmark_phase10_bundle_files,
    {
      benchmark_phase10_comparisons
      write_statistical_challenger_bundle(
        benchmark_phase10_predictions,
        "outputs/benchmarks/rolling_tournaments/phase10-statistical-challengers"
      )
      unname(phase10_output_paths(
        "outputs/benchmarks/rolling_tournaments/phase10-statistical-challengers"
      ))
    },
    format = "file"
  ),
  tar_target(
    benchmark_phase11_registry_files,
    {
      phase11_dir <- "data/benchmark/phase11"
      phase09_dir <- "data/benchmark/phase09"
      phase10_dir <- "data/benchmark/phase10"
      phase09_output <- "outputs/benchmarks/rolling_tournaments/phase09-baselines-frozen"
      phase10_output <- "outputs/benchmarks/rolling_tournaments/phase10-statistical-challengers"
      phase11_protocol_files <- file.path(phase11_dir, c(
        "model_registry.csv", "feature_contract.csv", "context_ablation_registry.csv",
        "ranger_provenance.csv", "country_centroids.csv", "country_centroids_metadata.csv",
        "structural_sources.csv", "structural_sources_metadata.csv",
        "structural_sources_checksums.csv", "xg_gate_manifest.csv",
        "structural_prior_manifest.csv", "mode_registry.csv", "manual_market_manifest.csv"
      ))
      phase09_registry_files <- file.path(phase09_dir, c(
        "tournaments.csv", "fixtures.csv", "teams.csv", "formats.csv",
        "route_rules.csv", "corrections.csv", "boundaries.csv", "panels.csv",
        "panel_fixtures.csv", "model_registry.csv", "score_support_audit.csv",
        "feature_contract.csv", "seed_registry.csv"
      ))
      phase10_protocol_files <- file.path(phase10_dir, c(
        "model_registry.csv", "feature_contract.csv", "tuning_editions.csv",
        "tuning_grid.csv", "ablation_registry.csv", "selection_protocol.json",
        "storage_preflight.csv", "glmnet_provenance.csv"
      ))
      phase09_bundle_files <- file.path(phase09_output, c(
        "run_manifest.csv", "manifests/checksum_manifest.csv", "scores/fixture_scores.csv"
      ))
      phase10_bundle_files <- file.path(phase10_output, c(
        "run_manifest.csv", "manifests/checksum_manifest.csv", "manifests/model_manifests.csv",
        "manifests/feature_coverage.csv", "manifests/fold_tuning.csv",
        "predictions/fixture_predictions.csv", "predictions/score_distributions.csv",
        "scores/fixture_scores.csv", "scores/benchmark_summaries.csv",
        "comparisons/all_baseline_paired_comparisons.csv", "selection/shortlist.csv",
        "selection/statistical_challenger_report.md"
      ))
      optional_local <- c("data/processed/transfermarkt_squad_strength.csv")
      c(
        phase11_protocol_files, phase09_registry_files, phase10_protocol_files,
        phase09_bundle_files, phase10_bundle_files,
        "data/processed/elo_ratings.csv",
        "data/processed/goal_training_features_hybrid.csv",
        optional_local[file.exists(optional_local)]
      )
    },
    format = "file"
  ),
  tar_target(
    benchmark_phase11_registries,
    {
      phase11_library <- normalizePath("data/cache/phase11-library", mustWork = TRUE)
      .libPaths(unique(c(phase11_library, .libPaths())))
      benchmark_phase11_registry_files
      phase09_dir <- "data/benchmark/phase09"
      phase10_dir <- "data/benchmark/phase10"
      phase11_dir <- "data/benchmark/phase11"
      phase09_output <- "outputs/benchmarks/rolling_tournaments/phase09-baselines-frozen"
      phase10_output <- "outputs/benchmarks/rolling_tournaments/phase10-statistical-challengers"
      environment <- require_hybrid_environment(
        file.path(phase11_dir, "ranger_provenance.csv"), offline = TRUE
      )
      protocol <- load_and_validate_hybrid_protocol(phase11_dir)
      phase09_registries <- load_benchmark_registries(phase09_dir)
      phase09_inputs <- benchmark_runner_load_inputs(phase09_dir)
      phase09_parent <- load_phase09_parent_bundle(phase09_output)
      phase10_protocol <- load_and_validate_challenger_protocol(phase10_dir)
      phase10_validation <- validate_statistical_challenger_bundle(phase10_output)
      phase10_fixture_scores <- read.csv(
        file.path(phase10_output, "scores/fixture_scores.csv"),
        stringsAsFactors = FALSE, check.names = FALSE
      )
      phase10_comparisons <- read.csv(
        file.path(phase10_output, "comparisons/all_baseline_paired_comparisons.csv"),
        stringsAsFactors = FALSE, check.names = FALSE
      )
      phase10_shortlist <- read.csv(
        file.path(phase10_output, "selection/shortlist.csv"),
        stringsAsFactors = FALSE, check.names = FALSE
      )
      phase09_fixture_scores <- challenger_selection_scores(
        phase09_parent$fixture_scores_path,
        phase09_parent$fixture_scores_sha256
      )
      parent_paths <- hybrid_phase11_parent_paths()
      parent_hashes <- hybrid_phase11_parent_hashes(parent_paths)
      feature_input <- "data/processed/goal_training_features_hybrid.csv"
      list(
        environment = environment,
        protocol = protocol,
        phase09_registries = phase09_registries,
        phase09_inputs = phase09_inputs,
        phase09_parent = phase09_parent,
        phase09_fixture_scores = phase09_fixture_scores,
        phase10_protocol = phase10_protocol,
        phase10_validation = phase10_validation,
        phase10_fixture_scores = phase10_fixture_scores,
        phase10_comparisons = phase10_comparisons,
        phase10_shortlist = phase10_shortlist,
        feature_input = feature_input,
        feature_input_sha256 = benchmark_runner_file_sha256(feature_input),
        phase11_dir = phase11_dir,
        mode_registry = protocol$mode_registry,
        parent_paths = parent_paths,
        parent_hashes = parent_hashes,
        parent_graph_sha256 = challenger_selection_parent_graph_sha256(parent_hashes)
      )
    }
  ),
  tar_target(
    benchmark_phase11_predictions,
    {
      context <- benchmark_phase11_registries
      history <- read.csv(context$feature_input, stringsAsFactors = FALSE, check.names = FALSE)
      validate_forecast_feature_evidence(
        history, context$phase09_inputs$feature_contract,
        derived_mappings = c(
          elo_difference_for_team = "elo_diff",
          venue_advantage_for_team = "elo_diff"
        )
      )
      history <- .phase10_runner_prepare_history(history, context$phase10_protocol)
      history <- history[
        as.Date(history$date) <= max(as.Date(context$phase09_registries$fixtures$actual_completion_date)),
        , drop = FALSE
      ]
      guard_benchmark_purpose(history, "candidate_selection")
      tracks <- lapply(c("frozen", "updating"), function(track_id) {
        benchmark_runner_track_fixtures(
          context$phase09_registries$fixtures,
          context$phase09_registries$tournaments,
          context$phase09_registries$boundaries,
          context$phase09_registries$teams,
          history, track_id, context$phase09_inputs$feature_contract
        )
      })
      fixtures <- do.call(rbind, tracks)
      dynamic <- hybrid_prepare_dynamic_history_and_fixtures(history, fixtures)
      history <- dynamic$history
      dynamic_features <- setdiff(
        names(dynamic$fixtures),
        c("fixture_id", "actual_completion_date", "evidence_cutoff_exclusive", "home_team_id", "away_team_id")
      )
      for (column in dynamic_features) fixtures[[column]] <- dynamic$fixtures[[column]]
      baseline_ids <- c(
        context$phase09_parent$baseline_ids,
        as.character(context$phase10_shortlist$challenger_id)
      )
      run_hybrid_challenger_benchmark(
        history = history,
        fixtures = fixtures,
        seed_registry = context$phase09_inputs$seed_registry,
        candidate_order = hybrid_phase11_candidate_ids(context$protocol),
        run_id = "phase11-hybrid-challenger-benchmark",
        publish = FALSE,
        output_dir = "outputs/benchmarks/rolling_tournaments/phase11-hybrid-challengers",
        protocol = context$protocol,
        comparison_scores = rbind(context$phase09_fixture_scores, context$phase10_fixture_scores),
        comparison_tournaments = context$phase09_registries$tournaments,
        comparison_panel_fixtures = context$phase09_inputs$panel_fixtures,
        comparison_baseline_ids = baseline_ids,
        parent_hashes = context$parent_hashes,
        mode_registry = context$mode_registry,
        synthetic = FALSE
      )
    }
  ),
  tar_target(
    benchmark_phase11_scores,
    {
      benchmark_phase11_predictions$predictions
      benchmark_phase11_predictions$distributions
      list(
        fixture_scores = benchmark_phase11_predictions$scores,
        benchmark_summaries = benchmark_phase11_predictions$benchmark_summaries
      )
    }
  ),
  tar_target(
    benchmark_phase11_comparisons,
    {
      benchmark_phase11_scores
      list(
        all_baseline_paired_comparisons = benchmark_phase11_predictions$comparisons,
        hybrid_shortlist = benchmark_phase11_predictions$shortlist,
        candidate_evidence = benchmark_phase11_predictions$candidate_evidence,
        mode_companion_evidence = benchmark_phase11_predictions$mode_companion_evidence
      )
    }
  ),
  tar_target(
    benchmark_phase11_bundle_files,
    {
      benchmark_phase11_comparisons
      write_hybrid_challenger_bundle(
        benchmark_phase11_predictions,
        "outputs/benchmarks/rolling_tournaments/phase11-hybrid-challengers"
      )
      unname(hybrid_output_paths(
        "outputs/benchmarks/rolling_tournaments/phase11-hybrid-challengers"
      ))
    },
    format = "file"
  ),
  tar_target(
    phase12_calibration_recipe_file,
    "data/benchmark/phase12/calibration_recipe.json",
    format = "file"
  ),
  tar_target(
    phase12_freeze_manifest_file,
    {
      phase12_calibration_recipe_file
      benchmark_phase11_bundle_files
      path <- "data/benchmark/phase12/freeze_manifest.csv"
      validate_phase12_freeze_manifest(path)
      path
    },
    format = "file"
  ),
  tar_target(
    phase12_calibration_gate_files,
    {
      phase12_calibration_recipe_file
      phase12_freeze_manifest_file
      paths <- file.path(
        "outputs/benchmarks/rolling_tournaments/phase12-calibration-release/calibration",
        c("calibration_gate.csv", "calibrators.rds", "inner_oof_predictions.csv")
      )
      if (any(!file.exists(paths))) stop("Phase 12 calibration gate artifacts are incomplete", call. = FALSE)
      paths
    },
    format = "file"
  ),
  tar_target(
    phase12_final_fit_manifest_file,
    {
      phase12_calibration_gate_files
      phase12_freeze_manifest_file
      path <- "outputs/benchmarks/rolling_tournaments/phase12-calibration-release/final_evaluation/final_fit/final_fit_manifest.csv"
      if (!file.exists(path)) stop("Phase 12 final-fit manifest is missing", call. = FALSE)
      validate_phase12_final_fit_manifest(path)
      path
    },
    format = "file"
  ),
  tar_target(
    phase12_final_evaluation_approval,
    {
      phase12_final_fit_manifest_file
      phase12_calibration_gate_files
      phase12_freeze_manifest_file
      approval_state <- Sys.getenv("XGELO_PHASE12_APPROVAL_STATE", unset = "pending")
      preflight <- phase12_preflight_final_evaluation(
        freeze_manifest = phase12_freeze_manifest_file,
        calibration_gate = phase12_calibration_gate_files[[1L]],
        final_state = list(
          approval_state = approval_state,
          holdout_state = "unopened",
          label_path = phase12_final_evaluation_allowlisted_label_path()
        ),
        protocol = "data/benchmark/phase09/promotion_protocol.json"
      )
      if (!isTRUE(preflight$can_open)) stop("Phase 12 final-label approval is pending", call. = FALSE)
      list(approval_state = approval_state, preflight = preflight)
    }
  ),
  tar_target(
    phase12_final_labels,
    {
      phase12_final_evaluation_approval
      label_path <- phase12_final_evaluation_allowlisted_label_path()
      output_path <- "outputs/benchmarks/rolling_tournaments/phase12-calibration-release/final_evaluation/labels.csv"
      if (!file.exists(output_path)) {
        opened <- phase12_open_final_labels(
          label_path = label_path,
          expected_source_sha256 = "7dd366f457460c435ca3b8bdf9a456cc85903ee639d31f29bbd9c62ff604e1dc",
          approval_state = "approved"
        )
        phase12_final_evaluation_write_once(opened$data, output_path, "Phase 12 copied labels")
      }
      output_path
    },
    format = "file"
  ),
  tar_target(
    phase12_final_evaluation_manifest_file,
    {
      phase12_final_labels
      path <- "outputs/benchmarks/rolling_tournaments/phase12-calibration-release/manifests/final_evaluation_manifest.csv"
      validate_phase12_final_evaluation_manifest(path)
      path
    },
    format = "file"
  ),
  tar_target(
    phase12_promotion_report_file,
    {
      phase12_final_evaluation_manifest_file
      path <- "outputs/benchmarks/rolling_tournaments/phase12-calibration-release/manifests/promotion_report.csv"
      if (!file.exists(path)) stop("Phase 12 promotion report is missing", call. = FALSE)
      path
    },
    format = "file"
  ),
  tar_target(
    phase12_release_bundle_files,
    {
      phase12_final_evaluation_manifest_file
      phase12_promotion_report_file
      phase12_freeze_manifest_file
      phase12_calibration_gate_files
      benchmark_phase11_bundle_files
      root <- "outputs/releases"
      files <- list.files(root, recursive = TRUE, full.names = TRUE, all.files = FALSE)
      files <- files[!dir.exists(files)]
      if (!length(files)) stop("Phase 12 approved release bundle is missing", call. = FALSE)
      release_manifests <- files[basename(files) == "release_manifest.csv"]
      if (length(release_manifests) != 1L) stop("Phase 12 release bundle resolution is ambiguous", call. = FALSE)
      validate_phase12_complete_release_bundle(dirname(release_manifests[[1L]]))
      files
    },
    format = "file"
  ),
  tar_target(
    phase12_approved_release,
    {
      phase12_release_bundle_files
      resolve_phase12_approved_release("outputs/releases")
    }
  ),
  tar_target(
    worldcup_retrospective_ledger_bundle,
    write_forecast_ledger_bundle(
      source_ref = "HEAD",
      output_dir = "outputs/evaluation/wc2026"
    )
  ),
  tar_target(
    worldcup_retrospective_score_files,
    {
      bundle <- worldcup_retrospective_ledger_bundle
      output_dir <- "outputs/evaluation/wc2026"
      distributions <- readRDS(file.path(output_dir, "selected_distributions.rds"))
      scores <- score_worldcup_matches(bundle$selected, distributions$scorelines)
      aggregates <- aggregate_worldcup_scores(scores)
      calibration <- make_calibration_bins(bundle$selected)
      advancement <- score_knockout_advancement(bundle$selected)
      anchors <- select_stage_reach_anchors(bundle$selected, distributions$stage, bundle$fixtures)
      stages <- score_stage_reach(anchors, distributions$stage, bundle$fixtures)
      write_worldcup_score_bundle(scores, aggregates, calibration, advancement, stages, output_dir)
      file.path(output_dir, c(
        "match_scores.csv", "aggregate_scores.csv", "calibration_bins.csv",
        "advancement_scores.csv", "stage_reach_scores.csv", "score_manifest.csv"
      ))
    },
    format = "file"
  ),
  tar_target(
    worldcup_retrospective_figure_files,
    {
      worldcup_retrospective_score_files
      generate_worldcup_retrospective_figures("outputs/evaluation/wc2026")
    },
    format = "file"
  ),
  tar_target(
    worldcup_retrospective_report_file,
    {
      worldcup_retrospective_figure_files
      output_dir <- normalizePath("outputs/evaluation/wc2026")
      output_path <- file.path(output_dir, "worldcup_2026_retrospective.html")
      rmarkdown::render(
        "notebooks/worldcup_2026_retrospective.Rmd",
        output_file = basename(output_path), output_dir = dirname(output_path),
        params = list(output_dir = output_dir),
        envir = new.env(parent = globalenv()), quiet = TRUE
      )
      output_path
    },
    format = "file"
  ),
  tar_target(
    club_history_pointer_file,
    "data/club/history_current.json",
    format = "file"
  ),
  tar_target(
    club_history_generation_files,
    phase19_targets_file_inventory(
      "data/club/history_generations",
      list.files("data/club/history_generations", recursive = TRUE,
                 full.names = FALSE)
    ),
    format = "file"
  ),
  tar_target(
    club_history_authority,
    {
      club_history_pointer_file
      club_history_generation_files
      phase19_targets_state(
        phase19_load_club_training_snapshot,
        "no_accepted_club_history"
      )
    }
  ),
  tar_target(
    club_current_ucl_source_file,
    "data/competition/registries/ucl_source_current.json",
    format = "file"
  ),
  tar_target(
    club_identity_registry_files,
    phase19_targets_file_inventory(
      "data/club/registries",
      list.files("data/club/registries", full.names = FALSE)
    ),
    format = "file"
  ),
  tar_target(
    club_current_ucl_authority,
    {
      club_current_ucl_source_file
      club_identity_registry_files
      phase19_targets_state(
        phase19_load_current_ucl_club_snapshot,
        "no_accepted_current_ucl"
      )
    }
  ),
  tar_target(
    club_identity_authority,
    {
      club_current_ucl_authority
      phase19_targets_identity_state(club_current_ucl_authority)
    }
  ),
  tar_target(
    club_policy_review_files,
    phase19_targets_file_inventory(
      "data/club/model_protocol",
      c("policy_review.json", "calibration_recipe.json", "candidate_registry.csv",
        "feature_contract.csv", "gate_registry.csv", "seed_registry.csv")
    ) |> c("data/club/production_protocol/production_recipe_v2.json"),
    format = "file"
  ),
  tar_target(
    club_fold_registry_file,
    phase19_targets_fold_files("registry"),
    format = "file"
  ),
  tar_target(
    club_fold_review_file,
    phase19_targets_fold_files("review"),
    format = "file"
  ),
  tar_target(
    club_protocol_authority,
    {
      club_history_authority
      club_current_ucl_authority
      club_identity_authority
      club_policy_review_files
      club_fold_registry_file
      club_fold_review_file
      phase19_targets_protocol_state(
        club_history_authority, club_current_ucl_authority,
        club_identity_authority, club_policy_review_files
      )
    }
  ),
  tar_target(
    club_fold_authority,
    {
      club_history_authority
      club_current_ucl_authority
      club_identity_authority
      club_protocol_authority
      club_fold_registry_file
      club_fold_review_file
      phase19_targets_fold_state(
        club_history_authority, club_current_ucl_authority,
        club_identity_authority, club_protocol_authority,
        club_fold_registry_file, club_fold_review_file
      )
    }
  ),
  tar_target(
    club_current_roster_authority,
    phase19_targets_roster_state(club_current_ucl_authority)
  ),
  tar_target(
    club_production_execution,
    {
      club_policy_review_files
      club_fold_registry_file
      club_fold_review_file
      phase19_targets_production_state(club_history_authority,club_current_roster_authority,
        club_protocol_authority,club_fold_authority)
    }
  ),
  tar_target(
    club_rating_replay,
    {
      club_protocol_authority
      phase19_targets_production_projection(club_production_execution,"rating")
    }
  ),
  tar_target(
    club_model_candidates,
    {
      club_rating_replay
      phase19_targets_production_projection(club_production_execution,"candidates")
    }
  ),
  tar_target(
    club_fold_predictions,
    {
      club_model_candidates
      club_fold_authority
      phase19_targets_production_projection(club_production_execution,"predictions")
    }
  ),
  tar_target(
    club_fold_scores,
    {
      club_fold_predictions
      phase19_targets_production_projection(club_production_execution,"scores")
    }
  ),
  tar_target(
    club_evaluation_set,
    {
      club_fold_scores
      phase19_targets_production_projection(club_production_execution,"evaluation")
    }
  ),
  tar_target(
    club_promotion_decision,
    {
      club_evaluation_set
      phase19_targets_production_projection(club_production_execution,"decision")
    }
  ),
  tar_target(
    club_release_state,
    {
      club_promotion_decision
      phase19_targets_production_projection(club_production_execution,"release")
    }
  ),
  tar_target(
    club_selector_state,
    {
      club_release_state
      reason<-phase19_targets_first_blocked(club_release_state)
      if(nzchar(reason))phase19_targets_blocked(reason)else {
        resolved<-phase19_resolve_production_club_release()
        list(status="ready",reason_code="",forecast_domain="club",authority_mode="production",fixture_authority=FALSE,
          production_eligible=TRUE,release_id=resolved$release_id,
          selector_path=file.path(phase19_club_release_production_root(),"approved_release.csv"),
          selector=resolved$selector)
      }
    }
  ),
  tar_target(
    club_protocol_artifact_file,
    {
      club_protocol_authority
      club_fold_authority
      club_protocol_state_path <- if(identical(club_fold_authority$status,"ready")) {
        file.path(phase19_club_fold_runtime_root(),"protocol_current.json")
      } else "data/club/model_protocol/protocol_state.json"
      if (!file.exists(club_protocol_state_path)) {
        stop("Phase 19 protocol artifact is missing", call. = FALSE)
      }
      club_protocol_state_path
    },
    format = "file"
  ),
  tar_target(
    club_evaluation_artifact_files,
    {
      club_evaluation_set
      if (identical(club_evaluation_set$status, "blocked")) character() else {
        unname(club_evaluation_set$artifact_files)
      }
    },
    format = "file"
  ),
  tar_target(
    club_release_artifact_files,
    {
      club_release_state
      if (identical(club_release_state$status, "blocked")) character() else {
        unname(club_release_state$artifact_files)
      }
    },
    format = "file"
  ),
  tar_target(
    club_selector_file,
    {
      club_selector_state
      if (identical(club_selector_state$status, "blocked")) character() else {
        club_selector_state$selector_path
      }
    },
    format = "file"
  ),

  # Phase 20 UCL target namespace (exact v2 registry: fourteen targets/fourteen edges).
  # One current fixed-root execution; every old coherent name is a plain projection.
  tar_target(
    ucl20_input_inventory,
    phase20_ucl_target_inventory(),
    packages = character(), cue = targets::tar_cue(mode = "always")
  ),
  tar_target(
    ucl20_input_files,
    ucl20_input_inventory$files,
    format = "file", packages = character()
  ),
  tar_target(
    ucl20_information_cutoff,
    phase20_ucl_target_cutoff(),
    packages = character(), cue = targets::tar_cue(mode = "always")
  ),
  tar_target(
    ucl20_execution,
    phase20_ucl_target_execute(ucl20_input_inventory, ucl20_input_files, ucl20_information_cutoff),
    packages = character()
  ),
  tar_target(
    ucl20_accepted_source,
    phase20_ucl_target_project(ucl20_execution, "ucl20_accepted_source"),
    packages = character()
  ),
  tar_target(
    ucl20_rules_evidence,
    phase20_ucl_target_project(ucl20_execution, "ucl20_rules_evidence"),
    packages = character()
  ),
  tar_target(
    ucl20_state,
    phase20_ucl_target_project(ucl20_execution, "ucl20_state"),
    packages = character()
  ),
  tar_target(
    ucl20_forecast_ledger,
    phase20_ucl_target_project(ucl20_execution, "ucl20_forecast_ledger"),
    packages = character()
  ),
  tar_target(
    ucl20_league_simulation,
    phase20_ucl_target_project(ucl20_execution, "ucl20_league_simulation"),
    packages = character()
  ),
  tar_target(
    ucl20_knockout_paths,
    phase20_ucl_target_project(ucl20_execution, "ucl20_knockout_paths"),
    packages = character()
  ),
  tar_target(
    ucl20_stage_events,
    phase20_ucl_target_project(ucl20_execution, "ucl20_stage_events"),
    packages = character()
  ),
  tar_target(
    ucl20_outcome_candidate,
    phase20_ucl_target_project(ucl20_execution, "ucl20_outcome_candidate"),
    packages = character()
  ),
  tar_target(
    ucl20_outcome_manifest,
    phase20_ucl_target_project(ucl20_execution, "ucl20_outcome_manifest"),
    packages = character()
  ),
  tar_target(
    ucl20_build_status,
    phase20_ucl_target_project(ucl20_execution, "ucl20_build_status"),
    packages = character()
  )
)
