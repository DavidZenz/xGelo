# Standard tests always clone code only, even when an explicit origin is set.
cli_replay_origin <- Sys.getenv("XGELO_CL_CLI_REPLAY_TEST_PROJECT", unset = "")
if (!nzchar(cli_replay_origin)) {
  cli_replay_origin <- normalizePath(getwd(), winslash = "/", mustWork = TRUE)
  while (!file.exists(file.path(cli_replay_origin, "R/competition/ucl_production_runtime.R"))) {
    parent <- dirname(cli_replay_origin)
    if (identical(parent, cli_replay_origin)) stop("CL test code origin missing")
    cli_replay_origin <- parent
  }
}
sys.source(file.path(cli_replay_origin, "tests/testthat/ucl_sparse_runtime_test_helper.R"), environment())
cli_replay_test_root <- ucl_sparse_code_test_project(cli_replay_origin)
cli_replay_namespace <- function() {
  namespace <- new.env(parent = baseenv())
  sys.source(file.path(cli_replay_test_root, "scripts/build_uefa_champions_league_outcomes.R"), namespace)
  namespace
}
cli_replay_fixture <- function(namespace) {
  runtime <- namespace$phase20_ucl_runtime
  base <- stats::setNames(lapply(runtime$.ucl_out_inventory, function(name)
    data.frame(artifact_path = name, fixture_value = 0.125, stringsAsFactors = FALSE)), runtime$.ucl_out_inventory)
  hashes <- vapply(base, runtime$.ucl_out_artifact_hash, character(1))
  result <- runtime$.ucl_live_result("fixture_mechanics_only", "2026-11-06T00:00:00Z",
    candidate = list(valid = TRUE, production_eligible = FALSE, artifacts = base, artifact_hashes = hashes))
  for (name in c("joint_score_views", "monte_carlo_uncertainty", "future_knockout_events",
      "future_matchup_provenance", "league_rank_inputs", "late_tie_prior_samples", "late_tie_prior_contribution"))
    result[[name]] <- data.frame(artifact_path = name, fixture_value = 0.125, stringsAsFactors = FALSE)
  result$forecast_scope <- "unconditioned_regulations_prior"
  result$fixture_authority <- TRUE
  stopifnot(!result$production_eligible, runtime$ucl_live_validate_result(result))
  result
}
cli_replay_install_declared_builder <- function(namespace, results) {
  counter <- new.env(parent = emptyenv()); counter$calls <- 0L; counter$arguments <- list()
  namespace$phase20_ucl_runtime$ucl20_build_outcomes <- function(...) {
    counter$calls <- counter$calls + 1L
    counter$arguments[[counter$calls]] <- list(...)
    results[[min(counter$calls, length(results))]]
  }
  counter
}

test_that("live replay identity includes every stored table and the scope", {
  namespace <- cli_replay_namespace(); result <- cli_replay_fixture(namespace)
  identity <- namespace$phase20_ucl_live_replay_identity(result)
  expect_length(identity, 18L)
  expect_identical(unname(identity[["forecast_scope"]]), "unconditioned_regulations_prior")
  expect_false(result$production_eligible)
  extra <- c("joint_score_views", "monte_carlo_uncertainty", "future_knockout_events",
    "future_matchup_provenance", "league_rank_inputs", "late_tie_prior_samples", "late_tie_prior_contribution")
  for (name in extra) {
    changed <- result; changed[[name]]$fixture_value <- 0.126
    expect_identical(changed$artifact_hashes, result$artifact_hashes)
    expect_false(identical(namespace$phase20_ucl_live_replay_identity(changed), identity))
  }
  changed <- result; changed$forecast_scope <- "official_draw_conditioned"
  expect_false(identical(namespace$phase20_ucl_live_replay_identity(changed), identity))
})

test_that("missing extras and invalid base hashes cannot pass replay", {
  namespace <- cli_replay_namespace(); result <- cli_replay_fixture(namespace)
  for (name in c("joint_score_views", "monte_carlo_uncertainty", "future_knockout_events",
      "future_matchup_provenance", "league_rank_inputs", "late_tie_prior_samples", "late_tie_prior_contribution")) {
    changed <- result; changed[[name]] <- NULL
    expect_error(namespace$phase20_ucl_live_replay_identity(changed), "invalid_or_incomplete")
  }
  changed <- result; changed$artifacts[[1L]]$fixture_value <- 0.126
  expect_error(namespace$phase20_ucl_live_replay_identity(changed), "invalid_or_incomplete")
})

test_that("CLI compares live extras even when all ten base hashes match", {
  namespace <- cli_replay_namespace(); first <- cli_replay_fixture(namespace)
  second <- first; second$monte_carlo_uncertainty$fixture_value <- 0.126
  calls <- cli_replay_install_declared_builder(namespace, list(first, second))
  options <- namespace$phase20_ucl_parse_args(c("--simulations=1", "--replay-check"))
  replay <- namespace$phase20_ucl_candidate_replay(options = options)
  expect_identical(replay$replay_verified, FALSE)
  expect_identical(replay$replay_failure, "canonical_replay_identity_mismatch")
  expect_identical(replay$replay_scope, "fixed_current_inputs")
  expect_identical(calls$calls, 2L)
  expect_true(all(vapply(calls$arguments, function(x) is.null(x$graph) && is.null(x$release) && !x$write, logical(1))))
  expect_false(replay$candidate$production_eligible)
})

test_that("failed requested live replay fails before a writer or early return", {
  namespace <- cli_replay_namespace(); first <- cli_replay_fixture(namespace)
  second <- first; second$future_knockout_events$fixture_value <- 0.126
  calls <- cli_replay_install_declared_builder(namespace, list(first, second))
  writer <- new.env(parent = emptyenv()); writer$calls <- 0L
  namespace$phase20_ucl_runtime$.ucl_live_publish_result <- function(...) {
    writer$calls <- writer$calls + 1L; stop("Writer must not run after failed replay")
  }
  options <- namespace$phase20_ucl_parse_args(c("--simulations=1", "--replay-check"))
  # Parser rejects this combination; direct build defense must also stop first.
  options$write <- TRUE
  result <- namespace$phase20_ucl_build_fixed(options)
  expect_identical(result$status, "unexpected_failure")
  expect_identical(result$exit_code, 1L)
  expect_identical(result$replay_verified, FALSE)
  expect_false(result$production_eligible)
  expect_true("canonical_replay_identity_mismatch" %in% result$failures)
  expect_identical(writer$calls, 0L)
  expect_identical(calls$calls, 2L)
})

test_that("unchanged declared fixture replay never promotes production authority", {
  namespace <- cli_replay_namespace(); first <- cli_replay_fixture(namespace)
  calls <- cli_replay_install_declared_builder(namespace, list(first, first))
  options <- namespace$phase20_ucl_parse_args(c("--simulations=1", "--replay-check"))
  result <- namespace$phase20_ucl_build_fixed(options)
  expect_identical(result$replay_verified, TRUE)
  expect_identical(result$replay_status, "passed")
  expect_identical(result$replay_scope, "fixed_current_inputs")
  expect_identical(result$status, "production_blocked")
  expect_false(result$production_eligible)
  expect_true(result$fixture_authority)
  expect_identical(calls$calls, 2L)
})

test_that("absent live artifacts make replay unavailable without sampling", {
  namespace <- cli_replay_namespace()
  first <- namespace$phase20_ucl_runtime$.ucl_live_result("team_strength_model_not_promoted", "2026-11-06T00:00:00Z")
  calls <- cli_replay_install_declared_builder(namespace, list(first))
  options <- namespace$phase20_ucl_parse_args(c("--simulations=1", "--replay-check"))
  result <- namespace$phase20_ucl_build_fixed(options)
  expect_true(is.na(result$replay_verified))
  expect_identical(result$replay_status, "unavailable_no_outcome_artifacts")
  expect_false(result$production_eligible)
  expect_identical(calls$calls, 1L)
})

test_that("invalid no-artifact production claims cannot become an unavailable success", {
  namespace <- cli_replay_namespace()
  first <- namespace$phase20_ucl_runtime$.ucl_live_result("fixture_negative", "2026-11-06T00:00:00Z")
  first$production_eligible <- TRUE; first$status <- "production_ready"
  cli_replay_install_declared_builder(namespace, list(first))
  options <- namespace$phase20_ucl_parse_args(c("--simulations=1", "--replay-check"))
  result <- namespace$phase20_ucl_build_fixed(options)
  expect_identical(result$status, "unexpected_failure")
  expect_identical(result$exit_code, 1L)
  expect_false(result$production_eligible)
})

test_that("actual missing-parent CLI reports no replay and keeps production blocked", {
  namespace <- cli_replay_namespace()
  expect_identical(namespace$phase20_ucl_runtime$.phase19_club_project_root, cli_replay_test_root)
  previous <- getwd()
  printed <- utils::capture.output(status <- namespace$phase20_ucl_cli_main(c("--simulations=1", "--replay-check")))
  expect_identical(getwd(), previous)
  expect_identical(status, 0L)
  expect_true(any(grepl("production_eligible=FALSE", printed, fixed = TRUE)))
  expect_true(any(grepl("replay_status=unavailable_no_outcome_artifacts", printed, fixed = TRUE)))
  expect_false(any(grepl("replay_verified=TRUE", printed, fixed = TRUE)))
})

test_that("CLI error-result constructor preserves explicit exit codes without duplicate arguments", {
  namespace <- cli_replay_namespace()
  failed <- namespace$phase20_ucl_contract("unexpected_failure", exit_code = 1L,
    mechanics_complete = FALSE, failures = "declared_failure", unexpected_failures = "declared_failure")
  expect_identical(failed$exit_code, 1L)
  expect_identical(failed$status, "unexpected_failure")
  expect_false(failed$production_eligible)
  blocked <- namespace$phase20_ucl_contract("production_blocked", production_blocked_reason = "missing_parent")
  expect_identical(blocked$exit_code, 0L)
  expect_identical(blocked$status, "production_blocked")
})
