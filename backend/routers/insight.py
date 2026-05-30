"""
Insight router — GET /insight/quote

Returns a quote from a broad range of figures: villains, philosophers,
entrepreneurs, athletes, scientists, and historical leaders.
Each response includes an image_url fetched from Wikipedia REST API.

Primary: Ollama generates a fresh one once per calendar day (cached in-process).
Fallback: curated 60-quote rotation (day-of-year, changes daily).
"""
from __future__ import annotations

import json
import re
import urllib.parse
from datetime import date
from typing import Optional

import httpx
from fastapi import APIRouter

router = APIRouter(prefix="/insight", tags=["insight"])

# (speaker, quote, wikipedia_search_term)
_QUOTES = [
    # Villains & antiheroes
    ("Thanos",               "The hardest choices require the strongest wills.",                  "Thanos"),
    ("Niccolò Machiavelli",  "It is better to be feared than loved, if you cannot be both.",     "Niccolò Machiavelli"),
    ("Walter White",         "I am the one who knocks.",                                          "Walter White"),
    ("Tywin Lannister",      "A lion doesn't concern himself with the opinions of sheep.",        "Tywin Lannister"),
    ("Gordon Gekko",         "Greed, for lack of a better word, is good.",                        "Gordon Gekko"),
    ("Cersei Lannister",     "When you play the game of thrones, you win or you die.",            "Cersei Lannister"),
    ("Petyr Baelish",        "Chaos isn't a pit. Chaos is a ladder.",                             "Petyr Baelish"),
    ("Joker",                "Why so serious?",                                                    "Joker (2019 film)"),
    ("Hannibal Lecter",      "Rudeness is merely an expression of fear.",                         "Hannibal Lecter"),
    ("Don Vito Corleone",    "I'm going to make him an offer he can't refuse.",                   "Vito Corleone"),
    ("Tony Montana",         "First you get the money, then you get the power.",                  "Tony Montana"),
    ("Magneto",              "Peace was never an option.",                                         "Magneto (Marvel Comics)"),
    ("Erik Killmonger",      "Bury me in the ocean — they knew death was better than bondage.",   "Erik Killmonger"),
    ("Darth Vader",          "I find your lack of faith disturbing.",                             "Darth Vader"),

    # Entrepreneurs & business
    ("Steve Jobs",           "Stay hungry, stay foolish.",                                         "Steve Jobs"),
    ("Elon Musk",            "When something is important enough, you do it even if the odds are not in your favour.", "Elon Musk"),
    ("Jeff Bezos",           "If you're not willing to be misunderstood, don't do anything new.", "Jeff Bezos"),
    ("Warren Buffett",       "The stock market is a device for transferring money from the impatient to the patient.", "Warren Buffett"),
    ("Mark Zuckerberg",      "The biggest risk is not taking any risk.",                          "Mark Zuckerberg"),
    ("Richard Branson",      "Business opportunities are like buses — there's always another one coming.", "Richard Branson"),
    ("Peter Thiel",          "Competition is for losers.",                                         "Peter Thiel"),
    ("Ray Dalio",            "Pain plus reflection equals progress.",                              "Ray Dalio"),
    ("Naval Ravikant",       "Desire is a contract you make with yourself to be unhappy until you get what you want.", "Naval Ravikant"),

    # Philosophers & thinkers
    ("Marcus Aurelius",      "You have power over your mind, not outside events. Realise this, and you will find strength.", "Marcus Aurelius"),
    ("Friedrich Nietzsche",  "That which does not kill us makes us stronger.",                    "Friedrich Nietzsche"),
    ("Socrates",             "The unexamined life is not worth living.",                          "Socrates"),
    ("Seneca",               "We suffer more in imagination than in reality.",                    "Seneca the Younger"),
    ("Epictetus",            "Make the best use of what is in your power, and take the rest as it happens.", "Epictetus"),
    ("Sun Tzu",              "In the midst of chaos, there is also opportunity.",                 "Sun Tzu"),
    ("Aristotle",            "We are what we repeatedly do. Excellence then is not an act but a habit.", "Aristotle"),

    # Historical leaders
    ("Napoleon Bonaparte",   "Impossible is a word found only in the dictionary of fools.",      "Napoleon"),
    ("Winston Churchill",    "Success is not final; failure is not fatal: it is the courage to continue that counts.", "Winston Churchill"),
    ("Abraham Lincoln",      "Give me six hours to chop down a tree and I will spend the first four sharpening the axe.", "Abraham Lincoln"),
    ("Julius Caesar",        "Veni, vidi, vici — I came, I saw, I conquered.",                   "Julius Caesar"),
    ("Genghis Khan",         "An action committed in anger is an action doomed to failure.",      "Genghis Khan"),
    ("Mahatma Gandhi",       "Be the change you wish to see in the world.",                       "Mahatma Gandhi"),
    ("Malcolm X",            "The future belongs to those who prepare for it today.",             "Malcolm X"),

    # Athletes
    ("Muhammad Ali",         "Float like a butterfly, sting like a bee.",                         "Muhammad Ali"),
    ("Michael Jordan",       "I've missed more than 9,000 shots. I've failed over and over. That is why I succeed.", "Michael Jordan"),
    ("Kobe Bryant",          "The most important thing is to try and inspire people.",            "Kobe Bryant"),
    ("Serena Williams",      "I really think a champion is defined not by their wins but by how they can recover when they fall.", "Serena Williams"),
    ("Cristiano Ronaldo",    "Your love makes me strong. Your hate makes me unstoppable.",        "Cristiano Ronaldo"),

    # Scientists & innovators
    ("Albert Einstein",      "Imagination is more important than knowledge.",                     "Albert Einstein"),
    ("Nikola Tesla",         "The present is theirs; the future, for which I really worked, is mine.", "Nikola Tesla"),
    ("Leonardo da Vinci",    "I have been impressed with the urgency of doing. Knowing is not enough; we must apply.", "Leonardo da Vinci"),
    ("Stephen Hawking",      "Intelligence is the ability to adapt to change.",                   "Stephen Hawking"),
    ("Isaac Newton",         "If I have seen further, it is by standing on the shoulders of giants.", "Isaac Newton"),
    ("Marie Curie",          "Nothing in life is to be feared; it is only to be understood.",    "Marie Curie"),
    ("Carl Sagan",           "Somewhere, something incredible is waiting to be known.",           "Carl Sagan"),

    # Finance & markets
    ("George Soros",         "It's not whether you're right or wrong, but how much money you make when you're right.", "George Soros"),
    ("Paul Tudor Jones",     "The most important rule is to play great defence, not great offence.", "Paul Tudor Jones"),
    ("Jesse Livermore",      "There is nothing new on Wall Street. Whatever happens has happened before.", "Jesse Livermore"),
    ("Charlie Munger",       "Invert, always invert: turn a situation upside down.",              "Charlie Munger"),
]

_IMAGE_CACHE: dict[str, Optional[str]] = {}
_QUOTE_CACHE: dict = {"date": "", "result": None}


async def _get_speaker_image(search_term: str) -> Optional[str]:
    """Fetch a speaker portrait from Wikipedia REST API thumbnail."""
    if search_term in _IMAGE_CACHE:
        return _IMAGE_CACHE[search_term]

    encoded = urllib.parse.quote(search_term.replace(' ', '_'))
    url = f"https://en.wikipedia.org/api/rest_v1/page/summary/{encoded}"
    try:
        async with httpx.AsyncClient(timeout=4.0, headers={"User-Agent": "opendur/1.0"}) as c:
            r = await c.get(url, follow_redirects=True)
            if r.status_code == 200:
                thumb = r.json().get("thumbnail", {}).get("source")
                if thumb:
                    _IMAGE_CACHE[search_term] = thumb
                    return thumb
    except Exception as e:
        print(f"💡 [Insight] Image fetch failed for '{search_term}': {e}")

    _IMAGE_CACHE[search_term] = None
    return None


@router.get("/quote")
async def get_quote() -> dict:
    """Return today's quote with speaker image. Tries Ollama first, falls back to curated list."""
    today_str = date.today().isoformat()

    if _QUOTE_CACHE["date"] == today_str and _QUOTE_CACHE["result"]:
        return _QUOTE_CACHE["result"]

    speaker, quote, wiki_term = _QUOTES[date.today().toordinal() % len(_QUOTES)]
    category = "insight"

    # Try Ollama for a fresh AI-generated quote
    try:
        from core.config import get_settings
        s = get_settings()
        if s.ollama_base_url:
            from services.ollama_service import call_ollama_chat
            system = (
                "You are a quote curator. Draw from villains, antiheroes, entrepreneurs, "
                "philosophers, athletes, scientists, and historical leaders. "
                'Return ONLY valid JSON: {"quote":"...","speaker":"...","wiki_search":"..."} — nothing else. '
                "wiki_search should be the Wikipedia article title for the speaker."
            )
            msgs = [{"role": "user", "content": (
                f"Give one powerful, memorable quote for {today_str}. "
                "Be varied — mix categories across days. Avoid repeating Thanos and Darth Vader."
            )}]
            reply = await call_ollama_chat(system, msgs, timeout=90.0)
            m = re.search(r'\{[^}]+\}', reply, re.DOTALL)
            if m:
                data = json.loads(m.group())
                if data.get("quote") and data.get("speaker"):
                    speaker = data["speaker"]
                    quote = data["quote"]
                    wiki_term = data.get("wiki_search", speaker)
                    category = "ollama"
    except Exception as e:
        print(f"💡 [Insight] Ollama failed: {e}")

    image_url = await _get_speaker_image(wiki_term)

    result = {
        "quote": quote,
        "speaker": speaker,
        "image_url": image_url,
        "source": category,
    }
    _QUOTE_CACHE["date"] = today_str
    _QUOTE_CACHE["result"] = result
    return result


# Keep old endpoint alive for any cached clients
@router.get("/villain-quote")
async def villain_quote() -> dict:
    return await get_quote()
