# Active EURO qualification marginals are validated both after replay and
# before translating an installed graph to the public dashboard contract.
euro_check_projection <- function(outcomes, state, handoff, as_of, minimum = 1L) {
  id <- uefa_euro_edition_id()
  get_table <- function(key) outcomes$artifacts[[paste0("outcomes/", key, ".csv")]]
  meta <- get_table("simulation_metadata")
  f <- get_table("fixture_forecast_form")
  positions <- get_table("projected_standings")
  ranks <- get_table("projected_rankings")
  ledger <- get_table("qualification_ledger")
  paths <- get_table("team_path_probabilities")
  fixtures <- state$state_artifacts[["state/canonical_matches.csv"]]
  forecasts <- state$state_artifacts[["state/forecasts.csv"]]
  status <- state$state_artifacts[["state/forecast_status.csv"]]
  ids <- sort(unique(as.character(fixtures$home_team_id)), method = "radix")
  interim <- euro_interim(handoff, ids)
  n <- as.numeric(meta$simulation_count)
  rules <- uefa_euro_2026_28_rules()
  euro_require(identical(meta$model_release_id, euro_score_id()) &&
    identical(meta$release_selector_sha256, euro_score_selector_hash()),
    "qualification projection has the wrong EURO scoring release")
  euro_require(nrow(meta) == 1L && identical(meta$status, "active") && meta$edition_id == id &&
    is.finite(n) && n == floor(n) && n >= minimum && meta$scenario_status == "resolved" &&
    meta$simulation_seed == 16017L && meta$probability_sampling_policy == "calibrated_1x2" &&
    meta$scoreline_conditioning_policy == "calibrated_1x2_conditional_score_grid" &&
    meta$penalty_resolution_policy == "seeded_bernoulli_0.5" &&
    meta$draw_policy_sha256 == phase16_euro_default_draw_conditions()$draw_conditions_sha256 &&
    meta$ruleset_sha256 == uefa_euro_ruleset_sha256(rules) &&
    meta$state_manifest_sha256 == state$state_manifest_sha256 &&
    meta$generated_at_utc == as_of, "unverified qualification simulation")
  for (field in c("source_bundle_id","source_bundle_sha256","model_release_id","model_data_cutoff",
      "release_manifest_sha256","release_selector_sha256")) {
    euro_require(all(meta[[field]] == state$state_manifest[[field]]) &&
      all(meta[[field]] == outcomes$manifest[[field]]), paste("wrong parent", field))
  }
  for (field in c("model_sha256","calibrator_sha256")) {
    euro_require(all(state$state_manifest[[field]] == outcomes$manifest[[field]][1L]) &&
      all(outcomes$manifest[[field]] == outcomes$manifest[[field]][1L]) &&
      grepl("^[0-9a-f]{64}$", outcomes$manifest[[field]][1L]), paste("wrong release", field))
  }
  for (field in c("forecast_status","forecasts","score_distributions")) {
    key <- if (field == "score_distributions") "local/score_distributions.rds" else paste0("state/", field, ".csv")
    hash <- state$state_manifest$content_sha256[match(key, state$state_manifest$artifact_path)]
    euro_require(meta[[paste0(field,"_sha256")]] == hash &&
      all(f[[paste0("parent_",field,"_sha256")]] == hash), "incorrect forecast inputs")
  }
  available <- f$forecast_status == "available"
  for (field in c("model_release_id","release_manifest_sha256","release_selector_sha256","model_sha256")) {
    euro_require(field %in% names(f) && all(f[[field]][available] == state$state_manifest[[field]][1L]),
      paste("wrong fixture scoring release", field))
  }
  euro_require(nrow(f) == 192L && length(ids) == 54L && nrow(fixtures) == nrow(f) &&
    !anyDuplicated(f$fixture_id) && setequal(f$fixture_id, fixtures$fixture_id) &&
    setequal(f$fixture_id[available], forecasts$fixture_id) &&
    setequal(status$fixture_id[status$forecast_status == "available"], forecasts$fixture_id) &&
    all(f$primary_probability_view[available] == "calibrated_1x2") &&
    all(f$forecast_status[!available] == "unavailable" & f$suppression_reason[!available] == "status_ineligible") &&
    setequal(status$fixture_id[status$forecast_status == "suppressed" &
      status$suppression_reason == "status_ineligible"], f$fixture_id[!available]) &&
    all(f$parent_state_manifest_sha256 == meta$state_manifest_sha256), "match forecast coverage mismatch")
  close <- function(x, y) all(is.finite(x) & is.finite(y) & abs(x-y) <= 1e-10)
  p <- matrix(0, sum(available), 3L)
  for (field in c("p_home","p_draw","p_away","expected_home_goals","expected_away_goals")) {
    x <- as.numeric(f[[field]])
    y <- as.numeric(forecasts[[field]][match(f$fixture_id[available], forecasts$fixture_id)])
    euro_require(close(x[available], y) && all(is.na(x[!available])), "fixture prediction mismatch")
    if (startsWith(field, "p_")) p[,match(field,c("p_home","p_draw","p_away"))] <- x[available]
  }
  euro_require(all(p >= 0 & p <= 1) && close(rowSums(p), 1), "invalid match probabilities")
  for (tab in list(positions, ranks, ledger, paths)) {
    value <- as.numeric(tab$probability)
    euro_require(setequal(tab$team_id, ids) && all(tab$projection_run_id == meta$projection_run_id) &&
      all(value >= 0 & value <= 1) && close(n*value, round(n*value)), "projection or probability mismatch")
  }
  euro_require(nrow(positions) == 246L && all(ledger$tiebreak_evidence_ids == interim$manifest) &&
    all(paths$status == "available") && all(paths$state_manifest_sha256 == meta$state_manifest_sha256) &&
    all(ledger$simulation_count == n) && all(paths$simulation_count == n), "incomplete qualification lineage")
  for (tab in list(positions, ranks)) {
    group <- if (identical(tab, positions)) tab$group_id else "overall"
    key <- paste(group, tab$rank)
    euro_require(!anyDuplicated(paste(tab$team_id, tab$rank)) &&
      close(tapply(as.numeric(tab$probability), key, sum), 1) &&
      close(tapply(as.numeric(tab$probability), tab$team_id, sum), 1), "rank probabilities do not sum to one")
  }
  vector_for <- function(rows, field, key) {
    tab <- rows[rows[[field]] == key, ]
    euro_require(nrow(tab) == 54L && setequal(tab$team_id, ids), paste("incomplete path", key))
    as.numeric(tab$probability[match(ids, tab$team_id)])
  }
  path <- function(key) vector_for(paths, "path_id", key)
  route <- function(key) vector_for(ledger, "place_type", key)
  euro_require(nrow(paths) == 324L && nrow(ledger) == 378L &&
    close(sum(path("qualified")), 24) && close(sum(path("direct")), 20) &&
    close(sum(route("group_winner")), 12) && close(sum(route("best_runner_up")), 8) &&
    close(path("qualified") + route("eliminated"), 1) &&
    close(path("direct"), route("group_winner") + route("best_runner_up")) &&
    close(route("group_winner"), vector_for(positions, "rank", 1L)) &&
    close(path("host_reserved"), route("host_reserved")) &&
    all(path("host_reserved")[!ids %in% euro_hosts()] == 0) && sum(path("host_reserved")) <= 2 + 1e-10 &&
    close(path("qualified"), path("direct") + path("host_reserved") + path("playoff_winner")) &&
    close(path("playoff_winner"), route("playoff_winner")) &&
    close(path("playoff"), route("playoff_runner_up") + path("via_nl")) &&
    close(path("via_nl"), route("playoff_nations_league")) &&
    all(path("playoff_winner") <= path("playoff")) &&
    all(path("direct") + path("host_reserved") + path("playoff") <= 1 + 1e-10),
    "inconsistent qualification allocation")
  invisible(TRUE)
}

# The installed replay receipt binds both fresh processes, the order probe and
# the repeated simulation to the canonical nine-file outcome inventory. The
# receipt is private and is never used in place of reopening the release.
euro_replay_receipt <- function(api, result, disk, state, root) {
  expected <- api$phase16_euro_cli_replay_fingerprint(list(candidate = disk))$artifact_hashes
  replay <- result$replay
  for (run in list(replay$normal, replay$reversed, replay$repeated,
      replay$fresh_process$first, replay$fresh_process$second)) {
    euro_require(identical(run$artifact_hashes, expected), "replay and installed outcomes differ")
  }
  path <- file.path(root, "outputs/competition", uefa_euro_edition_id(), "verification", "qualification.json")
  dir.create(dirname(path), showWarnings = FALSE, recursive = TRUE)
  jsonlite::write_json(list(version = "euro-qualification-replay-v1", simulations = result$simulations,
    seed = result$seed, state_manifest_sha256 = state$state_manifest_sha256,
    outcomes_manifest_sha256 = disk$manifest_sha256, validations = c("normal","reversed","repeated","child1","child2"),
    artifacts = as.list(expected)), path, auto_unbox = TRUE)
  euro_verify_receipt(api, disk, state, root)
}

euro_verify_receipt <- function(api, disk, state, root) {
  path <- file.path(root, "outputs/competition", uefa_euro_edition_id(), "verification", "qualification.json")
  euro_require(file.exists(path) && !nzchar(Sys.readlink(path)), "missing independent replay evidence")
  receipt <- jsonlite::read_json(path, simplifyVector = FALSE)
  expected <- api$phase16_euro_cli_replay_fingerprint(list(candidate = disk))$artifact_hashes
  euro_require(identical(receipt$version, "euro-qualification-replay-v1") &&
    receipt$simulations == 10000L && receipt$seed == 16017L &&
    identical(receipt$state_manifest_sha256, state$state_manifest_sha256) &&
    identical(receipt$outcomes_manifest_sha256, disk$manifest_sha256) &&
    identical(unlist(receipt$validations), c("normal","reversed","repeated","child1","child2")) &&
    identical(receipt$artifacts, as.list(expected)), "independent replay evidence mismatch")
  invisible(TRUE)
}
