# Read-only stress test. Hypothetical assignments and dates are never installed.
set.seed(16017L)
root <- getwd()
source("scripts/refresh_euro_qualifying.R")
source("tests/testthat/helper_phase14_calibration_remediation_acceptance.R")
api <- euro_refresh_runtime(root)$api
sys.source("tests/testthat/helper-euro-live.R", envir = api)
builder <- api$euro_state_tools(root)$builder
registry <- read.csv("data/competition/registries/team_identity.csv", colClasses = "character")
input <- builder$nl_elo_validate_accepted_state(root, builder$phase15_nl_read_source_bundle(root),
  builder$phase15_nl_read_phase14_state_bundle(root), registry)
as_of <- input$provenance$as_of_utc
history <- input$ratings
stopifnot(all(history$is_post_match), all(api$nl_elo_time(history$evidence_at_utc) <= api$nl_elo_time(as_of)))
history <- history[order(history$team_id, api$nl_elo_time(history$evidence_at_utc)), ]
latest <- history[!duplicated(history$team_id, fromLast = TRUE), ]
ids <- sort(registry$team_id, method = "radix")
stopifnot(length(ids) == 54L, setequal(latest$team_id, ids))
ratings <- setNames(latest$rating, latest$team_id)
advantage <- builder$nl_elo_policy(root)$home_advantage
venue_shift <- c(home = advantage, neutral = 0, away = -advantage)
release <- euro_resolve_approved_release()
stopifnot(release$support_max == 80L, identical(release$model$active_predictors, "elo_diff"))
calibrator <- release$calibrator
calibration <- list(family = calibrator$selected_family,
  slopes = unlist(calibrator[c("slope_home", "slope_draw", "slope_away")], use.names = FALSE),
  offsets = unlist(calibrator[c("offset_home", "offset_draw", "offset_away")], use.names = FALSE))
stopifnot(identical(calibration$family, "vector_scaling"), length(calibration$slopes) == 3L,
  length(calibration$offsets) == 3L)
loaded <- list(project_root = root, generated_at_utc = as_of, euro_ratings = history,
  euro_release = release, model_lineage = list(model_release_id = release$release_identity$release_id,
    release_manifest_sha256 = release$release_identity$manifest_sha256))

# Cross-check the raw grid tail by evaluating the two complement CDFs.
check <- function(rows, cases) {
  stopifnot(nrow(rows) == nrow(cases), all(rows$score_cell_count == 6561L),
    all(rows$score_support_max == 80L), all(rows$home_team_id == cases$home),
    all(rows$away_team_id == cases$away), all(rows$raw_tail_mass <= 1e-10),
    max(abs(rows$p_home + rows$p_draw + rows$p_away - 1)) <= 1e-10)
  euro_check_score_lineage(rows, release, detailed = TRUE)
  gap <- ratings[cases$home] - ratings[cases$away] + venue_shift[cases$venue]
  means <- benchmark_nb_means(release$model, data.frame(elo_diff = unname(gap)))
  h <- pnbinom(80L, size = means$home_theta, mu = means$home, lower.tail = FALSE)
  a <- pnbinom(80L, size = means$away_theta, mu = means$away, lower.tail = FALSE)
  tail <- h + a - h * a
  stopifnot(all(tail <= 1e-10), max(abs(tail - rows$raw_tail_mass)) < 1e-13)
  # Independently integrate the margins using the opposing CDF. This checks
  # that even a large mismatch uses the entire grid in each market before
  # applying the frozen calibration, without relying on the grid aggregator.
  raw <- t(vapply(seq_len(nrow(rows)), function(i) {
    g <- 0:80
    hp <- dnbinom(g, size = means$home_theta, mu = means$home[i])
    ap <- dnbinom(g, size = means$away_theta, mu = means$away[i])
    away_below <- pnbinom(g - 1L, size = means$away_theta, mu = means$away[i])
    home_below <- pnbinom(g - 1L, size = means$home_theta, mu = means$home[i])
    c(sum(hp * away_below), sum(hp * ap), sum(ap * home_below)) / (1 - tail[i])
  }, numeric(3L)))
  adjusted <- reference_phase14_apply_fit(raw, calibration)
  stopifnot(max(abs(rowSums(raw) - 1)) < 1e-13,
    max(abs(raw - as.matrix(rows[c("p_home_raw", "p_draw_raw", "p_away_raw")]))) < 1e-13,
    max(abs(adjusted - as.matrix(rows[c("p_home", "p_draw", "p_away")]))) < 1e-13)
  max(tail)
}
batches <- function(d) split(d, ceiling(seq_len(nrow(d)) / 75L))

# Play-offs use the registered home-team policy, including reverse legs.
pairs <- expand.grid(home = ids, away = ids, venue = "home", stringsAsFactors = FALSE)
pairs <- pairs[pairs$home != pairs$away, ]
stopifnot(nrow(pairs) == 2862L)
playoff_tail <- vapply(batches(pairs), function(cases) {
  pair <- data.frame(home = match(cases$home, ids), away = match(cases$away, ids))
  result <- api$euro_pair_forecasts(pair, ids, loaded)
  rows <- result$forecasts
  stopifnot(nrow(rows) == length(result$grids))
  for (i in seq_len(nrow(rows))) {
    row <- rows[i, ]
    sample <- api$euro_draw_scores(row, result$grids[[row$score_distribution_id]], 2L)
    stopifnot(all(sample >= 0L & sample <= 80L))
  }
  check(rows, cases)
}, numeric(1L))
cat("Passed", nrow(pairs), "ordered home play-off contexts. Maximum tail", max(playoff_tail), "\n")

# Use every assignment of the four ties. Test each unique pairing once
# per venue, then verify coverage of all fixture and assignment combinations.
team <- setNames(registry$team_id, registry$uefa_source_team_id)
groups <- do.call(rbind, lapply(0:15, function(i) {
  draw <- api$test_euro_draw(root, reversed = as.logical(intToBits(i)[1:4]))
  feed <- api$euro_match_feed(draw$payload, root, draw$identity, draw$capture)
  f <- feed$resources$fixtures
  stopifnot(feed$report$source_ready, nrow(f) == 192L)
  data.frame(home = unname(team[f$home_uefa_source_team_id]), away = unname(team[f$away_uefa_source_team_id]))
}))
stopifnot(!anyNA(groups), nrow(groups) == 16L * 192L)
contexts <- merge(unique(groups), data.frame(venue = names(venue_shift)), by = NULL)
boundary <- format(api$nl_elo_time(as_of) + 2, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
group_tail <- vapply(batches(contexts), function(cases) {
  key <- paste("group-test", cases$home, cases$away, cases$venue, sep = "-")
  matches <- data.frame(edition_id = euro_score_edition(), fixture_id = key, match_id = key,
    home_team_id = cases$home, away_team_id = cases$away, scheduled_at_utc = boundary,
    confirmed_kickoff_at_utc = boundary, kickoff_confirmed = TRUE, source_status = "UPCOMING", venue = cases$venue)
  result <- builder$phase14_build_fixture_forecasts(matches, resolved_release = release,
    team_registry = registry, elo_ratings = history, generated_at_utc = as_of, edition_lifecycle_state = "scheduled")
  rows <- result$forecasts
  stopifnot(setequal(rows$fixture_id, key), all(result$fixture_status$forecast_status == "available"))
  check(rows[match(key, rows$fixture_id), ], cases)
}, numeric(1L))
for (venue in names(venue_shift)) {
  actual <- contexts[contexts$venue == venue, ]
  stopifnot(setequal(paste(groups$home, groups$away), paste(actual$home, actual$away)))
}
cat("Passed", nrow(contexts), "group contexts covering", nrow(groups) * length(venue_shift),
  "cases at", as_of, "with maximum tail", max(group_tail), "\n")
