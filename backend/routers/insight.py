"""
Insight router — GET /insight/villain-quote

Returns an inspiring quote from a character or figure commonly depicted as a villain.
Primary: Ollama generates a fresh one once per calendar day (cached in-process).
Fallback: 30-quote hardcoded rotation (day-of-year, so it changes daily).
No auth required — quotes are not user-specific.
"""
from __future__ import annotations

import json
import re
from datetime import date
from fastapi import APIRouter

router = APIRouter(prefix="/insight", tags=["insight"])

_VILLAIN_QUOTES = [
    ("Thanos",               "The hardest choices require the strongest wills."),
    ("Niccolò Machiavelli",  "It is better to be feared than loved, if you cannot be both."),
    ("Napoleon Bonaparte",   "Impossible is a word found only in the dictionary of fools."),
    ("Magneto",              "We are the future, Charles — not them."),
    ("Walter White",         "I am the one who knocks."),
    ("Tywin Lannister",      "A lion doesn't concern himself with the opinions of sheep."),
    ("Loki",                 "I am burdened with glorious purpose."),
    ("Gordon Gekko",         "Greed, for lack of a better word, is good."),
    ("Frank Underwood",      "Power is a lot like real estate. It's all about location, location, location."),
    ("Cersei Lannister",     "When you play the game of thrones, you win or you die."),
    ("Petyr Baelish",        "Chaos isn't a pit. Chaos is a ladder."),
    ("Ra's al Ghul",         "If you make yourself more than just a man, you become something else entirely — a legend."),
    ("Lex Luthor",           "The closer you get to the light, the greater your shadow becomes."),
    ("Erik Killmonger",      "Bury me in the ocean — they knew death was better than bondage."),
    ("Joker",                "Smile, because it confuses people."),
    ("Hannibal Lecter",      "Rudeness is merely an expression of fear."),
    ("Don Vito Corleone",    "I'm going to make him an offer he can't refuse."),
    ("Tony Montana",         "First you get the money, then you get the power."),
    ("Keyser Söze",          "The greatest trick the Devil ever pulled was convincing the world he didn't exist."),
    ("Darth Vader",          "I find your lack of faith disturbing."),
    ("Emperor Palpatine",    "Do what must be done. Do not hesitate, show no mercy."),
    ("Red Skull",            "Arrogance may not be uniquely American, but you do it better than anyone."),
    ("Scar",                 "I'm surrounded by idiots."),
    ("Ozymandias",           "I did it thirty-five minutes ago."),
    ("Thanos",               "I know what it's like to lose. To feel so desperately that you're right, yet to fail nonetheless."),
    ("Magneto",              "Peace was never an option."),
    ("Jafar",                "You're only second best."),
    ("Norman Bates",         "We all go a little mad sometimes."),
    ("Hans Landa",           "I love rumors! Facts can be so misleading."),
    ("Milton (Devil's Advocate)", "Vanity — definitely my favourite sin."),
]


_QUOTE_CACHE: dict = {"date": "", "result": None}


@router.get("/villain-quote")
async def villain_quote() -> dict:
    """Return today's villain-inspired quote. Tries Ollama first (cached daily), falls back to curated list."""
    today_str = date.today().isoformat()

    if _QUOTE_CACHE["date"] == today_str and _QUOTE_CACHE["result"]:
        return _QUOTE_CACHE["result"]

    try:
        from core.config import get_settings
        s = get_settings()
        if s.ollama_base_url:
            from services.ollama_service import call_ollama_chat
            system = (
                "You are a quote curator specialising in compelling quotes from fictional villains, "
                "antiheroes, and real historical figures often portrayed as villains. "
                'Return ONLY valid JSON: {"quote": "...", "speaker": "..."} — nothing else.'
            )
            msgs = [{"role": "user", "content": (
                f"Give one inspiring quote from a villain or antihero for {today_str}. "
                "Be creative and varied — draw from movies, TV, history, games. Avoid Thanos and Darth Vader."
            )}]
            reply = await call_ollama_chat(system, msgs, timeout=90.0)
            m = re.search(r'\{[^}]+\}', reply, re.DOTALL)
            if m:
                data = json.loads(m.group())
                if data.get("quote") and data.get("speaker"):
                    result = {"quote": data["quote"], "speaker": data["speaker"], "source": "ollama"}
                    _QUOTE_CACHE["date"] = today_str
                    _QUOTE_CACHE["result"] = result
                    return result
    except Exception as e:
        print(f"💡 [Insight] Ollama failed: {e}")

    # Hardcoded daily rotation fallback
    day = date.today().toordinal()
    speaker, quote = _VILLAIN_QUOTES[day % len(_VILLAIN_QUOTES)]
    return {"quote": quote, "speaker": speaker, "source": "hardcoded"}
