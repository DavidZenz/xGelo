# Non-WC dashboard refresh and recovery

This controller manages Nations League, EURO 2028 qualifying and Champions
League only. It never runs a World Cup update or stages WC files for Git.
The repair evidence and remaining acceptance work are tracked in
`.planning/operations/non-wc-refresh-2026-11-05-PLAN.md`.

## Runtime and credentials

Run commands from the project root. `XGELO_RSCRIPT` may contain an executable
path, including spaces, or a command on PATH. Invalid explicit configuration
fails with a diagnostic. Otherwise the controller probes PATH and standard R
and Homebrew installations with `--version`. It does not dump the environment.
`XGELO_PYTHON` can select the wrapper's Python executable.

```bash
bash scripts/auto_update_competition_dashboards.sh --dry-run
```

The football-data.org key stays in the ignored local `.Renviron` or process
environment. The private CL acquisition child reads that configuration; the
file is not copied into staging, logged, committed or published. Existing
provider, identity, model and owner approvals remain mandatory. A provider
failure cannot authorize a substitute source or model.

On a new refresh host, copy the approved national model from the existing
refresh host or its backup to
`outputs/releases/phase14-open-nb-incumbent-calibrated-v1/model/approved_model.rds`.
Verify its SHA-256 against `model_sha256` in the adjacent release's
`model_contract.json`. The serialized model includes its training history.
Git carries the release contract and calibrator. The ordinary online refresh
recreates the raw UEFA stage cache from the accepted feed.

## Refresh and publication

```bash
# Complete refresh and public deployment, with independent HTTP read-back.
bash scripts/auto_update_competition_dashboards.sh --cl-forecasts=approved

# Complete local production refresh, with public push deferred for inspection.
bash scripts/auto_update_competition_dashboards.sh --cl-forecasts=approved --skip-push

# Retry the exact validated installed batch after a push/deployment failure.
bash scripts/auto_update_competition_dashboards.sh --publish-only

# Re-render accepted production outputs after a presentation correction.
bash scripts/auto_update_competition_dashboards.sh --cl-forecasts=approved --restage-only --skip-push

# Score newly registered official knockout legs using the accepted draw and ratings.
# Keep the accepted tournament simulation, and publish after normal validation.
bash scripts/auto_update_competition_dashboards.sh --cl-forecasts=approved --restage-only --refresh-leg-forecasts

# Resume a retained failed computation whose outcome-writing stage completed.
bash scripts/auto_update_competition_dashboards.sh --cl-forecasts=approved --resume-failed RUN_ID --skip-push
```

The default is 10,000 simulations, four workers and seed 15017. Use
`XGELO_NL_SIMULATIONS` / `XGELO_NL_WORKERS`, or `--simulations N --workers N`,
to change production resources. Publication requires at least 9,600 draws:
the worst-case 95% pointwise Monte Carlo half-width is at most one percentage
point. These intervals describe sampling noise, not model accuracy or a
simultaneous confidence guarantee across all clubs and events. The former
100-draw output is preview precision and cannot pass the new publisher.

Each production refresh captures its genuine input/knockout handoff once,
runs a 1,000-draw comparison followed by the selected production count, audits
probability bounds/rank mass/knockout participant mass/nesting, and writes
convergence and timing evidence under `logs/competition-refresh/benchmarks/`.
The selected simulation is reused for the outcome bundle. There is no second
production Monte Carlo run within one refresh. Measured runtime depends on
the machine and simultaneous work; consult that run's report rather than
estimating completion from a small smoke test.

The outcomes builders stream league simulation traces into checkpoints under
the ignored `data/cache/simulation-runs/` directory. For a resumable CLI run,
pass `--run-dir <private-path>`, then repeat the command with `--resume`. Keep
the same inputs, seed, simulation count and `--chunk-size`. The worker count
can change on resume. For Champions League, set `--information-cutoff-utc`
explicitly so the command reuses the same cutoff. A resumed Champions League
run reuses the league simulation and recomputes the subsequent knockout
projection when its inputs are complete.

Nations League ratings are rebuilt locally for this edition from pre-edition
national Elo seeds and accepted completed NL results, under the existing Elo
policy. Global national ratings and WC artifacts are not rewritten. The state
binds the local ratings, provenance, source and policy bytes and verifies a
read-only rating replay. Per-team latest evidence and consumed-result counts
must reconcile with accepted results. Outcomes must bind that exact state and
source; a new rating input requires new simulations. Publication also requires
real UTC timestamps ordered from source capture through outcome generation to
page generation. A recent feed check cannot conceal stale predictor inputs.

The UEFA season response contains league and knockout fixtures. The group
standings use the 156 league matches. A separate draw capture supplies the
quarter-final and promotion/relegation legs and fixes the semifinal paths.
The normal refresh also scores confirmed future legs using the approved
national release and edition-local ratings at the capture cutoff. Each forecast
covers 90 minutes and uses the stadium country when UEFA supplies it. Until
then the model assumes the listed home side has home advantage. Return-leg
forecasts exclude the first-leg aggregate. The tournament simulation determines
progression across both legs. The knockout tree follows the registered draw through
both semi-finals, the final and third-place game. Selecting a country highlights
its route. Promotion and relegation play-offs remain separate.

The controller acquires sources and builds state, outcomes and all three
routes inside a private workspace. Before installing, it checks exact public
inventory and hashes, accepted source/release/outcome authority, freshness,
probability policy and fixture lifecycle. It refuses installation when
managed inputs or runtime code changed during the build. Atomic directory
exchanges keep each incumbent directory visible until its replacement is
ready; the public three-route directory is installed last as one batch.

Approved release bytes are also checked for concurrent changes. When CL
predictions are disabled, unrelated club-release work cannot invalidate an
otherwise unchanged national-team refresh. Failed private workspaces are
retained in owner-only directories under `logs/competition-refresh/workspaces/`;
their exact paths appear in run
records. Nations League dependency readers stop at the nearest code root
containing `R/competition` and `scripts`, even without `.git`. They must not
climb out of a private snapshot to read an enclosing operator checkout's source
hashes, rules or forecast inputs. After installation, accepted data/outcomes are durable in the operator
checkout and the temporary copy is removed. Cleanup errors are recorded
separately and do not prevent valid publication.

On APFS the controller uses independent copy-on-write snapshots for staging,
backup and recovery. Elsewhere it falls back to copying each file.

The isolated publisher uses a sparse checkout of current remote `master`
for `docs/competitions/`. It retains the full Git index, verifies the staged
paths and bytes, commits only those pages and pushes without force. It then
checks all 14 public files against the validated hashes over HTTPS before
reporting a verified deployment. The operator checkout and unrelated edits
are preserved.

CL match predictions default to disabled while the team-strength model has
not passed calibration QA. `--cl-forecasts approved` still requires the real
approved release and all forecast gates; the flag cannot grant authority.
Tournament projections need their own connected model/rules/draw authority.
The scheduled job requests the approved CL mode. Include
`--cl-forecasts=approved` in manual full refreshes and restaging commands
to retain the approved Champions League forecasts.

The installed CL presentation adapter reads persisted tournament outputs through
the fixed production reader and rechecks their genuine authority at publication.
The independent public-count audit checks arithmetic only. It cannot authorize a
model or projection. Slow reads use fresh actual clocks; fixture rows are
repartitioned before rendering, and match/tournament cutoffs remain separate.
An unconfirmed league fixture reaching kickoff blocks its persisted production
outlook. Default disabled mode does not invoke club inference or simulations.

The installed R4.6.2 native `iconv` was observed producing different normalized
keys for the same reviewed accented club name. This can fail the history
identity audit and surface as `protocol_state_invalid` / `Runtime fold authority
exists without accepted history`, even when the protocol JSON and its self-hash
are valid. Do not retry until an intermittent pass or rewrite approval hashes.
The repair must use deterministic normalization, audit derived alias keys against
every approved raw-name identity, and regenerate affected history/fold parents.
The project requires exact review of replacement fold parents and a genuine
evaluation/refit/release after the core code identity changes. The current
repair and evidence are tracked in the non-WC operations ledger linked above.
CL match and tournament forecasts stay disabled until their independent runtime,
model-quality and tournament-readiness checks pass.

## EURO qualifying

A full refresh checks the [UEFA group matches](https://www.uefa.com/european-qualifiers/fixtures-results/)
after rebuilding the Nations League projections. The accepted display preview
stays separate from model inputs. Inspect the live source without changing
accepted files, installation receipts or the public site.

```bash
Rscript --vanilla scripts/refresh_euro_qualifying.R --check-source
Rscript --vanilla scripts/refresh_euro_qualifying.R --check-support
```

- The source check compares all 192 UEFA fixture IDs, competition, group,
  matchday, team identities and group rosters against the pinned draw in
  `data/competition/rules/euro_2028_match_ids.csv`. The draw fixes the slots.
  UTC times, participating countries and results must come from UEFA.
  A placeholder can resolve only to the correct winner or loser of its
  registered two-legged Nations League quarter-final. All 54 teams,
  12 groups and 192 confirmed UTC kickoffs are required.
- EURO qualifying uses the [EURO scoring selector](../outputs/releases/euro/approved_release.csv).
  The [0–80 release](../outputs/releases/euro/euro-2028-open-nb-g80-v1/release_manifest.csv)
  pins the national selector, parent manifest, model, calibrator, evidence
  dates and calibration gate. Both edition registry entries continue to
  identify the same national fit. Nations League retains its 0–40 grid.
  The EURO selector cannot authorize publication or replace a missing
  national release. A change to either selected artifact requires review.
- The support diagnostic checks the identified, timed future fixtures
  against the current accepted Nations League ratings. It reports the
  selected EURO release and checks omitted probability both by summing
  the goal probabilities and by calculating the upper tails directly.
  `unsupported_pairs = 0` applies only to `timed_pairs`. Always check
  `source_ready`, `pending_slots` and `missing_utc` separately.
- Every unplayed group fixture and simulated play-off pairing requires the
  full 81 × 81 grid. Check the original omitted mass against `1e-10` before
  using the normalized grid. The validator checks the range, all 6,561
  unique cells, probability sum and release identity again on read-back.
  Ratings and venues can change. One unsupported match blocks the candidate.
  Do not trim the rating difference, drop the match or use a wider grid
  for individual fixtures.
- To check the historical impact, run `Rscript --vanilla tests/euro_score_history.R`
  from the project root with the archived Phase 09 score distributions.
  The test authenticates the original grid file, verifies every overlapping
  probability, extends each negative binomial margin and applies the same
  12 chronological calibration fits. It compares all 630 matches under
  the original scoring rules. This read-only test grants no release authority.
- Run `Rscript --vanilla tests/euro_score_scenarios.R` against the accepted
  Nations League ratings to stress all 2,862 ordered home play-off pairings
  and every group fixture across the 16 quarter-final assignments and three
  venue classifications. The test independently calculates win, draw and
  loss probabilities from the two goal distributions and applies the frozen
  calibration with the acceptance test's reference implementation. These
  hypothetical cases include pairings that may never occur. A real release
  must recheck the actual fixtures and ratings.
- A full run records `euro_qualifying` in the controller's JSON receipt.
  `pending` lists unresolved slots, UTC times or match statuses. `blocked`
  gives the cause of an input, model or verification failure. Before first
  activation, either outcome discards that private candidate, allowing the
  other competitions to refresh with the existing fixtures-only EURO page.
  A process timeout, invalid receipt or failed active refresh stops the batch.
  Recovery and restaging never turn an incomplete candidate into a release.
- The controller checks registered raw bytes, official completed scores and
  full UEFA card timelines, including staff and second cautions. Raw event
  pages stay in the ignored `data/competition/rule_inputs/uefa_euro_2028_qualifying/events/`
  cache. Only their checksums contribute to forecast provenance. The existing
  national Elo policy uses its pre-edition seed, accepted Nations League group
  and two-leg results, and completed EURO qualifiers known at capture.
  The Nations League finals at a host venue are excluded from home-and-away
  rating updates. When UEFA supplies a stadium country it determines venue
  for future forecasts. Otherwise the listed home team has home advantage.
  Only completed results count for standings and discipline.
- The approved calibrated 1X2 distribution selects a match outcome, then
  the conditional score grid selects the score. The simulation derives
  group places and the cross-group ranking, excluding matches against the
  fifth team where required. It assigns 20 direct places, up to two host
  places and the remaining places via play-offs, using the settled Nations
  League interim ranking and the registered draw conditions. The simulation
  uses uniform legal draw assignments and the existing fair tie resolution
  when extra-time goals are unavailable. Hypothetical matches have no public
  dates or fixtures. See UEFA [Article 16](https://documents.uefa.com/r/Regulations-of-the-UEFA-European-Football-Championship-2026-28/Article-16-Path-formation-play-offs-Online)
  and [Article 17](https://documents.uefa.com/r/Regulations-of-the-UEFA-European-Football-Championship-2026-28/Article-17-Match-system-play-offs-Online).
- A validated private candidate requires 10,000 simulations with seed
  16017, equivalent reordered and repeated runs, two fresh-process replays,
  identical read-backs of 11 state and nine outcome artifacts and a
  consistent allocation of 24 places. All existing three-route checks and
  independent publication checks still apply. The EURO job has a four-hour
  processing limit for its five simulation runs. The active page hides odds
  after the first unconfirmed result reaches kickoff or the 48-hour source
  window expires. A completed game displays its result instead of odds.

The [Phase 16 verification plan](../.planning/milestones/v3.0-phases/16-euro-qualifying-activation-and-play-off-rules/16-VERIFICATION.md)
calls for inspection of the first real post-draw package. On the first
successful trial the controller writes a private copy under
`logs/competition-refresh/euro-review/<run-id>/` and records
`euro_review.status = awaiting_review`. EURO stays on the schedule preview.
Inspect the source manifest, group and fixture IDs, confirmed UTC kickoffs,
results, host and Nations League ledger, policy identifiers, replay receipt
and suppression reasons against UEFA. After that inspection, run a manual
refresh with the reviewed run ID.

```bash
bash scripts/auto_update_competition_dashboards.sh --cl-forecasts=approved --euro-reviewed RUN_ID
```

This rechecks the full feed, ratings, model and replays. The first release
must match the inspected fixtures, scores, policy, model and allocations.
A changed package needs fresh inspection. Subsequent refreshes of an active
edition continue through the ordinary publication checks.

The offline first-activation rehearsal requires the pre-draw snapshot,
eight upcoming Nations League quarter-final legs, the approved local release
and current CL facts. It uses synthetic quarter-final scores and a fully
timed test draw in a temporary directory. The starter ratings are identical
to the accepted national seed file. It checks both release identities and
the shared model and calibration hashes alongside the actual forecast,
replay, installation and publication validators. The test renders CL facts
only in that directory. Nothing is pushed.
Allow time for several full simulations. Add `--browser` with Playwright
available to exercise the active page before the directory is removed.

```bash
python3 -B tests/euro_forecast_rehearsal.py --run
```

## Run records and monitoring

```bash
python3 scripts/check_competition_refresh.py --write-observation
```

Inspect `logs/competition-refresh/`:

- `current.json`: current/latest run, phase, controller PID and child PID.
- `runs/<run-id>.json` and `.log`: UTC stages, exit status and timings.
- `last-success.json`: last completed local refresh, with publication state.
- `last-public-success.json`: last completed refresh with verified HTTP bytes.
- `validated-install.json`: exact installed-batch receipt used for push retry.
- `alert.json` and `health.json`: latest failure/local-only/health observations.
- `install-journal.json` and `backups/`: interrupted installation recovery.
- `private_workspace_path`, `workspace_retained`, `managed_inputs_before` and
  `approved_releases_before` in a run: retained-computation provenance and the
  comparisons required before resuming it.
- `benchmarks/<run-id>/`: simulation timing, convergence, probabilities and
  sampling intervals, retained even if a later rendering/publication fails.

Health fails for an unheld/reused controller PID, a mismatched lock, a run over
12 hours old, a terminal error, no recent success (48 hours), unverified public
publication, stale quantitative feeds, invalid public inventory, or inadequate
simulation count. A local-only run is not reported as a healthy public update.
Source-as-of, source-check and generation timestamps have different meanings;
unchanged results do not establish that the feed was checked recently.

The recurring app health monitor should inspect these records, compare its
previous observation and report a new failure, stale state or recovery. Its
automation id and verification evidence are recorded in the repair ledger
after installation. The app monitor requires the computer and app to be
running; the separate launchd refresh requires the logged-in Mac to be awake.

## Scheduler installation and verification

```bash
bash scripts/install_competition_dashboards.sh

# After a successful manual refresh, add a real near-term calendar occurrence.
bash scripts/install_competition_dashboards.sh --verify-in-minutes 3

launchctl print gui/$(id -u)/com.xgelo.competition-dashboards
```

The normal schedule is 03:00 local time, using the same controller as a manual
run. Installation probes R first, refuses to replace an active refresh, and
restores the previous loaded service and plist if verification fails. It only
manages `com.xgelo.competition-dashboards`; WC services are outside its scope.
After the real verification occurrence completes, reinstall without
`--verify-in-minutes` to remove that extra calendar entry. Check the new run's
`trigger=scheduled`, terminal status, log, source dates, public read-back and
launchd exit code; a loaded plist is not proof of a successful run.

The corrected pipeline passed the ordinary 03:00 Vienna occurrence on
6 November 2026: run `20261106T020002Z-6a4b8a15` completed at04:12:53Vienna,
with launchd exit0 and all14 public files verified. Its fixed-seed1k/10k stages
took266.297/3390.636seconds on this Mac with four workers; the full run took
72minutes51seconds. These elapsed observations are not latency guarantees.
Both numeric outputs reproduce the corrected manual computation exactly.
The source check, projection clock and page generation remain separate.
Detailed evidence is recorded in
`.planning/operations/non-wc-release-acceptance-2026-11-05.md` and the immutable
`logs/competition-refresh/browser-evidence/scheduled-corrected-59a3099ee231/`
archive. The ordinary calendar has no extra verification entry.

## Failure recovery

1. Read the latest run JSON and its exact log. Fix the reported runtime,
   connectivity, source, model or validation problem. Do not weaken a gate or
   substitute preview projections to obtain a green status.
2. If source/build validation failed, accepted local inputs and public pages
   were never installed. Rerun the normal controller after resolving the cause.
   If outcome-writing completed and the workspace was retained, use
   `--resume-failed RUN_ID` to clone that computation with the current repaired
   runtime. It repeats full production gates, never invents source timestamps,
   and never reconstructs simulation outputs from summary probabilities.
   Recovery rejects changed accepted operator inputs/approved releases, invalid
   retained paths/ownership, stale sources and inadequate precision. The original
   failed workspace is preserved for inspection.
3. If installation was interrupted, rerun the controller. Under its exclusive
   lock, it restores an `installing` transaction from the durable backups.
   A `preparing` transaction has not swapped any roots and is left untouched,
   preserving edits made before a preparation crash. Do not delete backups
   while the journal says `installing`.
4. If the installed candidate is valid but push or deployment failed, use
   `--publish-only`. The exact install receipt, byte/schema checks and genuine
   current authority gates are repeated. An edited or now-stale candidate is
   rejected and requires a full refresh. No new Monte Carlo run is needed for
   an unchanged valid publication retry.
5. On non-fast-forward push, retry publication so the isolated publisher starts
   from the new remote head. Never force-push or reset the operator checkout.
6. For presentation-only changes to already installed accepted inputs, use
   `--restage-only`. It performs all ordinary authority, precision, freshness,
   byte, input/code comparison and installation gates without source acquisition
   or new Monte Carlo work. It is a manual retry mode and cannot be selected by
   the scheduled job.

An installation rollback restores every managed root from the same backup.
Public rollback also uses an atomic directory exchange. Errors preserve the
last-success record and create an actionable failure record. Temporary
preparation debris after an abrupt process kill may be removed only after
confirming no controller holds the refresh lock and the journal is not
`installing`.

## Focused regression checks

```bash
python3 -m unittest discover -s tests/operations -v
bash <<'BASH'
  source scripts/lib/rscript_runtime.sh
  xgelo_resolve_rscript || exit 1
  "$R_SCRIPT" --vanilla -e 'testthat::test_file("tests/testthat/test_euro_score_release.R", stop_on_failure = TRUE)' || exit 1
  "$R_SCRIPT" --vanilla -e 'testthat::test_file("tests/testthat/test_euro_live_forecasts.R", stop_on_failure = TRUE)' || exit 1
  "$R_SCRIPT" --vanilla -e 'testthat::test_file("tests/testthat/test_nl_simulation_precision.R")' || exit 1
  "$R_SCRIPT" --vanilla -e 'testthat::test_file("tests/testthat/test_non_wc_dashboard_readiness.R")'
BASH
```

The regression commands use the same probed runtime resolver as production;
they do not require a bare `Rscript` command on PATH.

Operational tests use temporary files and independent fault cases: runtime
discovery, timeouts, locking, stale sources, hash/inventory tampering, preview
precision, expired fixtures, recovery after a real preparation-process crash,
concurrent edits, installed-before-push retries, actual Git index bytes,
scheduler rollback and failed public read-back. They do not make live provider
requests or mutate production publications.
