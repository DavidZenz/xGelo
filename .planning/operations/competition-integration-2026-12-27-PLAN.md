# UCLPUB-02 · CLUBMOD-04 · COMP-03 · Dashboard integration

## Scope

Bring the scheduled host's 31 committed changes into the GitHub history
based on `ea289d62`. Keep the older backup branch, working files, private
credentials and original crest images local. The deployed batch
`phase21-2999a51bb26e67d39de06859` remains intact.

- [x] Preserve the evaluation and release commits through `41f1d3ce`.
  Recreate the following 18 commits without optional crest files. Verify
  each tree against its original and inspect the new Git objects.
- [x] Resolve the EURO schedule and publication conflicts using the verified
  runtime, including the first-release review. Preserve both records of the
  CL test repair. Keep the 41 approved policy files byte-identical.
- [x] Verify the original and revised CL evaluations at `78ec889d` using
  their historical inputs. The earlier challenger failed calibration.
  The promoted challenger passed all 24 gates in both runs.
- [x] Test each club's shield in a fresh render and check a partial set of
  local images. Exercise the CL and national pages at 320, 390, 768 and
  1,440 pixels, including their disabled and stale states.
- [x] Rerun the release, historical, EURO and controller tests. Stage all
  three dashboards privately and verify publication independently.

## Verification on 28 December

The tested source at `3324a2d7` passed 1,348 R tests with 12,075
assertions and 153 Python tests. Of the 146 R suites, 131 used current
inputs and 15 used the frozen inputs their contracts require. The two
source checks that rejected newer goal events and Elo data passed with
the exact pinned files. Both score readers agreed on all 630 outcomes,
including the 0–2 result for `euro2016_018` with its blank winner field.

Two independent runs of the archived club target graph agreed on all
20 targets. The archived test used a separate R process, as the current
suite does. Promotion stayed blocked without accepted history. The
tournament verifier reproduced three identical fixture runs. The
production CL release passed all 24 evaluation gates.

Fresh source checks reproduced all 36 CL and 24 Nations League leg
forecasts. The private build reused 10,000 simulations each for CL and NL.
Its 14 files passed independent validation. All football rows matched
the installed batch. Chromium, Firefox and WebKit verified the two
knockout trees and the 192 EURO fixtures with forecasts off.

## Merge and deployment

The [integration PR](https://github.com/DavidZenz/xGelo/pull/3) tracks
the final GitHub diff, required checks and merge. Verify the Pages job
and compare all 14 published files and browser results with the installed
batch. Check both changed operator guides against the merge commit to
distinguish the new deployment from a cache hit.

## Fixed target regression

The test fixture originally recorded the source outside the Phase 20 graph
at `93a171a5`. The approved promotion in `6b479fbf` changed three portions
of the Phase 19 functions in `_targets.R` for the release selector, fitted
candidate hashes and scores. The integrated file matches that promotion
byte for byte. The Phase 20 definitions and declarations are unchanged.
The fixture now pins the promoted source outside the graph. The equality
check, 14 targets, 14 edges and runtime gates are unchanged.

## Scheduler checks in fresh checkouts

The static LaunchAgent example records its own working directory. Check
its complete argument list against that directory and the wrapper present
in the checkout. Compare the template with the scheduler generator, then
verify that the generator uses the selected checkout, including a path
with spaces. These tests run without changing the installed service.

Run the source-loading regression from the project root, as the pipeline
does, so the EURO and Nations League modules can locate their dependencies
when testthat starts in `tests/testthat`. Each source file is still loaded
into a separate environment.

## Provider approval regression

The original no-key suite passes all 270 assertions at `a0f8da28`, just
before the provider review. The current checkout has an approved live
probe. Check its exact capabilities, review dimensions and edition counts,
and keep the pending and missing-credential cases in a separate temporary
evidence directory. Run the credential-free history check with an absent
raw directory so it cannot produce diagnostics in the operator's audit
folder. Retain the comparison of all durable evidence before and after.

## Publication boundaries

The CL evaluation and tournament policies retain all existing checks.
EURO remains fixtures-only. Its 0–80 release authorizes score support
only. Complete official identities and kickoff times, valid inputs,
independent verification and review of the first real candidate are
required before publication. Synthetic fixtures remain private.

See the [CL release record](cl-revised-release-2026-12-22.md),
[EURO verification plan](euro-g80-PLAN.md) and
[refresh instructions](../../docs/NON_WC_OPERATIONS.md).
