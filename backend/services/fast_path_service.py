"""
Fast-path service — executes simple, deterministic computer commands
WITHOUT calling the LLM, saving API cost and latency.

Returns a FastResult if the message matched a known pattern, or None
to signal the caller to fall through to the full LLM tool-use loop.

Patterns handled here:
  • Volume: set/up/down/mute/unmute + current query
  • Brightness: set/up/down + current query
  • Kill process: kill / terminate / end task <name>
  • Show desktop / minimize all
  • Open URL: open <url> [in <browser>]
  • Reminders: set / list / cancel
  • Spotify: play <query>, pause, resume, next, previous
"""
from __future__ import annotations

import re
from dataclasses import dataclass, field
from typing import Optional

from services.computer_service import (
    get_volume, set_volume, set_mute,
    get_brightness, set_brightness,
    kill_process,
    minimize_window,
    open_url,
    schedule_reminder, list_reminders, cancel_reminder,
    set_clock_timer, set_clock_alarm,
    start_clock_stopwatch, stop_clock_stopwatch, lap_clock_stopwatch,
)


@dataclass
class FastResult:
    reply: str
    actions: list[dict] = field(default_factory=list)


# ── STT correction table ──────────────────────────────────────────────────────
_STT_FIXES: dict[str, str] = {
    "central sea":      "Central Cee",
    "central c":        "Central Cee",
    "the weakened":     "The Weeknd",
    "the weekend":      "The Weeknd",
    "lill baby":        "Lil Baby",
    "travis cock":      "Travis Scott",
    "kendrick lama":    "Kendrick Lamar",
    "juice world":      "Juice WRLD",
    "juice word":       "Juice WRLD",
    "nba youngboy":     "NBA YoungBoy",
    "young boy":        "NBA YoungBoy",
    "polo g":           "Polo G",
}

# Words that mean "play" is NOT a music command — fall through to LLM
_NON_MUSIC_PLAY = re.compile(
    r'\b(movie|film|video|episode|game|show|tv|netflix|youtube)\b', re.IGNORECASE
)


def _fix_stt(text: str) -> str:
    for wrong, correct in _STT_FIXES.items():
        text = re.sub(re.escape(wrong), correct, text, flags=re.IGNORECASE)
    return text


async def try_fast_path(message: str) -> Optional[FastResult]:
    """Return a FastResult if the message matches a simple pattern, else None."""
    msg = message.lower().strip()

    # ── Volume ────────────────────────────────────────────────────────────────

    if re.search(r'\b(what(?:\'s| is) (?:the )?|current |check )?volume\??$', msg):
        r = get_volume()
        if "error" not in r:
            state = " (muted)" if r.get("muted") else ""
            return FastResult(f"Volume is at {r['volume']}%{state}.", [_act("get_volume", {}, r)])

    m = re.match(r'(?:set |adjust )?volume (?:to |at )?(\d{1,3})\s*%?$', msg)
    if m:
        level = int(m.group(1))
        r = set_volume(level)
        reply = f"Volume set to {level}%." if r.get("set") else f"Couldn't set volume: {r.get('error')}"
        return FastResult(reply, [_act("set_volume", {"level": level}, r)])

    if re.search(r'\b(volume up|turn up|increase volume|louder)\b', msg):
        cur = get_volume().get("volume", 50)
        new = min(100, cur + 10)
        r = set_volume(new)
        return FastResult(f"Volume up to {new}%.", [_act("set_volume", {"level": new}, r)])

    if re.search(r'\b(volume down|turn down|decrease volume|quieter|lower volume)\b', msg):
        cur = get_volume().get("volume", 50)
        new = max(0, cur - 10)
        r = set_volume(new)
        return FastResult(f"Volume down to {new}%.", [_act("set_volume", {"level": new}, r)])

    if re.match(r'^mute\b', msg) or re.search(r'\bmute (?:the )?(?:audio|sound|music|volume|pc|computer)\b', msg):
        r = set_mute(True)
        return FastResult("Muted.", [_act("set_mute", {"muted": True}, r)])

    if re.match(r'^unmute\b', msg) or re.search(r'\bunmute\b', msg):
        r = set_mute(False)
        return FastResult("Unmuted.", [_act("set_mute", {"muted": False}, r)])

    # ── Brightness ────────────────────────────────────────────────────────────

    if re.search(r'\b(what(?:\'s| is) (?:the )?|current |check )?brightness\??$', msg):
        r = get_brightness()
        if "error" not in r:
            return FastResult(f"Brightness is at {r['brightness']}%.", [_act("get_brightness", {}, r)])

    m = re.match(r'(?:set |adjust )?brightness (?:to |at )?(\d{1,3})\s*%?$', msg)
    if m:
        level = int(m.group(1))
        r = set_brightness(level)
        reply = f"Brightness set to {level}%." if r.get("set") else f"Couldn't set brightness: {r.get('error')}"
        return FastResult(reply, [_act("set_brightness", {"level": level}, r)])

    if re.search(r'\b(brightness up|increase brightness|brighter)\b', msg):
        cur = get_brightness().get("brightness", 50)
        new = min(100, cur + 10)
        r = set_brightness(new)
        return FastResult(f"Brightness up to {new}%.", [_act("set_brightness", {"level": new}, r)])

    if re.search(r'\b(brightness down|decrease brightness|dimmer|dim (?:the )?screen)\b', msg):
        cur = get_brightness().get("brightness", 50)
        new = max(0, cur - 10)
        r = set_brightness(new)
        return FastResult(f"Brightness down to {new}%.", [_act("set_brightness", {"level": new}, r)])

    # ── Kill process ──────────────────────────────────────────────────────────

    m = re.match(r'(?:kill|terminate|end task|force quit|force close)\s+(?:process\s+|app\s+|program\s+)?(.+)', msg)
    if m:
        name = m.group(1).strip()
        r = kill_process(name)
        if r.get("killed"):
            procs = ", ".join(r.get("processes", [name]))
            return FastResult(f"Killed {procs}.", [_act("kill_process", {"name": name}, r)])

    # ── Show desktop / minimize all ───────────────────────────────────────────

    if re.search(r'\b(show desktop|minimize all|minimize everything|hide all windows)\b', msg):
        r = minimize_window("all")
        return FastResult("Showing desktop — all windows minimized.", [_act("minimize_window", {"title": "all"}, r)])

    # ── Open URL ──────────────────────────────────────────────────────────────

    m = re.match(
        r'(?:open|go to|browse to|navigate to|visit)\s+'
        r'(https?://\S+|(?:www\.)?[\w.-]+\.\w{2,}(?:/\S*)?)'
        r'(?:\s+in\s+(chrome|google chrome|edge|microsoft edge|firefox))?$',
        msg,
    )
    if m:
        raw_url = m.group(1)
        browser = (m.group(2) or "default").lower().replace("google ", "").replace("microsoft ", "")
        r = open_url(raw_url, browser)
        suffix = f" in {browser}" if browser != "default" else ""
        reply = f"Opened {raw_url}{suffix}." if r.get("opened") else f"Couldn't open URL: {r.get('error')}"
        return FastResult(reply, [_act("open_url", {"url": raw_url, "browser": browser}, r)])

    # ── Reminders ─────────────────────────────────────────────────────────────

    m = re.search(
        r'remind(?:\s+me)?(?:\s+to)?\s+(.+?)\s+in\s+(\d+(?:\.\d+)?)\s*(min(?:ute)?s?|hr?s?|hours?)',
        msg,
    )
    if not m:
        m = re.search(
            r'remind(?:\s+me)?\s+in\s+(\d+(?:\.\d+)?)\s*(min(?:ute)?s?|hr?s?|hours?)\s+(?:to\s+)?(.+)',
            msg,
        )
        if m:
            amount, unit, text = float(m.group(1)), m.group(2), m.group(3).strip()
        else:
            m = None
    else:
        text, amount, unit = m.group(1).strip(), float(m.group(2)), m.group(3)

    if m and text:
        minutes = amount * (60 if unit.startswith("h") else 1)
        r = schedule_reminder(text, minutes)
        label = r.get("fires_in", f"{int(minutes)} minutes")
        return FastResult(
            f"Reminder set: \"{text}\" — fires in {label}. ID: {r.get('id', '?')}",
            [_act("schedule_reminder", {"text": text, "delay_minutes": minutes}, r)],
        )

    if re.search(r'\b(show|list|what are|any)\b.{0,15}\breminders?\b', msg) or msg in ("reminders", "my reminders"):
        items = list_reminders()
        if not items:
            return FastResult("No reminders pending.", [])
        lines = [f"  • [{r['id']}] {r['text']} — {r['minutes_left']} min left" for r in items]
        return FastResult("Pending reminders:\n" + "\n".join(lines), [])

    m = re.match(r'cancel (?:reminder\s+)?([a-f0-9]{6,8})$', msg)
    if m:
        r = cancel_reminder(m.group(1))
        if r.get("cancelled"):
            return FastResult(f"Cancelled reminder: \"{r['text']}\".", [_act("cancel_reminder", {"id": m.group(1)}, r)])

    # ── Clock: timer ─────────────────────────────────────────────────────────

    # "set a 5 minute timer" / "5 minute timer" / "timer for 10 minutes 30 seconds"
    m = re.search(
        r'(?:set\s+(?:a\s+)?)?'
        r'(?:(\d+)\s*h(?:our)?s?)?\s*'
        r'(?:(\d+)\s*min(?:ute)?s?)?\s*'
        r'(?:(\d+)\s*sec(?:ond)?s?)?\s*'
        r'timer',
        msg,
    )
    if not m:
        m = re.search(
            r'timer\s+(?:for\s+)?'
            r'(?:(\d+)\s*h(?:our)?s?)?\s*'
            r'(?:(\d+)\s*min(?:ute)?s?)?\s*'
            r'(?:(\d+)\s*sec(?:ond)?s?)?',
            msg,
        )
    if m and any(m.group(i) for i in (1, 2, 3)):
        hours   = int(m.group(1) or 0)
        minutes = int(m.group(2) or 0) + hours * 60
        seconds = int(m.group(3) or 0)
        label   = re.sub(r'\b(set|a|an|the|timer|for|minute[s]?|second[s]?|hour[s]?|\d+)\b', '', msg).strip() or "Timer"
        r = set_clock_timer(minutes, seconds, label)
        dur = r.get("duration", f"{minutes}m")
        return FastResult(
            f"Timer set for {dur}. I'll notify you when it's done.",
            [_act("set_clock_timer", {"minutes": minutes, "seconds": seconds, "label": label}, r)],
        )

    # ── Clock: alarm ──────────────────────────────────────────────────────────

    # "set alarm for 7:30 AM" / "alarm at 6 30" / "wake me at 7"
    m = re.search(
        r'(?:set\s+(?:an?\s+)?)?alarm\s+(?:for|at)\s+(\d{1,2})(?::(\d{2}))?\s*(am|pm)?',
        msg,
    )
    if not m:
        m = re.search(
            r'wake\s+(?:me\s+)?(?:up\s+)?at\s+(\d{1,2})(?::(\d{2}))?\s*(am|pm)?',
            msg,
        )
    if m:
        hour    = int(m.group(1))
        minute  = int(m.group(2) or 0)
        am_pm   = (m.group(3) or "").upper()
        label   = re.sub(r'\b(set|an?|alarm|for|at|wake|me|up|\d+|am|pm|:)\b', '', msg).strip() or "Alarm"
        r = set_clock_alarm(hour, minute, label, am_pm)
        if r.get("set"):
            return FastResult(
                f"Alarm set for {r['time']}.",
                [_act("set_clock_alarm", {"hour": hour, "minute": minute, "am_pm": am_pm, "label": label}, r)],
            )

    # ── Clock: stopwatch ──────────────────────────────────────────────────────

    if re.search(r'\b(start|begin|run|go)\b.{0,10}\bstopwatch\b', msg) or msg in ("stopwatch", "start stopwatch"):
        r = start_clock_stopwatch()
        return FastResult("Stopwatch started.", [_act("start_clock_stopwatch", {}, r)])

    if re.search(r'\b(stop|pause|halt)\b.{0,10}\bstopwatch\b', msg):
        r = stop_clock_stopwatch()
        return FastResult("Stopwatch stopped.", [_act("stop_clock_stopwatch", {}, r)])

    if re.search(r'\blap\b.{0,10}\bstopwatch\b|\bstopwatch\b.{0,10}\blap\b', msg):
        r = lap_clock_stopwatch()
        return FastResult("Lap recorded.", [_act("lap_clock_stopwatch", {}, r)])

    # ── Spotify playback controls ─────────────────────────────────────────────

    from services.spotify_api_service import (
        play_spotify_api, pause_playback, resume_playback,
        next_track, previous_track, is_authorized,
    )

    if is_authorized():
        if re.search(r'\b(pause|pause music|pause spotify|stop music)\b', msg):
            r = await pause_playback()
            return FastResult("Paused.", [_act("pause_playback", {}, r)])

        if re.search(r'\b(resume|resume music|unpause|continue playing)\b', msg) and not re.match(r'play\s+\S', msg):
            r = await resume_playback()
            return FastResult("Resumed.", [_act("resume_playback", {}, r)])

        if re.search(r'\b(next|next song|next track|skip|skip song)\b', msg):
            r = await next_track()
            return FastResult("Skipped to next track.", [_act("next_track", {}, r)])

        if re.search(r'\b(previous|previous song|previous track|go back|last song)\b', msg):
            r = await previous_track()
            return FastResult("Going back to previous track.", [_act("previous_track", {}, r)])

        m = re.match(r'^play\s+(.+)$', msg, re.IGNORECASE)
        if m and not _NON_MUSIC_PLAY.search(msg):
            raw = m.group(1).strip()
            raw = re.sub(r'^(me some\s+|me an?\s+|me\s+|some\s+|a\s+|an\s+)', '', raw, flags=re.IGNORECASE).strip()
            query = _fix_stt(raw)
            print(f"  ⚡ [FastPath] spotify_play: '{query}'")
            r = await play_spotify_api(query)
            if r.get("status") == "playing":
                return FastResult(
                    f"Playing \"{query}\" on Spotify.",
                    [_act("spotify_play", {"query": query}, r)],
                )
            # API failed — fall through to LLM

    return None  # No pattern matched — caller should use the LLM


# ── Utility ───────────────────────────────────────────────────────────────────

def _act(tool: str, inp: dict, result: dict) -> dict:
    return {"tool": tool, "input": inp, "result": result}
