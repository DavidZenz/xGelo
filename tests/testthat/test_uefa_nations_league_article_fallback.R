library(testthat)

nl_article_test_root <- normalizePath(
  file.path(getwd(), if (basename(getwd()) == "testthat") "../.." else "."),
  winslash = "/"
)
source(file.path(nl_article_test_root, "R/competition/source_contracts.R"), local = TRUE)
source(file.path(nl_article_test_root, "R/competition/uefa_nations_league_adapter.R"), local = TRUE)
nl_article_test_payload <- function() {
  team <- function(id) list(id = as.character(id), countryCode = paste0("T", id),
    internationalName = paste("Team", id))
  lapply(seq_len(156L), function(i) list(
    id = as.character(i), seasonYear = "2027", competition = list(id = "2014"),
    round = list(mode = "GROUP", metaData = list(type = "GROUP_STANDINGS")),
    group = list(id = as.character((i - 1L) %% 14L + 1L), metaData = list(groupName = "Group"),
      league = list(metaData = list(leagueName = "A"))),
    homeTeam = team((i - 1L) %% 54L + 1L), awayTeam = team(i %% 54L + 1L),
    kickOffTime = list(dateTime = "2026-11-10T12:00:00Z"),
    status = if (i == 1L) "UPCOMING" else "FINISHED",
    score = if (i == 1L) NULL else list(total = list(home = 2L, away = 1L),
      regular = list(home = 2L, away = 1L))
  ))
}
nl_article_test_baseline <- function(payload) {
  root <- tempfile("nl-article-baseline-")
  resource <- phase14_uefa_nl_adapt_response(payload)$resources
  accepted <- file.path(root, "data/competition/accepted", phase14_uefa_nl_edition_id())
  dir.create(accepted, recursive = TRUE)
  for (type in c("fixtures", "results")) {
    rows <- resource[[type]]
    rows$uefa_source_fixture_id <- rows$source_fixture_id
    utils::write.csv(rows, file.path(accepted, paste0(type, ".csv")), row.names = FALSE)
  }
  relative <- file.path("data/competition/local_raw", phase14_uefa_nl_edition_id(),
    phase14_uefa_nl_bundle_id(), "fixtures.json")
  dir.create(dirname(file.path(root, relative)), recursive = TRUE)
  bytes <- charToRaw(as.character(jsonlite::toJSON(payload, auto_unbox = TRUE)))
  writeBin(bytes, file.path(root, relative))
  registry <- file.path(root, "data/competition/registries")
  dir.create(registry, recursive = TRUE)
  utils::write.csv(data.frame(bundle_id = phase14_uefa_nl_bundle_id(), artifact_type = "fixtures",
    relative_local_raw_path = relative, raw_sha256 = digest::digest(bytes, algo = "sha256", serialize = FALSE)),
    file.path(registry, "source_artifacts.csv"), row.names = FALSE)
  root
}
nl_article_test_html <- function(payload) {
  lines <- vapply(payload, function(match) {
    home <- phase14_uefa_nl_team_display_name(match$homeTeam)
    away <- phase14_uefa_nl_team_display_name(match$awayTeam)
    label <- if (identical(match$status, "FINISHED")) {
      paste(home, match$score$total$home, "-", match$score$total$away, away)
    } else paste(home, "vs", away)
    label <- gsub(" ([0-9]+) - ([0-9]+) ", " \\1-\\2 ", label)
    paste0('<a href="/uefanationsleague/match/', match$id, '/">', label, '</a>')
  }, character(1))
  charToRaw(paste0('<html><h1>2026/27 UEFA Nations League: All the league phase fixtures and results</h1>',
    paste(lines, collapse = "\n"), '</html>'))
}

test_that("article fallback replays exact fixture IDs and score changes", {
  payload <- nl_article_test_payload()
  baseline <- nl_article_test_baseline(payload)
  on.exit(unlink(baseline, recursive = TRUE), add = TRUE)
  article <- nl_article_test_html(payload)
  next_match <- which(vapply(payload, function(match) identical(match$status, "UPCOMING"), logical(1)))[[1L]]
  id <- as.character(payload[[next_match]]$id)
  article <- charToRaw(sub(
    paste0("/match/", id, "/\">([^<]+) vs ([^<]+)"),
    paste0("/match/", id, "/\">\\1 2-1 \\2"), rawToChar(article)
  ))
  input <- phase14_uefa_nl_live_input(
    fetch_fn = function(...) stop("Phase 13 structured URL capture failed for fixtures after 3 attempt(s): DNS"),
    article_fetch_fn = function(url) list(raw_bytes = article, source_url = url),
    project_root = baseline
  )
  expect_identical(input$official_endpoint, phase14_uefa_nl_article_url())
  expect_equal(nrow(input$resources$fixtures), 156L)
  expect_equal(sum(input$resources$results$match_status == "completed"),
    sum(vapply(payload, function(match) identical(match$status, "FINISHED"), logical(1))) + 1L)
  replay <- phase14_uefa_nl_adapt_raw_bytes(input$raw_bytes_by_resource$results, "results")
  expect_identical(replay, input$resources$results)
})

test_that("article fallback rejects incomplete coverage and score regression", {
  payload <- nl_article_test_payload()
  baseline <- nl_article_test_baseline(payload)
  on.exit(unlink(baseline, recursive = TRUE), add = TRUE)
  article <- rawToChar(nl_article_test_html(payload))
  article <- sub('<a href="/uefanationsleague/match/[0-9]+/">[^<]+</a>', "", article)
  expect_error(phase14_uefa_nl_overlay_article(payload, charToRaw(article)), "exact accepted fixture IDs")
  finished <- which(vapply(payload, function(match) identical(match$status, "FINISHED"), logical(1)))[[1L]]
  match <- payload[[finished]]
  article <- rawToChar(nl_article_test_html(payload))
  article <- sub(
    paste0('/match/', match$id, '/">', phase14_uefa_nl_team_display_name(match$homeTeam),
      ' [0-9]+-[0-9]+ ', phase14_uefa_nl_team_display_name(match$awayTeam)),
    paste0('/match/', match$id, '/">', phase14_uefa_nl_team_display_name(match$homeTeam),
      ' vs ', phase14_uefa_nl_team_display_name(match$awayTeam)), article
  )
  expect_error(phase14_uefa_nl_overlay_article(payload, charToRaw(article)), "omits a completed")
  payload[[finished]]$status <- "UPCOMING"
  expect_error(phase14_uefa_nl_validate_against_accepted(payload, baseline),
    "remove an accepted completed result")
})

test_that("a mixed UEFA response retains raw knockout legs outside the complete league schedule", {
  league <- nl_article_test_payload()
  league[[1]]$status <- "FINISHED"
  league[[1]]$score <- league[[2]]$score
  knockout <- league[[1]]
  knockout$group <- NULL
  knockout$id <- "200"
  knockout$status <- "UPCOMING"
  knockout$round <- list(mode = "KNOCK_OUT", competitionId = "2014", seasonYear = "2027",
    metaData = list(type = "QUARTER_FINALS"))
  payload <- c(list(knockout), league)
  bytes <- charToRaw(as.character(jsonlite::toJSON(payload, auto_unbox = TRUE)))
  input <- phase14_uefa_nl_live_input(fetch_fn = function(...) list(payload = payload, raw_bytes = bytes))
  expect_identical(input$raw_bytes_by_resource$fixtures, bytes)
  expect_identical(input$official_counts, c(fixtures = 156L, groups = 14L, teams = 54L))
  expect_equal(sum(input$resources$results$match_status == "completed"), 156L)
  expect_false(knockout$id %in% input$resources$fixtures$source_fixture_id)
  expect_identical(input$resources$status$competition_status, "in_progress")
  expect_identical(phase14_uefa_nl_adapt_raw_bytes(bytes, "fixtures"), input$resources$fixtures)
  expect_identical(phase14_uefa_nl_adapt_response(league)$resources$status$competition_status, "in_progress")
  expect_error(phase14_uefa_nl_overlay_article(payload, nl_article_test_html(league)), "knockout schedule")
  expect_error(phase14_uefa_nl_adapt_response(payload[-2]), "fixture count")
  unknown <- payload
  unknown[[1]]$round$mode <- NULL
  expect_error(phase14_uefa_nl_adapt_response(unknown), "group ID")
  foreign <- payload
  foreign[[1]]$round$competitionId <- "1920"
  expect_error(phase14_uefa_nl_adapt_response(foreign), "scope")
  duplicate <- payload
  duplicate[[1]]$id <- league[[1]]$id
  expect_error(phase14_uefa_nl_adapt_response(duplicate), "duplicate fixture IDs")
})

test_that("primary schema failure does not invoke the article fallback", {
  article_calls <- 0L
  expect_error(phase14_uefa_nl_live_input(
    fetch_fn = function(...) stop("Phase 13 structured response schema validation failed for fixtures"),
    article_fetch_fn = function(url) { article_calls <<- article_calls + 1L; NULL }
  ), "schema validation failed")
  expect_identical(article_calls, 0L)
})
