# Revised CL calibration and exact assessment inventory · 22 December 2026

**Pending owner review.** This package covers one calibration method, the new sources and identity mappings, and the exact eight folds below. Approval permits two fresh isolated runs and independent scoring under all 24 existing gates. It grants no release or publication authority. Public forecasts remain disabled.

## Why this change

The previous method defined favourites by percentiles. Its cutoffs changed with the mix of teams in each calibration window. The proposed method uses fixed ratios between home and away win probabilities. It pools some draw information across all three groups to reduce sensitivity to small samples.

| Prior selection window | Matches | Previous calibration gap | Revised gap | Brier change vs raw Elo | Log loss change vs raw Elo |
|---|---:|---:|---:|---:|---:|
| March–May 2025 | 1,213 | 0.01867 | 0.01558 | +0.90% | +0.66% |
| December 2025–May 2026 | 1,652 | 0.02739 | 0.01458 | +0.41% | +0.34% |

**Both development gaps remain above 0.01000.** The method passed the prior selection limits in both windows and improved the equal-league calibration comparison. The first window has little margin under the 1% Brier limit. Both windows informed the choice, so neither counts as independent assessment. The second window overlaps prior selection evidence by design.

[Development metrics](../../../../../outputs/club_model/diagnostics/revised-2026-12-22/development.csv) and [fixed-ratio search](../../../../../outputs/club_model/diagnostics/revised-2026-12-22/search.csv) cover the final comparison. Exploratory alternatives included a favourite-versus-underdog logistic model, clustering probabilities, percentile bands with different continuous weights and draw pooling. Of 216 fixed-ratio settings, 92 met both windows' prior performance limits. Setting 44 minimized the worse of the two calibration gaps among those settings. No fresh 2026/27 outcome was used to choose it.

## Frozen candidate

1. Retain the historical corpus, tuning grid, Elo engine, negative-binomial fits, venue comparator, seeds and score grids. Only the derived Elo home/draw/away probabilities change.
2. On each earlier calibration role, fit the existing temperature. Use raw probabilities to define three groups. The away-favourite group requires away win probability strictly greater than 1.75 times home win probability. The home-favourite group requires home win probability at least 2.25 times away win probability. All other matches form the middle group.
3. Average each group's observed frequencies and mean temperature probabilities with equal weights. Move its draw probability halfway toward the calibration role's pooled draw frequency. Rescale home and away proportionally to preserve their ratio. Require the existing class, time and row support, ten or more observations per group, and strictly increasing home-minus-away rates. Fail on insufficient support.
4. Blend 95% of the group rates with 5% of each fixture's raw probabilities. Use the existing prior selection decision for each candidate. Preserve the 0.01 unadjusted outer calibration limit, 36-club connectivity, every other gate, independent replay and release checks. No alternative challenger may be selected using these 340 outcomes.

## Assessment inventory

| Top flight | Earlier assessment overlaps removed | Earlier evidence cutoff exclusions | Fresh matches |
|---|---:|---:|---:|
| Czech Republic | 0 | 8 | 63 |
| England | 60 | 0 | 99 |
| Germany | 36 | 0 | 90 |
| Netherlands | 63 | 0 | 88 |

The [score-free index](assessment_index.csv) covers 31 July through 20 December 2026. All 159 overlapping home-away pairings were removed independent of date or provider ID. [Eight Czech matches](excluded_early.csv) preceded the final development evidence on 29 July and were reserved outside the test. The scope is domestic top flights represented in accepted history with new, fully parsed regulation results and reviewable source rights. No previous CL dashboard outcomes or second divisions enter the test.

The [72 proposed identities](identities.csv) include two new Czech IDs for Artis Brno and Zbrojovka Brno. Eight of these 72 clubs lack accepted history and receive the unchanged initial Elo treatment. They are domestic assessment participants. All 36 current CL clubs remain connected. The [fold register](fold_registry.csv) and [exact memberships](role_inventory.csv.gz) bind 32 role sets. Each league supplies one chronological and one held-out-league fold with the same assessment matches. The latter excludes the league throughout tuning, fit, calibration and view selection. The exclusive outer cutoff is midnight UTC on the first assessment day in that league. No new outcome updates ratings or training. Four paired leagues are a small sample and cannot establish CL-specific accuracy.

## Provenance and checks

[Source pins](sources.csv) bind exact snapshot and licence hashes. Data from [OpenLigaDB](https://www.openligadb.de/) for England, Germany and the Netherlands are licensed under [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/). The corresponding fixture extracts and provider mappings retain that licence. Use only finished games with a single After90Minutes result. Czech data are from [OpenFootball Europe](https://github.com/openfootball/europe/blob/ad0889ecbffdeee33bb2681cb9c7c4e72f1b76ab/czech-republic/2026-27_cz1.txt) under [CC0](https://github.com/openfootball/europe/blob/ad0889ecbffdeee33bb2681cb9c7c4e72f1b76ab/LICENSE.md). No raw API responses or scores are included in this package.

Run `python3 -B scripts/verify_club_revised_folds.py` from the project root using the pinned local bytes. The [manifest](review_manifest.csv) binds the code, development results, earlier evidence, source pins, gate registry and exact role assignments. The owner decision is separate from the sealed files.
