library(testthat)
withr::local_dir(if (basename(getwd())=="testthat") "../.." else ".")
experiment <- new.env(parent=globalenv())
sys.source("scripts/club_forward_experiment.R",envir=experiment)

test_that("a proposal receipt never approves the separate forward assessment", {
  # Replay the frozen experiment with the selector it reviewed, without
  # changing the live selector or the original verification code.
  sandbox <- withr::local_tempdir()
  manifests <- file.path(c(experiment$forward_root,experiment$forward_parent),"review_manifest.csv")
  paths <- unique(c(manifests,unlist(lapply(manifests,function(m) experiment$forward_read(m)$artifact_path))))
  for (path in paths) {
    dest <- file.path(sandbox,path)
    dir.create(dirname(dest),recursive=TRUE,showWarnings=FALSE)
    src <- if (path=="outputs/releases/club/approved_release.csv")
      "outputs/releases/club/club-v3-4a1b78ff0cbfc6cee30c3b9a/reports/evaluation_selector.csv" else path
    stopifnot(file.copy(src,dest))
  }
  withr::with_dir(sandbox,expect_true(experiment$forward_verify()))
  isolated <- new.env(parent=experiment)
  isolated$forward_root <- tempfile()
  dir.create(isolated$forward_root)
  isolated$forward_verify <- function() TRUE
  require_exact <- experiment$forward_require_review
  environment(require_exact) <- isolated
  expect_error(require_exact(),"separate owner review")
  file.copy(file.path(experiment$forward_parent,"owner_review.json"),isolated$forward_root)
  expect_error(require_exact())
})

test_that("the selection window cannot supply late evidence or change raw scores", {
  protocol <- phase19_load_club_evaluation_protocol()
  s <- seq(-.3,.3,length.out=120)
  train <- data.frame(fixture_id=paste0("m",seq_along(s)), evidence_role="inner_out_of_fold",
    p_home_raw=.4+s, p_draw_raw=.25, p_away_raw=.35-s,
    observed_class=rep(c("away","draw","home"),c(24,60,36)))
  bands <- experiment$study_fit_bands(train,1.3)
  p <- data.frame(fixture_id=paste0("later",1:120),p_home=.4+s,p_draw=.25,p_away=.35-s,
    expected_home_goals=1.5,expected_away_goals=1.2,distribution_sha256=strrep("a",64))
  cal <- list(temperature=1.3)
  transformed <- experiment$forward_transform(p,cal,bands)
  expect_identical(transformed[-(2:4)],p[-(2:4)])
  expect_equal(rowSums(transformed[2:4]),rep(1,120))
  expect_false(identical(transformed$p_home,p$p_home))
  rows <- data.frame(match_id=p$fixture_id,event_date="2025-01-01",kickoff_precision="date",kickoff_utc="",
    completion_not_before_utc="2025-01-02T00:00:00Z",evidence_available_at_utc="2025-01-03T00:00:00Z",
    regulation_home_goals=rep(c(2,1,0),40),regulation_away_goals=1)
  select <- function(x) experiment$forward_select(p,cal,bands,x,protocol,"2025-01-04T00:00:00Z")
  decision <- select(rows)
  expect_identical(decision$primary_probability_view,"raw_1x2")
  expect_equal(nrow(decision$gates),8)
  expect_error(select(rows[120:1,]))
  rows$evidence_available_at_utc[1] <- "2025-01-04T00:00:00Z"
  expect_error(select(rows))
})

test_that("grid replay and independent paired scoring reject changed forecasts", {
  x <- dnbinom(0:40,size=2,mu=1.4)
  x <- x/sum(x)
  draw <- sum(x*x)
  p <- data.frame(fixture_id=letters[1:3],expected_home_goals=1.4,expected_away_goals=1.4,
    p_home=(1-draw)/2,p_draw=draw,p_away=(1-draw)/2)
  expect_true(experiment$forward_grid_check(p,2))
  bad <- p
  bad$p_draw[1] <- .1
  expect_error(experiment$forward_grid_check(bad,2))
  a <- list(predictions=p,choice=list(primary_probability_view="raw_1x2"))
  f <- list(fold=list(fold_id="example",fold_family="rolling_origin_league_season",
    assessment_competition_id="example"),candidate=a,incumbent=a)
  outcomes <- data.frame(match_id=p$fixture_id,regulation_home_goals=0:2,regulation_away_goals=1)
  expect_equal(experiment$forward_score(f,p$fixture_id,outcomes)$rps_delta,0)
  expect_error(experiment$forward_score(f,rev(p$fixture_id),outcomes))
})

test_that("model promotion cannot authorize a revised tournament sampler", {
  runtime <- new.env(parent=globalenv())
  for (path in c("uefa_champions_league_outcomes","ucl_live_outcomes","ucl_future_matchups"))
    sys.source(paste0("R/competition/",path,".R"),envir=runtime)
  sys.source("R/club/live_predictions.R",envir=runtime)
  package <- "data/competition/rules/reviews/ucl-forecast-policy-v1"
  inventory <- read.csv(file.path(package,"revised_review_manifest.csv"))
  expect_equal(nrow(inventory),41)
  expect_true(all(vapply(inventory$artifact_path,experiment$club_review_sha,"")==inventory$sha256))
  expect_true("R/competition/ucl_live_outcome_reader.R" %in% inventory$artifact_path)
  reviewed <- identical(experiment$club_review_sha(file.path(package,"revised_review_manifest.csv")),
                        experiment$club_review_sha(file.path(package,"review_manifest.csv")))
  expect_identical(runtime$.ucl_live_joint_policy_approved(),reviewed)
  current <- phase19_load_current_ucl_club_snapshot()
  policy <- runtime$ucl_future_policy_status()
  expect_identical(identical(policy$status,"approved"),reviewed)
  if (!reviewed)
    expect_error(runtime$ucl_future_read_coefficient_inputs(policy,current$clubs$club_id))
  inputs <- runtime$ucl_future_validate_coefficient_inputs(
    read.csv(file.path(package,"club_coefficients_2026.csv")),current$clubs$club_id)
  expect_length(inputs$values,36)
  expect_false(runtime$phase19_club_release_has_promoted_strength(list(model_contract=list(
    production_eligible=TRUE,selected_model_id="club_venue_nb",promotion_status="retained"))))
})
