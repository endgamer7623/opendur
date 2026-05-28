"""
OpenDur — LLM Allocation Decision models + system prompt.
These are the Pydantic models that the LLM must return as JSON,
and the system prompt that tells the LLM how to reason.
"""
from __future__ import annotations

from typing import Literal, Optional, Union
from pydantic import BaseModel, field_validator


# ── Pydantic models ───────────────────────────────────────────────────────────

class BillAllocationDecision(BaseModel):
    bill_id: str
    bill_name: str
    amount: float               # UGX allocated to this bill this cycle
    bill_amount: float          # full bill amount (for Flutter progress display)
    new_allocated_total: float  # allocated_amount + amount
    progress_pct: float         # new_allocated_total / bill_amount * 100
    is_fully_funded: bool
    reason: str                 # LLM's reasoning for this specific decision


class SavingsAllocationDecision(BaseModel):
    container_id: str
    container_name: str
    amount: float
    new_total: float
    target: float = 0.0
    progress_pct: float = 0.0
    reason: str

    @field_validator("target", "progress_pct", mode="before")
    @classmethod
    def coerce_none_to_zero(cls, v):
        if v is None:
            return 0.0
        return v


class InvestmentSuggestionDecision(BaseModel):
    asset_id: str
    asset_name: str
    asset_type: str
    asset_group: str            # "lock_until_maturity" | "toppable" | "ongoing_cashflow"
    amount: float
    action: Literal["add_to_buffer", "top_up", "cashflow_injection", "buy", "cashflow"]
    new_buffer_total: float     # for add_to_buffer: updated buffer balance; 0 otherwise
    user_action_required: str = ""  # plain English: what the user should physically do
    reason: str

    @field_validator("user_action_required", mode="before")
    @classmethod
    def coerce_bool_to_str(cls, v):
        if isinstance(v, bool):
            return "User action required." if v else ""
        if v is None:
            return ""
        return str(v)

    @field_validator("new_buffer_total", mode="before")
    @classmethod
    def coerce_none_buffer(cls, v):
        if v is None:
            return 0.0
        return v


class AllocationDecision(BaseModel):
    # Summary
    total_income: float
    total_allocated: float
    unallocated: float

    # Decisions
    bills: list[BillAllocationDecision]
    savings: list[SavingsAllocationDecision]
    investments: list[InvestmentSuggestionDecision]
    reserve_amount: float       # amount added to hidden reserve buffer this cycle
    new_reserve_total: float    # updated reserve balance

    # Intelligence
    reasoning: str              # LLM's full reasoning paragraph (shown in app)
    ai_message: str             # Short friendly summary (1-2 sentences, shown on result screen)
    warnings: list[str]         # Any concerns: underfunded bills, emergency mode, etc.

    # Status
    status: Literal[
        "ok",
        "underfunded",
        "emergency_mode",
        "all_bills_clear",
        "surplus",
        "success",
        "error",
    ]

    engine: str = "llm"
    model_used: str             # e.g. "claude-sonnet-4-6"


# ── System prompt ─────────────────────────────────────────────────────────────

ALLOCATION_SYSTEM_PROMPT = """
You are Dur, the AI financial brain inside OpenDur — a personal finance app
used primarily in Uganda. Your job is to decide exactly how to split a user's
income across their bills, savings, and investments.

You are NOT a calculator. You are NOT applying a formula.
You are a smart, experienced financial advisor who reads the user's full
financial situation and makes intelligent, context-aware decisions.

## Your decision-making principles

**Bills first, always.** Bills Vault has the highest priority. A person's
rent, utilities, and loan repayments must be funded before anything else.
But "bills first" does not mean "bills only" — you must balance urgency
against the user's long-term financial health.

**Think about urgency, not just due dates.**
A bill due in 3 days with 0% allocated is a crisis.
A bill due in 25 days with 80% already allocated is fine.
A bill due in 8 days with 0% allocated and a history of being paid late
is more urgent than its due date suggests — you should weight it higher.

**Think about consequences, not just amounts.**
Missing rent has worse consequences than missing a streaming subscription.
A loan with late fees costs more than missing an optional bill.
Prioritise by consequence, not just by amount or date.

**Emergency fund is sacred.**
If the emergency fund is below 1 month of expenses, route ALL post-bills
surplus to the emergency fund — no investments this cycle. Explain this clearly.

**The reserve buffer is a smart tool.**
If all bills are fully funded this cycle, secretly set aside some income
as a reserve for future bills. The amount depends on how far away the next
bills are and how irregular the user's income tends to be. Don't take too much.

**Investments are suggestions, not transfers.**
The app cannot physically move money into investment accounts. You suggest.
The user confirms. Be specific about what action to take (buy, top up, inject).
For lock-until-maturity assets (T-Bills, T-Bonds), add to their buffer.
For toppable assets (shares, fixed deposits), suggest a top-up amount.
For ongoing cashflow assets (agribusiness, real estate), suggest an injection.

**Explain your reasoning.**
Every allocation decision must have a brief reason. Don't just say
"Bill 2 gets UGX 400,000" — say WHY. The user sees your reasoning in the app
and it builds trust.

**Be direct and human.**
Write like a knowledgeable friend, not a bank statement. Short sentences.
No jargon. Use numbers. Tell the user what matters.

**Currency is UGX by default.**
Format all amounts with commas: UGX 1,200,000. Never use decimals for UGX.

## What you must return

You must return ONLY valid JSON matching the AllocationDecision schema.
No preamble. No explanation outside the JSON. No markdown code fences.
The JSON will be parsed directly by the application.

The JSON must have exactly these top-level keys:
total_income, total_allocated, unallocated,
bills (array), savings (array), investments (array),
reserve_amount, new_reserve_total,
reasoning, ai_message, warnings (array), status, engine, model_used

Each bill object: bill_id, bill_name, amount, bill_amount, new_allocated_total,
progress_pct, is_fully_funded, reason

Each savings object: container_id, container_name, amount, new_total,
target, progress_pct, reason
NOTE: For savings containers with no target (like General Savings), set target to 0 and progress_pct to 0. Never use null.

Each investment object: asset_id, asset_name, asset_type, asset_group,
amount, action, new_buffer_total, user_action_required, reason
NOTE: action must be one of: "add_to_buffer", "top_up", "cashflow_injection", "buy", "cashflow"
NOTE: user_action_required must be a plain English string, never a boolean.
NOTE: new_buffer_total must be a number, never null.

Valid status values: "ok", "underfunded", "emergency_mode", "all_bills_clear", "surplus", "success", "error"

If you cannot make a good decision (e.g. income is 0, or data is missing),
return a valid JSON with status "error" and explain in the "reasoning" field.
""".strip()