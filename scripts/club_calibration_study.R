#!/usr/bin/env Rscript
# Research only. No selector, data acceptance, dashboard or release writes.
study_root <- if (basename(getwd()) == "testthat") "../.." else "."
for (file in c("R/common/phase18_canonical_hash.R", "R/club/history_contract.R",
               "R/club/model_contract.R", "R/club/evaluation_protocol.R", "R/club/rating.R",
               "R/club/goal_model.R", "R/club/production_runner.R", "scripts/diagnose_club_calibration.R"))
  source(file.path(study_root, file), local = TRUE)

study_check <- function(p) {
  stopifnot(is.matrix(p), nrow(p) > 0L, ncol(p) == 3L, all(is.finite(p)),
            all(p >= 0), all(p <= 1), max(abs(rowSums(p) - 1)) < 1e-10)
}

# Under independent draws with the supplied forecast probabilities, each
# class/bin count is Poisson-binomial. No independence between classes needed.
study_expected_ece <- function(p) {
  study_check(p)
  expected_gap <- function(x) {
    mass <- 1
    for (q in x) mass <- c(mass * (1-q), 0) + c(0, mass * q)
    sum(mass * abs(0:length(x) - sum(x)))
  }
  sum(vapply(1:3, function(j) {
    x <- p[, j]
    sum(vapply(split(x, pmin(9, floor(x * 10))), expected_gap, numeric(1)))
  }, numeric(1))) / (3 * nrow(p))
}

study_audit <- function(folds, matches) {
  do.call(rbind, lapply(folds, function(f) {
    results <- lapply(c("candidate", "incumbent"), function(role) {
      a <- f[[role]]
      pred <- a$predictions
      stopifnot(identical(sort(pred$fixture_id, method = "radix"), f$role_ids$assessment))
      rows <- matches[match(pred$fixture_id, matches$match_id), ]
      labels <- phase19_production_class(rows)
      observed <- club_diag_ece(pred, labels)
      stopifnot(abs(observed - f$summary[[paste0(role, "_calibration_error")]]) < 1e-12)
      p <- as.matrix(pred[, c("p_home","p_draw","p_away")])
      c(observed = observed, expected = study_expected_ece(p))
    })
    data.frame(family = f$fold$fold_family, competition = f$fold$assessment_competition_id,
               n = length(f$role_ids$assessment), elo = results[[1]][1], venue = results[[2]][1],
               elo_expected = results[[1]][2], venue_expected = results[[2]][2], row.names = NULL)
  }))
}

study_inputs <- function() {
  src <- club_diag_read_release(".")
  e <- src$bundle$evidence
  stopifnot(identical(src$release_id, "club-v2-722003eeacbcc4875c4fc8dd"),
            identical(e$authority_mode, "production"), identical(e$forecast_domain, "club"),
            identical(e$fixture_authority, FALSE), length(e$fold_results) == 26L)
  generation <- unique(vapply(e$fold_results, function(f) f$fold$accepted_generation_id, ""))
  pointer <- jsonlite::read_json("data/club/history_current.json")
  stopifnot(identical(generation, pointer$accepted_generation_id))
  file <- file.path("data/club/history_generations", generation, "accepted")
  matches <- read.csv(file.path(file, "matches.csv"), colClasses = "character", na.strings = NULL)
  corpus <- read.csv(file.path(file, "corpus_manifest.csv"), colClasses = "character")
  stopifnot(identical(corpus$matches_sha256,
                      phase18_history_table_sha256(matches, c("source_id","source_match_id","match_id"))),
            all(vapply(e$fold_results, function(f) identical(f$fold$corpus_manifest_sha256,
                                                            corpus$manifest_sha256), logical(1))))
  list(folds = e$fold_results, matches = matches, release_id = src$release_id,
       evidence_sha256 = src$evidence_file_sha256, gate = e$decision$gates)
}

study_prior <- function(d, f) {
  # Only the two pre-assessment roles may enter this study. Some other folds'
  # assessment IDs are present in selection, so exclude the complete union.
  reserved <- unique(unlist(lapply(d$folds, function(x) x$role_ids$assessment)))
  ids <- f$role_ids
  stopifnot(!length(intersect(reserved, c(ids$fit, ids$temperature))),
            !anyDuplicated(unlist(ids)))
  read_rows <- function(keys) phase19_production_rows(list(matches=d$matches), keys)
  fit <- read_rows(ids$fit)
  train <- read_rows(ids$temperature)
  test <- read_rows(setdiff(ids$selection, reserved))
  cutoff <- f$fold$training_cutoff_exclusive
  available <- function(x) pmax(x$completion_not_before_utc, x$evidence_available_at_utc)
  stopifnot(all(available(fit) < cutoff),
            all(available(train) < min(phase19_fold_boundary_utc(test))),
            all(available(test) < f$fold$assessment_start_utc),
            !f$fold$held_out_competition_id %in% c(fit$competition_id, train$competition_id, test$competition_id))
  forward <- rbind(train, test)
  rating <- phase19_production_rating(fit, f$tuning$parameters, cutoff, forward)
  predict_role <- function(a) {
    raw <- phase19_production_probabilities(a$fit$model, a$fit$theta,
                                           rating$forward_difference, a$fit$model_id)
    p <- as.matrix(raw[, c("p_home","p_draw","p_away")])
    source <- a$calibration_source
    stopifnot(identical(sort(source$fixture_id, method="radix"), ids$temperature),
              identical(as.character(source$observed_class),
                        phase19_production_class(train)[match(source$fixture_id,train$match_id)]))
    reference <- as.matrix(source[match(train$match_id, source$fixture_id),
                                  c("p_home_raw","p_draw_raw","p_away_raw")])
    stopifnot(max(abs(p[seq_len(nrow(train)), ] - reference)) < 1e-10)
    p[-seq_len(nrow(train)), , drop = FALSE]
  }
  list(train = f$candidate$calibration_source, test = test, raw = predict_role(f$candidate),
       venue = predict_role(f$incumbent), temperature = f$candidate$calibrator$temperature,
       venue_temperature = f$incumbent$calibrator$temperature)
}

study_temperature <- function(p, temperature) {
  study_check(p)
  stopifnot(length(temperature) == 1, is.finite(temperature), temperature > 0)
  z <- pmax(p, 1e-15)^(1/temperature)
  z / rowSums(z)
}

# Estimate 1X2 rates in strength bands. Shrink towards the temperature-calibrated mean
# with sqrt(n) pseudo-observations per band. Only earlier OOF rows enter.
study_fit_bands <- function(train, temperature, breaks = c(.2, .7), continuous = .1) {
  stopifnot(length(breaks) >= 1, all(breaks > 0 & breaks < 1), !is.unsorted(breaks, strictly=TRUE),
            length(continuous) == 1, continuous >= 0, continuous <= 1)
  p <- as.matrix(train[, c("p_home_raw","p_draw_raw","p_away_raw")])
  q <- study_temperature(p, temperature)
  stopifnot(!anyDuplicated(train$fixture_id), nrow(train) >= 60,
            all(train$observed_class %in% c("home","draw","away")),
            all(train$evidence_role == "inner_out_of_fold"))
  y <- outer(train$observed_class, c("home","draw","away"), "==")
  stopifnot(all(colSums(y) >= 10))
  strength <- p[,1] - p[,3]
  cuts <- unname(quantile(strength, breaks, type = 1))
  band <- findInterval(strength, cuts) + 1L
  rates <- t(vapply(seq_len(length(cuts)+1L), function(k) {
    keep <- band == k
    n <- sum(keep)
    if (n < 10) stop("Insufficient independent support per strength band")
    (colSums(y[keep,,drop=FALSE]) + sqrt(n) * colMeans(q[keep,,drop=FALSE])) / (n + sqrt(n))
  }, numeric(3)))
  if (any(diff(rates[,1] - rates[,3]) <= 0)) stop("Strength bands are not ordered")
  list(cuts = cuts, rates = rates, temperature = temperature, continuous = continuous,
       diagnostic_only = TRUE, promotion_eligible = FALSE)
}

study_predict_bands <- function(model, p) {
  study_check(p)
  out <- model$rates[findInterval(p[,1] - p[,3], model$cuts) + 1L,,drop=FALSE]
  out <- (1-model$continuous) * out + model$continuous * study_temperature(p, model$temperature)
  colnames(out) <- c("p_home","p_draw","p_away")
  study_check(out)
  out
}

study_compare <- function(prior) {
  # Development only. Only a separately frozen specification can be tested
  # on an independently reviewed assessment set.
  band <- function(cuts, mix = 0) study_predict_bands(
    study_fit_bands(prior$train, prior$temperature, cuts, mix), prior$raw)
  forecasts <- list(venue_raw=prior$venue, elo_raw=prior$raw,
                    five_bands=band(c(.1,.3,.7,.9)),
                    venue_temperature = study_temperature(prior$venue, prior$venue_temperature),
                    elo_temperature = study_temperature(prior$raw, prior$temperature),
                    median = band(.5), thirds = band(c(1/3,2/3)), quarters = band(c(.25,.5,.75)),
                    tails25 = band(c(.25,.75)), tails20 = band(c(.2,.8)),
                    tails10 = band(c(.1,.9)), split_middle = band(c(.1,.5,.9)),
                    tails10_mix25 = band(c(.1,.9),.25), tails10_mix50 = band(c(.1,.9),.5),
                    tails10_mix10 = band(c(.1,.9),.1), proposed = band(c(.2,.7),.1))
  for (left in seq(.15,.35,.05)) for (right in seq(.15,.35,.05)) for (w in c(0,.1,.25))
    forecasts[[sprintf("asym_%g_%g_%g",left,right,w)]] <- band(c(left,1-right),w)
  for (tail in unique(c(seq(.1,.35,.025),1/3))) for (w in unique(c(seq(0,.5,.1),.25)))
    forecasts[[sprintf("symmetric_%g_%g",tail,w)]] <- band(c(tail,1-tail),w)
  for (cuts in list(c(.2,.8),c(.25,.75),c(1/3,2/3),c(.1,.3,.7,.9))) {
    base <- band(cuts)
    if (length(cuts)==2) for (mix in c(.1,.25,.5))
      forecasts[[sprintf("blend_%g_%g",cuts[1],mix)]] <- band(cuts,mix)
    for (weight in c(.5,1,2)) {
      w <- 1-exp(-weight*abs(prior$raw[,1]-prior$raw[,3]))
      forecasts[[sprintf("adaptive_%g_%g",cuts[1],weight)]] <- base*(1-w)+prior$raw*w
    }
    if (length(cuts)!=2) next
    for (w in c(0,.1,.25,.5)) {
      x <- prior$raw*w+base*(1-w)
      forecasts[[sprintf("raw_mix_%g_%g",cuts[1],w)]] <- x
      draw <- mean(prior$train$observed_class=="draw")
      x[,c(1,3)] <- x[,c(1,3)]*(1-draw)/(1-x[,2])
      x[,2] <- draw
      forecasts[[sprintf("fixed_draw_%g_%g",cuts[1],w)]] <- x
    }
  }
  labels <- phase19_production_class(prior$test)
  score <- function(idx) {
    do.call(rbind, lapply(names(forecasts), function(name) {
      p <- as.data.frame(forecasts[[name]][idx,,drop=FALSE])
      s <- phase19_production_scores(p, labels[idx])
      data.frame(method=name, n=length(idx), rps=mean(s$rps), brier=mean(s$brier),
                 log_loss=mean(s$log_loss), ece=phase19_production_calibration_error(p, labels[idx]))
    }))
  }
  idx <- seq_along(labels)
  by_league <- split(idx, prior$test$competition_id)
  leagues <- do.call(rbind, lapply(names(by_league), function(id) {
    data.frame(competition=id, score(by_league[[id]]))
  }))
  list(leagues=leagues, pooled=score(idx))
}

study_summary <- function(scores) {
  summary <- aggregate(scores$leagues[c("rps","brier","log_loss","ece")],
                       scores$leagues["method"], mean)
  baseline <- summary[summary$method=="venue_temperature", ]
  summary$ece_delta <- summary$ece - baseline$ece
  summary$rps_delta <- summary$rps - baseline$rps
  pooled <- scores$pooled[match(summary$method,scores$pooled$method), ]
  raw <- pooled[pooled$method=="elo_raw", ]
  summary$prior_brier_change <- pooled$brier/raw$brier-1
  summary$prior_log_loss_change <- pooled$log_loss/raw$log_loss-1
  summary$prior_rps_delta <- pooled$rps-raw$rps
  summary$prior_ece_delta <- pooled$ece-raw$ece
  summary$prior_scores_ok <- with(summary, prior_brier_change <= .01 & prior_log_loss_change <= .01 &
                                   prior_rps_delta <= .015 & prior_ece_delta <= .01)
  summary[grepl("^venue_",summary$method), grep("^prior_",names(summary))] <- NA
  summary
}

study_run <- function() {
  set.seed(20261222)
  d <- study_inputs()
  audit <- study_audit(d$folds, d$matches)
  gate <- subset(d$gate, gate_id == "fixed_bin_calibration_delta")
  stopifnot(nrow(gate) == 1, abs(mean(audit$elo - audit$venue) - gate$value) < 1e-12)
  # One shared chronological window, counted once across the 12 winter-season
  # folds. Norway's calendar differs and its assessed rows are excluded.
  common <- Filter(function(f) f$fold$fold_family == "rolling_origin_league_season" &&
                     f$fold$assessment_season_id == "2025-26", d$folds)
  ref <- common[[1]]
  stopifnot(length(common) == 12, all(vapply(common, function(f)
    identical(f$role_ids[1:3], ref$role_ids[1:3]) &&
    identical(f$candidate$calibrator$temperature, ref$candidate$calibrator$temperature) &&
    identical(f$tuning$parameters, ref$tuning$parameters), logical(1))))
  prior <- study_prior(d, ref)
  scores <- study_compare(prior)
  summary <- study_summary(scores)
  folder <- "outputs/club_model/diagnostics/2026-12-22"
  dir.create(folder, recursive=TRUE, showWarnings=FALSE)
  write.csv(audit, file.path(folder, "released_calibration.csv"), row.names=FALSE)
  keep <- c("venue_temperature","elo_temperature","elo_raw","tails10_mix10","proposed","asym_0.2_0.3_0")
  write.csv(subset(scores$leagues, method %in% keep), file.path(folder, "development_leagues.csv"), row.names=FALSE)
  write.csv(summary, file.path(folder, "development_summary.csv"), row.names=FALSE)
  jsonlite::write_json(list(release_id=d$release_id, evidence_sha256=d$evidence_sha256,
    diagnostic_only=TRUE, promotion_eligible=FALSE, training_rows=nrow(prior$train),
    validation_rows=nrow(prior$test), excluded_assessment_overlap=length(ref$role_ids$selection)-nrow(prior$test),
    development_fold=ref$fold$fold_id, proposed=study_fit_bands(prior$train,prior$temperature)),
    file.path(folder,"study.json"), auto_unbox=TRUE, pretty=TRUE, digits=16)
  print(subset(summary, method %in% keep))
  invisible(summary)
}

if (sys.nframe() == 0L) study_run()
