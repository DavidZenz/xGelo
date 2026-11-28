#!/usr/bin/env Rscript
# Read accepted inputs, run one scale, validate a candidate, write only compact
# measurements. Run each count in a fresh process under /usr/bin/time -l for RSS.
# Usage: Rscript scripts/benchmark_nations_league_scale.R ROOT COUNT [CACHE_DIR] [WORKERS]
benchmark_started <- proc.time()[["elapsed"]]
args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 2L) stop("Usage: benchmark_nations_league_scale.R ROOT COUNT [CACHE_DIR] [WORKERS]")
asset_root <- normalizePath(args[[1L]], mustWork = TRUE)
count <- suppressWarnings(as.integer(args[[2L]]))
if (length(count) != 1L || is.na(count) || count < 1L) stop("COUNT must be positive")
cache_dir <- if (length(args) >= 3L) args[[3L]] else tempdir()
workers <- if (length(args) >= 4L) as.integer(args[[4L]]) else 4L
dir.create(cache_dir, recursive = TRUE, showWarnings = FALSE)
# The production entrypoint recognizes --file. Mask it during source so this
# diagnostic cannot accidentally invoke its CLI or durable write mode.
entry <- new.env(parent = .GlobalEnv)
entry$commandArgs <- function(trailingOnly = FALSE) character()
sys.source("scripts/build_nations_league_outcomes.R", envir = entry)
# Always revalidate accepted inputs. Cache only the expensive pairwise forecast
# handoff, bound to its complete accepted inputs and local implementation bytes.
loaded <- entry$phase15_nl_default_inputs(project_root = asset_root)
repository_identity <- get("simulation_repository_identity", envir = entry, inherits = TRUE)
repository <- repository_identity(".")
frozen_implementation <- digest::digest(repository, algo = "sha256")
cache_key <- digest::digest(list(loaded, frozen_implementation), algo = "sha256")
inputs_path <- file.path(cache_dir, paste0("inputs-", cache_key, ".rds"))
if (file.exists(inputs_path)) {
  inputs <- readRDS(inputs_path)
} else {
  inputs <- entry$phase15_nl_simulation_inputs(loaded, list(simulations = count, seed = 15017L, workers = workers))
  get("simulation_atomic_rds", envir = entry, inherits = TRUE)(inputs, inputs_path)
}
inputs$simulation_count <- count
inputs$workers <- workers
simulation_code_sha256 <- unname(repository[["R/competition/uefa_nations_league_simulation.R"]])
execution_code_sha256 <- unname(repository[["R/common/simulation_execution.R"]])
state <- loaded$state_bundle
cat(sprintf("accepted_source=%s state_manifest=%s count=%d seed=15017 workers=%d\n",
  state$source_bundle_id, state$state_manifest_sha256, count, workers)); flush.console()
message("simulation_phase phase=preparation_complete")
gc(reset = TRUE)
preparation_seconds <- proc.time()[["elapsed"]] - benchmark_started
execution_started <- simulation_seconds <- NA_real_
phase_progress <- function(event) {
  if (is.na(execution_started)) execution_started <<- proc.time()[["elapsed"]]
  if (event$phase == "aggregation") simulation_seconds <<- event$elapsed_seconds
  message(sprintf("simulation_progress phase=%s completed=%d committed=%d total=%d elapsed_seconds=%.3f remaining_seconds=%.3f workers=%d",
    event$phase, event$completed, event$committed, event$total, event$elapsed_seconds, event$estimated_remaining_seconds, event$workers))
}
profile <- Sys.getenv("NL_BENCH_PROFILE")
if (nzchar(profile)) Rprof(profile)
simulation_started <- proc.time()[["elapsed"]]
inputs$progress <- phase_progress
inputs$batch_size <- 32L
inputs$execution_mode <- "stream"
inputs$run_dir <- file.path(cache_dir, paste0("run-", count))
inputs$resume <- identical(Sys.getenv("XGELO_SIM_RESUME"), "1")
inputs$chunk_size <- 256L
elapsed <- system.time(simulation <- do.call(entry$uefa_nl_run_simulation, inputs), gcFirst = FALSE)
simulation_setup_seconds <- execution_started - simulation_started
aggregation_seconds <- elapsed[["elapsed"]] - simulation_setup_seconds - simulation_seconds
if (nzchar(profile)) Rprof(NULL)
heap <- gc()
peak_parent_r_heap_bytes <- sum(heap[, "max used"] * c(56, 8))
cat(sprintf("simulation_elapsed_seconds=%.3f simulation_object_bytes=%.0f\n",
  elapsed[["elapsed"]], as.numeric(object.size(simulation)))); flush.console()
message("simulation_phase phase=validation")
candidate_time <- system.time(candidate <-
  entry$phase15_nl_build_candidate(loaded, NULL, simulation_override = simulation)$candidate,
  gcFirst = FALSE)
rows <- lapply(names(candidate$artifacts), function(name) data.frame(
  artifact = name, rows = nrow(candidate$artifacts[[name]]),
  bytes = length(entry$phase15_nl_csv_bytes(candidate$artifacts[[name]]))))
sizes <- do.call(rbind, rows)
write.csv(sizes, file.path(cache_dir, paste0("artifacts-", count, ".csv")), row.names = FALSE)
measurement <- data.frame(simulations = count, seed = 15017L, workers = workers,
  source_bundle_id = state$source_bundle_id, state_manifest_sha256 = state$state_manifest_sha256,
  simulation_code_sha256 = simulation_code_sha256,
  execution_code_sha256 = execution_code_sha256,
  reducer_code_sha256 = unname(repository[["R/competition/uefa_nations_league_streaming.R"]]),
  implementation_sha256 = frozen_implementation,
  execution_mode = "stream", trace_bytes = sum(file.info(list.files(attr(simulation, "trace_store")$run_dir, recursive = TRUE, full.names = TRUE))$size),
  elapsed_seconds = elapsed[["elapsed"]], candidate_seconds = candidate_time[["elapsed"]],
  preparation_seconds = preparation_seconds + simulation_setup_seconds,
  simulation_seconds = simulation_seconds, aggregation_seconds = aggregation_seconds,
  simulation_object_bytes = as.numeric(object.size(simulation)),
  peak_parent_r_heap_bytes = peak_parent_r_heap_bytes,
  artifact_bytes = sum(sizes$bytes), validated = TRUE,
  output_sha256 = entry$uefa_nl_sim_hash_data(simulation$output_hashes))
write.csv(measurement, file.path(cache_dir, paste0("measurement-", count, ".csv")), row.names = FALSE)
print(measurement, row.names = FALSE)
