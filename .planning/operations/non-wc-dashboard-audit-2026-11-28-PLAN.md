# Active competition dashboard audit, 28 November 2026

Scope covers the Nations League, Champions League and EURO qualifying dashboards.

1. Check the public HTML, payloads, navigation, fixture dates and section availability against the installed release and operational records.
2. Investigate two independently observed failures in parallel. Check the Nations League source adapter against UEFA knockout records and check state construction after the last league fixture. Repair demonstrated defects and cover each with a regression.
3. Exercise the ordinary three-competition refresh through source, state, outcomes, and publication checks. Preserve existing model, source and draw approvals and record any external dependencies.
4. Verify the final public state and record which content is current, unavailable or still blocked.
