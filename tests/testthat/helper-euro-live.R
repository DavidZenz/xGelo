# In-memory test inputs only. Never load these helpers from an operator command.
test_euro_draw <- function(root, decided = TRUE, timed = TRUE, reversed = logical(4L)) {
  ids <- utils::read.csv(file.path(root, "data/competition/registries/team_identity.csv"), colClasses = "character")
  fixtures <- euro_draw_inventory(root)
  qf <- utils::read.csv(file.path(root, "data/competition/rules/nl_2026_27_semifinal_draw.csv"), colClasses = "character")
  a <- data.frame(stage_id = "league_a_quarter_final", source_fixture_id = qf$first_leg_fixture_id,
    home_team_id = qf$home_team_id, away_team_id = qf$away_team_id, leg_number = 1L, stage_status = "official")
  b <- a
  b$source_fixture_id <- paste0("test_second_", seq_len(4L))
  b$leg_number <- 2L
  b$home_team_id <- a$away_team_id
  b$away_team_id <- a$home_team_id
  if (decided) {
    a$stage_status <- b$stage_status <- "completed"
    a$final_home_goals <- as.integer(!reversed)
    b$final_home_goals <- as.integer(reversed)
    a$final_away_goals <- b$final_away_goals <- 0L
  }
  capture <- rbind(a, b)
  places <- euro_nl_places(ids, capture)
  replace <- function(key) {
    at <- match(key, places$slot)
    if (decided && !is.na(at)) places$source[at] else key
  }
  team <- function(key) {
    key <- replace(key)
    row <- match(key, ids$uefa_source_team_id)
    placeholder <- is.na(row)
    list(id = key, isPlaceHolder = placeholder, typeIsNational = !placeholder,
      typeTeam = if (placeholder) "PLACEHOLDER" else "NATIONAL",
      teamCode = if (placeholder) "" else ids$uefa_team_code[row],
      internationalName = if (placeholder) places$name[match(key, places$slot)] else ids$uefa_display_name_current[row])
  }
  payload <- lapply(seq_len(nrow(fixtures)), function(i) {
    f <- fixtures[i, ]
    members <- unique(fixtures$home[fixtures$group == f$group])
    date <- as.character(as.Date("2027-03-26") + as.integer(f$matchday) * 7L)
    kickoff <- list(date = date)
    if (timed || i != 1L) kickoff$dateTime <- paste0(date, "T17:00:00Z")
    list(competition = list(id = "3"), seasonYear = "2028", id = f$fixture, status = "UPCOMING",
      competitionPhase = "QUALIFYING", type = "GROUP_STAGE", kickOffTime = kickoff,
      round = list(mode = "GROUP", id = "2002171", competitionId = "3", seasonYear = "2028"),
      matchday = list(roundId = "2002171", sequenceNumber = f$matchday),
      group = list(id = f$group, seasonYear = "2028", competitionId = "3", phase = "QUALIFYING",
        roundId = "2002171", metaData = list(groupName = paste("Group", f$letter)),
        teams = unname(lapply(members, replace))), homeTeam = team(f$home), awayTeam = team(f$away))
  })
  list(payload = payload, identity = ids, capture = capture)
}
