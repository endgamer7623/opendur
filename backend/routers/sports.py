"""
Sports standings router — GET /sports/f1/standings, GET /sports/nba/playoffs

F1: fetches driver standings from the Jolpi.ca Ergast mirror (1 h cache).
NBA: fetches playoff bracket from NBA.com CDN (15 min cache).
No auth required (public data, same as /news).
"""
from __future__ import annotations

import time
from typing import Any

import httpx
from fastapi import APIRouter

router = APIRouter(prefix="/sports", tags=["sports"])

# ── F1 cache ──────────────────────────────────────────────────────────────────

_F1_CACHE: dict[str, Any] = {"entries": [], "at": 0.0}
_F1_TTL = 3600  # 1 hour

# Try current season first, then explicit years as fallback
_F1_URLS = [
    "https://api.jolpi.ca/ergast/f1/current/driverStandings.json",
    "https://api.jolpi.ca/ergast/f1/2025/driverStandings.json",
    "https://api.jolpi.ca/ergast/f1/2024/driverStandings.json",
]

_HEADERS = {
    "User-Agent": (
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
        "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36"
    ),
    "Accept": "application/json",
}


def _parse_jolpi(data: dict) -> list[dict]:
    result: list[dict] = []
    try:
        lists = (
            data.get("MRData", {})
            .get("StandingsTable", {})
            .get("StandingsLists", [])
        )
        if not lists:
            return result
        for entry in lists[0].get("DriverStandings", []):
            driver = entry.get("Driver", {})
            cons = entry.get("Constructors", [])
            result.append({
                "pos": int(entry.get("position", 0)),
                "code": driver.get("code", "---"),
                "last_name": driver.get("familyName", "?"),
                "team": cons[0].get("name", "?") if cons else "?",
                "points": entry.get("points", "0"),
            })
    except Exception:
        pass
    return result


@router.get("/f1/standings")
async def f1_standings(limit: int = 6) -> dict:
    """F1 driver standings, top `limit` drivers, cached 1 hour."""
    if _F1_CACHE["entries"] and time.time() - _F1_CACHE["at"] < _F1_TTL:
        return {"entries": _F1_CACHE["entries"][:limit]}

    for url in _F1_URLS:
        try:
            async with httpx.AsyncClient(
                timeout=10.0, headers=_HEADERS, follow_redirects=True
            ) as client:
                r = await client.get(url)
                r.raise_for_status()
            entries = _parse_jolpi(r.json())
            if entries:
                _F1_CACHE["entries"] = entries
                _F1_CACHE["at"] = time.time()
                print(f"  🏎 [sports] F1 standings loaded ({len(entries)} drivers) from {url}")
                return {"entries": entries[:limit]}
        except Exception as exc:
            print(f"  ⚠️  [sports] F1 source failed ({url}): {exc}")

    # Serve stale cache rather than empty if network is down
    if _F1_CACHE["entries"]:
        print("  🏎 [sports] F1 standings returning stale cache")
        return {"entries": _F1_CACHE["entries"][:limit]}

    return {"entries": []}


# ── NBA Playoffs (via ESPN scoreboard) ────────────────────────────────────────
#
# The NBA.com CDN returns 403 to non-browser requests.
# ESPN's scoreboard API (already used for standings) embeds the current series
# record in every competition event.  We query seasontype=3 day-by-day up to
# 7 days back so off-days between games don't produce an empty result.

_NBA_PO_CACHE: dict[str, Any] = {"series": None, "at": 0.0}
_NBA_PO_TTL = 900  # 15 min

_ESPN_SB = "https://site.api.espn.com/apis/site/v2/sports/basketball/nba/scoreboard"

_ROUND_LABELS: dict[int | str, str] = {
    1: "Round 1",      "1": "Round 1",
    2: "Conf Semis",   "2": "Conf Semis",
    3: "Conf Finals",  "3": "Conf Finals",
    4: "NBA Finals",   "4": "NBA Finals",
}


def _parse_note(note_text: str) -> tuple[str, str]:
    """
    Parse (round_num_str, conf) from ESPN event note headline.
    Examples: "Eastern Conference Finals - Game 3" → ("3", "East")
              "NBA Finals - Game 1"                → ("4", "NBA Finals")
    """
    tl = (note_text or "").lower()
    conf = (
        "East" if "eastern" in tl
        else "West" if "western" in tl
        else "NBA Finals" if ("nba final" in tl or ("final" in tl and "conference" not in tl))
        else ""
    )
    rn = (
        "1" if "first round" in tl or "round 1" in tl
        else "2" if "second round" in tl or "semifinal" in tl
        else "3" if "conference final" in tl
        else "4" if "nba final" in tl or conf == "NBA Finals"
        else "0"
    )
    return rn, conf


def _note_text(event: dict) -> str:
    """Extract the best available note headline from an ESPN event."""
    # event.note.headline  (singular, old format)
    note = event.get("note") or {}
    if isinstance(note, dict):
        t = note.get("headline") or note.get("text") or ""
        if t:
            return t
    # event.notes[0].headline  (plural, newer format)
    for n in (event.get("notes") or []):
        t = n.get("headline") or n.get("text") or ""
        if t:
            return t
    # event.name as last resort (e.g., "NY Knicks at Indiana Pacers")
    return event.get("name") or ""


async def _fetch_espn_playoff_series() -> list[dict]:
    """
    Fetch current NBA playoff series records from the ESPN scoreboard.

    Key findings from debug:
    - season.type is None in the response body even with ?seasontype=3 in the URL
    - Series data lives at comp.series (not event.series)
    - Series type field is "playoff" (string), NOT an integer id
    - Round/conf must be derived from the event note headline, not the series title

    Strategy: gate on series_obj["type"] == "playoff" and walk back 7 days.
    """
    from datetime import datetime, timedelta, timezone

    series_latest: dict[str, dict] = {}

    async with httpx.AsyncClient(
        timeout=8.0, headers=_HEADERS, follow_redirects=True
    ) as client:
        for day_offset in range(7):
            dt = datetime.now(timezone.utc) - timedelta(days=day_offset)
            date_str = dt.strftime("%Y%m%d")
            url = f"{_ESPN_SB}?dates={date_str}&seasontype=3&limit=25"
            try:
                r = await client.get(url)
                if r.status_code != 200:
                    continue
                data = r.json()
                events: list[dict] = data.get("events") or []
                if not events:
                    continue

                for event in events:
                    note_headline = _note_text(event)
                    rn, conf = _parse_note(note_headline)

                    for comp in (event.get("competitions") or []):
                        series_obj = comp.get("series")
                        if not series_obj:
                            continue
                        # Gate on playoff type — avoids play-in and regular season
                        if series_obj.get("type") != "playoff":
                            continue

                        team_map: dict[str, str] = {
                            ct.get("id", ""): ct.get("team", {}).get(
                                "abbreviation", "???"
                            )
                            for ct in (comp.get("competitors") or [])
                        }
                        s_comps: list[dict] = series_obj.get("competitors") or []
                        if len(s_comps) < 2:
                            continue

                        wins = [int(c.get("wins", 0)) for c in s_comps]
                        abbrs = [
                            team_map.get(str(c.get("id", "")), "???")
                            for c in s_comps
                        ]
                        key = "-".join(sorted(abbrs))
                        if key in series_latest:
                            continue  # Keep more-recent record

                        is_complete = bool(
                            series_obj.get("completed", False)
                        ) or max(wins) >= 4

                        series_latest[key] = {
                            "round": rn,
                            "round_label": _ROUND_LABELS.get(
                                int(rn) if rn.isdigit() else 0, "Playoffs"
                            ),
                            "conf": conf,
                            "high_abbr": abbrs[0],
                            "low_abbr": abbrs[1],
                            "high_wins": wins[0],
                            "low_wins": wins[1],
                            "is_complete": is_complete,
                        }

                if series_latest:
                    active = sum(1 for s in series_latest.values() if not s["is_complete"])
                    print(
                        f"  🏀 [sports] NBA playoffs found {len(series_latest)} series "
                        f"({active} active) from date={date_str}"
                    )
                    return list(series_latest.values())

            except Exception as exc:
                print(f"  ⚠️  [sports] NBA ESPN error ({url}): {exc}")
                continue

    print("  🏀 [sports] No NBA playoff series in last 7 days — regular season or off-season")
    return []


async def _fetch_nba_playoffs() -> list[dict]:
    """Cached NBA playoff series via ESPN scoreboard."""
    if (
        _NBA_PO_CACHE["series"]  # non-empty list only — don't serve stale empty result
        and time.time() - _NBA_PO_CACHE["at"] < _NBA_PO_TTL
    ):
        return _NBA_PO_CACHE["series"]

    try:
        series = await _fetch_espn_playoff_series()
        _NBA_PO_CACHE["series"] = series
        _NBA_PO_CACHE["at"] = time.time()
        active = sum(1 for s in series if not s["is_complete"])
        print(f"  🏀 [sports] NBA playoffs: {len(series)} series, {active} active (ESPN)")
        return series
    except Exception as exc:
        print(f"  ⚠️  [sports] NBA playoffs ESPN fetch failed: {exc}")
        if _NBA_PO_CACHE["series"] is not None:
            return _NBA_PO_CACHE["series"]
        return []


@router.get("/nba/playoffs")
async def nba_playoffs() -> dict:
    """Current NBA playoff series, cached 15 min."""
    return {"series": await _fetch_nba_playoffs()}


# ── NBA Regular-Season Standings ───────────────────────────────────────────────

_NBA_STD_CACHE: dict[str, Any] = {"conferences": None, "at": 0.0}
_NBA_STD_TTL = 1800  # 30 min

_NBA_STD_URL = "https://site.api.espn.com/apis/v2/sports/basketball/nba/standings"


def _parse_espn_conf(conf: dict, limit: int) -> list[dict]:
    entries = (conf.get("standings") or {}).get("entries") or []
    result: list[dict] = []
    for i, e in enumerate(entries):
        if len(result) >= limit:
            break
        team = e.get("team") or {}
        stats = {s["name"]: s.get("value", 0) for s in (e.get("stats") or [])}
        result.append({
            "pos": i + 1,
            "abbr": team.get("abbreviation", "???"),
            "short_name": team.get("shortDisplayName") or team.get("name") or "?",
            "wins": int(stats.get("wins", 0)),
            "losses": int(stats.get("losses", 0)),
        })
    return result


async def _fetch_nba_standings(limit: int = 3) -> dict:
    """Internal helper: fetch and cache NBA regular-season standings."""
    if (
        _NBA_STD_CACHE["conferences"] is not None
        and time.time() - _NBA_STD_CACHE["at"] < _NBA_STD_TTL
    ):
        east, west = _NBA_STD_CACHE["conferences"]
        return {"east": east[:limit], "west": west[:limit]}

    try:
        async with httpx.AsyncClient(
            timeout=8.0, headers=_HEADERS, follow_redirects=True
        ) as client:
            r = await client.get(_NBA_STD_URL)
            r.raise_for_status()
        data = r.json()
        conferences = data.get("children") or []
        east: list[dict] = []
        west: list[dict] = []
        for conf in conferences:
            name = (conf.get("name") or "").lower()
            if "eastern" in name:
                east = _parse_espn_conf(conf, 8)
            elif "western" in name:
                west = _parse_espn_conf(conf, 8)
        _NBA_STD_CACHE["conferences"] = (east, west)
        _NBA_STD_CACHE["at"] = time.time()
        print(f"  🏀 [sports] NBA standings loaded (E:{len(east)} W:{len(west)})")
        return {"east": east[:limit], "west": west[:limit]}
    except Exception as exc:
        print(f"  ⚠️  [sports] NBA standings failed: {exc}")
        if _NBA_STD_CACHE["conferences"] is not None:
            east, west = _NBA_STD_CACHE["conferences"]
            return {"east": east[:limit], "west": west[:limit]}
        return {"east": [], "west": []}


@router.get("/nba/standings")
async def nba_standings(limit: int = 3) -> dict:
    """NBA regular-season standings, top `limit` teams per conference, cached 30 min."""
    return await _fetch_nba_standings(limit)


@router.get("/nba/data")
async def nba_data() -> dict:
    """
    Auto-detected NBA data.
    Returns playoffs if any series is active, otherwise regular-season standings.

    Playoff response:   {"mode": "playoffs",  "series": [...]}
    Standings response: {"mode": "standings", "east": [...], "west": [...]}
    """
    series = await _fetch_nba_playoffs()
    if any(not s["is_complete"] for s in series):
        return {"mode": "playoffs", "series": series}
    standings = await _fetch_nba_standings()
    return {"mode": "standings", **standings}
