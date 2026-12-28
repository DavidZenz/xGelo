# Nations League and EURO qualifying dashboard redesign

- Reuse the Champions League visual system, competition switcher, keyboard search and responsive navigation. Keep the existing HTML fallback and source details. Embed local assets in the same two HTML files.
- Show the published Nations League standings, title race, ties, match predictions, league movement, EURO priority and team profiles. Carry through precision notes, suppression, freshness, provisional statuses and kickoff expiry.
- Keep EURO in schedule-only mode. Preserve Group L by default, all groups and team filters, 192 printed kickoffs and exceptions. Add matchday navigation, team pages and the eight places dependent on the Nations League quarter-finals.
- Compare the displays to the existing public payloads at mobile and desktop widths. Check keyboard navigation, disabled states, kickoff expiry and fallback tables. Run the existing tests, restage accepted artifacts, compare data and verify the public release through the existing controller. Leave data, models and all publication rules unchanged.

## Presentation

The national renderer reuses the Champions League stylesheet under a separate selector. Both pages read the embedded dashboard data and include the illustrations, controls and 54 flags inline. The flag images are 96-pixel PNG renditions of the 4×3 SVGs in [flag-icons 7.3.2](https://github.com/lipis/flag-icons/tree/v7.3.2). The MIT notice accompanies the files and appears under artwork credits. The two trophy illustrations use the existing CL stadium as their visual reference.

The catalog maps presentation names, flags and eight draw abbreviations. It does not participate in the identity registry. EURO qualifying uses the printed UEFA times, conditional notes and ÖFB update from the pinned schedule. The page starts with Group L and provides both possible group schedules for each undecided participant. Each team profile links to its counterpart on the other dashboard.

For Nations League, the two legs of a tie have separate source IDs. The page groups them by stage and team pair. It matches each 90-minute probability to the published fixture ID, stage, leg, kickoff and two team IDs. Tournament chances and pointwise Wilson intervals come from the published simulation outputs. EURO priority describes the order of consideration before other qualification routes are applied.

## Preview checks

- The existing dashboard and publication R suites, EURO qualifying, EURO priority and Nations League precision suites passed. All 118 operations tests passed.
- With Playwright installed, run `node tests/national_dashboard_browser.cjs` on the generated December schedule and post-group Nations League snapshot. The test accepts an alternate directory of rendered route folders. It checks all tabs at 320, 390, 768 and 1440 pixels, both sets of team profiles, forecast suppression, kickoff, stale handling, source values and static fallback. The existing `tools/euro-2028-fixture-preview/test_public.cjs` covers the original schedule contract.
- After adding a header landmark and underlining inline links, axe-core 4.10.3 reported no violations on 15 desktop views in the WCAG A, AA and best-practice rules tested. The first private staging attempt was stopped before installation so the renderer changes could be checked from a fresh snapshot.
- The same browser suite passed in Chromium, WebKit and Firefox. Set `DASHBOARD_BROWSER=webkit` or `DASHBOARD_BROWSER=firefox` to repeat the additional runs.

## Release evidence

Local renderer commit `24987f7` was verified on 25 December 2026. The corresponding public commit is `63a7fbc6`. Run `20261225T150531Z-92e83ab3` used `--restage-only --cl-forecasts=approved --skip-push` to install `phase21-297c01698f0f3606853d2c4c` after independent validation. All 14 installed file hashes matched the tested candidate.

Compared with the morning batch `phase21-956fd306ef232c4085d495ec`, only batch and rendering timestamps changed in the national payloads. The CL match cutoff, corresponding provenance hash and timing metadata also advanced. Every data row in all three payloads stayed identical. Both 10,000-simulation runs kept the same identifiers and values. EURO retained the pinned schedule and zero simulations.

Publisher run `20261225T171526Z-d0f5db1d` verified all 14 [published files](https://github.com/DavidZenz/xGelo/commit/07a91b0e7e01710c77c9a9ac10f364007d182f4e) over HTTPS at 18:20:42 UTC. The public directory URLs returned the tested HTML. The live browser checks covered the two Austria profiles, the quarter-final paths, the switcher across all three pages, all 24 forecast legs and the existing four-width EURO schedule suite.
