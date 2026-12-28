library(testthat)
withr::local_dir(if (basename(getwd())=="testthat") "../.." else ".")
revised <- new.env(parent=globalenv())
sys.source("scripts/club_revised_calibration.R",envir=revised)

test_that("fixed outcome odds bands have reproducible ties and partial draw pooling", {
  x <- rbind(c(.2,.3,.5),c(.4,.25,.35),c(.6,.2,.2))
  p <- x[rep(1:3,each=40),]
  labels <- rep(rep(c("home","draw","away"),3),c(6,12,22,17,11,12,27,8,5))
  train <- data.frame(fixture_id=paste0("t",1:120),observed_class=labels,
    evidence_role="inner_out_of_fold",p_home_raw=p[,1],p_draw_raw=p[,2],p_away_raw=p[,3])
  model <- revised$revised_fit(train,1)
  expect_false(model$promotion_eligible)
  expect_equal(model$counts,rep(40L,3))
  expect_equal(unname(model$rates[,2]),.5*((c(12,11,8)/40+x[,2])/2+31/120))
  expect_equal(unname(revised$revised_band(rbind(c(.25,.3125,.4375),c(.5625,.1875,.25)))),c(2,3))
  expect_equal(unname(revised$revised_predict(model,x)),unname(.95*model$rates+.05*x))
  expect_equal(rowSums(revised$revised_predict(model,x)),rep(1,3))
  expect_error(revised$revised_fit(train[-(1:35),],1),"Insufficient")
  train$evidence_role[1] <- "assessment"
  expect_error(revised$revised_fit(train,1))
  expect_error(revised$revised_predict(model,x*2))
})

test_that("revised assessment is score-free and excludes every spent pairing", {
  read <- function(name) revised$forward_read(file.path(revised$revised_root,name))
  index <- read("assessment_index.csv")
  old <- revised$forward_read(file.path(revised$forward_parent,"forward_fixtures.csv"))
  expect_equal(nrow(index),340L)
  expect_false(any(grepl("score|outcome|goal",names(index))))
  expect_length(intersect(paste(index$home_club_id,index$away_club_id),paste(old$home_id,old$away_id)),0)
  expect_true(min(index$event_date)>"2026-07-29")
  expect_equal(nrow(read("excluded_early.csv")),8L)
  reg <- read("fold_registry.csv")
  expect_equal(nrow(reg),8L)
  expect_equal(sum(as.integer(reg$assessment)),680L)
  expect_equal(length(unique(index$competition_id)),4L)
  expect_equal(nrow(read("identities.csv")),72L)
})
