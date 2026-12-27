# CL dashboard redesign

1. Keep the approved model, payload, freshness logic, publication inventory and checks unchanged. Enhance only the Champions League HTML with a static fallback.
2. Lead with title chances and upcoming matches. Include a sortable progression matrix, forecast standings, fixtures and results, a sample bracket, club profiles and methods. Show historical changes only with comparable published data.
3. Check values against the accepted public payload. Exercise keyboard, mobile, desktop, stale, unavailable and kickoff states. Run the existing release checks and publish the verified static batch through the controller.

## Release evidence

On 24 December 2026 the controller restaged the accepted 10,000 simulations with `--restage-only --cl-forecasts=approved --skip-push`. Run `20261224T121752Z-7f54dbd5` installed batch `phase21-61e5e94a3643b017b705fcd4`. Every CL section retained its prior rows. The timing metadata and match forecast cutoff advanced. The simulation ID, seed, tournament manifest, source bundle, model and calibrator hashes stayed fixed.

The six dashboard and publication R suites and 118 operations tests passed. With Playwright installed, run `node tests/cl_dashboard_browser.cjs` against the generated league-phase page. Tests passed on the preview and installed dashboard at 1440, 390 and 320 pixels. They covered all 288 stage cells, all 1,296 position probabilities, fixture filtering, sorting, club search, bracket highlighting, disabled forecasts, stale data, kickoff and HTML without JavaScript.

Publication run `20261224T150903Z-9a61418d` verified all 14 [published files](https://github.com/DavidZenz/xGelo/commit/32ba7b471bdbe77d13be16576354af6430194b00) over HTTPS at 16:16:04 UTC.

## Presentation data

- The original deployment embedded the stadium illustration and 36 PNG crests. The source checkout keeps crest files local. Each absent provider ID falls back to a shield, including all 36 in a fresh checkout.
- The club catalog uses rounded ratings from the approved release's `model/refit.rds` at the October cutoff. The page omits these ratings when model identity changes. All live probabilities come from the public payload.
- The comparison uses champion counts from the [first verified tournament release](https://github.com/DavidZenz/xGelo/commit/7a6f6cc91842023d4b42eed27736cb552d592187) with payload SHA-256 `f9e5084be9caeb3c248b93d12327721487a6432632c4b2bf2a7dfa597cfc09e9`. Both snapshots cover 108 results. The dashboard compares against that baseline and makes no claim to a matchday series. A full history would need additional verified snapshots. Club opponents come from the single illustrative bracket. Official draw conditioning remains separate.
