# CLUBMOD-01 · Champions League history regression

## Scope

Bring the legacy test fixes into the GitHub checkout based on
[`585a0eb1`](https://github.com/DavidZenz/xGelo/commit/585a0eb10de16060a1e188053401522ff1ae2e61).
The scheduled refresh runs from a separate checkout. Preserve the existing
selectors, models, approval decisions, publication gates and dashboard files.

- [x] Exercise refused and approved history independently.
- [x] Separate the kickoff cutoff from the deliberate look-ahead test.
- [x] Run blocked controller and targets cases in disposable projects.
- [x] Check the reviewed policy and pending review separately.
- [x] Run all 13 Phase 19 suites and compare the public files with the
  approved installation.

## Regression coverage

The [history test](../../tests/testthat/test_phase19_club_domain_contract.R)
requires no training callback when approval is absent or invalid. It also
checks a retained generation ID after a blocked refresh. An accepted
snapshot must reach the callback exactly once, with the expected match
table and hashes. The callback records its input without fitting a model.

The [goal model tests](../../tests/testthat/test_phase19_club_goal_model.R)
replay ratings up to the June fixture. A later December snapshot must still
fail with `invalid_time`. The [policy tests](../../tests/testthat/test_phase19_club_protocol.R)
check both readers, the 24 ordered gates and their thresholds.

The [temporary project](../../tests/testthat/helper_phase19_club_fixture.R)
lets the [pipeline](../../tests/testthat/test_phase19_club_pipeline.R) and
[adversarial](../../tests/testthat/test_phase19_adversarial_regression.R)
tests exercise the real refusal path. The controller must return
`no_accepted_club_history` twice, produce identical diagnostics and
leave the release and selector untouched.

## Verification on 27 December 2026

Run the [strict runner](../../scripts/run_phase19_focused_test.R) from
the repository root with the project libraries available.

```sh
Rscript --vanilla scripts/run_phase19_focused_test.R tests/testthat/test_phase19_*.R
```

All 13 files passed in separate R processes with 128 cases and 1,040
assertions. There were no failures, errors, warnings or skips. The history
suite passed 141 assertions against the accepted 16,277 results.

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
