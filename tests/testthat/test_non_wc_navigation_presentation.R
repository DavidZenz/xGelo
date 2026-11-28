library(testthat)

non_wc_navigation_root <- normalizePath(if (basename(getwd())=="testthat") "../.." else ".",mustWork=TRUE)
non_wc_navigation_api <- function() {
  env <- new.env(parent=globalenv())
  sys.source(file.path(non_wc_navigation_root,"scripts/stage_non_wc_dashboards.R"),env)
  env$non_wc_runtime
}

test_that("legacy competition links carry shared wrapping, active and keyboard focus styles", {
  api <- non_wc_navigation_api()
  page <- '<!doctype html><html><head><title>Legacy route</title></head><body><main>Existing rich dashboard</main></body></html>'
  for (id in c("uefa_nations_league_2026_27","uefa_euro_2028_qualifying")) {
    metadata <- api$phase21_default_metadata(id)
    html <- api$phase21_decorate_legacy_html(page,metadata)
    expect_match(html,'<style id="non-wc-competition-navigation">',fixed=TRUE)
    expect_match(html,'.competition-navigation{display:flex;flex-wrap:wrap;',fixed=TRUE)
    expect_match(html,'white-space:normal;overflow-wrap:anywhere',fixed=TRUE)
    expect_match(html,'.competition-navigation a[aria-current="page"]{background:#ffffff;color:var(--xg-ink)',fixed=TRUE)
    expect_match(html,'.competition-navigation a:focus-visible{outline:3px solid #8aa6ff;',fixed=TRUE)
    expect_match(html,'@media(max-width:640px){.competition-navigation{width:100%}.competition-navigation a',fixed=TRUE)
    expect_match(html,'<div class="xg-brandbar">',fixed=TRUE)
    expect_match(html,'fonts.googleapis.com/css2?family=IBM+Plex+Mono',fixed=TRUE)
    expect_match(html,'data-metadata-field="freshness_status"',fixed=TRUE)
    expect_match(html,'id="current-freshness-notice"',fixed=TRUE)
    route <- if (id=="uefa_nations_league_2026_27") "nations-league" else "euro-qualifying"
    expect_match(html,paste0('href="../',route,'/" aria-current="page"'),fixed=TRUE)
    expect_lt(regexpr('<style id="non-wc-competition-navigation">',html,fixed=TRUE)[[1]],regexpr('</head>',html,fixed=TRUE)[[1]])
    expect_match(html,"Existing rich dashboard",fixed=TRUE)
  }
  cl <- api$phase21_blocked_payload("ucl_2026_27","Awaiting model QA")
  expect_match(api$phase21_render_dashboard(cl),api$phase21_competition_navigation_css(),fixed=TRUE)
})

test_that("NL Monte Carlo limits are visible above all tabbed views", {
  api <- non_wc_navigation_api()
  bundle <- api$phase17_fixture_bundle("uefa_nations_league_2026_27")
  bundle$simulation_count <- 10000L
  payload <- api$phase17_payload_nations_league(bundle)
  html <- api$render_phase17_dashboard(payload)
  hero <- regexpr('class="hero nl-hero"',html,fixed=TRUE)[[1]]
  tabs <- regexpr('<nav class="tabs nl-tabs"',html,fixed=TRUE)[[1]]
  visible <- substr(html,hero,tabs-1L)
  expect_match(visible,api$phase17_nl_mc_precision_note(payload),fixed=TRUE)
  expect_match(visible,"10,000 simulations; 95% pointwise",fixed=TRUE)
  expect_match(visible,"exclude model uncertainty",fixed=TRUE)
  expect_match(visible,"do not provide simultaneous coverage",fixed=TRUE)
  expect_false(grepl("<section",visible,fixed=TRUE))
})

test_that("every route shows one of the three standard forecast states", {
  api <- non_wc_navigation_api()
  state <- function(lifecycle, forecast) api$phase21_ledger_state(list(lifecycle_state = lifecycle, forecast_status = forecast))$label
  expect_identical(state("in_progress", "in_progress"), "Live forecast")
  expect_identical(state("league_phase", "unavailable"), "Results only")
  expect_identical(state("revision_blocked", "available"), "Results only")
  expect_identical(state("pre_draw", "pre_draw"), "Awaiting draw")
  expect_identical(api$phase21_ledger_time_label("2026-11-16T02:00:11Z"), "16 Nov 2026, 02:00 UTC")
  html <- api$phase21_decorate_legacy_html('<html><head></head><body><main>x</main></body></html>',
    list(edition_id = "uefa_euro_2028_qualifying", lifecycle_state = "pre_draw", forecast_status = "pre_draw",
         last_refresh_at_utc = "2026-08-14T15:10:13Z", freshness_status = "not_applicable_pre_draw"))
  expect_match(html, 'class="xg-state xg-state-wait">Awaiting draw<', fixed = TRUE)
  cl <- api$phase21_blocked_payload("ucl_2026_27","Awaiting model QA")
  page <- api$phase21_render_dashboard(cl, route = "champions-league")
  expect_match(page, 'class="xg-state xg-state-hold">Results only<', fixed = TRUE)
  expect_match(page, '<div class="xg-pending"><h2>Not available yet</h2>', fixed = TRUE)
  for (id in api$phase21_section_ids()) expect_match(page, paste0('<section id="', id, '"'), fixed = TRUE)
})

test_that("pre-draw EURO page lists readiness inputs instead of repeating the inactive notice", {
  api <- non_wc_navigation_api()
  html <- api$phase17_pre_draw_readiness(list(ruleset_version = "uefa-euro-2028-qualifying-v1",
    model_release_id = "", source_status = "accepted", source_bundle_id = "bundle-v1"))
  expect_match(html, '<span class="xg-ok">&#10003;</span><span>Competition rules encoded</span>', fixed = TRUE)
  expect_match(html, '<span class="xg-todo">&#9675;</span><span>Match model released</span>', fixed = TRUE)
  expect_match(html, '<span>Official group draw</span><code>awaiting UEFA</code>', fixed = TRUE)
})
