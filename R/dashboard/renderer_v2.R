# Edition-neutral Phase 21 static renderer.

`%||%` <- function(left, right) if (is.null(left) || !length(left)) right else left

phase21_html_escape <- function(value) {
  value <- if (is.null(value) || !length(value) || length(value) != 1L || is.na(value[[1L]])) "" else as.character(value[[1L]])
  value <- gsub("&", "&amp;", value, fixed = TRUE)
  value <- gsub("<", "&lt;", value, fixed = TRUE)
  value <- gsub(">", "&gt;", value, fixed = TRUE)
  value <- gsub('"', "&quot;", value, fixed = TRUE)
  gsub("'", "&#39;", value, fixed = TRUE)
}

phase21_json_script_escape <- function(value) {
  value <- as.character(value %||% "")
  value <- gsub("&", "\\u0026", value, fixed = TRUE)
  value <- gsub("<", "\\u003c", value, fixed = TRUE)
  value <- gsub(">", "\\u003e", value, fixed = TRUE)
  gsub("</script", "<\\/script", value, fixed = TRUE)
}

phase21_display_scalar <- function(value) {
  if (is.null(value) || !length(value)) return("")
  if (is.list(value)) return(paste(vapply(value, phase21_display_scalar, character(1)), collapse = ", "))
  if (length(value) > 1L) return(phase21_html_escape(paste(as.character(value), collapse = ", ")))
  if (is.na(value[[1L]])) return("")
  phase21_html_escape(as.character(value[[1L]]))
}

phase21_status_label <- function(status) {
  status <- tolower(as.character(status %||% ""))
  labels <- phase21_status_labels()
  if (status %in% names(labels)) unname(labels[[status]]) else tools::toTitleCase(gsub("_", " ", status, fixed = TRUE))
}

phase21_renderer_row_fields <- function(rows) {
  fields <- unique(unlist(lapply(rows, names), use.names = FALSE))
  fields[nzchar(fields)]
}

phase21_render_table <- function(section) {
  rows <- section$rows %||% list()
  if (!length(rows)) return(sprintf('<div class="empty-state" data-status="%s" role="status">%s</div>', phase21_html_escape(section$status), phase21_html_escape(section$reason)))
  fields <- phase21_renderer_row_fields(rows)
  if (!length(fields)) return('<div class="empty-state" data-status="available">Available, but no scalar fields were supplied.</div>')
  header <- paste0("<th scope=\"col\">", vapply(fields, phase21_html_escape, character(1)), "</th>", collapse = "")
  body <- vapply(rows, function(row) {
    cells <- vapply(fields, function(field) paste0("<td>", phase21_display_scalar(row[[field]]), "</td>"), character(1))
    time_field <- intersect(c("Kickoff (UTC)", "kickoff_utc", "scheduled_at_utc"), names(row))
    instant <- if (length(time_field)) phase21_safe_scalar(row[[time_field[[1L]]]]) else ""
    paste0("<tr", if (nzchar(instant)) paste0(' data-kickoff-utc="', phase21_html_escape(instant), '"') else "", ">", paste(cells, collapse = ""), "</tr>")
  }, character(1))
  paste0('<div class="table-scroll"><table><thead><tr>', header, '</tr></thead><tbody>', paste(body, collapse = ""), '</tbody></table></div>')
}

phase21_render_metadata <- function(metadata) {
  preferred <- c("source_status", "freshness_status", "source_as_of_utc", "last_refresh_at_utc", "generated_at_utc", "forecast_status",
                 "forecast_model_quality", "model_release_id", "simulation_count")
  populated <- function(field) length(metadata[[field]]) &&
    any(!is.na(metadata[[field]]) & nzchar(as.character(metadata[[field]])))
  fields <- names(metadata)[vapply(names(metadata), populated, logical(1))]
  rows <- function(selected) vapply(selected, function(field) paste0("<div><dt>",
    phase21_html_escape(gsub("_", " ", tools::toTitleCase(field))), '</dt><dd data-metadata-field="', phase21_html_escape(field), '">',
    phase21_display_scalar(metadata[[field]]), "</dd></div>"), character(1))
  primary <- intersect(preferred, fields)
  details <- setdiff(fields, c(primary, "warnings", "competition_display_name"))
  warnings <- as.character(metadata$warnings %||% character())
  warnings <- warnings[!is.na(warnings) & nzchar(warnings)]
  paste0('<dl class="metadata-grid">', paste(rows(primary), collapse = ""), '</dl>',
    if (length(warnings)) paste0('<p class="section-reason">', phase21_html_escape(paste(warnings, collapse = " ")), '</p>') else "",
    if (length(details)) paste0('<details class="source-details"><summary>Source and model details</summary><dl class="metadata-grid">',
      paste(rows(details), collapse = ""), '</dl></details>') else "")
}

# xGelo "Ledger" identity shared by every non-WC dashboard. All three routes
# receive the brand bar, the standard forecast-state strip and the theme from
# here, so the competitions read the same way whatever renderer built them.

phase21_ledger_font_link <- function() {
  paste0('<link rel="preconnect" href="https://fonts.googleapis.com"><link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>',
    '<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=IBM+Plex+Mono:wght@400;500;600&family=IBM+Plex+Sans:wght@400;500;600;700&display=swap">')
}

phase21_ledger_mark <- function(size = 30L) {
  paste0('<svg class="xg-mark" width="', size, '" height="', size, '" viewBox="0 0 40 40" aria-hidden="true" focusable="false">',
    '<rect x="1" y="1" width="38" height="38" rx="6" fill="#ffffff"/>',
    '<polyline points="7,29 12,29 12,24 18,24 18,26 23,26 23,16 28,16 28,12 33,12" fill="none" stroke="#121722" stroke-width="2.6" stroke-linejoin="round"/>',
    '<circle cx="33" cy="12" r="3.4" fill="#2d5be3"/></svg>')
}

# One of three visitor-facing states, identical across competitions.
phase21_ledger_state <- function(metadata) {
  lifecycle <- tolower(phase21_safe_scalar(metadata$lifecycle_state))
  forecast <- tolower(phase21_safe_scalar(metadata$forecast_status))
  if (identical(lifecycle, "pre_draw") || identical(forecast, "pre_draw"))
    return(list(key = "wait", label = "Awaiting draw", note = "Forecasts start once the official groups and fixtures are accepted."))
  if (lifecycle %in% c("revision_blocked", "blocked") || forecast %in% c("unavailable", "blocked", "suppressed", ""))
    return(list(key = "hold", label = "Results only", note = "Forecasts are on hold; results and tables stay current."))
  list(key = "live", label = "Live forecast", note = "Match and tournament probabilities are published.")
}

phase21_ledger_time_label <- function(value) {
  value <- phase21_safe_scalar(value)
  instant <- suppressWarnings(as.POSIXct(value, format = "%Y-%m-%dT%H:%M:%OSZ", tz = "UTC"))
  if (!nzchar(value) || is.na(instant)) return(value)
  # Month names are fixed so the published page does not depend on the build machine's locale.
  month <- month.abb[[as.integer(format(instant, "%m", tz = "UTC"))]]
  paste0(as.integer(format(instant, "%d", tz = "UTC")), " ", month, format(instant, " %Y, %H:%M UTC", tz = "UTC"))
}

phase21_ledger_status_strip <- function(metadata) {
  state <- phase21_ledger_state(metadata)
  source_as_of <- phase21_safe_scalar(metadata$source_as_of_utc, phase21_safe_scalar(metadata$accepted_data_cutoff_utc, phase21_safe_scalar(metadata$last_refresh_at_utc)))
  item <- function(label, value, attr = "") paste0('<div class="xg-kv"><span class="xg-lbl">', label, '</span><b', attr, '>', value, '</b></div>')
  paste0('<div class="xg-status" data-forecast-state="', state$key, '">',
    '<div class="xg-kv xg-kv-state"><span class="xg-lbl">Status</span><b class="xg-state xg-state-', state$key, '">', phase21_html_escape(state$label), '</b></div>',
    item("Updated", phase21_html_escape(phase21_ledger_time_label(metadata$last_refresh_at_utc))),
    item("Source as of", phase21_html_escape(phase21_ledger_time_label(source_as_of))),
    item("Freshness", phase21_html_escape(metadata$freshness_status %||% "unknown"), ' data-metadata-field="freshness_status"'),
    '<p class="xg-state-note">', phase21_html_escape(state$note), '</p></div>')
}

phase21_competition_navigation <- function(edition_id, registry = phase21_default_edition_registry()) {
  rows <- phase21_enabled_registry(registry)
  links <- vapply(seq_len(nrow(rows)), function(i) paste0('<a href="../',
    phase21_html_escape(rows$route_slug[[i]]), '/"',
    if (identical(rows$edition_id[[i]], edition_id)) ' aria-current="page"' else "", '>',
    phase21_html_escape(rows$display_name[[i]]), '</a>'), character(1))
  paste0('<div class="xg-brandbar"><span class="xg-brand">', phase21_ledger_mark(), '<span class="xg-word">x<em>G</em>elo</span>',
    '<span class="xg-tagline">open-data football forecasts</span></span>',
    '<nav class="competition-navigation" aria-label="Competitions">', paste(links, collapse = ""), '</nav></div>')
}

phase21_competition_navigation_css <- function() {
  paste0(
    # Tokens: ink brand bar, paper ground, one signal blue that also scales probabilities.
    ':root{--xg-bg:#f6f7f9;--xg-panel:#ffffff;--xg-ink:#121722;--xg-mute:#5b6577;--xg-line:#e2e5eb;--xg-acc:#2d5be3;--xg-acc-dark:#1d3fae;--xg-acc-soft:#eaf0fd;',
    '--xg-neg:#cf3f35;--xg-neg-soft:#fbeceb;--xg-pos:#1f8a5a;--xg-pos-soft:#e5f4ec;--xg-hold:#a2620b;--xg-hold-soft:#fdf2e1;--xg-draw:#9aa3b2;',
    '--xg-sans:"IBM Plex Sans",system-ui,-apple-system,"Segoe UI",sans-serif;--xg-mono:"IBM Plex Mono",ui-monospace,SFMono-Regular,Menlo,monospace;color-scheme:light}',
    'body{font-family:var(--xg-sans);background:var(--xg-bg);color:var(--xg-ink)}',
    '.xg-brandbar{display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:10px 20px;background:var(--xg-ink);color:#fff;padding:10px max(16px,env(safe-area-inset-right,0px)) 10px max(16px,env(safe-area-inset-left,0px))}',
    '.xg-brand{display:inline-flex;align-items:center;gap:10px;min-width:0}.xg-word{font-family:var(--xg-mono);font-weight:600;font-size:22px;letter-spacing:-.03em;line-height:1}.xg-word em{font-style:normal;color:#8aa6ff}',
    '.xg-tagline{font-family:var(--xg-mono);font-size:11.5px;color:#a9b1c1;letter-spacing:.02em}',
    '.competition-navigation{display:flex;flex-wrap:wrap;align-items:stretch;gap:0;padding:0;margin:0;overflow:visible;border:1px solid #3a4252;border-radius:6px}',
    '.competition-navigation a,nav.competition-navigation a{display:inline-flex;align-items:center;min-height:40px;max-width:100%;padding:6px 14px;border:0;border-right:1px solid #3a4252;border-radius:0;background:transparent;color:#e5e9f1;text-decoration:none;font:inherit;font-size:13.5px;font-weight:500;white-space:normal;overflow-wrap:anywhere}',
    '.competition-navigation a:last-child{border-right:0}.competition-navigation a:hover{background:#232a37}',
    '.competition-navigation a[aria-current="page"]{background:#ffffff;color:var(--xg-ink);font-weight:600}',
    '.competition-navigation a:focus-visible{outline:3px solid #8aa6ff;outline-offset:2px}',
    '@media(max-width:640px){.competition-navigation{width:100%}.competition-navigation a{flex:1 1 33%;justify-content:center;text-align:center;padding:6px 8px;font-size:12.5px}.xg-tagline{display:none}}',
    # Standard status strip.
    '.non-wc-freshness.xg-topbar{max-width:none;margin:0;padding:0}',
    '.xg-status{display:flex;flex-wrap:wrap;align-items:stretch;gap:0;background:var(--xg-panel);border-bottom:1px solid var(--xg-line);padding:0 max(16px,env(safe-area-inset-right,0px)) 0 max(16px,env(safe-area-inset-left,0px))}',
    '.xg-kv{display:flex;flex-direction:column;justify-content:center;padding:10px 22px 10px 0;margin-right:22px;border-right:1px solid var(--xg-line);min-width:0}',
    '.xg-lbl{font-family:var(--xg-mono);font-size:10.5px;text-transform:uppercase;letter-spacing:.08em;color:var(--xg-mute)}',
    '.xg-kv b{font-family:var(--xg-mono);font-weight:500;font-size:14px;font-variant-numeric:tabular-nums;overflow-wrap:anywhere}',
    '.xg-state{display:inline-flex;align-items:center;gap:7px}.xg-state:before{content:"";width:8px;height:8px;border-radius:50%;background:currentColor}',
    '.xg-state-live{color:var(--xg-pos)}.xg-state-hold{color:var(--xg-hold)}.xg-state-wait{color:var(--xg-mute)}',
    '.xg-state-note{margin:0;align-self:center;color:var(--xg-mute);font-size:13px;padding:10px 0;flex:1 1 220px}',
    '#current-freshness-notice:not([hidden]){margin:0;padding:10px max(16px,env(safe-area-inset-left,0px));background:var(--xg-neg-soft);color:var(--xg-neg);border-bottom:1px solid var(--xg-line);font-weight:600}',
    '@media(max-width:640px){.xg-status{display:grid;grid-template-columns:1fr 1fr;column-gap:14px}.xg-kv{padding:8px 0;margin-right:0;border-right:0}.xg-kv:nth-child(3),.xg-kv:nth-child(4){display:none}.xg-state-note{grid-column:1/-1;padding-top:0}.xg-kpis{grid-template-columns:1fr 1fr}.xg-kpis div{border-bottom:1px solid var(--xg-line)}}',
    # Shared primitives.
    '.xg-legend{display:flex;flex-wrap:wrap;gap:6px 16px;font-size:12.5px;color:var(--xg-mute);margin:10px 0 0}.xg-legend i{display:inline-block;width:10px;height:10px;border-radius:2px;margin-right:6px;vertical-align:-1px}',
    '.xg-check{display:grid;border:1px solid var(--xg-line);border-radius:6px;margin:12px 0 0;padding:0;list-style:none;background:var(--xg-panel)}',
    '.xg-check li{display:grid;grid-template-columns:22px minmax(0,1fr) auto;gap:8px;padding:9px 12px;border-bottom:1px solid var(--xg-line);font-size:14px;align-items:center}.xg-check li:last-child{border-bottom:0}',
    '.xg-check code{font-family:var(--xg-mono);font-size:12px;color:var(--xg-mute);overflow-wrap:anywhere;text-align:right}',
    '.xg-ok{color:var(--xg-pos);font-weight:700}.xg-no{color:var(--xg-neg);font-weight:700}.xg-todo{color:var(--xg-mute)}',
    # Champions League / generic Phase 21 layout.
    ':root{--ink:var(--xg-ink);--muted:var(--xg-mute);--line:var(--xg-line);--surface:var(--xg-bg);--accent:var(--xg-acc)}',
    '.shell{max-width:1280px;padding:20px max(16px,env(safe-area-inset-right,0px)) 40px max(16px,env(safe-area-inset-left,0px))}',
    '.shell .hero{border-radius:8px;padding:18px 20px;margin-bottom:14px}.shell .hero h1{font-size:clamp(1.4rem,3vw,1.9rem);font-weight:600;letter-spacing:-.01em;margin:.1rem 0 .4rem}',
    '.shell .eyebrow{font-family:var(--xg-mono);font-size:11px;color:var(--xg-mute)}',
    '.xg-kpis{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));border:1px solid var(--xg-line);border-radius:6px;margin:14px 0 0;background:var(--xg-panel)}',
    '.xg-kpis div{padding:10px 14px;border-right:1px solid var(--xg-line);min-width:0}.xg-kpis div:last-child{border-right:0}',
    '@media(max-width:640px){.shell .xg-kpis{grid-template-columns:1fr 1fr}}.xg-kpis b{display:block;font-family:var(--xg-mono);font-weight:500;font-size:19px;font-variant-numeric:tabular-nums;margin-top:2px;overflow-wrap:anywhere}',
    '.status-badge{border-radius:4px;font-family:var(--xg-mono);font-weight:500;font-size:11.5px;letter-spacing:.02em;background:var(--xg-acc-soft);color:var(--xg-acc-dark)}',
    '.status-available{background:var(--xg-pos-soft);color:var(--xg-pos)}.status-blocked,.status-unavailable,.status-unresolved{background:var(--xg-hold-soft);color:var(--xg-hold)}.status-stale{background:var(--xg-neg-soft);color:var(--xg-neg)}.status-pre_draw{background:var(--xg-line);color:var(--xg-mute)}',
    'nav[aria-label="Dashboard sections"]{display:flex;flex-wrap:wrap;gap:0;padding:0;margin:0 0 14px;border:1px solid var(--xg-line);border-radius:6px;background:var(--xg-panel);overflow:hidden}',
    'nav[aria-label="Dashboard sections"] a{border:0;border-right:1px solid var(--xg-line);border-radius:0;background:transparent;color:var(--xg-ink);padding:8px 13px;font-size:13.5px;font-weight:500;text-decoration:none}',
    'nav[aria-label="Dashboard sections"] a[data-status]:not([data-status="available"]){color:var(--xg-mute)}nav[aria-label="Dashboard sections"] a:hover{background:var(--xg-bg)}',
    '.dashboard-section{border-radius:8px;padding:0;margin:14px 0;overflow:hidden}',
    '.dashboard-section>.section-heading{padding:12px 16px;border-bottom:1px solid var(--xg-line)}.dashboard-section>.section-heading h2{font-size:15px;font-weight:600}',
    '.dashboard-section>.section-reason,.dashboard-section>.empty-state,.dashboard-section>.xg-legend{margin:10px 16px}.dashboard-section>.table-scroll{margin-top:0}',
    '.shell table{font-size:13.5px;min-width:560px}.shell th{background:var(--xg-panel);font-family:var(--xg-mono);font-weight:500;font-size:11px;text-transform:uppercase;letter-spacing:.06em;color:var(--xg-mute);padding:8px 12px}',
    '.shell td{padding:7px 12px;font-variant-numeric:tabular-nums}.shell tbody tr:hover td{background:var(--xg-bg)}',
    '[data-route="champions-league"] #standings tbody tr td:first-child{font-family:var(--xg-mono);box-shadow:inset 3px 0 0 var(--xg-line)}',
    '[data-route="champions-league"] #standings tbody tr:nth-child(-n+24) td:first-child{box-shadow:inset 3px 0 0 var(--xg-acc)}',
    '[data-route="champions-league"] #standings tbody tr:nth-child(-n+8) td:first-child{box-shadow:inset 3px 0 0 var(--xg-pos)}',
    '[data-route="champions-league"] #standings tbody tr:nth-child(8) td,[data-route="champions-league"] #standings tbody tr:nth-child(24) td{border-bottom:2px solid var(--xg-ink)}',
    '.xg-pending{margin:22px 0 0}.xg-pending>h2{font-size:15px;font-weight:600;margin:0 0 4px}.xg-pending>p{margin:0 0 10px;color:var(--xg-mute);font-size:13.5px}',
    '.xg-pending-grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(240px,1fr));gap:10px}.xg-pending-grid .dashboard-section{margin:0}',
    '.xg-pending-grid .dashboard-section>.section-heading{border-bottom:0;padding:10px 12px 4px}.xg-pending-grid .dashboard-section>.section-heading h2{font-size:13.5px}',
    '.xg-pending-grid .section-reason,.xg-pending-grid .empty-state{margin:0 12px 12px;font-size:12.5px;border:0;padding:0}',
    '.source-details{margin-top:14px;font-size:13px}.source-details summary{cursor:pointer;font-weight:600}.source-details dd{font-family:var(--xg-mono);font-size:12px;font-weight:400}.credits{font-size:12.5px}',
    # Nations League renderer: remap its palette and chrome onto the identity.
    ':root{--paper:var(--xg-bg);--panel:var(--xg-panel);--blue:var(--xg-acc);--blue-dark:var(--xg-acc-dark);--blue-soft:var(--xg-acc-soft);--gold:var(--xg-draw);--green:var(--xg-pos);--danger:var(--xg-neg)}',
    'header.nl-header{background:var(--xg-panel);padding:18px max(16px,env(safe-area-inset-right,0px)) 14px max(16px,env(safe-area-inset-left,0px))}',
    '.nl-header h1{font-size:clamp(22px,3vw,28px);font-weight:600;letter-spacing:-.01em}.nl-header .subhead{color:var(--xg-mute)}.nl-header .subhead strong{color:var(--xg-ink)}',
    '.nl-header .meta{font-family:var(--xg-mono);font-size:11.5px}',
    '.hero.nl-hero{gap:0;background:var(--xg-panel);border:1px solid var(--xg-line);border-radius:6px;overflow:hidden}.hero.nl-hero .metric.nl-metric{border:0;border-right:1px solid var(--xg-line);border-bottom:1px solid var(--xg-line);margin-bottom:-1px;box-shadow:none}.nl-metric:last-child{border-right:0}',
    '.nl-metric .label,.nl-metric span{font-family:var(--xg-mono);font-size:10.5px;letter-spacing:.08em}.nl-metric .value,.nl-metric strong{font-family:var(--xg-mono);font-weight:500;font-size:22px;font-variant-numeric:tabular-nums}',
    '.nl-metric .note{color:var(--xg-mute);font-size:12px}',
    '.tabs.nl-tabs{gap:0;border:1px solid var(--xg-line);border-radius:6px;overflow:hidden;background:var(--xg-panel);display:inline-flex;flex-wrap:wrap;max-width:100%}',
    '.tab.nl-tab{border:0;border-right:1px solid var(--xg-line);border-radius:0;padding:8px 14px;font-family:var(--xg-sans);font-weight:500;font-size:13.5px;background:transparent}.tab.nl-tab:last-child{border-right:0}',
    '.tab.nl-tab.active,.tab.nl-tab.is-active{background:var(--xg-ink);color:#fff}',
    '.group-box.nl-group-card,.match-card.nl-match-card,.nl-format-card,.nl-details,.nl-tree-stage,.nl-title-outlook,.nl-prob-summary-card,.euro-table-panel{border-radius:8px;border-color:var(--xg-line)}',
    '.nl-group-card h3,.nl-group-card .eyebrow,.tree-match-head,.nl-title-heading{font-family:var(--xg-mono)}',
    '.nl-group-table .heat-cell,.heat-cell{--heat-color:45,91,227;border-radius:4px;font-family:var(--xg-mono);font-weight:500}',
    '.nl-group-table .heat-cell.promotion{--heat-color:31,138,90}.nl-group-table .heat-cell.relegation{--heat-color:207,63,53}.nl-group-table .heat-cell.playoff{--heat-color:162,98,11}',
    '.probability-label,.nl-title-value,.nl-finals-value,.num,.xpts-cell,.xgd-cell,.standing-cell,.nl-compact-score{font-family:var(--xg-mono);font-variant-numeric:tabular-nums}',
    '.wdl{border-radius:2px;overflow:hidden;gap:1px}.wdl span:nth-child(2){background:var(--xg-draw)}.wdl span:nth-child(3){background:var(--xg-neg)}',
    '.chip{border-radius:4px;background:var(--xg-bg)}.chip.primary{background:var(--xg-acc-soft);border-color:#c5d3f8;color:var(--xg-acc-dark)}',
    '.tree-match{border-left-color:var(--xg-acc);background:var(--xg-bg);border-radius:0 6px 6px 0}.path-status{border-radius:4px;font-family:var(--xg-mono);font-weight:500}',
    '.euro-group.league-a{background:#1d3fae}.euro-group.league-b{background:#1f6f4d}.euro-group.league-c{background:#94560c}.euro-group.league-d{background:#5f4396}',
    '.nl-dashboard{padding-left:max(16px,env(safe-area-inset-left,0px));padding-right:max(16px,env(safe-area-inset-right,0px))}',
    # EURO qualifying (generic Phase 17 renderer).
    'main[data-route="euro-qualifying"]{max-width:1120px;padding:20px max(16px,env(safe-area-inset-right,0px)) 40px max(16px,env(safe-area-inset-left,0px))}',
    'main[data-route="euro-qualifying"] .panel,main[data-route="euro-qualifying"] section,main[data-route="euro-qualifying"] .filters{border-color:var(--xg-line);border-radius:8px;background:var(--xg-panel)}',
    'main[data-route="euro-qualifying"] h1{font-size:clamp(22px,3vw,28px);font-weight:600;letter-spacing:-.01em;margin:0 0 4px}',
    'main[data-route="euro-qualifying"] h2{font-size:15px;font-weight:600;border-top:0;padding-top:0}',
    'main[data-route="euro-qualifying"] nav[aria-label="Dashboard sections"] a{min-height:0;color:var(--xg-ink)}',
    'main[data-route="euro-qualifying"] .warning{border-left-color:var(--xg-hold);border-radius:0 8px 8px 0;background:var(--xg-hold-soft)}',
    'main[data-route="euro-qualifying"] .section-status{border-left-color:var(--xg-line);color:var(--xg-mute)}',
    'main[data-lifecycle="pre_draw"] .xg-pending-grid section{margin:0;padding:12px}main[data-lifecycle="pre_draw"] .xg-pending-grid h2{font-size:13.5px;margin:0 0 4px}',
    'main[data-lifecycle="pre_draw"] .xg-pending-grid .section-status{border:0;padding:0;font-size:12.5px}',
    'main[data-route="euro-qualifying"] button{border-color:var(--xg-ink);border-radius:4px}main[data-route="euro-qualifying"] details{margin-top:12px}',
    'main[data-route="euro-qualifying"] dd,main[data-route="euro-qualifying"] .credits{font-family:var(--xg-mono);font-size:12px}')
}

# Static publication must not keep claiming freshness or future kickoff after a
# failed later refresh. Browser-time status changes never infer match outcomes.
phase21_freshness_script <- function(metadata) {
  config <- list(lastRefresh = phase21_safe_scalar(metadata$last_refresh_at_utc),
    threshold = as.numeric(metadata$freshness_threshold_seconds %||% (48 * 3600)),
    preDraw = identical(phase21_safe_scalar(metadata$lifecycle_state), "pre_draw"),
    drawDate = phase21_safe_scalar(metadata$official_draw_date))
  encoded <- phase21_json_script_escape(jsonlite::toJSON(config, auto_unbox = TRUE, null = "null"))
  paste0('<script>(function(){"use strict";const c=', encoded, ';function refresh(){const now=Date.now(),t=Date.parse(c.lastRefresh);',
    'const stale=!c.preDraw&&(!Number.isFinite(t)||now-t>c.threshold*1000||t-now>3600000);',
    'const awaitingSchedule=c.preDraw&&/^\\d{4}-\\d{2}-\\d{2}$/.test(c.drawDate)&&new Date(now).toISOString().slice(0,10)>c.drawDate;',
    'if(awaitingSchedule)document.querySelectorAll("#dashboard-status,.section-status[data-status=pre_draw]>strong,.xg-state-wait").forEach(x=>{x.textContent="Awaiting official schedule"});',
    'document.querySelectorAll("[data-metadata-field=freshness_status]").forEach(x=>{x.textContent=awaitingSchedule?"Official schedule pending":c.preDraw?"Pre-draw readiness gate":stale?"Stale — refresh required":"Fresh"});',
    'const notice=document.getElementById("current-freshness-notice");if(notice){notice.hidden=!stale&&!awaitingSchedule;notice.textContent=awaitingSchedule?"The scheduled draw date has passed. Qualifying groups and fixtures will appear when the complete official schedule is accepted.":"This data snapshot is stale. Source last checked: "+c.lastRefresh+". Refresh is required before relying on predictions."}',
    'if(stale){document.querySelectorAll(".dashboard-section[data-status=available] .status-badge").forEach(b=>{b.textContent="Stale snapshot";b.className="status-badge status-stale"})}',
    'let nlChanged=false;document.querySelectorAll("[data-nl-expirable=true]").forEach(card=>{const at=Date.parse(card.dataset.nlKickoffUtc);if(!Number.isFinite(at)||at>now)return;nlChanged=true;card.dataset.nlExpirable="false";card.dataset.nlFixtureState="result_pending";card.dataset.nlForecastAvailable="false";const label="Past kickoff — result confirmation pending";card.dataset.filterStatus=label;card.querySelectorAll("[data-nl-current-status]").forEach(x=>{x.textContent=label});const f=card.querySelector("[data-nl-forecast-display]");if(f)f.textContent="Pre-match forecast archived. Result confirmation pending."});',
    'if(nlChanged){const filter=document.getElementById("nl-status-filter");if(filter){const label="Past kickoff — result confirmation pending";if(![...filter.options].some(o=>o.value===label)){const o=document.createElement("option");o.value=label;o.textContent=label;filter.append(o)}filter.dispatchEvent(new Event("change",{bubbles:true}))}}',
    'const nlCards=[...document.querySelectorAll("#fixtures .nl-match-card[data-nl-fixture-state=scheduled]")],nlAvailable=nlCards.filter(x=>x.dataset.nlForecastAvailable==="true").length;document.querySelectorAll("[data-nl-forecast-count]").forEach(x=>{x.textContent=nlCards.length?nlAvailable+"/"+nlCards.length:"—";const note=x.parentElement.querySelector(".note");if(note)note.textContent="Available / future confirmed fixtures"});',
    '["fixtures","match_forecasts"].forEach(id=>{const s=document.getElementById(id);if(!s)return;const live=s.querySelector(":scope > .table-scroll > table > tbody"),past=live?[...live.querySelectorAll("tr[data-kickoff-utc]")].filter(r=>Date.parse(r.dataset.kickoffUtc)<=now):[];if(!past.length)return;',
    'let archive=s.querySelector("details.past-kickoff-archive");if(!archive){archive=document.createElement("details");archive.className="past-kickoff-archive";const title=document.createElement("summary");archive.append(title);const p=document.createElement("p");p.textContent="Past kickoff in this snapshot. These are archived rows; no completed score or result is inferred.";archive.append(p);const original=s.querySelector(".table-scroll>table"),table=document.createElement("table");if(original&&original.tHead)table.append(original.tHead.cloneNode(true));table.append(document.createElement("tbody"));const box=document.createElement("div");box.className="table-scroll";box.append(table);archive.append(box);s.append(archive)}',
    'past.forEach(r=>archive.querySelector("tbody").append(r));archive.querySelector("summary").textContent="Archived past-kickoff rows ("+archive.querySelectorAll("tbody tr").length+")";',
    'const b=s.querySelector(".status-badge");if(!live.querySelector("tr")){if(b){b.textContent="No upcoming rows";b.className="status-badge status-unavailable"}if(id==="match_forecasts")document.querySelectorAll("[data-metadata-field=forecast_status]").forEach(x=>{x.textContent="No upcoming forecasts in this snapshot"})}})}refresh();setInterval(refresh,60000)})();</script>')
}

phase21_ledger_topbar <- function(metadata, registry = phase21_default_edition_registry()) {
  paste0('<div class="non-wc-freshness xg-topbar">', phase21_competition_navigation(phase21_safe_scalar(metadata$edition_id), registry),
    phase21_ledger_status_strip(metadata), '<p id="current-freshness-notice" role="status" hidden></p></div>')
}

phase21_ledger_head <- function() {
  paste0(phase21_ledger_font_link(), '<style id="non-wc-competition-navigation">', phase21_competition_navigation_css(), '</style>')
}

phase21_decorate_legacy_html <- function(html, metadata, registry = phase21_default_edition_registry()) {
  html <- sub('</head>', paste0(phase21_ledger_head(), '</head>'), html, fixed = TRUE)
  html <- sub('<body>', paste0('<body>', phase21_ledger_topbar(metadata, registry)), html, fixed = TRUE)
  extra <- if (identical(metadata$edition_id, "uefa_nations_league_2026_27") &&
               grepl('id="dashboard-data"', html, fixed = TRUE)) phase21_national_interface("nl") else ""
  sub('</body>', paste0(phase21_freshness_script(metadata), extra, '</body>'), html, fixed = TRUE)
}

phase21_ledger_kpis <- function(metadata, state) {
  value <- function(field) phase21_safe_scalar(metadata[[field]])
  cells <- c(
    if (nzchar(value("completed_result_count"))) c("Results", value("completed_result_count")),
    if (nzchar(value("upcoming_fixture_count"))) c("Upcoming", value("upcoming_fixture_count")),
    if (nzchar(value("simulation_count")) && !identical(value("simulation_count"), "0")) c("Simulations", format(as.numeric(value("simulation_count")), big.mark = ",")),
    c("Forecast", if (identical(state$key, "live")) "Published" else if (identical(state$key, "wait")) "After draw" else "On hold"),
    c("Source", value("source_status")))
  cells <- matrix(cells, nrow = 2L)
  paste0('<div class="xg-kpis">', paste(vapply(seq_len(ncol(cells)), function(i) paste0('<div><span class="xg-lbl">',
    phase21_html_escape(cells[1L, i]), '</span><b>', phase21_html_escape(cells[2L, i]), '</b></div>'), character(1)), collapse = ""), '</div>')
}

phase21_render_section_panel <- function(section, route) {
  section_status <- phase21_status_label(section$status)
  reason <- if (nzchar(as.character(section$reason %||% ""))) paste0('<p class="section-reason">', phase21_html_escape(section$reason), '</p>') else ""
  legend <- if (identical(route, "champions-league") && identical(section$id, "standings") && length(section$rows))
    '<p class="xg-legend"><span><i style="background:var(--xg-pos)"></i>1–8 round of 16</span><span><i style="background:var(--xg-acc)"></i>9–24 knockout play-off</span><span><i style="background:var(--xg-line)"></i>25–36 eliminated</span></p>' else ""
  paste0('<section id="', phase21_html_escape(section$id), '" class="dashboard-section" data-status="', phase21_html_escape(section$status), '">',
         '<div class="section-heading"><h2>', phase21_html_escape(section$label), '</h2><span class="status-badge status-', phase21_html_escape(section$status), '" role="status">', phase21_html_escape(section_status), '</span></div>',
         reason, if (!length(section$rows) && nzchar(section$reason %||% "")) "" else phase21_render_table(section), legend, '</section>')
}

# Embed the CL assets at render time. The publication inventory stays fixed and
# the original HTML tables remain usable when JavaScript is unavailable.
.cl_asset_dir <- local({
  paths <- c("R/dashboard/cl", "../../R/dashboard/cl")
  for (frame in rev(sys.frames())) for (key in c("ofile", "file")) {
    if (!base::exists(key, frame, inherits = FALSE)) next
    path <- get(key, frame, inherits = FALSE)
    if (is.character(path) && length(path) == 1L && !is.na(path) &&
        basename(path) == "renderer_v2.R") paths <- c(file.path(dirname(path), "cl"), paths)
  }
  paths <- paths[dir.exists(paths)]
  if (length(paths)) normalizePath(paths[[1L]]) else NULL
})

# Share the CL stylesheet while keeping both national pages self-contained.
# Only the presentation catalog is added here. The original dashboard-data
# script remains the sole source of results, scheduled games and forecasts.
phase21_national_interface <- function(competition, active = FALSE) {
  stopifnot(competition %in% c("nl", "euro"))
  root <- file.path(dirname(.cl_asset_dir), "national")
  read <- function(name) paste(readLines(file.path(root, name), encoding = "UTF-8", warn = FALSE), collapse = "\n")
  image <- function(name, type) {
    path <- file.path(root, name)
    paste0("data:image/", type, ";base64,",
      gsub("[[:space:]]", "", jsonlite::base64_enc(readBin(path, "raw", n = file.size(path)))))
  }
  teams <- jsonlite::fromJSON(read("teams.json"), simplifyVector = FALSE)
  teams <- lapply(teams, function(team) {
    stopifnot(grepl("^[a-z]{2}(-[a-z]{3})?$", team$flag))
    team$flag <- image(paste0("flags/", team$flag, ".png"), "png")
    team
  })
  catalog <- list(teams = teams, license = read("flags/LICENSE"))
  if (competition == "nl") {
    # Use the same draw as the stage capture. The browser binds every feeder
    # to the published pair and both legs before drawing any connections.
    draw <- file.path(dirname(dirname(dirname(.cl_asset_dir))),
      "data/competition/rules/nl_2026_27_semifinal_draw.csv")
    if (file.exists(draw)) {
      catalog$semifinal_draw <- utils::read.csv(draw, colClasses = "character",
        stringsAsFactors = FALSE)[c("semifinal_slot", "first_leg_fixture_id", "home_team_id", "away_team_id")]
    }
  }
  theme <- gsub("cl-ready", "national-ready", read("../cl/dashboard.css"), fixed = TRUE)
  theme <- gsub("#cl-app", "#national-app", theme, fixed = TRUE)
  paste0('<div id="national-app" hidden></div><style>body.national-ready{--stadium:url("',
    image(paste0(competition, ".webp"), "webp"), '")}', theme, '\n', read("dashboard.css"),
    if (competition == "euro" && active) read("euro_active.css") else "", '</style>',
    '<script type="application/json" id="national-catalog">',
    phase21_json_script_escape(jsonlite::toJSON(catalog, auto_unbox = TRUE)), '</script>',
    '<script>(() => {\n"use strict";\n', read("dashboard.js"), '\n', read(if (competition == "euro" && active) "euro_active.js" else paste0(competition, ".js")),
    '\nstart();\n})();</script>')
}

phase21_cl_interface <- function(metadata) {
  file <- function(name) file.path(.cl_asset_dir, name)
  read <- function(name) paste(readLines(file(name), encoding = "UTF-8", warn = FALSE), collapse = "\n")
  image <- function(name, type) paste0("data:image/", type, ";base64,",
    gsub("[[:space:]]", "", jsonlite::base64_enc(readBin(file(name), "raw", n = file.size(file(name))))))
  catalog <- jsonlite::fromJSON(read("clubs.json"), simplifyVector = FALSE)
  same_model <- all(vapply(c("model_release_id","model_sha256","calibrator_sha256"),
    function(key) identical(metadata[[key]], catalog[[key]]), logical(1)))
  catalog$clubs <- lapply(catalog$clubs, function(club) {
    stopifnot(grepl("^club_fd_[0-9]+$", club$id))
    crest <- paste0("crests/", sub("^club_fd_", "", club$id), ".png")
    club$crest <- if (file.exists(file(crest))) image(crest, "png") else NULL
    if (!same_model || !isTRUE(metadata$production_eligible)) club$elo <- NULL
    if (!same_model || !isTRUE(metadata$production_eligible) ||
        !identical(metadata$tournament_status, "available")) club$wins <- NULL
    club
  })
  data <- phase21_json_script_escape(jsonlite::toJSON(catalog, auto_unbox = TRUE))
  paste0('<div id="cl-app" hidden></div><style>body.cl-ready{--stadium:url("',
    image("stadium.webp", "webp"), '")}', read("dashboard.css"), '</style>',
    '<script type="application/json" id="cl-catalog">', data, '</script><script>',
    read("dashboard.js"), '</script>')
}

phase21_render_dashboard <- function(payload, route = NULL) {
  phase21_validate_payload(payload)
  route <- phase21_html_escape(route %||% "")
  title <- phase21_html_escape(payload$metadata$competition_display_name %||% payload$edition_id)
  status <- phase21_html_escape(phase21_status_label(payload$metadata$source_status %||% payload$metadata$lifecycle_state))
  state <- phase21_ledger_state(payload$metadata)
  nav <- vapply(payload$sections, function(section) paste0('<a href="#', phase21_html_escape(section$id), '" data-status="', phase21_html_escape(section$status), '">', phase21_html_escape(section$label), '</a>'), character(1))
  # Sections with content lead; sections waiting on readiness gates collapse
  # into one compact grid so visitors see what exists before what does not.
  ready <- vapply(payload$sections, function(section) identical(section$status, "available") || length(section$rows) > 0L, logical(1))
  panels <- vapply(payload$sections, phase21_render_section_panel, character(1), route = route)
  pending <- if (any(!ready)) paste0('<div class="xg-pending"><h2>Not available yet</h2><p>', phase21_html_escape(state$note),
    '</p><div class="xg-pending-grid">', paste(panels[!ready], collapse = ""), '</div></div>') else ""
  json <- if (requireNamespace("jsonlite", quietly = TRUE)) jsonlite::toJSON(payload, auto_unbox = TRUE, null = "null", na = "null", dataframe = "rows", digits = 16, pretty = FALSE) else "{}"
  json <- phase21_json_script_escape(json)
  paste0('<!doctype html><html lang="en"><head><meta charset="utf-8"><link rel="icon" href="data:,"><meta name="viewport" content="width=device-width, initial-scale=1">',
         '<title>', title, '</title><style>',
         ':root{color-scheme:light;--ink:#132238;--muted:#5b6b7f;--line:#d9e1ea;--surface:#f5f8fb;--accent:#173f7a}',
         '*{box-sizing:border-box}html{scroll-behavior:smooth}body{margin:0;font:15px/1.5 system-ui,-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;color:var(--ink);background:var(--surface)}',
         '.shell{max-width:1440px;margin:auto;padding:24px}.hero{background:#fff;border:1px solid var(--line);border-radius:16px;padding:24px;margin-bottom:18px}.eyebrow{color:var(--muted);font-size:.8rem;letter-spacing:.08em;text-transform:uppercase}.hero h1{margin:.2rem 0 .5rem;font-size:clamp(1.7rem,4vw,2.6rem)}.status-badge{display:inline-flex;align-items:center;border-radius:999px;padding:.2rem .65rem;font-size:.8rem;font-weight:650;background:#e8eef7;color:var(--accent)}',
         'nav{display:flex;gap:.5rem;overflow:auto;padding:4px 0 16px;scrollbar-width:thin}nav a{color:var(--accent);white-space:nowrap;text-decoration:none;border:1px solid var(--line);border-radius:999px;padding:.4rem .7rem;background:#fff}nav a:focus-visible,button:focus-visible,a:focus-visible,summary:focus-visible{outline:3px solid var(--accent);outline-offset:2px}.metadata-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(200px,1fr));gap:10px 16px;margin:12px 0 0}.metadata-grid dt{color:var(--muted);font-size:.75rem;text-transform:capitalize}.metadata-grid dd{margin:0;font-weight:600;overflow-wrap:anywhere}.dashboard-section{background:#fff;border:1px solid var(--line);border-radius:16px;padding:20px;margin:18px 0;scroll-margin-top:12px}.section-heading{display:flex;gap:12px;align-items:center;justify-content:space-between;flex-wrap:wrap}.section-heading h2{margin:0;font-size:1.25rem}.section-reason{color:var(--muted);margin:.7rem 0}.table-scroll{overflow-x:auto;margin-top:12px}table{border-collapse:collapse;width:100%;min-width:640px;font-size:.92rem}th,td{text-align:left;vertical-align:top;border-bottom:1px solid var(--line);padding:9px 10px}th{background:#f0f4f8;position:sticky;top:0}.empty-state{border:1px dashed var(--line);border-radius:10px;color:var(--muted);padding:14px;margin-top:12px}.credits{color:var(--muted);font-size:.9rem}.visually-hidden{position:absolute;width:1px;height:1px;padding:0;margin:-1px;overflow:hidden;clip:rect(0,0,0,0);white-space:nowrap;border:0}@media (max-width:700px){.shell{padding:12px}.hero,.dashboard-section{border-radius:12px;padding:16px}}@media (prefers-reduced-motion:reduce){html{scroll-behavior:auto}}',
         '</style>', phase21_ledger_head(), '</head><body>', phase21_ledger_topbar(payload$metadata),
         '<main class="shell" data-route="', route, '" data-forecast-state="', state$key, '"><header class="hero"><div class="eyebrow">Competition dashboard</div><h1>', title, '</h1><span class="status-badge">', status, '</span>',
         phase21_ledger_kpis(payload$metadata, state),
         '<details class="source-details"><summary>How we calculate this: source, model and refresh details</summary>', phase21_render_metadata(payload$metadata), '<p class="credits">', phase21_html_escape(paste(unlist(payload$credits), collapse = " · ")), '</p></details></header>',
         '<nav aria-label="Dashboard sections">', paste(nav, collapse = ""), '</nav>', paste(panels[ready], collapse = ""), pending,
         '<script type="application/json" id="dashboard-payload">', json, '</script>', phase21_freshness_script(payload$metadata), '</main>',
         if (identical(route, "champions-league") && identical(payload$edition_id, "ucl_2026_27") &&
             length(payload$sections$standings$rows)) phase21_cl_interface(payload$metadata) else "",
         '</body></html>')
}

phase21_render_route_html <- phase21_render_dashboard
