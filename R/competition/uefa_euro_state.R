# EURO uses the national fit and rating policy. The state builder binds the
# separate EURO score release after source activation. No fitting occurs here.
euro_state_tools <- function(root) {
  writer <- new.env(parent = globalenv())
  sys.source(file.path(root, "scripts/refresh_nations_league_state.R"), envir = writer)
  writer$phase14_refresh_nl_root <- root
  b <- writer$phase14_refresh_nl_load()
  sys.source(file.path(root, "R/competition/uefa_nations_league_outcomes.R"), envir = b)
  list(writer = writer, builder = b)
}

euro_rating_inputs <- function(root, b, inputs, as_of) {
  nl <- b$phase15_nl_read_source_bundle(root)
  state <- b$phase15_nl_read_phase14_state_bundle(root)
  parent <- b$nl_elo_validate_accepted_state(root, nl, state, inputs$team_registry)
  stage <- b$phase15_uefa_nl_read_stage_capture(root)
  legs <- stage$stage_capture
  euro_require(nl_elo_time(parent$provenance$as_of_utc) <= nl_elo_time(as_of) &&
    all(nl_elo_time(legs$retrieved_at_utc) <= nl_elo_time(as_of)), "NL parents are newer than the qualifying snapshot")
  fields <- c("fixture_id","home_team_id","away_team_id","scheduled_at_utc","match_status",
    "counts_for_form","final_home_goals","final_away_goals","evidence_completed_at_utc")
  results <- rbind(nl$results[fields], inputs$results[fields])
  legs <- legs[legs$stage_status == "completed", ]
  if (nrow(legs)) {
    legs$fixture_id <- paste0(nl$edition_id, "-", legs$source_fixture_id)
    legs$match_status <- "completed"
    legs$evidence_completed_at_utc <- legs$completed_at_utc
    legs$counts_for_form <- TRUE
    results <- rbind(results, legs[fields])
  }
  # The host of the NL final four is not necessarily the listed home side.
  # Only home-and-away stages are eligible under the local home-advantage policy.
  if (nrow(legs)) results <- results[!results$fixture_id %in% legs$fixture_id[
    !legs$stage_id %in% c("league_a_quarter_final","a_b_playoff","b_c_playoff","c_d_playoff")], ]
  input <- b$nl_elo_build(inputs$elo_ratings, results, inputs$team_registry, as_of, b$nl_elo_policy(root),
    parents = list(nl_source = nl$source_bundle_sha256, nl_stage = stage$capture_content_sha256,
      nl_ratings = parent$hashes$elo_input_sha256, seed = parent$provenance$seed_sha256,
      registry = parent$provenance$team_identity_sha256,
      euro_source = unique(inputs$source_bundle_manifest$source_bundle_sha256)))
  input$provenance$scope <- "National seeds, accepted NL league and two-leg matches, accepted EURO qualifying results"
  input$provenance$schema_version <- "euro-national-elo-v1"
  # Bind every completed timeline to the state and projection manifest.
  # Pending matches never receive an invented disciplinary tally.
  played <- inputs$results[inputs$results$match_status == "completed", , drop = FALSE]
  if (nrow(played)) {
    played <- played[order(played$fixture_id, method = "radix"), , drop = FALSE]
    euro_discipline(played, root, as_of)
    files <- file.path(euro_card_root(root), paste0(played$uefa_source_fixture_id, ".json"))
    hashes <- vapply(files, function(path) digest::digest(file = path, algo = "sha256"), character(1))
    input$provenance$timeline_sha256 <- b$nl_elo_hash(charToRaw(paste(played$fixture_id, hashes, collapse = "\n")))
  }
  ratings <- input$ratings
  ratings$source_kind[ratings$match_id %in% inputs$results$fixture_id] <- "accepted_euro_result"
  input$ratings <- ratings
  input
}

euro_prepare_state <- function(tools, candidate, inputs, as_of) {
  b <- tools$builder
  euro_require(identical(candidate$candidate_status, "valid") && isTRUE(candidate$euro_activation_validation$valid) &&
    identical(candidate$euro_activation_validation$activation_status, "active"),
    paste("state rejected", candidate$failure_reason, candidate$local_failure_message))
  results <- candidate$results
  ids <- unique(c(results$home_team_id, results$away_team_id))
  euro_require(nrow(results) == 192L && length(ids) == 54L && !anyDuplicated(results$fixture_id) &&
    all(results$match_status %in% c("scheduled", "completed")), "not a complete schedule")
  fixtures <- candidate$fixtures
  if (nrow(candidate$forecast$forecasts)) {
    nl_elo_validate_forecast_evidence(inputs, candidate$forecast$forecasts, fixtures)
    euro_require(all(nl_elo_time(candidate$forecast$forecasts$kickoff_utc) > nl_elo_time(as_of)),
      "unplayed fixture has already started")
  }
  standings <- lapply(split(results, results$group_id), function(matches) {
    table <- b$phase14_compute_standings(matches, candidate$edition_id, as.character(matches$group_id[1L]),
      as_of, uefa_euro_source_bundle_id(), team_ids = sort(unique(matches$home_team_id)))
    b$phase14_reconcile_standings(table, official = NULL)
  })
  candidate$standings <- do.call(rbind, standings)
  rownames(candidate$standings) <- NULL
  candidate$standings_reconciliation <- candidate$standings[c("edition_id","group_id","team_id",
    b$phase14_standings_reconciliation_schema())]
  candidate$competition_form <- b$phase14_build_display_form(results, teams = ids,
    edition_id = candidate$edition_id, feature_cutoff_utc = as_of, form_scope = "competition")
  candidate$all_senior_form <- b$phase14_build_display_form(data.frame(), teams = ids,
    edition_id = candidate$edition_id, feature_cutoff_utc = as_of, form_scope = "all_senior_international")
  candidate$all_senior_form$availability_reason <- "complete_current_international_history_not_accepted"
  candidate$all_senior_form <- b$phase14_form_add_hashes(candidate$all_senior_form)
  candidate$euro_forecast_inputs <- b$nl_elo_serialize(inputs)
  candidate$euro_ratings <- inputs$ratings
  candidate$operational_generated_at_utc <- as_of
  candidate <- tools$writer$phase14_refresh_nl_prepare_candidate(b, candidate)
  b$phase14_validate_competition_state_bundle(candidate)
  candidate
}

# Private candidates move twice before publication. Keep the approved selector's
# exact relative manifest path in serialized forecast rows. Authentication still
# uses the absolute path and both hashes from the normal national resolver.
euro_release_lineage <- function(release, selected) {
  key <- release$release_identity
  euro_require(identical(release$release_manifest_path, selected$release_manifest_path) &&
    identical(key$release_id, selected$selector$release_id[[1L]]) &&
    identical(key$manifest_sha256, selected$manifest_sha256) &&
    identical(key$selector_self_sha256, selected$selector_self_sha256) &&
    identical(selected$selector$release_manifest_path[[1L]], paste0(key$release_id, "/release_manifest.csv")),
    "forecast release differs from the approved selector")
  release$release_manifest_path <- selected$selector$release_manifest_path[[1L]]
  release
}

euro_build_state <- function(root, as_of, replay = FALSE) {
  id <- uefa_euro_edition_id()
  tools <- euro_state_tools(root)
  b <- tools$builder
  args <- b$phase14_build_competition_state_default_inputs(id, root)
  selected <- phase14_release_read_selector(args$selector_path, args$trusted_release_root)
  args$resolved_release <- euro_release_lineage(args$resolved_release, selected)
  input <- euro_rating_inputs(root, b, args, as_of)
  args$elo_ratings <- input$ratings
  # The accepted source schema contains match IDs but no stadium. Use only
  # the independently authenticated raw response for venue information.
  raw <- file.path(root, "data/competition/local_raw", id, uefa_euro_source_bundle_id(), "fixtures.json")
  euro_require(all(args$source_bundle_manifest$raw_sha256 == digest::digest(file = raw, algo = "sha256")),
    "venue input differs from accepted raw source")
  matches <- jsonlite::read_json(raw, simplifyVector = FALSE)
  venues <- vapply(matches, euro_venue, character(1))
  keys <- vapply(matches, function(m) as.character(m$id), character(1))
  index <- match(args$canonical_matches$uefa_source_fixture_id, keys)
  euro_require(!anyNA(index) && !anyDuplicated(keys) && length(index) == length(keys), "unbound venue evidence")
  if (any(venues != "home")) args$canonical_matches$venue <- venues[index]
  built <- b$phase14_build_competition_state_main(c("--edition-id", id, if (replay) "--replay-check" else "--dry-run"),
    project_root = root, generated_at_utc = as_of, input_loader_fn = function(...) args)
  euro_prepare_state(tools, built$batch$candidates[[id]], input, as_of)
}

# Canonicalize through the same serialization and self-hash procedure as
# NL. Read back the eleven artifacts before attaching the outcomes graph.
euro_stage_state <- function(candidate, root, target) {
  tools <- euro_state_tools(root)
  b <- tools$builder
  files <- b$phase14_state_bundle_expected_inventory()
  euro_require(identical(names(candidate$state_artifacts), files), "unexpected state inventory")
  b$phase14_validate_competition_state_bundle(candidate)
  for (relative in files) {
    value <- candidate$state_artifacts[[relative]]
    path <- file.path(target, relative)
    dir.create(dirname(path), showWarnings = FALSE, recursive = TRUE)
    if (relative == "local/score_distributions.rds") saveRDS(value, path) else b$phase13_publication_write_csv(value, path)
  }
  hash <- tools$writer$phase14_refresh_nl_canonicalize_stage_manifest(b, target)
  euro_read_state(candidate, root, target, hash)
}

euro_read_state <- function(candidate, root, target, expected_hash = NULL) {
  b <- euro_state_tools(root)$builder
  files <- b$phase14_state_bundle_expected_inventory()
  actual <- unlist(lapply(unique(dirname(files)), function(dir)
    file.path(dir, list.files(file.path(target, dir), recursive = TRUE, all.files = TRUE, no.. = TRUE))))
  euro_require(setequal(files, actual) && !any(nzchar(Sys.readlink(file.path(target, files)))),
    "invalid durable state inventory")
  artifacts <- setNames(lapply(files, function(name) {
    path <- file.path(target, name)
    if (name == "local/score_distributions.rds") readRDS(path) else
      utils::read.csv(path, stringsAsFactors = FALSE, check.names = FALSE, na.strings = "")
  }), files)
  manifest <- artifacts[["audit/state_manifest.csv"]]
  hash <- unique(manifest$manifest_sha256)
  euro_require(identical(as.character(manifest$artifact_path), files) &&
    all(manifest$edition_id == uefa_euro_edition_id()) && all(manifest$validation_status == "valid") &&
    length(hash) == 1L && (is.null(expected_hash) || identical(hash, expected_hash)) &&
    identical(hash, b$phase15_nl_state_manifest_seed_hash(manifest, artifacts, files)) &&
    all(manifest$row_sha256 == b$phase15_nl_state_manifest_row_hashes(manifest)), "state manifest read-back failed")
  for (field in c("source_bundle_id","source_bundle_sha256","model_release_id","model_sha256","calibrator_sha256",
      "release_manifest_sha256","release_selector_sha256","model_data_cutoff","elo_input_sha256","elo_input_provenance_sha256")) {
    euro_require(field %in% names(manifest) && length(unique(manifest[[field]])) == 1L &&
      all(manifest[[field]] == candidate$state_manifest[[field]]), paste("state parent mismatch", field))
  }
  candidate$state_artifacts <- artifacts
  candidate$state_manifest <- candidate$manifest <- manifest
  candidate$state_manifest_sha256 <- hash
  b$phase14_validate_competition_state_bundle(candidate)
  candidate
}

# Reconstruct the approved state independently, including inputs which
# must never be embedded in the browser payload.
euro_verified_state <- function(root, as_of) {
  target <- file.path(root, "outputs/competition", uefa_euro_edition_id())
  check <- tempfile("euro-state-")
  dir.create(check)
  on.exit(unlink(check, recursive = TRUE), add = TRUE)
  candidate <- euro_build_state(root, as_of)
  rebuilt <- euro_stage_state(candidate, root, check)
  euro_read_state(candidate, root, target, rebuilt$state_manifest_sha256)
}

euro_check_raw <- function(root, source) {
  manifest <- source$manifest
  edition <- uefa_euro_edition_id()
  base <- file.path(root, "data/competition/local_raw", edition, uefa_euro_source_bundle_id())
  euro_require(nrow(manifest) == 5L && all(manifest$source_url == euro_matches_url()) &&
    length(unique(manifest$raw_sha256)) == 1L &&
    setequal(manifest$artifact_type, c("fixtures","groups","standings","results","status")), "unexpected source capture")
  for (type in manifest$artifact_type) {
    file <- file.path(base, paste0(type, ".json"))
    euro_require(file.exists(file) && !nzchar(Sys.readlink(file)) &&
      digest::digest(file = file, algo = "sha256") == manifest$raw_sha256[1], "snapshot bytes differ")
  }
  feed <- euro_match_feed(jsonlite::read_json(file.path(base, "fixtures.json"), simplifyVector = FALSE), root)
  euro_require(isTRUE(feed$report$source_ready), "draw or UTC evidence missing on replay")
  f <- source$tables$fixtures
  r <- source$tables$results
  raw <- feed$resources$fixtures
  scores <- feed$resources$results
  equal <- function(a,b) identical(as.character(a), as.character(b))
  j <- match(raw$source_fixture_id, f$uefa_source_fixture_id)
  k <- match(scores$source_fixture_id, r$uefa_source_fixture_id)
  euro_require(nrow(f) == 192L && nrow(r) == 192L && !anyNA(c(j,k)) &&
    equal(f$fixture_id[j], paste0(edition,"-",raw$source_fixture_id)) &&
    equal(r$fixture_id[k], f$fixture_id[j]) && equal(f$source_group_id[j], raw$source_group_id) &&
    equal(f$home_uefa_source_team_id[j], raw$home_uefa_source_team_id) &&
    equal(f$away_uefa_source_team_id[j], raw$away_uefa_source_team_id) &&
    all(as.logical(f$kickoff_confirmed)) &&
    equal(f$confirmed_kickoff_at_utc[j], raw$confirmed_kickoff_at_utc) &&
    equal(f$source_status[j], raw$source_status) &&
    equal(r$match_status[k], scores$match_status) && equal(r$final_home_goals[k], scores$final_home_goals) &&
    equal(r$final_away_goals[k], scores$final_away_goals) &&
    equal(r$evidence_completed_at_utc[k], scores$evidence_completed_at_utc), "canonical results differ from UEFA")
  invisible(TRUE)
}
