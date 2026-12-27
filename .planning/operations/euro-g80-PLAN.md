# COMP-03 · EURO qualifying 0–80 release

Approved on 27 December 2026 for UEFA EURO 2028 qualifying only. The national
model, fitted calibration, calibration gate, qualifying rules, source approval,
first real inspection and independent publication checks remain mandatory.
This is a numerical support revision. No predictor or coefficient may change.

The local release commit is `fa6accc831adfabe7d6843ff467dd0aeed9723a5`.
The corresponding public release commit is `aa5ea63baac63e9bb34b5ead15b76354cdfb2a6b`.
EURO forecasts remain disabled on the public schedule. See
[live status and first publication](#live-status-and-first-publication).

## Scope and verification

- [x] Record the original selected artifacts, approved CL inventory, public
  preview and source status. Revalidate the held-out calibration evidence.
- [x] Introduce a versioned EURO scoring release and selector under
  `outputs/releases/euro/`. Bind the exact parent national release, fitted
  artifacts and calibration gate. Keep the shared national model selector and
  edition model pins intact. Require full verification of both releases.
- [x] Use the EURO identity in fixture state, group and play-off contexts,
  simulation, replay and read-back. Require every score pair from 0 to 80,
  6,561 unique cells, normalized probabilities and raw omitted mass at most
  `1e-10`. Reject drift, unsupported grids and incorrect competition identity.
  Keep Nations League and club behaviour intact.
- [x] Compare both grids on already supported pairs and check the eight
  previous failures with the unchanged fit. Exercise all 16 quarter-final
  assignments, venue alternatives and 2,862 ordered national pairings.
- [x] Rehearse first activation in a disposable copy with unmodified seed
  ratings and synthetic scheduling and quarter-final inputs. Verify 10,000
  simulations, all five replays, 24 distinct qualifiers per draw, independent
  publication checks and browser behaviour. Test negative cases and run
  national, release, dashboard and controller regressions.
- [x] Recheck the live UEFA source and approved inputs, the installed dashboard
  and public suppression. Keep forecasts off until the complete real package
  passes the existing review and release process. Record evidence and update
  the operator guide without changing the working tree's live snapshots.

## Release and limits

The [EURO selector](../../outputs/releases/euro/approved_release.csv) selects
[`euro-2028-open-nb-g80-v1`](../../outputs/releases/euro/euro-2028-open-nb-g80-v1/release_manifest.csv).
The national release `phase14-open-nb-incumbent-calibrated-v1` remains the
source of the fitted negative binomial model and `vector_w400_p0p010`
calibration. Both must validate. No model was fitted or promoted by this change.
The EURO selector carries no publication authority.

The production forecast uses the same means, dispersion, rating inputs and
venue policy. EURO evaluates goals 0 through 80 for each side before drawing
the calibrated home, draw or away outcome and its conditional score. Every
fixture must retain the full grid and pass the same omitted probability
limit. NL still uses 0 through 40. The 41 approved CL files were unchanged.

## Verification on 27 December 2026

### Score coverage

The UEFA response had SHA-256
`f13d55fd5edc8a6654fa09db0c0368f7795b9ba293189fc9410d0c28f1df77a6`.
Using the accepted ratings at 02:00:25 UTC, 139 fixtures had two identified
teams and confirmed UTC times. The old grid failed on exactly eight. The
new grid passed on all 139. For the other 131, the largest absolute
difference was `3.122e-12` or less before calibration and `2.664e-12` or
less after calibration.

The table reports the probability that either team's goal count exceeds
the grid. The last column gives the smallest passing upper bound for
these ratings. All eight use the same release bound of 80.

| UEFA ID | Match | Outside 0–40 | Outside 0–80 | Minimum |
| --- | --- | ---: | ---: | ---: |
| 2051090 | Turkey – San Marino | 3.523e-08 | 3.466e-20 | 49 |
| 2051073 | San Marino – Turkey | 4.885e-09 | 4.174e-21 | 46 |
| 2051099 | Ukraine – Liechtenstein | 1.283e-09 | 2.815e-23 | 44 |
| 2051040 | Greece – Liechtenstein | 7.776e-10 | 9.686e-24 | 43 |
| 2051105 | Italy – Andorra | 5.618e-10 | 4.85e-24 | 43 |
| 2051051 | Slovakia – San Marino | 5.56e-10 | 4.743e-24 | 43 |
| 2051063 | Liechtenstein – Ukraine | 1.307e-10 | 2.075e-24 | 41 |
| 2050971 | Hungary – Liechtenstein | 1.256e-10 | 2.025e-25 | 41 |

Direct negative binomial upper tails retain precision at these small values.
Summing the represented probabilities gave at most `9.993e-16` missing mass
for the 139 fixtures. Both calculations were below `1e-10` on the new grid.

[Scenario tests](../../tests/euro_score_scenarios.R) covered all 16 possible
quarter-final assignments, 192 group fixtures and three venue roles. All
9,216 cases passed across 732 unique combinations. The maximum analytical
tail was `1.748e-11`. All 2,862 ordered home play-off pairings also passed.
Spain hosting San Marino was closest to the limit at `7.424e-11`. The
play-off test covers the home fixture policy. The group test includes
neutral and reversed venues for the actual draw. Future ratings or changes
to venue assumptions can still produce unsupported matches. Any such
failure stops the candidate.

The test separately summed the probability of each side scoring more
than the other using their cumulative distributions, and of equal scores
using their point probabilities. It applied the unchanged vector scaling
with the reference implementation. All raw and calibrated win, draw and
loss probabilities agreed with the production grids within `1e-13`.

### Calibration and release evidence

The [historical check](../../tests/euro_score_history.R) reproduced the
archived 0–40 grid and calibrated probabilities, then extended both margins
with the same negative binomial law. Across 630 out-of-fold matches and 12
chronological folds the largest absolute change in any raw or calibrated
probability was below `4.688e-12`. The unchanged decision protocol returned
no vetoes. Ranked probability score moved from 0.2039303 before calibration
to 0.2029809 after calibration. The calibration error delta was −0.01518293.
The maximum fold regression was 0.006071574. These checks do not replace
the original acceptance evidence.

The archived promotion validator intentionally requires the exact source
used to produce its evidence. Running it against today's tree rejects
`original_revision_code_sha256` because `R/release/calibration_revision.R`
has since gained 547 lines. Replayed both frozen calibration suites and
`phase14_validate_calibration_remediation(require_promoted = TRUE)` at
`e9bfdfbc575f6b915f847a9d6f7200c386fc5dc6` in isolation. All original
remediation artifacts still match. The independent acceptance test rebuilt
the 45-candidate evaluation with the original 12 folds.

The release reproduction test used R 4.6.1 and a disposable copy with
the absent retained Phase 12 model restored from the byte-identical
national fit. The SHA-256 was
`c65a4f90477e5b799e234d1a313ff333f6cce12cfc08de93e342d7718c252ff8`.
No archived checks, installed models, source hashes or gate thresholds were
rewritten. The current runtime independently authenticated the national
selector, model, calibrator, policy and the new EURO manifest.

### Private activation tests

The production controller discarded the incomplete real draw in a disposable
workspace. No review was created. All 1,894 files under the monitored inputs,
outputs and release paths retained their hashes.

The [offline rehearsal](../../tests/euro_forecast_rehearsal.py) used the
unaltered national seed ratings. The missing times, quarter-final results
and test draw were synthetic. The controller stopped for the first inspection,
then tested the matching evidence in that workspace only. The states
contained eleven artifacts and the outcomes contained nine. Each run of
10,000 draws had 24 distinct qualifiers per draw. The normal, reverse-order,
repeated and two fresh-process replays agreed on all outcome hashes.

| Test inputs | Match forecasts | Score cells | Teams with qualification probabilities |
| --- | ---: | ---: | ---: |
| Complete test schedule | 192 | 1,259,712 | 54 |
| One completed match, Liechtenstein – Ukraine | 191 | 1,253,151 | 54 |
| All group matches completed | 0 | 0 | 54 |

The latter two tests used private clocks, scores and discipline timelines for
27 March and 29 November 2027. The first result removed only its own forecast.
The last group result removed the remaining group odds and left play-off
simulations active. Independent R and Python reads and browser tests at
1440, 768, 390 and 320 pixels passed on all three EURO states. The checks
covered result suppression, stale snapshots, corrupt and missing data,
team routes, group positions and the fixtures-only fallback without scripts.

Fifteen active publication checks passed. Fifteen injected failures covering
release identity, hashes, simulation count, match and allocation values,
grid support, activation and the replay receipt were rejected. The original
untouched test package continued to validate. All 130 operations tests passed,
including rejection of changes to the scoring release or manifest between
first review and activation. No simulated facts were installed in production.

Two independent controller runs with the same test facts at 07:58:15 and
09:21:35 UTC produced the same first-inspection evidence
(`7b443223e53aa73f24a519e49cf8f06c8d8c12594122a112cff481423ed08468`).
All 192 match predictions, including raw probabilities, calibrated
probabilities, expected goals and tail masses, were identical. The 246
group-position rows, 324 qualification path probabilities and 2,126
overall ranking probabilities also agreed exactly.

The private three-dashboard batch `phase21-bed20e730f8b796263a3a33b`
combined approved CL predictions and simulations with the national test
data. The existing CL tournament outputs were reused and validated. All
three routes used 10,000 simulations. All EURO match probabilities,
expected goals, group positions and qualification paths in the browser
payload matched the saved forecasts and simulations exactly.
The standalone production R reader independently validated all 14
private files. The Python controller also verified the complete file
inventory, hashes, 192 available match forecasts and all 54 teams.

Switching from the CL facts-only mode to approved CL forecasts changed
neither national payload except for the batch identifier and render
timestamps. The eight completed test NL legs lost their forecasts and
the other 16 retained theirs. CL forecast, standing and tournament rows
matched the installed live CL page. Chromium checks passed for the private
EURO and CL dashboards and separately for the installed NL and EURO preview.

### Regression coverage and limits

The current checkout passed 5,078 assertions across 43 R suites covering
score contracts, EURO, NL, state creation, source ingestion, dashboard
rendering and publication. There were no skips or warnings in those suites.
Repeating the nine core suites together in one R session passed all 1,495
assertions. These are included in the 5,078 above.
The three archived calibration checks above account for 465 more assertions
in their respective environments.

During this release run, one additional CL test expected the club history
pointer to predate acceptance. Four assertions about missing data failed
with the approved history. With the audit-only inputs from
`76bd7b348ea418097686f899e1242db449c81c87`, all 112 assertions in that
suite passed. A separate current-data check matched the accepted manifest
and verified that the club reader passed 16,277 results to its callback
exactly once. The CL selector did not change. The archived runs do not
constitute a clean run of every legacy test on today's data.

The [subsequent CL test repair and rerun](cl-history-test-PLAN.md)
checks the accepted and blocked states separately, with the original
model and publication checks intact.

## Live status and first publication

The [UEFA group feed](https://match.uefa.com/v5/matches?competitionId=3&seasonYear=2028&roundId=2002171&offset=0&limit=200)
returned identical bytes at 07:44:15 and 10:31:22 UTC. The production
diagnostic returned `pending`, `source_ready = false` and
`forecast_authority_granted = false`. There were no score-range failures.

| Required input | Live check |
| --- | --- |
| 54 teams in 12 groups | 46 teams identified. Eight slots depend on the winners and losers of Spain–France, Norway–England, Netherlands–Portugal and Belgium–Germany. |
| 192 confirmed fixtures | 52 fixtures depend on those slots. Six lack confirmed UTC times. Five have both issues, leaving 139 fully specified fixtures. |
| Missing UTC times | UEFA match IDs 2050960, 2050962, 2051032, 2051033, 2051112 and 2051116. |
| First inspection and full verification | Pending the complete official package. No live review or activation was issued. |

The installed production batch `phase21-2999a51bb26e67d39de06859` passed
the independent publication reader. The 10:31 UTC HTTPS check matched
all 14 deployed files against the verified install receipt from
`20261227T020002Z-7677e2ba`. The [public EURO page](https://davidzenz.github.io/xGelo/competitions/euro-qualifying/)
retains the 192-fixture schedule, a disabled forecast flag, zero simulations
and no match, projection or qualification rows. All 151 monitored files
retained their starting hashes, as did the 41 approved CL policy files.

On the next complete official capture, the controller must rebuild the
forecast inputs with the ratings and venues then in effect, check every
grid, run 10,000 simulations and reproduce the results. Follow the
[first inspection procedure](../../docs/NON_WC_OPERATIONS.md#euro-qualifying)
on the real evidence. The reviewed package must match a fresh run and pass
independent staging and publication checks. Private rehearsals cannot
authorize the live page.

The local diagnostic index is
`logs/competition-refresh/diagnostics/euro-g80-20261227/README.md`.
The generated logs and trial data are excluded from the release commit.
