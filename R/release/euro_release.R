# Numerical support for EURO qualifying only. The national selector is still
# the sole authority for the fit, its cutoffs and its calibration gate.
euro_score_edition <- function() "uefa_euro_2028_qualifying"
euro_score_id <- function() "euro-2028-open-nb-g80-v1"
euro_score_selector_hash <- function() "37922d8d0c5398a4302f52af0ce7c05138b7f4a376fea7405e63832c9098c293"

euro_score_contract <- function(trusted_release_root) {
  root <- file.path(phase12_release_trusted_root(trusted_release_root), "euro")
  selected <- phase14_release_read_selector(file.path(root, "approved_release.csv"), root)
  # A new self-consistent selector still requires an explicitly approved version.
  if (!identical(selected$selector_self_sha256, euro_score_selector_hash()) ||
      !identical(selected$selector$release_id, euro_score_id())) {
    stop("EURO scoring selector is not approved", call. = FALSE)
  }
  path <- selected$release_manifest_path
  contract <- utils::read.csv(path, stringsAsFactors = FALSE, na.strings = character(),
    colClasses = c(raw_tail_tolerance = "character"))
  self <- contract$manifest_self_sha256
  contract$manifest_self_sha256 <- ""
  if (!identical(phase12_release_file_sha256(path), selected$manifest_sha256) ||
      !identical(self, phase12_release_table_hash(contract)) || nrow(contract) != 1L ||
      !identical(contract$schema_version, "euro-qualifying-score-release-v1") ||
      !identical(contract$release_id, euro_score_id()) ||
      !identical(contract$edition_id, euro_score_edition()) ||
      !identical(contract$forecast_domain, "national_team") ||
      !identical(contract$status, "approved") || !identical(contract$publication_authority, FALSE) ||
      !identical(contract$parent_support_max, 40L) || !identical(contract$score_support_min, 0L) ||
      !identical(contract$score_support_max, 80L) || !identical(contract$score_cell_count, 6561L) ||
      !identical(contract$raw_tail_tolerance, "1e-10")) {
    stop("Invalid EURO score support contract", call. = FALSE)
  }
  contract$manifest_self_sha256 <- self
  list(contract = contract, release_dir = selected$release_dir,
    path = file.path("euro", selected$selector$release_manifest_path),
    identity = list(release_id = contract$release_id, status = contract$status,
      manifest_sha256 = selected$manifest_sha256, manifest_self_sha256 = self,
      selector_self_sha256 = selected$selector_self_sha256))
}

euro_assert_score_release <- function(release, selection, edition_row = NULL) {
  contract <- selection$contract
  parent <- release$parent_release_identity
  model <- release$model_identity
  calibration <- release$calibrator_identity
  # Recheck the parent selector even for reused in-memory releases. A
  # pre-resolved pair batch must not outlive a change of national authority.
  root <- dirname(dirname(selection$release_dir))
  national <- phase14_release_read_selector(file.path(root, "approved_release.csv"), root)
  if (!identical(national$selector_self_sha256, contract$parent_selector_sha256) ||
      !identical(national$manifest_sha256, contract$parent_manifest_sha256) ||
      !identical(release$release_identity, selection$identity) ||
      !identical(release$release_dir, selection$release_dir) ||
      !identical(release$release_manifest_path, selection$path) ||
      !identical(release$edition_id, contract$edition_id) ||
      !identical(release$forecast_domain, contract$forecast_domain) ||
      !identical(release$support_max, contract$score_support_max) ||
      !identical(release$primary_probability_view, contract$primary_probability_view) ||
      !identical(parent$status, "approved") || !identical(parent$release_id, contract$parent_release_id) ||
      !identical(parent$manifest_sha256, contract$parent_manifest_sha256) ||
      !identical(parent$selector_self_sha256, contract$parent_selector_sha256) ||
      !identical(model$model_id, contract$model_id) || !identical(model$sha256, contract$model_sha256) ||
      !identical(release$model_data_cutoff, contract$model_data_cutoff) ||
      !identical(release$calibration_data_cutoff, contract$calibration_data_cutoff) ||
      !identical(calibration$fit_status, "fitted") ||
      !identical(calibration$calibrator_id, contract$calibrator_id) ||
      !identical(calibration$sha256, contract$calibrator_sha256) ||
      !identical(calibration$calibration_gate_id, contract$calibration_gate_id) ||
      !identical(calibration$calibration_gate_sha256, contract$calibration_gate_sha256) ||
      !identical(release$model$model_id, contract$model_id) ||
      !identical(release$calibrator$calibrator_id, contract$calibrator_id) ||
      !identical(release$calibrator$score_support, contract$parent_support_max) ||
      !identical(release$calibrator$model_sha256, contract$model_sha256) ||
      !identical(release$calibrator$calibration_gate_sha256, contract$calibration_gate_sha256) ||
      !identical(release$calibrator$primary_probability_view, contract$primary_probability_view) ||
      !identical(release$calibrator$fit_status, "fitted") ||
      !identical(release$calibrator$labels_embedded, FALSE) ||
      !isTRUE(release$calibrator$calibration_gate_passed) ||
      !isTRUE(release$calibrator$distribution_unchanged) ||
      (!is.null(edition_row) && "model_release_id" %in% names(edition_row) &&
       !identical(as.character(edition_row$model_release_id), contract$parent_release_id))) {
    stop("EURO scoring release disagrees with the approved national model or calibration", call. = FALSE)
  }
  invisible(TRUE)
}

# Bind only an already resolved national release. Serialized lineage uses a
# relative path because the private candidate is moved before read-back.
euro_bind_score_release <- function(parent, trusted_release_root) {
  selected <- euro_score_contract(trusted_release_root)
  expected_dir <- file.path(dirname(dirname(selected$release_dir)), selected$contract$parent_release_id)
  if (!identical(parent$support_max, selected$contract$parent_support_max) ||
      !identical(parent$release_dir, expected_dir)) {
    stop("EURO requires the original approved national release", call. = FALSE)
  }
  release <- parent
  release$parent_release_identity <- parent$release_identity
  release$release_identity <- selected$identity
  release$release_dir <- selected$release_dir
  release$release_manifest_path <- selected$path
  release$edition_id <- selected$contract$edition_id
  release$support_max <- selected$contract$score_support_max
  euro_assert_score_release(release, selected)
  release
}

euro_resolve_approved_release <- function(trusted_release_root = "outputs/releases",
    selector_path = file.path(trusted_release_root, "approved_release.csv")) {
  parent <- phase14_resolve_approved_release(selector_path, trusted_release_root)
  euro_bind_score_release(parent, trusted_release_root)
}

euro_check_score_lineage <- function(rows, release, detailed = FALSE) {
  expected <- list(edition_id = release$edition_id, model_release_id = release$release_identity$release_id,
    release_manifest_sha256 = release$release_identity$manifest_sha256,
    release_selector_sha256 = release$release_identity$selector_self_sha256,
    model_id = release$model_identity$model_id, model_sha256 = release$model_identity$sha256,
    calibrator_id = release$calibrator_identity$calibrator_id,
    calibrator_sha256 = release$calibrator_identity$sha256, model_data_cutoff = release$model_data_cutoff)
  if (detailed) expected <- c(expected, list(release_manifest_path = release$release_manifest_path,
    calibration_gate_id = release$calibrator_identity$calibration_gate_id,
    calibration_gate_sha256 = release$calibrator_identity$calibration_gate_sha256,
    calibration_data_cutoff = release$calibration_data_cutoff))
  for (field in names(expected)) {
    if (!field %in% names(rows) || !identical(unique(as.character(rows[[field]])), expected[[field]])) {
      stop("EURO scoring lineage mismatch in ", field, call. = FALSE)
    }
  }
  invisible(TRUE)
}

# The same full raw grid is required at staging, durable read-back and draw
# time. The one-dimensional 1X2 calibration never alters these probabilities.
euro_validate_score_grid <- function(row, grid) {
  if (!is.data.frame(row) || nrow(row) != 1L || !is.data.frame(grid) || nrow(grid) != 6561L ||
      !identical(as.character(row$edition_id), euro_score_edition()) ||
      !identical(as.character(row$model_release_id), euro_score_id()) ||
      !identical(as.character(row$release_selector_sha256), euro_score_selector_hash()) ||
      !identical(as.character(row$primary_probability_view), "calibrated_1x2") ||
      !isTRUE(row$score_support_min == 0L && row$score_support_max == 80L && row$score_cell_count == 6561L) ||
      !isTRUE(is.finite(row$raw_tail_mass) && row$raw_tail_mass >= 0 && row$raw_tail_mass <= 1e-10) ||
      !identical(as.character(row$score_distribution_id), paste0(row$fixture_id, "__score"))) {
    stop("EURO forecast has incomplete score support or wrong release", call. = FALSE)
  }
  validate_benchmark_score_distributions(grid, as.character(row$score_distribution_id), 80L)
  # Allow only CSV precision loss in the reported tail. The raw threshold
  # above and the independent binary grid check both remain strict.
  if (!isTRUE(all.equal(as.numeric(row$raw_tail_mass), as.numeric(grid$raw_tail_mass[1L]),
      tolerance = 1e-13, scale = max(abs(grid$raw_tail_mass[1L]), .Machine$double.xmin)))) {
    stop("EURO forecast and score grid have different raw omitted tails", call. = FALSE)
  }
  invisible(TRUE)
}
