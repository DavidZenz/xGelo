"""Generate one portable, offline preview. No server, predictions or external assets."""
import json
from ingest import BASE, build, validate, validate_draw

def make_preview(value, template):
    if (value.get("schema_version") != 1 or value.get("forecasts_enabled") is not False
            or any(row["kickoff_utc"] is not None for row in value["fixtures"])):
        raise ValueError("preview accepts only display-only source data")
    fields = ("group", "matchday", "date", "source_kickoff", "home", "away")
    records = [tuple(row[k] for k in fields) for row in value["fixtures"]]
    # Check topology again for preview-only builds. Dual-source agreement is
    # established by ingest.py, not by inspecting the JSON in isolation.
    validate(records, records, value["groups"])
    draw = json.loads((BASE / "draw.json").read_text(encoding="utf-8"))
    validate_draw(value["groups"], draw["groups"])
    if value != build(records, value["groups"]):
        raise ValueError("fixture annotations differ from reviewed rules")
    if template.count("__DATA__") != 1:
        raise ValueError("expected one data marker")
    payload = json.dumps(value, ensure_ascii=False, separators=(",", ":")).replace("<", "\\u003c")
    return template.replace("__DATA__", payload)

def main():
    data = json.loads((BASE / "fixtures.json").read_text(encoding="utf-8"))
    template = (BASE / "preview.template.html").read_text(encoding="utf-8")
    (BASE / "preview.html").write_text(make_preview(data, template), encoding="utf-8")

if __name__ == "__main__":
    main()
