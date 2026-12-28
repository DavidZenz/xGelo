library(testthat)

test_that("a missing local crest never prevents rendering or changes club data", {
  root <- if (basename(getwd()) == "testthat") "../.." else "."
  renderer <- new.env(parent = globalenv())
  sys.source(file.path(root, "R/dashboard/renderer_v2.R"), renderer)
  assets <- withr::local_tempdir()
  for (name in c("clubs.json", "dashboard.css", "dashboard.js", "stadium.webp"))
    expect_true(file.copy(file.path(root, "R/dashboard/cl", name), assets))
  renderer$.cl_asset_dir <- assets
  original <- jsonlite::read_json(file.path(assets, "clubs.json"))
  metadata <- original[c("model_release_id", "model_sha256", "calibrator_sha256")]
  metadata$production_eligible <- TRUE
  metadata$tournament_status <- "available"
  render_catalog <- function() {
    html <- renderer$phase21_cl_interface(metadata)
    block <- strsplit(html, '<script type="application/json" id="cl-catalog">', fixed = TRUE)[[1L]]
    jsonlite::fromJSON(strsplit(block[[2L]], "</script>", fixed = TRUE)[[1L]][[1L]],
                       simplifyVector = FALSE)
  }
  expect_length(original$clubs, 36L)
  expect_equal(render_catalog(), original)

  # One locally provisioned asset should affect only that club's presentation.
  dir.create(file.path(assets, "crests"))
  id <- sub("^club_fd_", "", original$clubs[[1L]]$id)
  pixel <- "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
  writeBin(jsonlite::base64_dec(pixel), file.path(assets, "crests", paste0(id, ".png")))
  partial <- render_catalog()
  expect_identical(partial$clubs[[1L]]$crest, paste0("data:image/png;base64,", pixel))
  partial$clubs[[1L]]$crest <- NULL
  expect_equal(partial, original)
})
