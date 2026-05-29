"""
Playwright browser automation service — synchronous API (safe to call from thread pools).

Maintains a singleton Chromium browser + active page across calls.
Each function call is safe to dispatch via run_in_executor.

First-time setup (run once after pip install playwright):
  playwright install chromium

Anomaly detection: browser_navigate() automatically dismisses cookie banners,
update dialogs, and overlay popups before returning.
"""
from __future__ import annotations

import base64
from typing import Any

# Module-level singletons — shared across all tool calls
_playwright = None
_browser = None
_page = None


# ── Lifecycle ──────────────────────────────────────────────────────────────────

def _ensure_page():
    """Return the active page, launching the browser if not yet open."""
    global _playwright, _browser, _page
    try:
        from playwright.sync_api import sync_playwright

        if _playwright is None:
            _playwright = sync_playwright().start()

        if _browser is None or not _browser.is_connected():
            _browser = _playwright.chromium.launch(
                headless=False,
                args=["--disable-notifications", "--no-first-run"],
            )
            _page = _browser.new_page()

        elif _page is None or _page.is_closed():
            _page = _browser.new_page()

        return _page
    except ImportError:
        raise RuntimeError(
            "Playwright is not installed. Run: pip install playwright && playwright install chromium"
        )


def browser_close() -> dict:
    global _playwright, _browser, _page
    try:
        if _browser:
            _browser.close()
        if _playwright:
            _playwright.stop()
    except Exception:
        pass
    _browser = None
    _page = None
    _playwright = None
    return {"status": "browser closed"}


# ── Anomaly / popup detection ──────────────────────────────────────────────────

_CLOSE_SELECTORS = [
    # Generic close / dismiss buttons
    "button[aria-label*='close' i]",
    "button[aria-label*='dismiss' i]",
    "button[aria-label*='reject' i]",
    "[class*='close-button']",
    "[class*='modal__close']",
    # Cookie consent
    "button[id*='accept' i]",
    "button[class*='accept' i]",
    "[aria-label*='accept cookies' i]",
    # Chrome update banner
    "#update-recommended-action",
    "[data-toast-dismiss]",
]


def _dismiss_anomalies(page) -> int:
    """Close any visible popup/overlay/banner. Returns count of dismissed items."""
    dismissed = 0

    # Handle any open JS dialogs
    def _on_dialog(dialog):
        try:
            dialog.dismiss()
        except Exception:
            pass

    page.on("dialog", _on_dialog)

    # Try each close selector; click if visible
    for sel in _CLOSE_SELECTORS:
        try:
            locator = page.locator(sel).first
            if locator.is_visible(timeout=200):
                locator.click(timeout=500)
                dismissed += 1
        except Exception:
            pass

    return dismissed


# ── Navigation ─────────────────────────────────────────────────────────────────

def browser_navigate(url: str, new_tab: bool = False) -> dict:
    """Navigate to `url`. Pass new_tab=True to open in a fresh tab."""
    global _page
    page = _ensure_page()

    if new_tab:
        _page = _browser.new_page()
        page = _page

    try:
        page.goto(url, timeout=15000, wait_until="domcontentloaded")
    except Exception as e:
        return {"error": f"Navigation failed: {e}"}

    dismissed = _dismiss_anomalies(page)
    return {
        "status": "navigated",
        "url": page.url,
        "title": page.title(),
        "popups_dismissed": dismissed,
    }


def browser_new_tab(url: str = "") -> dict:
    """Open a new browser tab and optionally navigate to url."""
    global _page
    _ensure_page()
    _page = _browser.new_page()
    if url:
        return browser_navigate(url)
    return {"status": "new tab opened"}


# ── Interaction ────────────────────────────────────────────────────────────────

def browser_type(selector: str, text: str, clear_first: bool = True) -> dict:
    """
    Type text into an element. `selector` can be:
    - CSS selector: "#search", ".input-box"
    - Placeholder: "Search YouTube"
    - ARIA label: "Search input"
    """
    page = _ensure_page()
    try:
        # Try CSS selector first, then placeholder, then label
        for strategy in [
            lambda: page.locator(selector).first,
            lambda: page.get_by_placeholder(selector, exact=False).first,
            lambda: page.get_by_label(selector, exact=False).first,
            lambda: page.get_by_role("searchbox").first,
        ]:
            try:
                el = strategy()
                if el.is_visible(timeout=500):
                    if clear_first:
                        el.clear()
                    el.type(text, delay=30)
                    return {"status": "typed", "text": text}
            except Exception:
                pass

        return {"error": f"Element not found: {selector}"}
    except Exception as e:
        return {"error": str(e)}


def browser_press(key: str) -> dict:
    """Press a keyboard key in the browser (e.g. 'Enter', 'Tab', 'Escape')."""
    page = _ensure_page()
    page.keyboard.press(key)
    return {"status": "pressed", "key": key}


def browser_click(selector: str) -> dict:
    """
    Click an element. `selector` can be CSS, text content, ARIA role, or placeholder.
    """
    page = _ensure_page()
    try:
        for strategy in [
            lambda: page.locator(selector).first,
            lambda: page.get_by_text(selector, exact=False).first,
            lambda: page.get_by_role("button", name=selector, exact=False).first,
            lambda: page.get_by_label(selector, exact=False).first,
        ]:
            try:
                el = strategy()
                if el.is_visible(timeout=500):
                    el.click(timeout=3000)
                    return {"status": "clicked", "selector": selector}
            except Exception:
                pass

        return {"error": f"Clickable element not found: {selector}"}
    except Exception as e:
        return {"error": str(e)}


# ── Screenshot ─────────────────────────────────────────────────────────────────

def browser_screenshot() -> str:
    """Capture the current browser page as a base64-encoded PNG."""
    page = _ensure_page()
    raw = page.screenshot(full_page=False)
    return base64.b64encode(raw).decode()


# ── Script execution ───────────────────────────────────────────────────────────

def browser_run_script(script: str) -> Any:
    """Execute JavaScript in the current page context and return the result."""
    page = _ensure_page()
    try:
        result = page.evaluate(script)
        return {"result": result}
    except Exception as e:
        return {"error": str(e)}
