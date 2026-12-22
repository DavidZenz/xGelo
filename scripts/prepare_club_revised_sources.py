"""Create a score-free proposal. No downloads, model fitting or release writes."""
import csv
import hashlib
import json
import re
from datetime import datetime
from pathlib import Path

BASE = Path("data/club/production_protocol/review/calibration-revised-2026-12-22")
CACHE = Path("data/club/local_raw/revised-2026-12-22")
OLD = Path("data/club/production_protocol/review/calibration-2026-12-22")
SOURCES = {
    "pl": ("england", 5996, 20, "2026-12-22T09:58:42Z", "c3e5ad96343774ef57c49868c63f0540e834091eafad3bf6682eb8e288d7d0f5"),
    "bl1": ("germany", 4937, 18, "2026-12-22T09:58:41Z", "d5a540cd08dedc7baea32afec4cc92c6cfd5e0dd6aff07e14a0252851f45a01c"),
    "ere": ("netherlands", 6027, 18, "2026-12-22T09:58:42Z", "95c3bf6afacdc22eb9d166e363e6cb2dfd4df491ce42ac56d47d7799d7ce61ba"),
}
ALIASES = {
    "TSG Hoffenheim": "TSG 1899 Hoffenheim",
    "FC Arsenal": "Arsenal FC", "FC Liverpool": "Liverpool FC", "Hull City": "Hull City AFC",
    "Brentford F.C.": "Brentford FC", "Sunderland": "Sunderland AFC",
    "AZ Alkmaar": "AZ", "FC Twente Enschede": "FC Twente '65", "SC Cambuur": "SC Cambuur-Leeuwarden",
    "PSV Eindhoven": "PSV", "Excelsior Rotterdam": "SBV Excelsior", "NEC Nijmegen": "NEC",
    "SC Telstar": "Telstar 1963", "Willem II": "Willem II Tilburg",
    "1.FC Slovácko": "1. FC Slovácko", "FC Fastav Zlín": "FC Zlín",
    "Bohemians 1905": "Bohemians Praha 1905", "FK Mlada Boleslav": "FK Mladá Boleslav",
    "Hradec Kralove": "FC Hradec Králové", "Sparta Praha": "AC Sparta Praha",
}
NEW = {"Artis Brno": "club_cze_artis_brno", "Zbrojovka Brno": "club_cze_zbrojovka_brno"}


def require(ok, label):
    if not ok:
        raise ValueError(f"Unverified assessment input: {label}")


def pin(name, expected):
    data = (CACHE / name).read_bytes()
    require(hashlib.sha256(data).hexdigest() == expected, name)
    return data


def read(path):
    with path.open(encoding="utf-8", newline="") as stream:
        return list(csv.DictReader(stream))


def write(path, rows):
    with path.open("w", encoding="utf-8", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=list(rows[0]), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


def openliga(key, old):
    comp, league, nteams, observed, digest = SOURCES[key]
    games = json.loads(pin(key + ".json", digest))
    prior = [r for r in old if r["competition"] == comp]
    names = {r[s+"_name"]: r[s+"_id"] for r in prior for s in ("home", "away")}
    seen = {(r["home_id"], r["away_id"]) for r in prior}
    require(len(names) == nteams and len(prior) == len(seen), comp)
    teams, all_pairs, repeated, rows = {}, set(), set(), []
    require(len(games) == len({g["matchID"] for g in games}) == nteams*(nteams-1), comp)
    for game in games:
        require((game["leagueShortcut"], game["leagueId"], game["leagueSeason"]) == (key, league, 2026), comp)
        pair = []
        for team in (game["team1"], game["team2"]):
            raw, tid = team["teamName"], team["teamId"]
            alias = ALIASES.get(raw, raw if raw in names else raw + " FC")
            ref = (raw, alias, names[alias])
            require(teams.setdefault(tid, ref) == ref, tid)
            pair.append(ref[2])
        pair = tuple(pair)
        require(pair[0] != pair[1] and pair not in all_pairs, pair)
        all_pairs.add(pair)
        kickoff = game["matchDateTimeUTC"]
        datetime.strptime(kickoff, "%Y-%m-%dT%H:%M:%SZ")
        if game["matchIsFinished"] is False:
            require(kickoff >= "2026-12-21", "unresolved earlier fixture")
            continue
        result = [r for r in game["matchResults"] if r["resultTypeKind"] == "After90Minutes"]
        require(game["matchIsFinished"] is True and len(result) == 1 and
                all(type(result[0][f"pointsTeam{i}"]) is int and result[0][f"pointsTeam{i}"] >= 0
                    for i in (1, 2)) and kickoff < "2026-12-21", "regulation")
        if pair in seen:
            repeated.add(pair)
            continue
        require(kickoff[:10] > max(r["event_date"] for r in prior), "prior window")
        rows.append(dict(match_id=f'revised_{comp}_{game["matchID"]}', competition_id=comp,
                         season_id="2026-27", event_date=kickoff[:10], kickoff_utc=kickoff,
                         kickoff_precision="instant", home_club_id=pair[0], away_club_id=pair[1],
                         source_sha256=digest, source_match_id=game["matchID"], evidence_available_at_utc=observed))
    require(repeated == seen and len(teams) == len({t[2] for t in teams.values()}) == nteams, comp)
    identities = [dict(competition=comp, source_id=tid, source_name=name, reference_name=alias,
                       proposed_club_id=cid, evidence="previous_forward_roster")
                  for tid, (name, alias, cid) in sorted(teams.items())]
    return rows, identities, len(repeated)


def czech():
    digest = "b7f0daec5be37b109d2069354a1d48c84e012372ac8caff9dd7dc98340477c51"
    lines = pin("2026-27_cz1.txt", digest).decode().splitlines()
    historical = read(Path("data/club/identity_reviews/historical_owner_review.csv"))
    names = {r["display_value"]: r["club_id"] for r in historical
             if r["association_code"] == "CZE" and r["review_state"] == "approved"}
    names.update(NEW)
    rows, teams = [], {}
    day = None
    for i, line in enumerate(lines, 1):
        text = line.strip()
        if re.fullmatch(r"[A-Z][a-z]{2} [A-Z][a-z]{2} \d{1,2}( 20\d\d)?", text):
            day = datetime.strptime(" ".join(text.split()[:3])+" 2026", "%a %b %d %Y").date().isoformat()
        match = re.fullmatch(r"(?:\d\d:\d\d\s+)?(.+?)\s+\d+-\d+(?:\s+\(\d+-\d+\))?\s+(.+)", text)
        if not match or text.startswith("("):
            continue
        require(day and "2026-07-25" <= day <= "2026-09-20", day)
        for team in match.groups():
            alias = ALIASES.get(team, team)
            teams[team] = dict(competition="czech-republic", source_id="name:"+team, source_name=team,
                               reference_name=alias, proposed_club_id=names[alias],
                               evidence="new_club" if team in NEW else "historical_roster")
        rows.append(dict(match_id=f"revised_czech-republic_line_{i:06}", competition_id="czech-republic",
                         season_id="2026-27", event_date=day, kickoff_utc="", kickoff_precision="date",
                         home_club_id=teams[match[1]]["proposed_club_id"], away_club_id=teams[match[2]]["proposed_club_id"],
                         source_sha256=digest, source_match_id=f"line_{i:06}", evidence_available_at_utc="2026-12-18T17:11:22Z"))
    require(len(rows) == 71 and len(teams) == 16, "Czech inventory")
    return rows, [teams[t] for t in sorted(teams)]


def main():
    old = read(OLD / "forward_fixtures.csv")
    require(len(old) == 498, "previous assessments")
    licence = "5bef523af0ff19c3836e715977092d4e8f987db758abb025a8ab102ff8ef7420"
    pin("licence.html", licence)
    cc0 = "36ffd9dc085d529a7e60e1276d73ae5a030b020313e6c5408593a6ae2af39673"
    pin("LICENSE.md", cc0)
    rows, teams = czech()
    # The latest historical development evidence arrived on 29 July.
    early = [r for r in rows if r["event_date"] <= "2026-07-29"]
    require(len(early) == 8, "pre-cutoff Czech rows")
    rows = [r for r in rows if r["event_date"] > "2026-07-29"]
    url = "https://github.com/openfootball/europe/blob/ad0889ecbffdeee33bb2681cb9c7c4e72f1b76ab/"
    pins = [dict(competition="czech-republic", url=url+"czech-republic/2026-27_cz1.txt",
                 source_sha256=rows[0]["source_sha256"], licence="CC0-1.0", licence_url=url+"LICENSE.md",
                 licence_sha256=cc0, excluded_previous=0, excluded_early=len(early), selected=len(rows))]
    for key in SOURCES:
        selected, roster, excluded = openliga(key, old)
        rows.extend(selected)
        teams.extend(roster)
        pins.append(dict(competition=SOURCES[key][0], url=f"https://api.openligadb.de/getmatchdata/{key}/2026",
                         source_sha256=SOURCES[key][4], licence="ODbL-1.0", licence_url="https://www.openligadb.de/lizenz",
                         licence_sha256=licence, excluded_previous=excluded, excluded_early=0, selected=len(selected)))
    require(len(rows) == len({r["match_id"] for r in rows}) == 340, "fresh count")
    require(len(teams) == len({r["proposed_club_id"] for r in teams}) == 72, "identities")
    require(not (BASE / "review_manifest.csv").exists(), "sealed directory")
    BASE.mkdir(parents=True, exist_ok=True)
    write(BASE / "sources.csv", pins)
    write(BASE / "identities.csv", teams)
    write(BASE / "excluded_early.csv", early)
    write(BASE / "assessment_index.csv", sorted(rows, key=lambda r: r["match_id"]))


if __name__ == "__main__":
    main()
