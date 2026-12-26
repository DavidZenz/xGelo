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

test_that("shootouts use the completed aggregate, including when a leg was not drawn", {
  x <- nl_draw_fixture()
  x$artifact$retrieved_at_utc <- "2027-03-29T12:00:00Z"
  for (i in 1:2) {
    x$matches[[i]]$status <- "FINISHED"
    x$matches[[i]]$fullTimeAt <- sub("T.*", "T22:30:00Z", x$matches[[i]]$kickOffTime$dateTime)
    x$matches[[i]]$score <- list(regular = list(home=2L,away=0L), total = list(home=2L,away=0L))
  }
  x$matches[[2]]$score$penalty <- list(home=5L,away=4L)
  rows <- do.call(nl_draw_api$nl_stage_capture_rows, x)
  expect_equal(sum(rows$stage_status == "completed"), 2L)
  expect_equal(sum(rows$penalty_shootout_home_goals == 5L, na.rm=TRUE), 1L)
  bad <- x
  bad$matches[[1]]$score <- list(regular=list(home=1L,away=0L),total=list(home=1L,away=0L))
  expect_error(do.call(nl_draw_api$nl_stage_capture_rows, bad), "tied completed")
  bad <- x
  bad$matches[[2]]$score$penalty$away <- 5L
  expect_error(do.call(nl_draw_api$nl_stage_capture_rows, bad), "winner")
  bad <- x
  bad$matches[[1]]$score$penalty <- list(home=4L,away=3L)
  expect_error(do.call(nl_draw_api$nl_stage_capture_rows, bad), "return fixture")
})

test_that("single-leg finals require the verified winners or losers of the correct ties", {
  x <- nl_draw_fixture()
  x$artifact$retrieved_at_utc <- "2027-06-14T12:00:00Z"
  complete <- function(m,home,away) {
    m$status <- "FINISHED"
    m$fullTimeAt <- sub("T.*", "T22:30:00Z", m$kickOffTime$dateTime)
    m$score <- list(regular=list(home=home,away=away),total=list(home=home,away=away))
    m
  }
  for (i in 1:8) x$matches[[i]] <- complete(x$matches[[i]], as.integer(i %% 2L), 0L)
  single <- function(id,round,a,b,day) {
    m <- x$matches[[1L]]
    m$leg <- NULL
    m$id <- as.character(id)
    m$homeTeam$id <- x$draw$home_team_id[a]
    m$awayTeam$id <- x$draw$home_team_id[b]
    m$round$metaData$type <- round
    m$round$id <- round
    m$kickOffTime$dateTime <- paste0("2027-06-",day,"T18:45:00Z")
    complete(m,2L,1L)
  }
  x$matches[[25L]] <- single(3001,"SEMIFINAL",1,2,"09")
  x$matches[[26L]] <- single(3002,"SEMIFINAL",4,3,"10")
  x$matches[[27L]] <- single(3003,"THIRD_PLAY_OFF",3,2,"13")
  x$matches[[28L]] <- single(3004,"FINAL",1,4,"13")
  rows <- do.call(nl_draw_api$nl_stage_capture_rows,x)
  expect_equal(nrow(rows),28L)
  expect_equal(sum(rows$stage_id == "league_a_semi_final"),2L)
  expect_equal(sum(rows$stage_id == "league_a_final"),1L)
  bad <- x
  bad$matches[[28L]]$homeTeam$id <- x$draw$home_team_id[2L]
  expect_error(do.call(nl_draw_api$nl_stage_capture_rows,bad),"medal match")
  bad <- x
  bad$matches[[25L]]$homeTeam$id <- x$draw$home_team_id[3L]
  expect_error(do.call(nl_draw_api$nl_stage_capture_rows,bad),"contradict")
  x$matches[[2L]]$status <- "UPCOMING"
  expect_error(do.call(nl_draw_api$nl_stage_capture_rows,x),"completed feeder")
})

test_that("a settled interim ranking stays unique across different knockout finishes", {
  ids <- c("team_esp", "team_fra")
  state <- list(group_rankings = list(),
    individual = data.frame(team_id = ids, individual_rank = 1:2, ranking_scope = "individual_league"),
    interim = data.frame(team_id = ids, interim_rank = 1:2))
  capture <- function(finish) nl_draw_api$uefa_nl_sim_rank_capture(list(
    state = state, final_rankings = data.frame(team_id = ids, interim_rank = 1:2,
      final_overall_rank = finish, ranking_stage = "final_overall")))
  metadata <- list(edition_id = "uefa_nations_league_2026_27", projection_run_id = "test",
    simulation_seed = 15017L, rules = nl_draw_api$uefa_nl_2026_27_rules(),
    source_bundle_id = "test", source_bundle_sha256 = strrep("a",64), model_release_id = "test")
  rows <- nl_draw_api$uefa_nl_sim_aggregate_rankings(rbind(capture(1:2), capture(2:1)), 2L, metadata)
  interim <- rows[rows$ranking_scope == "interim_overall", ]
  final <- rows[rows$ranking_scope == "final_overall", ]
  expect_equal(nrow(interim), 2L)
  expect_equal(interim$rank[match(ids,interim$team_id)], 1:2)
  expect_true(all(interim$probability == 1 & is.na(interim$final_overall_rank)))
  expect_equal(nrow(final), 4L)
  expect_true(all(final$probability == 0.5))
})

test_that("a first stage cache accepts only the registered bytes and rolls back on failed read-back", {
  root <- tempfile("nl-first-stage-")
  dir.create(root)
  on.exit(unlink(root, recursive = TRUE), add = TRUE)
  manifest <- read.csv(file.path(nl_draw_root,
    "data/competition/accepted/uefa_nations_league_2026_27/stage_capture_manifest.csv"), stringsAsFactors = FALSE)
  bytes <- charToRaw("verified fixture response")
  manifest$raw_sha256 <- nl_draw_api$phase13_source_sha256(bytes)
  manifest$manifest_sha256 <- nl_draw_api$phase15_uefa_nl_manifest_self_sha256(manifest)
  manifest$row_sha256 <- nl_draw_api$phase15_uefa_nl_capture_row_hash(manifest)
  paths <- list(project_root = root, raw_relative_path = manifest$raw_relative_path,
    capture_relative_path = manifest$capture_relative_path, manifest_path = file.path(root, "manifest.csv"),
    registry_path = file.path(root, "registry.csv"))
  paths$raw_path <- file.path(root, paths$raw_relative_path)
  paths$capture_path <- file.path(root, paths$capture_relative_path)
  dir.create(dirname(paths$capture_path), recursive = TRUE)
  registered <- unlist(paths[c("capture_path", "manifest_path", "registry_path")])
  for (p in registered) writeBin(charToRaw("previous"), p)
  validate <- nl_draw_api$phase15_uefa_nl_validate_stage_capture_registry_contract
  expect_error(validate(manifest, manifest, paths), "raw_relative_path")
  expect_error(validate(manifest, manifest, paths, charToRaw("different")), "raw_relative_path")
  expect_true(validate(manifest, manifest, paths, bytes))

  api <- new.env(parent = globalenv())
  sys.source(file.path(nl_draw_root, "scripts/refresh_nations_league_state.R"), envir = api)
  env <- new.env(parent = nl_draw_api)
  env$phase13_publication_write_csv <- function(rows, path) writeBin(charToRaw("updated"), path)
  env$phase15_uefa_nl_read_stage_capture <- function(root) stop("read-back failed")
  repin <- list(paths = paths, candidate = list(rows = data.frame(), bytes = bytes),
    registry = manifest, manifest = manifest)
  expect_error(api$phase14_refresh_nl_write_stage_capture(env, repin), "read-back failed")
  expect_false(file.exists(paths$raw_path))
  for (p in registered) expect_identical(readBin(p, "raw", 32L), charToRaw("previous"))
  env$phase15_uefa_nl_read_stage_capture <- function(root) validate(manifest, manifest, paths)
  api$phase14_refresh_nl_write_stage_capture(env, repin)
  expect_identical(readBin(paths$raw_path, "raw", 64L), bytes)
})
