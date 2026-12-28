library(testthat)
set.seed(16017L)
score_root <- normalizePath(testthat::test_path("..", ".."), mustWork = TRUE)
score_releases <- file.path(score_root, "outputs/releases")
score_api <- local({
  old <- setwd(score_root)
  on.exit(setwd(old))
  api <- new.env(parent = globalenv())
  for (path in c("R/competition/forecast_layer.R", "R/competition/uefa_euro_adapter.R",
                 "R/competition/uefa_euro_simulation.R", "R/competition/uefa_euro_projection.R")) {
    sys.source(file.path(score_root, path), envir = api)
  }
  api
})

test_that("a self-consistent substitution is not the approved EURO selector", {
  d <- tempfile("euro-score-release-")
  dir.create(d)
  on.exit(unlink(d, recursive = TRUE), add = TRUE)
  expect_true(file.copy(file.path(score_releases, "euro"), d, recursive = TRUE))
  selection <- euro_score_contract(d)
  expect_identical(selection$contract$score_support_max, 80L)
  expect_false(selection$contract$publication_authority)
  selector_path <- file.path(d, "euro/approved_release.csv")
  path <- file.path(d, selection$path)
  selected <- read.csv(selector_path, colClasses = "character")
  contract <- selection$contract
  contract$raw_tail_tolerance <- "1e-8"
  contract$manifest_self_sha256 <- ""
  contract$manifest_self_sha256 <- phase12_release_table_hash(contract)
  phase12_release_write_csv(contract, path)
  expect_error(euro_score_contract(d), "manifest hash mismatch")
  selected$manifest_sha256 <- phase12_release_file_sha256(path)
  selected$row_sha256 <- phase14_release_selector_hash(selected)
  phase12_release_write_csv(selected, selector_path)
  expect_error(euro_score_contract(d), "selector is not approved")
  unlink(selector_path)
  expect_error(euro_score_contract(d), "selector is missing")
})

test_that("only the correct edition and both approved identities authorize the larger grid", {
  root <- score_releases
  parent <- phase14_resolve_approved_release(file.path(root, "approved_release.csv"), root)
  release <- euro_bind_score_release(parent, root)
  selection <- euro_score_contract(root)
  expect_identical(parent$support_max, 40L)
  expect_identical(release$support_max, 80L)
  expect_identical(parent$release_identity, release$parent_release_identity)
  expect_identical(parent$model, release$model)
  expect_identical(parent$calibrator, release$calibrator)
  expect_identical(parent$calibrator_identity, release$calibrator_identity)
  expect_identical(release$primary_probability_view, "calibrated_1x2")
  expect_equal(release$calibrator$score_support, 40L)
  expect_error(euro_bind_score_release(release, root), "original approved national")
  expect_error(euro_assert_score_release(release, selection, data.frame(model_release_id = "other")),
    "approved national model")
  for (field in c("parent_release_identity", "model_identity", "calibrator_identity", "release_identity")) {
    forged <- release
    identity <- switch(field, parent_release_identity = "manifest_sha256",
      release_identity = "selector_self_sha256", "sha256")
    forged[[field]][[identity]] <- strrep("0", 64L)
    expect_error(euro_assert_score_release(forged, selection), "approved national")
  }
  broken <- release
  broken$calibrator$calibration_gate_passed <- FALSE
  expect_error(euro_assert_score_release(broken, selection), "approved national")
  for (field in c("calibration_gate_sha256", "model_sha256", "primary_probability_view", "score_support")) {
    broken <- release
    broken$calibrator[[field]] <- "changed"
    expect_error(euro_assert_score_release(broken, selection), "approved national")
  }
  # A bound child in a new workspace still needs a current national selector.
  d <- tempfile("euro-without-parent-")
  dir.create(d)
  on.exit(unlink(d, recursive = TRUE), add = TRUE)
  expect_true(file.copy(file.path(root, "euro"), d, recursive = TRUE))
  moved <- euro_score_contract(d)
  stale <- release
  stale$release_dir <- moved$release_dir
  expect_error(euro_assert_score_release(stale, moved), "selector is missing")

  # Freeze the eight 27 December failures, a play-off stress case and a
  # previously supported control. The shared test kickoff is synthetic.
  matches <- data.frame(edition_id = euro_score_edition(),
    fixture_id = c("2051090", "2051073", "2051099", "2051040", "2051105", "2051051",
      "2051063", "2050971", "playoff", "control"),
    home_team_id = paste0("team_", c("tur","smr","ukr","gre","ita","svk","lie","hun","esp","ukr")),
    away_team_id = paste0("team_", c("smr","tur","lie","lie","and","smr","ukr","lie","smr","gre")),
    source_status = "UPCOMING", scheduled_at_utc = "2027-03-26T17:00:00Z",
    confirmed_kickoff_at_utc = "2027-03-26T17:00:00Z", kickoff_confirmed = TRUE, venue = "home")
  ratings <- data.frame(team = c("Turkey", "San Marino", "Ukraine", "Liechtenstein", "Greece",
    "Italy", "Andorra", "Slovakia", "Hungary", "Spain"), date = "2026-11-30",
    rating = c(1258.67814220558, 497.296246305411, 1271.06681272896, 582.542788524149,
      1260.62492953204, 1378.50463873391, 707.131808312252, 1168.45436119978,
      1223.68358988927, 1532.78894630541))
  build <- function(fixtures = matches, selected = release, ...) {
    score_api$phase14_build_fixture_forecasts(fixtures, resolved_release = selected, elo_ratings = ratings,
      trusted_release_root = root, edition_lifecycle_state = "scheduled",
      generated_at_utc = "2026-12-27T02:00:25Z", ...)
  }
  expect_error(build(selected = parent), "approved national")
  expect_error(build(support_max = 40L), "fixed at G=80")
  expect_error(build(support_max = 80.5), "fixed at G=80")
  expect_error(build(invalid_score_support = "suppress"), "partial score support")
  nl <- transform(matches, edition_id = "uefa_nations_league_2026_27")
  expect_error(build(nl), "G=40")
  expect_error(build(nl, parent, support_max = 80L), "fixed at G=40")
  expect_error(build(rbind(matches[1L, ], nl[2L, ])), "one edition_id")
  for (i in seq_len(9L)) {
    expect_error(build(nl[i, ], parent), "raw omitted tail", info = nl$fixture_id[i])
  }
  old <- build(nl[nl$fixture_id == "control", ], parent)$forecasts
  expect_identical(old$score_cell_count, 1681L)
  result <- build()
  rows <- result$forecasts
  expect_setequal(rows$fixture_id, matches$fixture_id)
  expect_equal(nrow(rows), 10L)
  for (field in c("p_home_raw", "p_draw_raw", "p_away_raw", "p_home", "p_draw", "p_away")) {
    expect_lt(abs(rows[[field]][rows$fixture_id == "control"] - old[[field]]), 1e-10)
  }
  expect_true(all(result$fixture_status$forecast_status == "available"))
  expect_true(all(rows$score_support_max == 80 & rows$score_cell_count == 6561))
  expect_true(all(rows$raw_tail_mass <= 1e-10 & rows$raw_tail_mass >= 0))
  expect_true(any(rows$raw_tail_mass > 7e-11))
  expect_true(all(abs(rows$p_home + rows$p_draw + rows$p_away - 1) <= 1e-10))
  expect_invisible(euro_check_score_lineage(rows, release, detailed = TRUE))
  expect_invisible(euro_check_score_lineage(result$forecast_top10, release))
  expect_invisible(euro_check_score_lineage(result$fixture_status, release, detailed = TRUE))
  expect_error(euro_check_score_lineage(transform(rows, calibration_gate_sha256 = "stale"), release, TRUE),
    "calibration_gate_sha256")
  row <- rows[1L, , drop = FALSE]
  grid <- subset(result$score_distributions, score_distribution_id == row$score_distribution_id)
  expect_invisible(euro_validate_score_grid(row, grid))
  expect_silent(score_api$uefa_euro_sim_grid(grid))
  set.seed(16017L)
  a <- score_api$euro_draw_scores(row, grid, 100L)
  set.seed(16017L)
  b <- score_api$euro_draw_scores(row, grid[rev(seq_len(nrow(grid))), ], 100L)
  expect_identical(a, b)
  expect_true(all(a >= 0 & a <= 80))
  expect_error(euro_validate_score_grid(row, grid[-1L, ]), "support")
  expect_error(euro_validate_score_grid(row, rbind(grid[-1L, ], grid[2L, ])), "duplicate")
  expect_error(euro_validate_score_grid(row, transform(grid, home_goals = home_goals + .1)), "integer")
  expect_error(euro_validate_score_grid(row, transform(grid, support_max_home = 40L)), "support")
  expect_error(euro_validate_score_grid(row, transform(grid, raw_tail_mass = 1.01e-10)), "omitted tail")
  expect_error(euro_validate_score_grid(row, transform(grid, raw_tail_mass = -1e-17)), "non-negative")
  expect_error(euro_validate_score_grid(row, transform(grid, normalized = FALSE)), "normalized")
  expect_error(euro_validate_score_grid(row, transform(grid, probability = probability * 0.9)), "sum")
  expect_error(euro_validate_score_grid(row, transform(grid, score_distribution_id = "other")), "IDs")
  expect_error(euro_validate_score_grid(transform(row, score_cell_count = 1681L), grid), "support")
  expect_error(euro_validate_score_grid(transform(row, model_release_id = parent$release_identity$release_id),
    grid), "release")
  expect_error(euro_validate_score_grid(transform(row, raw_tail_mass = 3e-11), grid), "different raw")
  expect_error(score_api$uefa_euro_sim_grid(grid[-1L, ]), "support")
  expect_error(score_api$uefa_euro_sim_grid(transform(grid, away_goals = away_goals + 1L)), "support")

  # When a leg finishes it leaves the forecast inventory. Its reverse keeps
  # the same approved score release, as does the result's status row.
  legs <- matches[match(c("2051063", "2051099"), matches$fixture_id), ]
  legs$source_status[1L] <- "FINISHED"
  mixed <- build(legs)
  expect_identical(mixed$fixture_status$forecast_status, c("suppressed", "available"))
  expect_identical(mixed$fixture_status$suppression_reason, c("status_ineligible", "none"))
  expect_invisible(euro_check_score_lineage(mixed$fixture_status, release, detailed = TRUE))
  expect_identical(mixed$forecasts$fixture_id, "2051099")
  expect_identical(unique(mixed$forecast_top10$fixture_id), "2051099")
  expect_invisible(euro_validate_score_grid(mixed$forecasts, mixed$score_distributions))
  finished <- build(transform(legs, source_status = "FINISHED"),
    predict_fn = function(...) stop("completed fixtures cannot be scored"))
  expect_true(all(finished$fixture_status$suppression_reason == "status_ineligible"))
  expect_invisible(euro_check_score_lineage(finished$fixture_status, release, detailed = TRUE))
  expect_equal(nrow(finished$forecasts) + nrow(finished$forecast_top10) +
    nrow(finished$score_distributions), 0L)

  # A larger future difference must still stop the entire batch.
  ratings$rating[ratings$team == "Spain"] <- 1700
  expect_error(build(), "raw omitted tail")
})
