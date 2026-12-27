# Champions League club forecasts
Production release club-v3-4a1b78ff0cbfc6cee30c3b9a
The promoted Elo negative-binomial model uses 16,277 historical results available before 27 October 2026 UTC. All 36 current clubs have connected history.
The latest reviewed rolling fold supplies prior-only tuning and calibration revised__rolling_origin_league_season__england__2026-27
Fixed odds bands pool draw rates halfway and blend 5% raw Elo probabilities into the group estimates. Only regulation home, draw and away probabilities change. Raw score grids use goals 0 through 40 with one renormalization.
Both runs passed all 24 gates. The calibration gap of 0.009657 narrowly met the 0.010000 limit on 340 matches across four domestic leagues. CL accuracy is uncertain.
No assessment results update the fit or ratings. The model omits current xG, injuries, lineups, suspensions and player data. Ratings decay from the frozen historical state.
Tournament projections require the separate approved tournament policy and validated current source.
