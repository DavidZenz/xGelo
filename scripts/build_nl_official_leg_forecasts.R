#!/usr/bin/env Rscript

# Reuse the read-only accepted input loader shared with the tournament simulation.
# This command only writes the separate official leg forecast receipt.
if (length(commandArgs(trailingOnly = TRUE))) stop("Usage: Rscript --vanilla scripts/build_nl_official_leg_forecasts.R")
entrypoint <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE))
project_root <- normalizePath(file.path(dirname(entrypoint), ".."), mustWork = TRUE)
setwd(project_root)
runtime <- new.env(parent = globalenv())
runtime$interactive <- function() TRUE
sys.source(file.path(project_root, "scripts/build_nations_league_outcomes.R"), runtime)
sys.source(file.path(project_root, "R/competition/nl_official_leg_forecasts.R"), runtime)
inputs <- runtime$phase15_nl_default_inputs(project_root = project_root)
rows <- runtime$nl_leg_write_forecasts(project_root, inputs$local_elo, inputs$stage_capture)
cat(sprintf("Official Nations League legs: %d upcoming, %d available 90-minute forecasts\n",
  nrow(rows), sum(rows$forecast_status == "available")))
