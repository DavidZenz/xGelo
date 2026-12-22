#!/usr/bin/env Rscript

# Fixed-root construction for the approved CL refresh lane. Diagnostic JSON is
# never source/model authority; publication must re-resolve the fixed R reader.
.ucl_refresh_script <- local({
  name <- "refresh_ucl_outcomes.R"
  candidates <- character()
  for (frame in rev(sys.frames())) for (field in c("ofile", "file")) {
    if (!base::exists(field, frame, inherits = FALSE)) next
    path <- get(field, frame, inherits = FALSE)
    if (!is.character(path) || length(path) != 1L || is.na(path) || basename(path) != name) next
    if (!grepl("^/", path) && base::exists("owd", frame, inherits = FALSE))
      candidates <- c(candidates, file.path(get("owd", frame, inherits = FALSE), path))
    candidates <- c(candidates, path)
  }
  direct <- gsub("~+~", " ", sub("^--file=", "", commandArgs(FALSE)[startsWith(commandArgs(FALSE), "--file=")]), fixed = TRUE)
  candidates <- c(candidates, direct[basename(direct) == name])
  candidates <- candidates[file.exists(candidates)]
  if (!length(candidates)) stop("Cannot locate the fixed CL refresh script", call. = FALSE)
  normalizePath(candidates[[1L]], winslash = "/", mustWork = TRUE)
})
.ucl_refresh_root <- normalizePath(file.path(dirname(.ucl_refresh_script), ".."), winslash = "/", mustWork = TRUE)
if (!identical(.ucl_refresh_script, file.path(.ucl_refresh_root, "scripts/refresh_ucl_outcomes.R")))
  stop("Invalid fixed CL refresh script location", call. = FALSE)

ucl_refresh_parse_controls <- function(args) {
  if (length(args) > 1L || (length(args) && !grepl("^--simulations=[0-9]+$", args[[1L]])))
    stop("Use refresh_ucl_outcomes.R [--simulations=10000]", call. = FALSE)
  text <- if (length(args)) sub("^--simulations=", "", args[[1L]]) else "10000"
  n <- suppressWarnings(as.integer(text))
  if (is.na(n) || n < 9600L || n > 100000L || !identical(as.character(n), text))
    stop("CL production requires an integer simulation count from 9600 to 100000", call. = FALSE)
  list(simulations = n, seed = 20260921L)
}
.ucl_refresh_facade <- function() {
  path <- file.path(.ucl_refresh_root, "R/competition/ucl_production_runtime.R")
  if (!file.exists(path) || nzchar(Sys.readlink(path))) stop("Fixed CL runtime is unavailable", call. = FALSE)
  env <- new.env(parent = baseenv())
  sys.source(path, env)
  env
}
.ucl_refresh_now <- function() format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
.ucl_refresh_linked <- function(path) {
  link <- Sys.readlink(path)
  length(link) == 1L && !is.na(link) && nzchar(link)
}
.ucl_refresh_write_report <- function(report) {
  paths <- file.path(.ucl_refresh_root, c("outputs", "outputs/competition", "outputs/competition/ucl_2026_27"))
  if (any(vapply(paths, .ucl_refresh_linked, logical(1))))
    stop("CL diagnostic directory must not be a symlink", call. = FALSE)
  out <- paths[[3L]]
  dir.create(out, recursive = TRUE, showWarnings = FALSE)
  target <- file.path(out, "refresh_build_status.json")
  if (.ucl_refresh_linked(target)) stop("CL diagnostic target must not be a symlink", call. = FALSE)
  stage <- tempfile(".cl-build-status-", tmpdir = out)
  on.exit(unlink(stage), add = TRUE)
  jsonlite::write_json(report, stage, auto_unbox = TRUE, null = "null", na = "null", pretty = TRUE)
  restored <- jsonlite::read_json(stage, simplifyVector = FALSE)
  canonical <- function(value) as.character(jsonlite::toJSON(value, auto_unbox = TRUE,
    null = "null", na = "null", digits = 16))
  if (!identical(canonical(report), canonical(restored)) || !file.rename(stage, target))
    stop("Could not install the CL build diagnostic", call. = FALSE)
  invisible(report)
}

ucl_refresh_build_main <- function(args = commandArgs(trailingOnly = TRUE)) {
  controls <- ucl_refresh_parse_controls(args)
  cutoff <- .ucl_refresh_now()
  report <- list(schema_version = "ucl-refresh-build-report-v1", edition_id = "ucl_2026_27",
    diagnostic_only = TRUE, status = "failed", reason_codes = list("runtime_or_validation_failure"),
    requested_simulations = controls$simulations, seed = controls$seed,
    requested_cutoff_utc = cutoff, completed_at_utc = NULL,
    publication_manifest_sha256 = NULL, source_bundle_sha256 = NULL,
    model_release_id = NULL, forecast_authority_granted = FALSE)
  report <- tryCatch({
    facade <- .ucl_refresh_facade()
    on.exit(if (base::exists(".ucl_runtime_cache", facade, inherits = FALSE))
      rm(list = ls(facade$.ucl_runtime_cache, all.names = TRUE), envir = facade$.ucl_runtime_cache), add = TRUE)
    result <- facade$ucl_build_production_outcomes(simulations = controls$simulations,
      seed = controls$seed, information_cutoff_utc = cutoff, write = TRUE)
    namespace <- facade$.ucl_runtime_load()
    valid <- facade$.ucl_runtime_in_project(function() namespace$phase20_ucl_runtime$ucl_live_validate_result(result))
    if (!isTRUE(valid) || !identical(result$information_cutoff_utc, cutoff)) {
      details <- unique(as.character(c(result$failures, result$unexpected_failures)))
      details <- details[!is.na(details) & nzchar(details)]
      stop(paste0("Fixed CL builder result did not validate at its requested cutoff",
        if (length(details)) paste0(". Builder details: ", substr(paste(details, collapse = "; "), 1L, 2000L)) else ""), call. = FALSE)
    }
    if (isTRUE(result$production_eligible)) {
      read <- facade$ucl_read_production_outcomes()
      if (!identical(read$status, "available") || !isTRUE(read$production_eligible)) {
        reason <- read$reason_code
        if (!is.character(reason) || length(reason) != 1L || is.na(reason) ||
            !grepl("^[A-Za-z0-9_:-]{1,128}$", reason)) reason <- "reader_unavailable"
        report$reason_codes <- list(reason)
        stop("Independent CL read rejected the generation (", reason, ")", call. = FALSE)
      }
      if (!isTRUE(facade$ucl_validate_production_outcome_read_result(read)) ||
          !identical(read$publication, result$publication) ||
          !identical(read$information_cutoff_utc, cutoff) ||
          read$tables$simulation_metadata$simulation_count[[1L]] != controls$simulations ||
          read$tables$simulation_metadata$seed[[1L]] != controls$seed)
        stop("Freshly written CL outcomes did not pass the independent fixed read", call. = FALSE)
      report$status <- "available"; report$reason_codes <- list()
      report$publication_manifest_sha256 <- read$publication$publication_manifest_sha256
      report$source_bundle_sha256 <- read$publication$source_bundle_sha256
      report$model_release_id <- read$publication$model_release_id
    } else {
      reasons <- unique(as.character(result$blocked_reason_codes))
      if (!length(reasons) || length(reasons) > 32L || anyNA(reasons) ||
          any(!grepl("^[A-Za-z0-9_:-]{1,128}$", reasons))) stop("CL blocked reasons are invalid", call. = FALSE)
      report$status <- "blocked"; report$reason_codes <- as.list(reasons)
    }
    report
  }, error = function(error) {
    message("CL refresh construction failed: ", conditionMessage(error))
    report
  })
  report$completed_at_utc <- .ucl_refresh_now()
  .ucl_refresh_write_report(report)
  cat("UCL_REFRESH_OUTCOMES status=", report$status, " simulations=", controls$simulations,
    " reason=", paste(unlist(report$reason_codes), collapse = ";"), "\n", sep = "")
  invisible(report)
}

if (sys.nframe() == 0L) {
  parsed <- tryCatch(ucl_refresh_parse_controls(commandArgs(trailingOnly = TRUE)), error = function(error) error)
  if (inherits(parsed, "error")) { message(conditionMessage(parsed)); quit(status = 2L) }
  result <- ucl_refresh_build_main()
  quit(status = if (identical(result$status, "failed")) 1L else 0L)
}
