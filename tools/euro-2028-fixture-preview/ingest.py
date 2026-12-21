"""Parse two pinned UEFA fixture layouts; never infer UTC or forecasting inputs."""
from collections import Counter
from datetime import datetime
import hashlib
import json
from pathlib import Path
import re
import subprocess

BASE = Path(__file__).resolve().parent
SOURCES = {
    "group": ("https://editorial.uefa.com/resources/02ac-223fc7bd54f3-1a91ca1b4057-1000/eq_26-28_qualifying_group_stage_fixtures_by_group.pdf", "318419480e25445b810e1ce6b72f7c0ec7bfdbba31c7d42b1e12922fdca7e70a"),
    "matchday": ("https://editorial.uefa.com/resources/02ac-223fc861c7ac-23dc9d615102-1000/eq_26-28_qualifying_group_stage_fixtures_by_matchday.pdf", "e1922e5d7fd5efc9f4fc7f59f1a2a641693326b12102d856a191deb1c106b540"),
}
TIME = re.compile(r"(?:[01]\d|2[0-3]):[0-5]\d(?:/(?:[01]\d|2[0-3]):[0-5]\d\*)?")
SLOT = re.compile(r"(QF[1-4]-(?:WIN|DFT)) ([A-Z]{3}/[A-Z]{3})")
DAYS = ("Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday")

def source_text(kind):
    path = BASE / "sources" / f"{kind}.pdf"
    if hashlib.sha256(path.read_bytes()).hexdigest() != SOURCES[kind][1]:
        raise ValueError(f"{kind}: source hash changed, review before regenerating")
    return subprocess.check_output(["pdftotext", "-layout", str(path), "-"], text=True)

def parse(text, kind):
    records, members, headings = [], {}, []
    group_layout = kind == "group"
    for page in text.split("\f"):
        if not page.strip():
            continue
        heading = re.search(r"^\s*(?:GROUP ([A-L]) FIXTURES|MATCHDAY (\d+))\s*$", page, re.M)
        if not heading or bool(heading[1]) != group_layout:
            raise ValueError(f"{kind}: bad page heading")
        group, matchday = heading.groups()
        if "20:45/18:00*" in page:
            if "first kick-off time is applied for the UEFA Nations League quarter-finalist listed first" not in page:
                raise ValueError(f"{kind}: missing conditional kickoff rule")
            if (group == "E" or matchday == "10") and "two matches will be played simultaneously" not in page:
                raise ValueError(f"{kind}: missing simultaneous kickoff rule")
        headings.append(group if group_layout else int(matchday))
        if group_layout:
            header = page[:re.search(r"^\s*MD +DATE", page, re.M).start()].strip().splitlines()
            members[group] = [part for line in header[1:] for part in re.split(r"\s{2,}", line.strip()) if part]
        for line in page.splitlines():
            if not re.match(r"^\s*(?:\d+ +)?\d{2}\.\d{2}\.\d{4}", line):
                continue
            fields = re.split(r"\s{2,}", line.strip())
            if len(fields) != 6:
                raise ValueError(f"{kind}: bad row {line}")
            if group_layout:
                md, date, day, time, home, away = fields
                g = group
            else:
                date, day, time, g, home, away = fields
                md = matchday
            dt = datetime.strptime(date, "%d.%m.%Y")
            if day != DAYS[dt.weekday()] or dt.year != 2027 or not TIME.fullmatch(time) or g not in "ABCDEFGHIJKL" or len(g) != 1:
                raise ValueError(f"{kind}: bad date, kickoff or group in {line}")
            records.append((g, int(md), dt.date().isoformat(), time, home, away))
    required = list("ABCDEFGHIJKL") if group_layout else list(range(1,11))
    if headings != required:
        raise ValueError(f"{kind}: duplicate, missing or unordered pages")
    return records, members

def validate(records, second, members):
    if len(records) != 192 or Counter(records) != Counter(second):
        raise ValueError(f"fixture layouts disagree: {list((Counter(records)-Counter(second)).items())[:4]} / {list((Counter(second)-Counter(records)).items())[:4]}")
    if set(members) != set("ABCDEFGHIJKL"):
        raise ValueError("wrong groups")
    slots, labels = {}, []
    for group, teams in members.items():
        labels.extend(teams)
        if len(teams) != (4 if group <= "F" else 5) or len(set(teams)) != len(teams):
            raise ValueError(f"bad membership in {group}")
        for team in teams:
            if slot := SLOT.fullmatch(team):
                slots[slot[1]] = slot[2]
            elif team.startswith("QF"):
                raise ValueError(f"malformed slot: {team}")
        actual = Counter((a,b) for g,_,_,_,a,b in records if g == group)
        expected = Counter((a,b) for a in teams for b in teams if a != b)
        if actual != expected:
            raise ValueError(f"{group}: invalid directed pairs")
    if len(labels) != len(set(labels)):
        raise ValueError("duplicate membership across groups")
    expected_slots = {"QF1":"ESP/FRA","QF2":"NOR/ENG","QF3":"NED/POR","QF4":"BEL/GER"}
    if slots != {f"{q}-{role}":pair for q,pair in expected_slots.items() for role in ("WIN","DFT")}:
        raise ValueError(f"wrong slot pairs {slots}")

def validate_draw(members, draw):
    spellings = {"Bosnia-Herzegovina": "Bosnia and Herzegovina"}
    if set(members) != set(draw):
        raise ValueError("official draw groups differ")
    for group, teams in members.items():
        normalized = Counter(spellings.get(team, team) for team in teams)
        if normalized != Counter(draw[group]):
            raise ValueError(f"{group}: official draw membership differs")

def build(records, members):
    out = []
    for g, md, date, time, home, away in sorted(records, key=lambda row: (row[2],row[0],row[4])):
        note, status = None, "source_only"
        display_time = time
        if time.endswith("*"):
            if time != "20:45/18:00*" or g not in ("D", "E"):
                raise ValueError("unreviewed conditional kickoff")
            status = "conditional"
            role = "loses" if g == "D" else "wins"
            note = (f"Conditional kickoff. 20:45 if Norway {role} Nations League quarter-final 2, "
                    f"18:00 if England {role}.")
            if g == "E" and md == 10:
                note += " Romania vs Belarus and the quarter-final winner vs Sweden start simultaneously."
        if (date, home, away) == ("2027-03-29","Austria","Moldova"):
            display_time, status = "18:00", "federation_update"
            note = "ÖFB reports that UEFA approved the move from 20:45 in the original PDF to 18:00 in Vienna."
        def entity(label):
            m = SLOT.fullmatch(label)
            return m[1] if m else label
        out.append(dict(group=g, matchday=md, date=date, source_kickoff=time,
                        source_time_heading="KO (CET)", kickoff_utc=None,
                        kickoff_status=status, display_kickoff=display_time,
                        home=home, away=away, home_entity=entity(home), away_entity=entity(away), note=note))
    return dict(schema_version=1, competition="UEFA EURO 2028 qualifying group stage",
                sources={kind:dict(url=url,sha256=sha) for kind,(url,sha) in SOURCES.items()},
                groups=members, fixtures=out, forecasts_enabled=False)

def main():
    records, members = parse(source_text("group"), "group")
    second, _ = parse(source_text("matchday"), "matchday")
    validate(records, second, members)
    draw = json.loads((BASE / "draw.json").read_text(encoding="utf-8"))
    validate_draw(members, draw["groups"])
    value = build(records, members)
    target = BASE / "fixtures.json"
    target.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Matched {len(records)} fixture rows across both layouts; validated {len(members)} groups.")

if __name__ == "__main__":
    main()
