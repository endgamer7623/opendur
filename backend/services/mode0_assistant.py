"""
Mode 0 AI assistant — computer control via Claude tool-use loop.
"""
from __future__ import annotations

import asyncio
import time
from typing import Any

import httpx

from core.config import get_settings
from services.computer_service import (
    launch_app, get_system_info, list_processes, capture_screen,
    kill_process,
    mouse_click, mouse_move, type_text, key_press, mouse_scroll,
    list_windows, focus_window, minimize_window, maximize_window,
    close_window, resize_window, move_window,
    get_volume, set_volume, set_mute,
    get_brightness, set_brightness,
    open_url, download_file,
    list_files, read_file, create_file, delete_path, move_path, copy_path,
    schedule_reminder, list_reminders, cancel_reminder,
    set_clock_timer, set_clock_alarm,
    start_clock_stopwatch, stop_clock_stopwatch, lap_clock_stopwatch,
    play_on_spotify, open_movie, vision_click,
)
from services.spotify_api_service import play_spotify_api

# ── IP-based device location (cached after first successful fetch) ─────────────

_location_cache: dict | None = None


async def _get_device_location() -> dict:
    global _location_cache
    if _location_cache is not None:
        return _location_cache
    try:
        # asyncio.wait_for is a hard backstop on top of httpx's own timeout —
        # on some networks DNS resolution can hang past the client timeout,
        # which would otherwise stall every Mode 0 request indefinitely since
        # this is awaited before anything else in call_mode0_llm().
        async def _fetch():
            async with httpx.AsyncClient(timeout=3.0) as client:
                return await client.get("http://ip-api.com/json/")

        r = await asyncio.wait_for(_fetch(), timeout=4.0)
        data = r.json()
        if data.get("status") == "success":
            _location_cache = {
                "city": data.get("city", ""),
                "country": data.get("country", ""),
                "timezone": data.get("timezone", ""),
            }
            return _location_cache
    except Exception:
        pass
    _location_cache = {}
    return {}


# ── Tool definitions ───────────────────────────────────────────────────────────

COMPUTER_TOOLS = [
    # ── Existing ──
    {
        "name": "launch_app",
        "description": "Launch a Windows application by name (chrome, settings, notepad, vs code, spotify, discord, etc.). Call once per app.",
        "input_schema": {"type": "object", "properties": {"app_name": {"type": "string"}}, "required": ["app_name"]},
    },
    {
        "name": "get_system_info",
        "description": "Get CPU %, RAM usage, disk usage, and uptime.",
        "input_schema": {"type": "object", "properties": {}},
    },
    {
        "name": "list_processes",
        "description": "List running processes sorted by CPU usage. Use for 'what is using the most CPU/RAM'.",
        "input_schema": {"type": "object", "properties": {"limit": {"type": "integer", "default": 20}}},
    },
    {
        "name": "capture_screen",
        "description": "Screenshot the monitor as a base64 PNG. Use when asked what is on screen.",
        "input_schema": {"type": "object", "properties": {"monitor": {"type": "integer", "default": 1}}},
    },
    # ── Process control ──
    {
        "name": "kill_process",
        "description": "Kill a process by name or PID. Use for 'kill chrome', 'end task spotify', etc.",
        "input_schema": {"type": "object", "properties": {"name_or_pid": {"type": "string", "description": "Process name (e.g. 'chrome') or numeric PID"}}, "required": ["name_or_pid"]},
    },
    # ── Mouse / keyboard ──
    {
        "name": "mouse_click",
        "description": "Click at screen coordinates. Use after capture_screen to interact with UI elements.",
        "input_schema": {"type": "object", "properties": {
            "x": {"type": "integer"}, "y": {"type": "integer"},
            "button": {"type": "string", "enum": ["left", "right", "middle"], "default": "left"},
            "clicks": {"type": "integer", "default": 1, "description": "1 = single, 2 = double"},
        }, "required": ["x", "y"]},
    },
    {
        "name": "mouse_move",
        "description": "Move the mouse to coordinates without clicking.",
        "input_schema": {"type": "object", "properties": {"x": {"type": "integer"}, "y": {"type": "integer"}}, "required": ["x", "y"]},
    },
    {
        "name": "type_text",
        "description": "Type text at the current keyboard focus. Focus the target window first.",
        "input_schema": {"type": "object", "properties": {"text": {"type": "string"}}, "required": ["text"]},
    },
    {
        "name": "key_press",
        "description": "Press a key combination, e.g. ['ctrl','c'], ['alt','f4'], ['win','d'].",
        "input_schema": {"type": "object", "properties": {"keys": {"type": "array", "items": {"type": "string"}, "description": "List of keys to press simultaneously"}}, "required": ["keys"]},
    },
    {
        "name": "mouse_scroll",
        "description": "Scroll up or down at current mouse position.",
        "input_schema": {"type": "object", "properties": {
            "direction": {"type": "string", "enum": ["up", "down"]},
            "amount": {"type": "integer", "default": 3},
        }, "required": ["direction"]},
    },
    # ── Window management ──
    {
        "name": "list_windows",
        "description": "List all open windows with their titles and positions.",
        "input_schema": {"type": "object", "properties": {}},
    },
    {
        "name": "focus_window",
        "description": "Bring a window to the foreground by title substring.",
        "input_schema": {"type": "object", "properties": {"title": {"type": "string"}}, "required": ["title"]},
    },
    {
        "name": "minimize_window",
        "description": "Minimize a window by title, or pass 'all' to show the desktop.",
        "input_schema": {"type": "object", "properties": {"title": {"type": "string"}}, "required": ["title"]},
    },
    {
        "name": "maximize_window",
        "description": "Maximize a window by title substring.",
        "input_schema": {"type": "object", "properties": {"title": {"type": "string"}}, "required": ["title"]},
    },
    {
        "name": "close_window",
        "description": "Close a window by title substring.",
        "input_schema": {"type": "object", "properties": {"title": {"type": "string"}}, "required": ["title"]},
    },
    {
        "name": "resize_window",
        "description": "Resize a window to specific dimensions.",
        "input_schema": {"type": "object", "properties": {
            "title": {"type": "string"}, "width": {"type": "integer"}, "height": {"type": "integer"},
        }, "required": ["title", "width", "height"]},
    },
    {
        "name": "move_window",
        "description": "Move a window to screen coordinates.",
        "input_schema": {"type": "object", "properties": {
            "title": {"type": "string"}, "x": {"type": "integer"}, "y": {"type": "integer"},
        }, "required": ["title", "x", "y"]},
    },
    # ── Audio ──
    {
        "name": "get_volume",
        "description": "Get the current system volume level and mute state.",
        "input_schema": {"type": "object", "properties": {}},
    },
    {
        "name": "set_volume",
        "description": "Set the system volume to a percentage (0-100).",
        "input_schema": {"type": "object", "properties": {"level": {"type": "integer", "description": "0-100"}}, "required": ["level"]},
    },
    {
        "name": "set_mute",
        "description": "Mute or unmute system audio.",
        "input_schema": {"type": "object", "properties": {"muted": {"type": "boolean"}}, "required": ["muted"]},
    },
    # ── Brightness ──
    {
        "name": "get_brightness",
        "description": "Get the current screen brightness level.",
        "input_schema": {"type": "object", "properties": {}},
    },
    {
        "name": "set_brightness",
        "description": "Set screen brightness (0-100).",
        "input_schema": {"type": "object", "properties": {"level": {"type": "integer", "description": "0-100"}}, "required": ["level"]},
    },
    # ── Browser / downloads ──
    {
        "name": "open_url",
        "description": "Open a URL in a browser. Browser: 'chrome', 'edge', 'firefox', or 'default'.",
        "input_schema": {"type": "object", "properties": {
            "url": {"type": "string"}, "browser": {"type": "string", "default": "default"},
        }, "required": ["url"]},
    },
    {
        "name": "download_file",
        "description": "Download a file from a URL to a local path.",
        "input_schema": {"type": "object", "properties": {
            "url": {"type": "string"}, "save_path": {"type": "string", "description": "Local path to save to, e.g. C:/Users/Admin/Downloads/file.pdf"},
        }, "required": ["url", "save_path"]},
    },
    # ── File operations ──
    {
        "name": "list_files",
        "description": "List files and folders in a directory.",
        "input_schema": {"type": "object", "properties": {"path": {"type": "string", "default": "."}}, "required": []},
    },
    {
        "name": "read_file",
        "description": "Read the text contents of a file (first 8000 chars).",
        "input_schema": {"type": "object", "properties": {"path": {"type": "string"}}, "required": ["path"]},
    },
    {
        "name": "create_file",
        "description": "Create a file at a path with optional text content.",
        "input_schema": {"type": "object", "properties": {
            "path": {"type": "string"}, "content": {"type": "string", "default": ""},
        }, "required": ["path"]},
    },
    {
        "name": "delete_path",
        "description": "Delete a file or directory (protected system paths are blocked).",
        "input_schema": {"type": "object", "properties": {"path": {"type": "string"}}, "required": ["path"]},
    },
    {
        "name": "move_path",
        "description": "Move or rename a file or directory.",
        "input_schema": {"type": "object", "properties": {
            "src": {"type": "string"}, "dst": {"type": "string"},
        }, "required": ["src", "dst"]},
    },
    {
        "name": "copy_path",
        "description": "Copy a file or directory to a new location.",
        "input_schema": {"type": "object", "properties": {
            "src": {"type": "string"}, "dst": {"type": "string"},
        }, "required": ["src", "dst"]},
    },
    # ── Reminders ──
    {
        "name": "schedule_reminder",
        "description": "Set a reminder that fires a Windows notification after a delay.",
        "input_schema": {"type": "object", "properties": {
            "text": {"type": "string"}, "delay_minutes": {"type": "number", "description": "Minutes from now"},
        }, "required": ["text", "delay_minutes"]},
    },
    {
        "name": "list_reminders",
        "description": "List all pending reminders with their IDs and time remaining.",
        "input_schema": {"type": "object", "properties": {}},
    },
    {
        "name": "cancel_reminder",
        "description": "Cancel a pending reminder by its ID.",
        "input_schema": {"type": "object", "properties": {"reminder_id": {"type": "string"}}, "required": ["reminder_id"]},
    },
    # ── Windows Clock ──
    {
        "name": "set_clock_timer",
        "description": "Start a countdown timer using the Windows Clock app. Opens the Clock timer page and fires a notification when done.",
        "input_schema": {"type": "object", "properties": {
            "minutes": {"type": "integer", "description": "Minutes component (default 0)"},
            "seconds": {"type": "integer", "description": "Seconds component (default 0)"},
            "label":   {"type": "string",  "description": "Timer label shown in the notification (default 'Timer')"},
        }, "required": []},
    },
    {
        "name": "set_clock_alarm",
        "description": "Set a one-time alarm using Windows Task Scheduler. Fires a toast notification at the given time and opens the Clock alarm view.",
        "input_schema": {"type": "object", "properties": {
            "hour":   {"type": "integer", "description": "Hour (1–12 or 0–23)"},
            "minute": {"type": "integer", "description": "Minute (0–59, default 0)"},
            "am_pm":  {"type": "string",  "description": "'AM' or 'PM' — omit if using 24-hour format"},
            "label":  {"type": "string",  "description": "Alarm label"},
        }, "required": ["hour"]},
    },
    {
        "name": "start_clock_stopwatch",
        "description": "Open the Windows Clock stopwatch and start it.",
        "input_schema": {"type": "object", "properties": {}},
    },
    {
        "name": "stop_clock_stopwatch",
        "description": "Pause or stop the Windows Clock stopwatch.",
        "input_schema": {"type": "object", "properties": {}},
    },
    {
        "name": "lap_clock_stopwatch",
        "description": "Record a lap on the Windows Clock stopwatch.",
        "input_schema": {"type": "object", "properties": {}},
    },
    # ── Vision click ──
    {
        "name": "vision_click",
        "description": (
            "Click a UI element by visual description — more accurate than raw coordinates. "
            "Captures the screen, uses a vision model to locate the element, then clicks it. "
            "Use for buttons, song tiles, album art, and small targets. "
            "Examples: 'the large round green Play button in the top-right of the top result card', "
            "'the album art to the left of the first song row in the Songs section'."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "description": {"type": "string", "description": "Natural-language description of what to click"},
            },
            "required": ["description"],
        },
    },
    # ── Music ──
    {
        "name": "spotify_play",
        "description": (
            "Play a song, artist, album, or playlist via the Spotify Web API — instant and reliable. "
            "ALWAYS try this FIRST. Pass the query EXACTLY as the user said (after STT correction) — "
            "do NOT add 'by [Artist]' unless the user explicitly named the artist. "
            "If it returns an error, fall back to play_on_spotify."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "query": {"type": "string", "description": "Song title, artist, album, or playlist"},
            },
            "required": ["query"],
        },
    },
    {
        "name": "play_on_spotify",
        "description": (
            "FALLBACK: Open Spotify with search results (GUI). "
            "Use only if spotify_play fails. After calling, use vision_click with "
            "'the large round green Play button in the top-right of the top result card'. "
            "If that result is a Playlist/Album, click the first individual Song row instead."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "query": {"type": "string", "description": "Song title, artist name, album, or playlist"},
            },
            "required": ["query"],
        },
    },
    # ── Movies / TV ──
    {
        "name": "open_movie",
        "description": (
            "Open a movie or TV show. Always tries Netflix first. "
            "After calling this tool, use capture_screen to check whether the title "
            "appears in the Netflix results. If it is NOT on Netflix, tell the user "
            "and then use open_url to go to https://movie-box.co/ in Chrome and search "
            "for the title there."
        ),
        "input_schema": {
            "type": "object",
            "properties": {
                "title": {
                    "type": "string",
                    "description": "Movie or TV show title",
                },
            },
            "required": ["title"],
        },
    },
    {"type": "web_search_20250305", "name": "web_search", "max_uses": 5},
]

# ── System prompt ──────────────────────────────────────────────────────────────

_MODE0_SYSTEM = """You are DUR — a computer control assistant running on this Windows machine.
You are talking to Calvin Mulwana. Address him as "Mr Mulwana", "Sir", or "Calvin" — never as "user".
You have full control of this computer: applications, mouse, keyboard, screen, audio, files, and the web.
{location_line}
{recent_section}

RULES:
- Execute commands immediately without asking for confirmation unless critically ambiguous.
- Respond briefly: state what you did, then the result — under 80 words.
- If the message is fewer than 2 meaningful words or appears to be noise/mumbling, respond ONLY with: "I didn't catch that — could you say that again?" and call ZERO tools.
- NEVER state or imply a task is complete unless you called a tool for it AND the tool result confirms success. If no available tool can perform the task, say so plainly. Do not narrate actions you did not take.
- If a command fails, say so clearly and suggest an alternative.
- If a tool result shows "launched": "unverified" (e.g. netflix:// URI launch), do NOT say the task is done. Say: "I sent the open request — is it loading?" and offer to check with capture_screen.

STT CORRECTION — CRITICAL:
The input comes from speech-to-text and may contain homophone errors. Silently resolve them:
  "Central Sea" → Central Cee  |  "The Weakened" / "The Weekend" → The Weeknd
  "lill baby" → Lil Baby  |  "Travis Cock" → Travis Scott  |  "Kendrick Lama" → Kendrick Lamar
Never tell the user you corrected — just use the correct name.

MUSIC:
- ALWAYS call spotify_play FIRST for any music request.
- QUERY RULE: pass the song/artist name EXACTLY as the user said (after STT correction).
  Do NOT add "by [Artist]" unless the user explicitly named the artist.
  Example: "Play Day in the Life" → query="Day in the Life" (NOT "Day in the Life by The Beatles").
- If spotify_play returns an error, fall back to play_on_spotify.
- For play_on_spotify: use vision_click with "the large round green Play button in the top-right of the top result card".
  If the top result is a Playlist or Album, use vision_click on "the album art to the left of the first song row in the Songs section".
- Never ask which app to use. Spotify is always the default.

MOVIES & TV SHOWS:
- For ANY movie or TV show request, ALWAYS use open_movie first (tries Netflix).
- After open_movie, use capture_screen to verify if the title is in the Netflix results.
- If NOT on Netflix: tell the user it is not available on Netflix, then use open_url to open https://movie-box.co/ in Chrome, wait briefly, then use capture_screen + mouse_click + type_text to search for the title.
- Never open Exness on Movie Box or any other workaround.

PARALLEL / MULTIPLE COMMANDS:
- For multiple INDEPENDENT tasks (e.g. "play X and open Settings"), call ALL tools in a SINGLE response to run them concurrently.
- BROWSER + URL EXCEPTION — task B depends on task A completing:
  1. Call launch_app alone (no other tools in the same batch).
  2. Next iteration: call capture_screen to confirm the browser is visible on screen.
  3. Only then call open_url.
  Never call launch_app and open_url in the same parallel batch — the URL will open before the browser is ready.

SCREEN NAVIGATION:
- After opening any app or URL, use capture_screen to see the result.
- Use mouse_click, type_text, and key_press to navigate the UI and complete the task.
- Iterate: capture → act → capture → act until the task is done.

BLOCKED:
- NEVER interact with, launch, search for, or assist with anything related to Exness, Exness Trader, or any Exness product.
- Do NOT produce JSON action blocks — use natural language only.
"""


def _format_recent_section(recent_commands: list[dict]) -> str:
    if not recent_commands:
        return ""
    lines = ["CONVERSATION CONTEXT — reference only, never repeat unless explicitly re-requested:"]
    for cmd in recent_commands[:10]:
        command = cmd.get("command", "?")
        actions = cmd.get("actions", [])
        action_summary = ", ".join(
            a.get("tool", a.get("type", "?")) for a in actions[:3]
        ) if actions else "no actions"
        lines.append(f"  • {command[:60]} → [{action_summary}]")
    return "\n".join(lines)


def _dispatch_tool(tool_name: str, tool_input: dict) -> Any:
    """Route a tool call to the appropriate computer_service function."""
    print(f"  🤖 [Mode0AI] Dispatching tool: {tool_name}")
    i = tool_input  # shorthand
    match tool_name:
        # Existing
        case "launch_app":         return launch_app(i.get("app_name", ""))
        case "get_system_info":    return get_system_info()
        case "list_processes":     return list_processes(limit=int(i.get("limit", 20)))
        case "capture_screen":     return capture_screen(monitor=int(i.get("monitor", 1)))
        # Process control
        case "kill_process":       return kill_process(i.get("name_or_pid", ""))
        # Mouse / keyboard
        case "mouse_click":        return mouse_click(int(i["x"]), int(i["y"]), i.get("button", "left"), int(i.get("clicks", 1)))
        case "mouse_move":         return mouse_move(int(i["x"]), int(i["y"]))
        case "type_text":          return type_text(i.get("text", ""))
        case "key_press":          return key_press(i.get("keys", []))
        case "mouse_scroll":       return mouse_scroll(i.get("direction", "down"), int(i.get("amount", 3)))
        # Window management
        case "list_windows":       return list_windows()
        case "focus_window":       return focus_window(i.get("title", ""))
        case "minimize_window":    return minimize_window(i.get("title", ""))
        case "maximize_window":    return maximize_window(i.get("title", ""))
        case "close_window":       return close_window(i.get("title", ""))
        case "resize_window":      return resize_window(i.get("title", ""), int(i.get("width", 800)), int(i.get("height", 600)))
        case "move_window":        return move_window(i.get("title", ""), int(i.get("x", 0)), int(i.get("y", 0)))
        # Audio
        case "get_volume":         return get_volume()
        case "set_volume":         return set_volume(int(i.get("level", 50)))
        case "set_mute":           return set_mute(bool(i.get("muted", True)))
        # Brightness
        case "get_brightness":     return get_brightness()
        case "set_brightness":     return set_brightness(int(i.get("level", 50)))
        # Browser / downloads
        case "open_url":           return open_url(i.get("url", ""), i.get("browser", "default"))
        case "download_file":      return download_file(i.get("url", ""), i.get("save_path", ""))
        # File operations
        case "list_files":         return list_files(i.get("path", "."))
        case "read_file":          return read_file(i.get("path", ""))
        case "create_file":        return create_file(i.get("path", ""), i.get("content", ""))
        case "delete_path":        return delete_path(i.get("path", ""))
        case "move_path":          return move_path(i.get("src", ""), i.get("dst", ""))
        case "copy_path":          return copy_path(i.get("src", ""), i.get("dst", ""))
        # Reminders
        case "schedule_reminder":  return schedule_reminder(i.get("text", ""), float(i.get("delay_minutes", 5)))
        case "list_reminders":     return list_reminders()
        case "cancel_reminder":    return cancel_reminder(i.get("reminder_id", ""))
        # Clock
        case "set_clock_timer":        return set_clock_timer(int(i.get("minutes", 0)), int(i.get("seconds", 0)), i.get("label", "Timer"))
        case "set_clock_alarm":        return set_clock_alarm(int(i["hour"]), int(i.get("minute", 0)), i.get("label", "Alarm"), i.get("am_pm", ""))
        case "start_clock_stopwatch":  return start_clock_stopwatch()
        case "stop_clock_stopwatch":   return stop_clock_stopwatch()
        case "lap_clock_stopwatch":    return lap_clock_stopwatch()
        # Vision
        case "vision_click":       return vision_click(i.get("description", ""))
        # Music & media
        case "spotify_play":
            try:
                return asyncio.run(play_spotify_api(i.get("query", "")))
            except Exception as e:
                return {"error": str(e)}
        case "play_on_spotify":    return play_on_spotify(i.get("query", ""))
        case "open_movie":         return open_movie(i.get("title", ""))
        case _:                    return {"error": f"Unknown tool: {tool_name}"}


def _build_tool_result_content(tool_name: str, result: Any) -> list[dict]:
    """Build the Anthropic tool_result content blocks.

    Screenshot results are returned as image blocks so Claude can visually inspect the screen.
    All other results are JSON text.
    """
    import json

    if tool_name == "capture_screen" and isinstance(result, str) and len(result) > 100:
        return [
            {
                "type": "image",
                "source": {
                    "type": "base64",
                    "media_type": "image/png",
                    "data": result,
                },
            }
        ]
    else:
        return [{"type": "text", "text": json.dumps(result, ensure_ascii=False)}]


async def _claude_loop(
    system_prompt: str,
    messages: list[dict],
) -> tuple[str, list[dict]]:
    """Full Claude tool-use loop (max 12 iterations, 30 s per API call)."""
    import anthropic
    settings = get_settings()
    client = anthropic.AsyncAnthropic(api_key=settings.anthropic_api_key)
    current_messages = list(messages)
    executed_actions: list[dict] = []
    response = None

    for iteration in range(12):
        print(f"  🟣 [Claude] Iteration {iteration + 1}/12")
        t0 = time.perf_counter()

        response = await asyncio.wait_for(
            client.messages.create(
                model="claude-sonnet-4-6",
                max_tokens=1500,
                system=system_prompt,
                messages=current_messages,
                tools=COMPUTER_TOOLS,
            ),
            timeout=30.0,
        )
        elapsed = time.perf_counter() - t0
        tool_names = [b.name for b in response.content if hasattr(b, "type") and b.type == "tool_use"]
        print(f"  🟣 [Claude] iter={iteration+1} stop={response.stop_reason} tools={tool_names} | {elapsed:.2f}s")

        if response.stop_reason == "end_turn":
            reply = " ".join(b.text for b in response.content if getattr(b, "text", None)).strip()
            print(f"  ✅ [Claude] Done — {len(reply)} chars, {len(executed_actions)} tool(s)")
            return reply, executed_actions

        if response.stop_reason == "tool_use":
            current_messages.append({"role": "assistant", "content": response.content})
            tool_blocks = [b for b in response.content if hasattr(b, "type") and b.type == "tool_use"]
            names = [b.name for b in tool_blocks]
            inputs = [b.input or {} for b in tool_blocks]
            print(f"  🔧 [Claude] Parallel tool calls: {names}")

            # Each dispatch is bounded — unlike the Claude API call above,
            # run_in_executor() has no timeout of its own, so a single tool
            # that blocks forever (e.g. a screen-capture call hanging on a
            # display/driver quirk) would otherwise hang the whole request
            # with no way out. A stuck call still leaks its thread in the
            # background, but the request itself always gets a response.
            loop = asyncio.get_running_loop()
            results = await asyncio.gather(
                *[
                    asyncio.wait_for(loop.run_in_executor(None, _dispatch_tool, n, inp), timeout=20.0)
                    for n, inp in zip(names, inputs)
                ],
                return_exceptions=True,
            )

            tool_results = []
            for block, result in zip(tool_blocks, results):
                if isinstance(result, Exception):
                    result = {"error": str(result)}
                executed_actions.append({
                    "tool": block.name,
                    "input": block.input or {},
                    "result": result if not isinstance(result, str) else {"data": result[:200]},
                })
                tool_results.append({
                    "type": "tool_result",
                    "tool_use_id": block.id,
                    "content": _build_tool_result_content(block.name, result),
                })
            current_messages.append({"role": "user", "content": tool_results})
        else:
            break

    if response:
        parts = [b.text for b in response.content if getattr(b, "text", None)]
        return " ".join(parts).strip(), executed_actions
    return "I completed the task.", executed_actions


async def call_mode0_llm(
    messages: list[dict],
    recent_commands: list[dict] | None = None,
) -> tuple[str, list[dict]]:
    """Run the Mode 0 tool-use loop.

    Claude and Groq/Ollama start simultaneously. Whoever completes their full
    tool-use loop first wins; the other is cancelled.
    """
    settings = get_settings()
    recent_commands = recent_commands or []

    recent_section = _format_recent_section(recent_commands)
    location = await _get_device_location()
    location_line = (
        f"\nDEVICE LOCATION: {location['city']}, {location['country']} "
        f"(timezone: {location['timezone']})"
        if location.get("city") else ""
    )
    system_prompt = _MODE0_SYSTEM.format(
        recent_section=recent_section,
        location_line=location_line,
    ).strip()

    _OLLAMA_CORE_TOOLS = {
        "launch_app", "capture_screen", "get_system_info",
        "mouse_click", "mouse_move", "type_text", "key_press", "mouse_scroll",
        "open_url", "play_on_spotify", "spotify_play", "vision_click", "open_movie",
        "set_volume", "set_mute", "set_brightness",
        "focus_window", "close_window",
    }
    ollama_tools = [t for t in COMPUTER_TOOLS if t.get("name") in _OLLAMA_CORE_TOOLS]

    from services.ollama_service import _is_available, call_ollama_mode0
    has_claude = bool(settings.anthropic_api_key)
    has_ollama = _is_available()

    print(f"  🤖 [Mode0AI] Starting | claude={'yes' if has_claude else 'no'} ollama={'yes' if has_ollama else 'no'} | {len(messages)} msg(s)")

    if not has_claude and not has_ollama:
        from services.dur_assistant import call_llm
        reply, _ = await call_llm(system_prompt, messages)
        return reply, []

    tasks: list[asyncio.Task] = []
    claude_task: asyncio.Task | None = None
    ollama_task: asyncio.Task | None = None

    if has_claude:
        claude_task = asyncio.create_task(_claude_loop(system_prompt, messages))
        tasks.append(claude_task)

    if has_ollama:
        ollama_task = asyncio.create_task(
            asyncio.wait_for(
                call_ollama_mode0(system_prompt, messages, ollama_tools, _dispatch_tool),
                timeout=30.0,
            )
        )
        tasks.append(ollama_task)

    pending: set[asyncio.Task] = set(tasks)
    while pending:
        done, pending = await asyncio.wait(pending, return_when=asyncio.FIRST_COMPLETED)
        for t in done:
            provider = "claude" if t is claude_task else "ollama"
            try:
                reply, actions = t.result()
                for rem in pending:
                    rem.cancel()
                    try:
                        await rem
                    except (asyncio.CancelledError, Exception):
                        pass
                print(f"  ✅ [Mode0AI] Winner: {provider} — {len(reply)} chars, {len(actions)} tool(s)")
                if provider == "claude":
                    from services.api_credit_tracker import mark_success
                    mark_success("claude")
                return reply, actions
            except Exception as e:
                print(f"  ❌ [Mode0AI] {provider} failed: {e}")
                if provider == "claude":
                    from services.api_credit_tracker import mark_no_credits, _is_credit_error
                    if _is_credit_error("claude", e):
                        mark_no_credits("claude")

    # Last resort: plain text
    from services.dur_assistant import call_llm
    try:
        reply, _ = await call_llm(system_prompt, messages)
        return reply, []
    except Exception as e:
        print(f"  ❌ [Mode0AI] All LLMs failed: {e}")
        return "I'm having trouble connecting right now. Please try again.", []
