# Read-only sensitivity check. Run from the repository root with the frozen
# Phase 09 predictions available. Never fit a model or write release evidence.
set.seed(16017L)
source("tests/testthat/helper_phase14_calibration_remediation_acceptance.R")
root <- getwd()
reference <- reference_phase14_panel(root)
source("R/competition/forecast_layer.R")
release <- euro_resolve_approved_release()
base <- "outputs/benchmarks/rolling_tournaments"
frozen <- file.path(base, "phase09-baselines-frozen")
revision <- file.path(base, "phase14-incumbent-calibration-remediation-v2")
protocol_path <- "data/benchmark/phase09/promotion_protocol.json"
manifest <- reference_phase14_read_csv(file.path(revision, "calibration_revision_manifest.csv"))
hash <- function(path) digest::digest(file = path, algo = "sha256")
stopifnot(nrow(manifest) == 1L, release$support_max == 80L,
  identical(hash(protocol_path), manifest$protocol_sha256),
  identical(hash(file.path(frozen, "predictions/fixture_predictions.csv")), manifest$source_predictions_file_sha256),
  identical(manifest$calibration_gate_sha256, release$calibrator_identity$calibration_gate_sha256))
protocol <- jsonlite::fromJSON(protocol_path, simplifyVector = FALSE)
read_revision <- function(name) {
  path <- file.path(revision, paste0(name, ".csv"))
  stopifnot(identical(hash(path), manifest[[paste0(name, "_sha256")]]))
  reference_phase14_read_csv(path)
}

panel <- reference$panel
calibrated <- read_revision("calibrated_predictions")
folds <- read_revision("outer_fold_fits")
gate <- read_revision("calibration_gate")
stopifnot(nrow(panel) == 630L, nrow(calibrated) == 630L, nrow(folds) == 12L,
  setequal(folds$outer_edition_id, panel$edition_id), !anyDuplicated(calibrated$fixture_id))
calibrated <- calibrated[match(panel$fixture_id, calibrated$fixture_id), ]
stopifnot(identical(calibrated$fixture_id, panel$fixture_id))
reference_phase14_compare_gate(gate, reference_phase14_score_decision(panel, calibrated, root, protocol))

# Stream the large ten-track file, retaining just the original updating
# incumbent grids. Check their exact inventory before extending any of them.
read_grids <- function() {
  inventory <- read.csv(file.path(frozen, "manifests/checksum_manifest.csv"))
  expected <- inventory[inventory$artifact == "score_distributions", ]
  path <- file.path(frozen, "predictions/score_distributions.csv")
  stopifnot(nrow(expected) == 1L, identical(hash(path), expected$sha256))
  input <- file(path, open = "rt")
  on.exit(close(input))
  tmp <- tempfile(fileext = ".csv")
  on.exit(unlink(tmp), add = TRUE)
  output <- file(tmp, open = "wt")
  tryCatch({
    writeLines(readLines(input, n = 1L), output)
    repeat {
      block <- readLines(input, n = 50000L)
      if (!length(block)) break
      writeLines(block[startsWith(block, '"open_nb_incumbent__updating__')], output)
    }
  }, finally = close(output))
  d <- read.csv(tmp, stringsAsFactors = FALSE)
  stopifnot(nrow(d) == nrow(panel) * 1681L,
    setequal(unique(d$score_distribution_id), panel$score_distribution_id))
  split(d, d$score_distribution_id)
}

# In a negative binomial distribution, (k + 1) P(k + 1) / P(k) is affine
# in k. The normalizer cancels, so we can recover the *original fold's*
# probabilities from its archived margins without using any match result.
extend_margin <- function(x) {
  intercept <- x[2L] / x[1L]
  slope <- 2 * x[3L] / x[2L] - intercept
  stopifnot(intercept > 0, slope > 0, slope < 1)
  y <- x[1L] * cumprod(c(1, (intercept + slope * (0:79)) / (1:80)))
  stopifnot(max(abs(y[1:41] - x)) < 1e-13)
  tail <- pnbinom(80L, size = intercept / slope, prob = 1 - slope, lower.tail = FALSE)
  list(p = y / sum(y), tail = tail)
}

raw <- c("p_home", "p_draw", "p_away")
adjusted <- paste0(raw, "_calibrated")
markets <- function(m) c(sum(m[lower.tri(m)]), sum(diag(m)), sum(m[upper.tri(m)]))
grids <- read_grids()
expanded <- t(vapply(seq_len(nrow(panel)), function(i) {
  id <- panel$score_distribution_id[i]
  d <- grids[[id]]
  validate_benchmark_score_distributions(d, id, 40L)
  original <- matrix(0, 41L, 41L)
  original[cbind(d$home_goals + 1L, d$away_goals + 1L)] <- d$probability
  home <- rowSums(original)
  away <- colSums(original)
  stopifnot(max(abs(outer(home, away) - original)) < 1e-13,
    max(abs(markets(original) - as.numeric(panel[i, raw]))) < 1e-13)
  h <- extend_margin(home)
  a <- extend_margin(away)
  tail <- h$tail + a$tail - h$tail * a$tail
  larger <- benchmark_one_distribution(id, h$p, a$p, tail, release$support_max)
  validate_benchmark_score_distributions(larger, id, release$support_max)
  grid <- matrix(larger$probability, 81L, 81L)
  overlap <- grid[1:41, 1:41]
  stopifnot(max(abs(overlap / sum(overlap) - original)) < 1e-13)
  c(markets(grid), tail)
}, numeric(4L)))

# First reproduce the archived calibrated predictions. Apply the same
# frozen parameters in the same chronological folds to the extended grids.
apply_frozen <- function(data) {
  result <- calibrated
  for (i in seq_len(nrow(folds))) {
    fold <- folds[i, ]
    rows <- which(data$edition_id == fold$outer_edition_id)
    stopifnot(length(rows) > 0L, all(result$selected_candidate_id[rows] == fold$selected_candidate_id))
    params <- list(family = fold$selected_family, temperature = fold$temperature,
      slopes = as.numeric(fold[c("slope_home", "slope_draw", "slope_away")]),
      offsets = as.numeric(fold[c("offset_home", "offset_draw", "offset_away")]))
    result[rows, adjusted] <- reference_phase14_apply_fit(data[rows, raw], params)
  }
  result
}

delta <- function(original, candidate, fields) {
  max(abs(as.matrix(original[fields]) - as.matrix(candidate[fields])))
}
stopifnot(delta(calibrated, apply_frozen(panel), adjusted) < 1e-13)
candidate <- panel
candidate[raw] <- expanded[, 1:3]
new_calibrated <- apply_frozen(candidate)
decision <- reference_phase14_score_decision(candidate, new_calibrated, root, protocol)
raw_change <- delta(panel, candidate, raw)
calibrated_change <- delta(calibrated, new_calibrated, adjusted)
stopifnot(raw_change < 1e-10, calibrated_change < 1e-10, !length(decision$reason_codes))
cat("Passed", release$release_identity$release_id, "on", nrow(panel), "matches and", nrow(folds), "folds\n")
print(c(max_raw_change = raw_change, max_calibrated_change = calibrated_change, max_tail = max(expanded[, 4L])))
print(decision[c("raw_headline", "calibrated_headline", "max_fold_regression", "calibration_delta", "reason_codes")])
