#!/usr/bin/env Rscript
# Fixed source and release. Ordinary invocation is a read-only check.
# Trial writes are confined to the controller's private candidate workspace.
set.seed(16017L)

euro_refresh_runtime <- function(root) {
  acq <- new.env(parent = globalenv())
  sys.source(file.path(root, "scripts/acquire_uefa_snapshot.R"), acq)
  api <- new.env(parent = globalenv())
  sys.source(file.path(root, "scripts/build_euro_qualifying_outcomes.R"), api)
  api$phase16_euro_cli_ensure_simulation()
  list(api = api, acquisition = acq)
}

euro_refresh_candidate <- function(root, feed, runtime) {
  api <- runtime$api
  acq <- runtime$acquisition
  candidate <- api$euro_source_candidate(feed, acq, root)
  api$euro_accept_source(candidate, acq, root)
  edition <- uefa_euro_edition_id()
  source <- api$phase16_euro_cli_read_source(root, edition,
    acq$phase13_acquire_load_edition_context(edition, project_root = root)$edition_registry)
  api$euro_check_raw(root, list(manifest = source$source_manifest, tables = source$resources))
  api$euro_capture_cards(source$resources$results, root, acq$phase13_acquire_fetch_structured_url)
  state <- api$euro_build_state(root, feed$report$retrieved_at_utc, replay = TRUE)
  state <- api$euro_stage_state(state, root, file.path(root, "outputs/competition", edition))
  result <- api$phase16_build_euro_qualifying_outcomes_main(
    c("--edition-id", edition, "--seed", "16017", "--simulations", "10000", "--replay-check"),
    project_root = root)
  api$euro_require(isTRUE(result$validation) && isTRUE(result$source_validation) &&
    isTRUE(result$replay_verified) && identical(result$candidate$candidate_status, "active"),
    "independent replay or qualification validation failed")
  handoff <- api$uefa_euro_read_registered_nl_handoff(root)
  api$euro_check_projection(result$candidate, state, handoff, feed$report$retrieved_at_utc, 10000L)
  disk <- api$phase16_write_euro_outcomes_bundle(result$candidate, project_root = root)
  compared <- api$phase16_compare_euro_outcomes_replays(result$candidate, disk)
  api$euro_require(isTRUE(compared$valid) && isTRUE(compared$identical), "outcomes read-back failed")
  api$euro_check_projection(disk, state, handoff, feed$report$retrieved_at_utc, 10000L)
  api$euro_replay_receipt(api, result, disk, state, root)
  list(simulations = 10000L, replay_verified = TRUE, outcomes_manifest_sha256 = disk$manifest_sha256,
    state_manifest_sha256 = state$state_manifest_sha256)
}

# Read-only diagnostic. It cannot grant forecast authority or write outcomes.
# Inspect support only on UEFA's identified, timed, unplayed matches. The
# current NL ratings serve only as a provisional diagnostic.
euro_support_audit <- function(root, feed, api) {
  payload <- feed$matches
  b <- api$euro_state_tools(root)$builder
  euro_require <- api$euro_require
  nl_elo_time <- api$nl_elo_time
  registry <- read.csv(file.path(root, "data/competition/registries/team_identity.csv"),
    colClasses = "character", stringsAsFactors = FALSE)
  input <- b$nl_elo_validate_accepted_state(root, b$phase15_nl_read_source_bundle(root),
    b$phase15_nl_read_phase14_state_bundle(root), registry)
  as_of <- feed$report$retrieved_at_utc
  euro_require(nl_elo_time(input$provenance$as_of_utc) <= nl_elo_time(as_of), "ratings newer than source")
  known <- Filter(function(m) !isTRUE(m$homeTeam$isPlaceHolder) && !isTRUE(m$awayTeam$isPlaceHolder) &&
    m$status == "UPCOMING" && api$euro_utc(m$kickOffTime$dateTime) &&
    nl_elo_time(m$kickOffTime$dateTime) > nl_elo_time(as_of), payload)
  if (!length(known)) return(list(timed_pairs = 0L))
  team <- function(t) registry$team_id[match(t$id, registry$uefa_source_team_id)]
  matches <- do.call(rbind, lapply(known, function(m) data.frame(
    edition_id = uefa_euro_edition_id(), fixture_id = paste0(uefa_euro_edition_id(), "-", m$id),
    home_team_id = team(m$homeTeam), away_team_id = team(m$awayTeam), source_status = "UPCOMING",
    scheduled_at_utc = m$kickOffTime$dateTime, confirmed_kickoff_at_utc = m$kickOffTime$dateTime,
    kickoff_confirmed = TRUE, venue = api$euro_venue(m), stringsAsFactors = FALSE)))
  release_root <- file.path(root, "outputs/releases")
  release <- euro_resolve_approved_release(release_root)
  adapted <- b$phase14_adapt_matches_for_forecast(matches, registry)
  features <- b$phase14_build_release_features(adapted, release, elo_ratings = input$ratings, team_registry = registry)
  euro_require(isTRUE(features$cutoff_safe) && identical(features$feature_evidence_status, "available"),
    "incomplete support diagnostic inputs")
  # Use the release's exact per-team count law. No grid normalization or
  # probability publication is performed on this path.
  means <- benchmark_nb_means(release$model, features$feature_table)
  g <- release$support_max
  tail <- vapply(seq_len(nrow(matches)), function(i) {
    p <- sum(stats::dnbinom(0:g, size = means$home_theta, mu = means$home[i]))
    q <- sum(stats::dnbinom(0:g, size = means$away_theta, mu = means$away[i]))
    max(0, 1 - p*q)
  }, numeric(1L))
  # Independent upper tails retain precision even below machine epsilon.
  home <- stats::pnbinom(g, size = means$home_theta, mu = means$home, lower.tail = FALSE)
  away <- stats::pnbinom(g, size = means$away_theta, mu = means$away, lower.tail = FALSE)
  analytical <- home + away - home * away
  euro_require(all(is.finite(c(tail, analytical))), "non-finite probability outside score support")
  bad <- tail > 1e-10 | analytical > 1e-10
  list(timed_pairs = nrow(matches), rating_snapshot = input$provenance$as_of_utc,
    release_id = release$release_identity$release_id,
    parent_release_id = release$parent_release_identity$release_id,
    release_manifest_sha256 = release$release_identity$manifest_sha256,
    score_support_max = g, score_cell_count = (g + 1L)^2, tail_limit = "1e-10", unsupported_pairs = sum(bad),
    unsupported_fixture_ids = as.list(sort(sub("^.*-", "", matches$fixture_id[bad]))),
    maximum_tail = sprintf("%.6g", max(tail)), analytical_maximum_tail = sprintf("%.6g", max(analytical)))
}

euro_refresh_main <- function(args = commandArgs(trailingOnly = TRUE)) {
  if (!length(args)) args <- "--check-source"
  if (length(args) != 1L || !args %in% c("--check-source","--check-support","--candidate"))
    stop("Use --check-source, --check-support or the competition refresh controller", call. = FALSE)
  root <- normalizePath(getwd(), mustWork = TRUE)
  build <- identical(args, "--candidate")
  if (build && (!identical(root, Sys.getenv("XGELO_EURO_CANDIDATE")) ||
      basename(root) != "euro-candidate" || file.exists(file.path(root, ".git"))))
    stop("Candidate writes require the private competition refresh workspace", call. = FALSE)
  runtime <- euro_refresh_runtime(root)
  api <- runtime$api
  acq <- runtime$acquisition
  report <- list(edition_id = uefa_euro_edition_id(), status = "blocked", source_ready = FALSE)
  report <- tryCatch({
    feed <- api$euro_capture_feed(root, acq$phase13_acquire_fetch_structured_url)
    report <- feed$report
    report$status <- if (isTRUE(report$source_ready)) "source_ready" else "pending"
    if (identical(args, "--check-support")) report$support_diagnostic <- euro_support_audit(root, feed, api)
    if (build && isTRUE(report$source_ready)) {
      report <- c(report, euro_refresh_candidate(root, feed, runtime))
      report$status <- "validated"
    }
    report
  }, error = function(error) {
    report$status <- "blocked"
    report$reason <- substr(conditionMessage(error), 1L, 400L)
    report
  })
  report$forecast_authority_granted <- FALSE
  if (build) jsonlite::write_json(report, file.path(root, "euro-check.json"), auto_unbox = TRUE, na = "null")
  cat("EURO_CHECK ", jsonlite::toJSON(report, auto_unbox = TRUE, na = "null"), "\n", sep = "")
  if (report$status == "blocked") stop("EURO qualification candidate blocked", call. = FALSE)
  invisible(report)
}

if (sys.nframe() == 0L) euro_refresh_main()
