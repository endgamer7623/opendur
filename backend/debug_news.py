import asyncio
import urllib.parse
import xml.etree.ElementTree as ET
import httpx
from bs4 import BeautifulSoup

HEADERS = {
    "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36",
    "Accept-Language": "en-US,en;q=0.9",
}
NS = {"media": "http://search.yahoo.com/mrss/"}

query = "smartphone OR Apple OR Samsung"
url = "https://news.google.com/rss/search?hl=en&gl=UG&ceid=UG:en&q=" + urllib.parse.quote(query)


async def main():
    async with httpx.AsyncClient(timeout=10, headers=HEADERS, follow_redirects=True) as c:
        r = await c.get(url)
    print("Status:", r.status_code)
    root = ET.fromstring(r.text)
    items = root.findall(".//item")
    print(f"Total items: {len(items)}")
    for item in items[:3]:
        title = item.findtext("title", "")
        link = item.findtext("link", "")
        desc = item.findtext("description", "")
        media_thumb = item.find("media:thumbnail", NS)
        media_content = item.find("media:content", NS)
        enclosure = item.find("enclosure")
        print(f"\nTITLE: {title[:70]}")
        print(f"LINK:  {link[:80]}")
        print(f"MEDIA_THUMB:   {media_thumb.get('url') if media_thumb is not None else None}")
        print(f"MEDIA_CONTENT: {media_content.get('url') if media_content is not None else None}")
        print(f"ENCLOSURE:     {enclosure.get('url') if enclosure is not None else None}")
        # Check description for img tags
        if desc:
            soup = BeautifulSoup(desc, "html.parser")
            imgs = soup.find_all("img", src=True)
            print(f"DESC imgs: {[i.get('src','')[:80] for i in imgs]}")
            hrefs = [a.get('href','')[:80] for a in soup.find_all("a", href=True)]
            print(f"DESC hrefs: {hrefs}")
        print("---")


asyncio.run(main())
