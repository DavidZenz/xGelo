# Build the edition's separate knockout capture from the registered fixture
# response. UEFA omits group from knockout matches; the league state retains
# its fixed 156-match inventory.
nl_stage_capture_rows <- function(matches, fixtures, groups, draw, artifact, root) {
  identity <- unique(rbind(
    data.frame(source = fixtures$home_uefa_source_team_id, team = fixtures$home_team_id, group = fixtures$group_id),
    data.frame(source = fixtures$away_uefa_source_team_id, team = fixtures$away_team_id, group = fixtures$group_id)))
  identity$league <- groups$league[match(identity$group, groups$source_group_id)]
  if (anyDuplicated(identity$source) || anyDuplicated(identity$team) || anyNA(identity))
    stop("Nations League group roster cannot identify knockout participants", call. = FALSE)
  qf <- "league_a_quarter_final"
  rows <- lapply(matches, function(match) {
    ids <- c(match$homeTeam$id, match$awayTeam$id)
    teams <- identity[match(ids, identity$source), , drop = FALSE]
    if (nrow(teams) != 2L || anyNA(teams) || anyDuplicated(teams$team))
      stop("Unrecognized Nations League knockout participants", call. = FALSE)
    round_type <- as.character(match$round$metaData$type)
    leagues <- paste(sort(teams$league), collapse = "")
    stage <- if (identical(round_type, "QUARTER_FINALS") && identical(leagues, "AA")) qf else
      if (identical(round_type, "PR_PLAY_OFF") && leagues %in% c("AB", "BC"))
        unname(c(AB = "a_b_playoff", BC = "b_c_playoff")[leagues]) else
          stop("Unrecognized Nations League knockout round or league pairing", call. = FALSE)
    leg <- as.integer(match$leg$number)
    if (length(leg) != 1L || !leg %in% 1:2 || !identical(match$competition$id, "2014") ||
        !identical(match$seasonYear, "2027"))
      stop("Invalid Nations League knockout fixture identity or leg", call. = FALSE)
    slots <- as.character(teams$team)
    if (stage == qf) {
      roles <- if (leg == 1L) c("runner-up", "winner") else c("winner", "runner-up")
      slots <- paste0("A-group-", roles, "-", teams$group)
    }
    # A live, cancelled or postponed leg needs its own projection treatment.
    # Do not model it as an unplayed, confirmed fixture.
    if (!identical(match$status, "UPCOMING") && !identical(match$status, "FINISHED"))
      stop("Unresolved official knockout fixture status: ", match$status, call. = FALSE)
    row <- data.frame(edition_id = phase14_uefa_nl_edition_id(), stage_id = stage,
      round_id = match$round$id, source_fixture_id = match$id, leg_number = leg,
      scheduled_at_utc = match$kickOffTime$dateTime, home_team_id = teams$team[1L],
      away_team_id = teams$team[2L], participant_slot_home = slots[1L], participant_slot_away = slots[2L],
      source_status = match$status, stage_status = if (match$status == "FINISHED") "completed" else "official",
      stringsAsFactors = FALSE)
    if (match$status == "FINISHED") {
      row$completed_at_utc <- phase14_uefa_nl_scalar(match$fullTimeAt, "knockout completion time")
      for (side in c("home", "away")) {
        regulation <- phase14_uefa_nl_optional_goal(match$score$regular[[side]], "regulation score")
        total <- phase14_uefa_nl_optional_goal(match$score$total[[side]], "final score")
        row[[paste0("regulation_", side, "_goals")]] <- regulation
        row[[paste0("final_", side, "_goals")]] <- total
        row[[paste0("extra_time_", side, "_goals")]] <- total - regulation
        row[[paste0("penalty_shootout_", side, "_goals")]] <-
          phase14_uefa_nl_optional_goal(match$score$penalty[[side]], "shootout score")
      }
    }
    for (field in setdiff(phase15_uefa_nl_stage_capture_schema(), names(row))) row[[field]] <- NA_character_
    row
  })
  rows <- do.call(rbind, rows)
  if (anyDuplicated(rows$source_fixture_id) ||
      !identical(as.integer(table(factor(rows$stage_id, levels = c(qf, "a_b_playoff", "b_c_playoff")))), rep(8L, 3L)))
    stop("Nations League draw requires eight legs in each of the three stages", call. = FALSE)
  first <- rows[rows$leg_number == 1L, , drop = FALSE]
  second <- rows[rows$leg_number == 2L, , drop = FALSE]
  tie_key <- function(stage, home, away) paste(stage, home, away, sep = "/")
  first_keys <- tie_key(first$stage_id, first$home_team_id, first$away_team_id)
  second_keys <- tie_key(second$stage_id, second$away_team_id, second$home_team_id)
  if (nrow(first) != 12L || nrow(second) != 12L || anyDuplicated(first_keys) ||
      !setequal(first_keys, second_keys) || anyDuplicated(c(first$home_team_id, first$away_team_id)) ||
      any(first$scheduled_at_utc >= second$scheduled_at_utc[match(first_keys, second_keys)]))
    stop("Official knockout draw has incomplete or conflicting two-leg ties", call. = FALSE)
  qf_first <- first[first$stage_id == qf, , drop = FALSE]
  if (nrow(draw) != 4L || !identical(sort(as.integer(draw$semifinal_slot)), 1:4) ||
      !setequal(draw$first_leg_fixture_id, qf_first$source_fixture_id))
    stop("Official semifinal paths do not cover the current quarter-finals", call. = FALSE)
  slot <- match(qf_first$source_fixture_id, draw$first_leg_fixture_id)
  if (any(qf_first$home_team_id != draw$home_team_id[slot] | qf_first$away_team_id != draw$away_team_id[slot]))
    stop("Official semifinal paths contradict the quarter-final participants", call. = FALSE)
  rows$semifinal_slot <- NA_integer_
  rows$semifinal_draw_source_url <- NA_character_
  for (index in seq_len(nrow(draw))) {
    pair <- rows$stage_id == qf & rows$home_team_id %in% c(draw$home_team_id[index], draw$away_team_id[index])
    rows$semifinal_slot[pair] <- draw$semifinal_slot[index]
    rows$semifinal_draw_source_url[pair] <- draw$draw_source_url[index]
  }
  phase15_uefa_nl_adapt_stage_capture(rows, source_url = artifact$source_url,
    retrieved_at_utc = artifact$retrieved_at_utc, source_artifact_id = artifact$artifact_id,
    raw_sha256 = artifact$raw_sha256, project_root = root)$stage_capture
}

nl_stage_capture_candidate <- function(root, bundle, existing) {
  artifacts <- phase13_publication_read_source_artifacts(root)
  artifact <- artifacts[artifacts$bundle_id == bundle$bundle_id & artifacts$artifact_type == "fixtures", , drop = FALSE]
  if (nrow(artifact) != 1L) stop("Missing unique accepted Nations League fixture artifact", call. = FALSE)
  after_draw <- as.Date(artifact$retrieved_at_utc) > as.Date("2026-11-20")
  if (!identical(artifact$source_url, phase14_uefa_nl_matches_url())) {
    if (after_draw || existing$capture_status == "accepted")
      stop("The official knockout match feed is required after the November draw", call. = FALSE)
    return(NULL)
  }
  path <- phase15_uefa_nl_adapter_path_under_root(root, artifact$relative_local_raw_path)
  bytes <- readBin(path, "raw", file.info(path)$size)
  if (!identical(phase15_uefa_nl_capture_hash(bytes), as.character(artifact$raw_sha256)))
    stop("Registered Nations League match feed raw hash mismatch", call. = FALSE)
  matches <- jsonlite::fromJSON(rawToChar(bytes), simplifyVector = FALSE)
  stages <- Filter(function(match) is.null(match$group), matches)
  if (!length(stages)) {
    if (after_draw || existing$capture_status == "accepted")
      stop("The official knockout match feed is missing drawn fixtures", call. = FALSE)
    return(NULL)
  }
  directory <- file.path(root, "data/competition/accepted", bundle$edition_id)
  read_csv <- function(path) utils::read.csv(path, stringsAsFactors = FALSE)
  draw <- read_csv(file.path(root, "data/competition/rules/nl_2026_27_semifinal_draw.csv"))
  rows <- nl_stage_capture_rows(stages, read_csv(file.path(directory, "fixtures.csv")),
    read_csv(file.path(directory, "groups.csv")), draw, artifact, root)
  list(rows = rows, bytes = bytes, artifact = artifact)
}
