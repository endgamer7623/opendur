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
)


@dataclass
class FastResult:
    reply: str
    actions: list[dict] = field(default_factory=list)


def try_fast_path(message: str) -> Optional[FastResult]:
    """Return a FastResult if the message matches a simple pattern, else None."""
    msg = message.lower().strip()

    # ── Volume ────────────────────────────────────────────────────────────────

    # "what's the volume" / "current volume"
    if re.search(r'\b(what(?:\'s| is) (?:the )?|current |check )?volume\??$', msg):
        r = get_volume()
        if "error" not in r:
            state = " (muted)" if r.get("muted") else ""
            return FastResult(f"Volume is at {r['volume']}%{state}.", [_act("get_volume", {}, r)])

    # "set volume to 75" / "volume 50%" / "volume to 30"
    m = re.match(r'(?:set |adjust )?volume (?:to |at )?(\d{1,3})\s*%?$', msg)
    if m:
        level = int(m.group(1))
        r = set_volume(level)
        reply = f"Volume set to {level}%." if r.get("set") else f"Couldn't set volume: {r.get('error')}"
        return FastResult(reply, [_act("set_volume", {"level": level}, r)])

    # "volume up" / "turn up the volume" / "increase volume"
    if re.search(r'\b(volume up|turn up|increase volume|louder)\b', msg):
        cur = get_volume().get("volume", 50)
        new = min(100, cur + 10)
        r = set_volume(new)
        return FastResult(f"Volume up to {new}%.", [_act("set_volume", {"level": new}, r)])

    # "volume down" / "turn down volume" / "quieter"
    if re.search(r'\b(volume down|turn down|decrease volume|quieter|lower volume)\b', msg):
        cur = get_volume().get("volume", 50)
        new = max(0, cur - 10)
        r = set_volume(new)
        return FastResult(f"Volume down to {new}%.", [_act("set_volume", {"level": new}, r)])

    # "mute" / "mute the audio"
    if re.match(r'^mute\b', msg) or re.search(r'\bmute (?:the )?(?:audio|sound|music|volume|pc|computer)\b', msg):
        r = set_mute(True)
        return FastResult("Muted.", [_act("set_mute", {"muted": True}, r)])

    # "unmute" / "unmute audio"
    if re.match(r'^unmute\b', msg) or re.search(r'\bunmute\b', msg):
        r = set_mute(False)
        return FastResult("Unmuted.", [_act("set_mute", {"muted": False}, r)])

    # ── Brightness ────────────────────────────────────────────────────────────

    # "what's the brightness" / "current brightness"
    if re.search(r'\b(what(?:\'s| is) (?:the )?|current |check )?brightness\??$', msg):
        r = get_brightness()
        if "error" not in r:
            return FastResult(f"Brightness is at {r['brightness']}%.", [_act("get_brightness", {}, r)])

    # "set brightness to 60" / "brightness 80%"
    m = re.match(r'(?:set |adjust )?brightness (?:to |at )?(\d{1,3})\s*%?$', msg)
    if m:
        level = int(m.group(1))
        r = set_brightness(level)
        reply = f"Brightness set to {level}%." if r.get("set") else f"Couldn't set brightness: {r.get('error')}"
        return FastResult(reply, [_act("set_brightness", {"level": level}, r)])

    # "brightness up" / "increase brightness"
    if re.search(r'\b(brightness up|increase brightness|brighter)\b', msg):
        cur = get_brightness().get("brightness", 50)
        new = min(100, cur + 10)
        r = set_brightness(new)
        return FastResult(f"Brightness up to {new}%.", [_act("set_brightness", {"level": new}, r)])

    # "brightness down" / "decrease brightness" / "dimmer"
    if re.search(r'\b(brightness down|decrease brightness|dimmer|dim (?:the )?screen)\b', msg):
        cur = get_brightness().get("brightness", 50)
        new = max(0, cur - 10)
        r = set_brightness(new)
        return FastResult(f"Brightness down to {new}%.", [_act("set_brightness", {"level": new}, r)])

    # ── Kill process ──────────────────────────────────────────────────────────
    # Only fires on unambiguous kill intent (kill/terminate/end task)
    # "close X" is intentionally excluded — that might mean close the window

    m = re.match(r'(?:kill|terminate|end task|force quit|force close)\s+(?:process\s+|app\s+|program\s+)?(.+)', msg)
    if m:
        name = m.group(1).strip()
        r = kill_process(name)
        if r.get("killed"):
            procs = ", ".join(r.get("processes", [name]))
            return FastResult(f"Killed {procs}.", [_act("kill_process", {"name": name}, r)])
        # Fall through to LLM if not found — it can try alternatives

    # ── Show desktop / minimize all ───────────────────────────────────────────

    if re.search(r'\b(show desktop|minimize all|minimize everything|hide all windows)\b', msg):
        r = minimize_window("all")
        return FastResult("Showing desktop — all windows minimized.", [_act("minimize_window", {"title": "all"}, r)])

    # ── Open URL ─────────────────────────────────────────────────────────────
    # Only fast-path when the URL is clearly identifiable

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

    # "remind me to call John in 30 minutes"
    # "remind me in 2 hours to take medication"
    # "set a reminder to check email in 45 min"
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

    # "show reminders" / "list reminders" / "what reminders"
    if re.search(r'\b(show|list|what are|any)\b.{0,15}\breminders?\b', msg) or msg in ("reminders", "my reminders"):
        items = list_reminders()
        if not items:
            return FastResult("No reminders pending.", [])
        lines = [f"  • [{r['id']}] {r['text']} — {r['minutes_left']} min left" for r in items]
        return FastResult("Pending reminders:\n" + "\n".join(lines), [])

    # "cancel reminder abc12345"
    m = re.match(r'cancel (?:reminder\s+)?([a-f0-9]{6,8})$', msg)
    if m:
        r = cancel_reminder(m.group(1))
        if r.get("cancelled"):
            return FastResult(f"Cancelled reminder: \"{r['text']}\".", [_act("cancel_reminder", {"id": m.group(1)}, r)])

    return None  # No pattern matched — caller should use the LLM


# ── Utility ───────────────────────────────────────────────────────────────────

def _act(tool: str, inp: dict, result: dict) -> dict:
    return {"tool": tool, "input": inp, "result": result}
