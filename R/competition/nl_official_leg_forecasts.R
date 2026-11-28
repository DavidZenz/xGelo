# Standalone regulation-time probabilities for confirmed Nations League knockout legs.
# The receipt is independent of the group state and tournament simulation. Every read
# reproduces it from the accepted fixture capture, verified local ratings and sealed model.
nl_leg_receipt_path <- function(project_root) {
  file.path(project_root, "outputs/competition/uefa_nations_league_2026_27/official_leg_forecasts/forecasts.json")
}

nl_leg_upcoming <- function(capture, cutoff) {
  rows <- capture$capture
  kickoff <- nl_elo_time(rows$scheduled_at_utc, required = FALSE)
  complete_teams <- !is.na(rows$home_team_id) & nzchar(rows$home_team_id) &
    !is.na(rows$away_team_id) & nzchar(rows$away_team_id)
  eligible <- rows$stage_status %in% "official" & toupper(rows$source_status) %in% c("UPCOMING", "SCHEDULED", "TIMED") &
    complete_teams & !is.na(kickoff) & kickoff > nl_elo_time(cutoff)
  legs <- rows[eligible, , drop = FALSE]
  legs$source_fixture_id <- as.character(legs$source_fixture_id)
  legs[order(legs$source_fixture_id, method = "radix"), , drop = FALSE]
}

nl_leg_venues <- function(capture, legs) {
  modes <- rep("listed_home_advantage", nrow(legs))
  roles <- rep("home", nrow(legs))
  if (length(modes) && identical(capture$manifest$validation_status[[1L]], "valid_official_match_feed")) {
    feed <- jsonlite::fromJSON(capture$paths$raw_path, simplifyVector = FALSE)
    ids <- vapply(feed, function(match) as.character(match$id), character(1))
    index <- match(legs$source_fixture_id, ids)
    if (anyNA(index) || anyDuplicated(ids)) stop("Official leg venue evidence lacks unique fixture identity")
    for (i in seq_along(index)) {
      match <- feed[[index[[i]]]]
      host <- match$stadium$countryCode
      if (is.null(host) || length(host) != 1L || is.na(host) || !nzchar(host)) next
      if (identical(host, match$homeTeam$countryCode)) {
        modes[i] <- "listed_home_confirmed"
      } else if (identical(host, match$awayTeam$countryCode)) {
        roles[i] <- "away"
        modes[i] <- "away_ground_confirmed"
      } else {
        roles[i] <- "neutral"
        modes[i] <- "neutral_ground_confirmed"
      }
    }
  }
  data.frame(venue = roles, venue_assumption = modes, stringsAsFactors = FALSE)
}

nl_leg_build_receipt <- function(project_root, local_elo, capture) {
  cutoff <- local_elo$provenance$as_of_utc
  if (!identical(capture$manifest$source_bundle_sha256[[1L]], local_elo$provenance$source_bundle_sha256) ||
      length(cutoff) != 1L || nl_elo_time(capture$manifest$retrieved_at_utc[[1L]]) > nl_elo_time(cutoff))
    stop("Official leg ratings and knockout capture have different source authority")
  releases <- file.path(project_root, "outputs/releases")
  release <- phase14_resolve_approved_release(file.path(releases, "approved_release.csv"), releases)
  legs <- nl_leg_upcoming(capture, cutoff)
  venues <- nl_leg_venues(capture, legs)
  rows <- legs[c("source_fixture_id", "stage_id", "leg_number", "home_team_id", "away_team_id",
    "scheduled_at_utc", "source_artifact_id")]
  rows$fixture_id <- rows$source_fixture_id
  rows$venue_assumption <- venues$venue_assumption
  rows$return_leg_assumption <- ifelse(rows$leg_number == 2L, "first_leg_aggregate_excluded", "not_applicable")
  rows$forecast_scope <- rep("regulation_time_1x2", nrow(rows))
  rows$information_cutoff_utc <- rep(cutoff, nrow(rows))
  if (nrow(rows)) {
    legs$fixture_id <- legs$source_fixture_id
    legs$match_id <- legs$fixture_id
    legs$venue <- venues$venue
    legs$confirmed_kickoff_at_utc <- legs$scheduled_at_utc
    legs$kickoff_confirmed <- TRUE
    legs$feature_cutoff_utc <- cutoff
    registries <- file.path(project_root, "data/competition/registries")
    predictions <- phase14_build_fixture_forecasts(legs, resolved_release = release,
      team_registry = file.path(registries, "team_identity.csv"), edition_registry = file.path(registries, "competition_editions.csv"),
      national_team_xg_registry = file.path(registries, "national_team_xg_sources.csv"), elo_ratings = local_elo$ratings,
      model_manifest_path = file.path(project_root, "outputs/benchmarks/rolling_tournaments/phase09-baselines-frozen/manifests/model_manifests.csv"),
      generated_at_utc = cutoff, edition_lifecycle_state = "scheduled", invalid_score_support = "suppress")
    available <- predictions$forecasts
    if (nrow(available)) nl_elo_validate_forecast_evidence(local_elo, available, legs)
    status <- predictions$fixture_status
    status_index <- match(rows$fixture_id, status$fixture_id)
    if (anyNA(status_index) || anyDuplicated(status$fixture_id) || nrow(status) != nrow(rows))
      stop("Official leg forecast status coverage is incomplete")
    fields <- c("forecast_status", "suppression_reason", "feature_cutoff_utc", "model_data_cutoff",
      "latest_evidence_at_utc", "model_release_id", "model_sha256", "calibrator_sha256")
    rows[fields] <- status[status_index, fields, drop = FALSE]
    forecast_index <- match(rows$fixture_id, available$fixture_id)
    if (any((rows$forecast_status == "available") != !is.na(forecast_index)))
      stop("Official leg model outputs disagree with fixture status")
    for (field in c("p_home", "p_draw", "p_away", "expected_home_goals", "expected_away_goals"))
      rows[[field]] <- if (nrow(available)) available[[field]][forecast_index] else rep(NA_real_, nrow(rows))
  }
  list(schema_version = "nl-official-leg-forecasts-v1", information_cutoff_utc = cutoff,
    source_bundle_sha256 = capture$manifest$source_bundle_sha256[[1L]], stage_manifest_sha256 = capture$manifest$manifest_sha256[[1L]],
    stage_capture_sha256 = capture$capture_content_sha256, raw_sha256 = capture$raw_sha256,
    rating_sha256 = local_elo$hashes$elo_input_sha256, rating_provenance_sha256 = local_elo$hashes$elo_input_provenance_sha256,
    release_id = release$release_identity$release_id, release_manifest_sha256 = release$release_identity$manifest_sha256,
    release_selector_sha256 = release$release_identity$selector_self_sha256, model_sha256 = release$model_identity$sha256,
    calibrator_sha256 = release$calibrator_identity$sha256, primary_probability_view = release$primary_probability_view, rows = rows)
}

nl_leg_receipt_bytes <- function(receipt) {
  charToRaw(paste0(jsonlite::toJSON(receipt, dataframe = "rows", auto_unbox = TRUE, na = "null", digits = 17), "\n"))
}

nl_leg_write_forecasts <- function(project_root, local_elo, capture) {
  receipt <- nl_leg_build_receipt(project_root, local_elo, capture)
  path <- nl_leg_receipt_path(project_root)
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  staged <- tempfile(".forecast-", tmpdir = dirname(path))
  on.exit(unlink(staged), add = TRUE)
  writeBin(nl_leg_receipt_bytes(receipt), staged)
  if (!file.rename(staged, path)) stop("Could not install official leg forecast receipt")
  invisible(receipt$rows)
}

nl_leg_read_forecasts <- function(project_root, local_elo, now_utc = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")) {
  capture <- phase15_uefa_nl_read_stage_capture(project_root)
  path <- nl_leg_receipt_path(project_root)
  if (!file.exists(path) && identical(capture$capture_status, "empty") && !nrow(capture$capture)) return(data.frame())
  if (!file.exists(path) || dir.exists(path) || nzchar(Sys.readlink(path)))
    stop("Missing or invalid official Nations League leg forecast receipt")
  expected <- nl_leg_build_receipt(project_root, local_elo, capture)
  bytes <- nl_leg_receipt_bytes(expected)
  if (file.info(path)$size != length(bytes) || !identical(readBin(path, "raw", n = length(bytes)), bytes))
    stop("Official leg forecast receipt disagrees with independently rebuilt predictions or provenance")
  rows <- expected$rows
  now <- nl_elo_time(now_utc)
  if (length(now) != 1L || now < nl_elo_time(expected$information_cutoff_utc))
    stop("Official leg forecast read time predates its source")
  rows[nl_elo_time(rows$scheduled_at_utc) > now, , drop = FALSE]
}
