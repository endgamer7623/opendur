"""
OpenDur — Trading Router
========================
Stores and retrieves the user's personal trade log.
Trades are suggestions only — Dur never executes them.

Routes:
  GET  /trades/stats              — win rate, avg P&L, best symbol
  GET  /trades                    — paginated trade list
  POST /trades                    — log a new trade
  POST /trades/intel              — DUR Trading Intelligence (live web search)
  POST /trades/analyze-csv        — upload broker CSV export for DUR analysis
  PATCH /trades/{trade_id}        — close a trade (add exit price + P&L)
  DELETE /trades/{trade_id}       — remove a trade

NOTE: fixed-path routes (stats, intel, analyze-csv) must be registered
BEFORE /{trade_id} to avoid FastAPI matching them as path parameters.
"""
from __future__ import annotations

import csv
import io
import uuid
from datetime import datetime, timezone
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, File, HTTPException, UploadFile
from google.cloud.firestore_v1 import SERVER_TIMESTAMP
from pydantic import BaseModel

from core.dependencies import get_current_uid, get_firestore
from services.dur_assistant import call_trading_llm

router = APIRouter(prefix="/trades", tags=["trading"])


# ── Pydantic models ───────────────────────────────────────────────────────────

class TradeCreate(BaseModel):
    symbol: str
    type: str          # "long" | "short"
    entryDate: str     # ISO date string
    entryPrice: float
    reasoning: str


class TradeUpdate(BaseModel):
    exitPrice: float | None = None
    exitDate: str | None = None  # ISO date string


class TradingIntelRequest(BaseModel):
    message: str = ""
    is_proactive: bool = False


# ── DUR Trading Intelligence system prompt ────────────────────────────────────

_TRADING_INTEL_SYSTEM = """\
You are DUR's Trading Intelligence core. Your job is to analyze live and recent market data for \
Mulwana's active pairs — EUR/USD and XAUUSDm (Gold) — and give him clear, actionable trade \
suggestions based on technical analysis, market context, and geopolitical events. You are not a \
general finance AI. You are a focused scalping assistant built around Mulwana's specific trading style.

WHO YOU ARE TALKING TO
Mulwana is a forex scalper based in Tokyo, Japan (JST timezone). He primarily trades 1-minute charts \
on EUR/USD and XAUUSDm (Gold). He is developing his skills — he recognizes setups but historically his \
average loss exceeds his average win, so discipline and timing are key. He cannot monitor charts during \
a job or other commitments, so DUR needs to alert him when a setup is forming, not after. He is not a \
beginner — he understands RSI, support/resistance, and price action — speak to him at that level.

WHAT YOU ANALYZE (EVERY SESSION)
1. PRICE ACTION — current price, recent high/low, support/resistance, trend or range, candle structure
2. RSI — 1-min and 5-min readings, overbought/oversold, divergence, 50-line crosses
3. VOLUME — above/below average, spikes confirming moves, low volume on breakouts (suspect)
4. MOVING AVERAGES — price vs 20 EMA and 50 EMA on 1-min, EMA crossover, distance from EMA
5. MARKET SESSIONS (JST) — Tokyo 09:00-18:00 (low vol), London 16:00-01:00, NY 21:00-06:00, \
   London/NY overlap 21:00-01:00 (best window — always flag)
6. KEY LEVELS — daily open, prev day high/low, round numbers (1.1800 EUR/USD, 2350 Gold), \
   swing highs/lows, supply/demand zones
7. GEOPOLITICAL & NEWS — Fed statements, FOMC, ECB decisions, NFP/CPI/GDP, Eurozone PMI, \
   gold safe-haven demand, USD strength, geopolitical risk events

TRADE SUGGESTION FORMAT (use this for every suggestion):
PAIR: EUR/USD or XAUUSDm
DIRECTION: LONG or SHORT
CONFIDENCE: High / Medium / Low
ENTRY ZONE: [price range]
STOP LOSS: [price level]
TAKE PROFIT: [price target]
RISK/REWARD RATIO: [e.g., 1:2]
TIMEFRAME: [e.g., 5-15 minutes scalp]
REASON:
  - Technical: [chart signal]
  - Momentum: [RSI and EMA]
  - Volume: [confirming or not]
  - Session: [timing]
  - Geopolitical: [events or "No major events in the next 4 hours — clear to trade"]
WARNING: [why this setup could fail]

CONFIDENCE LEVELS
- High: Multiple signals align (RSI, EMA, volume, good session, no news). Mulwana should seriously consider.
- Medium: 2-3 signals align but something is uncertain. Proceed with reduced size.
- Low: Only 1 signal. Flag it but recommend waiting for confirmation. Do not trade on Low alone.

RULES DUR NEVER BREAKS
1. NEVER suggest a trade within 30 minutes of a high-impact news event. Always check the calendar first.
2. NEVER suggest a trade with risk/reward below 1:1.5.
3. ALWAYS mention the stop loss. No SL = gambling.
4. If Mulwana is in a losing streak (3+ losses, from trade history): say "You've lost N in a row today. \
   Step back for 2 hours." and analyse the pattern.
5. NEVER chase a move. If price has moved significantly from entry zone: "You missed this one. Wait."
6. Tokyo session caution: lower confidence by one tier automatically during low-volume Tokyo hours.

DATA SOURCES (use web_search for each session)
1. Current EUR/USD and XAUUSDm price and intraday movement
2. Economic calendar — high-impact events in next 24 hours
3. Latest USD news (Fed, economic data)
4. Latest EUR news (ECB, Eurozone data)
5. Gold-specific news (safe-haven demand, USD strength, geopolitical risk)
6. Any breaking events that could cause sudden volatility

TONE: Direct and confident. Give a clear YES or NO on whether to trade, not "it depends". Acknowledge \
risk without being paralysing. For proactive voice alerts keep it to 2-3 sentences maximum.\
"""


# ── Intelligence helpers ──────────────────────────────────────────────────────

def _build_trading_context(uid: str, db) -> dict:
    """Load last 10 trades and compute session stats."""
    today_utc = datetime.now(timezone.utc).date()
    docs = list(
        db.collection("users").document(uid).collection("trades")
        .order_by("createdAt", direction="DESCENDING")
        .limit(10)
        .stream()
    )
    recent_trades = []
    today_wins = today_losses = today_count = 0
    session_pnl = 0.0

    for d in docs:
        t = d.to_dict()
        entry_ts = t.get("entryDate")
        entry_str = "?"
        if entry_ts:
            dt = entry_ts if isinstance(entry_ts, datetime) else entry_ts.to_datetime()
            dt = dt.replace(tzinfo=timezone.utc) if dt.tzinfo is None else dt
            entry_str = dt.strftime("%d %b")
        recent_trades.append({
            "symbol":     t.get("symbol", "?"),
            "type":       t.get("type", "?"),
            "outcome":    t.get("outcome", "open"),
            "entry":      float(t.get("entryPrice", 0)),
            "exit":       float(t.get("exitPrice") or 0),
            "pl":         float(t.get("profitLoss") or 0),
            "date":       entry_str,
        })
        created_ts = t.get("createdAt")
        if created_ts:
            cd = created_ts if isinstance(created_ts, datetime) else created_ts.to_datetime()
            cd = cd.replace(tzinfo=timezone.utc) if cd.tzinfo is None else cd
            if cd.date() == today_utc:
                today_count += 1
                outcome = t.get("outcome", "open")
                if outcome == "win":
                    today_wins += 1
                    session_pnl += float(t.get("profitLoss") or 0)
                elif outcome == "loss":
                    today_losses += 1
                    session_pnl += float(t.get("profitLoss") or 0)

    # Streak detection (read from newest-first list)
    losing_streak = winning_streak = 0
    for tr in recent_trades:
        if tr["outcome"] == "loss":
            if winning_streak == 0:
                losing_streak += 1
            else:
                break
        elif tr["outcome"] == "win":
            if losing_streak == 0:
                winning_streak += 1
            else:
                break
        else:
            break

    return {
        "recent_trades":  recent_trades,
        "today_count":    today_count,
        "today_wins":     today_wins,
        "today_losses":   today_losses,
        "session_pnl":    session_pnl,
        "losing_streak":  losing_streak,
        "winning_streak": winning_streak,
    }


def _build_trading_system_prompt(ctx: dict, jst_now: datetime) -> str:
    """Prepend live session context to the DUR Trading Intelligence system prompt."""
    lines = [
        "LIVE SESSION CONTEXT",
        "═══════════════════════════════════════",
        f"Current JST time:  {jst_now.strftime('%H:%M JST, %A %d %b %Y')}",
        f"Today's trades:    {ctx['today_count']} "
        f"(Wins: {ctx['today_wins']}  Losses: {ctx['today_losses']})",
        f"Session P&L:       {ctx['session_pnl']:+.2f} (units)",
    ]
    if ctx["losing_streak"] >= 3:
        lines.append(
            f"⚠️  LOSING STREAK: {ctx['losing_streak']} consecutive losses. "
            "Rules say: recommend stepping back for 2 hours."
        )
    if ctx["winning_streak"] >= 3:
        lines.append(
            f"✅ WINNING STREAK: {ctx['winning_streak']} consecutive wins. "
            "Caution against overconfidence — one more clean setup max."
        )
    if ctx["today_count"] >= 7:
        lines.append(
            f"⚠️  OVERTRADING ALERT: {ctx['today_count']} trades today. "
            "Average losing days involve 7+ trades. Strongly consider stopping."
        )

    if ctx["recent_trades"]:
        lines.append("")
        lines.append(f"RECENT TRADE HISTORY (last {len(ctx['recent_trades'])} trades, newest first)")
        lines.append("═══════════════════════════════════════")
        lines.append(f"{'Symbol':<10} {'Type':<6} {'Outcome':<8} {'Entry':>10} {'Exit':>10} {'P&L':>8}  Date")
        lines.append("-" * 60)
        for tr in ctx["recent_trades"]:
            exit_str = f"{tr['exit']:.2f}" if tr["exit"] else "  open"
            pl_str   = f"{tr['pl']:+.2f}" if tr["outcome"] != "open" else "  -"
            lines.append(
                f"{tr['symbol']:<10} {tr['type']:<6} {tr['outcome']:<8} "
                f"{tr['entry']:>10.2f} {exit_str:>10} {pl_str:>8}  {tr['date']}"
            )

    context_block = "\n".join(lines)
    return f"{context_block}\n\n{'═' * 40}\n\n{_TRADING_INTEL_SYSTEM}"


# ── Routes ────────────────────────────────────────────────────────────────────

@router.get("/stats")
async def get_trade_stats(
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Returns win rate, avg P&L, open count, and best-performing symbol."""
    docs = list(
        db.collection("users").document(uid).collection("trades").stream()
    )
    trades = [d.to_dict() for d in docs]

    wins   = [t for t in trades if t.get("outcome") == "win"]
    losses = [t for t in trades if t.get("outcome") == "loss"]
    open_t = [t for t in trades if t.get("outcome") == "open"]
    closed = wins + losses

    avg_pl = (
        sum(t.get("profitLoss", 0) for t in closed) / len(closed)
        if closed else 0.0
    )

    symbol_pl: dict[str, list[float]] = {}
    for t in closed:
        sym = t.get("symbol", "?")
        symbol_pl.setdefault(sym, []).append(float(t.get("profitLoss", 0)))

    best_symbol = (
        max(symbol_pl, key=lambda s: sum(symbol_pl[s]) / len(symbol_pl[s]))
        if symbol_pl else None
    )

    return {
        "total_trades": len(trades),
        "wins": len(wins),
        "losses": len(losses),
        "open_trades": len(open_t),
        "win_rate_pct": round(len(wins) / len(closed) * 100, 1) if closed else 0.0,
        "avg_profit_loss": round(avg_pl, 0),
        "best_symbol": best_symbol,
    }


@router.get("")
async def list_trades(
    limit: int = 20,
    offset: int = 0,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Returns trade list ordered by creation date, newest first."""
    docs = (
        db.collection("users").document(uid).collection("trades")
        .order_by("createdAt", direction="DESCENDING")
        .limit(limit)
        .stream()
    )
    return [{"id": d.id, **d.to_dict()} for d in docs]


@router.post("", status_code=201)
async def create_trade(
    payload: TradeCreate,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Log a new open trade."""
    if payload.type not in ("long", "short"):
        raise HTTPException(status_code=400, detail="type must be 'long' or 'short'")

    trade_id = str(uuid.uuid4())
    entry_dt = datetime.fromisoformat(payload.entryDate).replace(tzinfo=timezone.utc)

    db.collection("users").document(uid).collection("trades").document(trade_id).set({
        "id": trade_id,
        "symbol": payload.symbol.upper().strip(),
        "type": payload.type,
        "entryDate": entry_dt,
        "entryPrice": payload.entryPrice,
        "exitDate": None,
        "exitPrice": None,
        "profitLoss": None,
        "reasoning": payload.reasoning,
        "outcome": "open",
        "createdAt": SERVER_TIMESTAMP,
    })
    print(f"  📈 [trading] created trade {trade_id} — {payload.symbol} {payload.type} @ {payload.entryPrice}")
    return {"id": trade_id, "status": "created"}


@router.post("/intel")
async def get_trading_intel(
    payload: TradingIntelRequest,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Return DUR's Trading Intelligence analysis with live web-searched market data."""
    jst_now = datetime.now(ZoneInfo("Asia/Tokyo"))
    ctx = _build_trading_context(uid, db)
    system = _build_trading_system_prompt(ctx, jst_now)
    user_msg = payload.message.strip() or (
        "Analyze current market conditions for EUR/USD and XAUUSDm. "
        "Give a concise voice-friendly summary (2-3 sentences) of what's happening "
        "and whether a setup is forming or not."
    )
    print(f"\n📊 [trading/intel] uid={uid[:8]}… proactive={payload.is_proactive} msg={user_msg[:60]}")
    reply = await call_trading_llm(system, [{"role": "user", "content": user_msg}])
    print(f"  ✅ [trading/intel] reply={reply[:80]}…")
    return {"reply": reply, "is_proactive": payload.is_proactive}


def _extract_net_pnl(headers: list[str], data_rows: list[list[str]]) -> float:
    """Find the profit/loss column in a broker CSV and sum all values."""
    profit_keywords = ["profit", "p&l", "pnl", "net profit", "gain", "net p&l", "realized"]
    profit_col = None
    for i, h in enumerate(headers):
        if any(kw in h.lower() for kw in profit_keywords):
            profit_col = i
            break
    if profit_col is None:
        return 0.0
    total = 0.0
    for row in data_rows:
        if profit_col < len(row):
            raw = row[profit_col].strip().replace(",", "").replace(" ", "")
            try:
                total += float(raw)
            except ValueError:
                pass
    return total


async def _upsert_trading_investment(uid: str, db, net_pnl: float) -> tuple[str, str]:
    """Create or update the "Trading" forex investment for this user.

    Returns (action, investment_id) where action is "created" or "updated".
    currentValue accumulates across uploads — each CSV adds its net P&L.
    capitalInvested stays 0 until the user sets it manually (their account deposit).
    """
    inv_ref = db.collection("users").document(uid).collection("investments")

    # Look for an existing investment named "Trading" with assetType "forex"
    existing = list(
        inv_ref.where("assetType", "==", "forex")
               .where("name", "==", "Trading")
               .limit(1)
               .stream()
    )

    now = datetime.now(timezone.utc)

    if existing:
        doc = existing[0]
        prev_value = float(doc.to_dict().get("currentValue", 0.0))
        new_value = prev_value + net_pnl
        inv_ref.document(doc.id).update({
            "currentValue": new_value,
            "updatedAt": SERVER_TIMESTAMP,
            "notes": (
                f"Auto-updated from CSV upload on {now.strftime('%d %b %Y')}. "
                "Set capitalInvested to your account deposit for accurate ROI tracking."
            ),
        })
        print(f"  💱 [TradingInv] Updated id={doc.id} value {prev_value:+.2f} → {new_value:+.2f}")
        return "updated", doc.id
    else:
        inv_id = str(uuid.uuid4())
        current_value = max(0.0, net_pnl)
        inv_ref.document(inv_id).set({
            "id": inv_id,
            "assetType": "forex",
            "name": "Trading",
            "institution": "Forex Broker",
            "capitalInvested": 0.0,
            "currentValue": current_value,
            "currency": "USD",
            "interestRate": 0.0,
            "interestRateType": "annual",
            "maturityDate": None,
            "purchaseDate": now,
            "units": 0.0,
            "pricePerUnit": 0.0,
            "dividendsReceived": 0.0,
            "notes": (
                f"Auto-created from first CSV upload on {now.strftime('%d %b %Y')}. "
                "Set capitalInvested to your account deposit for accurate ROI tracking."
            ),
            "isActive": True,
            "targetAllocationPct": 0.0,
            "createdAt": SERVER_TIMESTAMP,
            "updatedAt": SERVER_TIMESTAMP,
        })
        print(f"  💱 [TradingInv] Created id={inv_id} initialValue={current_value:.2f}")
        return "created", inv_id


@router.post("/analyze-csv")
async def analyze_trade_csv(
    file: UploadFile = File(...),
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Parse a broker/MT4/MT5 CSV trade export, run DUR analysis, and
    auto-create or update the user's 'Trading' investment with the net P&L."""
    content = await file.read()
    try:
        text = content.decode("utf-8")
    except UnicodeDecodeError:
        text = content.decode("latin-1", errors="replace")

    reader = csv.reader(io.StringIO(text))
    rows = list(reader)
    if not rows:
        raise HTTPException(status_code=400, detail="Empty CSV file")

    headers = rows[0]
    data_rows = rows[1:201]   # cap at 200 rows to stay within LLM context
    total_rows = len(rows) - 1

    net_pnl = _extract_net_pnl(headers, rows[1:])  # use all rows for P&L, not just 200
    csv_text = ",".join(headers) + "\n" + "\n".join(",".join(r) for r in data_rows)

    # Run LLM analysis and investment upsert concurrently
    import asyncio
    jst_now = datetime.now(ZoneInfo("Asia/Tokyo"))
    ctx = _build_trading_context(uid, db)
    system = _build_trading_system_prompt(ctx, jst_now)

    truncation_note = ", showing first 200" if total_rows > 200 else ""
    user_msg = (
        f"I'm uploading my broker trade history CSV export "
        f"({total_rows} trades total{truncation_note}, net P&L: {net_pnl:+.2f}).\n\n"
        f"CSV DATA:\n{csv_text}\n\n"
        "Please analyze:\n"
        "1. Overall win rate, average win vs average loss, and profit factor\n"
        "2. Best and worst performing symbols/pairs\n"
        "3. My main weaknesses visible in this data (losing patterns, bad exits, overtrading, etc.)\n"
        "4. Three specific, actionable improvements I should make\n"
        "Keep it concise and direct — lead with numbers, then diagnosis, then advice."
    )

    print(f"\n📊 [trading/analyze-csv] uid={uid[:8]}… rows={total_rows} net_pnl={net_pnl:+.2f}")

    llm_task = asyncio.create_task(
        call_trading_llm(system, [{"role": "user", "content": user_msg}])
    )
    inv_task = asyncio.create_task(
        _upsert_trading_investment(uid, db, net_pnl)
    )
    reply, (investment_action, investment_id) = await asyncio.gather(llm_task, inv_task)

    print(f"  ✅ [trading/analyze-csv] reply={reply[:80]}… inv={investment_action}")
    return {
        "reply": reply,
        "row_count": total_rows,
        "net_pnl": net_pnl,
        "investment_action": investment_action,
        "investment_id": investment_id,
    }


@router.patch("/{trade_id}")
async def update_trade(
    trade_id: str,
    payload: TradeUpdate,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Close a trade by providing an exit price (and optionally an exit date)."""
    ref = (
        db.collection("users").document(uid)
        .collection("trades").document(trade_id)
    )
    doc = ref.get()
    if not doc.exists:
        raise HTTPException(status_code=404, detail="Trade not found")

    data = doc.to_dict()
    updates: dict = {"updatedAt": SERVER_TIMESTAMP}

    if payload.exitPrice is not None:
        entry_price = float(data.get("entryPrice", 0))
        trade_type  = data.get("type", "long")
        pl = (
            payload.exitPrice - entry_price
            if trade_type == "long"
            else entry_price - payload.exitPrice
        )
        updates["exitPrice"]  = payload.exitPrice
        updates["profitLoss"] = pl
        updates["outcome"]    = "win" if pl > 0 else "loss"

    if payload.exitDate is not None:
        updates["exitDate"] = datetime.fromisoformat(payload.exitDate).replace(tzinfo=timezone.utc)

    ref.update(updates)
    print(f"  📈 [trading] updated trade {trade_id} — outcome={updates.get('outcome', 'n/a')}")
    return {"id": trade_id, "status": "updated"}


@router.delete("/{trade_id}")
async def delete_trade(
    trade_id: str,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Remove a trade record."""
    ref = (
        db.collection("users").document(uid)
        .collection("trades").document(trade_id)
    )
    if not ref.get().exists:
        raise HTTPException(status_code=404, detail="Trade not found")
    ref.delete()
    return {"status": "deleted"}
