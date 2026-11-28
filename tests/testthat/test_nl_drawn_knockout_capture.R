library(testthat)

nl_draw_root <- normalizePath(if (basename(getwd()) == "testthat") "../.." else ".")
nl_draw_api <- new.env(parent = globalenv())
for (file in c("source_contracts", "publication_hashes", "uefa_nations_league_rules",
               "uefa_nations_league_adapter", "nl_stage_capture_refresh", "uefa_nations_league_simulation"))
  sys.source(file.path(nl_draw_root, "R/competition", paste0(file, ".R")), nl_draw_api)

nl_draw_fixture <- function() {
  draw <- read.csv(file.path(nl_draw_root, "data/competition/rules/nl_2026_27_semifinal_draw.csv"))
  home <- c(draw$home_team_id, paste0("team_b", 1:4), paste0("team_c", 1:4))
  away <- c(draw$away_team_id, paste0("team_a", 1:4), paste0("team_b", 5:8))
  group <- c(paste0("a", 1:4), paste0("b", 1:4), paste0("c", 1:4))
  group_away <- c(paste0("a", c(4,1,2,3)), paste0("a", 1:4), paste0("b", 1:4))
  ids <- as.character(c(draw$first_leg_fixture_id, 101:108))
  matches <- unlist(lapply(seq_len(12L), function(i) lapply(1:2, function(leg) {
    list(id = if (leg == 1L) ids[i] else paste0("9", ids[i]), group = NULL,
      competition = list(id = "2014"), seasonYear = "2027", status = "UPCOMING",
      homeTeam = list(id = if (leg == 1L) home[i] else away[i]),
      awayTeam = list(id = if (leg == 1L) away[i] else home[i]),
      kickOffTime = list(dateTime = if (leg == 1L) "2027-03-25T19:45:00Z" else "2027-03-28T18:45:00Z"),
      round = list(id = "10", metaData = list(type = if (i <= 4L) "QUARTER_FINALS" else "PR_PLAY_OFF")),
      leg = list(number = leg))
  })), recursive = FALSE)
  teams <- c(home, away)
  groups <- unique(data.frame(source_group_id = c(group, group_away),
    league = toupper(substr(c(group, group_away), 1, 1))))
  list(matches = matches, fixtures = data.frame(home_team_id = teams, away_team_id = teams,
    home_uefa_source_team_id = teams, away_uefa_source_team_id = teams, group_id = c(group, group_away)),
    groups = groups, draw = draw, artifact = list(source_url = nl_draw_api$phase14_uefa_nl_matches_url(),
      retrieved_at_utc = "2026-11-28T12:00:00Z", artifact_id = "fixtures", raw_sha256 = strrep("f", 64L)),
    root = nl_draw_root)
}

test_that("the official two-leg draw keeps all three stages and the published semifinal feeder order", {
  x <- nl_draw_fixture()
  rows <- do.call(nl_draw_api$nl_stage_capture_rows, x)
  expect_equal(nrow(rows), 24L)
  expect_equal(as.integer(table(rows$stage_id)), rep(8L, 3))
  expect_true(all(rows$stage_status == "official" & is.na(rows$final_home_goals)))
  qf <- rows[rows$stage_id == "league_a_quarter_final", ]
  first <- qf[qf$leg_number == 1L, ]
  ids <- vapply(seq_len(4), function(i)
    nl_draw_api$uefa_nl_sim_stage_tie_id(first[i, ], "league_a_quarter_final"), character(1))
  resolution <- data.frame(tie_id = rev(ids), winner_team_id = rev(first$away_team_id))
  semi <- nl_draw_api$uefa_nl_sim_drawn_semifinals(qf, resolution)
  expect_identical(semi$team_a, x$draw$away_team_id[c(1, 3)])
  expect_identical(semi$team_b, x$draw$away_team_id[c(2, 4)])
  expect_error(do.call(nl_draw_api$nl_stage_capture_rows, within(x, matches <- matches[-1])),
    "eight legs")
  x$draw$home_team_id[1] <- "team_x"
  expect_error(do.call(nl_draw_api$nl_stage_capture_rows, x), "contradict")
})
