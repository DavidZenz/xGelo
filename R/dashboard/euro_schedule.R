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
