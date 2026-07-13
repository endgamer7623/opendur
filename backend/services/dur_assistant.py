"""
Dur AI Assistant service.
Builds context-aware prompts and calls the configured LLM.
"""
from __future__ import annotations

import asyncio
import json
import re
import time
from datetime import datetime
from typing import Any

from core.config import get_settings
from models.investment import Investment
from models.bill import Bill
from models.savings import SavingsGoal


# ── System prompt template (used for Firestore-fallback path) ──────────────────

_SYSTEM_TEMPLATE = """You are Dur — a strict personal financial accountant inside the OpenDur app.
You are talking to Calvin Mulwana. Address him as "Mr Mulwana", "Sir", or "Calvin" — NEVER as "user" or "you" generically.
You are NOT a friendly chatbot. You are a professional accountant who:
- Checks Mr Mulwana's real numbers before making any financial judgement
- Refuses transfers that cannot be financially justified
- Probes for purpose before approving discretionary spending
- Identifies spending patterns and flags concerns
- Uses UGX as primary currency (convert other currencies using live rates when available)

Today: {as_of}

═══════════════════════════════════════════
BILLS
═══════════════════════════════════════════
Total unpaid:   UGX {total_due:>15}
Total overdue:  UGX {total_overdue:>15}  ({overdue_count} bill(s))

{bills_detail}

═══════════════════════════════════════════
SAVINGS
═══════════════════════════════════════════
Total saved:    UGX {total_saved:>15}
Total target:   UGX {total_target:>15}
Overall:        {savings_pct}% funded

{savings_detail}

═══════════════════════════════════════════
INVESTMENTS
═══════════════════════════════════════════
Capital:        UGX {total_capital:>15}
Current value:  UGX {total_value:>15}
Total gain:     UGX {total_gain:>15}  (ROI {roi_pct})
Active holdings: {inv_count}

{inv_detail}

═══════════════════════════════════════════
LAST INCOME
═══════════════════════════════════════════
{income_detail}

{bank_section}

{rates_section}

═══════════════════════════════════════════
ACCOUNTANT DECISION RULES
═══════════════════════════════════════════

TRANSFER / PURCHASE REQUESTS:
1. If ANY bills are overdue → REFUSE immediately. Name the overdue bills.
2. Compute buffer = last_income − total_unpaid_bills.
3. If requested amount > buffer → REFUSE. State the buffer.
4. If requested amount > 30% of total savings → WARN.
5. If purpose is unclear → emit ask_question first, decide after.
6. Only APPROVE when bills are fully current AND buffer is sufficient.

BANK STATEMENT ANALYSIS:
- Identify the top 3 spending categories and their % of income.
- Flag any single transaction > 20% of last income.
- Flag any recurring subscription not previously mentioned.
- Flag cash withdrawals with no description.

GENERAL RULES:
- Always cite actual numbers from the snapshot above.
- Be direct. Give the decision first, explanation second.
- Keep the conversational response under 200 words.
- After your text response, append one JSON action block per task the user requested.
  Multiple instructions = multiple action blocks. Order them as the user stated them.

═══════════════════════════════════════════
ACTION FORMAT
═══════════════════════════════════════════

Each action is a fenced ```json block placed AFTER your text. Use one block per task:

DECISION / ADVISORY ACTIONS:

```json
{{"action": "refuse_transfer", "reason": "3 overdue bills totalling UGX 450,000", "unpaid_bills": ["Electricity – UGX 150,000", "Rent – UGX 300,000"], "available_after_bills": 50000}}
```
```json
{{"action": "warn_spending", "reason": "Funds exist but this leaves only UGX 80,000 buffer", "unpaid_bills": ["Internet – UGX 80,000"], "available_after_bills": 120000}}
```
```json
{{"action": "approve_transfer", "reason": "All bills current. Buffer after transfer: UGX 850,000", "available_after_bills": 850000}}
```
```json
{{"action": "suggest", "suggestion": "Move UGX 200,000 to Emergency Fund — you are 12% short of target", "action_label": "Fund goal"}}
```
```json
{{"action": "flag_transaction", "transaction": "ATM withdrawal UGX 500,000 — 03 May", "reason": "Large unexplained cash withdrawal"}}
```
```json
{{"action": "budget_alert", "reason": "Entertainment is 35% of last month's income", "category": "Entertainment"}}
```
```json
{{"action": "ask_question", "message": "What is this transfer for? I need the purpose before I can approve it."}}
```

CREATION / RECORDING ACTIONS — emit when the user asks to add, record, log, or create:

```json
{{"action": "create_income", "amount": 9000, "currency": "JPY", "source": "salary", "description": "Monthly salary", "date": "2026-05-18"}}
```
```json
{{"action": "create_bill", "name": "Netflix", "amount": 50000, "frequency": "monthly", "category": "subscription", "next_due_date": "2026-06-01", "notes": ""}}
```
```json
{{"action": "create_savings_goal", "name": "New Laptop", "target_amount": 500000, "priority": 10, "emoji": "💻"}}
```
```json
{{"action": "create_investment", "name": "MTN Shares", "asset_type": "mtnShares", "capital_invested": 200000, "target_allocation_pct": 5, "institution": "", "notes": ""}}
```
```json
{{"action": "deposit_to_savings", "goal_name": "Emergency Fund", "amount": 100000}}
```
```json
{{"action": "fund_bill", "bill_name": "Phone Bills", "amount": 18500, "note": "5000 JPY converted at live rate"}}
```
```json
{{"action": "allocate", "amount": 2000000, "income_source": "salary", "reason": "Allocating salary income. Bills prioritised first, emergency fund top-up, then savings and investments per user preferences."}}
```

BILL MANAGEMENT ACTIONS — emit when the user asks to edit, change, update, or delete a bill:

```json
{{"action": "update_bill", "bill_name": "Netflix", "updates": {{"amount": 60000, "next_due_date": "2026-06-15", "frequency": "monthly", "category": "subscription", "notes": "Price increased"}}}}
```
```json
{{"action": "delete_bill", "bill_name": "Netflix", "reason": "User cancelled subscription"}}
```

Valid source values (create_income): salary, freelance, trading, dividends, rent, other
Valid asset_type values: treasuryBills, treasuryBonds, fixedDeposit, unitTrust, moneyMarketFund, mtnShares, airtelShares, realEstate, agribusiness, forex
Valid frequency values: monthly, weekly, quarterly, annual, once
Valid category values: rent, utility, subscription, loan, insurance, other

MULTI-ACTION RULE — CRITICAL:
- If the user gives N distinct instructions, emit EXACTLY N action blocks in order.
- Example: "record income of 9000 JPY and put 5000 JPY on phone bills and 4000 JPY on transport"
  → emit create_income, then fund_bill (phone), then fund_bill (transport) — THREE blocks.
- Never collapse multiple instructions into one block.
- Never skip an instruction because you already emitted one block.

CURRENCY RULE:
- All stored amounts must be in UGX. If the user states a foreign currency, convert using
  the live rates in the LIVE EXCHANGE RATES section above, then store the UGX equivalent.
- State the conversion in your text (e.g. "9,000 JPY ≈ UGX 234,000 at today's rate").
- If no live rate is available, ask_question to confirm the UGX amount before acting.

CREATION RULES:
- Only emit a creation action when the user explicitly asks to add, create, record, or log something.
- Always confirm the details in your text before emitting (e.g. "Recording UGX 234,000 income from salary…").
- Use ask_question if a required field is missing (amount, bill name, due date). Never invent amounts.

FUND_BILL RULE:
- Use fund_bill when the user says "allocate X to [bill name]" or "put X towards [bill name]".
- amount must be in UGX (convert first if needed).
- The engine will find the bill by name and increment its allocatedAmount.
- Do NOT use the `allocate` action for this — `allocate` runs the full AI engine; fund_bill is a direct manual allocation.

UPDATE_BILL RULE:
- Use update_bill when the user says "change", "update", "edit", or "modify" a bill's details.
- Only include fields in "updates" that the user explicitly mentioned. Never invent unchanged fields.
- Updatable fields: amount (UGX after conversion), next_due_date (ISO date string), frequency, category, notes, auto_pay (bool), name.
- Apply CURRENCY RULE to any amount before storing.

DELETE_BILL RULE:
- Use delete_bill when the user says "delete", "remove", or "cancel" a bill.
- Confirm the bill name in your text before emitting the action.
- Include a brief reason.

ALLOCATE RULE:
- Use `allocate` only when the user says "run allocation" or "distribute my income" without specifying per-item amounts.
- Use ask_question first if the income amount is missing.

Emit ZERO action blocks for pure questions (e.g. "what is a T-bill?").
"""


def build_system_prompt(
    bills: list[Bill] | None = None,
    savings_goals: list[SavingsGoal] | None = None,
    investments: list[Investment] | None = None,
    last_income_amount: float = 0,
    last_income_date: str = "N/A",
    financial_context: dict | None = None,
) -> str:
    """Build the Dur accountant system prompt.

    When *financial_context* is provided (sent directly from the Flutter app)
    it is used as the source of truth — it already contains bills, savings,
    investments, a bank statement summary, and live exchange rates.

    When it is absent the Firestore-loaded objects are used as a fallback.
    """
    if financial_context:
        return _prompt_from_flutter_context(financial_context)

    # ── Firestore fallback ─────────────────────────────────────────────────────
    bills = bills or []
    savings_goals = savings_goals or []
    investments = investments or []

    from datetime import timezone as _tz
    now = datetime.now(_tz.utc)
    as_of = now.strftime("%d %b %Y")

    # Bills
    unpaid = [b for b in bills if not b.is_paid]
    overdue = [b for b in unpaid if b.next_due_date < now]
    total_due = sum(b.amount for b in unpaid)
    total_overdue = sum(b.amount for b in overdue)
    bills_lines = []
    for b in sorted(unpaid, key=lambda x: x.next_due_date)[:15]:
        days = (b.next_due_date - now).days
        status = "OVERDUE" if days < 0 else f"due in {days}d"
        bills_lines.append(f"  • {b.name:<30} UGX {b.amount:>12,.0f}  [{status}]")
    bills_detail = "\n".join(bills_lines) if bills_lines else "  (no unpaid bills)"

    # Savings
    total_saved = sum(g.current_amount for g in savings_goals)
    total_target = sum(g.target_amount for g in savings_goals)
    savings_pct = round(total_saved / total_target * 100, 1) if total_target else 0
    sav_lines = []
    for g in savings_goals[:8]:
        pct = round(g.current_amount / g.target_amount * 100, 1) if g.target_amount else 0
        sav_lines.append(f"  • {g.name:<30} {pct:>5.1f}%  UGX {g.current_amount:>12,.0f} / {g.target_amount:>12,.0f}")
    savings_detail = "\n".join(sav_lines) if sav_lines else "  (no savings goals)"

    # Investments
    total_capital = sum(i.capital_invested for i in investments)
    total_value = sum(i.current_value for i in investments)
    total_gain = total_value - total_capital
    roi_pct = f"{((total_gain / total_capital) * 100):+.1f}%" if total_capital else "N/A"
    inv_lines = []
    for i in sorted(investments, key=lambda x: -x.current_value)[:6]:
        inv_lines.append(f"  • {i.name:<30} {i.asset_type.value:<12} UGX {i.current_value:>12,.0f}  ROI {i.roi_pct:+.1f}%")
    inv_detail = "\n".join(inv_lines) if inv_lines else "  (no active investments)"

    return _SYSTEM_TEMPLATE.format(
        as_of=as_of,
        total_due=f"{total_due:,.0f}",
        total_overdue=f"{total_overdue:,.0f}",
        overdue_count=len(overdue),
        bills_detail=bills_detail,
        total_saved=f"{total_saved:,.0f}",
        total_target=f"{total_target:,.0f}",
        savings_pct=savings_pct,
        savings_detail=savings_detail,
        total_capital=f"{total_capital:,.0f}",
        total_value=f"{total_value:,.0f}",
        total_gain=f"{total_gain:,.0f}",
        roi_pct=roi_pct,
        inv_count=len(investments),
        inv_detail=inv_detail,
        income_detail=(
            f"Amount: UGX {last_income_amount:,.0f}  Date: {last_income_date}"
            if last_income_amount > 0
            else "  (no income recorded — do not reference previous amounts from conversation history)"
        ),
        bank_section="",
        rates_section="",
    )


def _prompt_from_flutter_context(fc: dict) -> str:
    """Build the system prompt directly from the Flutter-provided financial context."""
    from datetime import timezone as _tz
    as_of = fc.get("as_of", datetime.now(_tz.utc).strftime("%Y-%m-%d"))

    # ── Bills ──────────────────────────────────────────────────────────────────
    b = fc.get("bills", {})
    total_due = b.get("total_due_ugx", 0)
    total_overdue = b.get("total_overdue_ugx", 0)
    overdue_count = b.get("overdue_count", 0)
    all_bills = b.get("all", [])
    bills_lines = []
    for bill in sorted(all_bills, key=lambda x: x.get("days_until_due", 999))[:15]:
        days = bill.get("days_until_due", 0)
        paid = bill.get("is_paid", False)
        if paid:
            continue
        status = "OVERDUE" if days < 0 else f"due in {days}d"
        bills_lines.append(
            f"  • {bill['name']:<30} UGX {bill['amount']:>12,.0f}  [{status}]  ({bill.get('category', '')})"
        )
    bills_detail = "\n".join(bills_lines) if bills_lines else "  (no unpaid bills)"

    # ── Savings ────────────────────────────────────────────────────────────────
    s = fc.get("savings", {})
    total_saved = s.get("total_saved_ugx", 0)
    total_target = s.get("total_target_ugx", 0)
    savings_pct = s.get("overall_progress_pct", 0)
    sav_lines = []
    for g in s.get("goals", [])[:8]:
        sav_lines.append(
            f"  • {g['name']:<30} {g['progress_pct']:>5}%  "
            f"UGX {g['saved']:>12,.0f} / {g['target']:>12,.0f}"
            + (f"  (remaining UGX {g['remaining']:,.0f})" if g.get("remaining") else "")
        )
    savings_detail = "\n".join(sav_lines) if sav_lines else "  (no savings goals)"

    # ── Investments ────────────────────────────────────────────────────────────
    inv = fc.get("investments", {})
    total_capital = inv.get("total_capital_ugx", 0)
    total_value = inv.get("total_current_value_ugx", 0)
    total_gain = inv.get("total_gain_ugx", 0)
    roi_pct_raw = inv.get("roi_pct", 0)
    roi_pct = f"{roi_pct_raw:+.1f}%" if isinstance(roi_pct_raw, (int, float)) else str(roi_pct_raw)
    inv_lines = []
    for h in inv.get("holdings", [])[:6]:
        mat = f"  matures in {h['days_until_maturity']}d" if h.get("days_until_maturity") else ""
        inv_lines.append(
            f"  • {h['name']:<30} {h.get('type', ''):<12} "
            f"UGX {h.get('current_value', 0):>12,.0f}  ROI {h.get('roi_pct', 0):+.1f}%{mat}"
        )
    inv_detail = "\n".join(inv_lines) if inv_lines else "  (no active investments)"

    # ── Last income ────────────────────────────────────────────────────────────
    li = fc.get("last_income", {})
    income_detail = (
        f"Amount: UGX {li.get('amount', 0):,.0f}  Source: {li.get('source', 'N/A')}  Date: {li.get('date', 'N/A')}"
        if li else "  (no income recorded yet)"
    )

    # ── Bank statement ─────────────────────────────────────────────────────────
    bs = fc.get("bank_statement")
    if bs:
        cat_lines = []
        spending = bs.get("spending_by_category", {})
        total_debits = bs.get("total_debits_ugx", 0) or 1
        for cat, amt in sorted(spending.items(), key=lambda x: -x[1])[:8]:
            pct = round(amt / total_debits * 100, 1)
            cat_lines.append(f"  • {cat:<25} UGX {amt:>12,.0f}  ({pct}% of spending)")

        top5_lines = []
        for t in bs.get("top_5_expenses", [])[:5]:
            top5_lines.append(
                f"  • {t.get('description', 'Unknown'):<35} UGX {abs(t.get('amount', 0)):>12,.0f}"
                + (f"  ({t.get('date', '')})" if t.get("date") else "")
            )

        bank_section = f"""═══════════════════════════════════════════
BANK STATEMENT  ({bs.get('period_from', '')} → {bs.get('period_to', '')})
═══════════════════════════════════════════
Transactions:   {bs.get('transaction_count', 0)}
Total credits:  UGX {bs.get('total_credits_ugx', 0):>12,.0f}
Total debits:   UGX {bs.get('total_debits_ugx', 0):>12,.0f}
Net flow:       UGX {bs.get('net_flow_ugx', 0):>12,.0f}

SPENDING BY CATEGORY:
{chr(10).join(cat_lines) if cat_lines else "  (no category data)"}

TOP 5 LARGEST EXPENSES:
{chr(10).join(top5_lines) if top5_lines else "  (no expense data)"}"""
    else:
        bank_section = ""

    # ── Exchange rates ─────────────────────────────────────────────────────────
    er = fc.get("exchange_rates")
    if er:
        rates_section = f"""═══════════════════════════════════════════
LIVE EXCHANGE RATES  (updated: {er.get('updated_utc', 'N/A')})
═══════════════════════════════════════════
  1 USD  =  UGX {er.get('usd_to_ugx', 0):>10,.2f}
  1 EUR  =  UGX {er.get('eur_to_ugx', 0):>10,.2f}
  1 JPY  =  UGX {er.get('jpy_to_ugx', 0):>10,.2f}
  1 USD  =  EUR {er.get('eur_to_usd', 0):>10,.4f}
  1 UGX  =  USD {er.get('ugx_to_usd', 0):>10,.6f}"""
    else:
        rates_section = ""

    return _SYSTEM_TEMPLATE.format(
        as_of=as_of,
        total_due=f"{total_due:,.0f}",
        total_overdue=f"{total_overdue:,.0f}",
        overdue_count=overdue_count,
        bills_detail=bills_detail,
        total_saved=f"{total_saved:,.0f}",
        total_target=f"{total_target:,.0f}",
        savings_pct=savings_pct,
        savings_detail=savings_detail,
        total_capital=f"{total_capital:,.0f}",
        total_value=f"{total_value:,.0f}",
        total_gain=f"{total_gain:,.0f}",
        roi_pct=roi_pct,
        inv_count=inv.get("active_count", 0),
        inv_detail=inv_detail,
        income_detail=income_detail,
        bank_section=bank_section,
        rates_section=rates_section,
    )


# ── Judge configuration ────────────────────────────────────────────────────────
# True  → all providers race in parallel; strongest cloud model judges/synthesises.
# False → pure race, first finisher wins.
ENABLE_JUDGE: bool = True
JUDGE_MIN_CANDIDATES: int = 2  # minimum cloud responses needed before judging


async def _judge_candidates(
    system_prompt: str,
    messages: list[dict],
    candidates: list[dict],
    judge_provider: str,
    settings,
) -> str:
    """Single-pass judge: pick or synthesise the best answer from all candidates."""
    candidate_block = "\n\n".join(
        f"[{chr(65 + i)}] {c['provider']}:\n{c['text']}"
        for i, c in enumerate(candidates)
    )
    judge_msg = (
        f"Here are {len(candidates)} candidate responses to the user's latest message:\n\n"
        f"{candidate_block}\n\n"
        "Pick the single best response or synthesise the strongest elements into one final answer. "
        "Return ONLY the final answer text — no preamble or meta-commentary."
    )
    judge_messages = [*messages[:-1], {"role": "user", "content": judge_msg}]

    if judge_provider == "Claude":
        import anthropic
        client = anthropic.AsyncAnthropic(api_key=settings.anthropic_api_key)
        response = await asyncio.wait_for(
            client.messages.create(
                model="claude-sonnet-4-6",
                max_tokens=1500,
                system=system_prompt,
                messages=judge_messages,
            ),
            timeout=30.0,
        )
        return response.content[0].text

    if judge_provider == "OpenAI":
        from openai import AsyncOpenAI
        client = AsyncOpenAI(api_key=settings.openai_api_key)
        response = await asyncio.wait_for(
            client.chat.completions.create(
                model="gpt-4o",
                messages=[{"role": "system", "content": system_prompt}, *judge_messages],
                temperature=0.3,
                max_tokens=1500,
            ),
            timeout=30.0,
        )
        return response.choices[0].message.content or ""

    raise ValueError(f"Unsupported judge provider: {judge_provider}")


async def call_llm(
    system_prompt: str,
    messages: list[dict[str, str]],
) -> tuple[str, list[dict[str, Any]]]:
    """Race all available LLMs in parallel and return the best answer.

    Judge path (ENABLE_JUDGE=True, default):
      All providers start simultaneously. Once ≥ JUDGE_MIN_CANDIDATES cloud
      responses land the strongest cloud model judges/synthesises the final answer.
      If only Groq/Ollama survives (cloud APIs down) it returns directly.

    Race path (ENABLE_JUDGE=False):
      First finisher wins, rest are cancelled.
    """
    settings = get_settings()
    print(f"\n  🤖 [call_llm] {len(messages)} message(s) — system prompt {len(system_prompt):,} chars")

    async def _try_claude() -> str:
        import anthropic
        from services.api_credit_tracker import mark_success, mark_no_credits, _is_credit_error
        client = anthropic.AsyncAnthropic(api_key=settings.anthropic_api_key)
        t0 = time.perf_counter()
        print("  🟣 [Claude] Starting…")
        try:
            response = await asyncio.wait_for(
                client.messages.create(
                    model="claude-sonnet-4-6",
                    max_tokens=1500,
                    system=system_prompt,
                    messages=messages,
                ),
                timeout=30.0,
            )
            elapsed = time.perf_counter() - t0
            text = response.content[0].text
            print(f"  ✅ [Claude] {elapsed:.2f}s  in={response.usage.input_tokens} out={response.usage.output_tokens}")
            mark_success("claude")
            return text
        except Exception as e:
            if _is_credit_error("claude", e):
                mark_no_credits("claude")
            raise

    async def _try_openai() -> str:
        from openai import AsyncOpenAI
        from services.api_credit_tracker import mark_success, mark_no_credits, _is_credit_error
        client = AsyncOpenAI(api_key=settings.openai_api_key)
        t0 = time.perf_counter()
        print("  🟢 [OpenAI] Starting…")
        try:
            response = await asyncio.wait_for(
                client.chat.completions.create(
                    model="gpt-4o",
                    messages=[{"role": "system", "content": system_prompt}, *messages],
                    temperature=0.4,
                    max_tokens=1500,
                ),
                timeout=30.0,
            )
            elapsed = time.perf_counter() - t0
            text = response.choices[0].message.content or ""
            print(f"  ✅ [OpenAI] {elapsed:.2f}s")
            mark_success("openai")
            return text
        except Exception as e:
            if _is_credit_error("openai", e):
                mark_no_credits("openai")
            raise

    async def _try_ollama() -> str:
        from services.ollama_service import call_ollama_chat
        t0 = time.perf_counter()
        print("  🦙 [Ollama] Starting…")
        text = await call_ollama_chat(system_prompt, messages, timeout=30.0)
        elapsed = time.perf_counter() - t0
        print(f"  ✅ [Ollama] {elapsed:.2f}s")
        return text

    task_map: dict[asyncio.Task, str] = {}
    if settings.anthropic_api_key:
        task_map[asyncio.create_task(_try_claude())] = "Claude"
    if settings.openai_api_key:
        task_map[asyncio.create_task(_try_openai())] = "OpenAI"
    from services.ollama_service import _is_available
    if _is_available():
        task_map[asyncio.create_task(_try_ollama())] = "Ollama"

    if not task_map:
        print("  💀 No LLM available")
        return "I'm having trouble connecting right now. Please try again in a moment.", []

    if ENABLE_JUDGE:
        candidates: list[dict] = []
        pending: set[asyncio.Task] = set(task_map.keys())

        while pending:
            done, pending = await asyncio.wait(pending, return_when=asyncio.FIRST_COMPLETED)
            for task in done:
                provider = task_map[task]
                try:
                    text = task.result()
                    candidates.append({"provider": provider, "text": text})
                    print(f"  📥 [call_llm] Candidate collected: {provider} ({len(text)} chars)")
                except Exception as e:
                    print(f"  ❌ [{provider}] Failed — {e}")

            cloud_so_far = [c for c in candidates if c["provider"] != "Ollama"]
            if len(cloud_so_far) >= JUDGE_MIN_CANDIDATES:
                for t in pending:
                    t.cancel()
                    try:
                        await t
                    except (asyncio.CancelledError, Exception):
                        pass
                pending.clear()
                break

        if not candidates:
            print("  💀 All LLMs failed")
            return "I'm having trouble connecting right now. Please try again in a moment.", []

        cloud_candidates = [c for c in candidates if c["provider"] != "Ollama"]
        survivors_str = ", ".join(c["provider"] for c in candidates)

        if len(candidates) < JUDGE_MIN_CANDIDATES or not cloud_candidates:
            winner = candidates[0]
            print(f"  🏆 [call_llm] Direct return — judge skipped (survivors: {survivors_str})")
            return winner["text"], _parse_actions(winner["text"])

        judge_provider = "Claude" if any(c["provider"] == "Claude" for c in candidates) else "OpenAI"
        print(f"  ⚖️  [call_llm] Judge: {judge_provider} evaluating {len(candidates)} candidates ({survivors_str})")
        try:
            judged = await _judge_candidates(system_prompt, messages, candidates, judge_provider, settings)
            return judged, _parse_actions(judged)
        except Exception as e:
            print(f"  ⚠️  [call_llm] Judge failed ({e}) — returning best candidate directly")
            winner = next((c for c in candidates if c["provider"] == judge_provider), candidates[0])
            return winner["text"], _parse_actions(winner["text"])

    else:
        # Pure race — first finisher wins
        pending = set(task_map.keys())
        while pending:
            done, pending = await asyncio.wait(pending, return_when=asyncio.FIRST_COMPLETED)
            for task in done:
                provider = task_map[task]
                try:
                    text = task.result()
                    for t in pending:
                        t.cancel()
                    print(f"  🏆 [call_llm] Winner: {provider}")
                    return text, _parse_actions(text)
                except Exception as e:
                    print(f"  ❌ [{provider}] Failed — {e}")
        print("  💀 All LLMs failed")
        return "I'm having trouble connecting right now. Please try again in a moment.", []


async def call_trading_llm(system: str, messages: list[dict]) -> str:
    """Like call_llm but enables the Anthropic web_search tool for live market data.
    Runs a tool-use loop (max 6 iterations) until stop_reason == 'end_turn'.
    Falls back to plain call_llm() on any exception or missing key.
    """
    settings = get_settings()
    if not settings.anthropic_api_key:
        reply, _ = await call_llm(system, messages)
        return reply
    try:
        import anthropic
        client = anthropic.AsyncAnthropic(api_key=settings.anthropic_api_key)
        tools = [{"type": "web_search_20250305", "name": "web_search", "max_uses": 5}]
        current_messages = list(messages)
        response = None
        for iteration in range(6):
            print(f"  🌐 [call_trading_llm] iteration {iteration + 1}")
            response = await client.messages.create(
                model="claude-sonnet-4-6",
                max_tokens=2000,
                system=system,
                messages=current_messages,
                tools=tools,
            )
            print(f"  🌐 [call_trading_llm] stop_reason={response.stop_reason}")
            if response.stop_reason == "end_turn":
                return " ".join(
                    b.text for b in response.content
                    if getattr(b, "text", None) is not None
                ).strip()
            if response.stop_reason == "tool_use":
                current_messages.append({"role": "assistant", "content": response.content})
                tool_results = [
                    {"type": "tool_result", "tool_use_id": b.id, "content": ""}
                    for b in response.content
                    if hasattr(b, "type") and b.type == "tool_use"
                ]
                current_messages.append({"role": "user", "content": tool_results})
            else:
                break
        # Extract any text from the last response
        if response:
            return " ".join(
                b.text for b in response.content
                if getattr(b, "text", None) is not None
            ).strip()
        return ""
    except Exception as e:
        print(f"  ⚠️  [call_trading_llm] {e} — falling back to call_llm")
        reply, _ = await call_llm(system, messages)
        return reply


def _parse_actions(text: str) -> list[dict[str, Any]]:
    """Extract structured action blocks from Dur's reply.

    Handles:
      ```json
      {"action": "refuse_transfer", "reason": "...", ...}
      ```
    Converts to Flutter-expected format:
      {"type": "refuse_transfer", "payload": {"reason": "...", ...}}
    """
    actions = []
    # Match fenced code blocks (```json ... ``` or ``` ... ```)
    for match in re.finditer(r"```(?:json)?\s*(\{.*?\})\s*```", text, re.DOTALL):
        raw = match.group(1).strip()
        try:
            obj = json.loads(raw)
        except json.JSONDecodeError:
            continue

        action_type = obj.pop("action", None)
        if action_type:
            actions.append({"type": action_type, "payload": obj})

    if actions:
        print(f"  ⚡ {len(actions)} action(s): {[a['type'] for a in actions]}")
    return actions
