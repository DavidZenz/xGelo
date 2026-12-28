library(testthat)

phase14_release_test_project_root <- normalizePath(
  file.path(getwd(), if (basename(getwd()) == "testthat") "../.." else "."),
  winslash = "/",
  mustWork = TRUE
)

source(file.path(phase14_release_test_project_root, "tests/testthat/helper_phase14_release.R"))
source(file.path(phase14_release_test_project_root, "R/calibration/calibration_selection.R"))

phase14_release_test_source_if_present <- function(relative_path) {
  path <- file.path(phase14_release_test_project_root, relative_path)
  if (file.exists(path)) source(path, local = .GlobalEnv)
  invisible(TRUE)
}

phase14_release_test_source_if_present("R/release/calibration_revision.R")
phase14_release_test_source_if_present("R/competition/edition_registry.R")

phase14_release_test_require_api <- function(required, owner) {
  missing <- required[!vapply(required, exists, logical(1), mode = "function")]
  if (length(missing)) {
    skip(paste0(
      "Wave 0 guard awaits the ", owner, " API: ",
      paste(missing, collapse = ", ")
    ))
  }
  invisible(TRUE)
}

phase14_release_test_cache <- new.env(parent = emptyenv())

phase14_release_test_fixture <- function(kind = c("raw", "fitted")) {
  kind <- match.arg(kind)
  if (!exists(kind, envir = phase14_release_test_cache, inherits = FALSE)) {
    descriptor <- file.path(
      phase14_release_test_project_root,
      "tests/fixtures/phase14",
      if (identical(kind, "raw")) "raw_release" else "calibrated_release"
    )
    trusted_root <- tempfile(paste0("phase14-", kind, "-release-root-"))
    dir.create(trusted_root, recursive = TRUE)
    assign(
      kind,
      phase14_materialize_release_fixture_root(descriptor, trusted_root),
      envir = phase14_release_test_cache
    )
  }
  get(kind, envir = phase14_release_test_cache, inherits = FALSE)
}

phase14_release_test_read_bytes <- function(path) {
  readBin(path, what = "raw", n = file.info(path)$size)
}

phase14_release_test_write_bytes <- function(path, bytes) {
  connection <- file(path, open = "wb")
  on.exit(close(connection), add = TRUE)
  writeBin(bytes, connection)
  invisible(path)
}

phase14_release_test_rebind_selector <- function(fixture) {
  manifest <- phase14_release_fixture_refresh_manifest(fixture$release_root)
  selector <- utils::read.csv(
    fixture$selector_path,
    stringsAsFactors = FALSE,
    check.names = FALSE,
    colClasses = "character",
    na.strings = character()
  )
  selector$manifest_sha256 <- phase12_release_file_sha256(fixture$release_manifest_path)
  selector$row_sha256 <- phase14_release_fixture_selector_hash(selector)
  phase12_release_write_csv(selector, fixture$selector_path)
  invisible(manifest)
}

phase14_release_test_failed_comparison <- function() {
  list(
    candidate_id = "open_nb_incumbent",
    track_id = "updating",
    raw_headline = c(rps = 0.20, brier = 0.20, log_loss = 0.60),
    calibrated_headline = c(rps = 0.20, brier = 0.20, log_loss = 0.60),
    raw_calibration_values = list(calibration_error = 0.05),
    calibrated_calibration_values = list(calibration_error = 0.05),
    paired_rps = list(
      breadth = data.frame(maximum_fold_regression = 0),
      bootstrap = data.frame(estimate = 0, lower = 0, upper = 0)
    ),
    calibration_support_valid = TRUE,
    coverage_valid = TRUE,
    coverage_numerator = 2L,
    coverage_denominator = 2L,
    distribution_unchanged = TRUE,
    identity = list(score_distribution_identity_match = TRUE)
  )
}

phase14_release_test_gate_fields <- function(result) {
  if (is.data.frame(result)) return(result[1L, , drop = FALSE])
  if (is.list(result) && is.data.frame(result$gate)) return(result$gate[1L, , drop = FALSE])
  if (is.list(result) && is.list(result$decision)) return(result$decision)
  result
}

phase14_release_test_require_implementation <- function(required) {
  missing <- required[!vapply(required, exists, logical(1), mode = "function")]
  if (length(missing)) {
    fail(paste0("Plan 14-04 implementation is missing: ", paste(missing, collapse = ", ")))
  }
  invisible(TRUE)
}

phase14_release_test_development_inputs <- function() {
  list(
    predictions = utils::read.csv(
      file.path(
        phase14_release_test_project_root,
        "outputs/benchmarks/rolling_tournaments/phase09-baselines-frozen/predictions/fixture_predictions.csv"
      ),
      stringsAsFactors = FALSE,
      check.names = FALSE
    ),
    fixtures = utils::read.csv(
      file.path(phase14_release_test_project_root, "data/benchmark/phase09/fixtures.csv"),
      stringsAsFactors = FALSE,
      check.names = FALSE
    )
  )
}

phase14_release_test_remediation_root <- function() {
  file.path(
    phase14_release_test_project_root,
    "outputs/benchmarks/rolling_tournaments/phase14-incumbent-calibration-remediation-v2"
  )
}

phase14_release_test_source_release_root <- function() {
  file.path(
    phase14_release_test_project_root,
    "outputs/releases/phase12-wc2026-incumbent-retained-v1"
  )
}

phase14_release_test_stage_calibrated_revision <- function(
    output_root = tempfile("phase14-calibrated-release-root-"),
    release_id = "phase14-calibrated-release-test-v2",
    calibrator = NULL
) {
  stage <- get("stage_phase12_release_bundle", mode = "function")
  required_formals <- c("calibration_revision_root", "source_release_root")
  missing_formals <- setdiff(required_formals, names(formals(stage)))
  if (length(missing_formals)) {
    fail(paste0(
      "Plan 14-06 calibrated staging API is missing: ",
      paste(missing_formals, collapse = ", ")
    ))
    return(invisible(NULL))
  }
  source_root <- phase14_release_test_source_release_root()
  revision_root <- phase14_release_test_remediation_root()
  if (is.null(calibrator)) {
    calibrator <- readRDS(file.path(revision_root, "calibrator.rds"))
  }
  dir.create(output_root, recursive = TRUE, showWarnings = FALSE)
  decision <- data.frame(
    candidate_id = "open_nb_incumbent",
    incumbent_id = "open_nb_incumbent",
    release_decision = "incumbent retained",
    selected_id = "open_nb_incumbent",
    stringsAsFactors = FALSE,
    check.names = FALSE
  )
  path <- stage(
    final_decision = decision,
    final_evaluation_manifest = file.path(
      source_root, "manifests/final_evaluation_manifest.csv"
    ),
    freeze_manifest = file.path(source_root, "manifests/freeze_manifest.csv"),
    model_object = readRDS(file.path(source_root, "model/approved_model.rds")),
    calibrator = calibrator,
    release_id = release_id,
    output_root = output_root,
    calibration_revision_root = revision_root,
    source_release_root = source_root
  )
  list(output_root = output_root, release_root = path)
}

phase14_release_test_build_complete_candidate <- function(
    staging_parent,
    release_id = "phase14-open-nb-incumbent-calibrated-v1"
) {
  staged <- phase14_release_test_stage_calibrated_revision(
    output_root = staging_parent,
    release_id = release_id
  )
  complete_phase12_release_bundle(
    staged_root = staged$release_root,
    runtime_metadata = list(
      installation_contract = "validated sibling candidate; one atomic directory rename",
      authority_promoted = FALSE
    )
  )
  metadata_only <- preflight_phase12_approved_release(
    trusted_root = staging_parent,
    release_manifest_path = file.path(staged$release_root, "release_manifest.csv")
  )
  loaded <- validate_phase12_complete_release_bundle(
    staged$release_root,
    load_models = TRUE
  )
  list(
    staging_parent = staging_parent,
    release_root = staged$release_root,
    metadata_only = metadata_only,
    loaded = loaded
  )
}

phase14_release_test_copy_staged_revision <- function(staged) {
  trusted_root <- tempfile("phase14-calibrated-release-copy-")
  dir.create(trusted_root, recursive = TRUE)
  expect_true(file.copy(staged$release_root, trusted_root, recursive = TRUE))
  file.path(trusted_root, basename(staged$release_root))
}

test_that("14-02 release descriptors distinguish raw fallback from fitted calibration", {
  raw <- phase14_release_fixture_descriptor(file.path(
    phase14_release_test_project_root,
    "tests/fixtures/phase14/raw_release"
  ))
  fitted <- phase14_release_fixture_descriptor(file.path(
    phase14_release_test_project_root,
    "tests/fixtures/phase14/calibrated_release"
  ))

  expect_identical(as.integer(raw$contract$support_max), 40L)
  expect_identical(as.integer(fitted$contract$support_max), 40L)
  expect_identical(as.character(raw$contract$calibrator$fit_status), "raw_fallback")
  expect_identical(as.character(raw$contract$primary_probability_view), "raw_1x2")
  expect_false(isTRUE(raw$contract$calibration_gate$passed))
  expect_identical(as.character(fitted$contract$calibrator$fit_status), "fitted")
  expect_identical(as.character(fitted$contract$primary_probability_view), "calibrated_1x2")
  expect_true(isTRUE(fitted$contract$calibration_gate$passed))
  expect_false(identical(raw$contract$release_id, fitted$contract$release_id))
  expect_false(identical(raw$contract$calibrator$sha256, fitted$contract$calibrator$sha256))
  expect_invisible(phase14_assert_no_binary_release_fixtures(file.path(
    phase14_release_test_project_root,
    "tests/fixtures/phase14"
  )))
})

test_that("14-02 descriptor pairs materialize complete hash-valid selected roots", {
  raw <- phase14_release_test_fixture("raw")
  fitted <- phase14_release_test_fixture("fitted")

  expect_invisible(phase14_validate_release_fixture_root(raw$trusted_root))
  expect_invisible(phase14_validate_release_fixture_root(fitted$trusted_root))
  expect_identical(raw$model_sha256, fitted$model_sha256)
  expect_false(identical(raw$calibrator_sha256, fitted$calibrator_sha256))
  expect_false(identical(raw$release_manifest_sha256, fitted$release_manifest_sha256))
  expect_false(identical(raw$selector_self_sha256, fitted$selector_self_sha256))
  expect_identical(raw$primary_probability_view, "raw_1x2")
  expect_identical(fitted$primary_probability_view, "calibrated_1x2")
  expect_identical(fitted$fit_status, "fitted")
  expect_identical(fitted$model_data_cutoff, "2026-06-10")
  expect_identical(fitted$calibration_data_cutoff, "2024-07-14")
})

test_that("14-02 selector, calibrator, gate, and label forgeries fail closed", {
  fitted <- phase14_release_test_fixture("fitted")

  selector_bytes <- phase14_release_test_read_bytes(fitted$selector_path)
  selector <- utils::read.csv(
    fitted$selector_path,
    stringsAsFactors = FALSE,
    check.names = FALSE,
    colClasses = "character"
  )
  selector$manifest_sha256 <- strrep("0", 64L)
  phase12_release_write_csv(selector, fitted$selector_path)
  expect_error(
    phase14_validate_release_fixture_root(fitted$trusted_root),
    "selector self-hash"
  )
  phase14_release_test_write_bytes(fitted$selector_path, selector_bytes)

  calibrator_path <- file.path(fitted$release_root, "model/calibrator.rds")
  calibrator_bytes <- phase14_release_test_read_bytes(calibrator_path)
  writeBin(charToRaw("forged calibrator bytes"), calibrator_path)
  expect_error(
    phase14_validate_release_fixture_root(fitted$trusted_root),
    "artifact hash|calibrator artifact hash"
  )
  phase14_release_test_write_bytes(calibrator_path, calibrator_bytes)

  manifest_bytes <- phase14_release_test_read_bytes(fitted$release_manifest_path)
  selector_bytes <- phase14_release_test_read_bytes(fitted$selector_path)
  contract_path <- file.path(fitted$release_root, "model_contract.json")
  contract_bytes <- phase14_release_test_read_bytes(contract_path)
  calibrator <- readRDS(calibrator_path)
  calibrator$calibration_gate_passed <- FALSE
  phase12_release_write_rds(calibrator, calibrator_path)
  contract <- phase12_release_read_contract(contract_path)
  contract$calibrator_sha256 <- phase12_release_file_sha256(calibrator_path)
  phase12_release_write_json(contract, contract_path)
  phase14_release_test_rebind_selector(fitted)
  expect_error(
    phase14_validate_release_fixture_root(fitted$trusted_root),
    "fitted calibrator and passing gate"
  )
  phase14_release_test_write_bytes(calibrator_path, calibrator_bytes)
  phase14_release_test_write_bytes(contract_path, contract_bytes)
  phase14_release_test_write_bytes(fitted$release_manifest_path, manifest_bytes)
  phase14_release_test_write_bytes(fitted$selector_path, selector_bytes)
  expect_invisible(phase14_validate_release_fixture_root(fitted$trusted_root))

  descriptor_root <- tempfile("phase14-final-label-descriptor-")
  dir.create(descriptor_root, recursive = TRUE)
  source_descriptor <- file.path(
    phase14_release_test_project_root,
    "tests/fixtures/phase14/calibrated_release"
  )
  expect_true(all(file.copy(
    list.files(source_descriptor, full.names = TRUE),
    descriptor_root
  )))
  contract_path <- file.path(descriptor_root, "model_contract.json")
  contract <- jsonlite::fromJSON(contract_path, simplifyVector = FALSE)
  contract$calibrator$source_path <- "final_evaluation/labels.csv"
  jsonlite::write_json(contract, contract_path, auto_unbox = TRUE, pretty = TRUE)
  expect_error(
    phase14_release_fixture_descriptor(descriptor_root),
    "final-label lineage"
  )
})

test_that("14-02 explicit selector remains exact when directory discovery is ambiguous", {
  raw <- phase14_release_test_fixture("raw")
  ambiguous <- file.path(raw$trusted_root, "unselected-release")
  dir.create(ambiguous)
  expect_true(file.copy(raw$release_manifest_path, file.path(ambiguous, "release_manifest.csv")))

  expect_invisible(phase14_validate_release_fixture_root(raw$trusted_root))
  expect_error(
    preflight_phase12_approved_release(raw$trusted_root),
    "ambiguous or missing"
  )
})

test_that("14-04 incumbent development panel is the exact label-safe 630-fixture slice", {
  phase14_release_test_require_implementation(
    c(
      "phase14_build_incumbent_development_panel",
      "phase14_fit_rolling_incumbent_calibration"
    )
  )
  inputs <- phase14_release_test_development_inputs()
  panel <- phase14_build_incumbent_development_panel(
    predictions = inputs$predictions,
    fixtures = inputs$fixtures
  )

  expect_identical(nrow(panel), 630L)
  expect_identical(length(unique(panel$fixture_id)), 630L)
  expect_true(all(panel$model_id == "open_nb_incumbent"))
  expect_true(all(panel$track_id == "updating"))
  expect_true(all(panel$panel_id == "open_core"))
  expect_false(any(grepl("wc2026", tolower(panel$edition_id))))
  expect_false(any(grepl("wc2026", tolower(panel$fixture_id))))

  wrong_slice <- inputs$predictions
  selected <- which(
    wrong_slice$model_id == "open_nb_incumbent" &
      wrong_slice$track_id == "updating" &
      wrong_slice$panel_id == "open_core"
  )
  wrong_slice$panel_id[selected[[1L]]] <- "wrong_panel"
  expect_error(
    phase14_build_incumbent_development_panel(wrong_slice, inputs$fixtures),
    "630"
  )

  duplicate_slice <- inputs$predictions
  duplicate_slice$fixture_id[selected[[2L]]] <- duplicate_slice$fixture_id[selected[[1L]]]
  expect_error(
    phase14_build_incumbent_development_panel(duplicate_slice, inputs$fixtures),
    "unique|duplicate"
  )

  holdout_slice <- inputs$predictions
  holdout_slice$edition_id[selected[[1L]]] <- "wc2026"
  expect_error(
    phase14_build_incumbent_development_panel(holdout_slice, inputs$fixtures),
    "WC2026|holdout"
  )
  expect_error(
    phase14_build_incumbent_development_panel(
      predictions = "outputs/benchmarks/rolling_tournaments/phase12-calibration-release/final_evaluation/labels.csv",
      fixtures = inputs$fixtures
    ),
    "WC2026|final-label|labels"
  )
})

test_that("14-04 rolling calibration is strictly prior-edition and hash-bound", {
  phase14_release_test_require_implementation(
    c(
      "phase14_build_incumbent_development_panel",
      "phase14_fit_rolling_incumbent_calibration"
    )
  )
  inputs <- phase14_release_test_development_inputs()
  panel <- phase14_build_incumbent_development_panel(inputs$predictions, inputs$fixtures)
  output_root <- tempfile("phase14-incumbent-calibration-")
  result <- phase14_fit_rolling_incumbent_calibration(
    panel = panel,
    output_root = output_root
  )

  expect_identical(nrow(result$calibrated_predictions), 630L)
  expect_identical(length(unique(result$calibrated_predictions$fixture_id)), 630L)
  expect_identical(
    as.character(result$calibrated_predictions$score_distribution_id),
    as.character(panel$score_distribution_id)
  )
  expect_identical(as.character(result$calibrator$fit_status), "fitted")
  expect_identical(as.integer(result$calibrator$score_support), 40L)
  expect_identical(as.integer(result$calibrator$development_row_count), 630L)
  expect_identical(
    as.character(result$calibrator$calibration_evidence_cutoff),
    "2024-07-14"
  )
  expect_match(as.character(result$calibrator$model_sha256), "^[0-9a-f]{64}$")
  expect_match(as.character(result$calibrator$source_predictions_sha256), "^[0-9a-f]{64}$")
  expect_match(as.character(result$calibrator$fixtures_sha256), "^[0-9a-f]{64}$")
  expect_match(as.character(result$calibrator$protocol_sha256), "^[0-9a-f]{64}$")
  expect_match(as.character(result$calibrator$code_commit), "^[0-9a-f]{40}$")
  expect_true(file.exists(file.path(output_root, "calibrator.rds")))
  expect_true(file.exists(file.path(output_root, "calibrated_predictions.csv")))

  fitted_rows <- result$calibrated_predictions[
    result$calibrated_predictions$calibration_training_row_count > 0L,
    ,
    drop = FALSE
  ]
  expect_true(all(fitted_rows$calibration_max_evidence_date < fitted_rows$edition_open_date))
  expect_true(all(vapply(seq_len(nrow(fitted_rows)), function(i) {
    training <- strsplit(fitted_rows$calibration_training_editions[[i]], "\\|", fixed = FALSE)[[1L]]
    all(as.integer(sub(".*([0-9]{4}).*", "\\1", training)) <
          as.integer(sub(".*([0-9]{4}).*", "\\1", fitted_rows$edition_id[[i]])))
  }, logical(1))))

  equal_time <- panel
  euro2008_open <- min(as.Date(equal_time$scheduled_date[equal_time$edition_id == "euro2008"]))
  equal_time$actual_completion_date[equal_time$edition_id == "euro2004"] <- euro2008_open
  expect_error(
    phase14_fit_rolling_incumbent_calibration(
      panel = equal_time,
      output_root = tempfile("phase14-equal-fold-")
    ),
    "strictly prior|precede|chronology"
  )

  future_time <- panel
  future_time$actual_completion_date[future_time$edition_id == "euro2004"] <- euro2008_open + 1L
  expect_error(
    phase14_fit_rolling_incumbent_calibration(
      panel = future_time,
      output_root = tempfile("phase14-future-fold-")
    ),
    "strictly prior|precede|chronology"
  )
})

test_that("14-04 empirical calibration gate preserves failed disposition", {
  phase14_release_test_require_implementation(
    c(
      "phase14_evaluate_incumbent_calibration",
      "phase14_validate_calibration_revision"
    )
  )
  evaluator <- get("phase14_evaluate_incumbent_calibration", mode = "function")
  expect_true("comparison" %in% names(formals(evaluator)))
  arguments <- list(
    comparison = phase14_release_test_failed_comparison(),
    output_root = tempfile("phase14-blocked-calibration-")
  )
  arguments <- arguments[names(arguments) %in% names(formals(evaluator))]
  result <- phase14_release_test_gate_fields(do.call(evaluator, arguments))
  promoted <- if (is.data.frame(result)) result$calibration_promoted[[1L]] else result$calibration_promoted
  view <- if (is.data.frame(result)) result$primary_probability_view[[1L]] else result$primary_probability_view
  reasons <- if (is.data.frame(result)) result$reason_codes[[1L]] else result$reason_codes
  expect_false(isTRUE(promoted))
  expect_identical(as.character(view), "raw_1x2")
  expect_true(length(reasons) > 0L && any(nzchar(as.character(reasons))))
  expect_identical(
    strsplit(as.character(reasons), "\\|", fixed = FALSE)[[1L]],
    phase12_selection_decision(phase14_release_test_failed_comparison())$reason_codes
  )
  disposition <- if (is.data.frame(result)) result$disposition[[1L]] else result$disposition
  expect_identical(as.character(disposition), "CALIBRATION_RELEASE_BLOCKED")
})

test_that("14-04 empirical gate is reproducible, hash-bound, and authority-neutral", {
  phase14_release_test_require_implementation(
    c(
      "phase14_build_incumbent_development_panel",
      "phase14_fit_rolling_incumbent_calibration",
      "phase14_evaluate_incumbent_calibration",
      "phase14_validate_calibration_revision"
    )
  )
  release_manifest <- file.path(
    phase14_release_test_project_root,
    "outputs/releases/phase12-wc2026-incumbent-retained-v1/release_manifest.csv"
  )
  edition_registry <- file.path(
    phase14_release_test_project_root,
    "data/competition/registries/competition_editions.csv"
  )
  release_before <- phase14_release_test_read_bytes(release_manifest)
  registry_before <- phase14_release_test_read_bytes(edition_registry)

  output_root <- tempfile("phase14-empirical-gate-")
  panel <- phase14_build_incumbent_development_panel()
  fitted <- phase14_fit_rolling_incumbent_calibration(panel, output_root)
  evaluated <- phase14_evaluate_incumbent_calibration(
    comparison = NULL,
    calibration_result = fitted,
    output_root = output_root
  )
  gate <- evaluated$gate
  expected_reasons <- phase12_selection_decision(evaluated$comparison)$reason_codes

  expect_identical(nrow(gate), 1L)
  expect_identical(as.character(gate$model_id), "open_nb_incumbent")
  expect_identical(as.character(gate$track_id), "updating")
  expect_identical(as.character(gate$panel_id), "open_core")
  expect_identical(as.integer(gate$expected_row_count), 630L)
  expect_identical(as.integer(gate$observed_row_count), 630L)
  expect_identical(as.integer(gate$unique_fixture_count), 630L)
  expect_true(isTRUE(gate$chronology_valid[[1L]]))
  expect_identical(
    strsplit(as.character(gate$reason_codes), "\\|", fixed = FALSE)[[1L]],
    expected_reasons
  )
  expect_identical(
    isTRUE(gate$calibration_promoted[[1L]]),
    length(expected_reasons) == 0L
  )
  expect_identical(
    as.character(gate$disposition),
    if (length(expected_reasons)) "CALIBRATION_RELEASE_BLOCKED" else "CALIBRATION_RELEASE_APPROVED"
  )
  expect_identical(
    as.character(gate$primary_probability_view),
    if (length(expected_reasons)) "raw_1x2" else "calibrated_1x2"
  )
  expect_identical(as.character(gate$fit_status), "fitted")
  expect_identical(as.character(gate$model_data_cutoff), "2026-06-10")
  expect_identical(as.character(gate$calibration_evidence_cutoff), "2024-07-14")
  expect_true(file.exists(file.path(output_root, "calibration_gate.csv")))
  expect_true(file.exists(file.path(output_root, "calibration_revision_manifest.csv")))
  expect_invisible(phase14_validate_calibration_revision(output_root))
  if (isTRUE(gate$calibration_promoted[[1L]])) {
    expect_invisible(phase14_validate_calibration_revision(output_root, require_promoted = TRUE))
  } else {
    expect_error(
      phase14_validate_calibration_revision(output_root, require_promoted = TRUE),
      "blocked|not promoted"
    )
  }

  expect_identical(phase14_release_test_read_bytes(release_manifest), release_before)
  expect_identical(phase14_release_test_read_bytes(edition_registry), registry_before)

  gate_path <- file.path(output_root, "calibration_gate.csv")
  manifest_path <- file.path(output_root, "calibration_revision_manifest.csv")
  gate_before <- phase14_release_test_read_bytes(gate_path)
  manifest_before <- phase14_release_test_read_bytes(manifest_path)
  forged_gate <- utils::read.csv(
    gate_path,
    stringsAsFactors = FALSE,
    check.names = FALSE,
    colClasses = "character"
  )
  forged_gate$calibration_promoted <- if (
    identical(forged_gate$calibration_promoted, "TRUE")
  ) "FALSE" else "TRUE"
  utils::write.csv(forged_gate, gate_path, row.names = FALSE, na = "", quote = TRUE)
  expect_error(
    phase14_validate_calibration_revision(output_root),
    "hash|gate|decision"
  )
  phase14_release_test_write_bytes(gate_path, gate_before)
  phase14_release_test_write_bytes(manifest_path, manifest_before)
  expect_invisible(phase14_validate_calibration_revision(output_root))
})

test_that("14-06 selector-aware preflight rejects forgery and ignores unselected roots", {
  if (!exists("phase14_resolve_approved_release", mode = "function")) {
    fail("Plan 14-06 selector-aware preflight API is missing: phase14_resolve_approved_release")
    return(invisible(NULL))
  }
  fitted <- phase14_release_test_fixture("fitted")
  resolver <- get("phase14_resolve_approved_release", mode = "function")
  resolved <- resolver(
    selector_path = fitted$selector_path,
    trusted_release_root = fitted$trusted_root
  )
  required <- c(
    "forecast_domain", "release_dir", "release_manifest_path", "release_identity", "model_identity",
    "calibrator_identity", "model_data_cutoff", "calibration_data_cutoff",
    "support_max", "primary_probability_view", "model", "calibrator"
  )
  expect_setequal(names(resolved), required)
  expect_identical(resolved$forecast_domain, "national_team")
  expect_identical(normalizePath(resolved$release_dir, winslash = "/"), fitted$release_root)
  expect_identical(
    normalizePath(resolved$release_manifest_path, winslash = "/"),
    fitted$release_manifest_path
  )
  expect_identical(as.character(resolved$release_identity$release_id), fitted$release_id)
  expect_identical(
    as.character(resolved$release_identity$manifest_sha256),
    fitted$release_manifest_sha256
  )
  expect_identical(
    as.character(resolved$release_identity$manifest_self_sha256),
    fitted$manifest_self_sha256
  )
  expect_identical(
    as.character(resolved$release_identity$selector_self_sha256),
    fitted$selector_self_sha256
  )
  expect_identical(as.character(resolved$model_identity$model_id), "open_nb_incumbent")
  expect_identical(as.character(resolved$model_identity$sha256), fitted$model_sha256)
  expect_identical(
    as.character(resolved$calibrator_identity$calibrator_id),
    fitted$calibrator_id
  )
  expect_identical(
    as.character(resolved$calibrator_identity$sha256),
    fitted$calibrator_sha256
  )
  expect_identical(as.character(resolved$calibrator_identity$fit_status), "fitted")
  expect_identical(as.character(resolved$model_data_cutoff), fitted$model_data_cutoff)
  expect_identical(
    as.character(resolved$calibration_data_cutoff),
    fitted$calibration_data_cutoff
  )
  expect_identical(as.integer(resolved$support_max), 40L)
  expect_identical(as.character(resolved$primary_probability_view), "calibrated_1x2")

  unselected <- file.path(fitted$trusted_root, "unselected-release")
  dir.create(unselected, showWarnings = FALSE)
  file.copy(fitted$release_manifest_path, file.path(unselected, "release_manifest.csv"))
  expect_identical(
    as.character(resolver(
      selector_path = fitted$selector_path,
      trusted_release_root = fitted$trusted_root
    )$release_identity$release_id),
    fitted$release_id
  )

  selector_bytes <- phase14_release_test_read_bytes(fitted$selector_path)
  selector <- utils::read.csv(
    fitted$selector_path,
    stringsAsFactors = FALSE,
    check.names = FALSE,
    colClasses = "character"
  )
  selector$manifest_sha256 <- strrep("f", 64L)
  selector$row_sha256 <- phase14_release_fixture_selector_hash(selector)
  phase12_release_write_csv(selector, fitted$selector_path)
  expect_error(
    resolver(
      selector_path = fitted$selector_path,
      trusted_release_root = fitted$trusted_root
    ),
    "selector manifest hash"
  )
  phase14_release_test_write_bytes(fitted$selector_path, selector_bytes)
})

test_that("14-06 runtime resolution rejects raw fallback and direct-manifest authority", {
  if (!exists("phase14_resolve_approved_release", mode = "function")) {
    fail("Plan 14-06 selector-aware preflight API is missing: phase14_resolve_approved_release")
    return(invisible(NULL))
  }
  resolver <- get("phase14_resolve_approved_release", mode = "function")
  raw <- phase14_release_test_fixture("raw")
  fitted <- phase14_release_test_fixture("fitted")

  expect_error(
    resolver(
      selector_path = raw$selector_path,
      trusted_release_root = raw$trusted_root
    ),
    "fitted|calibrated|raw fallback"
  )
  expect_error(
    resolver(
      selector_path = fitted$release_manifest_path,
      trusted_release_root = fitted$trusted_root
    ),
    "selector"
  )
})

test_that("14-06 selector path, self-hash, traversal, and topology fail closed", {
  if (!exists("phase14_resolve_approved_release", mode = "function")) {
    fail("Plan 14-06 selector-aware preflight API is missing: phase14_resolve_approved_release")
    return(invisible(NULL))
  }
  resolver <- get("phase14_resolve_approved_release", mode = "function")
  fitted <- phase14_release_test_fixture("fitted")
  selector <- utils::read.csv(
    fitted$selector_path,
    stringsAsFactors = FALSE,
    check.names = FALSE,
    colClasses = "character",
    na.strings = character()
  )

  copied_selector <- tempfile("phase14-copied-selector-", fileext = ".csv")
  phase12_release_write_csv(selector, copied_selector)
  expect_error(
    resolver(copied_selector, fitted$trusted_root),
    "selector.*trusted root|approved_release"
  )

  selector_bytes <- phase14_release_test_read_bytes(fitted$selector_path)
  self_hash_forgery <- selector
  self_hash_forgery$release_id <- "forged-release"
  phase12_release_write_csv(self_hash_forgery, fitted$selector_path)
  expect_error(
    resolver(fitted$selector_path, fitted$trusted_root),
    "selector self-hash"
  )
  phase14_release_test_write_bytes(fitted$selector_path, selector_bytes)

  traversal <- selector
  traversal$release_manifest_path <- "../outside/release_manifest.csv"
  traversal$row_sha256 <- phase14_release_fixture_selector_hash(traversal)
  phase12_release_write_csv(traversal, fitted$selector_path)
  expect_error(
    resolver(fitted$selector_path, fitted$trusted_root),
    "unsafe|relative path|traversal|trusted root"
  )
  phase14_release_test_write_bytes(fitted$selector_path, selector_bytes)

  identity_drift <- selector
  identity_drift$release_id <- "forged-release"
  identity_drift$row_sha256 <- phase14_release_fixture_selector_hash(identity_drift)
  phase12_release_write_csv(identity_drift, fitted$selector_path)
  expect_error(
    resolver(fitted$selector_path, fitted$trusted_root),
    "selector.*release identity|topology"
  )
  phase14_release_test_write_bytes(fitted$selector_path, selector_bytes)

  unlink(fitted$selector_path)
  expect_true(file.symlink(copied_selector, fitted$selector_path))
  expect_error(
    resolver(fitted$selector_path, fitted$trusted_root),
    "selector.*symlink"
  )
  unlink(fitted$selector_path)
  phase14_release_test_write_bytes(fitted$selector_path, selector_bytes)
})

test_that("14-06 selected manifest preflight precedes RDS reads and stays fresh", {
  if (!exists("phase14_resolve_approved_release", mode = "function")) {
    fail("Plan 14-06 selector-aware preflight API is missing: phase14_resolve_approved_release")
    return(invisible(NULL))
  }
  resolver <- get("phase14_resolve_approved_release", mode = "function")
  fitted <- phase14_release_test_fixture("fitted")

  unselected <- file.path(fitted$trusted_root, "another-unselected-release")
  dir.create(unselected, showWarnings = FALSE)
  file.copy(fitted$release_manifest_path, file.path(unselected, "release_manifest.csv"))
  selected_preflight <- preflight_phase12_approved_release(
    trusted_root = fitted$trusted_root,
    release_manifest_path = fitted$release_manifest_path
  )
  expect_identical(selected_preflight$release_manifest_path, fitted$release_manifest_path)
  expect_false("model" %in% names(selected_preflight))
  expect_false("calibrator" %in% names(selected_preflight))

  model_path <- file.path(fitted$release_root, "model/approved_model.rds")
  model_bytes <- phase14_release_test_read_bytes(model_path)
  writeBin(charToRaw("not an RDS object"), model_path)
  expect_error(
    resolver(fitted$selector_path, fitted$trusted_root),
    "artifact hash|hash|metadata"
  )
  phase14_release_test_write_bytes(model_path, model_bytes)

  manifest_bytes <- phase14_release_test_read_bytes(fitted$release_manifest_path)
  selector_bytes <- phase14_release_test_read_bytes(fitted$selector_path)
  model <- readRDS(model_path)
  model$model_id <- "forged-model-id"
  phase12_release_write_rds(model, model_path)
  phase14_release_test_rebind_selector(fitted)
  expect_error(
    resolver(fitted$selector_path, fitted$trusted_root),
    "model identity"
  )
  phase14_release_test_write_bytes(model_path, model_bytes)
  phase14_release_test_write_bytes(fitted$release_manifest_path, manifest_bytes)
  phase14_release_test_write_bytes(fitted$selector_path, selector_bytes)
})

test_that("14-06 immutable release validation binds fitted object and manifest bytes", {
  phase14_release_test_require_api(
    "validate_phase12_release_bundle",
    "immutable calibrated bundle validation"
  )
  raw <- phase14_release_test_fixture("raw")
  fitted <- phase14_release_test_fixture("fitted")
  expect_invisible(validate_phase12_release_bundle(raw$release_root, load_models = TRUE))
  validated <- validate_phase12_release_bundle(fitted$release_root, load_models = TRUE)
  expect_identical(as.character(validated$primary_probability_view), "calibrated_1x2")
  expect_identical(as.character(validated$calibrator$fit_status), "fitted")

  calibrator_path <- file.path(fitted$release_root, "model/calibrator.rds")
  calibrator_bytes <- phase14_release_test_read_bytes(calibrator_path)
  writeBin(charToRaw("forged fitted calibrator"), calibrator_path)
  expect_error(
    validate_phase12_release_bundle(fitted$release_root, load_models = TRUE),
    "hash"
  )
  phase14_release_test_write_bytes(calibrator_path, calibrator_bytes)
})

test_that("14-06 stages only the independently accepted calibrated revision", {
  staged <- phase14_release_test_stage_calibrated_revision()
  if (is.null(staged)) return(invisible(NULL))
  expect_false(file.exists(file.path(staged$output_root, "approved_release.csv")))

  validated <- validate_phase12_release_bundle(staged$release_root, load_models = TRUE)
  contract <- validated$model_contract
  expect_identical(validated$status, "approved")
  expect_identical(validated$selected_model_id, "open_nb_incumbent")
  expect_identical(validated$primary_probability_view, "calibrated_1x2")
  expect_identical(as.character(contract$source_release_id),
                   "phase12-wc2026-incumbent-retained-v1")
  expect_identical(as.character(contract$model_data_cutoff), "2026-06-10")
  expect_identical(as.character(contract$calibration_data_cutoff), "2024-07-14")
  expect_identical(as.character(contract$raw_probability_view), "raw_1x2")
  expect_identical(
    as.character(contract$calibration_revision_manifest_self_sha256),
    "8adb6d0475474971596d4255a174fcc7b3c8c9847a14d6112f20848bbdec82e1"
  )
  expect_identical(
    as.character(contract$calibration_gate_row_sha256),
    "0e4220775d2975aa7834eda42d41a0b6dd6aff7cdb30b6ef2f1f6595b95d1f95"
  )
  expect_identical(as.character(validated$calibrator$fit_status), "fitted")
  expect_identical(
    as.character(validated$calibrator$selected_candidate_id),
    "vector_w400_p0p010"
  )
  expect_true(isTRUE(validated$calibrator$distribution_unchanged))
  expect_false(isTRUE(validated$calibrator$holdout_labels_used))
  expect_false(isTRUE(validated$calibrator$authority_mutated))
  expect_false(isTRUE(validated$calibrator$candidate_authority))
  expect_setequal(
    c(
      "manifests/calibration_revision_manifest.csv",
      "manifests/calibration_gate.csv"
    ),
    intersect(
      as.character(validated$release_manifest$artifact),
      c(
        "manifests/calibration_revision_manifest.csv",
        "manifests/calibration_gate.csv"
      )
    )
  )
})

test_that("14-06 calibrated revision staging rejects raw and wrong-source inputs", {
  source_root <- phase14_release_test_source_release_root()
  raw <- readRDS(file.path(source_root, "model/calibrator.rds"))
  expect_error(
    phase14_release_test_stage_calibrated_revision(
      output_root = tempfile("phase14-raw-calibrator-root-"),
      release_id = "phase14-raw-calibrator-v2",
      calibrator = raw
    ),
    "accepted fitted calibrator|calibrator identity"
  )

  stage <- get("stage_phase12_release_bundle", mode = "function")
  if (!all(c("calibration_revision_root", "source_release_root") %in% names(formals(stage)))) {
    return(invisible(NULL))
  }
  wrong_source <- tempfile("phase14-wrong-source-")
  dir.create(wrong_source, recursive = TRUE)
  expect_true(file.copy(source_root, wrong_source, recursive = TRUE))
  wrong_source <- file.path(wrong_source, basename(source_root))
  file.rename(wrong_source, file.path(dirname(wrong_source), "wrong-source-release"))
  wrong_source <- file.path(dirname(wrong_source), "wrong-source-release")
  revision_root <- phase14_release_test_remediation_root()
  expect_error(
    stage(
      final_decision = data.frame(
        candidate_id = "open_nb_incumbent",
        incumbent_id = "open_nb_incumbent",
        release_decision = "incumbent retained",
        selected_id = "open_nb_incumbent",
        stringsAsFactors = FALSE
      ),
      final_evaluation_manifest = file.path(
        source_root, "manifests/final_evaluation_manifest.csv"
      ),
      freeze_manifest = file.path(source_root, "manifests/freeze_manifest.csv"),
      model_object = readRDS(file.path(source_root, "model/approved_model.rds")),
      calibrator = readRDS(file.path(revision_root, "calibrator.rds")),
      release_id = "phase14-wrong-source-v2",
      output_root = tempfile("phase14-wrong-source-output-"),
      calibration_revision_root = revision_root,
      source_release_root = wrong_source
    ),
    "source release"
  )
})

test_that("14-06 calibrated bundle rejects gate, chronology, label, and score forgeries", {
  staged <- phase14_release_test_stage_calibrated_revision(
    release_id = "phase14-calibrated-forgery-base-v2"
  )
  if (is.null(staged)) return(invisible(NULL))

  release_root <- phase14_release_test_copy_staged_revision(staged)
  gate_path <- file.path(release_root, "manifests/calibration_gate.csv")
  gate <- utils::read.csv(
    gate_path, stringsAsFactors = FALSE, check.names = FALSE,
    colClasses = "character", na.strings = character()
  )
  gate$chronology_valid <- "FALSE"
  phase12_release_write_csv(gate, gate_path)
  phase14_release_fixture_refresh_manifest(release_root)
  expect_error(
    validate_phase12_release_bundle(release_root, load_models = FALSE),
    "chronology"
  )

  release_root <- phase14_release_test_copy_staged_revision(staged)
  revision_path <- file.path(release_root, "manifests/calibration_revision_manifest.csv")
  revision <- utils::read.csv(
    revision_path, stringsAsFactors = FALSE, check.names = FALSE,
    colClasses = "character", na.strings = character()
  )
  revision$holdout_labels_used <- "TRUE"
  phase12_release_write_csv(revision, revision_path)
  phase14_release_fixture_refresh_manifest(release_root)
  expect_error(
    validate_phase12_release_bundle(release_root, load_models = FALSE),
    "holdout|label"
  )

  release_root <- phase14_release_test_copy_staged_revision(staged)
  calibrator_path <- file.path(release_root, "model/calibrator.rds")
  contract_path <- file.path(release_root, "model_contract.json")
  calibrator <- readRDS(calibrator_path)
  calibrator$distribution_unchanged <- FALSE
  phase12_release_write_rds(calibrator, calibrator_path)
  contract <- phase12_release_read_contract(contract_path)
  contract$calibrator_sha256 <- phase12_release_file_sha256(calibrator_path)
  phase12_release_write_json(contract, contract_path)
  phase14_release_fixture_refresh_manifest(release_root)
  expect_error(
    validate_phase12_release_bundle(release_root, load_models = TRUE),
    "score-distribution|distribution"
  )

  release_root <- phase14_release_test_copy_staged_revision(staged)
  contract_path <- file.path(release_root, "model_contract.json")
  contract <- phase12_release_read_contract(contract_path)
  contract$model_data_cutoff <- "2026-06-09"
  phase12_release_write_json(contract, contract_path)
  phase14_release_fixture_refresh_manifest(release_root)
  expect_error(
    validate_phase12_release_bundle(release_root, load_models = FALSE),
    "model data cutoff|model_data_cutoff"
  )
})

test_that("14-07 complete candidate has the exact immutable thirteen-file contract", {
  release_id <- "phase14-open-nb-incumbent-calibrated-v1"
  durable_root <- file.path(
    phase14_release_test_project_root,
    "outputs/releases",
    release_id
  )
  selector_path <- file.path(
    phase14_release_test_project_root,
    "outputs/releases/approved_release.csv"
  )
  registry_path <- file.path(
    phase14_release_test_project_root,
    "data/competition/registries/competition_editions.csv"
  )
  staging_parent <- tempfile(
    ".phase14-open-nb-incumbent-calibrated-v1-candidate-",
    tmpdir = file.path(phase14_release_test_project_root, "outputs/releases")
  )
  dir.create(staging_parent, recursive = TRUE)
  on.exit(unlink(staging_parent, recursive = TRUE), add = TRUE)

  path_snapshot <- function(path) {
    if (!file.exists(path) && !dir.exists(path)) return(list(exists = FALSE))
    if (!dir.exists(path)) {
      return(list(
        exists = TRUE,
        directory = FALSE,
        bytes = phase14_release_test_read_bytes(path)
      ))
    }
    files <- list.files(
      path,
      recursive = TRUE,
      full.names = TRUE,
      all.files = TRUE,
      no.. = TRUE
    )
    files <- files[!file.info(files)$isdir]
    relative <- substring(files, nchar(path) + 2L)
    hashes <- vapply(files, phase12_release_file_sha256, character(1))
    list(
      exists = TRUE,
      directory = TRUE,
      hashes = hashes[order(relative, method = "radix")]
    )
  }

  durable_before <- path_snapshot(durable_root)
  selector_before <- path_snapshot(selector_path)
  registry_before <- path_snapshot(registry_path)
  candidate <- phase14_release_test_build_complete_candidate(
    staging_parent = staging_parent,
    release_id = release_id
  )

  expected_inventory <- c(
    "limitations.md",
    "manifests/calibration_gate.csv",
    "manifests/calibration_revision_manifest.csv",
    "manifests/final_evaluation_manifest.csv",
    "manifests/freeze_manifest.csv",
    "manifests/provenance.json",
    "model/approved_model.rds",
    "model/calibrator.rds",
    "model_contract.json",
    "release_manifest.csv",
    "reports/benchmark_report.md",
    "reports/model_card.md",
    "reproducibility.json"
  )
  inventory <- list.files(
    candidate$release_root,
    recursive = TRUE,
    full.names = TRUE,
    all.files = TRUE,
    no.. = TRUE
  )
  inventory <- inventory[!file.info(inventory)$isdir]
  inventory <- substring(inventory, nchar(candidate$release_root) + 2L)
  expect_identical(sort(inventory, method = "radix"), expected_inventory)
  expect_false(nzchar(Sys.readlink(candidate$release_root)))
  expect_false(nzchar(Sys.readlink(phase14_release_test_source_release_root())))
  expect_false(identical(
    normalizePath(candidate$release_root, winslash = "/"),
    normalizePath(phase14_release_test_source_release_root(), winslash = "/")
  ))

  expect_false(any(c("model", "calibrator") %in% names(candidate$metadata_only)))
  expect_identical(as.character(candidate$metadata_only$release_id), release_id)
  previous_working_directory <- setwd(phase14_release_test_project_root)
  on.exit(setwd(previous_working_directory), add = TRUE)
  relative_preflight <- preflight_phase12_approved_release(
    trusted_root = staging_parent,
    release_manifest_path = file.path(
      "outputs/releases",
      basename(staging_parent),
      release_id,
      "release_manifest.csv"
    )
  )
  expect_identical(as.character(relative_preflight$release_id), release_id)
  expect_true(all(c("model_object", "calibrator") %in% names(candidate$loaded)))
  manifest <- candidate$loaded$release_manifest
  expect_identical(nrow(manifest), 13L)
  expect_setequal(as.character(manifest$relative_path), expected_inventory)
  expect_identical(
    as.character(manifest$release_id),
    rep(release_id, nrow(manifest))
  )

  source_root <- phase14_release_test_source_release_root()
  exact_copies <- c(
    "model/approved_model.rds",
    "manifests/freeze_manifest.csv",
    "manifests/final_evaluation_manifest.csv"
  )
  for (relative_path in exact_copies) {
    expect_identical(
      phase12_release_file_sha256(file.path(candidate$release_root, relative_path)),
      phase12_release_file_sha256(file.path(source_root, relative_path)),
      info = relative_path
    )
  }
  revision_root <- phase14_release_test_remediation_root()
  for (relative_path in c(
    "calibration_revision_manifest.csv",
    "calibration_gate.csv"
  )) {
    expect_identical(
      phase12_release_file_sha256(file.path(
        candidate$release_root,
        "manifests",
        relative_path
      )),
      phase12_release_file_sha256(file.path(revision_root, relative_path)),
      info = relative_path
    )
  }

  contract <- candidate$loaded$model_contract
  required_contract <- c(
    "release_id", "source_release_id", "source_release_manifest_sha256",
    "model_sha256", "calibrator_sha256", "model_data_cutoff",
    "calibration_data_cutoff", "support_max", "raw_probability_view",
    "primary_probability_view", "labels_embedded", "freeze_manifest_sha256",
    "final_evaluation_manifest_sha256", "calibration_gate_sha256",
    "calibration_revision_manifest_self_sha256", "code_commit",
    "protocol_sha256", "calibration_recipe_sha256",
    "reproducibility_artifact", "reproducibility_sha256"
  )
  expect_length(setdiff(required_contract, names(contract)), 0L)
  expect_identical(as.character(contract$release_id), release_id)
  expect_identical(as.character(contract$model_data_cutoff), "2026-06-10")
  expect_identical(as.character(contract$calibration_data_cutoff), "2024-07-14")
  expect_identical(as.integer(contract$support_max), 40L)
  expect_identical(as.character(contract$raw_probability_view), "raw_1x2")
  expect_identical(as.character(contract$primary_probability_view), "calibrated_1x2")
  expect_identical(contract$labels_embedded, FALSE)
  expect_identical(
    as.character(contract$reproducibility_artifact),
    "reproducibility.json"
  )
  expect_identical(
    as.character(contract$reproducibility_sha256),
    phase12_release_file_sha256(file.path(candidate$release_root, "reproducibility.json"))
  )
  expect_true(isTRUE(candidate$loaded$calibrator$distribution_unchanged))
  expect_false(isTRUE(candidate$loaded$calibrator$holdout_labels_used))

  expect_identical(path_snapshot(durable_root), durable_before)
  expect_identical(path_snapshot(selector_path), selector_before)
  expect_identical(path_snapshot(registry_path), registry_before)
})

test_that("14-07 candidate construction fails closed instead of overwriting", {
  release_id <- "phase14-open-nb-incumbent-calibrated-v1"
  staging_parent <- tempfile(
    ".phase14-existing-release-",
    tmpdir = file.path(phase14_release_test_project_root, "outputs/releases")
  )
  existing_root <- file.path(staging_parent, release_id)
  dir.create(existing_root, recursive = TRUE)
  sentinel <- file.path(existing_root, "sentinel.txt")
  writeLines("immutable", sentinel)
  sentinel_before <- phase14_release_test_read_bytes(sentinel)
  on.exit(unlink(staging_parent, recursive = TRUE), add = TRUE)

  expect_error(
    phase14_release_test_build_complete_candidate(
      staging_parent = staging_parent,
      release_id = release_id
    ),
    "already exists|immutable"
  )
  expect_identical(phase14_release_test_read_bytes(sentinel), sentinel_before)
})

test_that("14-08 selector candidate binds the exact calibrated release without moving authority", {
  required <- c(
    "phase14_build_release_selector_row",
    "phase14_validate_release_selector"
  )
  missing <- required[!vapply(required, exists, logical(1), mode = "function")]
  if (length(missing)) {
    fail(paste0(
      "Plan 14-08 selector API is missing: ",
      paste(missing, collapse = ", ")
    ))
    return(invisible(NULL))
  }

  release_id <- "phase14-open-nb-incumbent-calibrated-v1"
  trusted_root <- file.path(phase14_release_test_project_root, "outputs/releases")
  manifest_path <- file.path(trusted_root, release_id, "release_manifest.csv")
  durable_selector_path <- file.path(trusted_root, "approved_release.csv")
  registry_path <- file.path(
    phase14_release_test_project_root,
    "data/competition/registries/competition_editions.csv"
  )
  selector_existed <- file.exists(durable_selector_path)
  selector_before <- if (selector_existed) {
    phase14_release_test_read_bytes(durable_selector_path)
  } else {
    raw()
  }
  registry_before <- phase14_release_test_read_bytes(registry_path)

  selector <- phase14_build_release_selector_row(
    release_id = release_id,
    release_manifest_path = paste0(release_id, "/release_manifest.csv"),
    approved_at_utc = "2026-08-17T11:29:20Z",
    trusted_root = trusted_root
  )

  expect_identical(nrow(selector), 1L)
  expect_identical(
    names(selector),
    c(
      "release_id", "release_manifest_path", "manifest_sha256",
      "approved_at_utc", "row_sha256"
    )
  )
  expect_identical(as.character(selector$release_id), release_id)
  expect_identical(
    as.character(selector$release_manifest_path),
    paste0(release_id, "/release_manifest.csv")
  )
  expect_identical(
    as.character(selector$manifest_sha256),
    phase12_release_file_sha256(manifest_path)
  )
  expect_identical(
    as.character(selector$row_sha256),
    phase14_release_selector_hash(selector)
  )
  expect_invisible(phase14_validate_release_selector(selector, trusted_root = trusted_root))

  expect_identical(file.exists(durable_selector_path), selector_existed)
  if (selector_existed) {
    expect_identical(
      phase14_release_test_read_bytes(durable_selector_path),
      selector_before
    )
  }
  expect_identical(phase14_release_test_read_bytes(registry_path), registry_before)
})

test_that("14-08 selector ambiguity and forgery fail before release object loading", {
  required <- c(
    "phase14_build_release_selector_row",
    "phase14_validate_release_selector"
  )
  missing <- required[!vapply(required, exists, logical(1), mode = "function")]
  if (length(missing)) {
    fail(paste0(
      "Plan 14-08 selector API is missing: ",
      paste(missing, collapse = ", ")
    ))
    return(invisible(NULL))
  }

  release_id <- "phase14-open-nb-incumbent-calibrated-v1"
  trusted_root <- file.path(phase14_release_test_project_root, "outputs/releases")
  selector <- phase14_build_release_selector_row(
    release_id = release_id,
    release_manifest_path = paste0(release_id, "/release_manifest.csv"),
    approved_at_utc = "2026-08-17T11:29:20Z",
    trusted_root = trusted_root
  )
  rehash <- function(value) {
    value$row_sha256 <- phase14_release_selector_hash(value)
    value
  }

  expect_error(
    phase14_validate_release_selector(rbind(selector, selector), trusted_root),
    "one exact row|one row"
  )

  traversal <- selector
  traversal$release_manifest_path <- paste0(
    release_id, "/../", release_id, "/release_manifest.csv"
  )
  expect_error(
    phase14_validate_release_selector(rehash(traversal), trusted_root),
    "unsafe|relative path|traversal"
  )

  unknown <- selector
  unknown$release_id <- "unknown-release"
  unknown$release_manifest_path <- "unknown-release/release_manifest.csv"
  expect_error(
    phase14_validate_release_selector(rehash(unknown), trusted_root),
    "allowlist|unknown release|release identity"
  )

  stale <- selector
  stale$manifest_sha256 <- strrep("0", 64L)
  expect_error(
    phase14_validate_release_selector(rehash(stale), trusted_root),
    "manifest hash"
  )

  forged <- selector
  forged$row_sha256 <- strrep("f", 64L)
  expect_error(
    phase14_validate_release_selector(forged, trusted_root),
    "self-hash"
  )

  invalid_timestamp <- selector
  invalid_timestamp$approved_at_utc <- "2026-08-17 11:29:20"
  expect_error(
    phase14_validate_release_selector(rehash(invalid_timestamp), trusted_root),
    "approved_at_utc|UTC"
  )

  symlink_root <- tempfile("phase14-selector-symlink-root-")
  dir.create(symlink_root, recursive = TRUE)
  on.exit(unlink(symlink_root, recursive = TRUE), add = TRUE)
  expect_true(file.symlink(
    file.path(trusted_root, release_id),
    file.path(symlink_root, release_id)
  ))
  expect_error(
    phase14_validate_release_selector(selector, symlink_root),
    "symlink|escapes the trusted root|real directory"
  )
})

phase14_release_test_sha256_bytes <- function(bytes) {
  digest::digest(bytes, algo = "sha256", serialize = FALSE)
}

phase14_release_test_link_tree <- function(source_root, target_root) {
  source_root <- normalizePath(source_root, winslash = "/", mustWork = TRUE)
  dir.create(target_root, recursive = TRUE, showWarnings = FALSE)
  entries <- list.files(
    source_root,
    recursive = TRUE,
    full.names = TRUE,
    all.files = TRUE,
    include.dirs = TRUE,
    no.. = TRUE
  )
  if (!length(entries)) return(invisible(target_root))
  relative <- substring(entries, nchar(source_root) + 2L)
  info <- file.info(entries)
  directories <- entries[isTRUE(info$isdir) | (!is.na(info$isdir) & info$isdir)]
  if (length(directories)) {
    directory_relative <- substring(directories, nchar(source_root) + 2L)
    for (path in file.path(target_root, directory_relative)) {
      dir.create(path, recursive = TRUE, showWarnings = FALSE)
    }
  }
  files <- entries[!is.na(info$isdir) & !info$isdir]
  file_relative <- substring(files, nchar(source_root) + 2L)
  for (index in seq_along(files)) {
    target <- file.path(target_root, file_relative[[index]])
    dir.create(dirname(target), recursive = TRUE, showWarnings = FALSE)
    linked <- suppressWarnings(file.link(files[[index]], target))
    if (!isTRUE(linked)) {
      expect_true(file.copy(files[[index]], target, overwrite = FALSE))
    }
  }
  invisible(target_root)
}

phase14_release_test_authority_sandbox <- function(selector_present = FALSE) {
  root <- tempfile("phase14-authority-transaction-")
  release_root <- file.path(root, "outputs/releases")
  registry_root <- file.path(root, "data/competition/registries")
  evidence_root <- file.path(root, "evidence")
  dir.create(release_root, recursive = TRUE, showWarnings = FALSE)
  dir.create(registry_root, recursive = TRUE, showWarnings = FALSE)
  dir.create(evidence_root, recursive = TRUE, showWarnings = FALSE)

  release_id <- "phase14-open-nb-incumbent-calibrated-v1"
  phase14_release_test_link_tree(
    file.path(phase14_release_test_project_root, "outputs/releases", release_id),
    file.path(release_root, release_id)
  )
  registry_files <- c("competition_editions.csv", "source_bundles.csv")
  for (name in registry_files) {
    expect_true(file.copy(
      file.path(
        phase14_release_test_project_root,
        "data/competition/registries",
        name
      ),
      file.path(registry_root, name),
      overwrite = FALSE
    ))
  }
  sandbox_registries <- utils::read.csv(
    file.path(registry_root, "competition_editions.csv"),
    stringsAsFactors = FALSE,
    check.names = FALSE,
    na.strings = ""
  )
  sandbox_registries$model_release_id <- "phase12-wc2026-incumbent-retained-v1"
  sandbox_registries$registry_revision <- 1L
  sandbox_registries$audit_event <- "initial_registration"
  sandbox_registries$audit_at_utc <- "2026-08-13T20:44:00Z"
  sandbox_registries$operator <- "system"
  sandbox_registries$row_sha256 <- phase13_registry_row_hash(sandbox_registries)
  utils::write.csv(
    sandbox_registries,
    file.path(registry_root, "competition_editions.csv"),
    row.names = FALSE,
    na = "",
    quote = TRUE
  )
  candidate_path <- file.path(evidence_root, "approved_release_candidate.csv")
  expect_true(file.copy(
    file.path(
      phase14_release_test_project_root,
      "outputs/benchmarks/rolling_tournaments",
      "phase14-incumbent-calibration-remediation-v2",
      "approved_release_candidate.csv"
    ),
    candidate_path,
    overwrite = FALSE
  ))
  selector_path <- file.path(release_root, "approved_release.csv")
  if (isTRUE(selector_present)) {
    phase14_release_test_write_bytes(
      selector_path,
      charToRaw("prior-selector-bytes-must-be-restored\n")
    )
  }
  list(
    root = root,
    release_id = release_id,
    release_root = release_root,
    selector_path = selector_path,
    candidate_path = candidate_path,
    registry_root = registry_root,
    registry_path = file.path(registry_root, "competition_editions.csv"),
    source_bundles_path = file.path(registry_root, "source_bundles.csv")
  )
}

phase14_release_test_expected_prior <- function(sandbox) {
  selector_exists <- file.exists(sandbox$selector_path)
  selector_bytes <- if (selector_exists) {
    phase14_release_test_read_bytes(sandbox$selector_path)
  } else raw()
  registry_bytes <- phase14_release_test_read_bytes(sandbox$registry_path)
  list(
    selector_exists = selector_exists,
    selector_bytes = selector_bytes,
    selector_sha256 = if (selector_exists) {
      phase14_release_test_sha256_bytes(selector_bytes)
    } else "",
    registry_bytes = registry_bytes,
    registry_sha256 = phase14_release_test_sha256_bytes(registry_bytes)
  )
}

phase14_release_test_promote_arguments <- function(sandbox, prior, failure_injector = NULL) {
  list(
    candidate_selector_path = sandbox$candidate_path,
    selector_path = sandbox$selector_path,
    registry_path = sandbox$registry_path,
    trusted_release_root = sandbox$release_root,
    project_root = sandbox$root,
    audit_at_utc = "2026-08-17T12:00:00Z",
    operator = "test-operator",
    operator_action = "approve calibrated authority in test sandbox",
    expected_selector_sha256 = prior$selector_sha256,
    expected_registry_sha256 = prior$registry_sha256,
    failure_injector = failure_injector
  )
}

phase14_release_test_expect_prior_restored <- function(sandbox, prior) {
  expect_identical(file.exists(sandbox$selector_path), prior$selector_exists)
  if (prior$selector_exists) {
    expect_identical(
      phase14_release_test_read_bytes(sandbox$selector_path),
      prior$selector_bytes
    )
  }
  expect_identical(
    phase14_release_test_read_bytes(sandbox$registry_path),
    prior$registry_bytes
  )
  expect_false(file.exists(file.path(
    sandbox$root,
    ".phase14-authority-promotion.lock"
  )))
  leftovers <- list.files(
    sandbox$root,
    pattern = "^\\.phase14-authority-(stage|backup)-",
    full.names = TRUE,
    all.files = TRUE
  )
  expect_length(leftovers, 0L)
}

test_that("14-09 transaction restores exact present selector and registry bytes at every rename boundary", {
  required <- c(
    "phase14_repin_both_competition_releases",
    "phase14_promote_calibrated_release"
  )
  missing <- required[!vapply(required, exists, logical(1), mode = "function")]
  if (length(missing)) fail(paste("Plan 14-09 implementation is missing:", paste(missing, collapse = ", ")))

  sandbox <- phase14_release_test_authority_sandbox(selector_present = TRUE)
  on.exit(unlink(sandbox$root, recursive = TRUE, force = TRUE), add = TRUE)
  prior <- phase14_release_test_expected_prior(sandbox)
  failure_points <- c(
    "before_selector_backup", "after_selector_backup",
    "before_selector_promote", "after_selector_promote",
    "before_registry_backup", "after_registry_backup",
    "before_registry_promote", "after_registry_promote",
    "before_post_validate"
  )
  for (failure_point in failure_points) {
    injector <- local({
      selected <- failure_point
      function(point, transaction) identical(point, selected)
    })
    expect_error(
      do.call(
        phase14_promote_calibrated_release,
        phase14_release_test_promote_arguments(sandbox, prior, injector)
      ),
      "rollback-restored|injected",
      info = failure_point
    )
    phase14_release_test_expect_prior_restored(sandbox, prior)
  }
})

test_that("14-09 selector-absent prior state is restored at every applicable rename boundary", {
  required <- c(
    "phase14_repin_both_competition_releases",
    "phase14_promote_calibrated_release"
  )
  missing <- required[!vapply(required, exists, logical(1), mode = "function")]
  if (length(missing)) fail(paste("Plan 14-09 implementation is missing:", paste(missing, collapse = ", ")))

  sandbox <- phase14_release_test_authority_sandbox(selector_present = FALSE)
  on.exit(unlink(sandbox$root, recursive = TRUE, force = TRUE), add = TRUE)
  prior <- phase14_release_test_expected_prior(sandbox)
  expect_false(prior$selector_exists)
  failure_points <- c(
    "before_selector_promote", "after_selector_promote",
    "before_registry_backup", "after_registry_backup",
    "before_registry_promote", "after_registry_promote",
    "before_post_validate"
  )
  for (failure_point in failure_points) {
    injector <- local({
      selected <- failure_point
      function(point, transaction) identical(point, selected)
    })
    expect_error(
      do.call(
        phase14_promote_calibrated_release,
        phase14_release_test_promote_arguments(sandbox, prior, injector)
      ),
      "rollback-restored|injected",
      info = failure_point
    )
    phase14_release_test_expect_prior_restored(sandbox, prior)
  }
})

test_that("14-09 repin rejects split pins, missing editions, wrong revisions, and changed lineage", {
  required <- c(
    "phase14_repin_both_competition_releases",
    "phase14_validate_dual_repin_candidate"
  )
  missing <- required[!vapply(required, exists, logical(1), mode = "function")]
  if (length(missing)) fail(paste("Plan 14-09 implementation is missing:", paste(missing, collapse = ", ")))

  sandbox <- phase14_release_test_authority_sandbox(selector_present = FALSE)
  on.exit(unlink(sandbox$root, recursive = TRUE, force = TRUE), add = TRUE)
  expect_true(file.copy(sandbox$candidate_path, sandbox$selector_path))
  resolved <- phase14_resolve_approved_release(
    selector_path = sandbox$selector_path,
    trusted_release_root = sandbox$release_root
  )
  registries <- utils::read.csv(
    sandbox$registry_path,
    stringsAsFactors = FALSE,
    check.names = FALSE,
    na.strings = ""
  )
  source_bundles <- utils::read.csv(
    sandbox$source_bundles_path,
    stringsAsFactors = FALSE,
    check.names = FALSE,
    na.strings = ""
  )

  split <- registries
  split$model_release_id[[1L]] <- sandbox$release_id
  split$row_sha256 <- phase13_registry_row_hash(split)
  expect_error(
    phase14_repin_both_competition_releases(
      split, resolved, source_bundles,
      "2026-08-17T12:00:00Z", "test-operator", "repin"
    ),
    "split-pin-rejected|split pin"
  )
  expect_error(
    phase14_repin_both_competition_releases(
      registries[-1L, , drop = FALSE], resolved, source_bundles,
      "2026-08-17T12:00:00Z", "test-operator", "repin"
    ),
    "missing-edition-rejected|exactly.*two|required editions"
  )

  candidate <- phase14_repin_both_competition_releases(
    registries, resolved, source_bundles,
    "2026-08-17T12:00:00Z", "test-operator", "repin"
  )
  wrong_revision <- candidate
  wrong_revision$registry_revision[[1L]] <- wrong_revision$registry_revision[[1L]] + 1L
  wrong_revision$row_sha256 <- phase13_registry_row_hash(wrong_revision)
  expect_error(
    phase14_validate_dual_repin_candidate(
      registries, wrong_revision, resolved, source_bundles
    ),
    "wrong-revision-delta|revision"
  )
  changed_lineage <- candidate
  changed_lineage$active_output_bundle_id[[1L]] <- "forged-output-lineage"
  changed_lineage$row_sha256 <- phase13_registry_row_hash(changed_lineage)
  expect_error(
    phase14_validate_dual_repin_candidate(
      registries, changed_lineage, resolved, source_bundles
    ),
    "changed-lineage|lineage"
  )
  mismatched_release <- resolved
  mismatched_release$release_identity$release_id <- "forged-release"
  expect_error(
    phase14_validate_dual_repin_candidate(
      registries, candidate, mismatched_release, source_bundles
    ),
    "selector-release-mismatch|release"
  )
})

test_that("14-09 temporary success promotes one authority once and stale retry fails closed", {
  required <- c(
    "phase14_repin_both_competition_releases",
    "phase14_promote_calibrated_release"
  )
  missing <- required[!vapply(required, exists, logical(1), mode = "function")]
  if (length(missing)) fail(paste("Plan 14-09 implementation is missing:", paste(missing, collapse = ", ")))

  sandbox <- phase14_release_test_authority_sandbox(selector_present = FALSE)
  on.exit(unlink(sandbox$root, recursive = TRUE, force = TRUE), add = TRUE)
  prior <- phase14_release_test_expected_prior(sandbox)
  before <- utils::read.csv(
    sandbox$registry_path,
    stringsAsFactors = FALSE,
    check.names = FALSE,
    na.strings = ""
  )
  result <- do.call(
    phase14_promote_calibrated_release,
    phase14_release_test_promote_arguments(sandbox, prior)
  )
  expect_identical(result$status, "promoted")
  expect_identical(result$release_id, sandbox$release_id)
  expect_identical(
    phase14_release_test_read_bytes(sandbox$selector_path),
    phase14_release_test_read_bytes(sandbox$candidate_path)
  )

  after <- utils::read.csv(
    sandbox$registry_path,
    stringsAsFactors = FALSE,
    check.names = FALSE,
    na.strings = ""
  )
  expect_identical(nrow(after), 2L)
  expect_identical(unique(as.character(after$model_release_id)), sandbox$release_id)
  expect_identical(
    as.integer(after$registry_revision),
    as.integer(before$registry_revision) + 1L
  )
  preserved <- c(
    "source_bundle_id", "lifecycle_state", "ruleset_version",
    "output_bundle_target", "active_output_bundle_id",
    "last_accepted_output_bundle_id"
  )
  expect_identical(after[preserved], before[preserved])
  resolved <- phase14_resolve_approved_release(
    selector_path = sandbox$selector_path,
    trusted_release_root = sandbox$release_root
  )
  expect_identical(resolved$release_identity$release_id, sandbox$release_id)
  expect_false(is.na(as.Date(resolved$model_data_cutoff)))

  selector_after <- phase14_release_test_read_bytes(sandbox$selector_path)
  registry_after <- phase14_release_test_read_bytes(sandbox$registry_path)
  expect_error(
    do.call(
      phase14_promote_calibrated_release,
      phase14_release_test_promote_arguments(sandbox, prior)
    ),
    "prior-authority-changed|inspect and reconcile|expected prior"
  )
  expect_identical(phase14_release_test_read_bytes(sandbox$selector_path), selector_after)
  expect_identical(phase14_release_test_read_bytes(sandbox$registry_path), registry_after)

  promote_body <- paste(deparse(body(phase14_promote_calibrated_release)), collapse = "\n")
  expect_match(promote_body, "phase14_resolve_approved_release")
  expect_match(promote_body, "selector_path")
  expect_false(grepl("selector_path\\s*=\\s*[^,)]*release_manifest", promote_body))
})
