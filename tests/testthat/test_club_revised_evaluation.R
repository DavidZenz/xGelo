library(testthat)
withr::local_dir(if (basename(getwd())=="testthat") "../.." else ".")
experiment <- new.env(parent=globalenv())
sys.source("scripts/evaluate_club_revised.R",envir=experiment)

test_that("the revised fold adapter uses the approved transform at selection and assessment", {
  hooks <- environment(experiment$revised_predict_fold)
  expect_identical(environment(hooks$forward_select),hooks)
  expect_identical(body(experiment$revised_predict_fold),body(experiment$forward_predict))
  expect_false(identical(experiment$forward_transform,hooks$forward_transform))
  x <- rbind(c(.2,.3,.5),c(.4,.25,.35),c(.6,.2,.2))
  p <- x[rep(1:3,each=40),]
  labels <- rep(rep(c("home","draw","away"),3),c(6,12,22,17,11,12,27,8,5))
  train <- data.frame(fixture_id=paste0("t",1:120),observed_class=labels,
    evidence_role="inner_out_of_fold",p_home_raw=p[,1],p_draw_raw=p[,2],p_away_raw=p[,3])
  model <- hooks$study_fit_bands(train,1.3,c(.2,.7),.1)
  expect_identical(model,experiment$revised_fit(train,1.3))
  raw <- data.frame(p_home=x[,1],p_draw=x[,2],p_away=x[,3],distribution_sha256=letters[1:3])
  adjusted <- hooks$forward_transform(raw,list(temperature=1.3),model)
  expect_equal(unname(as.matrix(adjusted[1:3])),unname(experiment$revised_predict(model,x)))
  expect_identical(adjusted$distribution_sha256,raw$distribution_sha256)
  model$continuous <- .1
  expect_error(hooks$forward_transform(raw,list(temperature=1.3),model))
})

test_that("the owner receipt covers the sealed inventory and grants no release", {
  receipt <- jsonlite::read_json(file.path(experiment$revised_root,"owner_review.json"))
  expect_identical(receipt$decision,"approved")
  expect_false(receipt$release_authorized)
  expect_identical(receipt$review_manifest_sha256,
    experiment$club_review_sha(file.path(experiment$revised_root,"review_manifest.csv")))
  expect_equal(nrow(experiment$revised_read("review_manifest.csv")),64L)
})
