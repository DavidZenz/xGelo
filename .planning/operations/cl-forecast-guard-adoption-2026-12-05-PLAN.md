# CL forecast safeguard adoption

The active non-WC dashboard goal requires unavailable predictions when the
team-strength model has not passed the existing calibration gates. The owner
already approved the normalization repair and replacement folds on 7 November;
that repair and the two reproducible production evaluations are complete.

The five pre-existing local changes below were preserved while runtime commit
93a171a was prepared. Review and verify them separately, then adopt their exact
bytes in a scoped commit:

1. R/club/live_predictions.R: require a production-eligible promoted club_elo_nb
   release before inference; recheck after full resolution to catch a changed
   selector. Return typed absence for a retained venue baseline.
2. R/dashboard/non_wc_publication.R: reject match or tournament forecast claims
   backed by a retained venue baseline.
3. scripts/render_ucl_live_dashboard.R: load production dependencies into the
   renderer namespace and preserve lexical lookup when validators use callbacks.
4. The corresponding live-prediction and publication-wiring tests: exercise the
   blocked baseline, selector change, malformed release and both publication
   surfaces. Declared fixture doubles do not grant production authority.
5. Record focused regressions and an actual read-only approved-mode render;
   check future kickoff partitioning and preservation of the accepted model,
   history, review, public, WC and unrelated bytes. Update current status and the
   active requirement ledger without rewriting historical evidence.

No model fitting, source acquisition, simulation, publication or gate change is
part of this adoption. The genuine eligible CL tournament path still requires
an accepted team-strength model and applicable reviewed tournament parents.

## Verification

All 30 focused R cases and 212 assertions passed without failures, errors,
warnings or skips. The normal renderer, sourced into its private namespace with
the standard R search path available, returned accepted facts at
2026-12-05T19:55:16Z: 36 clubs, 90 completed results, 54 future fixtures and zero
match forecasts. Its reason is team_strength_calibration_not_accepted, with
production_eligible false and tournament outputs unavailable. Every upcoming
kickoff is later than page generation. No dashboard was written.

The first diagnostic harness used a base-only parent and stopped on unavailable
stats::setNames before rendering. The corrected harness uses the renderer's
normal R search path; the retained log records that completed check.

All 4,630 files captured before runtime integration, including these five
pre-existing edits, still match their original hashes. Detailed evidence is in
logs/cl-runtime-integration-20261205/forecast-guard-verification.json. The
normalization, model, review and public inputs remain unchanged.

Commit 0c08c3d adopts these exact safeguards. Final public browser read-back
matched all 14 file hashes to the local scheduled batch. All three routes
returned HTTP 200 in desktop and mobile views; all 12 local/public screenshots
were inspected. No page errors, failed resources, broken images or document
overflow were found. This verifies the existing scheduled release and performs
no new publication. See final-followthrough-verification.json in the same
evidence directory for the screenshot inventory and preserved-file check.
