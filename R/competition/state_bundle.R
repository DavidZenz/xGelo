#' Phase 14 edition-scoped competition state candidate orchestration.
#'
#' This module is deliberately an in-memory candidate boundary.  It composes
#' accepted edition metadata with canonical matches and the release-active
#' forecast layer, but never promotes a derived state into a durable output.

if (!exists("phase14_build_fixture_forecasts", mode = "function")) {
  phase14_state_bundle_bootstrap_root <- normalizePath(".", winslash = "/", mustWork = FALSE)
  repeat {
    if (dir.exists(file.path(phase14_state_bundle_bootstrap_root, "R/competition")) &&
        dir.exists(file.path(phase14_state_bundle_bootstrap_root, "scripts"))) break
    if (dir.exists(file.path(phase14_state_bundle_bootstrap_root, ".git")) ||
        file.exists(file.path(phase14_state_bundle_bootstrap_root, ".git"))) {
      break
    }
    phase14_state_bundle_bootstrap_parent <- dirname(phase14_state_bundle_bootstrap_root)
    if (identical(phase14_state_bundle_bootstrap_parent, phase14_state_bundle_bootstrap_root)) break
    phase14_state_bundle_bootstrap_root <- phase14_state_bundle_bootstrap_parent
  }
  source(file.path(
    phase14_state_bundle_bootstrap_root,
    "R/competition/forecast_layer.R"
  ), local = .GlobalEnv)
}

phase14_state_bundle_project_root <- function(path = ".") {
  if (exists("phase14_forecast_project_root", mode = "function")) {
    return(phase14_forecast_project_root(path))
  }
  candidate <- normalizePath(path, winslash = "/", mustWork = FALSE)
  if (file.exists(candidate) && !dir.exists(candidate)) candidate <- dirname(candidate)
  repeat {
    if (dir.exists(file.path(candidate, "R/competition")) && dir.exists(file.path(candidate, "scripts"))) {
      return(normalizePath(candidate, winslash = "/", mustWork = TRUE))
    }
    if (dir.exists(file.path(candidate, ".git")) || file.exists(file.path(candidate, ".git"))) {
      return(normalizePath(candidate, winslash = "/", mustWork = TRUE))
    }
    parent <- dirname(candidate)
    if (identical(parent, candidate)) break
    candidate <- parent
  }
  normalizePath(path, winslash = "/", mustWork = TRUE)
}

phase14_state_bundle_read_table <- function(value, default_path, name) {
  if (is.null(value)) value <- file.path(phase14_state_bundle_project_root(), default_path)
  if (is.character(value) && length(value) == 1L) {
    path <- as.character(value[[1L]])
    if (!grepl("^/", path) && !file.exists(path)) {
      path <- file.path(phase14_state_bundle_project_root(), path)
    }
    if (!file.exists(path)) stop("Phase 14 ", name, " is missing: ", path, call. = FALSE)
    return(utils::read.csv(path, stringsAsFactors = FALSE, check.names = FALSE, na.strings = ""))
  }
  if (!is.data.frame(value)) stop("Phase 14 ", name, " must be a data frame or CSV path", call. = FALSE)
  value
}

phase14_state_bundle_empty <- function() data.frame(stringsAsFactors = FALSE, check.names = FALSE)

phase14_state_bundle_or <- function(value, fallback) {
  if (is.null(value) || !length(value)) fallback else value
}

phase14_state_bundle_edition_row <- function(edition_registry, edition_id) {
  rows <- phase14_state_bundle_read_table(
    edition_registry,
    "data/competition/registries/competition_editions.csv",
    "competition edition registry"
  )
  if (!"edition_id" %in% names(rows)) stop("Phase 14 competition edition registry requires edition_id", call. = FALSE)
  selected <- rows[as.character(rows$edition_id) == as.character(edition_id), , drop = FALSE]
  if (nrow(selected) > 1L) stop("Phase 14 competition edition registry has ambiguous edition_id: ", edition_id, call. = FALSE)
  if (!nrow(selected)) stop("Phase 14 competition edition is not registered: ", edition_id, call. = FALSE)
  selected
}

phase14_state_bundle_scalar_text <- function(row, field, default = NA_character_) {
  if (!is.data.frame(row) || !nrow(row) || !field %in% names(row)) return(default)
  value <- as.character(row[[field]][[1L]])
  if (is.na(value) || !nzchar(trimws(value))) default else trimws(value)
}

phase14_state_bundle_order_rows <- function(data) {
  if (!is.data.frame(data) || nrow(data) < 2L) return(data)
  key_columns <- intersect(
    c(
      "edition_id", "fixture_id", "match_id", "source_match_id", "result_id",
      "group_id", "team_id", "rank", "scheduled_at_utc", "kickoff_utc",
      "confirmed_kickoff_at_utc", "date", "home_team_id", "away_team_id"
    ),
    names(data)
  )
  keys <- lapply(key_columns, function(column) {
    values <- as.character(data[[column]])
    values[is.na(values)] <- "<NA>"
    values
  })
  row_hash <- vapply(seq_len(nrow(data)), function(index) {
    phase14_forecast_hash_data(data[index, , drop = FALSE])
  }, character(1))
  index <- do.call(order, c(keys, list(row_hash, method = "radix")))
  data[index, , drop = FALSE]
}

phase14_state_bundle_edition_rows <- function(
    data,
    edition_id,
    name,
    allow_unscoped = TRUE,
    allow_foreign = FALSE) {
  if (is.null(data)) return(phase14_state_bundle_empty())
  if (!is.data.frame(data)) stop("Phase 14 ", name, " must be a data frame", call. = FALSE)
  if (!"edition_id" %in% names(data)) {
    if (!isTRUE(allow_unscoped)) {
      stop("Phase 14 ", name, " must declare edition_id before shared orchestration", call. = FALSE)
    }
    return(data)
  }
  values <- as.character(data$edition_id)
  foreign <- !is.na(values) & nzchar(values) & values != as.character(edition_id)
  if (any(foreign) && !isTRUE(allow_foreign)) {
    stop(
      "Phase 14 cross-edition join rejected for ", name,
      ": expected edition_id=", edition_id,
      ", found=", paste(unique(values[foreign]), collapse = "|"),
      call. = FALSE
    )
  }
  phase14_state_bundle_order_rows(data[!foreign, , drop = FALSE])
}

phase14_state_bundle_match_rows <- function(canonical_matches, edition_id, edition_count) {
  if (is.null(canonical_matches)) return(phase14_state_bundle_empty())
  if (!is.data.frame(canonical_matches)) stop("Phase 14 canonical_matches must be a data frame", call. = FALSE)
  if (!"edition_id" %in% names(canonical_matches)) {
    if (edition_count > 1L && nrow(canonical_matches)) {
      stop("Phase 14 canonical_matches must declare edition_id for shared orchestration", call. = FALSE)
    }
    return(phase14_state_bundle_order_rows(canonical_matches))
  }
  values <- as.character(canonical_matches$edition_id)
  foreign <- !is.na(values) & nzchar(values) & values != as.character(edition_id)
  phase14_state_bundle_order_rows(canonical_matches[!foreign, , drop = FALSE])
}

phase14_state_bundle_status_rows <- function(rows) {
  if (!nrow(rows) || !"match_status" %in% names(rows) && !"source_status" %in% names(rows)) {
    return(rows[FALSE, , drop = FALSE])
  }
  status_column <- if ("match_status" %in% names(rows)) "match_status" else "source_status"
  status <- tolower(trimws(as.character(rows[[status_column]])))
  rows[status %in% c("completed", "complete", "played", "final", "result"), , drop = FALSE]
}

phase14_state_bundle_resolved_release <- function(
    resolved_release,
    selector_path,
    trusted_release_root) {
  if (!is.null(resolved_release)) return(resolved_release)
  selector <- phase14_state_bundle_or(selector_path, file.path(trusted_release_root, "approved_release.csv"))
  # There is intentionally no raw-model fallback at this boundary.
  phase14_resolve_approved_release(selector, trusted_release_root)
}

phase14_state_bundle_manifest <- function(
    resolved_release,
    model_manifest,
    model_manifest_path) {
  phase14_forecast_model_manifest(
    resolved_release,
    model_manifest = model_manifest,
    model_manifest_path = model_manifest_path
  )
}

phase14_state_bundle_active_input_audit <- function(
    resolved_release,
    model_manifest,
    model_manifest_path,
    canonical_matches,
    team_registry,
    national_team_xg_registry,
    national_team_xg_history,
    elo_ratings) {
  manifest <- phase14_state_bundle_manifest(resolved_release, model_manifest, model_manifest_path)
  active_ids <- unique(vapply(manifest$active_predictors, phase14_forecast_active_feature_id, character(1)))
  dropped <- manifest$dropped_predictors_with_reason
  xg_active <- phase14_forecast_active_xg(manifest$active_predictors)
  xg_status <- if (!xg_active) "inactive_optional_unavailable" else "active_required_missing"
  xg_reason <- if (!xg_active) "inactive_predictors_registered_missingness" else "no_accepted_point_in_time_national_team_xg"
  forecastable <- if (is.data.frame(canonical_matches) && nrow(canonical_matches)) {
    edition_values <- if ("edition_id" %in% names(canonical_matches)) unique(as.character(canonical_matches$edition_id)) else character()
    edition_for_check <- if (length(edition_values)) edition_values[[1L]] else ""
    vapply(seq_len(nrow(canonical_matches)), function(index) {
      identical(phase14_forecast_eligibility(canonical_matches, index, edition_for_check), "eligible")
    }, logical(1))
  } else logical()

  xg_registry <- national_team_xg_registry
  if (is.null(xg_registry)) {
    xg_registry <- file.path(
      phase14_state_bundle_project_root(),
      "data/competition/registries/national_team_xg_sources.csv"
    )
  }
  if (xg_active) {
    xg_registry <- phase14_national_team_xg_registry_read(
      xg_registry,
      project_root = phase14_state_bundle_project_root()
    )
    phase14_validate_national_team_xg_registry(
      xg_registry,
      project_root = phase14_state_bundle_project_root(),
      verify_artifacts = TRUE
    )
    accepted <- any(as.character(xg_registry$acceptance_status) == "accepted")
    history_present <- is.data.frame(national_team_xg_history) && nrow(national_team_xg_history) > 0L
    if (accepted && history_present && any(forecastable)) {
      teams <- unique(c(as.character(canonical_matches$home_team_id), as.character(canonical_matches$away_team_id)))
      cutoff <- min(as.POSIXct(canonical_matches$feature_cutoff_utc, format = "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"), na.rm = TRUE)
      form <- phase14_build_model_form(
        xg_history = national_team_xg_history,
        teams = teams,
        feature_cutoff_utc = phase14_forecast_format_utc(cutoff),
        span = 12L,
        registry = xg_registry,
        edition_id = unique(as.character(canonical_matches$edition_id))[[1L]],
        project_root = phase14_state_bundle_project_root()
      )
      covered <- all(as.character(form$availability_status) == "available")
      if (covered) {
        xg_status <- "available"
        xg_reason <- "accepted_point_in_time_national_team_xg"
      }
    } else if (!any(forecastable)) {
      xg_status <- "active_not_required_ineligible"
      xg_reason <- "no_forecastable_fixture"
    }
  }

  elo_status <- "not_required"
  required_status <- "available"
  failure_reason <- NA_character_
  if ("elo_diff" %in% active_ids) {
    elo_status <- "available"
    validated_team_registry <- phase14_forecast_team_registry(team_registry)
    team_name_lookup <- phase14_forecast_team_name_lookup(validated_team_registry)
    elo_index <- phase14_state_bundle_elo_index(elo_ratings)
    if (!is.data.frame(elo_ratings) || !nrow(elo_ratings)) {
      elo_status <- "active_required_missing"
      required_status <- "unavailable"
      failure_reason <- "active_predictor_evidence_unavailable"
    } else if (nrow(canonical_matches)) {
      eligible <- forecastable
      if (any(eligible)) {
        available <- vapply(which(eligible), function(index) {
          kickoff <- tryCatch(phase14_forecast_match_kickoff(canonical_matches, index), error = function(error) NULL)
          if (is.null(kickoff)) return(FALSE)
          cutoff <- tryCatch(phase14_forecast_cutoff_for_row(canonical_matches, index, kickoff, NULL), error = function(error) NULL)
          if (is.null(cutoff)) return(FALSE)
          home <- phase14_forecast_row_value(canonical_matches, index, "home_team_id", NA_character_)
          away <- phase14_forecast_row_value(canonical_matches, index, "away_team_id", NA_character_)
          if (is.na(team_name_lookup[[home]]) || is.na(team_name_lookup[[away]])) return(FALSE)
          evidence <- phase14_state_bundle_elo_evidence(
            elo_index, team_name_lookup[[home]], team_name_lookup[[away]], cutoff,
            phase14_forecast_row_value(canonical_matches, index, "venue", "home")
          )
          isTRUE(evidence$available)
        }, logical(1))
        if (any(!available)) {
          elo_status <- "active_required_missing"
          required_status <- "unavailable"
          failure_reason <- "active_predictor_evidence_unavailable"
        }
      }
    }
  }
  if (identical(xg_status, "active_required_missing")) {
    required_status <- "unavailable"
    failure_reason <- "active_national_team_xg_unavailable"
  }
  list(
    model_id = manifest$model_id,
    active_predictors = manifest$active_predictors,
    active_feature_ids = active_ids,
    dropped_predictors_with_reason = dropped,
    model_manifest_sha256 = manifest$manifest_sha256,
    xg_evidence_status = xg_status,
    xg_evidence_reason = xg_reason,
    elo_evidence_status = elo_status,
    required_active_input_status = required_status,
    failure_reason = failure_reason,
    fan_out = 0L
  )
}

phase14_state_bundle_elo_index <- function(elo_ratings) {
  if (!is.data.frame(elo_ratings)) return(NULL)
  team_col <- if ("team" %in% names(elo_ratings)) "team" else if ("team_canonical" %in% names(elo_ratings)) "team_canonical" else ""
  date_col <- if ("date" %in% names(elo_ratings)) "date" else if ("evidence_date" %in% names(elo_ratings)) "evidence_date" else ""
  if (!nzchar(team_col) || !nzchar(date_col) || !"rating" %in% names(elo_ratings)) return(NULL)
  evidence_col <- c("evidence_at_utc", "evidence_completed_at_utc", "updated_at_utc", "timestamp_utc")
  evidence_col <- evidence_col[evidence_col %in% names(elo_ratings)]
  evidence <- if (length(evidence_col)) {
    parsed <- as.POSIXct(as.character(elo_ratings[[evidence_col[[1L]]]]), format = "%Y-%m-%dT%H:%M:%OSZ", tz = "UTC")
    missing <- is.na(parsed)
    if (any(missing)) parsed[missing] <- as.POSIXct(paste(as.Date(elo_ratings[[date_col]][missing]), "00:00:00"), tz = "UTC")
    parsed
  } else {
    as.POSIXct(paste(as.Date(elo_ratings[[date_col]]), "00:00:00"), tz = "UTC")
  }
  ratings <- suppressWarnings(as.numeric(elo_ratings$rating))
  keep <- !is.na(evidence) & is.finite(ratings)
  if (!any(keep)) return(NULL)
  rows <- data.frame(
    team = as.character(elo_ratings[[team_col]][keep]),
    evidence = as.numeric(evidence[keep]),
    rating = ratings[keep],
    stringsAsFactors = FALSE
  )
  split_rows <- split(rows[c("evidence", "rating")], rows$team)
  lapply(split_rows, function(value) value[order(value$evidence, method = "radix"), , drop = FALSE])
}

phase14_state_bundle_elo_evidence <- function(index, home, away, cutoff_utc, venue, home_advantage = 60) {
  if (is.null(index)) return(list(value = NA_real_, available = FALSE, latest = as.POSIXct(NA)))
  cutoff <- tryCatch(phase14_forecast_parse_utc(cutoff_utc, "feature cutoff"), error = function(error) NULL)
  if (is.null(cutoff)) return(list(value = NA_real_, available = FALSE, latest = as.POSIXct(NA)))
  latest <- function(team) {
    rows <- index[[as.character(team)]]
    if (is.null(rows) || !nrow(rows)) return(NULL)
    eligible <- which(rows$evidence < as.numeric(cutoff))
    if (!length(eligible)) return(NULL)
    rows[eligible[[length(eligible)]], , drop = FALSE]
  }
  home_row <- latest(home)
  away_row <- latest(away)
  if (is.null(home_row) || is.null(away_row)) return(list(value = NA_real_, available = FALSE, latest = as.POSIXct(NA)))
  value <- as.numeric(home_row$rating[[1L]]) - as.numeric(away_row$rating[[1L]])
  if (identical(venue, "home")) value <- value + as.numeric(home_advantage)
  if (identical(venue, "away")) value <- value - as.numeric(home_advantage)
  list(
    value = value,
    available = is.finite(value),
    latest = as.POSIXct(max(home_row$evidence[[1L]], away_row$evidence[[1L]]), origin = "1970-01-01", tz = "UTC")
  )
}

phase14_state_bundle_empty_candidate <- function(
    edition_id,
    lifecycle_state,
    reason,
    shared_input_audit,
    resolved_release = NULL,
    edition_row = NULL,
    canonical_matches = NULL,
    team_registry = NULL,
    generated_at_utc = NULL) {
  empty_forecast <- phase14_forecast_empty_result(reason)
  rows <- phase14_state_bundle_match_rows(canonical_matches, edition_id, 1L)
  status <- if (nrow(rows) && !is.null(team_registry) && is.data.frame(edition_row)) {
    phase14_state_bundle_failure_status(
      rows = rows,
      edition_id = edition_id,
      reason = reason,
      team_registry = team_registry,
      edition_registry = edition_row,
      resolved_release = resolved_release,
      shared_input_audit = shared_input_audit,
      generated_at_utc = generated_at_utc
    )
  } else {
    phase14_state_bundle_status_template()[FALSE, , drop = FALSE]
  }
  empty_forecast$fixture_status <- status
  list(
    edition_id = as.character(edition_id),
    candidate_status = "invalid",
    failure_reason = as.character(reason),
    lifecycle_state = as.character(lifecycle_state),
    edition_registry = edition_row,
    fixtures = rows,
    results = phase14_state_bundle_empty(),
    groups = phase14_state_bundle_empty(),
    standings = phase14_state_bundle_empty(),
    competition_form = phase14_state_bundle_empty(),
    all_senior_form = phase14_state_bundle_empty(),
    forecast = empty_forecast,
    forecast_status = status,
    shared_input_audit = shared_input_audit,
    resolved_release = resolved_release,
    state_status = reason
  )
}

phase14_state_bundle_candidate <- function(
    edition_id,
    edition_row,
    canonical_matches,
    team_registry,
    resolved_release,
    selector_path,
    trusted_release_root,
    elo_ratings,
    national_team_xg_registry,
    national_team_xg_history,
    model_manifest,
    model_manifest_path,
    results,
    groups,
    standings,
    competition_form,
    all_senior_form,
    historical_matches,
    shared_input_audit) {
  lifecycle <- phase14_state_bundle_scalar_text(edition_row, "lifecycle_state", "scheduled")
  rows <- phase14_state_bundle_match_rows(canonical_matches, edition_id, 1L)
  if (identical(lifecycle, "pre_draw")) {
    forecast <- phase14_forecast_empty_result("pre_draw")
    candidate <- list(
      edition_id = as.character(edition_id),
      candidate_status = "valid",
      failure_reason = NA_character_,
      lifecycle_state = lifecycle,
      edition_registry = edition_row,
      fixtures = phase14_state_bundle_empty(),
      results = phase14_state_bundle_empty(),
      groups = phase14_state_bundle_empty(),
      standings = phase14_state_bundle_empty(),
      competition_form = phase14_state_bundle_empty(),
      all_senior_form = phase14_state_bundle_empty(),
      forecast = forecast,
      forecast_status = "pre_draw",
      shared_input_audit = shared_input_audit,
      resolved_release = resolved_release,
      state_status = "pre_draw"
    )
    return(candidate)
  }

  fixture_rows <- phase14_state_bundle_edition_rows(rows, edition_id, "fixtures")
  result_rows <- if (!is.null(results)) {
    phase14_state_bundle_edition_rows(results, edition_id, "results")
  } else {
    phase14_state_bundle_status_rows(fixture_rows)
  }
  group_rows <- phase14_state_bundle_edition_rows(groups, edition_id, "groups")
  standing_rows <- phase14_state_bundle_edition_rows(standings, edition_id, "standings")
  competition_form_rows <- phase14_state_bundle_edition_rows(competition_form, edition_id, "competition_form")
  all_senior_form_rows <- phase14_state_bundle_edition_rows(all_senior_form, edition_id, "all_senior_form")

  forecast <- phase14_build_fixture_forecasts(
    canonical_matches = fixture_rows,
    team_registry = team_registry,
    resolved_release = resolved_release,
    selector_path = selector_path,
    trusted_release_root = trusted_release_root,
    elo_ratings = elo_ratings,
    national_team_xg_registry = national_team_xg_registry,
    national_team_xg_history = national_team_xg_history,
    model_manifest = model_manifest,
    model_manifest_path = model_manifest_path,
    edition_registry = edition_row,
    edition_lifecycle_state = lifecycle
  )
  forecast_status <- forecast$fixture_status
  valid <- !length(shared_input_audit$failure_reason) || is.na(shared_input_audit$failure_reason)
  if (nrow(forecast_status) && any(as.character(forecast_status$forecast_status) == "suppressed")) valid <- FALSE
  failure_reason <- if (valid) NA_character_ else {
    if (length(shared_input_audit$failure_reason) && !is.na(shared_input_audit$failure_reason)) {
      shared_input_audit$failure_reason
    } else {
      unique(as.character(forecast_status$suppression_reason))[1L]
    }
  }
  list(
    edition_id = as.character(edition_id),
    candidate_status = if (valid) "valid" else "invalid",
    failure_reason = failure_reason,
    lifecycle_state = lifecycle,
    edition_registry = edition_row,
    fixtures = fixture_rows,
    results = result_rows,
    groups = group_rows,
    standings = standing_rows,
    competition_form = competition_form_rows,
    all_senior_form = all_senior_form_rows,
    forecast = forecast,
    forecast_status = forecast_status,
    shared_input_audit = shared_input_audit,
    resolved_release = resolved_release,
    state_status = if (valid) "scheduled" else "suppressed"
  )
}

#' Build one edition-scoped candidate, or a deterministic shared bundle.
#'
#' A vector edition_id is the only supported shared orchestration form.  Shared
#' release/strength/history failures fan out to every candidate; fixtures,
#' results, standings, form, and forecasts remain edition-local.
phase14_build_competition_state_candidate <- function(
    edition_id,
    edition_registry = NULL,
    canonical_matches = NULL,
    team_registry = file.path(phase14_state_bundle_project_root(), "data/competition/registries/team_identity.csv"),
    resolved_release = NULL,
    selector_path = NULL,
    trusted_release_root = file.path(phase14_state_bundle_project_root(), "outputs/releases"),
    elo_ratings = NULL,
    national_team_xg_registry = NULL,
    national_team_xg_history = NULL,
    model_manifest = NULL,
    model_manifest_path = "outputs/benchmarks/rolling_tournaments/phase09-baselines-frozen/manifests/model_manifests.csv",
    results = NULL,
    groups = NULL,
    standings = NULL,
    competition_form = NULL,
    all_senior_form = NULL,
    historical_matches = NULL,
    ...) {
  ids <- unique(as.character(edition_id))
  if (!length(ids) || any(is.na(ids) | !nzchar(ids))) stop("Phase 14 state candidate requires non-empty edition_id", call. = FALSE)
  if (length(ids) != length(as.character(edition_id))) stop("Phase 14 state candidate edition_id values must be unique", call. = FALSE)
  registry <- phase14_state_bundle_read_table(
    edition_registry,
    "data/competition/registries/competition_editions.csv",
    "competition edition registry"
  )
  edition_rows <- lapply(ids, function(id) phase14_state_bundle_edition_row(registry, id))
  names(edition_rows) <- ids
  resolved <- phase14_state_bundle_resolved_release(resolved_release, selector_path, trusted_release_root)
  audit <- phase14_state_bundle_active_input_audit(
    resolved,
    model_manifest,
    model_manifest_path,
    phase14_state_bundle_or(canonical_matches, phase14_state_bundle_empty()),
    team_registry,
    national_team_xg_registry,
    national_team_xg_history,
    elo_ratings
  )
  shared_failure <- if (length(audit$failure_reason) && !is.na(audit$failure_reason)) audit$failure_reason else NULL
  if (length(ids) > 1L) {
    if (!is.null(canonical_matches) && is.data.frame(canonical_matches) && nrow(canonical_matches) && !"edition_id" %in% names(canonical_matches)) {
      stop("Phase 14 canonical_matches must declare edition_id for shared orchestration", call. = FALSE)
    }
    audit$fan_out <- if (!is.null(shared_failure)) as.integer(length(ids)) else 0L
    candidates <- lapply(seq_along(ids), function(index) {
      id <- ids[[index]]
      if (!is.null(shared_failure)) {
        return(phase14_state_bundle_empty_candidate(
          id,
          lifecycle_state = phase14_state_bundle_scalar_text(edition_rows[[index]], "lifecycle_state", "scheduled"),
          reason = shared_failure,
          shared_input_audit = audit,
          resolved_release = resolved,
          edition_row = edition_rows[[index]]
        ))
      }
      local_audit <- audit
      local_audit$fan_out <- 0L
      local_rows <- phase14_state_bundle_match_rows(canonical_matches, id, length(ids))
      phase14_state_bundle_candidate(
        id,
        edition_rows[[index]],
        local_rows,
        team_registry,
        resolved,
        selector_path,
        trusted_release_root,
        elo_ratings,
        national_team_xg_registry,
        national_team_xg_history,
        model_manifest,
        model_manifest_path,
        results,
        groups,
        standings,
        competition_form,
        all_senior_form,
        historical_matches,
        local_audit
      )
    })
    names(candidates) <- ids
    return(list(
      candidates = candidates,
      shared_input_audit = audit,
      edition_ids = ids,
      resolved_release = resolved
    ))
  }

  if (!is.null(canonical_matches) && is.data.frame(canonical_matches) && "edition_id" %in% names(canonical_matches)) {
    values <- as.character(canonical_matches$edition_id)
    if (any(!is.na(values) & nzchar(values) & values != ids[[1L]])) {
      stop("Phase 14 cross-edition canonical_matches rejected for edition_id=", ids[[1L]], call. = FALSE)
    }
  }
  audit$fan_out <- 0L
  phase14_state_bundle_candidate(
    ids[[1L]],
    edition_rows[[1L]],
    phase14_state_bundle_match_rows(canonical_matches, ids[[1L]], 1L),
    team_registry,
    resolved,
    selector_path,
    trusted_release_root,
    elo_ratings,
    national_team_xg_registry,
    national_team_xg_history,
    model_manifest,
    model_manifest_path,
    results,
    groups,
    standings,
    competition_form,
    all_senior_form,
    historical_matches,
    audit
  )
}

phase14_build_competition_state_candidates <- phase14_build_competition_state_candidate

# Several older analytical modules define a scalar-only `%||%` helper.  State
# batches legitimately pass data frames and multi-value vectors through this
# operator, so restore a length-safe definition at the shared boundary before
# any embedded caller invokes the production API.
`%||%` <- function(left, right) {
  if (is.null(left) || !length(left)) return(right)
  if (length(left) == 1L && is.na(left[[1L]])) return(right)
  left
}

# ---------------------------------------------------------------------------
# Phase 14 production state-batch boundary
# ---------------------------------------------------------------------------
#
# The original candidate function above is retained as the small tracer
# implementation used by the earlier phase tests.  The production boundary
# below adds the properties that are intentionally absent from that tracer:
# one shared preflight, edition-local work, exact artifact inventory, stable
# hashes, and a fail-closed validator.  All state remains in memory here;
# durable publication is owned by the later promotion plan.

phase14_state_bundle_expected_inventory <- function() {
  c(
    "state/canonical_matches.csv",
    "state/standings.csv",
    "state/competition_form.csv",
    "state/all_international_form.csv",
    "state/model_form.csv",
    "state/forecast_status.csv",
    "state/forecasts.csv",
    "state/forecast_top10.csv",
    "audit/standings_reconciliation.csv",
    "audit/state_manifest.csv",
    "local/score_distributions.rds"
  )
}

phase14_state_bundle_registered_outcomes_inventory <- function() {
  c(
    "outcomes/competition_topology.csv",
    "outcomes/stage_slots.csv",
    "outcomes/projected_standings.csv",
    "outcomes/projected_rankings.csv",
    "outcomes/transition_outcomes.csv",
    "outcomes/team_path_probabilities.csv",
    "outcomes/fixture_forecast_form.csv",
    "outcomes/euro_priority_queue.csv",
    "outcomes/simulation_metadata.csv",
    "outcomes/outcomes_manifest.csv"
  )
}

phase14_state_bundle_named_empty <- function() {
  data.frame(stringsAsFactors = FALSE, check.names = FALSE)
}

phase14_state_bundle_is_score_grid <- function(value) {
  is.data.frame(value) && all(c(
    "score_distribution_id", "home_goals", "away_goals", "probability",
    "support_max_home", "support_max_away", "raw_tail_mass", "normalized"
  ) %in% names(value))
}

phase14_state_bundle_hash_value <- function(value) {
  if (!requireNamespace("digest", quietly = TRUE)) {
    stop("digest is required for Phase 14 state-bundle lineage", call. = FALSE)
  }
  if (is.data.frame(value)) {
    # The local score grid is a binary artifact.  Hash its deterministic R
    # serialization instead of materializing a large CSV representation.
    if (phase14_state_bundle_is_score_grid(value)) {
      return(digest::digest(value, algo = "sha256", serialize = TRUE))
    }
    # Header-only CSVs are valid (notably pre_draw and inactive optional
    # evidence).  Base::read.csv can change the storage type of zero-row
    # columns, so hash every empty data frame by its stable column-name
    # schema rather than by in-memory column attributes.
    if (!nrow(value)) {
      return(digest::digest(paste(names(value), collapse = "|"), algo = "sha256", serialize = FALSE))
    }
    return(phase14_forecast_hash_data(value))
  }
  if (is.raw(value)) return(digest::digest(value, algo = "sha256", serialize = FALSE))
  digest::digest(value, algo = "sha256")
}

phase14_state_bundle_row_hashes <- function(value) {
  if (!is.data.frame(value) || !nrow(value)) return(character())
  vapply(seq_len(nrow(value)), function(index) {
    phase14_forecast_hash_data(value[index, , drop = FALSE])
  }, character(1))
}

phase14_state_bundle_value_rows <- function(value) {
  if (is.data.frame(value)) return(as.integer(nrow(value)))
  if (is.null(value)) return(0L)
  1L
}

phase14_state_bundle_text <- function(value, default = "") {
  if (is.null(value) || !length(value) || is.na(value[[1L]])) return(default)
  value <- trimws(as.character(value[[1L]]))
  if (!nzchar(value)) default else value
}

phase14_state_bundle_predictor_text <- function(value) {
  value <- as.character(value %||% character())
  value <- value[!is.na(value) & nzchar(trimws(value))]
  paste(unique(value), collapse = "|")
}

phase14_state_bundle_manifest_field <- function(manifest, field, default = "") {
  if (!is.list(manifest) || is.null(manifest[[field]])) return(default)
  value <- manifest[[field]]
  if (length(value) > 1L && is.character(value)) return(paste(value, collapse = "|"))
  phase14_state_bundle_text(value, default)
}

phase14_state_bundle_release_field <- function(release, path, default = "") {
  value <- release
  for (name in strsplit(path, "\\.", fixed = FALSE)[[1L]]) {
    if (!is.list(value) || is.null(value[[name]])) return(default)
    value <- value[[name]]
  }
  phase14_state_bundle_text(value, default)
}

phase14_state_bundle_default_edition_ids <- function(edition_registry) {
  # `both` is an explicit product choice, not a recency query.  The registry
  # order is deliberately ignored so replay does not depend on CSV ordering.
  fixed <- c("uefa_euro_2028_qualifying", "uefa_nations_league_2026_27")
  registry <- phase14_state_bundle_read_table(
    edition_registry,
    "data/competition/registries/competition_editions.csv",
    "competition edition registry"
  )
  registered <- as.character(registry$edition_id)
  ids <- fixed[fixed %in% registered]
  if (length(ids) != length(fixed)) {
    stop("Phase 14 explicit both-edition build requires the registered EURO and Nations League editions", call. = FALSE)
  }
  ids
}

phase14_state_bundle_normalize_edition_ids <- function(edition_id, edition_ids, edition_registry) {
  if (!is.null(edition_id) && !is.null(edition_ids)) {
    stop("Phase 14 state batch accepts edition_id or edition_ids, not both", call. = FALSE)
  }
  ids <- edition_ids %||% edition_id
  if (is.null(ids) || !length(ids)) stop("Phase 14 state batch requires an explicit edition_id", call. = FALSE)
  ids <- as.character(ids)
  if (length(ids) == 1L && identical(tolower(ids[[1L]]), "both")) {
    ids <- phase14_state_bundle_default_edition_ids(edition_registry)
  }
  if (any(is.na(ids) | !nzchar(trimws(ids))) || anyDuplicated(ids)) {
    stop("Phase 14 state batch edition IDs must be non-empty and unique", call. = FALSE)
  }
  if (length(ids) > 1L) {
    preferred <- phase14_state_bundle_default_edition_ids(edition_registry)
    ids <- c(
      preferred[preferred %in% ids],
      sort(setdiff(ids, preferred), method = "radix")
    )
  }
  ids
}

phase14_state_bundle_validate_history <- function(historical_matches, edition_count) {
  if (is.null(historical_matches)) {
    return(list(status = "not_supplied", scope = "all_senior_international", sha256 = ""))
  }
  if (!is.data.frame(historical_matches)) {
    stop("Phase 14 shared historical senior-international input must be a data frame", call. = FALSE)
  }
  historical_matches <- phase14_state_bundle_order_rows(historical_matches)
  scope <- attr(historical_matches, "history_scope") %||% ""
  if ("history_scope" %in% names(historical_matches) && nrow(historical_matches)) {
    declared <- unique(as.character(historical_matches$history_scope))
    declared <- declared[!is.na(declared) & nzchar(declared)]
    if (length(declared)) scope <- paste(unique(declared), collapse = "|")
  }
  if (!nzchar(scope)) scope <- "all_senior_international"
  if (!identical(scope, "all_senior_international")) {
    stop("Phase 14 shared historical input requires declared all_senior_international scope", call. = FALSE)
  }
  if (edition_count > 1L && "edition_id" %in% names(historical_matches)) {
    values <- as.character(historical_matches$edition_id)
    values <- values[!is.na(values) & nzchar(values)]
    if (length(values)) {
      stop("Phase 14 historical competition joins require the declared all_senior_international scope", call. = FALSE)
    }
  }
  list(
    status = if (nrow(historical_matches)) "available" else "empty",
    scope = scope,
    sha256 = phase14_state_bundle_hash_value(historical_matches)
  )
}

phase14_state_bundle_empty_audit <- function(reason = NA_character_, scope = NA_character_) {
  list(
    model_id = "",
    active_predictors = character(),
    active_feature_ids = character(),
    dropped_predictors_with_reason = character(),
    model_manifest_sha256 = "",
    xg_evidence_status = "not_evaluated",
    xg_evidence_reason = "not_evaluated",
    elo_evidence_status = "not_evaluated",
    required_active_input_status = if (is.na(reason)) "not_evaluated" else "unavailable",
    failure_reason = reason,
    failure_scope = scope,
    fan_out = 0L,
    history_status = "not_evaluated",
    history_scope = "all_senior_international",
    history_sha256 = ""
  )
}

phase14_state_bundle_shared_preflight <- function(
    ids,
    edition_registry,
    canonical_matches,
    team_registry,
    resolved_release,
    selector_path,
    trusted_release_root,
    elo_ratings,
    national_team_xg_registry,
    national_team_xg_history,
    model_manifest,
    model_manifest_path,
    historical_matches) {
  identity_error <- NULL
  tryCatch(
    phase14_forecast_team_registry(team_registry),
    error = function(error) identity_error <<- error
  )
  resolved_error <- NULL
  resolved <- resolved_release
  if (is.null(identity_error) && is.null(resolved)) {
    resolved <- tryCatch(
      phase14_state_bundle_resolved_release(resolved_release, selector_path, trusted_release_root),
      error = function(error) {
        resolved_error <<- error
        NULL
      }
    )
  }
  if (is.null(identity_error) && is.null(resolved_error) && is.null(resolved)) {
    resolved_error <- simpleError("Phase 14 approved release is unavailable")
  }

  history_error <- NULL
  history_audit <- tryCatch(
    phase14_state_bundle_validate_history(historical_matches, length(ids)),
    error = function(error) {
      history_error <<- error
      phase14_state_bundle_validate_history(NULL, length(ids))
    }
  )
  manifest <- NULL
  manifest_error <- NULL
  if (is.null(identity_error) && is.null(resolved_error)) {
    manifest <- tryCatch(
      phase14_state_bundle_manifest(resolved, model_manifest, model_manifest_path),
      error = function(error) {
        manifest_error <<- error
        NULL
      }
    )
  }
  audit <- if (!is.null(manifest) && is.null(history_error)) {
    tryCatch(
      phase14_state_bundle_active_input_audit(
        resolved,
        model_manifest,
        model_manifest_path,
        phase14_state_bundle_or(canonical_matches, phase14_state_bundle_empty()),
        team_registry,
        national_team_xg_registry,
        national_team_xg_history,
        elo_ratings
      ),
      error = function(error) {
        manifest_error <<- error
        phase14_state_bundle_empty_audit()
      }
    )
  } else {
    phase14_state_bundle_empty_audit()
  }
  audit$history_status <- history_audit$status
  audit$history_scope <- history_audit$scope
  audit$history_sha256 <- history_audit$sha256

  failure_reason <- NA_character_
  failure_scope <- NA_character_
  if (!is.null(identity_error)) {
    failure_reason <- "shared_identity_validation_failed"
    failure_scope <- "shared"
  } else if (!is.null(resolved_error) || !is.null(manifest_error)) {
    failure_reason <- if (!is.null(resolved_error)) {
      if (exists("phase14_forecast_batch_release_failure_reason", mode = "function")) {
        phase14_forecast_batch_release_failure_reason(resolved_error)
      } else {
        "shared_release_validation_failed"
      }
    } else {
      "shared_release_validation_failed"
    }
    failure_scope <- "shared"
  } else if (!is.null(history_error)) {
    failure_reason <- "shared_history_validation_failed"
    failure_scope <- "shared"
  } else if (!is.null(audit$failure_reason) && !is.na(audit$failure_reason)) {
    failure_reason <- as.character(audit$failure_reason)
    failure_scope <- "shared"
  }
  audit$failure_reason <- failure_reason
  audit$failure_scope <- failure_scope
  audit$release_status <- if (is.null(resolved_error) && is.null(manifest_error) && !is.null(resolved)) "available" else "unavailable"
  audit$release_failure_reason <- if (is.null(resolved_error) && is.null(manifest_error)) NA_character_ else failure_reason
  list(
    resolved_release = resolved,
    manifest = manifest,
    audit = audit,
    failure_reason = if (is.na(failure_reason)) NULL else failure_reason,
    failure_scope = failure_scope,
    identity_error = identity_error,
    resolved_error = resolved_error,
    manifest_error = manifest_error,
    history_error = history_error
  )
}

phase14_state_bundle_model_form <- function(forecast) {
  if (is.list(forecast) && is.list(forecast$features) && is.data.frame(forecast$features$model_form)) {
    model_form <- forecast$features$model_form
    if (all(c("availability_status", "availability_reason") %in% names(model_form))) {
      unavailable <- tolower(trimws(as.character(model_form$availability_status))) %in% c(
        "unavailable", "inactive", "inactive_optional_unavailable"
      )
      has_marker <- grepl(
        "unavailable|inactive",
        tolower(trimws(as.character(model_form$availability_reason)))
      )
      needs_marker <- unavailable & !is.na(model_form$availability_reason) & !has_marker
      model_form$availability_reason[needs_marker] <- paste0(
        "unavailable:",
        model_form$availability_reason[needs_marker]
      )
    }
    return(model_form)
  }
  phase14_state_bundle_named_empty()
}

phase14_state_bundle_status_table <- function(candidate) {
  if (is.data.frame(candidate$forecast_status)) return(candidate$forecast_status)
  data.frame(
    edition_id = as.character(candidate$edition_id),
    lifecycle_state = as.character(candidate$lifecycle_state),
    forecast_status = as.character(candidate$forecast_status %||% candidate$state_status),
    suppression_reason = as.character(candidate$forecast_status %||% candidate$state_status),
    stringsAsFactors = FALSE,
    check.names = FALSE
  )
}

phase14_state_bundle_status_columns <- function() {
  if (exists("phase14_forecast_batch_status_columns", mode = "function")) {
    return(phase14_forecast_batch_status_columns())
  }
  c(
    "edition_id", "fixture_id", "match_id", "kickoff_utc", "feature_cutoff_utc",
    "identity_status", "forecast_status", "suppression_reason", "feature_evidence_status",
    "release_calibration_status", "active_predictors", "dropped_predictors_with_reason",
    "model_manifest_sha256", "model_release_id", "release_manifest_sha256", "release_manifest_path",
    "release_selector_sha256", "model_id", "model_sha256", "calibrator_id", "calibrator_sha256",
    "calibration_data_cutoff", "calibration_gate_id", "calibration_gate_sha256", "model_data_cutoff",
    "feature_evidence_source", "latest_evidence_at_utc", "national_team_xg_status",
    "national_team_xg_source_id", "national_team_xg_sample_count", "national_team_xg_feature_cutoff_utc",
    "national_team_xg_availability_reason", "source_bundle_id", "accepted_state_sha256",
    "edition_registry_revision", "edition_registry_row_sha256", "ruleset_version",
    "team_identity_registry_sha256", "contributing_form_sha256", "contributing_history_sha256",
    "generated_at_utc", "row_sha256"
  )
}

phase14_state_bundle_status_template <- function() {
  columns <- phase14_state_bundle_status_columns()
  as.data.frame(setNames(lapply(columns, function(column) {
    if (column %in% c("edition_registry_revision", "national_team_xg_sample_count")) {
      return(NA_integer_)
    }
    NA_character_
  }), columns), stringsAsFactors = FALSE, check.names = FALSE)
}

phase14_state_bundle_status_identity <- function(value, path, default = "") {
  phase14_state_bundle_release_field(value, path, default)
}

phase14_state_bundle_pre_draw_status <- function(
    edition_id,
    edition_row,
    resolved_release,
    shared_input_audit,
    generated_at_utc = NULL) {
  status <- phase14_state_bundle_status_template()
  status$edition_id <- as.character(edition_id)
  status$identity_status <- "not_applicable"
  status$forecast_status <- "pre_draw"
  status$suppression_reason <- "pre_draw"
  status$feature_evidence_status <- "not_evaluated"
  status$release_calibration_status <- if (is.list(resolved_release) && length(resolved_release)) "fitted" else "unavailable"
  status$active_predictors <- phase14_state_bundle_predictor_text(shared_input_audit$active_predictors %||% character())
  status$dropped_predictors_with_reason <- phase14_state_bundle_predictor_text(shared_input_audit$dropped_predictors_with_reason %||% character())
  status$model_manifest_sha256 <- phase14_state_bundle_text(shared_input_audit$model_manifest_sha256, "")
  status$model_release_id <- phase14_state_bundle_status_identity(resolved_release, "release_identity.release_id")
  status$release_manifest_sha256 <- phase14_state_bundle_status_identity(resolved_release, "release_identity.manifest_sha256")
  status$release_manifest_path <- phase14_state_bundle_text(resolved_release$release_manifest_path, "")
  status$release_selector_sha256 <- phase14_state_bundle_status_identity(resolved_release, "release_identity.selector_self_sha256")
  status$model_id <- phase14_state_bundle_status_identity(resolved_release, "model_identity.model_id")
  status$model_sha256 <- phase14_state_bundle_status_identity(resolved_release, "model_identity.sha256")
  status$calibrator_id <- phase14_state_bundle_status_identity(resolved_release, "calibrator_identity.calibrator_id")
  status$calibrator_sha256 <- phase14_state_bundle_status_identity(resolved_release, "calibrator_identity.sha256")
  status$calibration_data_cutoff <- phase14_state_bundle_text(resolved_release$calibration_data_cutoff, "")
  status$calibration_gate_id <- phase14_state_bundle_status_identity(resolved_release, "calibrator_identity.calibration_gate_id")
  status$calibration_gate_sha256 <- phase14_state_bundle_status_identity(resolved_release, "calibrator_identity.calibration_gate_sha256")
  status$model_data_cutoff <- phase14_state_bundle_text(resolved_release$model_data_cutoff, "")
  status$national_team_xg_status <- phase14_state_bundle_text(shared_input_audit$xg_evidence_status, "inactive_optional_unavailable")
  status$national_team_xg_source_id <- "national_team_xg_sources.csv"
  status$national_team_xg_sample_count <- 0L
  status$national_team_xg_availability_reason <- phase14_state_bundle_text(
    shared_input_audit$xg_evidence_reason,
    "inactive_predictors_registered_missingness"
  )
  if (is.data.frame(edition_row) && nrow(edition_row)) {
    status$source_bundle_id <- phase14_state_bundle_scalar_text(edition_row, "source_bundle_id", "")
    status$accepted_state_sha256 <- phase14_state_bundle_hash_value(edition_row)
    status$edition_registry_revision <- suppressWarnings(as.integer(
      phase14_state_bundle_scalar_text(edition_row, "registry_revision", NA_character_)
    ))
    status$edition_registry_row_sha256 <- phase14_state_bundle_scalar_text(edition_row, "row_sha256", "")
    status$ruleset_version <- phase14_state_bundle_scalar_text(edition_row, "ruleset_version", "phase14-state-v1")
  } else {
    status$ruleset_version <- "phase14-state-v1"
  }
  status$generated_at_utc <- phase14_state_bundle_text(generated_at_utc, "")
  status$row_sha256 <- ""
  if (exists("phase14_forecast_batch_hash_row", mode = "function")) {
    status <- phase14_forecast_batch_hash_row(status)
  }
  status
}

phase14_state_bundle_failure_status <- function(
    rows,
    edition_id,
    reason,
    team_registry,
    edition_registry,
    resolved_release,
    shared_input_audit,
    generated_at_utc = NULL) {
  if (!is.data.frame(rows) || !nrow(rows)) {
    return(phase14_state_bundle_status_template()[FALSE, , drop = FALSE])
  }
  registry <- if (exists("phase14_forecast_batch_registry", mode = "function")) {
    phase14_forecast_batch_registry(team_registry)
  } else {
    phase14_forecast_team_registry(team_registry)
  }
  rows <- phase14_state_bundle_order_rows(rows)
  status_rows <- lapply(seq_len(nrow(rows)), function(index) {
    fallback <- phase14_forecast_batch_fallback_row(rows, index, edition_id, registry)
    feature_result <- list(
      feature_table = data.frame(match_id = as.character(fallback$match_id), stringsAsFactors = FALSE),
      model_form = data.frame(team_id = character(), stringsAsFactors = FALSE),
      active_predictors = shared_input_audit$active_predictors %||% character(),
      dropped_predictors_with_reason = shared_input_audit$dropped_predictors_with_reason %||% character(),
      model_manifest_sha256 = shared_input_audit$model_manifest_sha256 %||% "",
      model_data_cutoff = phase14_state_bundle_text(resolved_release$model_data_cutoff, ""),
      feature_evidence_status = "unavailable",
      feature_evidence_source = character(),
      latest_evidence_at_utc = NA_character_,
      national_team_xg_status = phase14_state_bundle_text(shared_input_audit$xg_evidence_status, "unavailable"),
      national_team_xg_source_id = "national_team_xg_sources.csv",
      national_team_xg_sample_count = 0L,
      national_team_xg_feature_cutoff_utc = NA_character_,
      national_team_xg_availability_reason = phase14_state_bundle_text(shared_input_audit$xg_evidence_reason, reason)
    )
    lineage <- phase14_forecast_batch_lineage_row(
      fallback,
      feature_result,
      resolved_release %||% list(),
      registry,
      edition_registry,
      forecast_status = "suppressed",
      suppression_reason = reason,
      release_calibration_status = if (is.list(resolved_release) && length(resolved_release)) "fitted" else "unavailable",
      identity_status = if (grepl("identity", reason, fixed = TRUE)) "unresolved" else "resolved",
      generated_at_utc = generated_at_utc
    )
    lineage <- phase14_forecast_batch_hash_row(lineage)
    lineage[, phase14_state_bundle_status_columns(), drop = FALSE]
  })
  output <- do.call(rbind, status_rows)
  rownames(output) <- NULL
  output
}

phase14_state_bundle_is_euro_edition <- function(edition_id) {
  identical(as.character(edition_id), "uefa_euro_2028_qualifying")
}

phase14_state_bundle_phase16_reason <- function(validation = NULL, fallback = "unavailable") {
  original <- if (is.list(validation)) {
    phase14_state_bundle_text(validation$failure_reason %||% validation$reason, fallback)
  } else {
    phase14_state_bundle_text(validation, fallback)
  }
  normalized <- tolower(gsub("[^a-z0-9_]+", "_", original))
  if (grepl("revision_blocked|incumbent_revision", normalized)) return(list(mapped = "revision_blocked", original = original))
  if (grepl("host.*unresolved|unresolved_host", normalized)) return(list(mapped = "host_place_unresolved", original = original))
  if (grepl("external.*eligib|eligib.*external|nations_league.*unresolved", normalized)) return(list(mapped = "unresolved_external_eligibility", original = original))
  if (grepl("unsupported.*topology|topology.*unsupported", normalized)) return(list(mapped = "unsupported_topology", original = original))
  if (grepl("pre_draw|awaiting.*draw", normalized)) return(list(mapped = "pre_draw", original = original))
  list(mapped = fallback, original = original)
}

phase14_state_bundle_edition_input <- function(value, edition_id) {
  if (is.null(value)) return(NULL)
  if (is.list(value) && !is.data.frame(value) && !is.null(names(value)) && edition_id %in% names(value)) {
    return(value[[edition_id]])
  }
  if (is.data.frame(value) && "edition_id" %in% names(value)) {
    return(value[as.character(value$edition_id) == as.character(edition_id), , drop = FALSE])
  }
  value
}

phase14_state_bundle_euro_activation_candidate <- function(
    edition_id,
    edition_row,
    fixtures,
    groups,
    standings,
    results,
    source_status = NULL,
    source_bundle_manifest = NULL,
    team_registry = NULL,
    activation = NULL) {
  if (is.list(activation)) {
    candidate <- activation
    if (is.null(candidate$resources)) {
      candidate$resources <- list(
        teams = candidate$teams,
        groups = candidate$groups %||% groups,
        fixtures = candidate$fixtures %||% fixtures,
        standings = candidate$standings %||% standings,
        results = candidate$results %||% results,
        status = candidate$status %||% source_status
      )
    }
    candidate$edition_id <- candidate$edition_id %||% edition_id
    candidate$teams <- candidate$teams %||% team_registry
    return(candidate)
  }
  manifest <- source_bundle_manifest
  if (!is.data.frame(manifest) || !nrow(manifest)) {
    manifest <- data.frame(stringsAsFactors = FALSE, check.names = FALSE)
  }
  bundle_id <- phase14_state_bundle_scalar_text(edition_row, "source_bundle_id", "")
  if (!nzchar(bundle_id) && "bundle_id" %in% names(manifest)) bundle_id <- unique(as.character(manifest$bundle_id))[[1L]]
  ruleset_version <- phase14_state_bundle_scalar_text(edition_row, "ruleset_version", "uefa-euro-2028-qualifying-v1")
  raw_hash <- if ("raw_sha256" %in% names(manifest)) as.character(manifest$raw_sha256[[1L]]) else ""
  retrieved_at <- if ("retrieved_at_utc" %in% names(manifest)) as.character(manifest$retrieved_at_utc[[1L]]) else ""
  status <- source_status
  if (is.null(status)) {
    status <- data.frame(
      edition_id = as.character(edition_id),
      competition_status = phase14_state_bundle_scalar_text(edition_row, "lifecycle_state", "scheduled"),
      stringsAsFactors = FALSE,
      check.names = FALSE
    )
  }
  list(
    edition_id = as.character(edition_id),
    source_bundle_id = bundle_id,
    ruleset_version = ruleset_version,
    source_bundle = list(
      bundle_id = bundle_id,
      source_bundle_id = bundle_id,
      edition_id = as.character(edition_id),
      bundle_status = "accepted",
      ruleset_version = ruleset_version,
      artifacts = manifest
    ),
    resources = list(
      teams = team_registry,
      groups = groups,
      fixtures = fixtures,
      standings = standings,
      results = results,
      status = status
    ),
    raw_snapshot = list(
      edition_id = as.character(edition_id),
      source_bundle_id = bundle_id,
      raw_sha256 = raw_hash,
      retrieved_at_utc = retrieved_at
    ),
    manifest = manifest
  )
}

phase14_state_bundle_euro_activation_gate <- function(
    edition_id,
    edition_row,
    fixtures,
    groups,
    standings,
    results,
    source_status = NULL,
    source_bundle_manifest = NULL,
    team_registry = NULL,
    activation = NULL) {
  if (!phase14_state_bundle_is_euro_edition(edition_id)) {
    return(list(valid = TRUE, activation_status = "not_applicable", phase16_reason = "none", candidate = activation))
  }
  candidate <- phase14_state_bundle_euro_activation_candidate(
    edition_id = edition_id,
    edition_row = edition_row,
    fixtures = fixtures,
    groups = groups,
    standings = standings,
    results = results,
    source_status = source_status,
    source_bundle_manifest = source_bundle_manifest,
    team_registry = team_registry,
    activation = activation
  )
  registry_lifecycle <- tolower(phase14_state_bundle_scalar_text(edition_row, "lifecycle_state", "scheduled"))
  if (identical(registry_lifecycle, "pre_draw") && is.null(activation) &&
      (is.null(source_bundle_manifest) || !is.data.frame(source_bundle_manifest) || !nrow(source_bundle_manifest))) {
    return(list(
      valid = TRUE,
      activation_status = "pre_draw",
      phase16_reason = "pre_draw",
      phase16_reason_original = "pre_draw",
      candidate = candidate,
      validation = list(
        valid = TRUE,
        activation_status = "pre_draw",
        lifecycle_state = "pre_draw",
        reason = "pre_draw"
      )
    ))
  }
  if (!exists("validate_euro_activation", mode = "function", inherits = TRUE)) {
    rules_path <- file.path(phase14_state_bundle_project_root(), "R/competition/uefa_euro_rules.R")
    if (file.exists(rules_path)) sys.source(rules_path, envir = environment())
  }
  if (!exists("validate_euro_activation", mode = "function", inherits = TRUE)) {
    reason <- phase14_state_bundle_phase16_reason("EURO activation validator is not loaded")
    return(list(valid = FALSE, activation_status = "unavailable", phase16_reason = reason$mapped, phase16_reason_original = reason$original, candidate = candidate))
  }
  validation <- tryCatch(
    validate_euro_activation(candidate),
    error = function(error) list(valid = FALSE, activation_status = "unavailable", failure_reason = conditionMessage(error), reason = conditionMessage(error))
  )
  if (isTRUE(validation$valid)) {
    activation_status <- tolower(phase14_state_bundle_text(validation$activation_status, "active"))
    mapped <- if (identical(activation_status, "pre_draw")) "pre_draw" else "none"
    return(list(
      valid = TRUE,
      activation_status = activation_status,
      phase16_reason = mapped,
      phase16_reason_original = phase14_state_bundle_text(validation$reason, mapped),
      candidate = candidate,
      validation = validation
    ))
  }
  reason <- phase14_state_bundle_phase16_reason(validation)
  list(
    valid = FALSE,
    activation_status = phase14_state_bundle_text(validation$activation_status, "unavailable"),
    phase16_reason = reason$mapped,
    phase16_reason_original = reason$original,
    candidate = candidate,
    validation = validation
  )
}

phase14_state_bundle_expected_completed_suppression <- function(status, fixtures, results, edition_id, source_manifest = NULL) {
  expected <- rep(FALSE, nrow(status))
  if (!(identical(as.character(edition_id), "uefa_nations_league_2026_27") ||
        phase14_state_bundle_is_euro_edition(edition_id)) || !is.data.frame(results) || !nrow(results) ||
      !is.data.frame(source_manifest) || !"retrieved_at_utc" %in% names(source_manifest)) return(expected)
  fields <- c("fixture_id", "match_status", "counts_for_standings", "final_home_goals", "final_away_goals", "evidence_completed_at_utc")
  if (!all(fields %in% names(results))) return(expected)
  cutoff <- max(as.POSIXct(source_manifest$retrieved_at_utc, format = "%Y-%m-%dT%H:%M:%OSZ", tz = "UTC"))
  for (i in seq_len(nrow(status))) {
    if (!identical(as.character(status$forecast_status[[i]]), "suppressed") ||
        !identical(as.character(status$suppression_reason[[i]]), "status_ineligible")) next
    fixture <- fixtures[as.character(fixtures$fixture_id) == as.character(status$fixture_id[[i]]), , drop = FALSE]
    result <- results[as.character(results$fixture_id) == as.character(status$fixture_id[[i]]), , drop = FALSE]
    if (nrow(fixture) != 1L || nrow(result) != 1L) next
    token <- tolower(phase14_forecast_status_token(fixture, 1L))
    if (!token %in% c("finished", "completed", "complete", "full_time", "awarded")) next
    goals <- suppressWarnings(as.numeric(c(result$final_home_goals[[1L]], result$final_away_goals[[1L]])))
    evidence <- as.POSIXct(as.character(result$evidence_completed_at_utc[[1L]]), format = "%Y-%m-%dT%H:%M:%OSZ", tz = "UTC")
    expected[[i]] <- identical(as.character(result$match_status[[1L]]), "completed") &&
      isTRUE(phase14_forecast_logical(result$counts_for_standings[[1L]])) &&
      all(is.finite(goals) & goals >= 0 & goals == floor(goals)) && !is.na(evidence) && !is.na(cutoff) && evidence <= cutoff
  }
  expected
}

phase14_state_bundle_candidate_production <- function(
    edition_id,
    edition_row,
    canonical_matches,
    team_registry,
    resolved_release,
    selector_path,
    trusted_release_root,
    elo_ratings,
    national_team_xg_registry,
    national_team_xg_history,
    model_manifest,
    model_manifest_path,
    results,
    groups,
    standings,
    competition_form,
    all_senior_form,
    historical_matches,
    shared_input_audit,
    generated_at_utc = NULL,
    edition_count = 1L,
    source_bundle_manifest = NULL,
    source_status = NULL,
    euro_activation = NULL) {
  lifecycle <- phase14_state_bundle_scalar_text(edition_row, "lifecycle_state", "scheduled")
  rows <- phase14_state_bundle_match_rows(canonical_matches, edition_id, 1L)
  euro_gate <- phase14_state_bundle_euro_activation_gate(
    edition_id = edition_id,
    edition_row = edition_row,
    fixtures = rows,
    groups = phase14_state_bundle_edition_rows(groups, edition_id, "groups", allow_foreign = as.integer(edition_count) > 1L),
    standings = phase14_state_bundle_edition_rows(standings, edition_id, "standings", allow_foreign = as.integer(edition_count) > 1L),
    results = if (is.null(results)) NULL else phase14_state_bundle_edition_rows(results, edition_id, "results", allow_foreign = as.integer(edition_count) > 1L),
    source_status = phase14_state_bundle_edition_input(source_status, edition_id),
    source_bundle_manifest = phase14_state_bundle_edition_input(source_bundle_manifest, edition_id),
    team_registry = team_registry,
    activation = phase14_state_bundle_edition_input(euro_activation, edition_id)
  )
  if (phase14_state_bundle_is_euro_edition(edition_id) && !isTRUE(euro_gate$valid)) {
    candidate <- phase14_state_bundle_local_failure(
      edition_id,
      edition_row,
      euro_gate$phase16_reason,
      euro_gate$phase16_reason_original,
      shared_input_audit,
      resolved_release,
      canonical_matches = rows,
      team_registry = team_registry,
      generated_at_utc = generated_at_utc
    )
    candidate$source_bundle_manifest <- phase14_state_bundle_edition_input(source_bundle_manifest, edition_id)
    candidate$phase16_reason <- euro_gate$phase16_reason
    candidate$phase16_reason_original <- euro_gate$phase16_reason_original
    candidate$euro_activation_validation <- euro_gate$validation
    candidate$euro_activation_candidate <- euro_gate$candidate
    return(candidate)
  }
  if (phase14_state_bundle_is_euro_edition(edition_id) && identical(euro_gate$activation_status, "pre_draw")) lifecycle <- "pre_draw"
  if (identical(lifecycle, "pre_draw")) {
    forecast <- phase14_forecast_empty_result("pre_draw")
    forecast$forecast_top10 <- phase14_state_bundle_named_empty()
    forecast$local_score_distributions <- forecast$score_distributions
    forecast_status_table <- phase14_state_bundle_pre_draw_status(
      edition_id,
      edition_row,
      resolved_release,
      shared_input_audit,
      generated_at_utc
    )
    forecast$fixture_status <- forecast_status_table
    candidate <- list(
      edition_id = as.character(edition_id),
      candidate_status = "valid",
      failure_reason = NA_character_,
      failure_scope = NA_character_,
      lifecycle_state = lifecycle,
      edition_registry = edition_row,
      fixtures = phase14_state_bundle_empty(),
      results = phase14_state_bundle_empty(),
      groups = phase14_state_bundle_empty(),
      standings = phase14_state_bundle_empty(),
      competition_form = phase14_state_bundle_empty(),
      all_senior_form = phase14_state_bundle_empty(),
      model_form = phase14_state_bundle_named_empty(),
      forecast = forecast,
      forecast_status = "pre_draw",
      forecast_status_table = forecast_status_table,
      shared_input_audit = shared_input_audit,
      resolved_release = resolved_release,
      state_status = "pre_draw",
      historical_matches = historical_matches
    )
    if (phase14_state_bundle_is_euro_edition(edition_id)) {
      candidate$phase16_reason <- euro_gate$phase16_reason
      candidate$phase16_reason_original <- euro_gate$phase16_reason_original
      candidate$euro_activation_validation <- euro_gate$validation
      candidate$euro_activation_candidate <- euro_gate$candidate
    }
    return(candidate)
  }

  # The shared preflight authenticates the national fit once. Only an
  # activated EURO edition can bind the separately approved scoring range.
  if (phase14_state_bundle_is_euro_edition(edition_id)) {
    resolved_release <- euro_bind_score_release(resolved_release, trusted_release_root)
  }
  fixture_rows <- phase14_state_bundle_edition_rows(rows, edition_id, "fixtures")
  result_rows <- if (!is.null(results)) {
    phase14_state_bundle_edition_rows(
      results,
      edition_id,
      "results",
      allow_foreign = as.integer(edition_count) > 1L
    )
  } else {
    phase14_state_bundle_status_rows(fixture_rows)
  }
  group_rows <- phase14_state_bundle_edition_rows(
    groups,
    edition_id,
    "groups",
    allow_foreign = as.integer(edition_count) > 1L
  )
  standing_rows <- phase14_state_bundle_edition_rows(
    standings,
    edition_id,
    "standings",
    allow_foreign = as.integer(edition_count) > 1L
  )
  competition_form_rows <- phase14_state_bundle_edition_rows(
    competition_form,
    edition_id,
    "competition_form",
    allow_foreign = as.integer(edition_count) > 1L
  )
  all_senior_form_rows <- phase14_state_bundle_edition_rows(
    all_senior_form,
    edition_id,
    "all_senior_form",
    allow_foreign = as.integer(edition_count) > 1L
  )
  forecast <- phase14_build_fixture_forecasts(
    canonical_matches = fixture_rows,
    team_registry = team_registry,
    resolved_release = resolved_release,
    selector_path = selector_path,
    trusted_release_root = trusted_release_root,
    elo_ratings = elo_ratings,
    national_team_xg_registry = national_team_xg_registry,
    national_team_xg_history = national_team_xg_history,
    model_manifest = model_manifest,
    model_manifest_path = model_manifest_path,
    edition_registry = edition_row,
    edition_lifecycle_state = lifecycle,
    generated_at_utc = generated_at_utc
  )
  forecast$forecast_top10 <- forecast$forecast_top10 %||% phase14_state_bundle_named_empty()
  forecast$local_score_distributions <- forecast$local_score_distributions %||% forecast$score_distributions
  forecast_status <- forecast$fixture_status
  valid <- is.null(shared_input_audit$failure_reason) || is.na(shared_input_audit$failure_reason)
  expected_completed <- phase14_state_bundle_expected_completed_suppression(forecast_status, fixture_rows, result_rows, edition_id, source_bundle_manifest)
  blocked <- as.character(forecast_status$forecast_status) != "available" & !expected_completed
  if (any(blocked)) valid <- FALSE
  failure_reason <- if (valid) NA_character_ else {
    if (!is.null(shared_input_audit$failure_reason) && !is.na(shared_input_audit$failure_reason)) {
      as.character(shared_input_audit$failure_reason)
    } else {
      reasons <- as.character(forecast_status$suppression_reason[blocked])
      reasons <- unique(reasons[!is.na(reasons) & nzchar(reasons) & !reasons %in% c("none", "available")])
      if (length(reasons)) reasons[[1L]] else "edition_local_build_failed"
    }
  }
  candidate <- list(
    edition_id = as.character(edition_id),
    candidate_status = if (valid) "valid" else "invalid",
    failure_reason = failure_reason,
    failure_scope = if (valid) NA_character_ else "edition_local",
    lifecycle_state = lifecycle,
    edition_registry = edition_row,
    fixtures = fixture_rows,
    results = result_rows,
    groups = group_rows,
    standings = standing_rows,
    competition_form = competition_form_rows,
    all_senior_form = all_senior_form_rows,
    model_form = phase14_state_bundle_model_form(forecast),
    forecast = forecast,
    forecast_status = forecast_status,
    forecast_status_table = forecast_status,
    shared_input_audit = shared_input_audit,
    resolved_release = resolved_release,
    state_status = if (valid) "scheduled" else "suppressed",
    historical_matches = historical_matches
  )
  if (phase14_state_bundle_is_euro_edition(edition_id)) {
    candidate$phase16_reason <- euro_gate$phase16_reason
    candidate$phase16_reason_original <- euro_gate$phase16_reason_original
    candidate$euro_activation_validation <- euro_gate$validation
    candidate$euro_activation_candidate <- euro_gate$candidate
  }
  candidate
}

phase14_state_bundle_local_failure <- function(
    edition_id,
    edition_row,
    reason,
    message,
    shared_input_audit,
    resolved_release,
    canonical_matches = NULL,
    team_registry = NULL,
    generated_at_utc = NULL) {
  candidate <- phase14_state_bundle_empty_candidate(
    edition_id,
    lifecycle_state = phase14_state_bundle_scalar_text(edition_row, "lifecycle_state", "scheduled"),
    reason = reason,
    shared_input_audit = shared_input_audit,
    resolved_release = resolved_release,
    edition_row = edition_row,
    canonical_matches = canonical_matches,
    team_registry = team_registry,
    generated_at_utc = generated_at_utc
  )
  candidate$failure_scope <- "edition_local"
  candidate$local_failure_message <- as.character(message)
  candidate$forecast_status_table <- candidate$forecast$fixture_status
  candidate$model_form <- phase14_state_bundle_named_empty()
  candidate$forecast$forecast_top10 <- phase14_state_bundle_named_empty()
  candidate$forecast$local_score_distributions <- candidate$forecast$score_distributions
  candidate$state_status <- "invalid"
  candidate
}

phase14_state_bundle_artifact_values <- function(candidate) {
  forecast <- candidate$forecast %||% phase14_forecast_empty_result("invalid")
  status <- candidate$forecast_status_table %||% phase14_state_bundle_status_table(candidate)
  model_form <- candidate$model_form %||% phase14_state_bundle_model_form(forecast)
  top10 <- forecast$forecast_top10 %||% phase14_state_bundle_named_empty()
  grids <- forecast$score_distributions %||% phase14_state_bundle_named_empty()
  list(
    "state/canonical_matches.csv" = candidate$fixtures %||% phase14_state_bundle_named_empty(),
    "state/standings.csv" = candidate$standings %||% phase14_state_bundle_named_empty(),
    "state/competition_form.csv" = candidate$competition_form %||% phase14_state_bundle_named_empty(),
    "state/all_international_form.csv" = candidate$all_senior_form %||% phase14_state_bundle_named_empty(),
    "state/model_form.csv" = model_form,
    "state/forecast_status.csv" = status,
    "state/forecasts.csv" = forecast$forecasts %||% phase14_state_bundle_named_empty(),
    "state/forecast_top10.csv" = top10,
    "audit/standings_reconciliation.csv" = candidate$standings_reconciliation %||% phase14_state_bundle_named_empty(),
    "audit/state_manifest.csv" = phase14_state_bundle_named_empty(),
    "local/score_distributions.rds" = grids
  )
}

phase14_state_bundle_parent_map <- function() {
  list(
    "state/canonical_matches.csv" = character(),
    "state/standings.csv" = "state/canonical_matches.csv",
    "state/competition_form.csv" = "state/canonical_matches.csv",
    "state/all_international_form.csv" = character(),
    "state/model_form.csv" = c("state/canonical_matches.csv", "state/all_international_form.csv"),
    "state/forecast_status.csv" = "state/canonical_matches.csv",
    "state/forecasts.csv" = c("state/forecast_status.csv", "state/model_form.csv"),
    "state/forecast_top10.csv" = c("state/forecasts.csv", "local/score_distributions.rds"),
    "audit/standings_reconciliation.csv" = c("state/canonical_matches.csv", "state/standings.csv"),
    "audit/state_manifest.csv" = character(),
    "local/score_distributions.rds" = c("state/forecast_status.csv", "state/model_form.csv")
  )
}

phase14_state_bundle_source_manifest_digest <- function(candidate) {
  empty <- list(
    source_bundle_id = "",
    source_artifact_ids = "",
    source_artifact_paths = "",
    source_urls = "",
    source_url_lineage = "",
    source_bundle_sha256 = "",
    artifact_manifest_sha256 = "",
    raw_sha256 = ""
  )
  manifest <- candidate$source_bundle_manifest
  if (is.null(manifest)) return(empty)
  if (!is.data.frame(manifest)) {
    stop("Phase 14 accepted source bundle manifest must be a data frame", call. = FALSE)
  }
  types <- c("fixtures", "groups", "results", "standings", "status")
  required <- c(
    "bundle_id", "edition_id", "bundle_status", "acceptance_state", "fallback_status",
    "artifact_count", "required_resource_count", "artifact_type", "source_artifact_id",
    "source_url", "source_url_lineage", "relative_local_raw_path", "raw_sha256",
    "source_bundle_sha256", "artifact_manifest_sha256"
  )
  missing <- setdiff(required, names(manifest))
  if (length(missing) || nrow(manifest) != length(types)) {
    stop("Phase 14 accepted source bundle manifest must contain exactly five complete rows", call. = FALSE)
  }
  manifest <- manifest[match(types, as.character(manifest$artifact_type)), , drop = FALSE]
  if (any(is.na(manifest$artifact_type))) {
    stop("Phase 14 accepted source bundle manifest has an incomplete artifact-type map", call. = FALSE)
  }
  edition_id <- as.character(candidate$edition_id)
  registered_bundle_id <- phase14_state_bundle_scalar_text(candidate$edition_registry, "source_bundle_id", "")
  manifest_bundle_ids <- unique(as.character(manifest$bundle_id))
  manifest_bundle_ids <- manifest_bundle_ids[!is.na(manifest_bundle_ids) & nzchar(manifest_bundle_ids)]
  bundle_id <- if (nzchar(registered_bundle_id)) registered_bundle_id else if (length(manifest_bundle_ids) == 1L) manifest_bundle_ids[[1L]] else ""
  expected_ids <- as.character(manifest$source_artifact_id)
  if (!all(as.character(manifest$edition_id) == edition_id) ||
      !nzchar(bundle_id) || !length(manifest_bundle_ids) || !all(manifest_bundle_ids == bundle_id) ||
      !all(as.character(manifest$bundle_status) == "accepted") ||
      !all(as.character(manifest$acceptance_state) == "accepted") ||
      !all(as.character(manifest$fallback_status) == "official") ||
      !all(as.integer(manifest$artifact_count) == 5L) ||
      !all(as.integer(manifest$required_resource_count) == 5L) ||
      !identical(as.character(manifest$source_artifact_id), expected_ids)) {
    stop("Phase 14 accepted source bundle manifest failed official lineage validation", call. = FALSE)
  }
  project_root <- phase14_state_bundle_project_root()
  accepted_paths <- file.path("data/competition/accepted", edition_id, paste0(types, ".csv"))
  raw_paths <- as.character(manifest$relative_local_raw_path)
  raw_paths <- ifelse(grepl("^/", raw_paths), raw_paths, file.path(project_root, raw_paths))
  if (!all(file.exists(file.path(project_root, accepted_paths))) || !all(file.exists(raw_paths)) ||
      any(!nzchar(as.character(manifest$source_url))) ||
      any(!nzchar(as.character(manifest$source_url_lineage))) ||
      any(!grepl("^[0-9a-fA-F]{64}$", as.character(manifest$raw_sha256))) ||
      any(!grepl("^[0-9a-fA-F]{64}$", as.character(manifest$source_bundle_sha256))) ||
      any(!grepl("^[0-9a-fA-F]{64}$", as.character(manifest$artifact_manifest_sha256)))) {
    stop("Phase 14 accepted source bundle manifest has missing paths, URLs, or hashes", call. = FALSE)
  }
  for (index in seq_along(types)) {
    accepted <- utils::read.csv(
      file.path(project_root, accepted_paths[[index]]),
      stringsAsFactors = FALSE,
      check.names = FALSE,
      na.strings = ""
    )
    edition_column <- if ("edition_id" %in% names(accepted)) "edition_id" else "source_edition_id"
    if (!edition_column %in% names(accepted) ||
        any(as.character(accepted[[edition_column]]) != edition_id) ||
        !"source_artifact_id" %in% names(accepted) ||
        any(as.character(accepted$source_artifact_id) != expected_ids[[index]])) {
      stop("Phase 14 accepted source artifact failed edition or artifact identity validation: ", types[[index]], call. = FALSE)
    }
    if ("bundle_id" %in% names(accepted) && any(as.character(accepted$bundle_id) != bundle_id)) {
      stop("Phase 14 accepted source artifact has the wrong bundle_id: ", types[[index]], call. = FALSE)
    }
    if ("source_bundle_id" %in% names(accepted) && any(as.character(accepted$source_bundle_id) != bundle_id)) {
      stop("Phase 14 accepted source artifact has the wrong source_bundle_id: ", types[[index]], call. = FALSE)
    }
    if (identical(types[[index]], "results") &&
        (!"fixture_source_artifact_id" %in% names(accepted) ||
         any(as.character(accepted$fixture_source_artifact_id) != expected_ids[[1L]]))) {
      stop("Phase 14 accepted results are not bound to the fixtures artifact", call. = FALSE)
    }
  }
  unique_bundle_hash <- unique(as.character(manifest$source_bundle_sha256))
  unique_manifest_hash <- unique(as.character(manifest$artifact_manifest_sha256))
  list(
    source_bundle_id = bundle_id,
    source_artifact_ids = paste(expected_ids, collapse = "|"),
    source_artifact_paths = paste(accepted_paths, collapse = "|"),
    source_urls = paste(as.character(manifest$source_url), collapse = "|"),
    source_url_lineage = paste(as.character(manifest$source_url_lineage), collapse = "|"),
    source_bundle_sha256 = paste(unique_bundle_hash, collapse = "|"),
    artifact_manifest_sha256 = paste(unique_manifest_hash, collapse = "|"),
    raw_sha256 = paste(as.character(manifest$raw_sha256), collapse = "|")
  )
}

phase14_state_bundle_manifest_rows <- function(
    candidate,
    artifacts,
    generated_at_utc = NULL) {
  release <- candidate$resolved_release %||% list()
  audit <- candidate$shared_input_audit %||% phase14_state_bundle_empty_audit()
  active <- phase14_state_bundle_predictor_text(audit$active_predictors %||% candidate$forecast$active_predictors)
  dropped <- phase14_state_bundle_predictor_text(audit$dropped_predictors_with_reason %||% candidate$forecast$dropped_predictors_with_reason)
  model_cutoff <- phase14_state_bundle_text(release$model_data_cutoff, "")
  status <- candidate$forecast_status_table %||% phase14_state_bundle_status_table(candidate)
  cutoff_values <- if (is.data.frame(status) && "feature_cutoff_utc" %in% names(status)) as.character(status$feature_cutoff_utc) else character()
  cutoff_values <- cutoff_values[!is.na(cutoff_values) & nzchar(cutoff_values)]
  if (!length(cutoff_values) && is.data.frame(candidate$fixtures) && "feature_cutoff_utc" %in% names(candidate$fixtures)) {
    cutoff_values <- as.character(candidate$fixtures$feature_cutoff_utc)
    cutoff_values <- cutoff_values[!is.na(cutoff_values) & nzchar(cutoff_values)]
  }
  feature_cutoff <- paste(unique(cutoff_values), collapse = "|")
  release_id <- phase14_state_bundle_release_field(release, "release_identity.release_id")
  release_manifest_hash <- phase14_state_bundle_release_field(release, "release_identity.manifest_sha256")
  selector_hash <- phase14_state_bundle_release_field(release, "release_identity.selector_self_sha256")
  model_id <- phase14_state_bundle_release_field(release, "model_identity.model_id")
  model_hash <- phase14_state_bundle_release_field(release, "model_identity.sha256")
  calibrator_id <- phase14_state_bundle_release_field(release, "calibrator_identity.calibrator_id")
  calibrator_hash <- phase14_state_bundle_release_field(release, "calibrator_identity.sha256")
  provenance <- phase14_state_bundle_source_manifest_digest(candidate)
  parents <- phase14_state_bundle_parent_map()
  paths <- phase14_state_bundle_expected_inventory()
  rows <- lapply(paths, function(path) {
    value <- artifacts[[path]]
    parent_paths <- parents[[path]] %||% character()
    parent_hashes <- if (length(parent_paths)) {
      vapply(parent_paths, function(parent) phase14_state_bundle_hash_value(artifacts[[parent]]), character(1))
    } else character()
    data.frame(
      edition_id = as.character(candidate$edition_id),
      artifact_path = path,
      artifact_type = if (identical(path, "local/score_distributions.rds")) "rds" else "csv",
      row_count = phase14_state_bundle_value_rows(value),
      content_sha256 = if (identical(path, "audit/state_manifest.csv")) "" else phase14_state_bundle_hash_value(value),
      # The binary score-grid artifact is authenticated by its content hash;
      # row-wise hashes would serialize hundreds of thousands of cells again.
      row_sha256 = if (identical(path, "audit/state_manifest.csv") ||
                       identical(path, "local/score_distributions.rds")) "" else paste(phase14_state_bundle_row_hashes(value), collapse = "|"),
      parent_paths = paste(parent_paths, collapse = "|"),
      parent_sha256 = paste(parent_hashes, collapse = "|"),
      model_release_id = release_id,
      release_manifest_sha256 = release_manifest_hash,
      release_selector_sha256 = selector_hash,
      model_id = model_id,
      model_sha256 = model_hash,
      calibrator_id = calibrator_id,
      calibrator_sha256 = calibrator_hash,
      model_data_cutoff = model_cutoff,
      feature_cutoff_utc = feature_cutoff,
      active_predictors = active,
      dropped_predictors_with_reason = dropped,
      national_team_xg_status = phase14_state_bundle_text(audit$xg_evidence_status, "not_evaluated"),
      national_team_xg_source_id = phase14_state_bundle_text(candidate$forecast$features$national_team_xg_source_id, "national_team_xg_sources.csv"),
      national_team_xg_sample_count = as.integer(candidate$forecast$features$national_team_xg_sample_count %||% 0L),
      national_team_xg_feature_cutoff_utc = phase14_state_bundle_text(candidate$forecast$features$national_team_xg_feature_cutoff_utc, ""),
      national_team_xg_availability_reason = phase14_state_bundle_text(candidate$forecast$features$national_team_xg_availability_reason, phase14_state_bundle_text(audit$xg_evidence_reason, "not_evaluated")),
      source_bundle_id = provenance$source_bundle_id,
      source_artifact_ids = provenance$source_artifact_ids,
      source_artifact_paths = provenance$source_artifact_paths,
      source_urls = provenance$source_urls,
      source_url_lineage = provenance$source_url_lineage,
      source_bundle_sha256 = provenance$source_bundle_sha256,
      artifact_manifest_sha256 = provenance$artifact_manifest_sha256,
      raw_sha256 = provenance$raw_sha256,
      failure_scope = phase14_state_bundle_text(candidate$failure_scope, ""),
      failure_reason = phase14_state_bundle_text(candidate$failure_reason, ""),
      warnings = if (identical(audit$xg_evidence_status, "inactive_optional_unavailable")) "national_team_xg_unavailable_inactive" else if (is.na(candidate$failure_reason)) "none" else as.character(candidate$failure_reason),
      validation_status = if (identical(candidate$candidate_status, "valid")) "valid" else "invalid",
      generated_at_utc = phase14_state_bundle_text(generated_at_utc, phase14_forecast_text(candidate$forecast$generated_at_utc, "")),
      manifest_sha256 = "",
      stringsAsFactors = FALSE,
      check.names = FALSE
    )
  })
  output <- do.call(rbind, rows)
  output$row_count <- as.integer(output$row_count)
  output$national_team_xg_sample_count <- as.integer(output$national_team_xg_sample_count)
  if (phase14_state_bundle_is_euro_edition(candidate$edition_id) && is.list(candidate$euro_forecast_inputs$hashes)) {
    for (field in names(candidate$euro_forecast_inputs$hashes)) output[[field]] <- candidate$euro_forecast_inputs$hashes[[field]]
  }
  if (is.list(candidate$nl_forecast_inputs$hashes)) {
    for (field in names(candidate$nl_forecast_inputs$hashes)) output[[field]] <- candidate$nl_forecast_inputs$hashes[[field]]
  }
  output
}

phase14_state_bundle_attach_manifest <- function(candidate, generated_at_utc = NULL) {
  artifacts <- phase14_state_bundle_artifact_values(candidate)
  base <- phase14_state_bundle_manifest_rows(candidate, artifacts, generated_at_utc)
  manifest_hash <- phase14_state_bundle_hash_value(base)
  base$manifest_sha256 <- manifest_hash
  self_index <- which(base$artifact_path == "audit/state_manifest.csv")
  base$row_count[[self_index]] <- nrow(base)
  base$content_sha256[[self_index]] <- manifest_hash
  base$row_sha256 <- vapply(seq_len(nrow(base)), function(index) {
    row <- base[index, , drop = FALSE]
    row$row_sha256 <- ""
    phase14_state_bundle_hash_value(row)
  }, character(1))
  artifacts[["audit/state_manifest.csv"]] <- base
  candidate$state_artifacts <- artifacts
  candidate$state_manifest <- base
  candidate$manifest <- base
  candidate$state_manifest_sha256 <- manifest_hash
  candidate$state_status <- candidate$state_status %||% candidate$candidate_status
  candidate
}

phase14_state_bundle_ids_from_status <- function(status) {
  if (!is.data.frame(status) || !nrow(status)) return(character())
  ids <- if ("fixture_id" %in% names(status)) status$fixture_id else character()
  ids <- as.character(ids)
  ids[!is.na(ids) & nzchar(ids)]
}

phase14_state_bundle_fixture_ids <- function(rows, name = "fixture input") {
  if (!is.data.frame(rows) || !nrow(rows)) return(character())
  column <- c("fixture_id", "match_id")
  column <- column[column %in% names(rows)]
  if (!length(column)) stop("Phase 14 ", name, " requires fixture_id or match_id", call. = FALSE)
  ids <- as.character(rows[[column[[1L]]]])
  if (any(is.na(ids) | !nzchar(ids)) || anyDuplicated(ids)) {
    stop("Phase 14 ", name, " contains missing or duplicate fixture identity", call. = FALSE)
  }
  ids
}

phase14_state_bundle_nonempty_values <- function(value) {
  if (is.null(value)) return(character())
  values <- as.character(value)
  values[!is.na(values) & nzchar(trimws(values))]
}

phase14_state_bundle_validate_cutoff_lineage <- function(candidate, manifest, artifacts) {
  valid_manifest <- is.data.frame(manifest) && nrow(manifest) &&
    "validation_status" %in% names(manifest) &&
    any(as.character(manifest$validation_status) == "valid")
  if (!valid_manifest) return(invisible(TRUE))
  expected <- unique(phase14_state_bundle_nonempty_values(manifest$model_data_cutoff))
  if (length(expected) != 1L) stop("Phase 14 valid state manifest must carry one model_data_cutoff", call. = FALSE)
  status <- artifacts[["state/forecast_status.csv"]]
  forecasts <- artifacts[["state/forecasts.csv"]]
  top10 <- artifacts[["state/forecast_top10.csv"]]
  for (value in list(status, forecasts, top10)) {
    if (is.data.frame(value) && nrow(value)) {
      if (!"model_data_cutoff" %in% names(value)) {
        stop("Phase 14 state cutoff lineage is missing model_data_cutoff", call. = FALSE)
      }
      values <- as.character(value$model_data_cutoff)
      if (any(is.na(values) | !nzchar(trimws(values)))) {
        stop("Phase 14 state cutoff lineage has an empty row", call. = FALSE)
      }
      observed <- unique(phase14_state_bundle_nonempty_values(values))
      if (length(observed) && !setequal(observed, expected)) {
        stop("Phase 14 state cutoff lineage disagrees with the resolver", call. = FALSE)
      }
    }
  }
  if (is.data.frame(status) && nrow(status) && "feature_cutoff_utc" %in% names(status)) {
    available <- status[as.character(status$forecast_status) == "available", , drop = FALSE]
    if (nrow(available)) {
      if (!is.data.frame(forecasts) || !nrow(forecasts) ||
          !all(as.character(available$fixture_id) %in% as.character(forecasts$fixture_id))) {
        stop("Phase 14 available forecast cutoff coverage is incomplete", call. = FALSE)
      }
      for (fixture_id in as.character(available$fixture_id)) {
        status_cutoff <- as.character(available$feature_cutoff_utc[available$fixture_id == fixture_id])
        forecast_cutoff <- as.character(forecasts$feature_cutoff_utc[forecasts$fixture_id == fixture_id])
        status_cutoff <- unique(phase14_state_bundle_nonempty_values(status_cutoff))
        forecast_cutoff <- unique(phase14_state_bundle_nonempty_values(forecast_cutoff))
        if (length(status_cutoff) != 1L || length(forecast_cutoff) != 1L ||
            !identical(status_cutoff, forecast_cutoff)) {
          stop("Phase 14 per-fixture feature cutoff lineage is incomplete: ", fixture_id, call. = FALSE)
        }
      }
    }
  }
  invisible(TRUE)
}

phase14_state_bundle_validate_source_coverage <- function(candidate) {
  if (is.null(candidate$input_fixture_ids)) return(invisible(TRUE))
  source_ids <- as.character(candidate$input_fixture_ids)
  source_ids <- source_ids[!is.na(source_ids) & nzchar(source_ids)]
  fixture_ids <- phase14_state_bundle_fixture_ids(candidate$fixtures, "candidate fixtures")
  status_ids <- phase14_state_bundle_ids_from_status(
    candidate$state_artifacts[["state/forecast_status.csv"]]
  )
  if (!setequal(source_ids, fixture_ids) || !setequal(source_ids, status_ids)) {
    stop("Phase 14 state source fixture coverage was silently dropped", call. = FALSE)
  }
  invisible(TRUE)
}

phase14_state_bundle_validate_in_memory_candidate <- function(candidate) {
  if (!is.list(candidate) || is.null(candidate$edition_id)) stop("Phase 14 state validator requires one candidate", call. = FALSE)
  if (phase14_state_bundle_is_euro_edition(candidate$edition_id) && identical(as.character(candidate$candidate_status), "valid")) {
    activation_validation <- candidate$euro_activation_validation
    if (!is.list(activation_validation) || !isTRUE(activation_validation$valid)) {
      stop("Phase 14 active EURO candidate is missing a valid activation gate", call. = FALSE)
    }
    activation_status <- tolower(phase14_state_bundle_text(activation_validation$activation_status, ""))
    lifecycle_state <- tolower(phase14_state_bundle_text(candidate$lifecycle_state, "scheduled"))
    if (identical(lifecycle_state, "pre_draw") && !identical(activation_status, "pre_draw")) {
      stop("Phase 14 EURO pre_draw candidate has a mismatched activation gate", call. = FALSE)
    }
    if (!identical(lifecycle_state, "pre_draw") && !identical(activation_status, "active")) {
      stop("Phase 14 active EURO candidate requires active activation", call. = FALSE)
    }
  }
  manifest <- candidate$state_manifest
  expected <- phase14_state_bundle_expected_inventory()
  if (!is.data.frame(manifest) || !identical(as.character(manifest$artifact_path), expected)) {
    stop("Phase 14 state candidate manifest does not enumerate the exact eleven-artifact inventory", call. = FALSE)
  }
  artifacts <- candidate$state_artifacts %||% phase14_state_bundle_artifact_values(candidate)
  if (!identical(names(artifacts), expected)) stop("Phase 14 state candidate artifact inventory is incomplete", call. = FALSE)
  for (index in seq_along(expected)) {
    path <- expected[[index]]
    value <- artifacts[[path]]
    if (!identical(as.integer(manifest$row_count[[index]]), phase14_state_bundle_value_rows(value))) {
      stop("Phase 14 state artifact row count mismatch: ", path, call. = FALSE)
    }
    if (!identical(as.character(manifest$content_sha256[[index]]), as.character(
      if (identical(path, "audit/state_manifest.csv")) manifest$manifest_sha256[[index]] else phase14_state_bundle_hash_value(value)
    ))) {
      stop("Phase 14 state artifact hash mismatch: ", path, call. = FALSE)
    }
    parents <- phase14_state_bundle_text(manifest$parent_paths[[index]], "")
    parent_hashes <- phase14_state_bundle_text(manifest$parent_sha256[[index]], "")
    if (nzchar(parents)) {
      parent_paths <- strsplit(parents, "|", fixed = TRUE)[[1L]]
      expected_hashes <- vapply(parent_paths, function(parent) {
        parent_index <- match(parent, manifest$artifact_path)
        if (is.na(parent_index)) stop("Phase 14 state parent is outside the artifact inventory: ", parent, call. = FALSE)
        phase14_state_bundle_hash_value(artifacts[[parent]])
      }, character(1))
      if (!identical(paste(expected_hashes, collapse = "|"), parent_hashes)) {
        stop("Phase 14 state parent hash mismatch: ", manifest$artifact_path[[index]], call. = FALSE)
      }
    }
  }

  status <- artifacts[["state/forecast_status.csv"]]
  fixtures <- artifacts[["state/canonical_matches.csv"]]
  forecasts <- artifacts[["state/forecasts.csv"]]
  grids <- artifacts[["local/score_distributions.rds"]]
  top10 <- artifacts[["state/forecast_top10.csv"]]
  lifecycle <- as.character(candidate$lifecycle_state %||% "scheduled")
  if (identical(lifecycle, "pre_draw")) {
    if (any(vapply(list(fixtures, forecasts, grids, top10), function(value) is.data.frame(value) && nrow(value), logical(1)) ) ||
        length(phase14_state_bundle_ids_from_status(status))) {
      stop("Phase 14 pre_draw candidate must remain structurally empty", call. = FALSE)
    }
  } else {
    fixture_ids <- if (is.data.frame(fixtures) && nrow(fixtures)) phase14_forecast_batch_fixture_ids(fixtures) else character()
    status_ids <- phase14_state_bundle_ids_from_status(status)
    if (anyDuplicated(status_ids) || !setequal(fixture_ids, status_ids)) {
      stop("Phase 14 state status coverage does not equal canonical fixture coverage", call. = FALSE)
    }
    available_ids <- if (is.data.frame(status) && nrow(status)) as.character(status$fixture_id[status$forecast_status == "available"]) else character()
    forecast_ids <- if (is.data.frame(forecasts) && nrow(forecasts)) as.character(forecasts$fixture_id) else character()
    grid_ids <- if (is.data.frame(grids) && nrow(grids)) sub("__score$", "", unique(as.character(grids$score_distribution_id))) else character()
    top_ids <- if (is.data.frame(top10) && nrow(top10)) unique(as.character(top10$fixture_id)) else character()
    if (anyDuplicated(forecast_ids) || !setequal(available_ids, forecast_ids) ||
        !setequal(available_ids, grid_ids) || !setequal(available_ids, top_ids)) {
      stop("Phase 14 state forecast/status/grid/top10 coverage is not exact", call. = FALSE)
    }
    euro <- phase14_state_bundle_is_euro_edition(candidate$edition_id)
    if (euro && (length(available_ids) || identical(candidate$candidate_status, "valid"))) {
      release <- candidate$resolved_release
      root <- dirname(dirname(release$release_dir))
      euro_assert_score_release(release, euro_score_contract(root))
      euro_check_score_lineage(candidate$state_manifest, release)
      euro_check_score_lineage(status, release, detailed = TRUE)
      if (length(available_ids)) {
        euro_check_score_lineage(forecasts, release, detailed = TRUE)
        euro_check_score_lineage(top10, release)
      }
    }
    if (length(available_ids)) {
      if (!euro && (any(as.integer(forecasts$score_support_max) != 40L) || any(as.integer(forecasts$score_cell_count) != 1681L))) {
        stop("Phase 14 state available forecasts must use fixed G=40 support", call. = FALSE)
      }
      by_id <- split(seq_len(nrow(grids)), as.character(grids$score_distribution_id))
      for (fixture_id in available_ids) {
        grid <- grids[by_id[[paste0(fixture_id, "__score")]], , drop = FALSE]
        if (euro) {
          euro_validate_score_grid(forecasts[match(fixture_id, forecast_ids), , drop = FALSE], grid)
          next
        }
        if (nrow(grid) != 1681L || !identical(sort(unique(as.integer(grid$home_goals))), 0:40) ||
            !identical(sort(unique(as.integer(grid$away_goals))), 0:40)) {
          stop("Phase 14 state local score grid is not the complete G=40 rectangle: ", fixture_id, call. = FALSE)
        }
      }
      if (any(table(as.character(top10$fixture_id)) > 10L)) stop("Phase 14 state compact top10 output exceeds ten rows", call. = FALSE)
    }
  }
  reason_enum <- c(
    "none", "available", "pre_draw", "kickoff_unconfirmed", "identity_unresolved",
    "feature_evidence_unavailable", "release_not_calibrated", "status_ineligible",
    "approved_release_selector_unavailable", "approved_release_manifest_unavailable",
    "approved_release_model_unavailable", "approved_release_calibrator_unavailable",
    "approved_release_unavailable", "cross_edition", "shared_identity_validation_failed",
    "shared_release_validation_failed", "shared_history_validation_failed",
    "active_predictor_evidence_unavailable", "active_national_team_xg_unavailable",
    "edition_local_build_failed", "edition_fixture_validation_failed",
    "edition_status_validation_failed", "unavailable", "revision_blocked",
    "host_place_unresolved", "unresolved_external_eligibility", "unsupported_topology"
  )
  if (is.data.frame(status) && nrow(status) && "suppression_reason" %in% names(status)) {
    reasons <- unique(as.character(status$suppression_reason))
    if (any(!reasons %in% reason_enum)) stop("Phase 14 state status has an unsupported suppression reason", call. = FALSE)
  }
  required_manifest_fields <- c("model_data_cutoff", "feature_cutoff_utc", "active_predictors", "dropped_predictors_with_reason", "validation_status")
  if (any(!required_manifest_fields %in% names(manifest))) stop("Phase 14 state manifest lineage is incomplete", call. = FALSE)
  if (any(as.character(manifest$validation_status) == "valid" & !nzchar(phase14_state_bundle_text(manifest$model_data_cutoff, "")))) {
    stop("Phase 14 state manifest has missing model cutoff", call. = FALSE)
  }
  if (any(as.character(manifest$validation_status) == "valid" & is.na(manifest$model_data_cutoff))) {
    stop("Phase 14 state manifest has missing model cutoff", call. = FALSE)
  }
  phase14_state_bundle_validate_source_coverage(candidate)
  phase14_state_bundle_validate_cutoff_lineage(candidate, manifest, artifacts)
  invisible(TRUE)
}

phase14_validate_competition_state_bundle <- function(
    bundle,
    resolved_release = NULL,
    selector_path = NULL,
    trusted_release_root = file.path(phase14_state_bundle_project_root(), "outputs/releases")) {
  if (is.character(bundle) && length(bundle) == 1L) {
    root <- normalizePath(bundle, winslash = "/", mustWork = TRUE)
    expected <- phase14_state_bundle_expected_inventory()
    present <- file.path(root, expected)
    if (!all(file.exists(present))) stop("Phase 14 durable state bundle is missing an inventory artifact", call. = FALSE)
    relative <- gsub("\\\\", "/", list.files(root, recursive = TRUE, all.files = FALSE, include.dirs = FALSE))
    allowed <- c(expected, phase14_state_bundle_registered_outcomes_inventory())
    manifest_identity <- utils::read.csv(file.path(root, "audit/state_manifest.csv"), nrows = 1L, stringsAsFactors = FALSE)
    if (nrow(manifest_identity) && identical(as.character(manifest_identity$edition_id[[1L]]), "uefa_nations_league_2026_27"))
      allowed <- c(allowed, "forecast_inputs/elo_ratings.csv", "forecast_inputs/elo_provenance.json",
        "official_leg_forecasts/forecasts.json")
    unexpected <- relative[!relative %in% allowed]
    if (length(unexpected)) stop("Phase 14 durable state bundle contains an unexpected inventory artifact", call. = FALSE)
    artifacts <- lapply(expected, function(path) {
      full_path <- file.path(root, path)
      if (identical(path, "local/score_distributions.rds")) {
        readRDS(full_path)
      } else {
        utils::read.csv(full_path, stringsAsFactors = FALSE, check.names = FALSE, na.strings = "")
      }
    })
    names(artifacts) <- expected
    manifest <- artifacts[["audit/state_manifest.csv"]]
    if (!is.data.frame(manifest) || !nrow(manifest)) stop("Phase 14 durable state bundle manifest is empty", call. = FALSE)
    durable_release <- resolved_release
    if (is.null(durable_release)) {
      durable_release <- tryCatch(
        phase14_state_bundle_resolved_release(resolved_release, selector_path, trusted_release_root),
        error = function(error) NULL
      )
    }
    if (any(as.character(manifest$validation_status) == "valid") && !is.null(durable_release)) {
      expected_cutoff <- phase14_state_bundle_text(durable_release$model_data_cutoff, "")
      observed_cutoffs <- unique(phase14_state_bundle_nonempty_values(manifest$model_data_cutoff))
      if (!nzchar(expected_cutoff) || length(observed_cutoffs) != 1L ||
          !identical(observed_cutoffs, expected_cutoff)) {
        stop("Phase 14 durable state model_data_cutoff disagrees with the approved resolver", call. = FALSE)
      }
    }
    status_artifact <- artifacts[["state/forecast_status.csv"]]
    lifecycle <- if (is.data.frame(status_artifact) && nrow(status_artifact) &&
                     "forecast_status" %in% names(status_artifact) &&
                     any(as.character(status_artifact$forecast_status) == "pre_draw")) {
      "pre_draw"
    } else {
      "scheduled"
    }
    candidate <- list(
      edition_id = as.character(manifest$edition_id[[1L]]),
      candidate_status = if (all(as.character(manifest$validation_status) == "valid")) "valid" else "invalid",
      lifecycle_state = lifecycle,
      state_manifest = manifest,
      state_artifacts = artifacts,
      resolved_release = durable_release
    )
    phase14_state_bundle_validate_in_memory_candidate(candidate)
    return(invisible(TRUE))
  }
  if (!is.list(bundle)) stop("Phase 14 state validator requires a candidate or batch", call. = FALSE)
  if (!is.null(bundle$candidates)) {
    if (!is.character(bundle$edition_ids) || !identical(names(bundle$candidates), bundle$edition_ids)) {
      stop("Phase 14 state batch candidate identity is not deterministic", call. = FALSE)
    }
    for (candidate in bundle$candidates) phase14_state_bundle_validate_in_memory_candidate(candidate)
    if (!is.null(bundle$input_fixture_ids)) {
      if (!is.list(bundle$input_fixture_ids) ||
          !identical(names(bundle$input_fixture_ids), bundle$edition_ids)) {
        stop("Phase 14 state batch source fixture inventory is not edition-scoped", call. = FALSE)
      }
      for (edition_id in bundle$edition_ids) {
        expected_ids <- as.character(bundle$input_fixture_ids[[edition_id]])
        observed_ids <- as.character(bundle$candidates[[edition_id]]$input_fixture_ids %||% character())
        if (!setequal(expected_ids, observed_ids)) {
          stop("Phase 14 state batch source fixture inventory was silently changed: ", edition_id, call. = FALSE)
        }
      }
    }
    if (!is.data.frame(bundle$batch_manifest) || nrow(bundle$batch_manifest) != length(bundle$edition_ids)) {
      stop("Phase 14 state batch manifest is incomplete", call. = FALSE)
    }
    if (!is.character(bundle$batch_sha256) || length(bundle$batch_sha256) != 1L ||
        !grepl("^[0-9a-f]{64}$", bundle$batch_sha256)) {
      stop("Phase 14 state batch SHA-256 is missing", call. = FALSE)
    }
    batch_projection <- bundle$batch_manifest
    if (!"batch_sha256" %in% names(batch_projection)) stop("Phase 14 state batch manifest hash column is missing", call. = FALSE)
    batch_projection$batch_sha256 <- ""
    if (!identical(phase14_state_bundle_hash_value(batch_projection), bundle$batch_sha256)) {
      stop("Phase 14 state batch manifest hash mismatch", call. = FALSE)
    }
    return(invisible(TRUE))
  }
  phase14_state_bundle_validate_in_memory_candidate(bundle)
  invisible(TRUE)
}

phase14_build_competition_state_batch <- function(
    edition_id = NULL,
    edition_ids = NULL,
    edition_registry = NULL,
    canonical_matches = NULL,
    team_registry = file.path(phase14_state_bundle_project_root(), "data/competition/registries/team_identity.csv"),
    resolved_release = NULL,
    selector_path = NULL,
    trusted_release_root = file.path(phase14_state_bundle_project_root(), "outputs/releases"),
    elo_ratings = NULL,
    national_team_xg_registry = NULL,
    national_team_xg_history = NULL,
    model_manifest = NULL,
    model_manifest_path = "outputs/benchmarks/rolling_tournaments/phase09-baselines-frozen/manifests/model_manifests.csv",
    source_bundle_manifest = NULL,
    source_status = NULL,
    euro_activation = NULL,
    results = NULL,
    groups = NULL,
    standings = NULL,
    competition_form = NULL,
    all_senior_form = NULL,
    historical_matches = NULL,
    generated_at_utc = NULL,
    ...) {
  registry <- phase14_state_bundle_read_table(
    edition_registry,
    "data/competition/registries/competition_editions.csv",
    "competition edition registry"
  )
  ids <- phase14_state_bundle_normalize_edition_ids(edition_id, edition_ids, registry)
  order_input <- function(value) {
    if (is.data.frame(value)) phase14_state_bundle_order_rows(value) else value
  }
  canonical_matches <- order_input(canonical_matches)
  team_registry <- order_input(team_registry)
  elo_ratings <- order_input(elo_ratings)
  national_team_xg_registry <- order_input(national_team_xg_registry)
  national_team_xg_history <- order_input(national_team_xg_history)
  model_manifest <- order_input(model_manifest)
  if (!is.null(source_bundle_manifest)) {
    source_bundle_manifest <- phase14_state_bundle_read_table(
      source_bundle_manifest,
      file.path("data/competition/accepted", ids[[1L]], "source_bundle_manifest.csv"),
      "accepted source bundle manifest"
    )
  }
  if (!is.null(source_status)) {
    source_status <- phase14_state_bundle_read_table(
      source_status,
      file.path("data/competition/accepted", ids[[1L]], "status.csv"),
      "accepted competition status"
    )
  }
  results <- order_input(results)
  groups <- order_input(groups)
  standings <- order_input(standings)
  competition_form <- order_input(competition_form)
  all_senior_form <- order_input(all_senior_form)
  historical_matches <- order_input(historical_matches)
  if (length(ids) == 1L && is.data.frame(canonical_matches) && "edition_id" %in% names(canonical_matches)) {
    values <- as.character(canonical_matches$edition_id)
    if (any(!is.na(values) & nzchar(values) & values != ids[[1L]])) {
      stop("Phase 14 cross-edition canonical_matches rejected for edition_id=", ids[[1L]], call. = FALSE)
    }
  }
  edition_rows <- lapply(ids, function(id) phase14_state_bundle_edition_row(registry, id))
  names(edition_rows) <- ids
  preflight <- phase14_state_bundle_shared_preflight(
    ids = ids,
    edition_registry = registry,
    canonical_matches = canonical_matches,
    team_registry = team_registry,
    resolved_release = resolved_release,
    selector_path = selector_path,
    trusted_release_root = trusted_release_root,
    elo_ratings = elo_ratings,
    national_team_xg_registry = national_team_xg_registry,
    national_team_xg_history = national_team_xg_history,
    model_manifest = model_manifest,
    model_manifest_path = model_manifest_path,
    historical_matches = historical_matches
  )
  shared_audit <- preflight$audit
  shared_failure <- preflight$failure_reason
  shared_audit$fan_out <- if (!is.null(shared_failure)) as.integer(length(ids)) else 0L
  candidates <- lapply(seq_along(ids), function(index) {
    id <- ids[[index]]
    edition_row <- edition_rows[[index]]
    local_rows <- phase14_state_bundle_match_rows(canonical_matches, id, length(ids))
    local_source_bundle_manifest <- phase14_state_bundle_edition_input(source_bundle_manifest, id)
    local_source_status <- phase14_state_bundle_edition_input(source_status, id)
    local_euro_activation <- phase14_state_bundle_edition_input(euro_activation, id)
    if (!is.null(shared_failure)) {
      candidate <- phase14_state_bundle_empty_candidate(
        id,
        lifecycle_state = phase14_state_bundle_scalar_text(edition_row, "lifecycle_state", "scheduled"),
        reason = shared_failure,
        shared_input_audit = shared_audit,
        resolved_release = preflight$resolved_release,
        edition_row = edition_row,
        canonical_matches = local_rows,
        team_registry = team_registry,
        generated_at_utc = generated_at_utc
      )
      candidate$failure_scope <- "shared"
      candidate$state_status <- "invalid"
      candidate$forecast_status_table <- candidate$forecast$fixture_status
      candidate$model_form <- phase14_state_bundle_named_empty()
      candidate$forecast$forecast_top10 <- phase14_state_bundle_named_empty()
      candidate$forecast$local_score_distributions <- candidate$forecast$score_distributions
      candidate$source_bundle_manifest <- local_source_bundle_manifest
      candidate$source_status <- local_source_status
      candidate$euro_activation_candidate <- local_euro_activation
      candidate <- phase14_state_bundle_attach_manifest(candidate, generated_at_utc)
      candidate$input_fixture_ids <- phase14_state_bundle_fixture_ids(local_rows, "source fixtures")
      return(candidate)
    }
    local_audit <- shared_audit
    local_audit$fan_out <- 0L
    candidate <- tryCatch(
      phase14_state_bundle_candidate_production(
        id, edition_row, local_rows, team_registry, preflight$resolved_release,
        selector_path, trusted_release_root, elo_ratings, national_team_xg_registry,
        national_team_xg_history, model_manifest, model_manifest_path, results,
        groups, standings, competition_form, all_senior_form, historical_matches,
        local_audit, generated_at_utc, edition_count = length(ids),
        source_bundle_manifest = local_source_bundle_manifest,
        source_status = local_source_status,
        euro_activation = local_euro_activation
      ),
      error = function(error) {
        message <- conditionMessage(error)
        reason <- if (grepl("results|status", tolower(message))) {
          "edition_status_validation_failed"
        } else if (grepl("fixture|canonical|kickoff|identity|venue", tolower(message))) {
          "edition_fixture_validation_failed"
        } else {
          "edition_local_build_failed"
        }
        phase14_state_bundle_local_failure(
          id,
          edition_row,
          reason,
          message,
          local_audit,
          preflight$resolved_release,
          canonical_matches = local_rows,
          team_registry = team_registry,
          generated_at_utc = generated_at_utc
        )
      }
    )
    candidate$source_bundle_manifest <- local_source_bundle_manifest
    candidate$source_status <- local_source_status
    candidate <- phase14_state_bundle_attach_manifest(candidate, generated_at_utc)
    candidate$input_fixture_ids <- phase14_state_bundle_fixture_ids(local_rows, "source fixtures")
    candidate
  })
  names(candidates) <- ids
  batch_manifest <- do.call(rbind, lapply(candidates, function(candidate) {
    data.frame(
      edition_id = as.character(candidate$edition_id),
      candidate_status = as.character(candidate$candidate_status),
      lifecycle_state = as.character(candidate$lifecycle_state),
      failure_scope = phase14_state_bundle_text(candidate$failure_scope, ""),
      failure_reason = phase14_state_bundle_text(candidate$failure_reason, ""),
      state_manifest_sha256 = as.character(candidate$state_manifest_sha256),
      canonical_matches_sha256 = phase14_state_bundle_hash_value(candidate$state_artifacts[["state/canonical_matches.csv"]]),
      forecast_status_rows = phase14_state_bundle_value_rows(candidate$state_artifacts[["state/forecast_status.csv"]]),
      forecast_rows = phase14_state_bundle_value_rows(candidate$state_artifacts[["state/forecasts.csv"]]),
      score_grid_rows = phase14_state_bundle_value_rows(candidate$state_artifacts[["local/score_distributions.rds"]]),
      top10_rows = phase14_state_bundle_value_rows(candidate$state_artifacts[["state/forecast_top10.csv"]]),
      model_data_cutoff = phase14_state_bundle_text(preflight$resolved_release$model_data_cutoff, ""),
      active_predictors = phase14_state_bundle_predictor_text(shared_audit$active_predictors),
      dropped_predictors_with_reason = phase14_state_bundle_predictor_text(shared_audit$dropped_predictors_with_reason),
      generated_at_utc = phase14_state_bundle_text(generated_at_utc, phase14_forecast_text(candidate$forecast$generated_at_utc, "")),
      validation_status = if (identical(candidate$candidate_status, "valid")) "valid" else "invalid",
      batch_sha256 = "",
      stringsAsFactors = FALSE,
      check.names = FALSE
    )
  }))
  rownames(batch_manifest) <- NULL
  batch_sha256 <- phase14_state_bundle_hash_value(batch_manifest)
  batch_manifest$batch_sha256 <- batch_sha256
  batch <- list(
    edition_ids = ids,
    candidates = candidates,
    input_fixture_ids = setNames(lapply(ids, function(id) {
      phase14_state_bundle_fixture_ids(
        phase14_state_bundle_match_rows(canonical_matches, id, length(ids)),
        "source fixtures"
      )
    }), ids),
    shared_input_audit = shared_audit,
    resolved_release = preflight$resolved_release,
    batch_manifest = batch_manifest,
    batch_sha256 = batch_sha256,
    generated_at_utc = phase14_state_bundle_text(generated_at_utc, "")
  )
  phase14_validate_competition_state_bundle(batch)
  batch
}

# Public single-edition and vector entry points now share the production batch
# boundary.  The vector form intentionally returns the batch envelope; the
# single form returns its one candidate to preserve the established API.
phase14_build_competition_state_candidate <- function(
    edition_id,
    edition_registry = NULL,
    canonical_matches = NULL,
    team_registry = file.path(phase14_state_bundle_project_root(), "data/competition/registries/team_identity.csv"),
    resolved_release = NULL,
    selector_path = NULL,
    trusted_release_root = file.path(phase14_state_bundle_project_root(), "outputs/releases"),
    elo_ratings = NULL,
    national_team_xg_registry = NULL,
    national_team_xg_history = NULL,
    model_manifest = NULL,
    model_manifest_path = "outputs/benchmarks/rolling_tournaments/phase09-baselines-frozen/manifests/model_manifests.csv",
    source_bundle_manifest = NULL,
    source_status = NULL,
    euro_activation = NULL,
    results = NULL,
    groups = NULL,
    standings = NULL,
    competition_form = NULL,
    all_senior_form = NULL,
    historical_matches = NULL,
    generated_at_utc = NULL,
    ...) {
  ids <- as.character(edition_id)
  batch <- phase14_build_competition_state_batch(
    edition_id = ids,
    edition_registry = edition_registry,
    canonical_matches = canonical_matches,
    team_registry = team_registry,
    resolved_release = resolved_release,
    selector_path = selector_path,
    trusted_release_root = trusted_release_root,
    elo_ratings = elo_ratings,
    national_team_xg_registry = national_team_xg_registry,
    national_team_xg_history = national_team_xg_history,
    model_manifest = model_manifest,
    model_manifest_path = model_manifest_path,
    source_bundle_manifest = source_bundle_manifest,
    source_status = source_status,
    euro_activation = euro_activation,
    results = results,
    groups = groups,
    standings = standings,
    competition_form = competition_form,
    all_senior_form = all_senior_form,
    historical_matches = historical_matches,
    generated_at_utc = generated_at_utc,
    ...
  )
  if (length(ids) > 1L) batch else batch$candidates[[ids[[1L]]]]
}

phase14_build_competition_state_candidates <- phase14_build_competition_state_candidate
