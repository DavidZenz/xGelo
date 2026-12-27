# Offline tests use the real schedule inventory and registry, never a public release.
library(testthat)
set.seed(16017L)
eu_root <- normalizePath(testthat::test_path("..", ".."), mustWork = TRUE)
for (file in c("uefa_euro_rules.R","uefa_euro_adapter.R","uefa_euro_projection.R",
               "uefa_euro_discipline.R","uefa_euro_state.R","nl_forecast_inputs.R","uefa_euro_validation.R")) {
  sys.source(file.path(eu_root,"R/competition",file), envir = environment())
}
sys.source(file.path(eu_root, "tests/testthat/helper-euro-live.R"), envir = environment())
eu_feed <- function(d) euro_match_feed(d$payload, eu_root, d$identity, d$capture)

test_that("a private EURO candidate retains the same verified release in a different workspace", {
  sys.source(file.path(eu_root,"R/release/release_contract.R"), envir = environment())
  releases <- file.path(eu_root,"outputs/releases")
  selected <- phase14_release_read_selector(file.path(releases, "approved_release.csv"), releases)
  release <- list(release_manifest_path = selected$release_manifest_path,
    release_identity = list(release_id = selected$selector$release_id[[1L]],
      manifest_sha256 = selected$manifest_sha256, selector_self_sha256 = selected$selector_self_sha256))
  canonical <- euro_release_lineage(release, selected)
  expect_identical(canonical$release_manifest_path, selected$selector$release_manifest_path[[1L]])
  expect_identical(canonical$release_identity, release$release_identity)
  other <- selected
  other$release_manifest_path <- file.path(tempdir(), canonical$release_manifest_path)
  moved <- release
  moved$release_manifest_path <- other$release_manifest_path
  expect_identical(euro_release_lineage(moved, other), canonical)
  expect_error(euro_release_lineage(release, other), "approved selector")
  for (field in names(release$release_identity)) {
    bad <- release
    bad$release_identity[[field]] <- "changed"
    expect_error(euro_release_lineage(bad, selected), "approved selector")
  }
  selected$selector$release_manifest_path <- "../release_manifest.csv"
  expect_error(euro_release_lineage(release, selected), "approved selector")
})

test_that("a missing kick-off, unresolved qualifier or live result never yields forecast inputs", {
  d <- test_euro_draw(eu_root, decided = FALSE, timed = FALSE)
  f <- eu_feed(d)
  expect_null(f$resources)
  expect_false(f$report$source_ready)
  expect_equal(f$report$registered_teams, 46)
  expect_equal(f$report$conditional_fixtures, 52)
  expect_equal(nrow(f$report$pending_slots), 8)
  expect_equal(length(f$report$missing_utc), 1)
  d <- test_euro_draw(eu_root, decided = TRUE, timed = FALSE)
  expect_null(eu_feed(d)$resources)
  d <- test_euro_draw(eu_root)
  d$payload[[1]]$status <- "LIVE"
  expect_null(eu_feed(d)$resources)
  d$payload[[1]]$status <- "POSTPONED"
  expect_null(eu_feed(d)$resources)
})

test_that("all sixteen legal quarter-final outcomes preserve 54 unique teams and the exact schedule", {
  for (i in 0:15) {
    d <- test_euro_draw(eu_root, reversed = as.logical(intToBits(i)[1:4]))
    if (i %% 2L) d$payload <- rev(d$payload)
    f <- eu_feed(d)
    expect_true(f$report$source_ready)
    expect_equal(nrow(f$resources$fixtures), 192L)
    expect_equal(f$report$registered_teams, 54L)
    expect_equal(sort(as.integer(table(f$resources$fixtures$source_group_id))), rep(c(12,20), each = 6))
    expect_equal(f$resources$fixtures$source_fixture_id, euro_draw_inventory(eu_root)$fixture)
    expect_false(any(f$resources$results$counts_for_form))
  }
})

test_that("a mismatched tie, identity, matchday or group cannot revise a valid draw", {
  good <- test_euro_draw(eu_root)
  d <- good
  d$capture <- test_euro_draw(eu_root, reversed = rep(TRUE,4))$capture
  expect_error(eu_feed(d), "conflicting NL")
  d <- good
  d$payload[[1]]$homeTeam$teamCode <- "XXX"
  expect_error(eu_feed(d), "unregistered team")
  d <- good
  d$payload[[1]]$group$teams <- d$payload[[1]]$group$teams[-1L]
  expect_error(eu_feed(d), "roster")
  d <- good
  d$payload[[1]]$matchday$sequenceNumber <- 0L
  expect_error(eu_feed(d), "matchday")
  d <- good
  d$payload[[1]]$kickOffTime$dateTime <- "2027-04-30T25:30:00Z"
  expect_error(eu_feed(d), "invalid date")
  d <- good
  d$payload[[1]]$id <- d$payload[[2]]$id
  expect_error(eu_feed(d), "duplicate")
  d <- good
  d$payload[[1]]$score <- list(home = 1L)
  expect_error(eu_feed(d), "unplayed fixture")
  d <- good
  d$capture$final_home_goals <- 0L
  expect_error(eu_feed(d), "shootout")
  d$capture$penalty_shootout_away_goals <- ifelse(d$capture$leg_number == 2, 5L, NA_integer_)
  d$capture$penalty_shootout_home_goals <- ifelse(d$capture$leg_number == 2, 4L, NA_integer_)
  expect_true(eu_feed(d)$report$source_ready)
})

test_that("stadium evidence overrides the listed home side only when confirmed", {
  m <- list(homeTeam = list(countryCode="ENG"), awayTeam = list(countryCode="ESP"))
  expect_identical(euro_venue(m), "home")
  m$stadium <- list(countryCode="ESP")
  expect_identical(euro_venue(m), "away")
  m$stadium$countryCode <- "FRA"
  expect_identical(euro_venue(m), "neutral")
  m$homeTeam$countryCode <- NULL
  expect_error(euro_venue(m), "country identifier")
})

test_that("completed evidence is scored only after regulation and full-time checks", {
  d <- test_euro_draw(eu_root)
  m <- d$payload[[1L]]
  m$status <- "FINISHED"
  m$fullTimeAt <- sub("17:00:00", "18:58:00", m$kickOffTime$dateTime)
  m$score <- list(regular = list(home=2L,away=1L),total = list(home=2L,away=1L))
  m$winner <- list(match = list(reason="WIN_REGULAR", team = m$homeTeam))
  d$payload[[1L]] <- m
  results <- eu_feed(d)$resources$results
  expect_equal(sum(results$counts_for_standings), 1)
  expect_identical(results$winner_team_id[1L], m$homeTeam$id)
  d$payload[[1]]$score$total$home <- 3
  expect_error(eu_feed(d), "regulation")
  d$payload[[1]] <- m
  d$payload[[1]]$winner$match$team <- m$awayTeam
  expect_error(eu_feed(d), "winner")
  d$payload[[1]] <- m
  d$payload[[1]]$fullTimeAt <- m$kickOffTime$dateTime
  expect_error(eu_feed(d), "completion")
})

test_that("Article 15 compares all three original head-to-head criteria before reapplying", {
  # A, B and C all finish on seven. A and B have seven head-to-head points.
  # A leads B on goal difference within the three, despite losing the pair.
  ids <- letters[1:4]
  h <- rep(1:4, each=3L)
  a <- c(2,3,4,1,3,4,1,2,4,1,2,3)
  hg <- matrix(c(2,2,1,2,2,0,1,1,2,3,1,1),1L)
  ag <- matrix(c(2,0,3,1,3,2,2,2,0,1,0,1),1L)
  metrics <- euro_match_totals(h,a,hg,ag,matrix(0,12,2),4)
  fast <- euro_group_ranks(metrics,h,a,hg,ag,1:4)
  expect_equal(as.vector(fast), c(2L,3L,4L,1L))
  f <- data.frame(fixture_id=paste0("m",1:12), home_team_id=ids[h], away_team_id=ids[a],
    final_home_goals=as.vector(hg), final_away_goals=as.vector(ag),
    evidence_completed_at_utc="2027-03-26T19:00:00Z", match_status="completed",
    counts_for_standings=TRUE, group_id="A")
  tab <- data.frame(team_id=ids,group_id="A",discipline_points=0,interim_overall_rank=1:4,source_artifact_id="fixtures")
  expect_equal(rank_euro_group(tab,f)$team_id, c("d","a","b","c"))
  set.seed(16017L)
  hg <- matrix(sample(0:3,600,replace=TRUE),50)
  ag <- matrix(sample(0:3,600,replace=TRUE),50)
  metrics <- euro_match_totals(h,a,hg,ag,matrix(0,12,2),4)
  fast <- euro_group_ranks(metrics,h,a,hg,ag,1:4)
  for (i in seq_len(nrow(hg))) {
    f$final_home_goals <- hg[i,]
    f$final_away_goals <- ag[i,]
    expect_equal(rank_euro_group(tab,f)$team_id, ids[order(fast[i,])])
  }
})

test_that("cross-group comparison removes goals and cards against fifth for top four only", {
  x <- euro_match_totals(c(1,1,5),c(5,2,1),matrix(c(7,3,0),1),matrix(c(1,1,1),1),
    matrix(c(1,2,3,1,4,2),3,byrow=TRUE),5, matrix(1:5,1))
  expect_equal(as.vector(x$gf),c(3,1,0,0,1))
  expect_equal(as.vector(x$pts),c(3,0,0,0,0))
  expect_equal(as.vector(x$cards),c(3,1,0,0,6))
})

test_that("all three formats award each open place once and protect the host routes", {
  set.seed(16017L)
  ids <- sort(read.csv(file.path(eu_root,"data/competition/registries/team_identity.csv"))$team_id)
  hosts <- match(euro_hosts(),ids)
  ni <- match("team_nir",ids)
  others <- setdiff(seq_along(ids),c(hosts,ni))
  queue <- c(hosts,ni,others)
  # All hosts direct, one host left, two host places plus two more hosts entering.
  orderings <- list(queue,c(hosts[1:3],others,ni,hosts[4]),c(others[1:20],hosts,ni,others[-(1:20)]))
  ranks <- do.call(rbind,lapply(orderings,order))
  formats <- uefa_euro_playoff_topologies(draw_conditions=phase16_euro_default_draw_conditions())
  r <- euro_allocate_paths(list(overall=ranks),ids,list(queue=queue,rank=order(queue)),formats)
  expect_equal(rowSums(r$host),c(0,1,2))
  expect_equal(rowSums(r$playoff),c(8,12,8))
  expect_false(any(r$host & r$playoff))
  expect_false(any(r$playoff & ranks<=20))
  expect_false(any(r$host[,-hosts]))
  expect_equal(sort(which(r$host[3,])),sort(hosts[1:2]))
  expect_equal(sort(which(r$playoff[3,] & !r$via_nl[3,])),sort(hosts[3:4]))
  expect_setequal(which(r$playoff[3,]),na.omit(r$entrants[3,]))
  expect_equal(length(unique(which(r$entrants[3,] %in% hosts) %% 2)),2)
  for (places in 2:4) {
    cases <- euro_draw_options(places)
    expect_equal(nrow(cases$entries),c(8,216,24)[places-1])
    expect_true(all(apply(cases$entries,1,function(row) setequal(row,seq_along(row)))))
  }
})

test_that("play-off paths use the correct hosts, aggregate both legs and keep scenarios separate", {
  set.seed(16017L)
  play <- euro_playoff_winners
  environment(play) <- environment()
  # Isolate tournament progression from score sampling.
  euro_draw_scores <- function(row, grid, count) {
    stopifnot(identical(row$score_distribution_id,grid$key))
    cbind(home=rep(max(0,grid$margin),count),away=rep(max(0,-grid$margin),count))
  }
  ids <- paste0("team_",1:54)
  entrants <- rbind(c(1:8,rep(NA_integer_,4)),9:20,c(21:28,rep(NA_integer_,4)),
    c(2:1,4:3,6:5,8:7,rep(NA_integer_,4)))
  host <- playoff <- matrix(FALSE,4,length(ids))
  host[c(1,4),53:54] <- TRUE
  host[2,54] <- TRUE
  for (i in 1:4) playoff[i,na.omit(entrants[i,])] <- TRUE

  # In each path the winner of the pot 1 vs pot 4 match hosts the final,
  # even if the unseeded team won away. In two-leg ties both venues count.
  margins <- c(
    "1-7"=-1, "2-8"=1, "3-5"=1, "4-6"=-1, "7-3"=1, "2-6"=-1,
    "9-18"=1, "10-19"=1, "11-20"=-1, "12-15"=1, "13-16"=-1, "14-17"=-1,
    "9-12"=-1, "10-16"=1, "20-17"=1,
    "21-25"=2, "22-26"=1, "23-27"=-1, "24-28"=0,
    "25-21"=1, "26-22"=2, "27-23"=0, "28-24"=-1)
  requested <- character()
  deterministic <- function(pair) {
    key <- paste(pair$home,pair$away,sep="-")
    stopifnot(all(key %in% names(margins)))
    requested <<- c(requested,key)
    rows <- data.frame(score_distribution_id=key)
    grids <- lapply(key,function(k) list(key=k,margin=margins[[k]]))
    list(forecasts=rows,grids=setNames(grids,key))
  }
  won <- play(list(entrants=entrants,host=host,playoff=playoff),ids,deterministic)
  expect_equal(sort(requested),sort(names(margins)))
  expect_equal(which(won[1,]),c(6L,7L))
  expect_equal(which(won[2,]),c(10L,12L,20L))
  expect_equal(which(won[3,]),c(21L,24L,26L,27L))
  expect_identical(won[1,],won[4,])
})

test_that("card data requires all pages, both periods and unambiguous per-person evidence", {
  row <- data.frame(uefa_source_fixture_id="2050944",home_uefa_source_team_id="1",away_uefa_source_team_id="2",
    evidence_completed_at_utc="2027-03-26T19:00:00Z",match_status="completed")
  event <- function(id,type,team=1,person=1,phase="FIRST_HALF")
    list(matchId="2050944",id=id,type=type,phase=phase,timestamp=row$evidence_completed_at_utc,
      primaryActor=list(team=list(id=team),person=list(id=person)))
  events <- list(event(1,"START_PHASE"),event(2,"START_PHASE",phase="SECOND_HALF"),
    event(3,"YELLOW_CARD"),event(4,"YELLOW_CARD_SECOND"),event(5,"RED_YELLOW_CARD"),
    event(6,"RED_CARD",2,3),event(7,"YELLOW_CARD",2,4),event(8,"FULL_TIME"))
  expect_equal(euro_card_points(events,row),c(3L,4L))
  expect_error(euro_card_points(events[-1L],row),"timeline")
  expect_error(euro_card_points(events[-4L],row),"ambiguous")
  expect_error(euro_card_points(c(events,events[3]),row),"timeline")
  expect_error(euro_card_points(c(events,list(event(9,"YELLOW_CARD",7,8))),row),"mismatch")
  root <- tempfile("euro-timeline-")
  dir.create(root)
  expect_error(euro_discipline(row,root,"2027-03-26T18:45:00Z"),"future")
  expect_error(euro_discipline(row,root,"2027-03-26T19:45:00Z"),"missing verified")
  events <- c(events,lapply(9:201,function(i) event(i,"KICK")))
  calls <- 0L
  fetch <- function(url,...) {
    calls <<- calls+1L
    index <- if (grepl("offset=0&",url)) 1:200 else 201
    bytes <- charToRaw(as.character(jsonlite::toJSON(events[index],auto_unbox=TRUE)))
    list(raw_bytes=bytes,source_url=url)
  }
  sys.source(file.path(eu_root,"R/competition/source_contracts.R"),envir=environment())
  capture <- euro_capture_cards
  environment(capture) <- environment()
  capture(row,root,fetch)
  expect_equal(calls,2L)
  expect_equal(as.vector(euro_discipline(row,root,"2027-03-26T19:45:00Z")),c(3L,4L))
  path <- file.path(euro_card_root(root),"2050944.json")
  doc <- jsonlite::read_json(path)
  doc[[1]]$raw_sha256 <- strrep("a",64)
  jsonlite::write_json(doc,path,auto_unbox=TRUE)
  expect_error(euro_read_cards(path,row),"unverified")
  unlink(root,recursive=TRUE)
})

test_that("the sealed grid and unavailable ratings remain hard stops", {
  row <- data.frame(fixture_id="a",primary_probability_view="calibrated_1x2",
    score_support_max=40L,score_support_min=0L,score_cell_count=1681L,raw_tail_mass=1.1e-10)
  grid <- data.frame(raw_tail_mass=rep(1.1e-10,1681L),normalized=TRUE)
  expect_error(euro_draw_scores(row,grid,10L),"support")
  row$score_support_max <- 48L
  row$raw_tail_mass <- 0
  expect_error(euro_draw_scores(row,grid,10L),"support")
  expect_error(euro_verify_receipt(list(),list(),list(),tempfile("missing-replay-")),"replay evidence")
})
