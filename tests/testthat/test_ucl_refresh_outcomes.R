library(testthat)

ucl_refresh_test_origin <- normalizePath(if (basename(getwd()) == "testthat") "../.." else ".", mustWork = TRUE)
sys.source(file.path(ucl_refresh_test_origin, "tests/testthat/ucl_sparse_runtime_test_helper.R"), environment())
ucl_refresh_test_project <- function() {
  project <- ucl_sparse_code_test_project(ucl_refresh_test_origin)
  stopifnot(file.copy(file.path(ucl_refresh_test_origin, "scripts/refresh_ucl_outcomes.R"),
    file.path(project, "scripts/refresh_ucl_outcomes.R")))
  project
}
ucl_refresh_test_env <- function(project) {
  env <- new.env(parent = baseenv())
  sys.source(file.path(project, "scripts/refresh_ucl_outcomes.R"), env)
  env
}

test_that("CL refresh controls are fixed production scalars without alternate input roots", {
  env <- ucl_refresh_test_env(ucl_refresh_test_project())
  expect_identical(env$ucl_refresh_parse_controls(character()), list(simulations = 10000L, seed = 20260921L))
  expect_identical(env$ucl_refresh_parse_controls("--simulations=9600")$simulations, 9600L)
  expect_identical(env$ucl_refresh_parse_controls("--simulations=100000")$simulations, 100000L)
  for (args in list("--simulations=100", "--simulations=10000.5", "--simulations=010000", "--simulations=100001",
      "--output-root=/tmp/elsewhere", "--source=/tmp/source", "--release=fixture",
      c("--simulations=10000", "--simulations=10000")))
    expect_error(env$ucl_refresh_parse_controls(args))
})

test_that("real missing-parent refresh records blocked reasons and preserves all incumbent bytes", {
  project <- ucl_refresh_test_project(); env <- ucl_refresh_test_env(project)
  paths <- file.path(project, c("outputs/competition/ucl_2026_27/outcomes_current.json",
    "outputs/competition/uefa_nations_league_2026_27/incumbent.txt", "docs/wc2026/index.html"))
  for (path in paths) { dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE); writeLines("declared incumbent", path) }
  before <- lapply(paths, readBin, what = "raw", n = 1000L)
  cwd <- getwd(); output <- env$ucl_refresh_build_main()
  expect_identical(output$status, "blocked")
  expect_true("no_accepted_current_ucl" %in% unlist(output$reason_codes))
  expect_false(output$forecast_authority_granted)
  expect_true(output$diagnostic_only)
  expect_null(output$publication_manifest_sha256)
  expect_identical(getwd(), cwd)
  expect_identical(lapply(paths, readBin, what = "raw", n = 1000L), before)
  report <- jsonlite::read_json(file.path(project, "outputs/competition/ucl_2026_27/refresh_build_status.json"))
  expect_identical(report$status, "blocked")
  expect_identical(report$requested_simulations, 10000L)
  expect_false(report$forecast_authority_granted)
  expect_true(report$requested_cutoff_utc <= report$completed_at_utc)
})

test_that("refresh root is bound to its code while a foreign cwd and hostile global builder are ignored", {
  project <- ucl_refresh_test_project(); foreign <- tempfile("ucl-foreign-"); dir.create(foreign)
  withr::local_dir(foreign)
  present <- base::exists("ucl_build_production_outcomes", .GlobalEnv, inherits = FALSE)
  saved <- if (present) get("ucl_build_production_outcomes", .GlobalEnv) else NULL
  on.exit(if (present) assign("ucl_build_production_outcomes", saved, .GlobalEnv) else
    rm("ucl_build_production_outcomes", envir = .GlobalEnv), add = TRUE)
  assign("ucl_build_production_outcomes", function(...) stop("Hostile global builder called"), .GlobalEnv)
  env <- ucl_refresh_test_env(project)
  expect_identical(env$.ucl_refresh_root, project)
  result <- env$ucl_refresh_build_main("--simulations=9600")
  expect_identical(result$status, "blocked")
  expect_identical(getwd(), normalizePath(foreign))
  expect_false(dir.exists(file.path(foreign, "outputs")))
})

test_that("forged build success fails closed before reading or exposing an outcome generation", {
  project <- ucl_refresh_test_project(); env <- ucl_refresh_test_env(project)
  # Deliberately invalid production claims exercise only error propagation.
  fake <- new.env(parent = baseenv()); calls <- 0L
  fake$ucl_build_production_outcomes <- function(...) {
    calls <<- calls + 1L
    list(status = "production_ready", production_eligible = TRUE, failures = "declared_private_failure")
  }
  runtime <- new.env(parent = baseenv()); runtime$ucl_live_validate_result <- function(...) FALSE
  fake$.ucl_runtime_load <- function() list(phase20_ucl_runtime = runtime)
  fake$.ucl_runtime_in_project <- function(callback) callback()
  fake$ucl_read_production_outcomes <- function(...) stop("Invalid result must not reach reader")
  env$.ucl_refresh_facade <- function() fake
  expect_message(result <- env$ucl_refresh_build_main(), "did not validate.*declared_private_failure")
  expect_identical(calls, 1L)
  expect_identical(result$status, "failed")
  expect_false(result$forecast_authority_granted)
  expect_false(file.exists(file.path(project, "outputs/competition/ucl_2026_27/outcomes_current.json")))
})

test_that("a failed independent read preserves its rejection code without granting authority", {
  project <- ucl_refresh_test_project()
  env <- ucl_refresh_test_env(project)
  facade <- new.env(parent = baseenv())
  facade$ucl_build_production_outcomes <- function(information_cutoff_utc, ...)
    list(production_eligible = TRUE, information_cutoff_utc = information_cutoff_utc)
  facade$.ucl_runtime_load <- function()
    list(phase20_ucl_runtime = list(ucl_live_validate_result = function(x) TRUE))
  facade$.ucl_runtime_in_project <- function(callback) callback()
  facade$ucl_read_production_outcomes <- function()
    list(status = "blocked", reason_code = "rank_parent_mismatch")
  env$.ucl_refresh_facade <- function() facade
  expect_message(report <- env$ucl_refresh_build_main(), "rank_parent_mismatch")
  expect_identical(report$status, "failed")
  expect_identical(report$reason_codes, list("rank_parent_mismatch"))
  expect_false(report$forecast_authority_granted)
  expect_null(report$publication_manifest_sha256)
})

test_that("diagnostic publication refuses symlinked output roots", {
  project <- ucl_refresh_test_project(); env <- ucl_refresh_test_env(project)
  foreign <- tempfile("ucl-symlink-target-"); dir.create(foreign)
  on.exit(unlink(foreign, recursive = TRUE), add = TRUE)
  expect_true(file.symlink(foreign, file.path(project, "outputs")))
  expect_error(env$.ucl_refresh_write_report(list(diagnostic_only = TRUE)), "symlink")
  expect_length(list.files(foreign, all.files = TRUE, no.. = TRUE), 0L)
})

test_that("the actual standalone CL refresh reaches a blocked result through paths with spaces", {
  source <- ucl_refresh_test_project(); parent <- tempfile("cl refresh outer "); dir.create(parent)
  on.exit(unlink(parent, recursive = TRUE), add = TRUE)
  project <- file.path(parent, "project with spaces"); dir.create(project)
  for (name in c("R", "scripts", ".planning")) expect_true(file.copy(file.path(source, name), project, recursive = TRUE))
  script <- file.path(project, "scripts/refresh_ucl_outcomes.R")
  output <- system2(file.path(R.home("bin"), "Rscript"), c("--vanilla", shQuote(script)), stdout = TRUE, stderr = TRUE)
  expect_null(attr(output, "status"), info = paste(output, collapse = "\n"))
  expect_match(paste(output, collapse = "\n"), "UCL_REFRESH_OUTCOMES status=blocked", fixed = TRUE)
  expect_true(file.exists(file.path(project, "outputs/competition/ucl_2026_27/refresh_build_status.json")))
  expect_false(file.exists(file.path(project, "outputs/competition/ucl_2026_27/outcomes_current.json")))
  output <- suppressWarnings(system2(file.path(R.home("bin"), "Rscript"),
    c("--vanilla", shQuote(script), "--output-root=/tmp/unapproved"), stdout = TRUE, stderr = TRUE))
  expect_identical(attr(output, "status"), 2L)
})
