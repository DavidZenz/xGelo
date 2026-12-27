# Production Phase 17 provider.  This module is deliberately read-only: it
# adapts accepted source/state/outcome bundles into the neutral dashboard
# contract and exposes the prior-phase gates as fail-closed callbacks.

phase17_provider_read_csv <- function(path) {
  if (!file.exists(path) || dir.exists(path)) stop("Phase 17 production input is missing: ", path, call. = FALSE)
  utils::read.csv(path, stringsAsFactors = FALSE, check.names = FALSE, na.strings = "")
}

phase17_provider_source_authorities <- function(project_root) {
  project_root <- normalizePath(project_root, winslash = "/", mustWork = TRUE)
  before <- getwd(); setwd(project_root); on.exit(setwd(before), add = TRUE)
  target <- if (exists("phase17_cli_env", inherits = TRUE)) get("phase17_cli_env", inherits = TRUE) else parent.frame()
  files <- c(
    "R/competition/publication_hashes.R", "R/competition/source_contracts.R",
    # Import prerequisites into this same runtime before consumer modules.
    # Their standalone compatibility bootstraps search filesystem .git markers
    # and .GlobalEnv; neither is a dependency of a clean private refresh copy.
    "R/release/domain_contract.R", "R/release/release_bundle.R", "R/release/release_install.R",
    "R/evaluation/proper_scores.R", "R/forecast/features.R", "R/benchmark/contracts.R",
    "R/benchmark/baselines.R", "R/competition/form.R",
    "R/competition/uefa_nations_league_rules.R", "R/competition/uefa_nations_league_rule_inputs.R", "R/competition/standings.R",
    "R/competition/edition_registry.R", "R/competition/team_identity.R",
    "R/release/release_contract.R", "R/release/euro_release.R", "R/competition/forecast_layer.R",
    "R/competition/state_bundle.R", "R/competition/nl_forecast_inputs.R", "R/competition/uefa_euro_rules.R", "R/competition/uefa_euro_priority.R",
    "R/competition/uefa_euro_outcomes.R", "R/competition/uefa_nations_league_outcomes.R",
    "R/competition/uefa_nations_league_adapter.R", "R/competition/nl_official_leg_forecasts.R"
  )
  for (relative in files) {
    path <- file.path(project_root, relative)
    if (!file.exists(path)) stop("Phase 17 production authority is missing: ", relative, call. = FALSE)
    sys.source(path, envir = target)
  }
  # The NL replay comparator is owned by the production outcome entrypoint.
  # Suppress that script's CLI branch while importing its real function.
  if (!exists("phase15_nl_compare_replays", mode = "function", inherits = TRUE)) {
    importer <- new.env(parent = target)
    command_calls <- 0L
    importer$interactive <- function() TRUE
    importer$commandArgs <- function(...) {
      command_calls <<- command_calls + 1L
      if (command_calls == 1L) paste0("--file=", file.path(project_root, "scripts/build_nations_league_outcomes.R")) else character()
    }
    sys.source(file.path(project_root, "scripts/build_nations_league_outcomes.R"), envir = importer)
    assign("phase15_nl_compare_replays", importer$phase15_nl_compare_replays, envir = target)
  }
  invisible(TRUE)
}

phase17_provider_registry_context <- function(project_root) {
  registry_root <- file.path(project_root, "data/competition/registries")
  list(
    editions = phase17_provider_read_csv(file.path(registry_root, "competition_editions.csv")),
    source_bundles = phase17_provider_read_csv(file.path(registry_root, "source_bundles.csv")),
    source_artifacts = phase17_provider_read_csv(file.path(registry_root, "source_artifacts.csv")),
    team_identity = phase17_provider_read_csv(file.path(registry_root, "team_identity.csv")),
    national_team_xg_sources = phase17_provider_read_csv(file.path(registry_root, "national_team_xg_sources.csv")),
    elo_ratings = phase17_provider_read_csv(file.path(project_root, "data/processed/elo_ratings.csv")),
    approved_release = phase17_provider_read_csv(file.path(project_root, "outputs/releases/approved_release.csv"))
  )
}

phase17_provider_alias_rows <- function(table, edition_id) {
  if (!is.data.frame(table)) return(data.frame(stringsAsFactors = FALSE))
  table$edition_id <- if (nrow(table)) rep(edition_id, nrow(table)) else character()
  if (all(c("league", "display_name") %in% names(table)) && !"league_or_group" %in% names(table)) {
    table$league_or_group <- table$display_name
  }
  if ("group_id" %in% names(table) && !"league_or_group" %in% names(table)) table$league_or_group <- table$group_id
  if ("home_display_name" %in% names(table)) table$home_team <- table$home_display_name
  if ("away_display_name" %in% names(table)) table$away_team <- table$away_display_name
  if ("team_id" %in% names(table) && !"team" %in% names(table)) table$team <- table$team_id
  if ("forecast_status" %in% names(table) && !"status" %in% names(table)) table$status <- table$forecast_status
  table
}

phase17_provider_manifest_parent_hash <- function(manifest, token) {
  if (!is.data.frame(manifest) || !nrow(manifest) ||
      !all(c("parent_paths", "parent_sha256") %in% names(manifest))) return("")
  paths <- strsplit(as.character(manifest$parent_paths[[1L]]), "|", fixed = TRUE)[[1L]]
  hashes <- strsplit(as.character(manifest$parent_sha256[[1L]]), "|", fixed = TRUE)[[1L]]
  index <- which(grepl(token, paths, fixed = TRUE))
  if (length(index) != 1L) return("")
  hash <- trimws(hashes[[index[[1L]]]])
  if (!grepl("^[0-9a-fA-F]{64}$", hash)) "" else tolower(hash)
}

phase17_provider_tree_rows <- function(table, edition_id) {
  table <- phase17_provider_alias_rows(table, edition_id)
  if (!is.data.frame(table) || !nrow(table)) return(table)
  # Durable stage_slots.csv deliberately keeps the Phase 15 schema stable.
  # The dashboard projection adds readable, deterministic tie/match identities
  # and explicit participant-slot references at the public adapter boundary.
  stage <- if ("stage_id" %in% names(table)) as.character(table$stage_id) else rep("stage", nrow(table))
  leg <- if ("leg_number" %in% names(table)) as.character(table$leg_number) else rep("1", nrow(table))
  home_slot <- if ("participant_slot_home" %in% names(table)) as.character(table$participant_slot_home) else rep("", nrow(table))
  away_slot <- if ("participant_slot_away" %in% names(table)) as.character(table$participant_slot_away) else rep("", nrow(table))
  source_fixture <- if ("source_fixture_id" %in% names(table)) as.character(table$source_fixture_id) else rep("", nrow(table))
  source_fixture[is.na(source_fixture)] <- ""
  tie_key <- paste(stage, leg, home_slot, away_slot, sep = "::")
  tie_id <- paste0("nl-tie-", gsub("[^A-Za-z0-9]+", "-", tolower(tie_key)))
  tie_id <- sub("-+$", "", tie_id)
  tie_id <- make.unique(tie_id, sep = "-")
  match_id <- ifelse(nzchar(trimws(source_fixture)), trimws(source_fixture), paste0(tie_id, "-leg-", leg))
  table$tie_id <- tie_id
  table$match_id <- match_id
  table$participant_slot_ref_home <- home_slot
  table$participant_slot_ref_away <- away_slot
  table
}

phase17_provider_source_bundle <- function(project_root, edition_id, registry) {
  accepted <- file.path(project_root, "data/competition/accepted", edition_id)
  required <- c("source_bundle_manifest.csv", "fixtures.csv", "groups.csv", "standings.csv", "results.csv", "status.csv")
  if (any(!file.exists(file.path(accepted, required)))) stop("Phase 17 accepted snapshot is incomplete: ", edition_id, call. = FALSE)
  manifest <- phase17_provider_read_csv(file.path(accepted, "source_bundle_manifest.csv"))
  bundle <- registry$source_bundles[registry$source_bundles$edition_id == edition_id, , drop = FALSE]
  artifacts <- registry$source_artifacts[registry$source_artifacts$edition_id == edition_id, , drop = FALSE]
  resource_names <- sub("\\.csv$", "", required[-1L])
  tables <- setNames(lapply(required[-1L], function(name) {
    phase17_provider_read_csv(file.path(accepted, name))
  }), resource_names)
  candidate <- NULL
  if (identical(edition_id, "uefa_euro_2028_qualifying")) {
    edition <- registry$editions[registry$editions$edition_id == edition_id, , drop = FALSE]
    if (nrow(edition) != 1L || nrow(bundle) != 1L || nrow(tables$status) != 1L ||
        !identical(as.character(bundle$bundle_id), as.character(edition$source_bundle_id))) {
      stop("EURO dashboard requires one registered source bundle and one accepted status row", call. = FALSE)
    }
    tables$groups <- euro_activation_groups(tables$groups)
    candidate <- list(edition_id = edition_id, source_bundle = bundle,
      source_bundle_id = as.character(bundle$bundle_id), ruleset_version = as.character(edition$ruleset_version),
      resources = tables, teams = registry$team_identity, source_artifacts = artifacts,
      manifest = manifest, raw_snapshot = manifest[1L, , drop = FALSE])
  }
  list(
    edition_id = edition_id, accepted_root = accepted, bundle = bundle,
    artifacts = artifacts, manifest = manifest, tables = tables,
    ruleset_version = if (is.null(candidate)) NA_character_ else candidate$ruleset_version,
    euro_candidate = candidate
  )
}

phase17_provider_read_nl <- function(project_root) {
  phase15_nl_read_source_bundle(project_root, "uefa_nations_league_2026_27")
}

phase17_provider_read_euro_source <- function(project_root, source) {
  tables <- source$tables
  list(
    edition_id = source$edition_id, source_bundle = source$bundle,
    manifest = source$manifest,
    ruleset_version = uefa_euro_ruleset_version(),
    resources = list(groups = tables$groups, fixtures = tables$fixtures,
                     standings = tables$standings, results = tables$results,
                     status = tables$status),
    teams = data.frame(stringsAsFactors = FALSE), raw_snapshot = source$manifest
  )
}

phase17_provider_metadata <- function(source, state, outcomes, registry, edition_id) {
  source_row <- source$bundle[1L, , drop = FALSE]
  outcome_manifest <- outcomes$manifest
  simulation <- outcomes$simulation_metadata %||% outcomes$artifacts[["outcomes/simulation_metadata.csv"]]
  edition_index <- which(as.character(registry$editions$edition_id) == as.character(edition_id))
  if (length(edition_index) != 1L) stop("Phase 17 production registry has no unique edition row: ", edition_id, call. = FALSE)
  lifecycle <- as.character(registry$editions$lifecycle_state[[edition_index]])
  if (identical(edition_id, "uefa_euro_2028_qualifying") &&
      !identical(as.character(outcome_manifest$source_bundle_sha256[[1L]]), as.character(source_row$source_bundle_sha256[[1L]]))) {
    stop("EURO outcomes must be rebuilt from the accepted qualifying source", call. = FALSE)
  }
  status <- if (lifecycle == "pre_draw") "pre_draw" else if (nrow(simulation)) as.character(simulation$status[[1L]]) else "available"
  seed <- suppressWarnings(as.integer(if (nrow(simulation)) simulation$simulation_seed[[1L]] else NA_integer_))
  count <- suppressWarnings(as.integer(if (nrow(simulation)) simulation$simulation_count[[1L]] else NA_integer_))
  if (is.na(seed)) seed <- 0L
  if (is.na(count)) count <- 0L
  retrieved <- if ("retrieved_at_utc" %in% names(source$manifest)) max(as.character(source$manifest$retrieved_at_utc), na.rm = TRUE) else as.character(source_row$accepted_at_utc[[1L]])
  article15_access_hash <- phase17_provider_manifest_parent_hash(outcome_manifest, "access_list.csv")
  article15_discipline_hash <- phase17_provider_manifest_parent_hash(outcome_manifest, "discipline_points.csv")
  article15_manifest_hash <- phase17_provider_manifest_parent_hash(outcome_manifest, "rule_inputs/uefa_nations_league_2026_27/manifest.csv")
  list(
    edition_id = edition_id, lifecycle_state = lifecycle, candidate_status = "accepted",
    forecast_status = status, source_bundle_id = as.character(source_row$bundle_id[[1L]]),
    source_bundle_sha256 = as.character(source_row$source_bundle_sha256[[1L]]),
    source_confidence = "High - accepted official UEFA source bundle",
    source_retrieved_at_utc = retrieved, generated_at_utc = as.character(outcome_manifest$generated_at_utc[[1L]]),
    model_release_id = as.character(outcome_manifest$model_release_id[[1L]]),
    release_manifest_sha256 = as.character(outcome_manifest$release_manifest_sha256[[1L]]),
    ruleset_version = as.character(outcome_manifest$ruleset_version[[1L]]),
    ruleset_sha256 = as.character(outcome_manifest$ruleset_sha256[[1L]]),
    simulation_seed = seed, simulation_count = count,
    projection_run_id = as.character(outcome_manifest$projection_run_id[[1L]]),
    article15_access_list_status = if (nzchar(article15_access_hash)) "captured" else "unavailable",
    article15_access_list_sha256 = article15_access_hash,
    article15_discipline_points_status = if (nzchar(article15_discipline_hash)) "captured" else "unavailable",
    article15_discipline_points_sha256 = article15_discipline_hash,
    article15_rule_inputs_manifest_sha256 = article15_manifest_hash,
    warnings = if ("warnings" %in% names(outcome_manifest)) as.character(outcome_manifest$warnings[[1L]]) else character(),
    credits = list(source_name = "UEFA accepted competition bundle", source_url = as.character(source_row$source_url[[1L]] %||% "https://www.uefa.com/"), license = "Official competition source")
  )
}

phase17_provider_nl_fixtures <- function(project_root, source) {
  fixtures <- source$tables$fixtures
  manifest <- source$manifest
  fields <- c("artifact_type", "relative_local_raw_path", "raw_sha256")
  if (!all(fields %in% names(manifest)) || !"uefa_source_fixture_id" %in% names(fixtures)) return(fixtures)
  evidence <- manifest[manifest$artifact_type == "fixtures", , drop = FALSE]
  if (nrow(evidence) != 1L) stop("Nations League fixtures require unique accepted matchday evidence", call. = FALSE)
  path <- file.path(project_root, as.character(evidence$relative_local_raw_path[[1L]]))
  if (!file.exists(path) || !identical(digest::digest(file = path, algo = "sha256"), as.character(evidence$raw_sha256[[1L]]))) {
    stop("Nations League matchday evidence does not match its accepted hash", call. = FALSE)
  }
  # The accepted canonical CSV omits matchday. Carry the official sequence
  # from its already accepted raw capture at the dashboard adapter boundary.
  raw <- jsonlite::fromJSON(path, simplifyVector = FALSE)
  ids <- vapply(raw, function(row) as.character(row$id %||% ""), character(1))
  days <- vapply(raw, function(row) suppressWarnings(as.integer(row$matchday$sequenceNumber %||% NA_integer_)), integer(1))
  indexes <- match(as.character(fixtures$uefa_source_fixture_id), ids)
  if (anyDuplicated(ids) || anyNA(indexes) || anyNA(days[indexes]) || any(!days[indexes] %in% 1:6)) {
    stop("Nations League accepted matchday coverage is incomplete", call. = FALSE)
  }
  fixtures$matchday <- days[indexes]
  fixtures
}

phase17_provider_nl_current_standings <- function(project_root, source, state) {
  inputs <- phase15_nl_read_rule_inputs(project_root = project_root)
  topology <- uefa_nl_build_topology(groups = source$tables$groups, fixtures = source$tables$fixtures,
                                    access_list = inputs$access_list, discipline_points = inputs$discipline_points,
                                    project_root = project_root)
  matches <- source$tables$results
  groups <- split(topology$teams, as.character(topology$teams$group_id))
  frames <- lapply(groups, function(teams) {
    rows <- matches[as.character(matches$group_id) == as.character(teams$group_id[[1L]]), , drop = FALSE]
    ranked <- uefa_nl_build_group_standings_state(rows, discipline_points = teams[c("team_id", "discipline_points")],
      access_list = teams[c("team_id", "access_list_position")], group_id = teams$group_id[[1L]],
      rules = uefa_nl_2026_27_rules(), team_ids = as.character(teams$team_id),
      state_cutoff_utc = if ("retrieved_at_utc" %in% names(source$manifest)) max(as.character(source$manifest$retrieved_at_utc)) else as.character(source$bundle$accepted_at_utc[[1L]]),
      edition_id = source$edition_id, source_bundle_id = as.character(source$bundle$bundle_id[[1L]]))$standings
    ranked$league <- as.character(teams$league[[1L]])
    ranked$current_position <- ranked$group_position
    ranked
  })
  do.call(rbind, frames)
}

phase17_provider_verify_euro <- function(root, source, outcomes, metadata, now_utc) {
  api <- new.env(parent = environment(phase17_provider_verify_euro))
  sys.source(file.path(root, "scripts/build_euro_qualifying_outcomes.R"), envir = api)
  api$phase16_euro_cli_ensure_simulation()
  as_of <- metadata$source_retrieved_at_utc
  age <- as.numeric(difftime(nl_elo_time(now_utc), nl_elo_time(as_of), units = "secs"))
  if (!is.finite(age) || age < -300 || age > 48 * 3600 ||
      !identical(metadata$forecast_status, "active") ||
      !metadata$lifecycle_state %in% c("scheduled","in_progress","complete"))
    stop("EURO source or projection is not ready", call. = FALSE)
  api$euro_check_raw(root, source)
  verified <- api$euro_verified_state(root, as_of)
  api$euro_check_projection(outcomes, verified, api$uefa_euro_read_registered_nl_handoff(root), as_of, 10000L)
  api$euro_verify_receipt(api, outcomes, verified, root)
  inventory <- api$euro_draw_inventory(root)
  fixtures <- source$tables$fixtures
  fixtures$matchday <- as.integer(inventory$matchday[match(fixtures$uefa_source_fixture_id, inventory$fixture)])
  future <- fixtures$source_status == "UPCOMING"
  if (anyNA(fixtures$matchday) || any(nl_elo_time(fixtures$confirmed_kickoff_at_utc[future]) <= nl_elo_time(now_utc)))
    stop("EURO matchday missing or forecast has expired", call. = FALSE)
  metadata$production_eligible <- TRUE
  metadata$forecast_status <- "available"
  metadata$authority_mode <- "accepted"
  metadata$model_sha256 <- verified$state_manifest$model_sha256[1L]
  metadata$calibrator_sha256 <- verified$state_manifest$calibrator_sha256[1L]
  metadata$forecast_input_sha256 <- verified$state_manifest$elo_input_sha256[1L]
  metadata$forecast_input_provenance_sha256 <- verified$state_manifest$elo_input_provenance_sha256[1L]
  metadata$forecast_input_state_sha256 <- verified$state_manifest_sha256
  metadata$outcomes_manifest_sha256 <- outcomes$manifest_sha256
  list(metadata = metadata, fixtures = fixtures, state = verified$state_artifacts)
}

phase17_provider_bundle <- function(project_root, edition_id, source, state, outcomes, registry,
    now_utc = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")) {
  source_tables <- source$tables
  state_tables <- state$artifacts
  outcome_tables <- outcomes$artifacts
  metadata <- phase17_provider_metadata(source, state, outcomes, registry, edition_id)
  if (edition_id == "uefa_euro_2028_qualifying") {
    metadata$official_draw_date <- registry$editions$official_draw_date[registry$editions$edition_id == edition_id]
    if (!identical(metadata$lifecycle_state, "pre_draw")) {
      checked <- phase17_provider_verify_euro(project_root, source, outcomes, metadata, now_utc)
      source_tables$fixtures <- checked$fixtures
      state_tables <- checked$state
      metadata <- checked$metadata
    }
  }
  local_evidence <- NULL
  stage_forecasts <- NULL
  if (identical(edition_id, "uefa_nations_league_2026_27")) {
    input <- nl_elo_validate_accepted_state(project_root, source, state, registry$team_identity)
    nl_elo_validate_projection(state, outcomes, source)
    public <- nl_elo_public_evidence(input)
    metadata <- c(metadata, public$metadata)
    local_evidence <- public$evidence
    stage_forecasts <- nl_leg_read_forecasts(project_root, input, now_utc)
  }
  queue <- outcome_tables[["outcomes/euro_priority_queue.csv"]]
  if (edition_id == "uefa_nations_league_2026_27" && is.data.frame(queue) && nrow(queue)) {
    metadata$priority_policy_version <- as.character(queue$priority_policy_version[[1L]])
    metadata$priority_policy_sha256 <- as.character(queue$priority_policy_sha256[[1L]])
    metadata$outcomes_manifest_sha256 <- as.character(outcomes$manifest_sha256)
  }
  artifacts <- list(
    nl_stage_forecasts = stage_forecasts,
    current_standings = if (edition_id == "uefa_nations_league_2026_27") phase17_provider_alias_rows(phase17_provider_nl_current_standings(project_root, source, state), edition_id) else data.frame(),
    structure = phase17_provider_alias_rows(source_tables$groups, edition_id),
    standings = phase17_provider_alias_rows(if (nrow(state_tables[["state/standings.csv"]])) state_tables[["state/standings.csv"]] else outcome_tables[["outcomes/projected_standings.csv"]], edition_id),
    fixtures = phase17_provider_alias_rows(if (edition_id == "uefa_nations_league_2026_27") phase17_provider_nl_fixtures(project_root, source) else source_tables$fixtures, edition_id),
    results = phase17_provider_alias_rows(source_tables$results, edition_id),
    form = phase17_provider_alias_rows(if (nrow(state_tables[["state/competition_form.csv"]])) state_tables[["state/competition_form.csv"]] else outcome_tables[["outcomes/fixture_forecast_form.csv"]], edition_id),
    forecasts = phase17_provider_alias_rows(outcome_tables[["outcomes/fixture_forecast_form.csv"]], edition_id),
    projected_outcomes = phase17_provider_alias_rows(outcome_tables[["outcomes/projected_standings.csv"]], edition_id),
    # Additional outlook tables are exposed by each competition adapter
    # outside the original eight-section contract.
    progression_probabilities = phase17_provider_alias_rows(outcome_tables[["outcomes/team_path_probabilities.csv"]], edition_id),
    euro_priority_queue = if (edition_id == "uefa_nations_league_2026_27") phase17_provider_alias_rows(outcome_tables[["outcomes/euro_priority_queue.csv"]], edition_id) else data.frame(),
    tournament_tree = phase17_provider_tree_rows(outcome_tables[["outcomes/stage_slots.csv"]], edition_id),
    tournament_topology = phase17_provider_alias_rows(outcome_tables[["outcomes/competition_topology.csv"]], edition_id)
  )
  c(metadata, list(artifacts = artifacts, credits = metadata$credits,
                   forecast_input_evidence = local_evidence,
                   source = source, state = state, outcomes = outcomes))
}

phase17_load_accepted_production_bundles <- function(project_root = phase17_cli_root,
    now_utc = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")) {
  phase17_provider_source_authorities(project_root)
  registry <- phase17_provider_registry_context(project_root)
  nl_source <- phase17_provider_read_nl(project_root)
  euro_source <- phase17_provider_source_bundle(project_root, "uefa_euro_2028_qualifying", registry)
  nl_state <- phase15_nl_read_phase14_state_bundle(project_root, state_root = file.path(project_root, "outputs/competition/uefa_nations_league_2026_27"))
  nl_outcomes <- phase15_nl_read_outcomes_bundle(file.path(project_root, "outputs/competition/uefa_nations_league_2026_27/outcomes"), validate = TRUE)
  euro_outcomes <- phase16_read_euro_outcomes_bundle(output_root = file.path(project_root, "outputs/competition/uefa_euro_2028_qualifying/outcomes"), validate = TRUE)
  bundles <- list(
    uefa_nations_league_2026_27 = phase17_provider_bundle(project_root, "uefa_nations_league_2026_27", nl_source, nl_state, nl_outcomes, registry, now_utc),
    uefa_euro_2028_qualifying = phase17_provider_bundle(project_root, "uefa_euro_2028_qualifying", euro_source, list(artifacts = {
      state_root <- file.path(project_root, "outputs/competition/uefa_euro_2028_qualifying/state")
      paths <- list.files(state_root, full.names = TRUE)
      setNames(lapply(paths, phase17_provider_read_csv), file.path("state", basename(paths)))
    }), euro_outcomes, registry, now_utc)
  )
  attr(bundles, "phase17_production_context") <- list(root = project_root, registry = registry,
                                                       nl_source = nl_source, euro_source = euro_source,
                                                       nl_state = nl_state, nl_outcomes = nl_outcomes,
                                                       euro_outcomes = euro_outcomes, bundles = bundles)
  bundles
}

phase17_provider_gate <- function(call, label) {
  tryCatch({
    result <- force(call)
    valid <- if (is.list(result) && length(result$valid)) isTRUE(result$valid) else TRUE
    list(valid = valid, failure_reason = if (valid) NULL else (result$failure_reason %||% paste0(label, " returned invalid")))
  }, error = function(error) list(valid = FALSE, failure_reason = conditionMessage(error)))
}

phase17_provider_bounded_gate <- function(call, label, seconds = 20) {
  seconds <- suppressWarnings(as.numeric(seconds[[1L]]))
  if (!is.finite(seconds) || seconds <= 0) stop("Phase 17 provider gate timeout must be positive", call. = FALSE)
  tryCatch({
    setTimeLimit(elapsed = seconds, transient = TRUE)
    on.exit(setTimeLimit(cpu = Inf, elapsed = Inf, transient = TRUE), add = TRUE)
    phase17_provider_gate(force(call), label)
  }, error = function(error) list(valid = FALSE, failure_reason = paste0(label, " exceeded ", seconds, "s: ", conditionMessage(error))))
}

phase17_production_callbacks <- function(
    bundles,
    project_root,
    now = "2026-08-25T00:00:00Z",
    phase14_state_mode = Sys.getenv("PHASE17_PHASE14_STATE_MODE", "accepted"),
    phase14_state_timeout_seconds = 20) {
  context <- attr(bundles, "phase17_production_context")
  phase14_state_mode <- match.arg(tolower(as.character(phase14_state_mode[[1L]])), c("accepted", "rebuild"))
  registry <- context$registry
  nl <- bundles[["uefa_nations_league_2026_27"]]
  euro <- bundles[["uefa_euro_2028_qualifying"]]
  phase14_release <- local({
    loaded <- FALSE
    value <- NULL
    function() {
      if (!loaded) {
        value <<- phase14_resolve_approved_release(
          file.path(project_root, "outputs/releases/approved_release.csv"),
          file.path(project_root, "outputs/releases")
        )
        loaded <<- TRUE
      }
      value
    }
  })
  phase14_manifest_path <- file.path(project_root, "outputs/benchmarks/rolling_tournaments/phase09-baselines-frozen/manifests/model_manifests.csv")
  phase14_manifest <- phase17_provider_read_csv(phase14_manifest_path)
  phase14_state_root <- nl$state$root %||% file.path(project_root, "outputs/competition/uefa_nations_league_2026_27")
  phase14_common <- function() list(
    edition_registry = registry$editions,
    canonical_matches = nl$source$tables$fixtures,
    team_registry = registry$team_identity,
    resolved_release = phase14_release(), selector_path = file.path(project_root, "outputs/releases/approved_release.csv"),
    trusted_release_root = file.path(project_root, "outputs/releases"), elo_ratings = nl_elo_validate_accepted_state(project_root, nl$source, nl$state, registry$team_identity)$ratings,
    national_team_xg_registry = registry$national_team_xg_sources, national_team_xg_history = NULL,
    model_manifest = phase14_manifest, model_manifest_path = phase14_manifest_path,
    results = nl$source$tables$results, groups = nl$source$tables$groups,
    standings = nl$state$artifacts[["state/standings.csv"]],
    competition_form = nl$state$artifacts[["state/competition_form.csv"]],
    all_senior_form = nl$state$artifacts[["state/all_international_form.csv"]],
    historical_matches = NULL, generated_at_utc = now
  )
  phase14_shared <- function() phase14_common()[c("edition_registry", "canonical_matches", "team_registry", "resolved_release", "selector_path", "trusted_release_root", "elo_ratings", "national_team_xg_registry", "national_team_xg_history", "model_manifest", "model_manifest_path", "historical_matches")]
  phase14_state <- function() phase14_common()[c("edition_registry", "canonical_matches", "team_registry", "resolved_release", "selector_path", "trusted_release_root", "elo_ratings", "national_team_xg_registry", "national_team_xg_history", "model_manifest", "model_manifest_path", "results", "groups", "standings", "competition_form", "all_senior_form", "historical_matches", "generated_at_utc")]
  phase14_forecast <- function() {
    values <- phase14_common()[c("team_registry", "resolved_release", "selector_path", "trusted_release_root", "elo_ratings", "national_team_xg_registry", "national_team_xg_history", "model_manifest", "model_manifest_path", "edition_registry", "generated_at_utc")]
    values$canonical_matches <- euro$source$tables$fixtures
    values$elo_ratings <- registry$elo_ratings
    values$edition_lifecycle_state <- as.character(euro$source$tables$status$competition_status[[1L]])
    if (!identical(euro$lifecycle_state, "pre_draw")) {
      # Use the same verified venues, as-of time and Elo history as the
      # installed EURO state. The shared national selector remains mandatory.
      api <- new.env(parent = environment(phase17_provider_verify_euro))
      sys.source(file.path(project_root, "scripts/build_euro_qualifying_outcomes.R"), api)
      api$phase16_euro_cli_ensure_simulation()
      verified <- api$euro_verified_state(project_root, euro$source_retrieved_at_utc)
      values$canonical_matches <- verified$fixtures
      values$elo_ratings <- verified$euro_ratings
      values$resolved_release <- verified$resolved_release
      values$generated_at_utc <- euro$source_retrieved_at_utc
    }
    values
  }
  phase14_state_candidate <- function() {
    if (identical(phase14_state_mode, "accepted")) {
      nl_elo_validate_accepted_state(project_root, nl$source, nl$state, registry$team_identity)
      return(phase14_validate_competition_state_bundle(
        phase14_state_root,
        resolved_release = phase14_release(),
        selector_path = file.path(project_root, "outputs/releases/approved_release.csv"),
        trusted_release_root = file.path(project_root, "outputs/releases")
      ))
    }
    do.call(
      phase14_build_competition_state_candidate,
      c(
        list(edition_id = "uefa_nations_league_2026_27", source_bundle_manifest = nl$source$manifest),
        phase14_state()
      )
    )
  }
  list(
    load_bundles = function(...) bundles,
    # The scheduled CLI has no interactive browser session.  Keep the Safari
    # capability gate intact and use a bounded route smoke for materialization;
    # full WebDriver execution remains injectable for host verification.
    browser_runner = function(path, width, height) {
      valid <- file.exists(path) && file.info(path)$size > 0 &&
        all(vapply(c("dashboard-data", "source-lineage", "data-credits"),
                   grepl, logical(1), x = paste(readLines(path, warn = FALSE), collapse = " "), fixed = TRUE))
      list(valid = isTRUE(valid), width = width, height = height, runner = "bounded-route-smoke")
    },
    phase13_validate_source_bundle = function(...) phase17_provider_gate({
      for (id in phase17_editions()) {
        row <- registry$source_bundles[registry$source_bundles$edition_id == id, , drop = FALSE]
        phase13_validate_source_bundle(row, registry$source_artifacts[registry$source_artifacts$edition_id == id, , drop = FALSE])
      }
      TRUE
    }, "phase13 source"),
    phase13_validate_accepted_snapshot = function(...) phase17_provider_gate({
      for (id in phase17_editions()) phase13_validate_accepted_snapshot(file.path(project_root, "data/competition/accepted", id), registry$editions[registry$editions$edition_id == id, , drop = FALSE], registry$source_bundles, registry$source_artifacts, project_root = project_root)
      TRUE
    }, "phase13 snapshot"),
    phase13_validate_competition_edition_registries = function(...) phase17_provider_gate(phase13_validate_competition_edition_registries(registry$editions, source_bundles = registry$source_bundles, trusted_release_root = file.path(project_root, "outputs/releases"), selector_path = file.path(project_root, "outputs/releases/approved_release.csv"), resolved_release = phase14_release(), project_root = project_root), "phase13 registry"),
    phase14_state_bundle_shared_preflight = function(...) phase17_provider_gate(do.call(phase14_state_bundle_shared_preflight, c(list(ids = phase17_editions()), phase14_shared())), "phase14 shared preflight"),
    phase14_build_competition_state_candidate = function(...) phase17_provider_bounded_gate(phase14_state_candidate(), "phase14 state candidate", phase14_state_timeout_seconds),
    phase14_build_fixture_forecasts = function(...) phase17_provider_gate(do.call(phase14_build_fixture_forecasts, phase14_forecast()), "phase14 forecast boundary"),
    phase14_resolve_approved_release = function(...) phase17_provider_gate(phase14_release(), "phase14 release"),
    phase17_validate_probability_inputs = function(...) phase17_provider_gate({ phase17_validate_probability_inputs(nl); phase17_validate_probability_inputs(euro); TRUE }, "phase17 probability"),
    phase17_validate_competition_freshness = function(...) phase17_provider_gate({ phase17_validate_competition_freshness(nl, cutoff = as.POSIXct(now, tz = "UTC")); phase17_validate_competition_freshness(euro, cutoff = as.POSIXct(now, tz = "UTC")); TRUE }, "phase17 freshness"),
    phase15_validate_nl_outcomes_bundle = function(...) phase17_provider_gate(phase15_validate_nl_outcomes_bundle(context$nl_outcomes), "phase15 outcomes"),
    phase15_nl_compare_replays = function(...) phase17_provider_gate(phase15_nl_compare_replays(context$nl_outcomes, phase15_nl_read_outcomes_bundle(file.path(project_root, "outputs/competition/uefa_nations_league_2026_27/outcomes"), validate = TRUE), label = "replay"), "phase15 replay"),
    phase16_validate_euro_source_bundle = function(...) phase17_provider_gate(phase16_validate_euro_source_bundle(context$euro_source$euro_candidate), "phase16 source"),
    validate_euro_activation = function(...) phase17_provider_gate(validate_euro_activation(context$euro_source$euro_candidate), "phase16 activation"),
    phase16_validate_euro_outcomes_bundle = function(...) phase17_provider_gate(phase16_validate_euro_outcomes_bundle(context$euro_outcomes), "phase16 outcomes"),
    phase16_compare_euro_outcomes_replays = function(...) phase17_provider_gate(phase16_compare_euro_outcomes_replays(context$euro_outcomes, phase16_read_euro_outcomes_bundle(output_root = file.path(project_root, "outputs/competition/uefa_euro_2028_qualifying/outcomes"), validate = TRUE)), "phase16 replay")
  )
}
