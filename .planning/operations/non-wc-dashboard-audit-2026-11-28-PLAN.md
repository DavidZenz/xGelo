# Active competition dashboard audit, 28 November 2026

Scope covers the Nations League, Champions League and EURO qualifying dashboards.

1. Check the public HTML, payloads, navigation, fixture dates and section availability against the installed release and operational records.
2. Investigate two independently observed failures in parallel. Check the Nations League source adapter against UEFA knockout records and check state construction after the last league fixture. Repair demonstrated defects and cover each with a regression.
3. Exercise the ordinary three-competition refresh through source, state, outcomes, and publication checks. Preserve existing model, source and draw approvals and record any external dependencies.
4. Verify the final public state and record which content is current, unavailable or still blocked.

The team confirmed that the approved national model can also score each drawn leg directly. Add a separate fixture-level forecast using the real IDs, kickoff times and evidence cutoff, with an explicit listed-home assumption and a regulation-time interpretation for return legs. Prepare and test this independently while the group results and draw refresh is running, then restage the accepted tournament outputs with the fixture forecasts and verify the public release again.

### Incident evidence

The 03:00 Vienna LaunchAgent ran every day from 17 through 28 November. Tournament simulation exceeded its two-hour limit on 17 November. From 18–20 November the state builder lost the rating cutoff after the last league match. The UEFA feed added knockout legs without a group field, triggering the league-only parser on 21 and 24–28 November. UEFA name resolution failed on 22–23 November. The independent hourly monitor reported the 28 November source error in its existing chat. The last successful pre-repair public verification was 16 November at 03:13:47 UTC.

The 28 November feed contains 156 completed Nations League group matches, 54 participating teams, 24 confirmed knockout legs, 90 completed Champions League matches and 54 upcoming Champions League fixtures. The EURO qualifying draw is scheduled for 6 December at 18:00 Vienna time. The daily controller consumes the accepted EURO group and fixture bundle. Activation also requires state and outcomes derived from that bundle. [UEFA draw announcement](https://www.uefa.com/euro2028/news/029f-1f2ff991e87b-345fffcd69c3-1000/)

### Verified release

Run `20261128T120238Z-969e84fd` checked both feeds and computed 1,000 and 10,000 tournament simulations. Both resolved all 966 events. The controller retained the completed simulation after detecting concurrent dashboard layout edits. Run `20261128T124418Z-8906b897` reused all ten outcome files with identical SHA-256 hashes, scored 24 official 90-minute fixtures, and validated the new pages against the accepted sources and model. The public read-back verified all 14 files at 12:51:36 UTC on 28 November. The local health check reported healthy with zero problems. [Published dashboard commit](https://github.com/DavidZenz/xGelo/commit/9e66a30f25dfc06a4f1f65d1eb56423a36d2186e)

Browser checks at 1440 and 390 pixels confirmed all three route responses, navigation links and page resources. All seven Nations League tabs worked. Both the fixture list and the bracket displayed 24 official match forecasts, and searching for Spain returned its two legs. Champions League displayed 90 results, 54 upcoming fixtures and form for all 36 clubs. The EURO page displayed the draw date and pre-draw status. There were no browser errors or horizontal page overflows. The detailed check is in `logs/competition-refresh/browser-evidence/20261128-active-routes.json`.

The first GitHub Pages attempt looked for its artifact before GitHub exposed it. A retry of that run found two identically named artifacts. A fresh run published the validated batch. The deployment workflow now assigns an attempt-specific name and waits for the exact uploaded artifact ID before deploying. [Successful public deployment](https://github.com/DavidZenz/xGelo/actions/runs/46146703672)

The corrected workflow deployed successfully from `f415cb7`. An independent HTTPS read-back matched all 14 installed SHA-256 hashes again at 12:54:33 UTC. The operational suite passed 104 tests, and the durable-state inventory regression checks passed with the new forecast receipt. [Verified workflow run](https://github.com/DavidZenz/xGelo/actions/runs/46146907479)

### Repository handoff

Commit the current public batch, the normalized inputs and receipts needed to read it, and the checks used to verify it. Keep raw captures, the expanded fitted model, superseded candidates, and private run workspaces local. Verify the live fetch can recreate the Nations League stage cache in a checkout without a previous capture and that a failed installation restores the prior state.
