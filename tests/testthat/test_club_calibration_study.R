library(testthat)
study <- new.env(parent=globalenv())
sys.source(if (basename(getwd()) == "testthat") "../../scripts/club_calibration_study.R" else
             "scripts/club_calibration_study.R", envir=study)

test_that("expected classwise calibration error agrees with exact enumeration", {
  p <- rbind(c(.41,.28,.31), c(.48,.22,.30), c(.6,.2,.2))
  colnames(p) <- c("p_home","p_draw","p_away")
  draws <- expand.grid(1:3,1:3,1:3)
  exact <- sum(apply(draws, 1, function(labels) {
    y <- c("home","draw","away")[labels]
    prod(p[cbind(1:3,labels)]) * study$phase19_production_calibration_error(as.data.frame(p),y)
  }))
  expect_equal(study$study_expected_ece(p), exact, tolerance=1e-12)
  expect_equal(study$study_expected_ece(diag(3)), 0)
  expect_error(study$study_expected_ece(p*2))
  expect_error(study$study_expected_ece(p[0,,drop=FALSE]))
})

study_example <- function() {
  s <- seq(-.3,.3,length.out=120)
  data.frame(fixture_id=paste0("m",seq_along(s)), evidence_role="inner_out_of_fold",
    p_home_raw=.4+s, p_draw_raw=.25, p_away_raw=.35-s,
    observed_class=rep(c("away","draw","home"),c(24,60,36)))
}

test_that("prior-only bands retain valid distinct probabilities without release authority", {
  train <- study_example()
  model <- study$study_fit_bands(train,1.3)
  expect_false(model$promotion_eligible)
  expect_true(model$diagnostic_only)
  expect_equal(model,study$study_fit_bands(train[120:1,],1.3))
  p <- as.matrix(train[3:5])
  q <- study$study_predict_bands(model,p)
  expect_equal(rowSums(q),rep(1,120),ignore_attr=TRUE)
  expect_true(all(q>0 & q<1))
  expect_true(all(diff(q[,1]-q[,3])>0))
  expect_equal(q[1,,drop=FALSE],study$study_predict_bands(model,p[1,,drop=FALSE]))
  bad <- train
  bad$fixture_id[2] <- bad$fixture_id[1]
  expect_error(study$study_fit_bands(bad,1.3))
  bad <- train
  bad$evidence_role[1] <- "assessment"
  expect_error(study$study_fit_bands(bad,1.3))
  expect_error(study$study_fit_bands(train[1:40,],1.3))
  expect_error(study$study_fit_bands(train,1.3,continuous=1.1))
  expect_error(study$study_fit_bands(train,1.3,breaks=c(.9,.2)))
})

test_that("a smaller gap cannot mask loss of predictive accuracy", {
  scores <- data.frame(method=c("venue_temperature","elo_raw","proposed"),
                       rps=c(.24,.21,.22), brier=c(.65,.60,.615),
                       log_loss=c(1.08,1.01,1.03), ece=c(.04,.08,.045))
  report <- study$study_summary(list(leagues=scores, pooled=scores))
  row <- subset(report,method=="proposed")
  expect_lt(row$ece_delta,.01)
  expect_false(row$prior_scores_ok)
  expect_true(is.na(report$prior_scores_ok[report$method=="venue_temperature"]))
})
