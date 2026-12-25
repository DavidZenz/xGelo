# Nations League knockout tree and EURO qualifying forecasts

Requested 25 December 2026. Preserve both national models, the CL release, all input validation, forecast suppression, precision requirements and the atomic publication checks.

## 1. Nations League first

- [x] Bind the four quarter-final pairs to the existing official semi-final draw by fixture and team identities. Show both legs, two semi-finals, the final and third-place route. Keep play-offs separate. Never combine independent modal opponents into a predicted bracket.
- [ ] Show published progression chances only when authorized. Verify the routes, filters, stale/missing data, conflicting draws, keyboard and small screens. Compare the three dashboard datasets before publishing through the existing controller.
- [ ] Verify public pages and report the release separately from EURO activation.

## 2. EURO qualifying

- [ ] Check the official fixture and draw sources against the pinned display schedule and approved identities. Keep all unverified candidates isolated. Require the existing complete official schedule, stable IDs and confirmed UTC kickoffs before activation.
- [ ] Connect validated inputs, incumbent match forecasts, group simulation and existing qualification rules including NL priority, host and play-off dependencies. Preserve suppression for unresolved inputs. Exercise the pipeline in isolation.
- [ ] Connect refresh and presentation for eligible output. Verify the blocked path, a fully supported test path, regression tests and release checks. Keep the public fixture preview and forecasts off whenever any check remains unresolved.
- [ ] Document operational commands, evidence, remaining external dependencies and how to rerun safely.

## Verification log

The local bracket passed Chromium, Firefox and WebKit at 320, 390, 768 and 1440 pixels. The browser suite checked all eight paths, all 24 legs, contradictory inputs, suppression and a tied aggregate decided on penalties. The 15-view axe scan passed after underlining the draw source. Twelve R suites and all 118 operations tests passed. The staged controller run is `20261225T195903Z-2da6c01a`.
