# CLUBMOD-01 · Club training history regression

## Scope

The legacy test expected the checkout to have no approved history.
Production now has a reviewed club corpus. Preserve the refusal to train
on unaccepted or invalid evidence and verify the accepted case separately.
Only test setup, assertions and verification notes may change. Leave model
and calibration artifacts, rating inputs, approvals and publication code
unchanged. Keep EURO qualifying in its fixtures-only state.

## Plan

- [x] Record the starting state, reproduce the four failing expectations
  and check how the history reader distinguishes absent acceptance,
  damaged inputs and valid production evidence.
- [x] Exercise the negative cases with controlled inputs and a callback
  that detects any attempt to fit. Check the real history against the
  selected generation independently and verify the callback count and
  selector bytes. Keep fixture authority separate.
- [x] Correct the related goal-model test setup found in the rerun.
  Its replay advanced to December 2025 before forecasting a June 2025
  match. Replay only to the scheduled kickoff and add a regression
  check that a later state still cannot be used for an earlier match.
- [x] Isolate the same pre-approval assumptions in the related controller,
  targets, policy and adversarial tests. The negative controller and
  targets checks must use a disposable blocked project. Test the pending
  policy separately from the real review, preserving all 24 gate checks.
  Leave the production controller, target graph and validators untouched.
- [x] Run the strict focused tests, including the archived audit-only
  case. Rerun the affected CL, national dashboard, controller and
  publication checks and verify that the production files are untouched.
- [x] Record the results, any remaining limitations and the state of the
  public EURO dashboard.

## What changed

On 27 December 2026 the original domain test at local commit `64cc9c60fa4920ede0c315e2c63e8e24b17e0303`
passed 108 assertions and failed four. The test assumed no accepted history
existed and counted the correct callback on approved data as a failure.

The [domain test](../../tests/testthat/test_phase19_club_domain_contract.R)
uses a private R environment to test an initial block, a blocked refresh
that retains the prior generation ID, a damaged pointer and a missing
current roster. Each history refusal must leave the callback count at
zero and its sentinel file absent. No global reader is replaced.

A separate test reads and validates the real Phase 18 pointer before
calling the production loader. For accepted history it compares the
canonical match table and row count, generation, manifest and snapshot
hashes. The callback must receive that exact snapshot once. It records
the argument without fitting. A valid audit-only pointer still requires
`no_accepted_club_history` and zero calls. A damaged pointer cannot
satisfy this branch. The tests compare the selector's actual bytes before
and after each case, including the case where no selector exists.

The wider run found eight errors in the [goal-model suite](../../tests/testthat/test_phase19_club_goal_model.R).
The synthetic snapshot ended on 1 December 2025, six months after the
scheduled match. The replay, batch and fit now use the same 1 June
kickoff. A separate negative case replays to December and requires the
original `invalid_time` rejection at the June match.

The [policy test](../../tests/testthat/test_phase19_club_protocol.R)
compares the real review with both loaders and verifies the 24 ordered
gates and all thresholds. It also exercises a valid pending review
in a private environment, where it must block production.

The [controller](../../tests/testthat/test_phase19_club_pipeline.R)
and [adversarial](../../tests/testthat/test_phase19_adversarial_regression.R)
tests used to run a production command against the checkout and assume
there was no release. They now use a [temporary project](../../tests/testthat/helper_phase19_club_fixture.R)
with a validated audit-only generation. The real source reader rejects
the synthetic roster for promotion. The command must return
`no_accepted_club_history` twice, produce identical diagnostic bytes,
and report no fit, release or selector change. The targets run uses a
separate process and store. Promotion, release and selector must all
retain the specific history block. The test compares protected file
inventories in both projects.

## Verification

The [strict runner](../../scripts/run_phase19_focused_test.R) rejects
warnings, errors, skipped tests, failed assertions and empty or missing
files. Run all current Phase 19 suites from the repository root with

```sh
Rscript --vanilla scripts/run_phase19_focused_test.R tests/testthat/test_phase19_*.R
```

The historical aggregate script still pins the original ten-file inventory
and invokes the production controller directly. The focused runner allows
all 13 test files to be checked in separate R sessions without changing
that script or invoking its live writer.

| R verification on 27 December | Files | Passed assertions |
| --- | ---: | ---: |
| All current Phase 19 suites, 128 test cases | 13 | 1,040 |
| Other current club and CL checks | 22 | 906 |
| National, dashboard and publication checks | 43 | 5,078 |
| Current checkout, 699 test cases | 78 | 7,024 |
| Historical CL goal means and national calibration checks | 4 | 585 |
| **Total, counting each suite once** | **82** | **7,609** |

No final suite had warnings, skips, errors or failed assertions. The
domain test passed 141 assertions against the current 16,277 results.
The same code also passed 132 assertions for the historical audit-only
pointer and 14 generation files from `76bd7b348ea418097686f899e1242db449c81c87`.
The policy test passed 123 assertions on the current review and 119 on
the preceding pending review. Those two additional historical runs are
excluded from the table. The first isolated targets attempt lacked the
project's local `glmnet` and `ranger` libraries. The test now resolves
the same libraries as the existing project and passed in a fresh store.

The four historical suites ran separately. The sealed CL goal-means test
used the evaluation selector archived in the approved release, verified
against `78ec889`. Two national calibration checks used the frozen code
from `e9bfdfbc575f6b915f847a9d6f7200c386fc5dc6`. The national release
suite used R 4.6.1 and the original model bytes in a private copy.
The live selectors and installed R version stayed in place.

All 130 Python controller and publication tests passed. Local Chromium
verified the CL dashboard at 1,440, 390 and 320 pixels and both national
dashboards at those widths and 768 pixels. Checks included stale data,
kickoff suppression, disabled forecasts and static fallbacks.

### Release evidence

The test changes were committed locally as `eda1326`. The public history
retains the original test in `3bfbe184` and the repair in `313b1fb6`. The independent
publication reader replayed CL ratings and predictions twice and
validated all 14 files in batch `phase21-2999a51bb26e67d39de06859`.
The 794 monitored code, policy, source, release and dashboard files
retained their starting hashes. All 41 approved CL policy files also
matched the reviewed inventory. A separate comparison covering the
controller, target store, fold and identity registries confirmed that
all 76 files stayed unchanged during the isolated tests.

The approved CL release `club-v3-4a1b78ff0cbfc6cee30c3b9a` retained its
original 15 artifacts. All SHA-256 values and sizes matched the manifest.
The [recorded results](../../outputs/releases/club/club-v3-4a1b78ff0cbfc6cee30c3b9a/reports/promotion_gates.csv)
passed all 24 original gate comparisons. The calibration gap was
0.0096568 against a maximum of 0.01. The two archived evaluations matched
on all eight folds. The independent check covered 1,360 probability
triples for the candidate and incumbent across 340 distinct results.
This verification used the stored runs and did not retrain the model.

### EURO qualifying

At 11:56:40 UTC on 27 December 2026 the [UEFA group feed](https://match.uefa.com/v5/matches?competitionId=3&seasonYear=2028&roundId=2002171&offset=0&limit=200)
still returned 46 identified teams, eight unresolved places and six
fixtures missing UTC times. Among 192 fixtures, all 139 with confirmed
teams and times passed the 0–80 score check. The largest numerical tail
was 9.99201e-16 against the unchanged 1e-10 limit. The diagnostic
returned `pending`, `source_ready = false` and
`forecast_authority_granted = false`. Historical checks passed on 630
matches in 12 folds. The stress tests passed for 9,216 group cases
and 2,862 ordered play-off pairings.

The [offline rehearsal](../../tests/euro_forecast_rehearsal.py) used
synthetic resolution of the missing fixtures and teams in a disposable
copy. It passed 10,000 simulations, independent validation and browser
checks covering all 192 matches and 54 teams. The national model and
calibration hashes matched across the EURO 0–80 and Nations League 0–40
grids. The private run neither installed a release nor granted permission
to publish the synthetic results.

At 11:57 UTC, HTTPS read-back matched all 14 deployed files against the
validated installation from `20261227T020002Z-7677e2ba`. The
[EURO dashboard](https://davidzenz.github.io/xGelo/competitions/euro-qualifying/)
shows 192 fixtures, zero simulations and no forecast, projection or
qualification rows. The [first publication procedure](../../docs/NON_WC_OPERATIONS.md#euro-qualifying)
still requires the complete official package, inspection of the actual
candidate and fresh release checks.

The local evidence index is
`logs/competition-refresh/diagnostics/cl-history-test-20261227/README.md`.
No model, calibration, gate, live data or published file changed.

## GitHub verification on 27 December 2026

[Commit ea289d62](https://github.com/DavidZenz/xGelo/commit/ea289d62d5e56bdfe1f114791b13a5a11a212a6d)
applied the six test files to the GitHub checkout based on
[`585a0eb1`](https://github.com/DavidZenz/xGelo/commit/585a0eb10de16060a1e188053401522ff1ae2e61).
The source checkout still used the older selector at that point. All 13
suites passed again with 128 cases, 1,040 assertions and no warnings,
errors, failures or skips. The history test passed 141 assertions.

All 14 files in batch `phase21-2999a51bb26e67d39de06859` matched the
validated installation. The public pages passed pre-deployment checks in
Chromium at 320, 390, 768 and 1,440 pixels. Champions League displayed 36
match forecasts and Nations League displayed 24 leg forecasts. EURO
qualifying displayed 192 scheduled fixtures with forecasts off, zero
simulations and no projection rows.

The official source check at 12:38 UTC still had eight unresolved team
places and six missing UTC kickoffs. The scheduled host's 0–80 diagnostic
accepted all 139 identified and timed pairs. It granted no publication
authority. EURO still needs complete official inputs, inspection of the
actual candidate and a fresh pass of the publication checks.

[The deployment](https://github.com/DavidZenz/xGelo/actions/runs/52110169301)
succeeded. At 12:43 UTC the three HTTPS directory responses and all
14 published files matched the approved batch. Chromium repeated the
four-width checks on all three deployed pages. Twelve before-and-after
screenshot pairs were byte-identical.
