# CL independent assessment · Exact folds for owner review

This review covers 20 folds and 80 role sets derived from the [approved proposal](../README.md) and its [decision](../owner_review.json). Approval permits fitting and scoring this single experiment in isolation. It grants no release or dashboard authority.

- [Fold register](fold_registry.csv) lists every exclusive cutoff, role count, competition exclusion and late-evidence discard count.
- [Exact role inventory](role_inventory.csv.gz) contains sorted, pipe-separated fixture IDs per fold and role. Read it with `read.csv(gzfile("role_inventory.csv.gz"))`.
- [Assessment index](assessment_index.csv) links all 498 score-free IDs to [fixtures](../forward_fixtures.csv), [pins](../forward_sources.csv) and [identities](../forward_identities.csv). Belgium remains excluded. New clubs retain the frozen engine's initial rating.
- [Manifest](review_manifest.csv) binds the decision, original pins, historical results file and derivation scripts. The pending wording inside the original proposal is preserved by its hash.

Each league contributes a chronological fold and a second fold excluding that entire league from fit, tuning, temperature, bands and view selection. They assess the same fixtures, giving 498 unique matches across ten partial domestic seasons. The two sets of scores are paired. They cannot establish CL-specific calibration in isolation.

Only the accepted 16,277-match history can supply prior roles. Require kickoff, completion and evidence strictly before the first assessment day at midnight UTC. The Austrian cutoff on 31 July excludes an archive update later that day. Reserve the last 20% of eligible history (at least 240 matches) using whole time batches and the existing minimum support rule. Fit on 10,778–12,267 earlier knowable matches. Split the reserved period at its middle batch. Remove results unavailable before the first selection batch from the early role, leaving 1,180–1,355 calibration matches and 1,432–1,653 selection matches per fold.

The Elo challenger uses the approved 20th and 70th percentile bands with 10% continuous weight. Venue keeps temperature scaling. All prior-view limits, 24 release gates including the 0.01 calibration gap, 36-club coverage, repeatability and independent replay requirements remain in force. No assessment outcome updates a prediction. No alternative challenger may be chosen using these outcomes.

Run `python3 scripts/verify_club_forward_folds.py` from the repository root for independent membership replay. The R preparation script uses the locally cached source bytes or the pinned checkouts under a supplied parent directory. It refuses to overwrite a sealed inventory.
