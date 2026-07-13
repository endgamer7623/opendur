"""
Computer control service — pure functions, no HTTP, no Firestore.
Provides app launching, system info, process listing, screen capture,
process control, mouse/keyboard, window management, audio, brightness,
file operations, URL opening, and scheduled reminders.
"""
from __future__ import annotations

import base64
import difflib
import io
import os
import pathlib
import shutil
import subprocess
import threading
import time
import uuid
from datetime import datetime
from typing import Any

# ── App whitelist ──────────────────────────────────────────────────────────────
# Maps user-facing names → Windows executable or URI scheme.
# Only values in this map can be launched — raw user strings never touch Popen.
APP_MAP: dict[str, str] = {
    "chrome":               "chrome.exe",
    "google chrome":        "chrome.exe",
    "edge":                 "msedge.exe",
    "microsoft edge":       "msedge.exe",
    "firefox":              "firefox.exe",
    "firefox browser":      "firefox.exe",
    "settings":             "ms-settings:",
    "windows settings":     "ms-settings:",
    "notepad":              "notepad.exe",
    "explorer":             "explorer.exe",
    "file explorer":        "explorer.exe",
    "files":                "explorer.exe",
    "calculator":           "calc.exe",
    "calc":                 "calc.exe",
    "task manager":         "taskmgr.exe",
    "taskmgr":              "taskmgr.exe",
    "vs code":              "code",
    "vscode":               "code",
    "visual studio code":   "code",
    "paint":                "mspaint.exe",
    "mspaint":              "mspaint.exe",
    "command prompt":       "cmd.exe",
    "cmd":                  "cmd.exe",
    "powershell":           "powershell.exe",
    "terminal":             "wt.exe",
    "windows terminal":     "wt.exe",
    "word":                 "winword.exe",
    "excel":                "excel.exe",
    "powerpoint":           "powerpnt.exe",
    "outlook":              "outlook.exe",
    "teams":                "ms-teams:",
    "microsoft teams":      "ms-teams:",
    "spotify":              "spotify.exe",
    "discord":              "discord.exe",
    "slack":                "slack.exe",
    "zoom":                 "zoom.exe",
    "snipping tool":        "snippingtool.exe",
    "screen snip":          "ms-screenclip:",
    "control panel":        "control.exe",
    "device manager":       "devmgmt.msc",
    "regedit":              "regedit.exe",
    "paint 3d":             "ms-paint:",
    "photos":               "ms-photos:",
    "camera":               "microsoft.windows.camera:",
    "mail":                 "ms-mail:",
    "calendar":             "ms-calendar:",
    "maps":                 "bingmaps:",
    "store":                "ms-windows-store:",
    "microsoft store":      "ms-windows-store:",
    "netflix":              "netflix:",
    "clock":                "ms-clock:",
    "alarm":                "ms-clock:",
    "weather":              "bingweather:",
    "sticky notes":         "ms-stickynotes:",
    "one drive":            "odopen:",
    "onedrive":             "odopen:",
}

_URI_PREFIXES = ("ms-", "bing", "netflix:", "odopen:", "microsoft.")

# Applications that must never be launched or interacted with.
_BLOCKED_APPS = {"exness", "exness trader", "exness terminal", "exness mt4", "exness mt5"}


def _is_uri(value: str) -> bool:
    return any(value.startswith(p) for p in _URI_PREFIXES) or value.endswith(":")


def launch_app(name: str) -> dict[str, Any]:
    """Launch a Windows application by name.

    Only whitelisted names in APP_MAP are resolved; arbitrary strings are rejected.
    Returns: {"launched": bool, "app": str, "method": str, "error": str|None}
    """
    print(f"  🖥️  [ComputerService] launch_app: '{name}'")
    key = name.strip().lower()

    # Hard block — never launch Exness regardless of how it is phrased.
    if any(blocked in key for blocked in _BLOCKED_APPS):
        print(f"  🚫 [ComputerService] Blocked app requested: '{name}'")
        return {"launched": False, "app": name, "method": "none",
                "error": "That application is restricted and cannot be opened."}

    # Exact match
    target = APP_MAP.get(key)

    # Fuzzy match (≥ 80% similarity) if no exact hit
    if target is None:
        candidates = difflib.get_close_matches(key, APP_MAP.keys(), n=1, cutoff=0.80)
        if candidates:
            target = APP_MAP[candidates[0]]
            print(f"  🖥️  [ComputerService] fuzzy-matched '{key}' → '{candidates[0]}' → '{target}'")

    if target is None:
        print(f"  🖥️  [ComputerService] '{name}' not in whitelist — rejected")
        return {"launched": False, "app": name, "method": "none",
                "error": f"'{name}' is not in the allowed app list."}

    try:
        if _is_uri(target):
            # URI handlers (ms-settings:, netflix:, etc.) delegate to the shell.
            # There is no reliable way to verify the handler actually opened something,
            # so return "unverified" — the LLM is instructed to say "is it loading?"
            # rather than asserting success.
            os.startfile(target)
            print(f"  🖥️  [ComputerService] launched '{target}' via startfile (unverified)")
            return {"launched": "unverified", "app": target, "method": "startfile",
                    "note": "URI handler invoked — cannot verify if app opened"}
        else:
            proc = subprocess.Popen(
                target,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                shell=True,
            )
            # Wait 250 ms then check process list. psutil name-matching is a heuristic:
            # Electron / store apps whose running exe differs from the launch target
            # fall through to "assume launched" (info-logged, not hard-failed).
            time.sleep(0.25)
            try:
                import psutil
                app_lower = os.path.basename(target).lower().replace(".exe", "")
                running = any(
                    app_lower in (p.info.get("name") or "").lower()
                    for p in psutil.process_iter(["name"])
                )
            except Exception:
                running = True  # psutil unavailable — assume launched

            if not running and proc.poll() is not None:
                err = f"Process exited immediately (code {proc.returncode})"
                print(f"  ⚠️  [ComputerService] launch_app: '{app_lower}' not found after 250ms — {err}")
                return {"launched": False, "app": target, "method": "popen", "error": err}
            if not running:
                print(f"  ℹ️  [ComputerService] launch_app: '{app_lower}' not in process list "
                      f"(may be store/Electron app) — assuming launched")
            print(f"  🖥️  [ComputerService] launched '{target}' via popen")
            return {"launched": True, "app": target, "method": "popen", "error": None}
    except FileNotFoundError:
        err = f"'{target}' not found on this system."
        print(f"  🖥️  [ComputerService] FileNotFoundError: {err}")
        return {"launched": False, "app": target, "method": "none", "error": err}
    except Exception as e:
        print(f"  🖥️  [ComputerService] launch error: {e}")
        return {"launched": False, "app": target, "method": "none", "error": str(e)}


def get_system_info() -> dict[str, Any]:
    """Return CPU, RAM, disk usage, and system uptime."""
    print("  🖥️  [ComputerService] get_system_info")
    try:
        import psutil

        cpu_pct = psutil.cpu_percent(interval=0.5)
        mem = psutil.virtual_memory()
        disk = psutil.disk_usage("/")
        boot_time = psutil.boot_time()
        uptime_seconds = int(time.time() - boot_time)

        return {
            "cpu_pct": round(cpu_pct, 1),
            "ram_total_gb": round(mem.total / 1e9, 2),
            "ram_used_gb": round(mem.used / 1e9, 2),
            "ram_available_gb": round(mem.available / 1e9, 2),
            "ram_pct": round(mem.percent, 1),
            "disk_total_gb": round(disk.total / 1e9, 2),
            "disk_used_gb": round(disk.used / 1e9, 2),
            "disk_pct": round(disk.percent, 1),
            "uptime_seconds": uptime_seconds,
            "uptime_hours": round(uptime_seconds / 3600, 1),
        }
    except ImportError:
        print("  ⚠️  [ComputerService] psutil not installed")
        return {"error": "psutil not available"}
    except Exception as e:
        print(f"  ❌ [ComputerService] get_system_info error: {e}")
        return {"error": str(e)}


def list_processes(limit: int = 20) -> list[dict[str, Any]]:
    """List running processes sorted by CPU usage (descending)."""
    print(f"  🖥️  [ComputerService] list_processes (top {limit})")
    try:
        import psutil

        procs: list[dict[str, Any]] = []
        for proc in psutil.process_iter(["name", "pid", "cpu_percent", "memory_info", "status"]):
            try:
                info = proc.info
                ram_mb = (info["memory_info"].rss / 1e6) if info.get("memory_info") else 0
                procs.append({
                    "name": info.get("name", "?"),
                    "pid": info.get("pid", 0),
                    "cpu_pct": round(info.get("cpu_percent", 0) or 0, 1),
                    "ram_mb": round(ram_mb, 1),
                    "status": info.get("status", "?"),
                })
            except (psutil.NoSuchProcess, psutil.AccessDenied):
                continue

        # Seed CPU % then re-measure (first call is always 0 on Windows)
        import time as _time
        _time.sleep(0.3)
        for proc_dict in procs:
            try:
                p = psutil.Process(proc_dict["pid"])
                proc_dict["cpu_pct"] = round(p.cpu_percent(interval=None) or 0, 1)
            except (psutil.NoSuchProcess, psutil.AccessDenied):
                pass

        procs.sort(key=lambda x: x["cpu_pct"], reverse=True)
        return procs[:limit]
    except ImportError:
        print("  ⚠️  [ComputerService] psutil not installed")
        return []
    except Exception as e:
        print(f"  ❌ [ComputerService] list_processes error: {e}")
        return []


def capture_screen(monitor: int = 1) -> str:
    """Capture a screenshot of the specified monitor.

    Returns a base64-encoded PNG string, or "" on failure.
    """
    print(f"  📸 [Screenshot] Capturing monitor {monitor}")
    try:
        import mss
        import mss.tools
        from PIL import Image as PILImage

        with mss.mss() as sct:
            monitors = sct.monitors  # index 0 = all, 1 = primary, 2+ = secondary
            idx = max(1, min(monitor, len(monitors) - 1))
            mon = monitors[idx]
            screenshot = sct.grab(mon)
            img = PILImage.frombytes("RGB", screenshot.size, screenshot.bgra, "raw", "BGRX")
            buf = io.BytesIO()
            img.save(buf, format="PNG", optimize=True)
            b64 = base64.b64encode(buf.getvalue()).decode("utf-8")
            print(f"  📸 [Screenshot] Captured {screenshot.size[0]}×{screenshot.size[1]} → {len(b64)//1024}KB base64")
            return b64
    except ImportError as e:
        print(f"  ⚠️  [Screenshot] Missing dependency: {e}")
        return ""
    except Exception as e:
        print(f"  ❌ [Screenshot] capture error: {e}")
        return ""


# ── Process control ────────────────────────────────────────────────────────────

def kill_process(name_or_pid: str) -> dict[str, Any]:
    """Kill process(es) matching a name substring or exact PID."""
    print(f"  🖥️  [ComputerService] kill_process: '{name_or_pid}'")
    try:
        import psutil
        killed: list[str] = []
        errors: list[str] = []

        # Try numeric PID first
        if str(name_or_pid).isdigit():
            try:
                p = psutil.Process(int(name_or_pid))
                pname = p.name()
                p.kill()
                killed.append(f"{pname} (PID {name_or_pid})")
            except Exception as e:
                errors.append(str(e))
        else:
            needle = name_or_pid.lower().replace(".exe", "")
            for proc in psutil.process_iter(["name", "pid"]):
                try:
                    if needle in proc.info["name"].lower().replace(".exe", ""):
                        proc.kill()
                        killed.append(f"{proc.info['name']} (PID {proc.info['pid']})")
                except (psutil.NoSuchProcess, psutil.AccessDenied):
                    pass

        if killed:
            return {"killed": True, "processes": killed}
        return {"killed": False, "error": f"No process matching '{name_or_pid}' found", "errors": errors}
    except ImportError:
        return {"error": "psutil not available"}
    except Exception as e:
        return {"error": str(e)}


# ── Mouse / keyboard ──────────────────────────────────────────────────────────

def _pyautogui():
    import pyautogui as _pag
    _pag.FAILSAFE = True
    return _pag

def mouse_click(x: int, y: int, button: str = "left", clicks: int = 1) -> dict[str, Any]:
    """Click at screen coordinates."""
    print(f"  🖱️  [ComputerService] mouse_click: ({x},{y}) {button}×{clicks}")
    try:
        _pyautogui().click(x, y, button=button, clicks=clicks, interval=0.1)
        return {"clicked": True, "x": x, "y": y, "button": button, "clicks": clicks}
    except Exception as e:
        return {"error": str(e)}

def mouse_move(x: int, y: int) -> dict[str, Any]:
    """Move mouse to coordinates."""
    print(f"  🖱️  [ComputerService] mouse_move: ({x},{y})")
    try:
        _pyautogui().moveTo(x, y, duration=0.3)
        return {"moved": True, "x": x, "y": y}
    except Exception as e:
        return {"error": str(e)}

def type_text(text: str) -> dict[str, Any]:
    """Type text at the current cursor position."""
    print(f"  ⌨️  [ComputerService] type_text: {text[:40]}")
    try:
        _pyautogui().write(text, interval=0.03)
        return {"typed": True, "length": len(text)}
    except Exception as e:
        return {"error": str(e)}

def key_press(keys: list[str]) -> dict[str, Any]:
    """Press a key combination, e.g. ['ctrl','c'] or ['win','d']."""
    print(f"  ⌨️  [ComputerService] key_press: {keys}")
    try:
        _pyautogui().hotkey(*keys)
        return {"pressed": True, "keys": keys}
    except Exception as e:
        return {"error": str(e)}

def mouse_scroll(direction: str, amount: int = 3) -> dict[str, Any]:
    """Scroll up or down at the current mouse position."""
    print(f"  🖱️  [ComputerService] scroll: {direction} {amount}")
    try:
        clicks = amount if direction == "up" else -amount
        _pyautogui().scroll(clicks)
        return {"scrolled": True, "direction": direction, "amount": amount}
    except Exception as e:
        return {"error": str(e)}


# ── Window management ─────────────────────────────────────────────────────────

def _find_windows(title: str):
    import pygetwindow as gw
    return [w for w in gw.getAllWindows() if title.lower() in w.title.lower() and w.title]

def list_windows() -> list[dict[str, Any]]:
    """List all open, titled windows."""
    print("  🪟  [ComputerService] list_windows")
    try:
        import pygetwindow as gw
        wins = [
            {"title": w.title, "x": w.left, "y": w.top, "width": w.width, "height": w.height}
            for w in gw.getAllWindows() if w.title.strip()
        ]
        return wins[:50]
    except Exception as e:
        return [{"error": str(e)}]

def focus_window(title: str) -> dict[str, Any]:
    """Bring a window to the foreground."""
    print(f"  🪟  [ComputerService] focus_window: '{title}'")
    try:
        wins = _find_windows(title)
        if not wins:
            return {"error": f"No window matching '{title}'"}
        wins[0].activate()
        return {"focused": True, "window": wins[0].title}
    except Exception as e:
        return {"error": str(e)}

def minimize_window(title: str) -> dict[str, Any]:
    """Minimize a window, or all windows if title is 'all'."""
    print(f"  🪟  [ComputerService] minimize_window: '{title}'")
    try:
        if title.lower() in ("all", "everything", "all windows"):
            key_press(["win", "d"])
            return {"minimized": "all"}
        wins = _find_windows(title)
        if not wins:
            return {"error": f"No window matching '{title}'"}
        wins[0].minimize()
        return {"minimized": True, "window": wins[0].title}
    except Exception as e:
        return {"error": str(e)}

def maximize_window(title: str) -> dict[str, Any]:
    print(f"  🪟  [ComputerService] maximize_window: '{title}'")
    try:
        wins = _find_windows(title)
        if not wins:
            return {"error": f"No window matching '{title}'"}
        wins[0].maximize()
        return {"maximized": True, "window": wins[0].title}
    except Exception as e:
        return {"error": str(e)}

def close_window(title: str) -> dict[str, Any]:
    print(f"  🪟  [ComputerService] close_window: '{title}'")
    try:
        wins = _find_windows(title)
        if not wins:
            return {"error": f"No window matching '{title}'"}
        wins[0].close()
        return {"closed": True, "window": title}
    except Exception as e:
        return {"error": str(e)}

def resize_window(title: str, width: int, height: int) -> dict[str, Any]:
    print(f"  🪟  [ComputerService] resize_window: '{title}' → {width}×{height}")
    try:
        wins = _find_windows(title)
        if not wins:
            return {"error": f"No window matching '{title}'"}
        wins[0].resizeTo(width, height)
        return {"resized": True, "window": wins[0].title, "width": width, "height": height}
    except Exception as e:
        return {"error": str(e)}

def move_window(title: str, x: int, y: int) -> dict[str, Any]:
    print(f"  🪟  [ComputerService] move_window: '{title}' → ({x},{y})")
    try:
        wins = _find_windows(title)
        if not wins:
            return {"error": f"No window matching '{title}'"}
        wins[0].moveTo(x, y)
        return {"moved": True, "window": wins[0].title, "x": x, "y": y}
    except Exception as e:
        return {"error": str(e)}


# ── Audio (Windows) ───────────────────────────────────────────────────────────

def _get_vol_interface():
    from ctypes import cast, POINTER
    from comtypes import CLSCTX_ALL
    from pycaw.pycaw import AudioUtilities, IAudioEndpointVolume
    devices = AudioUtilities.GetSpeakers()
    interface = devices.Activate(IAudioEndpointVolume._iid_, CLSCTX_ALL, None)
    return cast(interface, POINTER(IAudioEndpointVolume))

def get_volume() -> dict[str, Any]:
    print("  🔊  [ComputerService] get_volume")
    try:
        vol = _get_vol_interface()
        level = round(vol.GetMasterVolumeLevelScalar() * 100)
        muted = bool(vol.GetMute())
        return {"volume": level, "muted": muted}
    except Exception as e:
        return {"error": str(e)}

def set_volume(level: int) -> dict[str, Any]:
    level = max(0, min(100, level))
    print(f"  🔊  [ComputerService] set_volume: {level}%")
    try:
        vol = _get_vol_interface()
        vol.SetMasterVolumeLevelScalar(level / 100.0, None)
        return {"volume": level, "set": True}
    except Exception as e:
        return {"error": str(e)}

def set_mute(muted: bool) -> dict[str, Any]:
    print(f"  🔊  [ComputerService] set_mute: {muted}")
    try:
        vol = _get_vol_interface()
        vol.SetMute(int(muted), None)
        return {"muted": muted}
    except Exception as e:
        return {"error": str(e)}


# ── Brightness ────────────────────────────────────────────────────────────────

def get_brightness() -> dict[str, Any]:
    print("  💡  [ComputerService] get_brightness")
    try:
        import screen_brightness_control as sbc
        result = sbc.get_brightness()
        level = result[0] if isinstance(result, list) else result
        return {"brightness": level}
    except Exception as e:
        return {"error": str(e)}

def set_brightness(level: int) -> dict[str, Any]:
    level = max(0, min(100, level))
    print(f"  💡  [ComputerService] set_brightness: {level}%")
    try:
        import screen_brightness_control as sbc
        sbc.set_brightness(level)
        return {"brightness": level, "set": True}
    except Exception as e:
        return {"error": str(e)}


# ── Browser / URL ─────────────────────────────────────────────────────────────

_BROWSER_EXE = {
    "chrome": "chrome.exe",
    "google chrome": "chrome.exe",
    "edge": "msedge.exe",
    "microsoft edge": "msedge.exe",
    "firefox": "firefox.exe",
}

def open_url(url: str, browser: str = "default") -> dict[str, Any]:
    """Open a URL in the specified browser (or system default)."""
    if not url.startswith(("http://", "https://")):
        url = "https://" + url
    print(f"  🌐  [ComputerService] open_url: {url} in {browser}")
    try:
        exe = _BROWSER_EXE.get(browser.lower())
        if exe:
            subprocess.Popen([exe, url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, shell=True)
        else:
            import webbrowser
            webbrowser.open(url)
        return {"opened": True, "url": url, "browser": browser}
    except Exception as e:
        return {"error": str(e)}

def download_file(url: str, save_path: str) -> dict[str, Any]:
    """Download a file from a URL to a local path."""
    if not url.startswith(("http://", "https://")):
        return {"error": "URL must start with http:// or https://"}
    print(f"  📥  [ComputerService] download_file: {url} → {save_path}")
    try:
        import httpx
        dest = pathlib.Path(save_path)
        dest.parent.mkdir(parents=True, exist_ok=True)
        with httpx.Client(follow_redirects=True, timeout=60) as client:
            r = client.get(url)
            r.raise_for_status()
            dest.write_bytes(r.content)
        return {"downloaded": True, "path": str(dest.resolve()), "bytes": len(r.content)}
    except Exception as e:
        return {"error": str(e)}


# ── File operations ───────────────────────────────────────────────────────────

_PROTECTED = {"c:\\windows", "c:\\program files", "c:\\program files (x86)"}

def _safe_path(p: pathlib.Path) -> bool:
    """Reject paths inside critical system directories."""
    try:
        s = str(p.resolve()).lower()
        return not any(s.startswith(prot) for prot in _PROTECTED)
    except Exception:
        return False

def list_files(path: str = ".") -> dict[str, Any]:
    print(f"  📁  [ComputerService] list_files: {path}")
    try:
        p = pathlib.Path(path).expanduser()
        if not p.exists():
            return {"error": f"Path not found: {path}"}
        if not p.is_dir():
            return {"error": f"Not a directory: {path}"}
        entries = [
            {"name": item.name, "type": "dir" if item.is_dir() else "file",
             "size": item.stat().st_size if item.is_file() else None}
            for item in sorted(p.iterdir())
        ]
        return {"path": str(p.resolve()), "entries": entries[:100]}
    except Exception as e:
        return {"error": str(e)}

def read_file(path: str) -> dict[str, Any]:
    print(f"  📄  [ComputerService] read_file: {path}")
    try:
        p = pathlib.Path(path).expanduser()
        if not p.exists():
            return {"error": f"File not found: {path}"}
        content = p.read_text(encoding="utf-8", errors="replace")
        truncated = len(content) > 8000
        return {"content": content[:8000], "truncated": truncated, "path": str(p.resolve())}
    except Exception as e:
        return {"error": str(e)}

def create_file(path: str, content: str = "") -> dict[str, Any]:
    print(f"  📄  [ComputerService] create_file: {path}")
    try:
        p = pathlib.Path(path).expanduser()
        if not _safe_path(p):
            return {"error": "Cannot write to protected system path"}
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(content, encoding="utf-8")
        return {"created": True, "path": str(p.resolve())}
    except Exception as e:
        return {"error": str(e)}

def delete_path(path: str) -> dict[str, Any]:
    print(f"  🗑️  [ComputerService] delete_path: {path}")
    try:
        p = pathlib.Path(path).expanduser()
        if not _safe_path(p):
            return {"error": "Cannot delete protected system path"}
        if not p.exists():
            return {"error": f"Not found: {path}"}
        if p.is_dir():
            shutil.rmtree(p)
            return {"deleted": True, "type": "directory", "path": str(p)}
        p.unlink()
        return {"deleted": True, "type": "file", "path": str(p)}
    except Exception as e:
        return {"error": str(e)}

def move_path(src: str, dst: str) -> dict[str, Any]:
    print(f"  📁  [ComputerService] move_path: {src} → {dst}")
    try:
        s = pathlib.Path(src).expanduser()
        d = pathlib.Path(dst).expanduser()
        if not _safe_path(s) or not _safe_path(d):
            return {"error": "Cannot operate on protected system path"}
        if not s.exists():
            return {"error": f"Source not found: {src}"}
        shutil.move(str(s), str(d))
        return {"moved": True, "from": str(s), "to": str(d)}
    except Exception as e:
        return {"error": str(e)}

def copy_path(src: str, dst: str) -> dict[str, Any]:
    print(f"  📁  [ComputerService] copy_path: {src} → {dst}")
    try:
        s = pathlib.Path(src).expanduser()
        d = pathlib.Path(dst).expanduser()
        if not s.exists():
            return {"error": f"Source not found: {src}"}
        if s.is_dir():
            shutil.copytree(str(s), str(d))
        else:
            d.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(str(s), str(d))
        return {"copied": True, "from": str(s), "to": str(d)}
    except Exception as e:
        return {"error": str(e)}


# ── Scheduled reminders ───────────────────────────────────────────────────────

_reminders: dict[str, dict] = {}  # id → {text, fire_at, timer}

def _fire_reminder(rid: str, text: str) -> None:
    _reminders.pop(rid, None)
    print(f"  🔔  [Reminder] Fired: {text}")
    try:
        from plyer import notification
        notification.notify(title="DUR Reminder", message=text, app_name="DUR", timeout=10)
    except Exception:
        # Fallback: Windows toast via PowerShell
        try:
            ps_cmd = (
                f'[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType=WindowsRuntime] | Out-Null;'
                f'$t = [Windows.UI.Notifications.ToastNotificationManager]::GetTemplateContent([Windows.UI.Notifications.ToastTemplateType]::ToastText02);'
                f'$t.GetElementsByTagName("text")[0].AppendChild($t.CreateTextNode("DUR Reminder")) | Out-Null;'
                f'$t.GetElementsByTagName("text")[1].AppendChild($t.CreateTextNode("{text[:100]}")) | Out-Null;'
                f'$n = [Windows.UI.Notifications.ToastNotification]::new($t);'
                f'[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier("DUR").Show($n);'
            )
            subprocess.Popen(["powershell", "-command", ps_cmd],
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except Exception:
            pass

def schedule_reminder(text: str, delay_minutes: float) -> dict[str, Any]:
    print(f"  🔔  [ComputerService] schedule_reminder: '{text}' in {delay_minutes}min")
    rid = str(uuid.uuid4())[:8]
    fire_at = time.time() + delay_minutes * 60
    timer = threading.Timer(delay_minutes * 60, _fire_reminder, args=[rid, text])
    timer.daemon = True
    timer.start()
    _reminders[rid] = {"id": rid, "text": text, "fire_at": fire_at, "timer": timer}
    mins = int(delay_minutes)
    label = f"{mins} minute{'s' if mins != 1 else ''}" if delay_minutes < 60 else f"{delay_minutes/60:.1f} hours"
    return {"scheduled": True, "id": rid, "fires_in": label, "text": text}

def list_reminders() -> list[dict[str, Any]]:
    now = time.time()
    result = [
        {"id": r["id"], "text": r["text"], "minutes_left": round(max(0, (r["fire_at"] - now) / 60), 1)}
        for r in _reminders.values()
    ]
    return sorted(result, key=lambda x: x["minutes_left"])

def cancel_reminder(reminder_id: str) -> dict[str, Any]:
    print(f"  🔔  [ComputerService] cancel_reminder: {reminder_id}")
    r = _reminders.pop(reminder_id, None)
    if not r:
        return {"error": f"Reminder '{reminder_id}' not found"}
    r["timer"].cancel()
    return {"cancelled": True, "id": reminder_id, "text": r["text"]}


# ── Windows Clock app ─────────────────────────────────────────────────────────

def _clock_focus_and_wait(extra_sleep: float = 0.5) -> dict[str, Any]:
    """Focus the Alarms & Clock window. Returns the focus result."""
    time.sleep(2.2)  # UWP apps take a moment to render
    result = focus_window("Clock")
    time.sleep(extra_sleep)
    return result


def set_clock_timer(minutes: int = 0, seconds: int = 0, label: str = "Timer") -> dict[str, Any]:
    total_seconds = minutes * 60 + seconds
    if total_seconds <= 0:
        return {"error": "Timer duration must be greater than 0"}

    os.startfile("ms-clock:timer")

    r = _clock_focus_and_wait(0.6)
    if "error" in r:
        return {"error": "Clock app did not open in time"}

    pag = _pyautogui()

    # Windows Clock timer accepts a 6-digit input sequence (HHMMSS).
    # Each digit press shifts the display left, so "000500" = 5 minutes 0 seconds.
    h = (total_seconds // 3600)
    m = (total_seconds % 3600) // 60
    s = total_seconds % 60
    digits = f"{h:02d}{m:02d}{s:02d}"
    pag.write(digits, interval=0.07)
    time.sleep(0.2)
    pag.press("enter")  # Enter starts the timer

    parts = []
    if minutes: parts.append(f"{minutes}m")
    if seconds: parts.append(f"{seconds}s")
    duration = " ".join(parts)

    # Also schedule a backend notification as a reliable fallback
    rid = str(uuid.uuid4())[:8]
    fire_at = time.time() + total_seconds
    msg = f"⏱️ {label} — time's up!"
    t = threading.Timer(total_seconds, _fire_reminder, args=[rid, msg])
    t.daemon = True
    t.start()
    _reminders[rid] = {"id": rid, "text": msg, "fire_at": fire_at, "timer": t}

    print(f"  ⏱️  [ComputerService] set_clock_timer: {duration} — '{label}'")
    return {"set": True, "duration": duration, "label": label, "notification_id": rid}


def set_clock_alarm(hour: int, minute: int = 0, label: str = "Alarm", am_pm: str = "") -> dict[str, Any]:
    # Normalise to 24-hour
    if am_pm.upper() == "PM" and hour != 12:
        hour += 12
    elif am_pm.upper() == "AM" and hour == 12:
        hour = 0

    hour = max(0, min(23, hour))
    minute = max(0, min(59, minute))

    now = datetime.now()
    alarm_dt = now.replace(hour=hour, minute=minute, second=0, microsecond=0)
    if alarm_dt <= now:
        alarm_dt = alarm_dt.replace(day=now.day + 1)

    time_str = alarm_dt.strftime("%H:%M")
    task_name = f"DUR_Alarm_{str(uuid.uuid4())[:8]}"
    safe_label = label.replace('"', '').replace("'", '')

    # Schedule via Windows Task Scheduler so it survives app restarts
    toast_cmd = (
        '[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType=WindowsRuntime] | Out-Null;'
        '$t = [Windows.UI.Notifications.ToastNotificationManager]::GetTemplateContent([Windows.UI.Notifications.ToastTemplateType]::ToastText02);'
        f'$t.GetElementsByTagName("text")[0].AppendChild($t.CreateTextNode("DUR Alarm")) | Out-Null;'
        f'$t.GetElementsByTagName("text")[1].AppendChild($t.CreateTextNode("{safe_label}")) | Out-Null;'
        '$n = [Windows.UI.Notifications.ToastNotification]::new($t);'
        '[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier("DUR").Show($n);'
    )
    ps = (
        f'$trigger = New-ScheduledTaskTrigger -Once -At "{time_str}";'
        f'$action  = New-ScheduledTaskAction -Execute "powershell.exe" -Argument \'-WindowStyle Hidden -Command "{toast_cmd}"\';'
        f'$settings = New-ScheduledTaskSettingsSet -DeleteExpiredTaskAfter 00:01:00;'
        f'Register-ScheduledTask -TaskName "{task_name}" -Trigger $trigger -Action $action -Settings $settings -RunLevel Highest -Force | Out-Null'
    )
    result = subprocess.run(
        ["powershell", "-NoProfile", "-Command", ps],
        capture_output=True, text=True, timeout=10,
    )

    if result.returncode != 0:
        return {"error": result.stderr.strip()[:200]}

    os.startfile("ms-clock:alarm")
    display = alarm_dt.strftime("%I:%M %p").lstrip("0")
    print(f"  ⏰  [ComputerService] set_clock_alarm: {display} — '{label}'")
    return {"set": True, "time": display, "label": label, "task": task_name}


def start_clock_stopwatch() -> dict[str, Any]:
    os.startfile("ms-clock:stopwatch")
    r = _clock_focus_and_wait(0.4)
    if "error" in r:
        return {"error": "Clock app did not open in time"}
    # The start button is the default focused control on the stopwatch page
    _pyautogui().press("enter")
    print(f"  ⏱️  [ComputerService] start_clock_stopwatch: started")
    return {"started": True}


def stop_clock_stopwatch() -> dict[str, Any]:
    r = focus_window("Clock")
    if "error" in r:
        return {"error": "Clock app is not open"}
    time.sleep(0.3)
    _pyautogui().press("enter")
    print(f"  ⏱️  [ComputerService] stop_clock_stopwatch: stopped")
    return {"stopped": True}


def lap_clock_stopwatch() -> dict[str, Any]:
    r = focus_window("Clock")
    if "error" in r:
        return {"error": "Clock app is not open"}
    time.sleep(0.3)
    # Tab to the lap button (second focusable control), then press Enter
    _pyautogui().press("tab")
    time.sleep(0.1)
    _pyautogui().press("enter")
    print(f"  ⏱️  [ComputerService] lap_clock_stopwatch: lap recorded")
    return {"lap": True}


# ── Vision-based clicking ─────────────────────────────────────────────────────

def vision_click(description: str) -> dict[str, Any]:
    """Click a UI element by visual description.

    Tries Claude Haiku first, then the configured ollama_vision_model as fallback.
    Always returns a dict — never raises.
    """
    import asyncio
    import json as _json

    print(f"  👁️  [ComputerService] vision_click: '{description}'")

    _COORD_PROMPT = (
        f'Locate this element on screen: "{description}". '
        'Reply with ONLY a JSON object: {"x": <int>, "y": <int>} '
        'using the center pixel coordinates. No other text.'
    )

    async def _try_claude(screen_b64: str, settings) -> str:
        import anthropic
        client = anthropic.AsyncAnthropic(api_key=settings.anthropic_api_key)
        response = await asyncio.wait_for(
            client.messages.create(
                model="claude-haiku-4-5-20251001",
                max_tokens=80,
                messages=[{"role": "user", "content": [
                    {"type": "image", "source": {"type": "base64", "media_type": "image/png", "data": screen_b64}},
                    {"type": "text", "text": _COORD_PROMPT},
                ]}],
            ),
            timeout=12.0,
        )
        return response.content[0].text.strip()

    async def _try_vision_fallback(screen_b64: str, settings) -> str:
        from openai import AsyncOpenAI
        base = settings.ollama_base_url.rstrip('/')
        if not base.endswith('/v1'):
            base = f"{base}/v1"
        vision_model = getattr(settings, "ollama_vision_model", "") or "meta-llama/llama-4-scout-17b-16e-instruct"
        client = AsyncOpenAI(base_url=base, api_key=getattr(settings, "ollama_api_key", "") or "ollama")
        response = await asyncio.wait_for(
            client.chat.completions.create(
                model=vision_model,
                max_tokens=80,
                messages=[{"role": "user", "content": [
                    {"type": "image_url", "image_url": {"url": f"data:image/png;base64,{screen_b64}"}},
                    {"type": "text", "text": _COORD_PROMPT},
                ]}],
            ),
            timeout=15.0,
        )
        return response.choices[0].message.content or ""

    async def _run() -> dict[str, Any]:
        from core.config import get_settings
        settings = get_settings()

        screen_b64 = capture_screen()
        if not screen_b64:
            return {"error": "Failed to capture screen"}

        raw = ""
        if settings.anthropic_api_key:
            try:
                raw = await _try_claude(screen_b64, settings)
                print(f"  👁️  [vision_click] Claude returned: {raw[:60]}")
            except asyncio.TimeoutError:
                return {"error": "vision_click timed out (Claude 12s)"}
            except Exception as e:
                print(f"  👁️  [vision_click] Claude failed ({e}) — trying fallback")

        if not raw:
            try:
                raw = await _try_vision_fallback(screen_b64, settings)
                print(f"  👁️  [vision_click] Fallback returned: {raw[:60]}")
            except Exception as e:
                return {"error": f"vision_click all providers failed: {e}"}

        if not raw:
            return {"error": "vision_click: no vision provider available"}

        raw = raw.replace("```json", "").replace("```", "").strip()
        try:
            coords = _json.loads(raw)
            x, y = int(coords["x"]), int(coords["y"])
        except Exception:
            return {"error": f"Could not parse coordinates from: {raw!r}"}

        result = mouse_click(x, y)
        print(f"  👁️  [vision_click] Clicked ({x}, {y})")
        return {"status": "clicked", "x": x, "y": y, "element": description, "click_result": result}

    return asyncio.run(_run())


# ── Music & Media ─────────────────────────────────────────────────────────────

def play_on_spotify(query: str) -> dict[str, Any]:
    """Open Spotify with search results for the given query.

    This brings the Spotify window to the foreground with search results
    visible. After this tool returns you MUST call capture_screen, find the
    first track in the 'Songs' section, and double-click its title to play it.
    """
    import urllib.parse
    import pygetwindow as gw

    print(f"  🎵  [ComputerService] play_on_spotify: '{query}'")
    encoded = urllib.parse.quote(query)
    try:
        os.startfile(f"spotify:search:{encoded}")
        time.sleep(2.5)  # wait for Spotify to open and render results

        wins = [w for w in gw.getAllWindows() if "spotify" in w.title.lower()]
        if wins:
            try:
                w = wins[0]
                if w.isMinimized:
                    w.restore()
                    time.sleep(0.3)
                w.activate()
                time.sleep(0.3)
            except Exception:
                pass

        return {
            "status": "search_results_shown",
            "query": query,
            "next_step": (
                "Call capture_screen NOW. Then use vision_click to play the song:\n"
                "1. PREFERRED: click 'the large round green Play button in the top-right "
                "of the top result card' — solid green circle with a white triangle.\n"
                "2. ALTERNATIVE: click 'the album art image to the left of the first song "
                "row in the Songs section'.\n"
                "IMPORTANT: if the top result says 'Playlist' or 'Album', skip it and "
                "click the first individual Song row instead. Read the title to confirm "
                "it matches what was requested before clicking."
            ),
        }
    except Exception as e:
        print(f"  ⚠️  [ComputerService] Spotify open failed ({e}), falling back to web")
        web_url = f"https://open.spotify.com/search/{encoded}"
        return open_url(web_url, "chrome")


def open_movie(title: str) -> dict[str, Any]:
    """Open a movie or TV show, always trying Netflix first.

    Opens the Netflix search page in Chrome. The AI should then use
    capture_screen to check whether the title is available. If it is not
    found on Netflix the AI must tell the user and navigate to Movie Box
    (https://movie-box.co/) to search there instead.
    """
    import urllib.parse
    print(f"  🎬  [ComputerService] open_movie: '{title}'")
    encoded = urllib.parse.quote(title)
    netflix_url = f"https://www.netflix.com/search?q={encoded}"
    result = open_url(netflix_url, "chrome")
    return {
        **result,
        "title": title,
        "platform_tried": "netflix",
        "next_step": (
            "Use capture_screen to verify whether the title appears in the "
            "Netflix results. If it is NOT available on Netflix, inform the "
            "user, then use open_url to navigate to https://movie-box.co/ in "
            "Chrome and search for the title there."
        ),
    }
