# This pinned display snapshot is never a source bundle or a model input.
euro_read_schedule <- function(project_root) {
  path <- file.path(project_root, "tools/euro-2028-fixture-preview/fixtures.json")
  bytes <- phase21_public_file_bytes(path)
  if (!identical(phase21_public_hash(bytes), "9c5a8fa582cc8f4ef26fc8f8eb8ec3019390611379d9d34112c3e68032a2a7d1"))
    stop("EURO schedule changed. Reconcile both UEFA layouts and review the new snapshot before publishing.")
  jsonlite::fromJSON(rawToChar(bytes), simplifyVector = FALSE)
}

euro_validate_schedule <- function(p) {
  x <- p$schedule_preview
  if (!identical(p$edition_id, "uefa_euro_2028_qualifying") ||
      !identical(p$metadata$lifecycle_state, "pre_draw") ||
      !identical(p$metadata$forecast_status, "pre_draw") ||
      !identical(phase21_safe_scalar(p$metadata$simulation_count), "0") ||
      !identical(x$forecasts_enabled, FALSE) ||
      !identical(names(x$groups), LETTERS[1:12]) || length(x$fixtures) != 192L ||
      any(vapply(x$fixtures, function(f) !is.null(f$kickoff_utc), logical(1))))
    stop("EURO schedule requires a complete display-only snapshot with forecasts off")
  invisible(TRUE)
}

euro_render_schedule <- function(payload, registry) {
  euro_validate_schedule(payload)
  x <- payload$schedule_preview
  esc <- phase21_html_escape
  # All fixtures are readable without JavaScript. Filters only narrow the list.
  rows <- vapply(x$fixtures, function(f) {
    day <- as.Date(f$date)
    date <- paste(as.integer(format(day, "%d")), month.abb[as.integer(format(day, "%m"))], "2027")
    paste0('<li class="game" data-group="', esc(f$group), '" data-home="', esc(f$home),
      '" data-away="', esc(f$away), '"><time datetime="', esc(f$date), '">', date,
      ' <small>· ', esc(f$group), ' · MD ', esc(f$matchday), '</small></time>',
      '<strong>', esc(f$home), ' <span>vs</span> ', esc(f$away), '</strong>',
      '<b class="clock">', esc(f$display_kickoff), '</b>',
      if (!is.null(f$note)) paste0('<p class="note">', esc(f$note), '</p>'), '</li>')
  }, character(1))
  groups <- paste0('<option value="', names(x$groups), '">Group ', names(x$groups), '</option>', collapse = "")
  paste0('<!doctype html><html lang="en"><head><meta charset="utf-8">',
    '<meta name="viewport" content="width=device-width, initial-scale=1"><link rel="icon" href="data:,">',
    '<title>EURO 2028 qualifying · Groups and fixtures | xGelo</title>', phase21_ledger_head(),
    '<style>
    *{box-sizing:border-box}body{margin:0;line-height:1.45}main{margin:auto}a{color:var(--xg-acc-dark)}
    header p,footer,details,.guide,time,#count{color:var(--xg-mute);font-size:14px}
    header p{margin:0 0 18px}.panel{padding:18px;border:1px solid var(--xg-line)}
    .controls,#members{display:flex;flex-wrap:wrap;gap:8px;align-items:end}
    label{display:grid;gap:4px;font-size:13px;font-weight:600;min-width:0}
    select{font:inherit;font-size:15px;padding:8px;min-height:44px;background:white;color:var(--xg-ink);
      border:1px solid #8794a8;border-radius:5px;width:100%}
    #members,#games{list-style:none;padding:0}#members li{background:var(--xg-acc-soft);
      color:var(--xg-acc-dark);padding:4px 10px;border-radius:5px;font-size:14px}
    #games{margin:0}.game:not([hidden]){display:grid;grid-template-columns:14rem 1fr auto;
      gap:4px 14px;align-items:baseline;border-top:1px solid var(--xg-line);padding:13px 0}
    .game strong{font-weight:600;overflow-wrap:anywhere}.game span{font-weight:400;color:var(--xg-mute)}
    .clock,time{font-variant-numeric:tabular-nums}.clock{font-family:var(--xg-mono);font-size:14px}
    .note{grid-column:2/-1;margin:0;color:#804804;font-size:14px}.guide{max-width:85ch}
    footer{margin-top:20px}summary{cursor:pointer}dd{margin:0;overflow-wrap:anywhere}
    @media(max-width:720px){.panel{padding:12px}.game:not([hidden]){grid-template-columns:1fr auto}
      .game strong,.note{grid-column:1/-1}.clock{grid-row:1;grid-column:2}label{flex:1 1 11rem}
      .clock,time{font-size:13px}time small{display:block}}
    </style></head><body><div class="xg-topbar">', phase21_competition_navigation(payload$edition_id, registry),
    '<div class="xg-status" data-forecast-state="hold"><div class="xg-kv"><span class="xg-lbl">Status</span>',
    '<b id="dashboard-status" class="xg-state xg-state-hold">Forecasts off</b></div>',
    '<div class="xg-kv"><span class="xg-lbl">UEFA schedule</span><b>17 Dec 2026</b></div>',
    '<p class="xg-state-note">', esc(payload$metadata$forecast_readiness), '</p></div></div>',
    '<main data-route="euro-qualifying"><header><h1>EURO 2028 qualifying</h1>',
    '<p>12 groups · 192 fixtures · March to November 2027</p></header>',
    '<section class="panel" id="fixtures" aria-label="Groups and fixtures">',
    '<div id="filters" hidden><div class="controls"><label>Group<select id="group">',
    '<option value="">All groups</option>', groups, '</select></label>',
    '<label>Team<select id="team"></select></label></div><ul id="members" aria-label="Group members"></ul>',
    '<p id="count" role="status" aria-live="polite"></p></div>',
    '<p class="guide">Times follow UEFA’s printed clock (CET), with the Austrian federation’s update marked below. ',
    'Times are not converted to your time zone. QF means Nations League quarter-final. WIN and DFT identify its winner and defeated team.</p>',
    '<ul id="games">', paste(rows, collapse = ""), '</ul></section>',
    '<footer>Sources · <a href="https://www.uefa.com/euro2028/news/02ac-223e575c25a1-f2bcf1856137-1000--uefa-euro-2028-qualifying-draw-made/">UEFA draw</a>',
    ' · <a href="', esc(x$sources$group$url), '">Fixtures by group</a> · <a href="', esc(x$sources$matchday$url),
    '">Fixtures by matchday</a> · <a href="https://www.oefb.at/oefb/Tickets/Tickets/Ticketinfos">ÖFB kickoff update</a> (checked 21 Dec 2026)</footer>',
    '<details id="source-lineage"><summary>Forecast inputs and publication details</summary><dl>',
    phase17_render_metadata(payload$metadata), '</dl></details>',
    '<details id="data-credits"><summary>Data credits</summary>', esc(phase17_canonical_json(payload$credits)), '</details>',
    '<script id="dashboard-data" type="application/json">', phase21_json_script_escape(rawToChar(phase21_payload_bytes(payload))),
    '</script><script>(()=>{const el=id=>document.getElementById(id);
    const groups=JSON.parse(el("dashboard-data").textContent).schedule_preview.groups;
    const group=el("group"),team=el("team"),games=[...el("games").children];
    function filter(){
      let n=0;
      for(const row of games){
        const f=row.dataset;
        row.hidden=!!((group.value&&group.value!==f.group)||(team.value&&team.value!==f.home&&team.value!==f.away));
        if(!row.hidden)n++;
      }
      el("count").textContent=n+" fixtures"+(team.value?" · "+team.value:"");
    }
    function selectGroup(){
      const members=groups[group.value]||[];
      const choices=group.value?members:Object.values(groups).flat().sort((a,b)=>a.localeCompare(b));
      team.replaceChildren(new Option("All teams",""),...choices.map(t=>new Option(t,t)));
      el("members").replaceChildren(...members.map(t=>{const li=document.createElement("li");li.textContent=t;return li}));
      filter();
    }
    group.addEventListener("change",selectGroup);team.addEventListener("change",filter);
    group.value="L";selectGroup();el("filters").hidden=false;
    })();</script></main>', phase21_national_interface("euro"), '</body></html>')
}

# Only installed, replayed outcomes can reach this branch. These checks are
# repeated against the serialized payload before the existing batch promotion.
euro_validate_active <- function(p, now) {
  m <- p$metadata
  require_euro <- function(ok) if (!isTRUE(ok)) stop("EURO forecasts lack verified active inputs", call. = FALSE)
  checked <- phase21_non_wc_time(m$last_refresh_at_utc)
  hashes <- c("source_bundle_sha256","model_sha256","calibrator_sha256","release_manifest_sha256",
    "forecast_input_sha256","forecast_input_provenance_sha256","forecast_input_state_sha256","outcomes_manifest_sha256")
  require_euro(is.null(p$schedule_preview) && identical(m$production_eligible, TRUE) &&
    identical(m$forecast_status, "available") && identical(m$source_status, "accepted") &&
    m$lifecycle_state %in% c("scheduled","in_progress","complete") && m$simulation_seed == 16017L &&
    m$simulation_count == 10000L && is.finite(now) && is.finite(checked) && checked <= now + 300 &&
    now - checked <= 48 * 3600 && identical(m$freshness_status, "fresh") &&
    all(vapply(hashes, function(k) grepl("^[0-9a-f]{64}$", phase21_safe_scalar(m[[k]])), logical(1))))
  rows <- function(section, n) {
    x <- p$sections[[section]]
    require_euro(identical(x$status, "available") && length(x$rows) == n)
    x$rows
  }
  field <- function(data, k) vapply(data, function(x) phase21_safe_scalar(x[[k]]), character(1))
  groups <- rows("structure", 12L)
  matches <- rows("fixtures", 192L)
  forecasts <- rows("match_forecasts", 192L)
  results <- rows("results", 192L)
  standings <- rows("standings", 54L)
  positions <- rows("projected_outcomes", 246L)
  paths <- rows("progression_probabilities", 324L)
  ids <- field(matches, "fixture_id")
  teams <- field(standings, "team_id")
  require_euro(!anyDuplicated(teams) && !anyDuplicated(ids) &&
    setequal(teams, field(matches, "home_team_id")) && setequal(teams, field(matches, "away_team_id")) &&
    setequal(teams, field(positions, "team_id")) && setequal(teams, field(paths, "team_id")) &&
    setequal(ids, field(forecasts, "fixture_id")) && setequal(ids, field(results, "fixture_id")) &&
    setequal(field(groups, "display_name"), paste("Group", LETTERS[1:12])) &&
    setequal(field(matches, "group_id"), field(groups, "group_id")))
  f <- forecasts[match(ids, field(forecasts, "fixture_id"))]
  r <- results[match(ids, field(results, "fixture_id"))]
  for (i in seq_along(matches)) {
    game <- matches[[i]]
    at <- phase21_non_wc_time(game$confirmed_kickoff_at_utc)
    x <- f[[i]]
    require_euro(isTRUE(game$kickoff_confirmed) && is.finite(at) && game$matchday %in% 1:10 &&
      x$parent_state_manifest_sha256 == m$forecast_input_state_sha256)
    if (game$source_status == "UPCOMING") {
      prob <- as.numeric(unlist(x[c("p_home","p_draw","p_away")]))
      require_euro(r[[i]]$match_status == "scheduled" && at > now && x$forecast_status == "available" &&
        x$primary_probability_view == "calibrated_1x2" && x$model_release_id == m$model_release_id &&
        length(prob) == 3L && all(is.finite(prob) & prob >= 0 & prob <= 1) && abs(sum(prob) - 1) <= 1e-10)
    } else {
      require_euro(game$source_status == "FINISHED" && r[[i]]$match_status == "completed" &&
        x$forecast_status == "unavailable" && x$suppression_reason == "status_ineligible" &&
        !any(nzchar(field(list(x), "p_home"))) && !any(nzchar(field(list(x), "p_draw"))) &&
        !any(nzchar(field(list(x), "p_away"))))
    }
  }
  require_euro(all(field(paths, "state_manifest_sha256") == m$forecast_input_state_sha256) &&
    all(field(paths, "status") == "available") && all(field(paths, "projection_run_id") == m$projection_run_id))
  for (key in c("qualified","direct","host_reserved","playoff","playoff_winner","via_nl")) {
    data <- paths[field(paths, "path_id") == key]
    prob <- as.numeric(field(data, "probability"))
    require_euro(length(data) == 54L && setequal(teams, field(data, "team_id")) &&
      all(is.finite(prob) & prob >= 0 & prob <= 1))
    if (key == "qualified") require_euro(abs(sum(prob) - 24) <= 1e-10)
    if (key == "direct") require_euro(abs(sum(prob) - 20) <= 1e-10)
  }
  invisible(TRUE)
}

euro_render_active <- function(payload, registry) {
  euro_validate_active(payload, phase21_non_wc_time(payload$metadata$generated_at_utc))
  esc <- phase21_html_escape
  # The no-script view uses accepted fixtures only. Probabilities appear
  # after the browser verifies the snapshot clock and every scheduled match.
  rows <- payload$sections$fixtures$rows
  rows <- rows[order(vapply(rows, function(f) f$confirmed_kickoff_at_utc, character(1)))]
  fixtures <- vapply(rows, function(f) paste0("<li>", esc(f$confirmed_kickoff_at_utc),
    " · ", esc(f$home_display_name), " vs ", esc(f$away_display_name), "</li>"), character(1))
  paste0('<!doctype html><html lang="en"><head><meta charset="utf-8">',
    '<meta name="viewport" content="width=device-width, initial-scale=1"><link rel="icon" href="data:,">',
    '<title>EURO 2028 qualifying · Forecasts and fixtures | xGelo</title>', phase21_ledger_head(),
    '</head><body><div class="xg-topbar">', phase21_competition_navigation(payload$edition_id, registry),
    '<div id="dashboard-status">UEFA fixtures</div></div><main data-route="euro-qualifying">',
    '<h1>EURO 2028 qualifying</h1><p>All kick-offs in UTC. The interactive view checks forecast availability.</p>',
    '<ol id="fixtures">', paste(fixtures, collapse = ""), '</ol>',
    '<details id="source-lineage"><summary>Forecast inputs and publication details</summary><dl>',
    phase17_render_metadata(payload$metadata), '</dl></details>',
    '<details id="data-credits"><summary>Data credits</summary>', esc(phase17_canonical_json(payload$credits)), '</details>',
    '<script id="dashboard-data" type="application/json">', phase21_json_script_escape(rawToChar(phase21_payload_bytes(payload))),
    '</script></main>', phase21_national_interface("euro", active = TRUE), '</body></html>')
}
