# UEFA timelines include player and team-official sanctions. The match feed
# contains dismissals only, so never infer a complete card tally from it.
euro_card_points <- function(events, row) {
  key <- function(x) {
    euro_require(length(x) == 1L && !is.na(x) && nzchar(as.character(x)), "missing timeline identity")
    as.character(x)
  }
  ids <- vapply(events, function(x) key(x$id), character(1))
  types <- vapply(events, function(x) key(x$type), character(1))
  full <- which(types == "FULL_TIME")
  starts <- vapply(events[types == "START_PHASE"], function(x) key(x$phase), character(1))
  euro_require(!anyDuplicated(ids) && all(vapply(events, function(x)
    key(x$matchId) == row$uefa_source_fixture_id, logical(1))) &&
    length(full) == 1L && identical(events[[full]]$timestamp, as.character(row$evidence_completed_at_utc)) &&
    length(starts) == 2L && setequal(starts, c("FIRST_HALF","SECOND_HALF")), "incomplete match timeline")
  teams <- as.character(c(row$home_uefa_source_team_id, row$away_uefa_source_team_id))
  points <- integer(2L)
  sanctions <- which(grepl("CARD|BOOKING|DISMISSAL", types))
  if (!length(sanctions)) return(points)
  people <- vapply(events[sanctions], function(x) key(x$primaryActor$person$id), character(1))
  for (person in unique(people)) {
    at <- sanctions[people == person]
    team <- unique(vapply(events[at], function(x) key(x$primaryActor$team$id), character(1)))
    side <- match(team, teams)
    euro_require(length(side) == 1L && !is.na(side), "discipline team mismatch")
    tally <- switch(paste(sort(types[at], method = "radix"), collapse = "+"),
      YELLOW_CARD = 1L, RED_CARD = 3L, "RED_CARD+YELLOW_CARD" = 4L,
      "RED_YELLOW_CARD+YELLOW_CARD+YELLOW_CARD_SECOND" = 3L, NA_integer_)
    euro_require(!is.na(tally), "ambiguous sanction sequence")
    points[side] <- points[side] + tally
  }
  points
}

euro_card_root <- function(root) file.path(root, "data/competition/rule_inputs", uefa_euro_edition_id(), "events")

euro_event_url <- function(id, offset) {
  euro_require(grepl("^[0-9]{7}$", id), "invalid timeline fixture ID")
  sprintf("https://match.uefa.com/v5/matches/%s/events?filter=ALL&offset=%d&limit=200", id, offset)
}

euro_capture_cards <- function(results, root, fetch_fn) {
  rate <- new.env(parent = emptyenv())
  for (i in which(results$match_status == "completed")) {
    row <- results[i, ]
    id <- as.character(row$uefa_source_fixture_id)
    path <- file.path(euro_card_root(root), paste0(id, ".json"))
    if (file.exists(path)) {
      cached <- tryCatch(euro_read_cards(path, row), error = function(e) NULL)
      if (!is.null(cached)) next
    }
    events <- list()
    pages <- list()
    for (offset in seq(0L, 800L, 200L)) {
      url <- euro_event_url(id, offset)
      response <- fetch_fn(url = url, artifact_type = "results", rate_limit_state = rate,
        validate_payload_fn = function(payload, artifact_type) {
          euro_require(is.list(payload) && length(payload) <= 200L, "invalid UEFA timeline chunk")
        })
      euro_require(identical(response$source_url, url), "timeline origin mismatch")
      page <- jsonlite::fromJSON(rawToChar(response$raw_bytes), simplifyVector = FALSE)
      events <- c(events, page)
      pages[[length(pages) + 1L]] <- list(url = url, raw_sha256 = phase13_source_sha256(response$raw_bytes),
        bytes = jsonlite::base64_enc(response$raw_bytes))
      if (length(page) < 200L) break
    }
    euro_require(length(events) < 1000L, "timeline pagination incomplete")
    euro_card_points(events, row)
    dir.create(dirname(path), showWarnings = FALSE, recursive = TRUE)
    jsonlite::write_json(pages, path, auto_unbox = TRUE)
    euro_read_cards(path, row)
  }
  invisible(TRUE)
}

euro_read_cards <- function(path, row) {
  euro_require(file.exists(path) && !nzchar(Sys.readlink(path)), "missing verified disciplinary evidence")
  pages <- jsonlite::read_json(path, simplifyVector = FALSE)
  euro_require(length(pages) %in% 1:5, "incomplete card capture")
  events <- list()
  for (j in seq_along(pages)) {
    page <- pages[[j]]
    bytes <- jsonlite::base64_dec(page$bytes)
    euro_require(identical(page$url, euro_event_url(row$uefa_source_fixture_id, (j-1L)*200L)) &&
      identical(page$raw_sha256, digest::digest(bytes, algo = "sha256", serialize = FALSE)),
      "unverified timeline capture")
    items <- jsonlite::fromJSON(rawToChar(bytes), simplifyVector = FALSE)
    euro_require(if (j == length(pages)) length(items) < 200L else length(items) == 200L,
      "invalid last event page")
    events <- c(events, items)
  }
  euro_card_points(events, row)
}

euro_discipline <- function(results, root, as_of) {
  # Only completed evidence is counted. No stochastic card model is used.
  points <- matrix(0L, nrow(results), 2L)
  for (i in which(results$match_status == "completed")) {
    euro_require(nl_elo_time(results$evidence_completed_at_utc[i]) <= nl_elo_time(as_of),
      "future disciplinary evidence")
    path <- file.path(euro_card_root(root), paste0(results$uefa_source_fixture_id[i], ".json"))
    points[i, ] <- euro_read_cards(path, results[i, ])
  }
  points
}
