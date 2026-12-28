#!/usr/bin/env Rscript
# Review only. Do not copy outcomes into any model or accepted table.
for (file in c("R/common/phase18_canonical_hash.R", "R/club/identity.R", "R/club/history_contract.R",
               "R/club/history_identity_proposals.R","R/club/history_ingestion.R","R/club/openfootball_parser.R"))
  source(file, local=TRUE)

forward_inventory <- function(upstream) {
  paths <- read.csv("data/club/history_native_file_inventory.csv")$path
  paths <- sub("2025-26", "2026-27", paths[grepl("2025-26", paths) & !grepl("champions-league", paths)])
  dest <- "data/club/production_protocol/review/calibration-2026-12-22"
  dir.create(dest, recursive=TRUE, showWarnings=FALSE)
  hash <- function(path) digest::digest(file=path, algo="sha256", serialize=FALSE)
  pins <- names_list <- fixture_list <- list()
  for (path in paths) {
    parts <- strsplit(path, "/", fixed=TRUE)[[1]]
    repo <- parts[1]
    root <- file.path(upstream,repo)
    git <- function(...) system2("git", c("-C",shQuote(root),...), stdout=TRUE)
    rel <- sub("^[^/]+/", "", path)
    comp <- switch(repo, europe=parts[2], deutschland="germany", espana="spain", repo)
    commit <- git("rev-parse","HEAD")
    stopifnot(length(commit)==1, grepl("^[0-9a-f]{40}$",commit),
              identical(git("remote","get-url","origin"),paste0("https://github.com/openfootball/",repo,".git")))
    for (f in c(rel,"LICENSE.md"))
      stopifnot(identical(git("hash-object",f), git("rev-parse",paste0("HEAD:",f))))
    row <- list(competition_id=comp, season_id="2026-27")
    file <- file.path(root,rel)
    raw <- phase18_read_openfootball_source(file,row,strict=FALSE)
    qa <- attr(raw,"summary")
    valid <- qa$errors == 0 && qa$declared_count_matches && nrow(raw)>0
    selected <- if (valid) phase18_select_openfootball_history(raw,comp) else NULL
    pins[[comp]] <- data.frame(competition=comp, url=paste0("https://github.com/openfootball/",repo,"/blob/",commit,"/",rel),
      commit_utc=format(as.POSIXct(as.numeric(git("log","-1","--format=%ct")),origin="1970-01-01",tz="UTC"),"%Y-%m-%dT%H:%M:%SZ",tz="UTC"),
      sha256=hash(file), license_sha256=hash(file.path(root,"LICENSE.md")), parsed=nrow(raw),
      errors=qa$errors, eligible=if(valid) nrow(selected$rows) else 0L,
      selected_sha256=if(valid) selected$selected_rows_sha256 else "",
      first_date=if(valid && nrow(selected$rows)) min(selected$rows$event_date) else "",
      last_date=if(valid && nrow(selected$rows)) max(selected$rows$event_date) else "",
      status=if(valid) "pending" else "excluded_incomplete_parse")
    if (valid && nrow(selected$rows)) {
      games <- selected$rows
      stopifnot(all(games$event_date >= "2026-07-01"), !anyDuplicated(games$source_match_id),
                !anyDuplicated(games[c("event_date","home_name","away_name")]),
                all(games$event_date <= substr(pins[[comp]]$commit_utc,1,10)))
      names_list[[comp]] <- data.frame(path=path, raw_name=unique(c(games$home_name,games$away_name)))
      fixture_list[[comp]] <- data.frame(competition=comp, source_sha256=hash(file),
        games[c("source_match_id","event_date","home_name","away_name")])
    }
  }
  pins <- do.call(rbind,pins)
  historical <- read.csv("data/club/identity_reviews/historical_owner_review.csv",colClasses="character")
  stopifnot(all(historical$review_state=="approved"))
  existing <- unique(historical[c("club_id","canonical_name","association_code")])
  proposed <- phase18_propose_history_club_identities(do.call(rbind,names_list),existing)$proposals
  # Proposed spelling correspondences only. Never assign new IDs to these
  # aliases without checking the historical club and association together.
  aliases <- c("Aris Thessaloniki"="club_grc_aris_saloniki", Kifisia="club_grc_ae_kifisias",
               OFI="club_grc_ofi_heraklion", PAOK="club_grc_paok_saloniki", Volos="club_grc_volos_nfc",
               "Atiker Konyaspor"="club_tur_konyaspor", "Aytemiz Alanyaspor"="club_tur_alanyaspor")
  normalized <- phase18_normalize_club_name(historical$display_value)
  for (i in seq_len(nrow(proposed))) {
    ids <- unique(historical$club_id[historical$association_code==proposed$association_code[i] &
      normalized==proposed$normalized_name[i]])
    kind <- "existing_normalized_alias"
    if (!length(ids) && proposed$source_name[i] %in% names(aliases)) {
      ids <- aliases[[proposed$source_name[i]]]
      stopifnot(ids %in% existing$club_id[existing$association_code==proposed$association_code[i]])
      kind <- "pending_alias_review"
    }
    if (length(ids)>1) stop("Ambiguous retained club identity")
    if (length(ids)==1) {
      proposed$proposed_club_id[i] <- ids
      proposed$proposed_canonical_name[i] <- existing$canonical_name[match(ids,existing$club_id)]
      proposed$mapping_evidence[i] <- kind
      proposed$existing_canonical_candidates[i] <- ids
    }
  }
  stopifnot(!anyDuplicated(proposed$proposed_club_id), !any(nzchar(proposed$ambiguity)))
  fixtures <- do.call(rbind,fixture_list)
  ids <- function(names) proposed$proposed_club_id[match(phase18_normalize_club_name(names),proposed$normalized_name)]
  fixtures$home_id <- ids(fixtures$home_name)
  fixtures$away_id <- ids(fixtures$away_name)
  stopifnot(!anyNA(fixtures), all(fixtures$home_id != fixtures$away_id),
            nrow(fixtures) == sum(pins$eligible),
            !anyDuplicated(fixtures[c("event_date","home_id","away_id")]))
  write.csv(fixtures,file.path(dest,"forward_fixtures.csv"),row.names=FALSE)
  write.csv(pins,file.path(dest,"forward_sources.csv"),row.names=FALSE)
  write.csv(proposed,file.path(dest,"forward_identities.csv"),row.names=FALSE)
  print(pins[,c("errors","eligible","first_date","last_date")])
  print(table(proposed$mapping_evidence))
  print(subset(proposed, mapping_evidence!="existing_normalized_alias" | nzchar(ambiguity),
               select=c(source_name,proposed_canonical_name,ambiguity)))
}
if(sys.nframe()==0L) forward_inventory(commandArgs(trailingOnly=TRUE)[[1L]])
