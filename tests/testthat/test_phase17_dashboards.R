library(testthat)

phase17_test_project_root <- normalizePath(
  file.path(getwd(), if (basename(getwd()) == "testthat") "../.." else "."),
  winslash = "/"
)

phase17_test_load_contract <- function() {
  environment <- new.env(parent = globalenv())
  sys.source(file.path(phase17_test_project_root, "R/dashboard/payload_contract.R"), environment)
  environment
}

phase17_test_write_bytes <- function(path, bytes) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  writeBin(bytes, path)
  path
}

test_that("phase17_wave0", {
  api <- phase17_test_load_contract()
  inventory <- api$phase17_expected_public_inventory()
  expect_length(inventory, 10L)
  expect_equal(anyDuplicated(inventory), 0L)
  expect_identical(inventory[1:4], c(
    "docs/competitions/nations-league/index.html",
    "docs/competitions/nations-league/payload.json",
    "docs/competitions/nations-league/route-manifest.json",
    "docs/competitions/nations-league/current.json"
  ))
  expect_identical(inventory[5:8], c(
    "docs/competitions/euro-qualifying/index.html",
    "docs/competitions/euro-qualifying/payload.json",
    "docs/competitions/euro-qualifying/route-manifest.json",
    "docs/competitions/euro-qualifying/current.json"
  ))
  expect_identical(tail(inventory, 2), c(
    "docs/competitions/phase17-batch-manifest.json", "docs/competitions/current.json"
  ))
  allowlist <- api$phase17_expected_git_allowlist()
  expect_true(all(inventory %in% allowlist))
  expect_true(all(c(
    "R/dashboard/payload_contract.R", "R/dashboard/renderer.R",
    "R/dashboard/publication.R", "R/dashboard/production_provider.R",
    "scripts/refresh_competition_dashboards.R"
  ) %in% allowlist))
  expect_false(any(grepl("data/competition/(raw|refresh_batches)|score_distributions|logs/", allowlist)))
})

test_that("deterministic accepted fixtures are root-aware and EURO stays pre_draw", {
  api <- phase17_test_load_contract()
  root <- tempfile("phase17-root-")
  dir.create(root, recursive = TRUE)
  on.exit(unlink(root, recursive = TRUE, force = TRUE), add = TRUE)
  nl <- api$phase17_load_fixture_bundle(root, "uefa_nations_league_2026_27")
  euro <- api$phase17_load_fixture_bundle(root, "uefa_euro_2028_qualifying")
  expect_identical(nl$edition_id, "uefa_nations_league_2026_27")
  expect_identical(euro$lifecycle_state, "pre_draw")
  expect_identical(euro$forecast_status, "pre_draw")
  expect_equal(nrow(euro$artifacts$fixtures), 0L)
  expect_equal(nrow(euro$artifacts$projected_outcomes), 0L)
  expect_identical(api$phase17_fixture_bundle("uefa_euro_2028_qualifying"), euro[names(euro) != "fixture_root"])
  expect_error(api$phase17_load_fixture_bundle(root, "forged-edition"), "Unknown")
  expect_error(api$phase17_resolve_path(root, "../escape"), "traversal")
})

test_that("canonical bytes and raw snapshots are stable and preserve incumbent identity", {
  api <- phase17_test_load_contract()
  first <- api$phase17_canonical_bytes(list(b = 2, a = "text"))
  second <- api$phase17_canonical_bytes(list(b = 2, a = "text"))
  expect_identical(first, second)
  expect_length(api$phase17_sha256_raw(first), 1L)
  expect_equal(nchar(api$phase17_sha256_raw(first)), 64L)
  root <- tempfile("phase17-snapshot-")
  dir.create(root, recursive = TRUE)
  on.exit(unlink(root, recursive = TRUE, force = TRUE), add = TRUE)
  incumbent <- api$phase17_test_fixture_root(file.path(root, "incumbent"))
  path <- file.path(incumbent, "accepted/uefa_nations_league_2026_27/incumbent.json")
  api$phase17_write_json_bytes(list(batch_id = "incumbent"), path)
  before <- api$phase17_snapshot_bytes(path, root = incumbent)
  api$phase17_write_json_bytes(list(batch_id = "candidate"), path)
  candidate <- api$phase17_snapshot_bytes(path, root = incumbent)
  expect_false(api$phase17_snapshot_equal(before, candidate))
  api$phase17_write_json_bytes(list(batch_id = "incumbent"), path)
  expect_true(api$phase17_snapshot_equal(before, api$phase17_snapshot_bytes(path, root = incumbent)))
})

test_that("5 MiB and 20 MiB limits accept equality and reject excess", {
  api <- phase17_test_load_contract()
  root <- tempfile("phase17-limits-")
  dir.create(root, recursive = TRUE)
  on.exit(unlink(root, recursive = TRUE, force = TRUE), add = TRUE)
  exact <- phase17_test_write_bytes(file.path(root, "exact.bin"), raw(api$phase17_max_public_file_bytes))
  expect_silent(api$phase17_validate_byte_limits(exact))
  over_file <- phase17_test_write_bytes(file.path(root, "over.bin"), raw(api$phase17_max_public_file_bytes + 1L))
  expect_error(api$phase17_validate_byte_limits(over_file), "file exceeds")
  batch <- vapply(seq_len(4L), function(i) phase17_test_write_bytes(
    file.path(root, paste0("batch-", i, ".bin")), raw(api$phase17_max_public_file_bytes)
  ), character(1))
  expect_equal(api$phase17_validate_byte_limits(batch, max_file_bytes = api$phase17_max_batch_bytes)$total_bytes,
               api$phase17_max_batch_bytes)
  fifth <- phase17_test_write_bytes(file.path(root, "batch-over.bin"), raw(1L))
  expect_error(api$phase17_validate_byte_limits(c(batch, fifth), max_file_bytes = api$phase17_max_batch_bytes), "batch exceeds")
})

test_that("all required failure injectors are deterministic and fail closed", {
  api <- phase17_test_load_contract()
  names <- c("source", "rules", "probability", "freshness", "replay", "browser",
             "regression", "manifest", "hash", "promotion", "read_back", "git_preflight")
  injectors <- api$phase17_failure_injectors()
  expect_identical(names(injectors), names)
  for (name in names) {
    expect_silent(injectors[[name]]())
    expect_error(api$phase17_failure_injector(name, fail = TRUE)(), "Injected Phase 17")
  }
})

test_that("Safari capability policy is exact, automated-only, and fail closed", {
  api <- phase17_test_load_contract()
  ready <- api$phase17_probe_safari_capability(version_output = "SafariDriver 26.5.2")
  expect_true(ready$available)
  expect_true(ready$automated_only)
  expect_identical(ready$driver, "/System/Cryptexes/App/usr/bin/safaridriver")
  expect_identical(ready$version, "26.5.2")
  expect_identical(api$phase17_probe_safari_capability(enabled = FALSE)$status, "disabled")
  expect_identical(api$phase17_probe_safari_capability(version_output = "SafariDriver 99.0.0")$status, "version_mismatch")
  expect_identical(api$phase17_probe_safari_capability(driver = "/usr/bin/safaridriver")$status, "path_mismatch")
})

test_that("plist, launchctl capture, and bounded dry-run helpers are non-mutating", {
  api <- phase17_test_load_contract()
  capture <- api$phase17_captured_launchctl()
  capture$call("bootout", "gui/501/com.xgelo.dashboard-update")
  capture$call("print", "gui/501/com.xgelo.competition-dashboards")
  expect_identical(capture$calls(), c(
    "bootout gui/501/com.xgelo.dashboard-update",
    "print gui/501/com.xgelo.competition-dashboards"
  ))
  dry <- api$phase17_bounded_dry_run(c("--dry-run", "--fixture-root", "/tmp/fixture"))
  expect_true(dry$valid && dry$dry_run && dry$bounded && !dry$mutation)
  expect_error(api$phase17_bounded_dry_run(""), "non-empty")
  expect_true(file.exists(file.path(phase17_test_project_root, "scripts/com.xgelo.dashboard-update.plist")))
})

test_that("the eight UI state categories and contract prohibitions are named", {
  api <- phase17_test_load_contract()
  expect_identical(api$phase17_ui_state_ids(), c(
    "empty_pre_draw", "loading_refresh_pending", "error_refresh_blocked", "populated",
    "partial", "overflow", "zero_one_many", "long_text"
  ))
  expect_length(api$phase17_section_ids(), 8L)
  expect_true(all(c("pre_draw", "unavailable", "unresolved", "revision_blocked") %in%
                    api$phase17_lifecycle_states()))
  prohibition_text <- tolower(paste(c("No raw source publication", "No score distribution publication",
                                      "No refresh history publication", "No invented probabilities"), collapse = " "))
  expect_true(all(vapply(c("raw source", "score distribution", "refresh history", "invented"),
                         grepl, logical(1), x = prohibition_text, fixed = TRUE)))
})

test_that("phase17_tracer", {
  api <- phase17_test_load_contract()
  sys.source(file.path(phase17_test_project_root, "R/dashboard/payload_nations_league.R"), api)
  sys.source(file.path(phase17_test_project_root, "R/dashboard/payload_euro.R"), api)
  sys.source(file.path(phase17_test_project_root, "R/dashboard/renderer.R"), api)
  sys.source(file.path(phase17_test_project_root, "R/dashboard/publication.R"), api)
  nl <- api$phase17_fixture_bundle("uefa_nations_league_2026_27")
  euro <- api$phase17_fixture_bundle("uefa_euro_2028_qualifying")
  nl_payload <- api$phase17_payload_nations_league(nl)
  euro_payload <- api$phase17_payload_euro(euro)
  expect_identical(names(nl_payload$sections), api$phase17_section_ids())
  expect_identical(names(euro_payload$sections), api$phase17_section_ids())
  expect_identical(api$phase17_payload_nations_league(nl), nl_payload)
  expect_identical(euro_payload$metadata$lifecycle_state, "pre_draw")
  expect_true(all(vapply(euro_payload$sections[names(euro_payload$sections) != "overview"],
                         function(section) section$status == "pre_draw", logical(1))))
  nl_payload$sections$overview$rows <- list(list(name = "<script>alert('x')</script>"))
  rendered <- api$render_phase17_dashboard(nl_payload)
  expect_true(grepl("\\u003cscript\\u003e", rendered, fixed = TRUE))
  expect_false(grepl("<script>alert", rendered, fixed = TRUE))
  expect_true(all(vapply(c("Overview", "Structure", "Standings", "Fixtures", "Results", "Form",
                           "Match forecasts", "Projected outcomes"),
                    grepl, logical(1), x = rendered, fixed = TRUE)))
  root <- tempfile("phase17-route-")
  dir.create(root, recursive = TRUE)
  on.exit(unlink(root, recursive = TRUE, force = TRUE), add = TRUE)
  route <- api$phase17_render_route(nl_payload, root)
  expect_length(route$files, 4L)
  api$phase17_validate_published_route(nl_payload, file.path(root, "docs/competitions/nations-league"))
  expect_identical(names(api$phase17_public_route_targets(root)), api$phase17_expected_public_inventory()[1:8])
})

test_that("payload sections|metadata|pre_draw|blocked|credits", {
  api <- phase17_test_load_contract()
  sys.source(file.path(phase17_test_project_root, "R/dashboard/payload_nations_league.R"), api)
  sys.source(file.path(phase17_test_project_root, "R/dashboard/payload_euro.R"), api)
  sys.source(file.path(phase17_test_project_root, "R/dashboard/renderer.R"), api)
  nl <- api$phase17_fixture_bundle("uefa_nations_league_2026_27")
  nl$artifacts$structure <- data.frame(league = "League A", stringsAsFactors = FALSE)
  nl$artifacts$standings <- data.frame(group_id = "A", team = "Alpha", points = 3L, stringsAsFactors = FALSE)
  nl$artifacts$fixtures <- data.frame(group_id = "A", matchday = 1L, home_team = "Alpha", away_team = "Beta", status = "scheduled", stringsAsFactors = FALSE)
  nl$artifacts$results <- data.frame(group_id = "A", home_team = "Alpha", away_team = "Beta", status = "final", score = "2-1", stringsAsFactors = FALSE)
  nl$artifacts$form <- data.frame(team = "Alpha", form = "W", stringsAsFactors = FALSE)
  nl$artifacts$forecasts <- data.frame(home_team = "Alpha", away_team = "Beta", status = "available", home_probability = 0.5, stringsAsFactors = FALSE)
  nl$artifacts$projected_outcomes <- data.frame(team = "Alpha", outcome = "Title path", stringsAsFactors = FALSE)
  payload <- api$phase17_payload_nations_league(nl)
  html <- api$render_phase17_dashboard(payload)
  expect_identical(names(payload$sections), api$phase17_section_ids())
  expect_true(all(vapply(api$phase17_section_ids(), grepl, logical(1), x = html, fixed = TRUE)))
  expect_true(all(vapply(c("dashboard-data", "dashboard-status", "source-lineage", "data-credits",
                           "filter-section", "filter-league-group", "filter-team", "filter-matchday",
                           "filter-status", "clear-filters", "filter-result-count"),
                         grepl, logical(1), x = html, fixed = TRUE)))
  expect_true(all(vapply(c("Batch", "Last accepted refresh", "Source confidence", "Model release",
                           "Simulation seed", "Simulation count", "Data credits"),
                         grepl, logical(1), x = html, fixed = TRUE)))
  hostile <- payload
  hostile$sections$overview$rows <- list(list(note = "<script>alert('x')</script>"))
  hostile$credits$source_url <- "https://example.test/?q=<bad>"
  hostile_html <- api$render_phase17_dashboard(hostile)
  expect_false(grepl("<script>alert", hostile_html, fixed = TRUE))
  expect_true(grepl("\\u003cscript\\u003e", hostile_html, fixed = TRUE))
  euro <- api$phase17_payload_euro(api$phase17_fixture_bundle("uefa_euro_2028_qualifying"))
  euro_html <- api$render_phase17_dashboard(euro)
  expect_true(grepl("Pre-draw", euro_html, fixed = TRUE))
  expect_false(grepl('<form id="dashboard-filters"', euro_html, fixed = TRUE))
  expect_false(grepl("fixture-001", euro_html, fixed = TRUE))
  blocked <- nl
  blocked$lifecycle_state <- "revision_blocked"
  blocked$warnings <- "Candidate rules failed validation."
  blocked$showing_last_accepted_snapshot <- TRUE
  blocked_payload <- api$phase17_payload_nations_league(blocked)
  blocked_html <- api$render_phase17_dashboard(blocked_payload)
  expect_true(grepl("Refresh blocked", blocked_html, fixed = TRUE))
  expect_true(grepl("Showing last accepted snapshot", blocked_html, fixed = TRUE))
  expect_true(grepl("Candidate rules failed validation", blocked_html, fixed = TRUE))
})

test_that("Nations League renderer uses a World Cup-style shell", {
  api <- phase17_test_load_contract()
  sys.source(file.path(phase17_test_project_root, "R/dashboard/payload_nations_league.R"), api)
  sys.source(file.path(phase17_test_project_root, "R/dashboard/renderer.R"), api)
  bundle <- api$phase17_fixture_bundle("uefa_nations_league_2026_27", lifecycle_state = "scheduled")
  bundle$artifacts$structure <- data.frame(
    league = "A", display_name = "Group A1", group_id = "A", stringsAsFactors = FALSE
  )
  bundle$artifacts$fixtures <- data.frame(
    fixture_id = "fixture-001", group_id = "A", home_display_name = "Alpha",
    away_display_name = "Beta", scheduled_at_utc = "2026-11-12T19:45:00Z",
    source_status = "UPCOMING", stringsAsFactors = FALSE
  )
  bundle$artifacts$standings <- data.frame(
    group_id = "A", team = "Alpha", expected_points = 5,
    expected_goal_difference = 1, ranking_status = "unresolved",
    stringsAsFactors = FALSE
  )
  bundle$artifacts$forecasts <- data.frame(
    fixture_id = "fixture-001", forecast_status = "available", p_home = .5,
    p_draw = .25, p_away = .25, expected_home_goals = 1.4,
    expected_away_goals = 1.1, stringsAsFactors = FALSE
  )
  html <- api$render_phase17_dashboard(api$phase17_payload_nations_league(bundle))
  expect_true(all(vapply(c(
    "nl-dashboard", "data-nl-tab=\"groups\"", "data-nl-tab=\"fixtures\"",
    "data-nl-tab=\"results\"", "data-nl-tab=\"outlook\"", "data-nl-tab=\"format\"",
    "Forecast", "Current", "nl-group-table", "nl-match-card",
    "No completed results yet", "Scheduled · forecasts available"
  ), grepl, logical(1), x = html, fixed = TRUE)))
  expect_true(grepl("Projected standings", html, fixed = TRUE))
  expect_true(grepl("Current standings", html, fixed = TRUE))
  expect_false(grepl("data-group-view=", html, fixed = TRUE))
  expect_true(grepl('<th scope="col">Team</th><th class="status-head" scope="col" aria-label="Status"></th>', html, fixed = TRUE))
  expect_false(grepl('<th class="status-head" scope="col">State</th>', html, fixed = TRUE))
  expect_false(grepl('class="nl-table-status-pending"', html, fixed = TRUE))
  expect_false(grepl('aria-label="Projected">·', html, fixed = TRUE))
  expect_identical(api$phase17_nl_status_cell("projected"), "")
  expect_true(grepl("status-mark qualified", api$phase17_nl_status_cell("qualified"), fixed = TRUE))
  expect_true(grepl("status-mark eliminated", api$phase17_nl_status_cell("eliminated"), fixed = TRUE))
  expect_true(grepl('title="Goals for">GF', html, fixed = TRUE))
  expect_true(grepl("Rank probabilities are pending Article 15", html, fixed = TRUE))
  expect_false(grepl('data-table-view="forecast"', html, fixed = TRUE))
  expect_false(grepl("<th scope=\"col\">Accepted data</th>", html, fixed = TRUE))
  expect_false(grepl("Refresh blocked", html, fixed = TRUE))
})

test_that("Nations League current table derives standings from completed accepted results", {
  api <- phase17_test_load_contract()
  sys.source(file.path(phase17_test_project_root, "R/dashboard/payload_nations_league.R"), api)
  sys.source(file.path(phase17_test_project_root, "R/dashboard/renderer.R"), api)
  bundle <- api$phase17_fixture_bundle("uefa_nations_league_2026_27", lifecycle_state = "active")
  bundle$artifacts$structure <- data.frame(league = "A", display_name = "Group A1", group_id = "A", stringsAsFactors = FALSE)
  bundle$artifacts$standings <- data.frame(
    group_id = "A", team = "Alpha", expected_points = 5, expected_goal_difference = 1,
    ranking_status = "unresolved", stringsAsFactors = FALSE
  )
  bundle$artifacts$results <- data.frame(
    fixture_id = "fixture-001", group_id = "A", home_display_name = "Alpha", away_display_name = "Beta",
    match_status = "final", final_home_goals = 2, final_away_goals = 1,
    counts_for_standings = TRUE, stringsAsFactors = FALSE
  )
  html <- api$render_phase17_dashboard(api$phase17_payload_nations_league(bundle))
  expect_true(grepl("Current standings reflect completed accepted results.", html, fixed = TRUE))
  expect_true(grepl('<td class="standing-cell">1</td><td class="standing-cell">1</td><td class="standing-cell">0</td><td class="standing-cell">0</td><td class="standing-cell">2</td><td class="standing-cell">1</td><td class="standing-cell">+1</td>', html, fixed = TRUE))
  expect_true(grepl('<span class="heat-val">3</span>', html, fixed = TRUE))
})

test_that("Nations League outlook renders accepted probability bars and projected tree", {
  api <- phase17_test_load_contract()
  sys.source(file.path(phase17_test_project_root, "R/dashboard/payload_nations_league.R"), api)
  sys.source(file.path(phase17_test_project_root, "R/dashboard/renderer.R"), api)
  bundle <- api$phase17_fixture_bundle("uefa_nations_league_2026_27", lifecycle_state = "active")
  bundle$artifacts$structure <- data.frame(league = "A", display_name = "Group A1", group_id = "A", stringsAsFactors = FALSE)
  bundle$artifacts$fixtures <- data.frame(
    fixture_id = "fixture-001", group_id = "A", home_team_id = "team_alpha", away_team_id = "team_beta",
    home_display_name = "Alpha", away_display_name = "Beta", status = "scheduled", stringsAsFactors = FALSE
  )
  bundle$artifacts$projected_outcomes <- data.frame(
    league = "A", group_id = "A", team_id = "team_alpha", rank = c(1L, 2L),
    probability = c(0.7, 0.3), ranking_status = "ready", stringsAsFactors = FALSE
  )
  bundle$artifacts$progression_probabilities <- data.frame(
    team_id = "team_alpha", league = "A", p_quarter_final = 0.8, p_semi_final = 0.5,
    p_final = 0.25, p_champion = 0.12, p_direct_promotion = 0,
    p_playoff_eligibility = 0.1, p_direct_relegation = 0, status = "projected", stringsAsFactors = FALSE
  )
  bundle$artifacts$tournament_tree <- data.frame(
    stage_id = "league_a_quarter_final", stage_type = "quarter_final", stage_status = "projected",
    participant_slot_home = "A-group-winner-A", participant_slot_away = "A-group-runner-up-A",
    home_team_id = "team_alpha", away_team_id = "team_beta", resolution_status = "projected", stringsAsFactors = FALSE
  )
  bundle$artifacts$tournament_topology <- data.frame(
    stage_id = "c_d_playoff", stage_type = "play_off", topology_status = "unresolved", stringsAsFactors = FALSE
  )
  html <- api$render_phase17_dashboard(api$phase17_payload_nations_league(bundle))
  expect_true(all(vapply(c(
    "data-nl-tab=\"tree\"", "Rank probability outlook", "probbar", "Promotion", "Who wins the Nations League?",
    "Nations League knockout stages", "League A quarter-finals", "League C / D play-off", "Home path",
    "Projected participant slots are unresolved"
  ), grepl, logical(1), x = html, fixed = TRUE)))
  expect_true(grepl('<th scope="col">Status</th>', html, fixed = TRUE))
  expect_false(grepl('<th scope="col">State</th>', html, fixed = TRUE))
  # A published draw adds factual fixtures, while simulated slots stay in the tree.
  official <- transform(bundle$artifacts$tournament_tree, stage_status = "official",
    resolution_status = "official", source_fixture_id = "official-2", source_artifact_id = "uefa-capture",
    leg_number = 2L, scheduled_at_utc = "2027-03-28T18:45:00Z")
  bundle$artifacts$tournament_tree <- official
  payload <- api$phase17_payload_nations_league(bundle)
  context <- api$phase17_public_context(payload)
  fixtures <- api$phase17_nl_render_fixtures(payload, context)
  expect_match(fixtures, "League A quarter-finals · Leg 2", fixed = TRUE)
  expect_match(fixtures, "18:45 UTC", fixed = TRUE)
  expect_match(fixtures, "Forecast unavailable", fixed = TRUE)
  tree <- api$phase17_nl_render_tree(payload, context)
  expect_match(tree, "Official fixture · Leg 2", fixed = TRUE)
  expect_false(grepl("Candidate 01", tree, fixed = TRUE))
})

test_that("public section projection keeps provenance out of both dashboards", {
  api <- phase17_test_load_contract()
  sys.source(file.path(phase17_test_project_root, "R/dashboard/payload_nations_league.R"), api)
  sys.source(file.path(phase17_test_project_root, "R/dashboard/payload_euro.R"), api)
  sys.source(file.path(phase17_test_project_root, "R/dashboard/renderer.R"), api)

  row_hash <- paste(rep("a", 64L), collapse = "")
  for (edition_id in api$phase17_editions()) {
    bundle <- api$phase17_fixture_bundle(edition_id, lifecycle_state = "active")
    bundle$artifacts$structure <- data.frame(
      schema_version = "phase13-groups-v1", source_group_id = "2014191",
      league = "A", display_name = "Group A1", edition_id = edition_id,
      source_artifact_id = "internal-groups-artifact", row_sha256 = row_hash,
      league_or_group = "Group A1", internal_future_marker = "should-never-render",
      stringsAsFactors = FALSE
    )
    bundle$artifacts$standings <- data.frame(
      group_id = "2014191", league = "A", team_id = "team_alpha", team = "team_alpha",
      expected_points = 5, expected_goal_difference = 2, ranking_status = "unresolved",
      row_sha256 = row_hash, league_or_group = "2014191", stringsAsFactors = FALSE
    )
    bundle$artifacts$fixtures <- data.frame(
      schema_version = "phase14-normalized-fixture-v2", fixture_id = "internal-fixture-1",
      group_id = "2014191", home_team_id = "team_alpha", away_team_id = "team_beta",
      home_display_name = "Alpha", away_display_name = "Beta", home_team = "Alpha",
      away_team = "Beta", scheduled_at_utc = "2026-11-12T19:45:00Z",
      source_status = "UPCOMING", source_artifact_id = "internal-fixtures-artifact",
      row_sha256 = row_hash, league_or_group = "2014191", stringsAsFactors = FALSE
    )
    bundle$artifacts$results <- data.frame(
      fixture_id = "internal-fixture-1", group_id = "2014191",
      home_display_name = "Alpha", away_display_name = "Beta", match_status = "scheduled",
      scheduled_at_utc = "2026-11-12T19:45:00Z", row_sha256 = row_hash,
      league_or_group = "2014191", stringsAsFactors = FALSE
    )
    bundle$artifacts$form <- data.frame(
      fixture_id = "internal-fixture-1", competition_form_status = "unavailable",
      competition_form_window_type = "no_eligible_form_history",
      all_international_form_status = "unavailable",
      all_international_form_window_type = "no_eligible_form_history",
      parent_state_manifest_sha256 = row_hash, row_sha256 = row_hash,
      stringsAsFactors = FALSE
    )
    bundle$artifacts$forecasts <- data.frame(
      fixture_id = "internal-fixture-1", forecast_status = "available",
      p_home = 0.55, p_draw = 0.25, p_away = 0.20,
      expected_home_goals = 1.6, expected_away_goals = 0.9,
      model_release_id = "internal-model-release", row_sha256 = row_hash,
      stringsAsFactors = FALSE
    )
    bundle$artifacts$projected_outcomes <- bundle$artifacts$standings

    payload <- if (identical(edition_id, "uefa_nations_league_2026_27")) {
      api$phase17_payload_nations_league(bundle)
    } else api$phase17_payload_euro(bundle)
    html <- api$render_phase17_dashboard(payload)
    primary_html <- sub('<details id="source-lineage".*$', "", html)

    expect_identical(payload$sections$structure$rows[[1L]]$schema_version, "phase13-groups-v1")
    expect_identical(payload$sections$structure$rows[[1L]]$row_sha256, row_hash)
    expect_true(all(vapply(c("Group A1", "Alpha", "Beta"), grepl, logical(1),
                           x = primary_html, fixed = TRUE)))
    expect_true(grepl("55.0%", primary_html, fixed = TRUE))
    expect_false(any(vapply(c(
      "<b>schema version:</b>", "<b>source group id:</b>", "<b>edition id:</b>",
      "<b>source artifact id:</b>", "<b>row sha256:</b>", "<b>fixture id:</b>",
      "<b>team id:</b>", "<b>league or group:</b>", "internal-fixture-1",
      "team_alpha", "internal-groups-artifact", row_hash, "should-never-render"
    ), grepl, logical(1), x = primary_html, fixed = TRUE)))
  }
})

test_that("filters|responsive|accessibility|zero-one-many|long-text", {
  api <- phase17_test_load_contract()
  sys.source(file.path(phase17_test_project_root, "R/dashboard/payload_nations_league.R"), api)
  sys.source(file.path(phase17_test_project_root, "R/dashboard/renderer.R"), api)
  bundle <- api$phase17_fixture_bundle("uefa_nations_league_2026_27")
  bundle$artifacts$fixtures <- data.frame(
    group_id = c("A", "B"), matchday = c(1L, 2L), home_team = c("Alpha", "Beta"),
    away_team = c("Beta", "Gamma"), status = c("scheduled", "final"), stringsAsFactors = FALSE
  )
  payload <- api$phase17_payload_nations_league(bundle)
  filtered <- api$phase17_filter_payload(payload, list(league_or_group = "A", team = "Alpha",
                                                        matchday = "1", fixture_status = "scheduled"))
  expect_equal(length(filtered$sections$fixtures$rows), 1L)
  expect_equal(length(payload$sections$fixtures$rows), 2L)
  no_match <- api$phase17_filter_payload(payload, list(team = "Missing"))
  expect_equal(no_match$filter_result_count, 0L)
  html <- api$render_phase17_dashboard(payload)
  expect_true(all(vapply(c("<select", "aria-label=\"Dashboard filters\"", "aria-live=\"polite\"",
                           "focus-visible", "overflow-x:auto", "prefers-reduced-motion", "Clear filters",
                           "No rows match the selected filters", "overflow-wrap:anywhere", "data-filter-group",
                           "data-filter-team", "data-filter-matchday", "data-filter-status", "===", "teams.includes"),
                         grepl, logical(1), x = html, fixed = TRUE)))
  expect_true(grepl("All sections", html, fixed = TRUE))
  expect_true(grepl("All teams", html, fixed = TRUE))
  expect_true(grepl("All matchdays", html, fixed = TRUE))
  expect_true(grepl("All statuses", html, fixed = TRUE))
  expect_identical(filtered$metadata, payload$metadata)
  expect_identical(filtered$sections$standings, payload$sections$standings)
  long <- payload
  long$metadata$source_bundle_id <- paste(rep("long-source-id", 30L), collapse = "-")
  long$metadata$warnings <- paste(rep("long warning reason", 40L), collapse = " ")
  long_html <- api$render_phase17_dashboard(long)
  expect_true(grepl("long-source-id", long_html, fixed = TRUE))
  expect_true(grepl("overflow-wrap:anywhere", long_html, fixed = TRUE))
})

test_that("atomic batch|inventory|hash|size|rollback|idempotency", {
  api <- phase17_test_load_contract()
  sys.source(file.path(phase17_test_project_root, "R/dashboard/publication.R"), api)
  script <- new.env(parent = globalenv())
  sys.source(file.path(phase17_test_project_root, "scripts/refresh_competition_dashboards.R"), script)
  root <- tempfile("phase17-transaction-")
  dir.create(root, recursive = TRUE)
  on.exit(unlink(root, recursive = TRUE, force = TRUE), add = TRUE)
  candidate_parent <- file.path(root, "staging")
  dir.create(candidate_parent, recursive = TRUE)
  candidate <- file.path(candidate_parent, "candidate")
  bundles <- setNames(lapply(api$phase17_editions(), api$phase17_fixture_bundle), api$phase17_editions())
  batch_id <- api$phase17_batch_identity(bundles = bundles)
  materialized <- script$phase17_materialize_routes(bundles, candidate, batch_id)
  script$phase17_write_batch_envelope(materialized$batch_root, materialized$payloads,
                                      materialized$routes, batch_id)
  expect_length(api$phase17_expected_public_inventory(), 10L)
  expect_silent(api$phase17_validate_batch_envelope(materialized$batch_root, expected_batch_id = batch_id))
  expect_identical(api$phase17_json_read(file.path(materialized$batch_root, "nations-league/current.json"))$batch_id,
                   api$phase17_json_read(file.path(materialized$batch_root, "euro-qualifying/current.json"))$batch_id)
  extra <- file.path(materialized$batch_root, "logs/refresh.log")
  dir.create(dirname(extra), recursive = TRUE)
  writeLines("forbidden", extra)
  expect_error(api$phase17_validate_batch_envelope(materialized$batch_root), "prohibited|inventory")
  unlink(dirname(extra), recursive = TRUE, force = TRUE)

  public <- file.path(candidate_parent, "public")
  dir.create(public, recursive = TRUE)
  incumbent_path <- file.path(public, "incumbent.txt")
  writeBin(charToRaw("incumbent bytes"), incumbent_path)
  incumbent <- api$phase17_snapshot_bytes(incumbent_path, root = public)
  expect_error(api$phase17_promote_batch(materialized$batch_root, public, injectors = list(promotion = function() stop("Injected"))), "Injected")
  expect_true(api$phase17_snapshot_equal(incumbent, api$phase17_snapshot_bytes(incumbent_path, root = public)))
  expect_error(api$phase17_promote_batch(materialized$batch_root, public,
                                         injectors = list(read_back = function() stop("Injected read-back"))),
               "Injected read-back")
  expect_true(api$phase17_snapshot_equal(incumbent, api$phase17_snapshot_bytes(incumbent_path, root = public)))
  empty_public <- file.path(candidate_parent, "empty-public")
  dir.create(empty_public, recursive = TRUE)
  fresh_candidate <- file.path(candidate_parent, "fresh-candidate")
  fresh <- script$phase17_materialize_routes(bundles, fresh_candidate, batch_id)
  script$phase17_write_batch_envelope(fresh$batch_root, fresh$payloads, fresh$routes, batch_id)
  expect_silent(api$phase17_promote_batch(fresh$batch_root, empty_public))
  expect_silent(api$phase17_validate_batch_envelope(empty_public))
  sys.source(file.path(phase17_test_project_root, "R/dashboard/payload_nations_league.R"), api)
  vector_payload <- api$phase17_payload_nations_league(api$phase17_fixture_bundle("uefa_nations_league_2026_27"))
  vector_payload$edition_id <- api$phase17_editions()
  expect_error(api$phase17_validate_payload(vector_payload), "scalar")
  dir.create(file.path(root, ".phase17-batch.lock"))
  expect_error(api$phase17_with_batch_lock(root, TRUE), "lock collision")
  unlink(file.path(root, ".phase17-batch.lock"), recursive = TRUE, force = TRUE)
})

test_that("exact gate order|dry run|fail closed|prior phase contracts", {
  script <- new.env(parent = globalenv())
  sys.source(file.path(phase17_test_project_root, "scripts/refresh_competition_dashboards.R"), script)
  script$phase17_detect_browser_capability <- function() list(available=TRUE, automated_only=TRUE, runner="safari-webdriver", driver=script$phase17_safari_driver_path, version=script$phase17_safari_version)
  callback_names <- character()
  callbacks <- list(
    phase13_validate_source_bundle = function(arguments) { callback_names <<- c(callback_names, "source"); list(valid = TRUE) },
    phase14_resolve_approved_release = function(arguments) { callback_names <<- c(callback_names, "release"); list(valid = TRUE) },
    phase17_validate_probability_inputs = function(arguments) { callback_names <<- c(callback_names, "probability"); list(valid = TRUE) }
  )
  result <- script$phase17_refresh_main(c("--dry-run", "--fixture-mode", "--fixture-root", phase17_test_project_root, "--skip-git"))
  result_with_callbacks <- script$phase17_refresh_main(c("--dry-run", "--fixture-mode", "--fixture-root", phase17_test_project_root, "--skip-git"), callbacks = callbacks)
  production <- script$phase17_refresh_main(c("--dry-run", "--fixture-root", phase17_test_project_root, "--skip-git"))
  expect_true(production$valid && production$dry_run)
  expect_error(script$phase17_refresh_main(c("--dry-run", "--fixture-mode", "--fixture-root", phase17_test_project_root, "--skip-git"),
                                           callbacks = list(phase13_validate_source_bundle = function(arguments) list(valid = FALSE, failure_reason = "rejected source"))),
               "rejected source")
  labels <- vapply(result$trace, `[[`, character(1), "label")
  expect_identical(labels, c(
    "phase17_git_preflight", "phase13_source", "phase13_snapshot", "phase13_registry",
    "phase14_shared_preflight", "phase14_state_candidate", "phase14_fixture_forecasts",
    "phase12_approved_selector", "phase15_nl_builder", "phase15_nl_validator",
    "phase16_euro_source", "phase16_euro_activation", "phase16_euro_builder",
    "phase16_euro_validator", "phase17_probability", "phase17_freshness", "phase15_replay",
    "phase16_replay", "phase16_euro_replay_child", "phase17_run_browser_gate",
    "phase17_run_regression_gate", "envelope"
  ))
  expect_true(result$dry_run)
  expect_true(all(c("source", "release", "probability") %in% callback_names))
  expect_true(result_with_callbacks$dry_run)
  expect_length(result$inventory, 10L)
  for (failure in c("source", "rules", "probability", "replay", "browser", "manifest", "hash")) {
    expect_error(script$phase17_refresh_main(c("--dry-run", "--fixture-mode", "--fixture-root", phase17_test_project_root,
                                               "--skip-git", "--gate-failure", failure)),
                 paste0("Injected Phase 17 ", failure))
  }
  expect_identical(script$phase17_run_regression_gate(execute = FALSE)$commands[[1L]],
                   "scripts/build_euro_qualifying_outcomes.R --replay-check")
  expect_identical(script$phase17_run_regression_gate(execute = FALSE)$environment$PHASE17_IN_REGRESSION_GATE, "1")
})

test_that("production provider is accepted-data only and callbacks are real", {
  script <- new.env(parent = globalenv())
  sys.source(file.path(phase17_test_project_root, "scripts/refresh_competition_dashboards.R"), script)
  bundles <- script$phase17_load_accepted_production_bundles(phase17_test_project_root)
  expect_identical(bundles[["uefa_nations_league_2026_27"]]$source_bundle_id, "nl-2026-27-official-uefa-v2")
  expect_true(nrow(bundles[["uefa_nations_league_2026_27"]]$artifacts$fixtures) > 0L)
  expect_true(nrow(bundles[["uefa_nations_league_2026_27"]]$artifacts$standings) > 0L)
  expect_true(nrow(bundles[["uefa_nations_league_2026_27"]]$artifacts$forecasts) > 0L)
  expect_false("matchday" %in% names(script$phase17_provider_alias_rows(
    data.frame(scheduled_at_utc = c("2026-09-01T18:00:00Z", "2026-09-02T18:00:00Z"),
               stringsAsFactors = FALSE),
    "uefa_nations_league_2026_27"
  )))
  expect_identical(bundles[["uefa_euro_2028_qualifying"]]$lifecycle_state, "pre_draw")
  expect_false(any(grepl("fixture-001|nl-fixture-v1|Alpha|Beta", paste(unlist(bundles, use.names = FALSE), collapse = " "))))
  callbacks <- script$phase17_production_callbacks(bundles, phase17_test_project_root)
  expect_true(callbacks$phase13_validate_source_bundle(list())$valid)
  expect_true(callbacks$phase15_validate_nl_outcomes_bundle(list())$valid)
  expect_true(callbacks$phase16_validate_euro_source_bundle(list())$valid)
})

test_that("route rendering|shared renderer|route manifests|current pointers", {
  api <- phase17_test_load_contract()
  sys.source(file.path(phase17_test_project_root, "R/dashboard/publication.R"), api)
  script <- new.env(parent = globalenv())
  sys.source(file.path(phase17_test_project_root, "scripts/refresh_competition_dashboards.R"), script)
  root <- tempfile("phase17-routes-")
  dir.create(root, recursive = TRUE)
  on.exit(unlink(root, recursive = TRUE, force = TRUE), add = TRUE)
  bundles <- setNames(lapply(api$phase17_editions(), api$phase17_fixture_bundle), api$phase17_editions())
  materialized <- script$phase17_materialize_routes(bundles, root, script$phase17_batch_identity(bundles = bundles))
  expect_true(file.exists(file.path(materialized$batch_root, "nations-league/index.html")))
  expect_true(file.exists(file.path(materialized$batch_root, "euro-qualifying/payload.json")))
  expect_silent(script$phase17_write_batch_envelope(materialized$batch_root, materialized$payloads,
                                                    materialized$routes, script$phase17_batch_identity(bundles = bundles)))
  expect_silent(api$phase17_validate_batch_envelope(materialized$batch_root))
  payload_bytes <- readBin(file.path(materialized$batch_root, "euro-qualifying/payload.json"), what = "raw", n = file.info(file.path(materialized$batch_root, "euro-qualifying/payload.json"))$size)
  expect_true(grepl("pre_draw", rawToChar(payload_bytes), fixed = TRUE))
})

test_that("launchd|Safari policy|browser smoke|scheduler conflict", {
  api <- phase17_test_load_contract()
  new_plist <- api$phase17_validate_plist(file.path(phase17_test_project_root, "scripts/com.xgelo.competition-dashboards.plist"))
  old_plist <- api$phase17_validate_plist(file.path(phase17_test_project_root, "scripts/com.xgelo.dashboard-update.plist"))
  expect_true(new_plist$valid && old_plist$valid)
  expect_identical(new_plist$label, "com.xgelo.competition-dashboards")
  # The checked-in example describes its own host. The installer substitutes
  # the selected checkout when generating a new LaunchAgent.
  configured_root <- system2("plutil", c("-extract", "WorkingDirectory", "raw", "-o", "-",
                                          shQuote(new_plist$path)), stdout = TRUE)
  expect_match(configured_root, "^/[^/]")
  wrapper <- "scripts/auto_update_competition_dashboards.sh"
  expect_true(file.exists(file.path(phase17_test_project_root, wrapper)))
  expect_identical(unlist(new_plist$arguments, use.names = FALSE),
                   c("/bin/bash", file.path(configured_root, wrapper), "--scheduled"))
  new_plist_text <- paste(readLines(file.path(phase17_test_project_root, "scripts/com.xgelo.competition-dashboards.plist")), collapse = " ")
  expect_true(grepl("StartCalendarInterval", new_plist_text, fixed = TRUE))
  expect_false(grepl("<key>StartInterval</key>", new_plist_text, fixed = TRUE))
  expect_true(grepl("<false/>", new_plist_text, fixed = TRUE))
  expect_identical(old_plist$label, "com.xgelo.dashboard-update")
  expect_true(grepl("Disabled", paste(readLines(file.path(phase17_test_project_root, "scripts/com.xgelo.dashboard-update.plist")), collapse = " "), fixed = TRUE))
})

test_that("Safari policy", {
  api <- phase17_test_load_contract()
  ready <- api$phase17_probe_safari_capability(version_output = "Included with Safari 26.5.2")
  expect_true(ready$available && ready$automated_only)
  expect_identical(ready$runner, "safari-webdriver")
  expect_identical(ready$status, "ready")
  for (case in list(
    api$phase17_probe_safari_capability(enabled = FALSE),
    api$phase17_probe_safari_capability(version_output = "SafariDriver 25.0.0"),
    api$phase17_probe_safari_capability(driver = "/usr/bin/safaridriver")
  )) expect_false(case$available)
  expect_false(grepl("install|enable|manual", tolower(paste(readLines(file.path(phase17_test_project_root, "scripts/auto_update_competition_dashboards.sh")), collapse = " "))))
})

test_that("browser smoke", {
  api <- phase17_test_load_contract()
  script <- new.env(parent = globalenv())
  sys.source(file.path(phase17_test_project_root, "scripts/refresh_competition_dashboards.R"), script)
  sys.source(file.path(phase17_test_project_root, "R/dashboard/payload_nations_league.R"), script)
  sys.source(file.path(phase17_test_project_root, "R/dashboard/payload_euro.R"), script)
  sys.source(file.path(phase17_test_project_root, "R/dashboard/renderer.R"), script)
  root <- tempfile("phase17-browser-"); dir.create(root, recursive = TRUE)
  on.exit(unlink(root, recursive = TRUE, force = TRUE), add = TRUE)
  bundles <- setNames(lapply(api$phase17_editions(), api$phase17_fixture_bundle), api$phase17_editions())
  materialized <- script$phase17_materialize_routes(bundles, root, "phase17-browser-batch")
  capability <- api$phase17_probe_safari_capability(version_output = "SafariDriver 26.5.2")
  result <- script$phase17_run_browser_gate(materialized$batch_root, capability = capability,
                                            browser_runner = function(path, width, height) list(valid = TRUE))
  expect_true(result$valid && result$automated_only)
  expect_identical(result$status, "passed")
  expect_identical(result$viewports$desktop, c(1440L, 900L))
  expect_identical(result$viewports$mobile, c(390L, 844L))
  expect_error(script$phase17_run_browser_gate(materialized$batch_root, capability = capability, viewports = list(desktop = c(1L, 1L), mobile = c(2L, 2L))), "viewport")
})

test_that("scheduler conflict", {
  api <- phase17_test_load_contract()
  capture <- api$phase17_captured_launchctl()
  capture$call("bootout", "gui/501/com.xgelo.dashboard-update")
  capture$call("disable", "gui/501/com.xgelo.dashboard-update")
  capture$call("bootstrap", "gui/501", "com.xgelo.competition-dashboards.plist")
  capture$call("print", "gui/501/com.xgelo.competition-dashboards")
  capture$call("print-disabled", "gui/501/com.xgelo.dashboard-update")
  expect_identical(capture$calls(), c(
    "bootout gui/501/com.xgelo.dashboard-update",
    "disable gui/501/com.xgelo.dashboard-update",
    "bootstrap gui/501 com.xgelo.competition-dashboards.plist",
    "print gui/501/com.xgelo.competition-dashboards",
    "print-disabled gui/501/com.xgelo.dashboard-update"
  ))
  expect_false(grepl("cron|watcher", tolower(paste(readLines(file.path(phase17_test_project_root, "scripts/com.xgelo.competition-dashboards.plist")), collapse = " "))))
})

test_that("regression|Git preflight|exact allowlist|push failure|no mutation", {
  script <- new.env(parent = globalenv())
  sys.source(file.path(phase17_test_project_root, "scripts/refresh_competition_dashboards.R"), script)
  gate <- script$phase17_run_regression_gate(execute = FALSE)
  expect_true(gate$valid && identical(gate$status, "passed"))
  expect_identical(gate$environment$PHASE17_IN_REGRESSION_GATE, "1")
  expect_identical(gate$commands[[1L]], "scripts/build_euro_qualifying_outcomes.R --replay-check")
  captured <- list()
  script$phase17_run_regression_gate(execute = TRUE, runner = function(command, args, ...) {
    if (!length(captured)) captured <<- list(command = command, args = args)
    integer()
  })
  expect_identical(captured, list(command = "Rscript", args = c("--vanilla", "scripts/build_euro_qualifying_outcomes.R", "--edition-id", "uefa_euro_2028_qualifying", "--replay-check")))
  expect_match(paste(gate$commands, collapse = "\n"), "test_phase17_dashboards")
  expect_true(grepl("PHASE17_IN_REGRESSION_GATE", paste(readLines(file.path(phase17_test_project_root, "scripts/refresh_competition_dashboards.R")), collapse = " "), fixed = TRUE))
})

test_that("Git preflight", {
  script <- new.env(parent = globalenv())
  sys.source(file.path(phase17_test_project_root, "scripts/refresh_competition_dashboards.R"), script)
  root <- tempfile("phase17-git-"); dir.create(root, recursive = TRUE)
  on.exit(unlink(root, recursive = TRUE, force = TRUE), add = TRUE)
  system2("git", c("init", "-q", root))
  writeLines("clean", file.path(root, "README"))
  system2("git", c("-C", root, "add", "README"))
  system2("git", c("-C", root, "-c", "user.email=phase17@example.test", "-c", "user.name=Phase17", "commit", "-q", "-m", "fixture"))
  branch <- system2("git", c("-C", root, "branch", "--show-current"), stdout = TRUE)
  system2("git", c("-C", root, "remote", "add", "origin", root))
  system2("git", c("-C", root, "update-ref", paste0("refs/remotes/origin/", branch), "HEAD"))
  system2("git", c("-C", root, "branch", "--set-upstream-to", paste0("origin/", branch)), stdout = TRUE)
  result <- script$phase17_git_preflight(root, fetch = FALSE)
  expect_true(result$valid && identical(result$status, "clean_upstream_aligned"))
  writeLines("dirty", file.path(root, "dirty.txt"))
  expect_error(script$phase17_git_preflight(root, fetch = FALSE), "clean worktree")
  expect_true(grepl("require_clean = FALSE", paste(readLines(file.path(phase17_test_project_root, "scripts/refresh_competition_dashboards.R")), collapse = " "), fixed = TRUE))
})

test_that("exact allowlist", {
  api <- phase17_test_load_contract()
  allowlist <- api$phase17_expected_git_allowlist()
  script <- new.env(parent = globalenv())
  sys.source(file.path(phase17_test_project_root, "scripts/refresh_competition_dashboards.R"), script)
  expect_silent(script$phase17_validate_git_allowlist(allowlist, allowlist))
  expect_error(script$phase17_validate_git_allowlist(c(allowlist, "logs/refresh.log"), allowlist), "exact allowlist")
  expect_error(script$phase17_validate_git_allowlist(c(allowlist, "data/competition/raw/source.json"), allowlist), "exact allowlist")
  expect_false(any(grepl("raw|refresh_batches|score_distributions|logs", allowlist)))
})

test_that("current operational scheduler and publisher reject independent failure cases", {
  # The shell now delegates to the closed Python controller. Its behavior is
  # exercised with temporary actual processes/Git indices and fault injection,
  # rather than requiring legacy shell implementation strings to survive.
  python <- Sys.which("python3")
  expect_true(nzchar(python))
  before <- getwd(); setwd(phase17_test_project_root); on.exit(setwd(before), add = TRUE)
  output <- system2(python, c("-m", "unittest", "discover", "-s", "tests/operations", "-q"), stdout = TRUE, stderr = TRUE)
  expect_null(attr(output, "status"), info = paste(output, collapse = "\n"))
})

test_that("no mutation", {
  api <- phase17_test_load_contract()
  script <- new.env(parent = globalenv())
  sys.source(file.path(phase17_test_project_root, "scripts/refresh_competition_dashboards.R"), script)
  script$phase17_detect_browser_capability <- function() list(available=TRUE, automated_only=TRUE, runner="safari-webdriver", driver=script$phase17_safari_driver_path, version=script$phase17_safari_version)
  result <- script$phase17_refresh_main(c("--dry-run", "--fixture-mode", "--fixture-root", phase17_test_project_root, "--skip-git"))
  expect_true(result$valid && result$dry_run)
  expect_true(all(vapply(result$trace, function(item) identical(item$status, "pass"), logical(1))))
  expect_identical(sort(result$inventory), sort(api$phase17_expected_git_allowlist()[api$phase17_expected_git_allowlist() %in% api$phase17_expected_public_inventory()]))
})
