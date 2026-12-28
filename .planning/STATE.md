---
gsd_state_version: 1.0
milestone: v4.0
milestone_name: UEFA Champions League Forecast Dashboard
current_phase: 20
current_phase_name: ucl-rules-state-and-tournament-outcomes
status: in_progress
stopped_at: Verified the dashboard integration. EURO forecasts await complete official fixtures, review and live checks.
last_updated: "2026-12-28T13:09:50Z"
last_activity: 2026-12-28
last_activity_desc: Reproduced 36 CL forecasts and 24 Nations League leg forecasts. Checked all 192 EURO fixtures.
progress:
  total_phases: 5
  completed_phases: 2
  total_plans: 24
  completed_plans: 24
  percent: 40
---

# xGelo Project State

## Project Reference

See: `.planning/PROJECT.md` (updated 2026-09-19)

**Core value:** Accurate, calibrated football forecasting without dependence on paid data feeds.
**Current focus** — Phase 20 reproducibility evidence

## Current Position

The [dashboard integration](operations/competition-integration-2026-12-27-PLAN.md)
passed all 146 R suites and 153 Python tests with their current or frozen
inputs. The approved CL v3 and national models, calibration, tournament
policy and publication gates are unchanged. The independent reader verified
all 14 staged files. [PR #3](https://github.com/DavidZenz/xGelo/pull/3)
tracks the merge and public Pages verification.

On 28 December, private checks using the 11:02 UTC feeds reproduced all
36 CL match forecasts and all 24 Nations League leg forecasts. UEFA
confirmed 186 of 192 EURO kickoff times. Eight places still depend on
four Nations League quarter-finals. All 139 fixtures with identified
teams and confirmed times passed the 0–80 score check. EURO stays
fixtures-only until its inputs are complete and the first real candidate
passes live validation and review.

The [GitHub test repair](https://github.com/DavidZenz/xGelo/commit/ea289d62d5e56bdfe1f114791b13a5a11a212a6d)
also passed all 13 Phase 19 suites against the earlier GitHub checkout.
[Deployment 516](https://github.com/DavidZenz/xGelo/actions/runs/52110169301)
kept all 14 published files unchanged. At 12:43 UTC the three public
dashboards showed 36 CL forecasts, 24 Nations League leg forecasts and
192 EURO fixtures with forecasts off.

The [27 December CL regression rerun](operations/cl-history-test-PLAN.md)
verified the accepted history and blocked cases separately. All 13
Phase 19 suites passed. The wider rerun passed 7,609 assertions across
78 current and four historical R suites, plus 130 Python tests. The
independent reader verified all 14 files in the installed batch.
The model, calibration and publication gates are unchanged.

The [27 December EURO scoring release](operations/euro-g80-PLAN.md)
uses a separate 0–80 grid, the approved national model and the same
calibration and publication gates. All eight score-range failures cleared.
All 139 identified and timed fixtures passed, as did the 10,000-draw
private rehearsals and the independent three-dashboard read-back.
The [public EURO page](https://davidzenz.github.io/xGelo/competitions/euro-qualifying/)
still shows fixtures only. Eight team slots and six UTC times remain
unresolved. First activation requires complete official inputs, fresh
checks and inspection of the real candidate. The rehearsal grants no
authority to publish.

The [26 December release](https://github.com/DavidZenz/xGelo/commit/32a816039be3f17d5de781f69061ab2e9212e43d)
passed all 19 stages with 10,000 fresh simulations each for NL and CL.
All 14 public files matched the tested batch. The [Nations League knockout tree](https://davidzenz.github.io/xGelo/competitions/nations-league/#knockout)
passed desktop and mobile checks of all eight routes and 32 displayed chances.
The EURO reader verified one settled NL rank per team for all 54 teams.
The [EURO refresh](../docs/NON_WC_OPERATIONS.md#euro-qualifying) now checks the official
draw, ratings, group results, play-offs and qualification totals in isolation.
The [26 December check](operations/nl-tree-euro-forecasts-PLAN.md#live-euro-activation-status)
found eight unresolved places and six missing UTC kickoffs. At that time
eight of 139 identified and timed fixtures exceeded the 0–40 score limit.
EURO predictions stayed off. The 10,000-draw offline
rehearsal passed both fresh-process replays, independent publication validation
and browser checks for every test forecast. Its synthetic inputs were discarded.

The [25 December dashboard release](operations/national-redesign-PLAN.md) extended the CL layout to both national competitions.
The Nations League page shows 24 official knockout legs. EURO qualifying retains 192 fixtures with forecasts off.
All three pages kept their data rows, models and publication checks.

The [24 December dashboard release](operations/cl-redesign-PLAN.md) added interactive CL views to the existing renderer.
It retained the 10,000 simulations, model and publication checks. The public bracket illustrates a possible draw.

The [revised proposal](../data/club/production_protocol/review/calibration-revised-2026-12-22/README.md)
uses fixed odds ratios, partial draw pooling and 5% raw Elo probabilities.
Its two development gaps were 0.01558 and 0.01458, above the 0.01000 limit.
The [owner approval](../data/club/production_protocol/review/calibration-revised-2026-12-22/owner_review.json)
covers the revised method, four sources, 72 mappings and eight folds with
32 exact role sets. Both [independent evaluations](../outputs/club_model/diagnostics/revised-2026-12-22/README.md)
passed all 24 unchanged gates. All eight pairs of serialized outputs matched
byte for byte. The calibration gap was 0.009657 against a 0.010000 limit.
The 340 unique domestic matches have now been assessed in both fold families.
All 36 current clubs have connected history. No assessment outcome entered training.

CLUBMOD-04 and UCLOUT-01 are complete. The [promoted Elo model](../outputs/releases/club/club-v3-4a1b78ff0cbfc6cee30c3b9a/reports/model_card.md)
provides calibrated home, draw and away probabilities for all 36 upcoming fixtures.
The [public dashboard](https://davidzenz.github.io/xGelo/competitions/champions-league/)
also shows 108 completed fixtures. All 14 published files matched the staged batch.
The owner approved the [41-file tournament inventory](../data/competition/rules/reviews/ucl-forecast-policy-v1/review_manifest.csv)
with all six assumptions unchanged. The independent reader accepted the corrected
rank export. The [release record](operations/cl-revised-release-2026-12-22.md)
documents the live pre-draw predictions for all 36 clubs. This release reused
the saved simulation, so UCLOUT-06 still needs an independent repeat run.

## Previous forward evaluation

On 22 December the owner approved the 40-file tournament policy and the
24-file calibration proposal. The normal simulator recognizes the decision
and reads coefficients for all 36 current clubs. All 36 share connected history.
The installed venue model remains ineligible for public forecasts.

The [exact forward inventory](../data/club/production_protocol/review/calibration-2026-12-22/forward/README.md)
has 20 folds, 80 role sets and 498 unique assessments. R and Python agree on
every membership. The owner separately approved these exact sets on 22 December.
Both fresh training runs matched byte for byte on every fold. Independent replay
confirmed the [evaluation](../outputs/club_model/diagnostics/forward-2026-12-22/README.md).
Elo beat venue on ranked probability score in 19 folds, but its calibration
gap was 0.032286 against a 0.010000 limit. No assessment result was added
to training. A different challenger requires fresh assessment evidence.
Neither the release selector nor the dashboard changed during this experiment.

The seven affected tournament and live suites passed in fresh R sessions.
Running them in a shared process exposes a pre-existing global dependency
in the sealed pending-policy test at test_ucl_live_outcomes.R line 68.
The integration suite loads the real reader globally. Its approved response
then conflicts with that test's assumption of an absent or pending reader.

## Earlier audit on 5 December

The selected retained venue release and all seven
artifacts verify. Elo still fails exactly one of24 gates: calibration delta
0.0261580183363702 exceeds0.01. The40-file tournament-policy decision remains
pending; no response or promoted model is inferred. All4656 protected files
remain unchanged and no tournament publication pointer exists. The same model
prerequisite persisted across three resumed goal turns; independent runtime,
policy-review and publication work is now complete up to that boundary.
The audit supports marking the full non-WC goal blocked, not complete.
Evidence: `.planning/operations/cl-production-blocker-audit-2026-12-05.md` and
its JSON sidecar. The existing nightly factual/NL updater continues configured.

5 December policy follow-through: the old pending CL tournament inventory had
six stale artifact hashes. Its refreshed 40-file manifest is
`b5e7db75c0eab9d8c02117fadd83e78588cd6f74b0b25f0df069f1bc853ac819`.
The six modelling assumptions are unchanged. Independent R/Python byte checks,
36 current club coefficient identities, nine calendar slots and 36 tournament
cases/297 assertions pass. The normal fixed policy reader still returns
`future_matchup_policy_not_approved`; the owner decision remains pending.
All 4,656 protected files remain unchanged. Review package:
`data/competition/rules/reviews/ucl-forecast-policy-v1/README.md`.
Evidence: `logs/cl-policy-review-20261205/verification.json` and
`.planning/operations/cl-policy-review-2026-12-05-PLAN.md`.
This separate review does not change the already accepted normalization/fold
approval, model calibration requirement or unavailable CL predictions.

Current at 5 December: scheduled run `20261205T020005Z-ee049166` completed at
03:05:35 UTC with verified publication `27006d416f270d54510b1f0f39d78e3f3bd9d9c1`.
All 14 public files matched. Health is healthy/verified with no problems.
Nations League uses 10,000 simulations and all 156 accepted completed results;
its 24 official knockout-leg forecasts are available. The scheduled 1k/10k
benchmarks took 242.800/2443.217 seconds. Worst 95% pointwise sampling
half-width is 0.9798 percentage points; model uncertainty is excluded.

Runtime commit `93a171a` connects the current fixed CL CLI replay, approved-mode
scheduled builder and 14-node target graph. Its 52 R cases/362 assertions and
117 operational cases on each of Python 3.9.6 and 3.15.2 pass. The complete
104-target script loads normally. An actual adapter invocation returned
`team_strength_model_not_promoted` and created no tournament publication.
The normal approved-mode renderer returns 36 clubs, 90 completed results,
54 future fixtures and zero forecasts, with no expired upcoming rows. Its
calibration absence is explicit. Commit `0c08c3d` adopts the five existing
forecast safeguards after 30 cases/212 assertions passed. All 4,630 captured
model, history, public, WC and pre-existing edit files are unchanged.
Plans and evidence: `.planning/operations/cl-runtime-integration-2026-12-05-PLAN.md`,
`.planning/operations/cl-forecast-guard-adoption-2026-12-05-PLAN.md` and
`logs/cl-runtime-integration-20261205/`.

Current public read-back independently matched all 14 files to local bytes.
All three routes returned HTTP 200 on desktop and mobile; all 12 local/public
screenshots were viewed. No page errors, failed resources, broken images or
page overflow were found. CL shows Results only, NL shows Live forecast and
EURO shows Awaiting draw. The browser reports and screenshot hashes are in
`logs/cl-runtime-integration-20261205/final-followthrough-verification.json`.
This verifies the existing scheduled publication; no new publication occurred.

No normalization or replacement-fold approval is pending: the owner's accepted
7 November decision is installed. No new training or publication was performed
on 5 December during this runtime verification. Elo's unchanged 23/24 gate
result still prevents team-strength promotion. Eligible CL qualification/winner
production and applicable tournament-policy authority remain unfinished;
the active non-WC goal is not marked complete. EURO retains its explicit
pre-draw readiness gate and original accepted-source timestamp.

The following dated entries retain the earlier operational evidence.

On 13 November the legacy Phase 13 regression repair passed all seven suites:
82 cases and 852 assertions with zero failures, errors, warnings or skips.
Publication fixtures now use fixed synthetic captures and the genuine approved
selector. Registry hash migration also honors the explicit accepted-data root
through blocked recovery and capture-only updates. All 609 managed files and
86 protected WC/global/release/LaunchAgent files stayed unchanged. Verification:
`.planning/operations/phase13-legacy-tests-2026-11-13-PLAN.md`.

On 13 November the nested refresh workspace root leak was repaired in commit
`7598061`. Normal run `20261113T093821Z-0455ecf2` rebuilt NL local state from
112 completed results and completed genuine 1k/10k simulations. All authority,
precision and publication gates passed; all 14 HTTPS files verified at
10:29:05 UTC, public commit `522e32fdc085586fb70120585605ce7e5d8cb7d0`.
Health is healthy/verified with no problems. The 86-file protected inventory,
including WC/global/releases and both scheduler plists, stayed unchanged. Recovery details and historical test
baselines are in
`.planning/operations/non-wc-workspace-root-2026-11-13-PLAN.md`.

On 7 November the owner accepted normalization/fold package 19943dc9…. The
exact 77-file migration was installed with a backup and passed the installed
normalization tests. Production readers verified 16,277 historical matches,
26 folds and 104 byte-identical role sets. The existing review command applied
the owner's package-bound decision and selected the ready production fold
generation `club-folds-da91b492da31bc8ee4ad8ab6`.
Evidence is in `logs/club-model-runs/20261107T102350Z-normalization/`.

The production rerun completed in 33 minutes 13 seconds against accepted source
`ucl-live-20261107104025`. Both fresh 26-fold passes produced the same execution
hash. Fold metrics and gate reports matched the previous run byte for byte.
Elo passed 23 of 24 promotion gates. Its fixed-bin calibration error delta was
0.0261580183363702 against the 0.01 maximum. The controller refit and selected
the venue baseline in `club-v2-722003eeacbcc4875c4fc8dd`. All seven release
artifacts and 34 protected files passed independent hash verification. Public
CL predictions remain unavailable because team-strength calibration failed.

The 7 November three-dashboard batch was `phase21-525f8f17f35d0955184709aa`, public
commit `20c877a9bb1086ea9b7896976343a53196f63b24`. Recovery run
`20261107T103146Z-211cd77d` restored 40 exact dependencies in a new private
workspace and reused the completed 7 November scheduled simulations. All ten
installed NL outcome artifacts match the retained run, all 14 public files
verified, and the refresh monitor reports healthy. Commit `74060f8` moves new
staging workspaces out of system temporary storage.

Active user goal (5 November): repair the shared non-WC refresh and public
Nations League / CL / EURO dashboards. The complete acceptance ledger is
`.planning/operations/non-wc-refresh-2026-11-05-PLAN.md`; formal milestone
completion below is not inferred from implementation or fixture tests.
The three public routes previously served batch phase21-7c5d428f81d9cc8f3c8d8fe8,
commit6ba71fd708ff3eac69836a5e33fc6fb1ce2db1a1, verified03:45:41UTC6November.
Code commitd04604f installs the compatible guarded CL publication/current-clock
repairs. Restage24154d77 and publish-only8114e911 reused accepted numerical
outputs; independent comparison proves only batch/page/freshness/derived-age
metadata changed. Both genuine authority stages passed. All14HTTPS bytes match,
Pages42158439510 succeeded and the connected GitHub check confirms14competition
paths only. All12local/public desktop/mobile screenshots were viewed with clean
DOM/network/console/lifecycle checks. The76-file immutable archive is
logs/competition-refresh/browser-evidence/publication-integration-6ba71fd708ff/.
All190runtime files stayed fixed during this transaction;4501club data/release
files,34protected files and both LaunchAgents stayed byte-identical. Health is
healthy/verified and the refresh lock is unheld. Source/projection dates below
remain from the genuine scheduled computation; the new page time is03:42:39UTC.

The genuine corrected scheduled input release is batch
`phase21-4b26fbad383457fa09414ce3`, published by the actual ordinary03:00Vienna
run `20261106T020002Z-6a4b8a15`, commit
`59a3099ee231a70846ffe6465d77806436cd303c`. It started02:00:02UTC and finished
03:12:53UTC6November. All14 HTTPS files matched; Pages push run42155042623
succeeded and the connected GitHub check confirms exactly14 competition paths.
All12 local/public desktop/mobile screenshots were viewed, matching the new
embedded/fetched batch metadata and timestamps with no navigation, resource,
console, overflow or lifecycle failures. The77-file byte-verified archive is
logs/competition-refresh/browser-evidence/scheduled-corrected-59a3099ee231/.
Health is healthy/verified with no problems. All187 runtime files and HEAD stayed
fixed through the transaction; all34 protected files, public WC and its separate
LaunchAgent stayed byte-identical. The earlier corrected manual release bb580182
and its51-file archive remain historical evidence.

Nations League is now synchronized end to end. Edition-local Elo replays all104
accepted completed results for54 teams, preserving global/WC ratings and model
releases. All52 forecasts cite actual October evidence; corrected probabilities
differ from the old July inputs.
All11 durable state rows are valid, and standings/form tables are populated.
The corrected manual1k/10k simulations took243.194/2115.445seconds; the genuine
scheduled stages took266.297/3390.636seconds with966events all resolved. Both
1k and10k event-probability CSVs reproduce the corrected manual computation
byte-for-byte under the unchanged result semantics and seed. Independent Python
checks pass rating replay (max5e-12rounding),
432 factual statistics, future coverage, probability/rank/stage mass, nesting
and Wilson intervals. Worst95%pointwise sampling half-width0.979794pp; model
and simultaneous uncertainty are excluded. New10k differs from old July-input
10k on486events, max10.12pp; this proves synchronized recomputation, not accuracy.
Current public source-as-of02:00:11, state/forecast generation02:01:28, real
projection clock02:02:08 and current page generation03:42:39UTC.

The first corrected run43260883 completed its validated outcomes then failed
safely on a new validator's incorrect manifest-column expectation. The repair
checks all seven real state-parent edges and simulation/source/clock bindings,
including durable blank/null cells;64focused assertions and the actual retained
bundle pass. Commit7637d1d records the fix. Guarded recovery0a4894f1 reused the
complete sources/forecasts/10k output, passed staging/current authority and
installed it; publish-onlybda3b9f8 then verified the public release. The failure
remains recorded as failed. No probabilities or outcomes were rebound.

The corrected ordinary calendar run is now verified end to end. Parent PID1,
its actual matching-PID held lock and four live R workers were observed. Launchd
records runs1/exit0 and its unchanged03:00 calendar; the lock is released. The
run used system Python3.9.6 and discovered R4.6.2, with no manual dispatch or
render-only shortcut. Its total elapsed time was72minutes51seconds. All installed
input/factual/probability/precision checks passed independently. Earlier actual
calendar223105Z-d54f2aca used old July inputs and remains historical only. The
runtime/HEAD freeze for the corrected transaction has ended.

CL has36clubs,72completed/72future fixtures and explicit disabled predictions.
The corrected genuine26-fold evaluation retained venue release
`club-v2-626fedd0dd54b8309923855e`; Elo23/24 gates pass but calibration
delta0.026158 exceeds0.01. Tournament production remains incomplete/gated.
The installed deterministic club-name repair preserves 407 raw mappings, 343
club IDs, 16,277 match results and all 104 role sets across 26 folds. The CL current-roster scope
fix is installed. Reader, lossless writer/final semantics, fixed runtime and
persisted-outcome presentation/validator repairs are now installed after33cases/
205assertions through normal test_dir, plus installed runtime/consumer83 and
existing live-outcome/future-integration regression checks. These CL tests use code-only
temporary roots; no source/model/fitting/production MC or owner decision changes.
The original publication integration preserved all 16 R/club sources and 34
protected files. CLI replay and targets remain private
pending their exact post-normalization prerequisites. The private approved-mode
scheduler package now
pass111 operational cases on each Python runtime. A combined code-only future
normalization/CLI/targets/runtime/consumer/clock overlay passes56cases/412assertions
through ordinary test_dir, including the real14-node/14-edge scoped target run.
The compatible publication/current-clock subset is now installed against actual
main as12 exact files, without the private normalization/CLI/targets/scheduler
overlays. Candidate and installed normal test_dir pass33cases/232assertions;
all98operational cases pass on Python3.9.6 and3.15.2. The real read-only R
publication validator accepts the current14-file batch. All18core dependencies,
4501club data/release files,34protected files and14public files stayed identical.
Publication integration details and exact
installed hashes are in .planning/operations/cl-publication-integration-2026-11-06.md
and cl-publication-installed-2026-11-06.json. The installed clock follow-through
preserves current-time guards and repartitions fixtures after slow work.
Genuine eligible validation, performance, final coordinated model/policy release
and observed conditioning remain
unfinished. No predictions or pending CL9 policy inventory are activated.

EURO remains a truthful pre-draw placeholder with its actual August source
timestamp. It cannot infer groups, schedules or predictions before accepted
complete official inputs. All three public routes were rechecked HTTP200 at
03:47UTC on6November, with all14 deployed bytes independently verified. Complete
release evidence remains in
`.planning/operations/non-wc-release-acceptance-2026-11-05.md`.

Phase: 19 (independent-club-forecast-authority) — NORMALIZATION REPAIR VERIFIED; VENUE BASELINE RETAINED
Plan: 10 of 10
Status: Normalization and replacement folds are active. The production rerun reproduced the calibration failure and verified the refit venue release.
Last activity: 2026-11-07 — Verified production evaluation, release selection and recovered public publication.

Progress: [██████████] 100%

## Milestone Progress

| Phase | Name | Requirements | Status |
|-------|------|--------------|--------|
| 18 | Club and UCL Source Contracts | 6 | Accepted live and historical sources; audits passed (6/6) |
| 19 | Independent Club Forecast Authority | 5 | Approved revised Elo model promoted and verified in live predictions (5/5) |
| 20 | UCL Rules, State, and Tournament Outcomes | 9 | Mechanics under QA; genuine tournament production incomplete/gated |
| 21 | N-Edition Dashboard and Atomic Publication | 5 | Three-route factual release published; full milestone verification pending |
| 22 | Automated Refresh and Release Hardening | 4 | Corrected manual and ordinary scheduled publication verified; full CL milestone hardening remains gated |

## Performance Metrics

**Current milestone:**

- Total plans completed: 24
- Average duration: 32 min
- Total execution time: 764 min

**Previous milestone:** v3.0 completed 52 formal plans across Phases 13-17; details remain in `.planning/milestones/v3.0-phases/` and `.planning/milestones/v3.0-ROADMAP.md`. **Per-Plan Metrics:**

| Plan | Duration | Tasks | Files |
|------|----------|-------|-------|
| Phase 18 (14 plans) | 316 min | 33 tasks | 137 files |
| Phase 19 P01 | 31min | 2 tasks | 5 files |
| Phase 19 P02 | 17min | 2 tasks | 2 files |
| Phase 19 P03 | 22 min | 2 tasks | 6 files |
| Phase 19 P04 | 25min | 2 tasks | 6 files |
| Phase 19 P05 | 25 min | 2 tasks | 2 files |
| Phase 19 P06 | 22min | 2 tasks | 2 files |
| Phase 19 P07 | 74min | 2 tasks | 2 files |
| Phase 19 P08 | 48 | 2 tasks | 5 files |
| Phase 19 P09 | 130 | 2 tasks | 3 files |
| Phase 19 P10 | 260 min | 2 tasks | 3 files |

## Accumulated Context

### Decisions

- [v4.0]: Club forecasts require a separately trained, evaluated, and selector-authorized release; national-team authority is rejected.
- [v4.0]: Automated current-state acquisition remains disabled until a live-key provider and terms acceptance gate passes.
- [v4.0]: UEFA web material is manual, versioned rules evidence rather than an automated match-state source.
- [v4.0]: Current xG, injury, lineup, suspension, and player evidence remains typed unavailable without an accepted lawful source.
- [v4.0]: UCL joins only after the publisher is registry-derived for 0/1/N editions and preserves all incumbent bytes on failure.
- [Phase 18]: Provider credentials remain process-local; only presence crosses the acceptance state machine. — Prevents tokens, headers, and reversible credential derivatives from entering durable evidence.
- [Phase 18]: First provider acceptance requires the four-resource live probe bound to exact 36-club and 144-match expectations. — Fixtures, offline checks, partial coverage, and ordinary provider-live mode cannot bootstrap authority.
- [Phase 18]: Club identity uses a project-owned club_ namespace and never reuses national-team or FIFA identity as authority. — Prevents cross-domain collisions and keeps source-ID/alias validity semantics explicit.
- [Phase 18]: Production club registries remain empty until explicit owner mappings exist. — Missing history stays hash-bound blocked evidence and an absent live probe remains not-run rather than inferred.
- [Phase 18]: The current UCL adapter accepts only the exact four fixed CL/2026 endpoints; no caller-supplied host, path, or per-ID traversal is available.
- [Phase 18]: Synthetic provider evidence remains offline-only; only explicit live_acceptance_probe may invoke atomic provider acceptance after owner and identity review.
- [Phase 18]: The 2021/22-2025/26 six-family club-history panel remains blocked until full pins, licenses, expected counts, and owner mappings exist.
- [Phase 18]: Date-only club matches become available at the next UTC day boundary and require evidence time strictly earlier than cutoff.
- [Phase 18]: Source authority is a closed discriminated union recomputed from evidence; stored eligibility booleans are never authority.
- [Phase 18]: Fixture contracts are permanently non-promotable, and production manual authority remains not_reviewed until real owner evidence exists.
- [Phase 18]: Technical refresh rollback is separate from reviewed provider-exit retain or withdraw compliance authority.
- [Phase 18]: Blocked refresh history and sidecars are hash-linked, field-consistent, and metadata-writer failures durably self-report.
- [Phase 18]: Production UCL current state remains missing-credential, automation-disabled, and no-incumbent until real accepted authority exists.
- [Phase 18]: Canonical v2 preserves exact UTF-8 bytes, permits duplicate stable keys, rejects blank key components, and provides deterministic row tie-breakers.
- [Phase 18]: Every Phase 18 loader sources mandatory canonical-hash dependencies before consumers and fails closed when a module is missing.
- [Phase 18]: Production acceptance readers preserve stored canonical-v2 hashes and validators independently recompute exact owner, edition, capability, and fingerprint authority.
- [Phase 18]: Acceptance publication selects a validated immutable generation through one hash-bound atomic current.json replacement.
- [Phase 18]: The provider CLI is fixed to football_data_org_v4/ucl_2026_27 and uses tagged results with stable success, blocked, rejected, usage, and runtime exits.
- [Phase 18]: Club identity authority requires canonical-v2 durability plus active status at the event instant.
- [Phase 18]: UCL source authority binds exact edition, ordered raw-byte aggregate, and competition/team/match/standings freshness into one canonical-v2 bundle graph.
- [Phase 18]: Candidate paths are checked lexically before resolution and parsed only from drift-checked in-memory snapshots.
- [Phase 18]: Historical corpus authority requires conservative completion strictly before cutoff, recomputes exact source/match/registry/review/unresolved snapshots, and is selected through one canonical-v2 atomic descriptor.
- [Phase 18]: Refresh visibility changes only through one canonical-v2 pointer selecting immutable accepted and transaction generations. — Readers must observe a complete old or complete new bundle/evidence tuple under crashes and concurrency.
- [Phase 18]: Provider exit is authorized only for the exact provider, edition, decision, bundle, and reviewed inventory of the current generation. — Compliance review must never affect unrelated, manual, fixture, stale, unreadable, or no-incumbent state.
- [Phase 18]: Phase 18 verification requires eight explicit fresh-process test files with zero failures, warnings, or skips.
- [Phase 18]: Live provider resource authority requires positive observed counts before automation can enable.
- [Phase 19]: Unavailable club enrichment remains value-less, inactive, optional, and non-imputable until one matching canonical hash-valid accepted source contract exists.
- [Phase 19]: The five-feature registry rejects non-canonical row order in addition to canonical row and table hash drift.
- [Phase 19]: Production club authority uses only fixed accepted Phase 18 descriptors; synthetic authority is marker-bound, temporary, explicit, and non-promotable.
- [Phase 19]: Club Elo freezes base 1500 and admits only predeclared K, home-advantage, and annual inactivity-factor domains. — Keeps rating evidence inside the frozen club candidate search space.
- [Phase 19]: Current-UCL rating authority requires the exact roster in one accepted-history connected component. — A shared numeric base is not evidence of cross-league comparability.
- [Phase 19]: Only club_venue_nb is the promotion incumbent and club_elo_nb is the promotion candidate; empirical controls remain report-only.
- [Phase 19]: Every promotion threshold, comparator, aggregation, applicability, order, and failure reason is predeclared and canonical-v2 bound before assessment.
- [Phase 19]: Production club policy requires one accepted self-hashed owner review binding every exact protocol parent; the committed review remains pending.
- [Phase 19]: Every fold freezes disjoint exact fixture IDs for fit, calibration, and assessment; timestamps alone cannot silently redefine a role.
- [Phase 19]: Held-out competition exclusion is explicit across fit, tuning, and calibration roles.
- [Phase 19]: Production fold authority remains blocked until accepted history, accepted policy, and a separate exact-hash fold owner review exist.
- [Phase 19]: Club venue and Elo candidates use one long-format MASS negative-binomial fit with no family or control fallback.
- [Phase 19]: Club goal grids use frozen G=40 support, retain omitted tail mass, and normalize stored joint probabilities exactly once.
- [Phase 19]: Only club_venue_nb and club_elo_nb are promotion-comparable; empirical controls remain report-only.
- [Phase 19]: Typed-unavailable enrichment columns are rejected on training, rating, and fixture surfaces rather than imputed.
- [Phase 19]: Failed calibration remains canonical audit evidence and never becomes raw-fallback authority. — Keeps optimizer or support failures explicit and non-promotable.
- [Phase 19]: Club temperature calibration transforms only derived 1X2 probabilities. — Source goal-distribution hashes and every non-1X2 market remain unchanged.
- [Phase 19]: Calibrated primary-view selection follows the frozen ordered gate subset. — Calibration gains cannot bypass RPS, Brier, log-loss, coverage, probability, distribution, or cutoff vetoes.
- [Phase 19]: Fixture calibration proves mechanics but remains production-ineligible. — Production still requires genuine source and owner-review authority.
- [Phase 19]: Fixture diagnostic success remains pass / fixture_ineligible / ineligible_fixture and cannot grant production authority.
- [Phase 19]: Production club promotion authority is projected only from validated accepted history, current-UCL, owner-reviewed fold, and connected rating source objects.
- [Phase 19]: Legacy national release files remain unchanged; national consumers project absent domain metadata to national_team at their boundary.
- [Phase 19]: Fixture evidence is accepted only by the explicit fixture resolver and cannot create production authority or a production selector.
- [Phase 19]: Declared club domains are rejected by national release and forecast boundaries before forecast use.
- [Phase 19]: Phase 19-09 production has no caller-selectable evidence roots and remains human_needed until genuine accepted Phase 18 history/current-UCL/identity plus owner policy/fold reviews exist.
- [Phase 19]: Phase 19 aggregate verification requires exact 30-prohibition/30-probe bijection, fresh-process suites, and protected production-byte snapshots.
- [Phase 19]: Fixture replay compares canonical artifacts from one shared materialized fixture root while validating the runtime-timestamped selector semantically.

### Pending Todos

- [2026-10-27 complete] Real `football_data_org_v4` acceptance and two atomic live UCL source promotions passed; approved current roster has 36 clubs and 144 league-phase fixtures.
- [2026-10-27 complete] David Zenz approved the 36 current club mappings and league-phase counts; current registry and review evidence are generation-backed.
- [2026-10-27 accepted] David approved the historical package: 16,277 distinct regulation results from 432 pinned snapshots across 59 season files; 407 evidence-bound identity entries, 343 clubs, all 36 current clubs covered in one component. Exact package SHA-256: `175d95264707e925b2213b26332070fd681399c1508875af110659cf4a3347f8`; genuine decision is stored in `data/club/identity_reviews/history-2026-10-27/accepted_owner_decision.json`.
- [2026-10-27 complete implementation] Native historical parsing, first-observation source selection, prior-only production tuning/calibration/evaluation, reproducible refitting, release installation, live inference and club targets are wired and tested.
- [2026-10-27 accepted] Canonical training generation `club-history-2026-10-27-b212f524034b31e7f0e1` passed every audit gate. Source, license, identity and lineage fractions are exactly 1.0; duplicate, score and temporal violation counts are zero.
- [2026-10-27 accepted] David approved exact model-fold package `4ac073479fbcb71a4d913823ec7a279b0a061e7d4b8dbfbf8cdfc1772d50ef25`: 26 folds, 3,025 unique assessment matches, 104 explicit role sets (four disjoint roles per fold). Ready generation: `club-folds-867e300dccc09fa3f4f9d688`. Both fresh-process executions matched; every absolute gate passed. Release `club-v2-7aff9c991e39f1b1459a9418` retains the venue NB incumbent; Elo failed the frozen calibration gate.
- [2026-10-27 owner decision] Require all 36 current clubs to have connected historical coverage before enabling any predictions; partial roster release is prohibited.

### Blockers/Concerns

- Production automation is conditional on provider rights, retention, attribution, quota, schema, completeness, and freshness acceptance.
- The calibration margin is narrow and the evaluation covers domestic leagues. Training data end before 27 October 2026.
- The approved tournament policy treats unresolved disciplinary order as a simulation assumption. It cannot certify factual positions or an official draw.
- Required Phase 12/14 regression gate is blocked by pre-existing missing outputs/releases/phase12-wc2026-incumbent-retained-v1/model/approved_model.rds; restore the genuine artifact before rerunning.

## Deferred Items

| Category | Item | Status | Deferred At |
|----------|------|--------|-------------|
| Product | Isolated what-if result scenarios | Deferred to v4.x | v4.0 scoping |
| Data | Advanced event, lineup, injury, and suspension adapters | Await lawful source and value test | v4.0 scoping |
| Competition | UCL qualifying rounds and additional UEFA club competitions | Deferred | v4.0 scoping |
| Operations | Near-live refresh | Await source SLA, hosting, cost, and monitoring case | v4.0 scoping |

## Session Continuity

Last session: 2026-09-21T09:00:19.752Z
Stopped at: Phase 20 context gathered
Resume file: .planning/phases/20-ucl-rules-state-and-tournament-outcomes/20-CONTEXT.md

2026-10-27 runtime follow-through: standard targets completed 14 targets (8 skipped) in 7m53s; club release and selector states are ready and reused the approved release. The standalone dashboard command passed: 90 forecasts, 36 clubs, 54 completed results, zero unavailable upcoming fixtures. Browser read-back verified the available forecast table and explicit venue-baseline disclosure. Cold rendering took 634 seconds from the information cutoff.

CL pipeline task complete: historical inputs and exact folds are owner-approved, the source-backed immutable release is installed, normal targets reuse it, and the local dashboard has working match predictions. Tournament simulation/public three-edition publication remain separate milestone work.
