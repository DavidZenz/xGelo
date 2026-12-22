library(testthat)
withr::local_dir(if (basename(getwd())=="testthat") "../.." else ".")
live <- new.env(parent=globalenv())
sys.source("scripts/render_ucl_live_dashboard.R",live)

test_that("live fixed odds boundaries, pooling and raw weights match evaluation", {
  bands <- list(away=1.75,home=2.25,continuous=.05,
    rates=rbind(c(.15,.25,.6),c(.4,.3,.3),c(.7,.2,.1)))
  x <- rbind(c(.2,.3,.5),c(.25,.3125,.4375),c(.5625,.1875,.25))
  for(i in 1:3)
    expect_equal(live$phase19_live_calibrate(x[i,],1,bands),.95*bands$rates[i,]+.05*x[i,])
  expect_error(live$phase19_live_calibrate(c(.1,.2,.3),1,bands))
  bands$continuous <- .10
  expect_error(live$phase19_live_calibrate(x[1,],1,bands))
})

test_that("production rejects release substitution, extra artifacts and domain confusion", {
  root <- file.path(live$phase19_club_release_production_root(),live$phase19_revised_id)
  skip_if_not(dir.exists(root))
  check <- live$phase19_validate_revised_release
  expect_true(live$phase19_club_release_has_promoted_strength(check(root,FALSE)))
  expect_error(live$phase19_validate_club_release(root,FALSE,"national","production"))
  tmp <- withr::local_tempdir()
  copy <- file.path(tmp,basename(root))
  expect_true(file.copy(root,tmp,recursive=TRUE))
  writeLines("unexpected",file.path(copy,"other"))
  expect_error(check(copy,FALSE),"artifacts changed")
  unlink(file.path(copy,"other"))
  writeLines("changed",file.path(copy,"model","calibrator.rds"))
  expect_error(check(copy),"artifacts changed")
  writeLines("replacement",file.path(copy,"release_manifest.csv"))
  expect_error(check(copy,FALSE),"Unrecognized")
})
