# Group-stage projection for the approved EURO scoring release.
# All stochastic work runs inside the existing Phase 16 seed scope.
euro_draw_scores <- function(row, grid, count) {
  euro_require(nrow(row) == 1L && row$score_support_max == 80L && nrow(grid) == 6561L,
    "incomplete score support")
  euro_validate_score_grid(row, grid)
  p <- uefa_euro_sim_probability_vector(forecast = row)
  grid <- uefa_euro_sim_grid(grid, row$fixture_id, row$score_distribution_id)
  grid <- grid[order(grid$home_goals, grid$away_goals), ]
  outcomes <- uefa_euro_sample_calibrated_outcome(p, n = count)
  draws <- integer(count)
  for (outcome in c("home", "draw", "away")) {
    cells <- which(grid$outcome_class == outcome)
    weights <- grid$probability[cells]
    # sample.int normalizes within the chosen class, exactly the conditional
    # law of uefa_euro_sim_condition_grid, without rebuilding a grid per draw.
    euro_require(length(cells) > 0 && sum(weights) > 0, "missing outcome support")
    at <- which(outcomes == outcome)
    if (length(at)) draws[at] <- cells[sample.int(length(cells), length(at), replace = TRUE, prob = weights)]
  }
  cbind(home = grid$home_goals[draws], away = grid$away_goals[draws])
}

euro_group_scores <- function(fixtures, results, state, n) {
  f <- state$forecasts
  status <- state$forecast_status
  complete <- results$match_status == "completed"
  future <- fixtures$fixture_id[!complete]
  euro_require(all(results$match_status %in% c("completed","scheduled")) &&
    identical(as.character(fixtures$fixture_id), as.character(results$fixture_id)) &&
    all(results$home_team_id == fixtures$home_team_id & results$away_team_id == fixtures$away_team_id) &&
    all(as.logical(results$counts_for_standings) == complete) &&
    !anyDuplicated(status$fixture_id) && setequal(status$fixture_id, fixtures$fixture_id) &&
    setequal(status$fixture_id[status$forecast_status == "available"], future) &&
    !anyDuplicated(f$fixture_id) && setequal(f$fixture_id, future) && !anyDuplicated(f$score_distribution_id),
    "incomplete forecast or result coverage")
  if (any(complete)) {
    expected <- phase14_state_bundle_expected_completed_suppression(status, fixtures, results,
      uefa_euro_edition_id(), data.frame(retrieved_at_utc = state$source_as_of))
    euro_require(setequal(status$fixture_id[expected], fixtures$fixture_id[complete]), "missing completed score evidence")
  }
  grids <- split(state$score_distributions, as.character(state$score_distributions$score_distribution_id))
  euro_require(setequal(names(grids), as.character(f$score_distribution_id)), "unbound score grids")
  home <- away <- matrix(0L, n, nrow(fixtures))
  for (i in seq_len(nrow(fixtures))) {
    if (complete[i]) {
      home[, i] <- as.integer(results$final_home_goals[i])
      away[, i] <- as.integer(results$final_away_goals[i])
    } else {
      row <- f[match(fixtures$fixture_id[i], f$fixture_id), , drop = FALSE]
      score <- euro_draw_scores(row, grids[[as.character(row$score_distribution_id)]], n)
      home[, i] <- score[, 1L]
      away[, i] <- score[, 2L]
    }
  }
  list(home = home, away = away)
}

# Rows are simulations, columns are teams. Order all rows in a single radix
# pass. Lower values sort first. The last criterion must settle every tie.
euro_order_rows <- function(keys) {
  n <- nrow(keys[[1L]])
  k <- ncol(keys[[1L]])
  index <- do.call(order, c(list(rep(seq_len(n), k)), lapply(keys, as.vector), list(method = "radix")))
  result <- matrix(0L, n, k)
  result[index] <- rep(seq_len(k), n)
  result
}

# Article 15. Use only matches inside a points tie and start afresh with
# each smaller tied subset. If the mini-table cannot separate any teams,
# use overall records, discipline and the verified NL interim order.
euro_group_ranks <- function(metrics, h, a, hg, ag, nl_rank) {
  n <- nrow(hg)
  k <- length(nl_rank)
  positions <- matrix(0L, n, k)
  recurse <- function(teams, rows, offset) {
    if (length(teams) == 1L) {
      positions[cbind(rows, teams)] <<- offset + 1L
      return(invisible(NULL))
    }
    mini <- lapply(1:3, function(x) matrix(0L, length(rows), length(teams)))
    for (j in which(h %in% teams & a %in% teams)) {
      hi <- match(h[j], teams)
      ai <- match(a[j], teams)
      x <- hg[rows, j]
      y <- ag[rows, j]
      diff <- x - y
      mini[[1L]][,hi] <- mini[[1L]][,hi] + 3L * (diff > 0) + (diff == 0)
      mini[[1L]][,ai] <- mini[[1L]][,ai] + 3L * (diff < 0) + (diff == 0)
      mini[[2L]][,hi] <- mini[[2L]][,hi] + diff
      mini[[2L]][,ai] <- mini[[2L]][,ai] - diff
      mini[[3L]][,hi] <- mini[[3L]][,hi] + x
      mini[[3L]][,ai] <- mini[[3L]][,ai] + y
    }
    # Finish all three head-to-head criteria against the original tied
    # set before reapplying them to any smaller subset (Article 15.01d).
    # Compress the triplet to the number of strictly lower-ranked teams.
    key <- matrix(0L, length(rows), length(teams))
    for (i in seq_along(teams)) {
      ahead <- mini[[1]] > mini[[1]][, i] |
        (mini[[1]] == mini[[1]][, i] & (mini[[2]] > mini[[2]][, i] |
          (mini[[2]] == mini[[2]][, i] & mini[[3]] > mini[[3]][, i])))
      key <- key + ahead
    }
    same <- rowSums(key) == 0L
    if (any(!same)) partition(teams, rows[!same], offset[!same], key[!same, , drop = FALSE])
    if (any(same)) {
      idx <- rows[same]
      criteria <- lapply(metrics[c("gd","gf","away","wins","away_wins")],
        function(z) -z[idx, teams, drop = FALSE])
      criteria$cards <- metrics$cards[idx, teams, drop = FALSE]
      criteria$nl <- matrix(nl_rank[teams], length(idx), length(teams), byrow = TRUE)
      positions[idx, teams] <<- euro_order_rows(criteria) + offset[same]
    }
    invisible(NULL)
  }
  partition <- function(teams, rows, offset, key) {
    weights <- 2^(seq_along(teams) - 1L)
    for (i in seq_along(teams)) {
      tie <- key == key[, i]
      # First member processes the entire subset once.
      active <- if (i == 1L) rep(TRUE, length(rows)) else rowSums(tie[, seq_len(i-1L), drop = FALSE]) == 0L
      mask <- rowSums(sweep(tie, 2L, weights, "*"))
      before <- rowSums(key > key[, i])
      for (code in unique(mask[active])) {
        take <- which(active & mask == code)
        recurse(teams[tie[take[1L], ]], rows[take], offset[take] + before[take])
      }
    }
    invisible(NULL)
  }
  partition(seq_len(k), seq_len(n), integer(n), metrics$pts)
  positions
}

euro_match_totals <- function(h, a, hg, ag, cards, k, positions = NULL) {
  empty <- matrix(0, nrow(hg), k)
  pts <- gd <- gf <- away <- wins <- away_wins <- discipline <- empty
  for (j in seq_along(h)) {
    i <- h[j]
    l <- a[j]
    x <- hg[, j]
    y <- ag[, j]
    # Article 23 excludes the fifth-place opponent for each of the top
    # four teams. Fifth-placed teams retain their own full records.
    home_counts <- if (is.null(positions)) TRUE else positions[, l] != 5L
    away_counts <- if (is.null(positions)) TRUE else positions[, i] != 5L
    pts[, i] <- pts[, i] + (3L * (x > y) + (x == y)) * home_counts
    pts[, l] <- pts[, l] + (3L * (x < y) + (x == y)) * away_counts
    gd[, i] <- gd[, i] + (x-y) * home_counts
    gd[, l] <- gd[, l] + (y-x) * away_counts
    gf[, i] <- gf[, i] + x * home_counts
    gf[, l] <- gf[, l] + y * away_counts
    away[, l] <- away[, l] + y * away_counts
    wins[, i] <- wins[, i] + (x > y) * home_counts
    wins[, l] <- wins[, l] + (x < y) * away_counts
    away_wins[, l] <- away_wins[, l] + (x < y) * away_counts
    discipline[, i] <- discipline[, i] + cards[j,1L] * home_counts
    discipline[, l] <- discipline[, l] + cards[j,2L] * away_counts
  }
  list(pts = pts, gd = gd, gf = gf, away = away, wins = wins, away_wins = away_wins, cards = discipline)
}

euro_rank_draws <- function(fixtures, scores, cards, ids, nl_rank) {
  n <- nrow(scores$home)
  k <- length(ids)
  positions <- pts <- gd <- matrix(0L, n, k)
  group <- character(k)
  criteria <- lapply(1:7, function(i) matrix(0, n, k))
  for (g in sort(unique(fixtures$group_id))) {
    j <- which(fixtures$group_id == g)
    members <- sort(unique(c(fixtures$home_team_id[j], fixtures$away_team_id[j])), method = "radix")
    i <- match(members, ids)
    euro_require(length(i) %in% 4:5 && !anyNA(i) && all(group[i] == "") &&
      length(j) == length(i) * (length(i)-1L), "invalid group roster")
    group[i] <- as.character(g)
    h <- match(fixtures$home_team_id[j], members)
    a <- match(fixtures$away_team_id[j], members)
    hg <- scores$home[, j, drop = FALSE]
    ag <- scores$away[, j, drop = FALSE]
    d <- cards[j, , drop = FALSE]
    metrics <- euro_match_totals(h, a, hg, ag, d, length(i))
    positions[, i] <- euro_group_ranks(metrics, h, a, hg, ag, nl_rank[i])
    pts[, i] <- metrics$pts
    gd[, i] <- metrics$gd
    if (length(i) == 5L) metrics <- euro_match_totals(h, a, hg, ag, d, length(i), positions[, i, drop = FALSE])
    for (m in seq_along(criteria)) criteria[[m]][, i] <- if (m == 7L) metrics[[m]] else -metrics[[m]]
  }
  euro_require(all(nzchar(group)) && all(positions > 0L), "incomplete group positions")
  overall <- euro_order_rows(c(list(positions), criteria, list(matrix(nl_rank, n, k, byrow = TRUE))))
  list(group = group, position = positions, points = pts, gd = gd, overall = overall)
}

euro_interim <- function(handoff, ids) {
  h <- uefa_euro_sim_normalized_handoff(handoff)
  euro_require(isTRUE(h$valid), paste("NL eligibility unavailable", h$reason))
  check <- uefa_euro_validate_nl_eligibility_handoff(h$projection, required_team_ids = ids)
  rank <- check$projection
  euro_require(isTRUE(check$valid) && setequal(rank$team_id, ids) &&
    setequal(rank$interim_overall_rank, seq_along(ids)) && all(rank$ranking_status == "ready") &&
    all(as.numeric(rank$probability) == 1), "NL interim ranking is not settled")
  rank$ordering_status <- rank$ranking_status
  rank$interim_rank <- rank$interim_overall_rank
  priority <- uefa_euro_priority_capture(rank, rank, 1L)
  euro_require(setequal(priority$expected_queue_position, seq_along(ids)), "NL priority queue incomplete")
  list(rank = rank$interim_rank[match(ids, rank$team_id)],
       queue = match(priority$team_id[order(priority$expected_queue_position)], ids),
       manifest = check$source_manifest_sha256)
}

euro_hosts <- function() c("team_eng", "team_republic_of_ireland", "team_scotland", "team_wal")

# Every possible assignment of the lower pots to paths. Fix the top seeds'
# path labels, which are exchangeable. Cache legal choices by host positions.
euro_draw_options <- function(places) {
  permute <- function(pool) {
    if (length(pool) == 1L) return(matrix(pool, 1L))
    do.call(rbind, lapply(pool, function(i) cbind(i, permute(setdiff(pool, i)))))
  }
  p <- permute(seq_len(places))
  m <- if (places == 4L) 1L else 3L
  choices <- as.matrix(do.call(expand.grid, rep(list(seq_len(nrow(p))), m)))
  entries <- cbind(matrix(seq_len(places), nrow(choices), places, byrow = TRUE),
    do.call(cbind, lapply(seq_len(m), function(i) p[choices[, i], , drop = FALSE] + places * i)))
  path <- t(apply(entries, 1L, order))
  path[] <- (path - 1L) %% places + 1L
  list(entries = entries, path = path)
}

euro_allocate_paths <- function(ranks, ids, interim, topologies) {
  hosts <- match(euro_hosts(), ids)
  ni <- match("team_nir", ids)
  euro_require(!anyNA(c(hosts, ni)) && all(topologies$status == "available") &&
    setequal(topologies$reserved_slots_used, 0:2), "missing hosts or unsupported draw conditions")
  n <- nrow(ranks$overall)
  options <- lapply(2:4, euro_draw_options)
  cache <- new.env(parent = emptyenv())
  reserved <- playoffs <- via_nl <- matrix(FALSE, n, length(ids))
  entrants <- matrix(NA_integer_, n, 12L)
  for (i in seq_len(n)) {
    overall <- ranks$overall[i, ]
    automatic <- which(overall <= 20L)
    available <- hosts[overall[hosts] > 20L]
    slots <- head(available[order(overall[available])], 2L)
    reserved[i, slots] <- TRUE
    format <- match(length(slots), topologies$reserved_slots_used)
    places <- topologies$places[format]
    count <- topologies$entrant_count[format]
    runners <- match(21:24, overall)
    runners <- runners[!runners %in% slots]
    queue <- interim$queue
    priority <- head(queue[!queue %in% c(automatic, slots, runners)], count - length(runners))
    pool <- c(runners, priority[order(interim$rank[priority])])
    euro_require(length(pool) == count && !anyDuplicated(c(automatic, slots, pool)), "duplicate qualification route")
    playoffs[i, pool] <- TRUE
    via_nl[i, priority] <- TRUE
    host_pos <- which(pool %in% hosts)
    ni_pos <- which(pool == ni)
    key <- paste(places, paste(host_pos, collapse = "-"), paste(ni_pos, collapse = ""), sep = ":")
    legal <- cache[[key]]
    if (is.null(legal)) {
      paths <- options[[places - 1L]]$path
      legal <- seq_len(nrow(paths))
      if (length(host_pos) == 2L) legal <- which(paths[,host_pos[1]] != paths[,host_pos[2]])
      if (length(ni_pos) && length(host_pos)) {
        separated <- legal
        for (h in host_pos) separated <- separated[paths[separated, h] != paths[separated, ni_pos]]
        if (length(separated)) legal <- separated
      }
      euro_require(length(legal) > 0L && length(host_pos) <= 2L, "play-off draw constraints cannot be satisfied")
      cache[[key]] <- legal
    }
    selected <- legal[sample.int(length(legal), 1L)]
    entrants[i, seq_len(count)] <- pool[options[[places - 1L]]$entries[selected, ]]
  }
  list(host = reserved, playoff = playoffs, via_nl = via_nl, entrants = entrants)
}

# Internal play-off contexts are not official fixtures. Use a single as-of
# feature boundary just after the accepted capture, never guessed UEFA dates.
euro_pair_forecasts <- function(pair, ids, loaded) {
  root <- loaded$project_root
  key <- paste("euro-context", ids[pair$home], ids[pair$away], sep = "-")
  as_of <- loaded$generated_at_utc
  boundary <- format(nl_elo_time(as_of) + 2, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  matches <- data.frame(edition_id = uefa_euro_edition_id(), fixture_id = key, match_id = key,
    home_team_id = ids[pair$home], away_team_id = ids[pair$away], scheduled_at_utc = boundary,
    confirmed_kickoff_at_utc = boundary, kickoff_confirmed = TRUE, source_status = "UPCOMING", venue = "home")
  prediction <- phase14_build_fixture_forecasts(canonical_matches = matches,
    team_registry = file.path(root, "data/competition/registries/team_identity.csv"),
    resolved_release = loaded$euro_release,
    trusted_release_root = file.path(root, "outputs/releases"),
    national_team_xg_registry = file.path(root, "data/competition/registries/national_team_xg_sources.csv"),
    edition_registry = file.path(root, "data/competition/registries/competition_editions.csv"),
    elo_ratings = loaded$euro_ratings, generated_at_utc = as_of, edition_lifecycle_state = "scheduled")
  f <- prediction$forecasts
  euro_check_score_lineage(f, loaded$euro_release, detailed = TRUE)
  euro_require(nrow(f) == nrow(pair) && !anyDuplicated(f$fixture_id) && setequal(key, f$fixture_id) &&
    all(prediction$fixture_status$forecast_status == "available") &&
    all(f$model_release_id == loaded$model_lineage$model_release_id) &&
    all(f$release_manifest_sha256 == loaded$model_lineage$release_manifest_sha256),
    "incomplete play-off pair coverage or release mismatch")
  nl_elo_validate_forecast_evidence(list(ratings = loaded$euro_ratings), f, matches)
  list(forecasts = f[match(key, f$fixture_id), , drop = FALSE], grids = split(
    prediction$score_distributions, as.character(prediction$score_distributions$score_distribution_id)))
}

euro_playoff_winners <- function(allocation, ids, pair_fn) {
  n <- nrow(allocation$entrants)
  won <- matrix(FALSE, n, length(ids))
  pairs <- new.env(parent = emptyenv())
  sample_margin <- function(home, away) {
    keys <- sprintf("%02d-%02d", home, away)
    groups <- split(seq_along(keys), keys)
    missing <- setdiff(names(groups), ls(pairs))
    for (batch in split(missing, ceiling(seq_along(missing)/100L))) {
      idx <- match(batch, keys)
      prediction <- pair_fn(data.frame(home = home[idx], away = away[idx]))
      for (j in seq_along(batch)) {
        row <- prediction$forecasts[j, , drop = FALSE]
        pairs[[batch[j]]] <- list(row = row, grid = prediction$grids[[row$score_distribution_id]])
      }
    }
    margin <- numeric(length(keys))
    for (key in names(groups)) {
      at <- groups[[key]]
      pair <- pairs[[key]]
      score <- euro_draw_scores(pair$row, pair$grid, length(at))
      margin[at] <- score[, 1L] - score[, 2L]
    }
    margin
  }
  resolve <- function(home, away, two_legs = FALSE) {
    margin <- sample_margin(home, away)
    if (two_legs) margin <- margin - sample_margin(away, home)
    # No extra-time model is registered. Mirror the Phase 16 fair penalty
    # fallback for ties remaining without an observed extra-time score.
    tied <- which(margin == 0)
    if (length(tied)) margin[tied] <- sample(c(-1L, 1L), length(tied), replace = TRUE)
    ifelse(margin > 0, home, away)
  }
  used <- rowSums(allocation$host)
  for (places in 2:4) {
    i <- which(used == (4L - places))
    if (!length(i)) next
    pot <- function(j) as.vector(allocation$entrants[i, (j-1L) * places + seq_len(places), drop = FALSE])
    if (places == 4L) {
      winners <- resolve(pot(1), pot(2), two_legs = TRUE)
    } else {
      first <- resolve(pot(1), pot(4))
      second <- resolve(pot(2), pot(3))
      winners <- resolve(first, second)
    }
    won[cbind(rep(i, places), winners)] <- TRUE
  }
  euro_require(all(rowSums(won) == 4L - used) && !any(won & !allocation$playoff),
    "play-off place conservation failed")
  won
}

euro_path_summary <- function(ids, ranks, allocation, won, loaded, options, interim, conditions) {
  count <- options$simulations
  rules <- uefa_euro_2026_28_rules()
  direct <- ranks$overall <= 20L
  via_host <- allocation$host
  qualified <- direct | via_host | won
  euro_require(all(rowSums(qualified) == 24L) && !any(direct & via_host) &&
    !any((direct | via_host) & allocation$playoff) && all(rowSums(ranks$position == 1L) == 12L),
    "allocation must yield exactly 24 distinct qualifiers")
  lineage <- loaded$model_lineage
  base <- data.frame(team_id = ids, group_id = ranks$group, league = "EURO",
    ruleset_version = rules$ruleset_version, ruleset_sha256 = uefa_euro_ruleset_sha256(rules),
    source_bundle_id = rules$source_bundle_id, source_bundle_sha256 = lineage$source_bundle_sha256,
    model_release_id = lineage$model_release_id, model_data_cutoff = lineage$model_data_cutoff)
  standings <- do.call(rbind, lapply(1:5, function(place) {
    keep <- as.integer(table(ranks$group)[ranks$group]) >= place
    data.frame(base, rank = place, ranking_status = "ready", probability = colMeans(ranks$position == place),
      expected_points = colMeans(ranks$points), expected_goal_difference = colMeans(ranks$gd))[keep, ]
  }))
  frequencies <- vapply(seq_along(ids), function(i) tabulate(ranks$overall[,i], length(ids)), integer(length(ids)))
  populated <- which(frequencies > 0, arr.ind = TRUE)
  rankings <- data.frame(base[populated[,2L], ], ranking_scope = "euro_overall",
    group_position = (populated[,1L]-1L) %/% 12L + 1L, interim_overall_rank = interim$rank[populated[,2L]],
    rank = populated[,1L], ranking_stage = "qualifying_group_stage", ranking_status = "ready",
    probability = frequencies[populated]/count, suppression_reason = "none")
  routes <- list(group_winner = ranks$position == 1L, best_runner_up = direct & ranks$position == 2L,
    host_reserved = via_host, playoff_runner_up = allocation$playoff & !allocation$via_nl,
    playoff_nations_league = allocation$via_nl, playoff_winner = won,
    eliminated = !qualified)
  ledger <- do.call(rbind, lapply(names(routes), function(route) {
    entry <- route %in% c("playoff_runner_up","playoff_nations_league")
    data.frame(base, allocation_id = paste(ids, route, sep = "-"), scenario_id = "all",
      stage = if (entry || route == "playoff_winner") "playoff" else "qualification",
      place_type = route, qualification_status = if (entry) "playoff" else if (route == "eliminated") "eliminated" else "qualified",
      consumes_capacity = !entry && route != "eliminated", qualification_eligibility_status = "resolved",
      probability = colMeans(routes[[route]]), reason = "none",
      tiebreak_evidence_ids = interim$manifest, source_artifact_id = lineage$source_artifact_ids)
  }))
  paths <- do.call(rbind, lapply(c("direct", "host_reserved", "playoff", "via_nl", "playoff_winner", "qualified"),
    function(path) data.frame(base, path_id = path, scenario_id = "all",
      qualification_status = if (path %in% c("playoff","via_nl")) "playoff" else "qualified",
      status = "available", reason = "none", probability = colMeans(switch(path,
        direct = direct, host_reserved = via_host, playoff = allocation$playoff, via_nl = allocation$via_nl,
        playoff_winner = won, qualified = qualified)))))
  hash <- uefa_euro_sim_hash_data(list(standings, rankings, ledger, paths, interim$manifest,
    lineage$state_manifest_sha256, conditions$draw_conditions_sha256, options$seed, count))
  metadata <- data.frame(scenario_id = "all", scenario_status = "resolved",
    draw_policy_id = conditions$draw_conditions_version, draw_policy_sha256 = conditions$draw_conditions_sha256,
    probability_sampling_policy = "calibrated_1x2", scoreline_conditioning_policy = "calibrated_1x2_conditional_score_grid",
    penalty_resolution_policy = "seeded_bernoulli_0.5",
    forecast_status_sha256 = lineage$forecast_status_sha256, forecasts_sha256 = lineage$forecasts_sha256,
    score_distributions_sha256 = lineage$score_distributions_sha256)
  list(status = "available", reason = "none", projection_run_id = paste0("phase16-euro-", substr(hash, 1, 16)),
    simulation_seed = options$seed, simulation_count = count, output_hashes = hash,
    draw_policy_id = conditions$draw_conditions_version, draw_policy_sha256 = conditions$draw_conditions_sha256,
    projected_standings = standings, projected_rankings = rankings, qualification_ledger = ledger,
    team_path_probabilities = paths, simulation_metadata = metadata)
}

euro_project <- function(loaded, validation, options) {
  fixtures <- validation$resources$fixtures
  gate <- uefa_euro_sim_activation_gate(validation, fixtures)
  euro_require(isTRUE(gate$valid) && nrow(fixtures) == 192L, paste("activation failed", gate$reason))
  conditions <- phase16_euro_default_draw_conditions()
  euro_require(isTRUE(validate_euro_draw_conditions(conditions)$valid), "unapproved play-off draw")
  formats <- uefa_euro_playoff_topologies(draw_conditions = conditions)
  ids <- sort(unique(as.character(fixtures$home_team_id)), method = "radix")
  euro_require(length(ids) == 54L && setequal(ids, fixtures$away_team_id), "incomplete group coverage")
  interim <- euro_interim(loaded$nl_handoff, ids)
  state <- loaded$state_bundle
  state$source_as_of <- loaded$generated_at_utc
  # Resolve once per replay, after reordering the input rows. The fitted R
  # objects must never be treated as reversible tables of tournament data.
  loaded$euro_release <- euro_resolve_approved_release(file.path(loaded$project_root, "outputs/releases"))
  euro_check_score_lineage(state$state_manifest, loaded$euro_release)
  euro_require(is.data.frame(state$state_manifest) &&
    all(state$state_manifest$validation_status == "valid") &&
    all(state$state_manifest$source_bundle_sha256 == loaded$source_lineage$source_bundle_sha256) &&
    identical(state$state_manifest_sha256, loaded$model_lineage$state_manifest_sha256) &&
    setequal(ids, loaded$euro_ratings$team_id), "state or ratings lineage incomplete")
  fixtures <- fixtures[order(fixtures$fixture_id, method = "radix"), , drop = FALSE]
  results <- validation$resources$results
  euro_require(!anyDuplicated(results$fixture_id) && setequal(results$fixture_id, fixtures$fixture_id),
    "result coverage mismatch")
  results <- results[match(fixtures$fixture_id, results$fixture_id), , drop = FALSE]
  canonical <- state$canonical_matches[match(fixtures$fixture_id, state$canonical_matches$fixture_id), ]
  euro_require(all(canonical$home_team_id == fixtures$home_team_id &
    canonical$away_team_id == fixtures$away_team_id & canonical$group_id == fixtures$group_id &
    canonical$confirmed_kickoff_at_utc == fixtures$confirmed_kickoff_at_utc), "state fixtures differ from source")
  if (nrow(state$forecasts)) nl_elo_validate_forecast_evidence(list(ratings = loaded$euro_ratings),
    state$forecasts, fixtures)
  cards <- euro_discipline(results, loaded$project_root, state$source_as_of)
  uefa_euro_sim_with_seed(options$seed, function() {
    scores <- euro_group_scores(fixtures, results, state, options$simulations)
    ranks <- euro_rank_draws(fixtures, scores, cards, ids, interim$rank)
    allocated <- euro_allocate_paths(ranks, ids, interim, formats)
    winners <- euro_playoff_winners(allocated, ids, function(pair) euro_pair_forecasts(pair, ids, loaded))
    euro_path_summary(ids, ranks, allocated, winners, loaded, options, interim, conditions)
  })
}
