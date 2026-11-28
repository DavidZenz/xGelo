library(testthat)

nl_leg_test_root <- normalizePath(if (basename(getwd()) == "testthat") "../.." else ".")

nl_leg_test_fixture <- function(root) {
  api <- new.env(parent = globalenv())
  sys.source(file.path(nl_leg_test_root, "R/competition/nl_forecast_inputs.R"), api)
  sys.source(file.path(nl_leg_test_root, "R/competition/nl_official_leg_forecasts.R"), api)
  cutoff <- "2026-11-28T12:00:00Z"
  fixtures <- data.frame(source_fixture_id = as.character(1:6), stage_id = "a_b_playoff",
    leg_number = c(1L, 2L, 1L, 1L, 1L, 1L), home_team_id = "team_a", away_team_id = "team_b",
    source_status = c("UPCOMING", "UPCOMING", "FINISHED", "UPCOMING", "UPCOMING", "POSTPONED"),
    stage_status = c("official", "official", "completed", "official", "official", "official"),
    source_artifact_id = "fixtures", scheduled_at_utc = c("2027-03-25T19:00:00Z",
      "2027-03-28T19:00:00Z", "2026-11-20T19:00:00Z", NA, cutoff, "2027-03-26T19:00:00Z"))
  capture <- list(capture_status = "accepted", capture = fixtures, capture_content_sha256 = "capture",
    raw_sha256 = "raw", manifest = data.frame(source_bundle_sha256 = "source", manifest_sha256 = "manifest",
      retrieved_at_utc = cutoff, validation_status = "accepted"))
  elo <- list(provenance = list(as_of_utc = cutoff, source_bundle_sha256 = "source"),
    hashes = list(elo_input_sha256 = "ratings", elo_input_provenance_sha256 = "provenance"))
  api$phase15_uefa_nl_read_stage_capture <- function(...) capture
  api$phase14_resolve_approved_release <- function(...) list(release_identity = list(release_id = "release",
    manifest_sha256 = "release-hash", selector_self_sha256 = "selector-hash"),
    model_identity = list(sha256 = "model-hash"), calibrator_identity = list(sha256 = "cal-hash"),
    primary_probability_view = "calibrated_1x2")
  api$phase14_build_fixture_forecasts <- function(legs, ...) {
    status <- data.frame(fixture_id = legs$fixture_id, forecast_status = "available", suppression_reason = "none",
      feature_cutoff_utc = legs$feature_cutoff_utc, model_data_cutoff = "2026-06-10",
      latest_evidence_at_utc = "2026-11-17T20:00:00Z", model_release_id = "release",
      model_sha256 = "model-hash", calibrator_sha256 = "cal-hash")
    list(fixture_status = status, forecasts = data.frame(status, p_home = .4, p_draw = .3, p_away = .3,
      expected_home_goals = 1.4, expected_away_goals = 1.1))
  }
  api$nl_elo_validate_forecast_evidence <- function(input, forecasts, fixtures) {
    stopifnot(identical(forecasts$fixture_id, fixtures$fixture_id),
      all(api$nl_elo_time(forecasts$latest_evidence_at_utc) < api$nl_elo_time(fixtures$feature_cutoff_utc)))
  }
  list(api = api, capture = capture, elo = elo, cutoff = cutoff)
}

test_that("leg forecasts use real fixture IDs, the accepted cutoff and explicit single-leg assumptions", {
  f <- nl_leg_test_fixture(tempdir())
  receipt <- f$api$nl_leg_build_receipt(tempdir(), f$elo, f$capture)
  rows <- receipt$rows
  expect_identical(rows$fixture_id, c("1", "2"))
  expect_identical(rows$venue_assumption, rep("listed_home_advantage", 2))
  expect_identical(rows$return_leg_assumption, c("not_applicable", "first_leg_aggregate_excluded"))
  expect_true(all(rows$information_cutoff_utc == f$cutoff & rows$feature_cutoff_utc == f$cutoff))
  expect_equal(rows$p_home + rows$p_draw + rows$p_away, c(1, 1))
  expect_identical(receipt$stage_manifest_sha256, "manifest")
  bad <- f$elo
  bad$provenance$source_bundle_sha256 <- "different"
  expect_error(f$api$nl_leg_build_receipt(tempdir(), bad, f$capture), "different source authority")
})

test_that("the independent leg reader rejects a missing or altered receipt and filters expired fixtures", {
  p <- tempfile(); dir.create(p); on.exit(unlink(p, recursive = TRUE))
  f <- nl_leg_test_fixture(p)
  expect_error(f$api$nl_leg_read_forecasts(p, f$elo, f$cutoff), "Missing")
  f$api$nl_leg_write_forecasts(p, f$elo, f$capture)
  first <- f$api$nl_leg_read_forecasts(p, f$elo, f$cutoff)
  remaining <- f$api$nl_leg_read_forecasts(p, f$elo, first$scheduled_at_utc[1])
  expect_identical(remaining$fixture_id, "2")
  expect_equal(nrow(f$api$nl_leg_read_forecasts(p, f$elo, first$scheduled_at_utc[2])), 0L)
  p_ <- f$api$nl_leg_receipt_path(p)
  text <- readLines(p_, warn = FALSE)
  writeLines(sub('"p_home":0.4', '"p_home":0.5', text, fixed = TRUE), p_)
  expect_error(f$api$nl_leg_read_forecasts(p, f$elo, f$cutoff), "disagrees")
  empty <- f$capture
  empty$capture <- empty$capture[FALSE, ]
  empty$capture_status <- "empty"
  f$api$phase15_uefa_nl_read_stage_capture <- function(...) empty
  unlink(p_)
  expect_equal(nrow(f$api$nl_leg_read_forecasts(p, f$elo, f$cutoff)), 0L)
  f$api$nl_leg_write_forecasts(p, f$elo, empty)
  expect_equal(nrow(f$api$nl_leg_read_forecasts(p, f$elo, f$cutoff)), 0L)
})

test_that("leg venue roles follow accepted stadium country with a disclosed listed-home fallback", {
  f <- nl_leg_test_fixture(tempdir())
  venue <- function(id, host) list(id = as.character(id), homeTeam = list(countryCode = "AAA"),
    awayTeam = list(countryCode = "BBB"), stadium = list(countryCode = host))
  raw_path <- tempfile()
  on.exit(unlink(raw_path))
  jsonlite::write_json(list(venue(1, "AAA"), venue(2, "BBB"), venue(3, "CCC"), venue(4, NULL)),
    raw_path, auto_unbox = TRUE, null = "null")
  f$capture$paths <- list(raw_path = raw_path)
  f$capture$manifest$validation_status <- "valid_official_match_feed"
  legs <- f$capture$capture[1:4, ]
  roles <- f$api$nl_leg_venues(f$capture, legs)
  expect_identical(roles$venue, c("home", "away", "neutral", "home"))
  expect_identical(roles$venue_assumption, c("listed_home_confirmed", "away_ground_confirmed",
    "neutral_ground_confirmed", "listed_home_advantage"))
})
