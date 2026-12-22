#!/usr/bin/env Rscript
# A separate assessment inventory. Never writes to accepted history or a selector.
source("scripts/prepare_club_model_review.R", local=TRUE)
source("scripts/prepare_club_forward_inventory.R", local=TRUE)

forward_parent <- "data/club/production_protocol/review/calibration-2026-12-22"
forward_root <- file.path(forward_parent, "forward")
forward_cache <- "data/club/local_raw/forward-2026-12-22"
forward_read <- function(path) read.csv(path, colClasses="character", na.strings=NULL)
forward_history <- function() {
  pointer <- jsonlite::read_json("data/club/history_current.json")
  stopifnot(pointer$acceptance_state == "accepted")
  file.path("data/club/history_generations", pointer$accepted_generation_id, "accepted/matches.csv")
}

forward_verify_parent <- function() {
  manifest <- file.path(forward_parent, "review_manifest.csv")
  decision <- jsonlite::read_json(file.path(forward_parent, "owner_review.json"))
  stopifnot(identical(decision$decision, "approved"),
            identical(decision$approval_basis, "explicit_owner_decision"),
            identical(decision$review_manifest_sha256, club_review_sha(manifest)),
            identical(decision$review_manifest_sha256,
                      "bf72344ec74bb02ff8d51d4eff250520db38365df886546f3ed2edfa537fc041"))
  files <- forward_read(manifest)
  stopifnot(nrow(files)==24, !anyDuplicated(files$artifact_path),
            all(file.size(files$artifact_path)==as.numeric(files$bytes)),
            all(vapply(files$artifact_path, club_review_sha, "")==files$sha256),
            club_review_sha(forward_history())==
              "346341256c5d5dbe5ccfe85e3173d1fc5e65b832424ad752015a6954e9914d7d")
}

forward_sources <- function(upstream=NULL) {
  forward_verify_parent()
  sources <- forward_read(file.path(forward_parent,"forward_sources.csv"))
  fixtures <- forward_read(file.path(forward_parent,"forward_fixtures.csv"))
  ids <- forward_read(file.path(forward_parent,"forward_identities.csv"))
  sources <- sources[sources$status=="pending",]
  stopifnot(nrow(sources)==10, nrow(ids)==176, !anyDuplicated(ids$normalized_name),
            nrow(fixtures)==498, !anyDuplicated(fixtures[c("competition","source_match_id")]),
            all(fixtures$home_id!=fixtures$away_id), setequal(fixtures$competition,sources$competition))
  for (side in c("home","away")) {
    key <- phase18_normalize_club_name(fixtures[[paste0(side,"_name")]])
    stopifnot(all(ids$proposed_club_id[match(key,ids$normalized_name)]==fixtures[[paste0(side,"_id")]]))
  }
  if (!is.null(upstream)) dir.create(forward_cache, recursive=TRUE, showWarnings=FALSE)
  for (i in seq_len(nrow(sources))) {
    pin <- sources[i,]
    parts <- strsplit(pin$url,"/",fixed=TRUE)[[1]]
    repo <- parts[5]
    relative <- paste(parts[8:length(parts)],collapse="/")
    cached <- file.path(forward_cache,c(paste0(pin$sha256,".txt"),paste0(pin$license_sha256,".md")))
    hashes <- c(pin$sha256,pin$license_sha256)
    if (!is.null(upstream)) {
      checkout <- file.path(upstream,repo)
      stopifnot(identical(system2("git",c("-C",shQuote(checkout),"rev-parse","HEAD"),stdout=TRUE),parts[7]))
      local <- file.path(checkout,c(relative,"LICENSE.md"))
      stopifnot(all(vapply(local,club_review_sha,"")==hashes))
      missing <- !file.exists(cached)
      if (any(missing)) stopifnot(all(file.copy(local[missing],cached[missing])))
    }
    stopifnot(all(vapply(cached,club_review_sha,"")==hashes))
    raw <- phase18_read_openfootball_source(cached[1],
      list(competition_id=pin$competition,season_id="2026-27"),strict=TRUE)
    selected <- phase18_select_openfootball_history(raw,pin$competition)
    f <- fixtures[fixtures$competition==pin$competition,]
    stopifnot(selected$selected_rows_sha256==pin$selected_sha256,
              nrow(selected$rows)==nrow(f), nrow(f)==as.integer(pin$eligible),
              all(f$source_sha256==pin$sha256))
    for (field in c("source_match_id","event_date","home_name","away_name"))
      stopifnot(identical(f[[field]],selected$rows[[field]]))
  }
  data.frame(match_id=paste("forward",fixtures$competition,fixtures$source_match_id,sep="_"),
    competition_id=fixtures$competition, season_id="2026-27", event_date=fixtures$event_date,
    kickoff_utc="",kickoff_precision="date",home_club_id=fixtures$home_id,
    away_club_id=fixtures$away_id,source_sha256=fixtures$source_sha256,
    source_match_id=fixtures$source_match_id,
    evidence_available_at_utc=sources$commit_utc[match(fixtures$competition,sources$competition)])
}

forward_roles <- function(history, assessment, heldout) {
  comp <- unique(assessment$competition_id)
  stopifnot(length(comp)==1, nrow(assessment)>0)
  outer <- min(phase19_fold_boundary_utc(assessment))
  prior <- phase19_fold_eligible_before(history,outer,if (heldout) comp else "")
  at <- phase19_fold_boundary_utc(prior)
  available <- pmax(at,prior$completion_not_before_utc,prior$evidence_available_at_utc)
  reserve <- max(240L,ceiling(nrow(prior)*.20))
  stopifnot(nrow(prior)-reserve>=600)
  preferred <- sort(at,method="radix")[nrow(prior)-reserve+1L]
  candidates <- sort(unique(at[at>=preferred]),method="radix")
  supported <- candidates[vapply(candidates,function(day)
    sum(available<day)>=600 && sum(at>=day)>=240,logical(1))]
  if (!length(supported)) stop("No knowable prior for ",comp)
  cutoff <- supported[1]
  fit <- prior[available<cutoff,]
  calibration <- prior[at>=cutoff,]
  split <- phase19_production_split(calibration)
  start <- min(phase19_fold_boundary_utc(split$later))
  temperature <- split$early[split$early$completion_not_before_utc<start &
                               split$early$evidence_available_at_utc<start,]
  recipe <- phase19_production_recipe()
  classes <- table(factor(phase19_production_class(temperature),c("home","draw","away")))
  stopifnot(nrow(fit)>=recipe$minimum_outer_fit_rows,
            nrow(temperature)>=recipe$minimum_temperature_rows,
            nrow(split$later)>=recipe$minimum_selection_rows,
            all(classes>=recipe$minimum_class_count),
            length(unique(phase19_fold_boundary_utc(temperature)))>=2)
  roles <- lapply(list(fit=fit,temperature=temperature,selection=split$later,assessment=assessment),
    function(x) x[order(x$match_id,method="radix"),,drop=FALSE])
  stopifnot(!anyDuplicated(unlist(lapply(roles,`[[`,"match_id"))))
  family <- if (heldout) "heldout_league_transport" else "rolling_origin_league_season"
  fold <- data.frame(fold_id=paste("forward",family,comp,"2026-27",sep="__"),
    fold_family=family,assessment_competition_id=comp,held_out_competition_id=if(heldout) comp else "",
    training_cutoff_exclusive=cutoff,selection_start=start,assessment_start_utc=outer,
    fit=nrow(fit),temperature=nrow(temperature),selection=nrow(split$later),assessment=nrow(assessment),
    excluded_at_fit_split=nrow(prior)-nrow(fit)-nrow(calibration),
    excluded_at_selection_split=nrow(split$early)-nrow(temperature))
  list(fold=fold,roles=roles)
}

forward_inventory_exact <- function(upstream=NULL) {
  assessment <- forward_sources(upstream)
  history <- forward_read(forward_history())
  stopifnot(nrow(history)==16277, max(history$event_date)<min(assessment$event_date),
            !any(assessment$match_id %in% history$match_id))
  folds <- list()
  for (comp in sort(unique(assessment$competition_id),method="radix")) {
    for (heldout in c(FALSE,TRUE)) {
      item <- forward_roles(history,assessment[assessment$competition_id==comp,],heldout)
      folds[[item$fold$fold_id]] <- item
    }
  }
  folds
}

forward_write <- function(folds,dest) {
  dir.create(dest,recursive=TRUE,showWarnings=FALSE)
  registry <- do.call(rbind,lapply(folds,`[[`,"fold"))
  inventory <- do.call(rbind,lapply(folds,function(x)
    do.call(rbind,lapply(names(x$roles),function(role) {
      rows <- x$roles[[role]]
      data.frame(fold_id=x$fold$fold_id,role=role,fixture_count=nrow(rows),
        first_match=min(rows$event_date),last_match=max(rows$event_date),
        latest_evidence=max(rows$evidence_available_at_utc),
        fixture_ids=paste(rows$match_id,collapse="|"))
    }))))
  stopifnot(nrow(registry)==20,nrow(inventory)==80,sum(registry$assessment)==996)
  write.csv(registry,file.path(dest,"fold_registry.csv"),row.names=FALSE)
  con <- gzfile(file.path(dest,"role_inventory.csv.gz"),"wt")
  tryCatch(write.csv(inventory,con,row.names=FALSE),finally=close(con))
  index <- unique(do.call(rbind,lapply(folds,function(x)x$roles$assessment)))
  stopifnot(nrow(index)==498)
  write.csv(index,file.path(dest,"assessment_index.csv"),row.names=FALSE)
}

if (sys.nframe()==0L) {
  set.seed(19)
  args <- commandArgs(trailingOnly=TRUE)
  if (file.exists(file.path(forward_root,"review_manifest.csv"))) stop("Inventory sealed. Use the verifier.")
  forward_write(forward_inventory_exact(if(length(args)) args[[1]] else NULL),forward_root)
}
