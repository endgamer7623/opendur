"""
News router — GET /news/headlines

Fetches headlines from direct publisher RSS feeds (not Google News, which no longer
embeds images and blocks server-side URL resolution).

Image resolution (in priority order):
  1. media:thumbnail / media:content — present on most feeds
  2. <enclosure type="image/..."> — used by Simple Flying and similar
  3. <img> in RSS <description> HTML — used by Electrek, The Air Current, etc.
  4. og:image fetch from real article URL (fallback for Uganda / Google News items)

Cached 15 min in-process.
"""
from __future__ import annotations

import asyncio
import base64
import re
import time
import urllib.parse
import xml.etree.ElementTree as ET
from typing import Optional
from urllib.parse import urlparse

import httpx
from bs4 import BeautifulSoup
from fastapi import APIRouter

router = APIRouter(prefix="/news", tags=["news"])

_NS = {"media": "http://search.yahoo.com/mrss/"}
_CACHE: dict = {"items": [], "at": 0.0}
_TTL = 900  # 15 minutes

# (label, rss_url_or_gn_query)
# If the value starts with "http" it is a direct RSS URL; otherwise it is a
# Google News search query (used only for Uganda, which has no reliable direct feed).
_INTEREST_FEEDS = [
    ("Tech",     "https://feeds.arstechnica.com/arstechnica/index"),
    ("Uganda",   "Uganda"),  # Google News query — no images, gradient fallback shown
    ("Cars",     "https://www.caranddriver.com/rss/all.xml/"),
    ("Space",    "https://www.space.com/feeds/all"),
    ("Aviation", "https://simpleflying.com/feed/"),
    ("Gaming",   "https://feeds.ign.com/ign/all"),
    ("Robotics", "https://spectrum.ieee.org/feeds/feed.rss"),
    ("NBA",      "https://www.espn.com/espn/rss/nba/news"),
    ("F1",       "https://www.motorsport.com/rss/f1/news/"),
]

_GN_BASE = "https://news.google.com/rss/search?hl=en&gl=UG&ceid=UG:en&q="
_HEADERS = {
    "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36",
    "Accept-Language": "en-US,en;q=0.9",
}

_GOOGLE_HOSTS = ("google.com", "googleapis.com", "gstatic.com", "googleusercontent.com")


def _is_google_host(url: str) -> bool:
    """Return True if the URL's host belongs to Google — ignores path/query params."""
    try:
        host = urlparse(url).netloc.lower()
        return any(h in host for h in _GOOGLE_HOSTS)
    except Exception:
        return True


def _strip_html(text: str) -> str:
    return re.sub(r"<[^>]+>", "", text or "").strip()


def _decode_google_proxy_image(proxy_url: str) -> Optional[str]:
    """
    lh3.googleusercontent.com/proxy/{base64_url}=w…-h… wraps the original image URL
    in URL-safe base64. Decode it and return the real image URL.
    """
    try:
        m = re.search(r"googleusercontent\.com/proxy/([A-Za-z0-9_-]+)", proxy_url)
        if not m:
            return None
        encoded = m.group(1)
        padded = encoded + "=" * (-len(encoded) % 4)
        raw = base64.urlsafe_b64decode(padded)
        url = raw.decode("utf-8", errors="ignore").strip()
        if url.startswith("http") and not _is_google_host(url):
            return url
    except Exception:
        pass
    return None


def _decode_google_news_url(google_url: str) -> Optional[str]:
    """
    Google News article identifiers (CBMi…) are protobuf messages encoded in
    URL-safe base64.  The original article URL is embedded as a UTF-8 string
    inside the binary payload — we scan for it with a simple regex.

    Bug fix: many article URLs contain "?utm_source=google" tracking params.
    We check only the HOST portion, not the full URL, to avoid false rejections.
    """
    try:
        m = re.search(r"/articles/([A-Za-z0-9_-]{20,})", google_url)
        if not m:
            return None
        encoded = m.group(1)
        padded = encoded + "=" * (-len(encoded) % 4)
        raw = base64.urlsafe_b64decode(padded)
        found = re.findall(rb"https?://[^\x00-\x20\x7f-\xff]{15,}", raw)
        for f in found:
            u = f.decode("ascii", errors="ignore").rstrip(".,;)")
            if not _is_google_host(u) and len(u) > 20:
                return u
    except Exception:
        pass
    return None


def _extract_image(item: ET.Element) -> Optional[str]:
    """
    Extract a direct (non-Google-proxy) image URL from the RSS item.
    Google proxy images are decoded to their original URL; if decoding fails
    or returns a Google URL they are skipped so we fall through to og:image.
    """
    for tag in ("media:thumbnail", "media:content"):
        el = item.find(tag, _NS)
        if el is not None:
            url = el.get("url", "")
            if url and not _is_google_host(url):
                return url

    enc = item.find("enclosure")
    if enc is not None and "image" in (enc.get("type") or ""):
        url = enc.get("url", "")
        if url and not _is_google_host(url):
            return url

    desc_html = item.findtext("description") or ""
    if desc_html:
        soup = BeautifulSoup(desc_html, "html.parser")
        img = soup.find("img", src=True)
        if img:
            src = img.get("src", "")
            if "googleusercontent.com/proxy/" in src:
                decoded = _decode_google_proxy_image(src)
                if decoded:
                    return decoded
            elif src.startswith("http") and not _is_google_host(src):
                return src

    return None


def _extract_article_url(item: ET.Element) -> Optional[str]:
    """
    Return the real article URL (not a news.google.com redirect).

    Strategy:
    1. Decode the CBMi… identifier from the <link> tag (most reliable)
    2. Scan <description> HTML anchors for non-Google hrefs
    3. Fall back to the raw Google News link (og:image fetch may still succeed
       if we can follow the redirect chain)
    """
    link = item.findtext("link") or ""
    if link:
        real = _decode_google_news_url(link)
        if real:
            return real

    desc_html = item.findtext("description") or ""
    if desc_html:
        soup = BeautifulSoup(desc_html, "html.parser")
        for a in soup.find_all("a", href=True):
            href = a["href"]
            if href.startswith("http") and not _is_google_host(href):
                return href
            if "google.com/articles/" in href or "google.com/rss/articles/" in href:
                real = _decode_google_news_url(href)
                if real:
                    return real

    return link or None


async def _fetch_og_image(url: str) -> Optional[str]:
    """Fetch og:image / twitter:image from an article page (4 s timeout)."""
    if not url or _is_google_host(url):
        return None
    try:
        async with httpx.AsyncClient(
            timeout=4.0, headers=_HEADERS, follow_redirects=True
        ) as client:
            r = await client.get(url)
            soup = BeautifulSoup(r.text, "html.parser")
            for selector in [
                {"property": "og:image"},
                {"name": "twitter:image"},
                {"name": "twitter:image:src"},
            ]:
                tag = soup.find("meta", attrs=selector)
                if tag:
                    src = tag.get("content", "")
                    if src.startswith("http") and not _is_google_host(src):
                        return src
    except Exception:
        pass
    return None


async def _fetch_category(label: str, query_or_url: str, per_cat: int) -> list[dict]:
    url = query_or_url if query_or_url.startswith("http") else _GN_BASE + urllib.parse.quote(query_or_url)
    try:
        async with httpx.AsyncClient(timeout=8.0, headers=_HEADERS) as client:
            r = await client.get(url, follow_redirects=True)
            r.raise_for_status()
        root = ET.fromstring(r.text)
        items = []
        for item in root.findall(".//item"):
            if len(items) >= per_cat:
                break
            title = _strip_html(item.findtext("title"))
            if not title:
                continue
            image_url = _extract_image(item)
            article_url = None if image_url else _extract_article_url(item)
            items.append({
                "title":        title,
                "description":  _strip_html(item.findtext("description"))[:120],
                "image_url":    image_url,
                "_article_url": article_url,
                "source":       label,
            })

        # Concurrently fetch og:image for items that still have no image
        missing = [i for i, it in enumerate(items) if not it["image_url"] and it["_article_url"]]
        if missing:
            results = await asyncio.gather(
                *[_fetch_og_image(items[i]["_article_url"]) for i in missing],
                return_exceptions=True,
            )
            for i, result in zip(missing, results):
                if isinstance(result, str) and result:
                    items[i]["image_url"] = result

        for it in items:
            it.pop("_article_url", None)

        return items
    except Exception as e:
        print(f"  ⚠️  [news] {label} feed failed: {e}")
        return []


async def _load(limit: int) -> list[dict]:
    if _CACHE["items"] and time.time() - _CACHE["at"] < _TTL:
        return _CACHE["items"][:limit]

    tasks = [_fetch_category(lbl, q, 2) for lbl, q in _INTEREST_FEEDS]
    results_per_cat = await asyncio.gather(*tasks)

    pool: list[dict] = []
    max_per = max((len(r) for r in results_per_cat), default=1)
    for i in range(max_per):
        for cat_items in results_per_cat:
            if i < len(cat_items):
                pool.append(cat_items[i])

    if pool:
        _CACHE["items"] = pool
        _CACHE["at"] = time.time()
        img_count = sum(1 for it in pool if it.get("image_url"))
        print(f"  📰 [news] Fetched {len(pool)} headlines ({img_count} with images) across {len(_INTEREST_FEEDS)} categories")
    else:
        print("  ⚠️  [news] All feeds failed — returning empty pool")

    return pool[:limit]


@router.get("/headlines")
async def headlines(limit: int = 12) -> dict:
    """Return interest-based headlines, 12 by default (cached 15 min)."""
    items = await _load(limit)
    return {"headlines": items, "count": len(items)}
