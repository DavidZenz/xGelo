# CL calibration and independent evaluation proposal · 22 December 2026

**Pending owner review.** This package proposes a single experimental 1X2 recalibration and a new assessment inventory. The current model failed and remains ineligible for public forecasts. Nothing here changes the tournament policy, accepts results for training, or promotes a model.

## Why the current release failed

I reproduced the stored 26 fold errors for release `club-v2-722003eeacbcc4875c4fc8dd`. The two families score the same 3,025 unique matches. The relative calibration error limit is 0.01 in absolute probability units. The observed difference is 0.026158.

| Mean across folds | Elo | Venue | Difference |
|---|---:|---:|---:|
| Observed classwise 10-bin error | 0.049381 | 0.023223 | 0.026158 |
| Expected error under each model’s independent, calibrated outcomes | 0.043444 | 0.028796 | 0.014648 |

The second row computes the exact expected absolute deviation of each bin count using the Poisson-binomial distribution conditional on that model's probabilities. A model that distinguishes teams populates more bins in each small league sample. Even under perfect calibration each bin has sampling error. The two models imply different hypothetical outcome distributions. The second row cannot establish how much actual error is random or be subtracted for promotion.

## Development evidence

I used one common chronological window from the accepted release, counted once. The existing Elo and venue models used strictly prior results. The calibration fit used 810 matches from December 2024 through February 2025. I dropped all 44 overlapping Norwegian assessment matches from the later selection window, leaving 1,213 matches across 14 leagues from March through May 2025. No 2026/27 predictions were scored.

| Development method | Calibration gap vs venue | Ranked probability score | Brier change vs raw Elo | Log loss change vs raw Elo |
|---|---:|---:|---:|---:|
| Existing temperature | 0.03777 | 0.21455 | +0.26% | +0.15% |
| Narrow outer bands, 10% continuous weight | 0.00609 | 0.22350 | +3.17% | +2.71% |
| Three constant rates | 0.01538 | 0.21543 | +0.80% | +0.58% |
| Proposed three bands plus 10% continuous weight | 0.01867 | 0.21502 | +0.63% | +0.44% |
| Venue temperature | 0 | 0.23430 | — | — |

The first two columns give equal-league means. The last two use the pooled prior selection window as required by the existing probability-view rule. Lower is better. The narrow-band variant fails the 1% loss limits. Constant rates discard all within-band variation. I propose the 20th and 70th percentile cut points with a 10% continuous component because they preserve team-specific variation, improve calibration over temperature alone and beat venue on ranked probability score in all 14 development leagues. This still sacrifices some Elo accuracy and exceeds 0.01 on these small samples. None of the explored variants satisfied both screens here. The selection window informed this proposal. Its results cannot be used to pass the production gate.

[Full development search](../../../../../outputs/club_model/diagnostics/2026-12-22/development_summary.csv) · [Per-league results](../../../../../outputs/club_model/diagnostics/2026-12-22/development_leagues.csv) · [Original assessment audit](../../../../../outputs/club_model/diagnostics/2026-12-22/released_calibration.csv)

## Proposed independent test

1. Keep the approved historical corpus, existing Elo and venue negative-binomial fits, tuning grid, seeds, prior-only windows, raw score grids, 36-club connectivity check and all 24 promotion gates. Restrict the new test to [498 fixtures](forward_fixtures.csv) in ten domestic leagues. These partial-season results are for assessment only. They are outside the accepted history, which ends on 24 May 2026. Neither fit nor calibration nor view selection may see these outcomes. No outcome from this set may update another test fixture's rating.
2. Use each league's first assessment day at 00:00 UTC as its exclusive boundary. Require all historical result and evidence times to precede the relevant cutoff, including late archive commits. Use one chronological and one held-out-league fold per league with all four role sets reviewed separately before fitting. The latter must exclude that competition throughout fitting, tuning and calibration. Retain all fixtures and the same treatment of new clubs as the frozen rating engine. No silently dropped leagues or manufactured history.
3. For Elo only, fit the existing temperature on the earlier calibration role. Compute type-1 quantiles at 0.20 and 0.70 of raw home-win minus away-win probability on that same role. A cut-point tie belongs to the upper band. For each band with n rows, add sqrt(n) pseudo-observations distributed according to that band's mean temperature probabilities. Normalize the resulting three class counts. Require at least ten rows per band, strict ordering of home-minus-away rates, and the existing class and time support. Stop on failure. For each later fixture mix 90% of its band rates with 10% of its own temperature probabilities. Only derived 1X2 changes. Preserve the existing venue calibration. Apply every existing prior view and outer promotion check, including the unadjusted 0.01 gap. No alternative challenger may be selected on the assessment results.
4. Approval of this proposal allows preparing the exact forward folds and implementing the experimental recipe in isolation. Exact folds require their own owner review before production fitting. The two fresh executions, independent replay and release checks still apply. If the challenger fails, keep CL forecasts disabled. Future model changes require fresh assessment evidence.

## Source and identity scope

[Source pins](forward_sources.csv) bind exact repository commits, input bytes, licence bytes and selected fixture hashes. The 10 usable files have 35–69 results each, through 12 October at the latest. The Belgian file is excluded because line 54 has an unparsed postponement notice. No result or kickoff was inferred. The match inventory omits scores. Partial coverage is a limitation for a noisy small-sample statistic and the test cannot establish CL-specific calibration by itself.

[Identity proposals](forward_identities.csv) contain 176 names. 150 match existing normalized aliases. Review the nine proposed links to existing clubs and 17 proposed new clubs. The seven spelling or sponsor aliases and two affix matches are suggestions. All rows remain pending. The 36 current UCL club identities stay unchanged.

## Reproduction

Run `Rscript --vanilla scripts/club_calibration_study.R` from the project root. For source review, check out the pinned OpenFootball commits in sibling directories named after the repositories, then run `Rscript --vanilla scripts/prepare_club_forward_inventory.R <parent-directory>`. The scripts write only diagnostics and proposed review evidence. The review manifest binds both scripts, evidence and existing policy inputs.
