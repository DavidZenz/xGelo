# Official EURO 2028 qualifying group stage. The pinned inventory contains only
# UEFA match, group and participant IDs. Dates, times, scores and resolved teams
# must come from the live response. The display preview is never a model input.
euro_matches_url <- function() {
  "https://match.uefa.com/v5/matches?competitionId=3&seasonYear=2028&roundId=2002171&offset=0&limit=200"
}

euro_require <- function(ok, message) {
  if (!isTRUE(ok)) stop(paste0("EURO qualifying: ", message), call. = FALSE)
}

euro_draw_inventory <- function(root = ".") {
  path <- file.path(root, "data/competition/rules/euro_2028_match_ids.csv")
  euro_require(identical(digest::digest(file = path, algo = "sha256"),
    "48c2e63c1ed6fc3698ec5fe5fd849c19ee1cf358118ee3f0d8a38dd0647fa9c0"),
    "fixture inventory needs review")
  utils::read.csv(path, colClasses = "character", stringsAsFactors = FALSE)
}

# Each UEFA placeholder ID can resolve to exactly one country in a specific
# two-leg tie. Match the first leg, reverse leg and final score evidence.
euro_nl_places <- function(identity, capture) {
  ids <- c("2615187","2615191","2615189","2615192")
  losses <- c("2615188","2615190","2615193","2615194")
  first <- c("2050900","2050903","2050902","2050901")
  home <- c("team_esp","team_nor","team_ned","team_bel")
  away <- c("team_fra","team_eng","team_por","team_deu")
  q <- capture[capture$stage_id == "league_a_quarter_final", , drop = FALSE]
  euro_require(nrow(q) == 8L && !anyDuplicated(q$source_fixture_id), "incomplete NL quarter-finals")
  lookup <- function(id, field) as.character(identity[[field]][match(id, identity$team_id)])
  rows <- lapply(1:4, function(i) {
    a <- q[q$source_fixture_id == first[i], , drop = FALSE]
    b <- q[q$leg_number == 2L & q$home_team_id == away[i] & q$away_team_id == home[i], , drop = FALSE]
    euro_require(nrow(a) == 1L && a$leg_number == 1L && nrow(b) == 1L &&
      a$home_team_id == home[i] && a$away_team_id == away[i], "NL draw mismatch")
    teams <- c(home[i], away[i])
    rank <- rep(NA_character_, 2)
    if (all(c(a$stage_status, b$stage_status) == "completed")) {
      valid <- function(g) is.numeric(g) && length(g) == 4L && all(is.finite(g) & g >= 0 & g == floor(g))
      g <- c(a$final_home_goals, a$final_away_goals, b$final_away_goals, b$final_home_goals)
      euro_require(valid(g), "NL regulation or extra-time scores missing")
      margin <- g[1] + g[3] - g[2] - g[4]
      if (!margin) {
        penalties <- c(b$penalty_shootout_away_goals, b$penalty_shootout_home_goals)
        euro_require(valid(rep(penalties, 2)) && penalties[1] != penalties[2], "NL shootout unresolved")
        margin <- penalties[1] - penalties[2]
      }
      rank <- lookup(if (margin > 0) teams else rev(teams), "uefa_source_team_id")
    }
    data.frame(slot = c(ids[i], losses[i]), tie = first[i], source = rank,
      name = paste(c("Winner", "Defeated team"), paste(lookup(teams, "uefa_team_code"), collapse = " vs ")),
      stringsAsFactors = FALSE)
  })
  do.call(rbind, rows)
}

euro_venue <- function(match) {
  country <- match$stadium$countryCode
  if (is.null(country) || identical(country, "")) return("home")
  euro_require(length(country) == 1L && !is.na(country) && nzchar(country) &&
    length(match$homeTeam$countryCode) == 1L && length(match$awayTeam$countryCode) == 1L,
    "venue lacks a country identifier")
  if (identical(country, match$homeTeam$countryCode)) return("home")
  if (identical(country, match$awayTeam$countryCode)) return("away")
  "neutral"
}

euro_utc <- function(value) {
  if (length(value) != 1L || is.na(value) ||
      !grepl("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]+)?Z$", value)) return(FALSE)
  t <- as.POSIXct(value, format = "%Y-%m-%dT%H:%M:%OSZ", tz = "UTC")
  !is.na(t) && identical(format(t, "%Y-%m-%dT%H:%M:%S", tz = "UTC"), substr(value, 1, 19))
}

euro_match_feed <- function(payload, root = ".", identity = NULL, capture = NULL) {
  inventory <- euro_draw_inventory(root)
  if (is.null(identity)) identity <- utils::read.csv(file.path(root, "data/competition/registries/team_identity.csv"),
    colClasses = "character", stringsAsFactors = FALSE)
  euro_require(!anyDuplicated(identity$team_id) && !anyDuplicated(identity$uefa_source_team_id) &&
    nrow(identity) == 54L && !anyNA(identity[c("team_id","uefa_source_team_id","uefa_team_code")]),
    "identity registry is incomplete or ambiguous")
  if (is.null(capture)) capture <- phase15_uefa_nl_read_stage_capture(project_root = root)$stage_capture
  places <- euro_nl_places(identity, capture)
  euro_require(is.list(payload) && is.null(names(payload)) && length(payload) == nrow(inventory),
    "expected all 192 group fixtures")
  scalar <- function(x) {
    euro_require(is.atomic(x) && length(x) == 1L && !is.na(x) && nzchar(as.character(x)), "missing match field")
    as.character(x)
  }
  ids <- vapply(payload, function(m) scalar(m$id), character(1))
  euro_require(!anyDuplicated(ids) && setequal(ids, inventory$fixture), "missing, duplicate or unrecognized fixture ID")
  payload <- payload[match(inventory$fixture, ids)]
  participant <- function(team, expected) {
    key <- scalar(team$id)
    slot <- match(expected, places$slot)
    if (!is.na(slot)) {
      if (isTRUE(team$isPlaceHolder)) {
        euro_require(key == expected && identical(team$internationalName, places$name[slot]) &&
          identical(team$typeTeam, "PLACEHOLDER"), "conditional slot contradicts the draw")
        return(key)
      }
      expected <- places$source[slot]
    }
    idx <- match(key, identity$uefa_source_team_id)
    euro_require(!is.na(expected) && key == expected && !is.na(idx) && identical(team$isPlaceHolder, FALSE) &&
      isTRUE(team$typeIsNational) && identical(team$typeTeam, "NATIONAL") &&
      identical(team$teamCode, identity$uefa_team_code[idx]), "unregistered team or conflicting NL outcome")
    key
  }
  fixtures <- lapply(seq_along(payload), function(i) {
    m <- payload[[i]]
    g <- m$group
    ref <- inventory[i, ]
    euro_require(scalar(m$competition$id) == "3" && scalar(m$seasonYear) == "2028" &&
      m$competitionPhase == "QUALIFYING" && m$type == "GROUP_STAGE" && m$round$mode == "GROUP" &&
      scalar(m$round$id) == "2002171" && scalar(m$round$seasonYear) == "2028" &&
      scalar(m$round$competitionId) == "3" && scalar(m$matchday$roundId) == "2002171" &&
      scalar(m$matchday$sequenceNumber) == ref$matchday && scalar(g$id) == ref$group &&
      scalar(g$competitionId) == "3" && scalar(g$roundId) == "2002171" && scalar(g$seasonYear) == "2028" &&
      g$phase == "QUALIFYING" && g$metaData$groupName == paste("Group", ref$letter),
      paste("wrong competition, group or matchday for", ref$fixture))
    home <- participant(m$homeTeam, ref$home)
    away <- participant(m$awayTeam, ref$away)
    date <- scalar(m$kickOffTime$date)
    kickoff <- m$kickOffTime$dateTime
    euro_require(grepl("^2027-[0-9]{2}-[0-9]{2}$", date) && !is.na(as.Date(date, "%Y-%m-%d")) &&
      (is.null(kickoff) || (euro_utc(kickoff) && substr(kickoff, 1, 10) == date)), "invalid date or UTC kickoff")
    status <- scalar(m$status)
    euro_require(status %in% c("UPCOMING", "FINISHED", "LIVE", "POSTPONED", "CANCELLED", "ABANDONED"),
      "unsupported UEFA match status")
    if (is.null(kickoff)) kickoff <- NA_character_
    data.frame(source_fixture_id = ref$fixture, scheduled_at_utc = kickoff, status = status,
      home_uefa_source_team_id = home, away_uefa_source_team_id = away,
      home_display_name = scalar(m$homeTeam$internationalName), away_display_name = scalar(m$awayTeam$internationalName),
      source_group_id = ref$group, group_id = ref$group, source_status = status,
      kickoff_confirmed = !is.na(kickoff), confirmed_kickoff_at_utc = kickoff, stringsAsFactors = FALSE)
  })
  fixtures <- do.call(rbind, fixtures)
  home <- fixtures$home_uefa_source_team_id
  away <- fixtures$away_uefa_source_team_id
  roster <- unique(data.frame(group = rep(inventory$group, 2L), team = c(home, away)))
  euro_require(nrow(roster) == 54L && !anyDuplicated(roster$team) &&
    !anyDuplicated(paste(home, away)) && all(home != away), "conflicting participant assignments")
  groups <- unique(inventory[c("group","letter")])
  groups <- groups[order(groups$letter), ]
  for (i in seq_len(nrow(groups))) {
    rows <- which(inventory$group == groups$group[i])
    members <- roster$team[roster$group == groups$group[i]]
    euro_require(length(rows) == length(members) * (length(members) - 1L) &&
      all(vapply(payload[rows], function(m) {
        group <- unlist(m$group$teams, use.names = FALSE)
        !anyDuplicated(group) && setequal(group, members)
      }, logical(1))), "incomplete double round robin or inconsistent UEFA group roster")
  }
  pending <- intersect(places$slot, roster$team)
  unconfirmed <- fixtures$source_fixture_id[!fixtures$kickoff_confirmed]
  unresolved <- fixtures$source_fixture_id[!fixtures$status %in% c("UPCOMING", "FINISHED")]
  report <- list(edition_id = uefa_euro_edition_id(), groups = nrow(groups), fixtures = nrow(fixtures),
    registered_teams = sum(roster$team %in% identity$uefa_source_team_id),
    pending_slots = places[places$slot %in% pending, c("slot","name","tie")],
    conditional_fixtures = sum(home %in% pending | away %in% pending),
    confirmed_utc = sum(fixtures$kickoff_confirmed), missing_utc = sort(unconfirmed),
    unresolved_status = sort(unresolved), source_ready = !length(c(pending, unconfirmed, unresolved)))
  if (!report$source_ready) return(list(report = report, resources = NULL))
  euro_require(setequal(roster$team, identity$uefa_source_team_id), "missing national team")
  groups <- data.frame(source_group_id = groups$group, league = "EURO", display_name = paste("Group", groups$letter),
    stringsAsFactors = FALSE)
  results <- euro_match_results(payload, fixtures)
  status <- data.frame(source_edition_id = uefa_euro_edition_id(),
    competition_status = if (any(fixtures$status == "FINISHED")) "in_progress" else "scheduled")
  standings <- data.frame(source_team_id = character(), source_group_id = character(), position = integer(), points = integer())
  list(report = report, resources = list(fixtures = fixtures, groups = groups, standings = standings,
    results = results, status = status))
}

euro_match_results <- function(payload, fixtures) {
  rows <- lapply(seq_along(payload), function(i) {
    m <- payload[[i]]
    done <- m$status == "FINISHED"
    winner <- NA_character_
    a <- b <- NA_integer_
    at <- NA_character_
    if (done) {
      at <- m$fullTimeAt
      score <- function(side) {
        v <- m$score$regular[[side]]
        euro_require(is.numeric(v) && length(v) == 1L && is.finite(v) && v >= 0 && v == floor(v) &&
          identical(v, m$score$total[[side]]), "missing or contradictory regulation score")
        as.integer(v)
      }
      a <- score("home")
      b <- score("away")
      euro_require(euro_utc(at) && substr(at, 1, 19) > substr(fixtures$scheduled_at_utc[i], 1, 19),
        "invalid completion timestamp")
      if (a != b) winner <- if (a > b) m$homeTeam$id else m$awayTeam$id
      euro_require(if (a == b) {
        identical(m$winner$match$reason, "DRAW") && is.null(m$winner$match$team)
      } else {
        identical(m$winner$match$reason, "WIN_REGULAR") && identical(m$winner$match$team$id, winner)
      }, "winner does not match final score")
    } else {
      euro_require(is.null(m$score) && is.null(m$fullTimeAt) && is.null(m$winner), "unplayed fixture has result evidence")
    }
    data.frame(source_fixture_id = m$id, status = m$status, home_goals = a, away_goals = b,
      source_status = m$status, match_status = if (done) "completed" else "scheduled",
      completion_method = "not_applicable", regulation_home_goals = a, regulation_away_goals = b,
      final_home_goals = a, final_away_goals = b, shootout_home_goals = NA_integer_, shootout_away_goals = NA_integer_,
      winner_team_id = winner, evidence_completed_at_utc = at, counts_for_standings = done, counts_for_form = done,
      stringsAsFactors = FALSE)
  })
  do.call(rbind, rows)
}

euro_capture_feed <- function(root, fetch_fn) {
  url <- euro_matches_url()
  response <- fetch_fn(url = url, artifact_type = "fixtures", max_bytes = 12e6, validate_payload_fn = function(payload, artifact_type) {
    euro_require(is.list(payload) && length(payload) == 192L, "incomplete match collection")
  })
  euro_require(identical(response$source_url, url) && is.raw(response$raw_bytes), "unexpected feed origin")
  payload <- jsonlite::fromJSON(rawToChar(response$raw_bytes), simplifyVector = FALSE)
  feed <- euro_match_feed(payload, root)
  feed$matches <- payload
  feed$report$source_url <- url
  feed$report$retrieved_at_utc <- format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  feed$report$raw_sha256 <- phase13_source_sha256(response$raw_bytes)
  if (isTRUE(feed$report$source_ready)) {
    done <- feed$resources$results$match_status == "completed"
    instant <- function(x) as.POSIXct(x, format = "%Y-%m-%dT%H:%M:%OSZ", tz = "UTC")
    cutoff <- instant(feed$report$retrieved_at_utc)
    euro_require(all(instant(feed$resources$results$evidence_completed_at_utc[done]) <= cutoff) &&
      all(instant(feed$resources$fixtures$scheduled_at_utc[!done]) > cutoff),
      "completed results or scheduled kickoffs contradict capture time")
    types <- names(feed$resources)
    feed$input <- list(edition_id = uefa_euro_edition_id(), resources = feed$resources,
      source_urls = setNames(rep(url, length(types)), types),
      raw_bytes_by_resource = setNames(rep(list(response$raw_bytes), length(types)), types),
      retrieved_at_utc = feed$report$retrieved_at_utc)
  }
  feed
}

euro_source_candidate <- function(feed, acquisition, root) {
  euro_require(isTRUE(feed$report$source_ready) && is.list(feed$input), "draw or UTC schedule incomplete")
  input <- acquisition$phase13_acquire_finalize_input(feed$input, uefa_euro_edition_id())
  bundle <- phase13_capture_structured_bundle(resource_payloads = input$resources, edition_id = input$edition_id,
    bundle_id = uefa_euro_source_bundle_id(), source_urls = input$source_urls,
    retrieved_at_utc = input$retrieved_at_utc, fallback_status = "official",
    parser_commit_sha = phase13_parser_commit_sha(root), project_root = root,
    raw_bytes_by_resource = input$raw_bytes_by_resource)
  candidate <- acquisition$phase13_acquire_enrich_candidate(bundle, source_urls = input$source_urls,
    status_provenance = input$status_provenance, status_contributors = input$status_contributors)
  candidate$manifest <- acquisition$phase13_acquire_source_manifest_table(candidate$bundle, candidate$artifacts)
  validation <- acquisition$phase13_acquire_validate_euro_candidate(candidate, input$edition_id,
    file.path(root, "data/competition/registries"), root)
  euro_require(isTRUE(validation$valid) && identical(validation$activation_status, "active"),
    "activation rejected the official source")
  candidate
}

euro_accept_source <- function(candidate, acquisition, root) {
  id <- uefa_euro_edition_id()
  acquisition$phase13_acquire_publish_refresh(candidate = candidate, edition_id = id, project_root = root,
    output_root = file.path(root, "data/competition/accepted"), raw_root = file.path(root, "data/competition/local_raw"),
    registry_root = file.path(root, "data/competition/registries"),
    refresh_batch_id = acquisition$phase13_acquire_resolve_refresh_batch_id(NULL, id),
    operator = "automation", operator_action = "validated UEFA qualifying collection")
}
