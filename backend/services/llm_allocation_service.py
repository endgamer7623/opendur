"""
OpenDur — LLM Allocation Service.
Calls Claude (primary) or GPT-4o (fallback) with the user's full financial
context and parses the structured JSON allocation decision.
"""
from __future__ import annotations

import json
import logging
import sys

from core.config import get_settings
from models.allocation_decision import AllocationDecision, ALLOCATION_SYSTEM_PROMPT
from services.context_builder import FinancialContext, build_allocation_prompt

logger = logging.getLogger(__name__)


def _print(*args, **kwargs):
    """Print with UTF-8 safe encoding and immediate flush."""
    text = " ".join(str(a) for a in args)
    try:
        print(text, flush=True, **{k: v for k, v in kwargs.items() if k not in ("flush",)})
    except UnicodeEncodeError:
        safe = text.encode("utf-8", errors="replace").decode("ascii", errors="replace")
        print(safe, flush=True)


class LLMAllocationService:
    """
    Calls the configured LLM to produce an AllocationDecision.
    Primary model is set via AI_MODEL env var (default: claude-sonnet-4-6).
    Falls back to the other provider if the primary fails.
    """

    async def decide(self, ctx: FinancialContext) -> AllocationDecision:
        settings = get_settings()
        prompt = build_allocation_prompt(ctx)
        primary_is_claude = "claude" in settings.ai_model.lower()

        _print(f"\n{'='*60}")
        _print(f"[LLM SERVICE] Starting allocation decision")
        _print(f"[LLM SERVICE] Configured model: {settings.ai_model}")
        _print(f"[LLM SERVICE] Primary provider: {'Claude' if primary_is_claude else 'OpenAI'}")
        _print(f"[LLM SERVICE] Anthropic key present: {bool(getattr(settings, 'anthropic_api_key', None))}")
        _print(f"[LLM SERVICE] OpenAI key present: {bool(getattr(settings, 'openai_api_key', None))}")
        _print(f"\n[LLM SERVICE] --- PROMPT SENT TO LLM ---")
        _print(prompt)
        _print(f"[LLM SERVICE] --- END OF PROMPT ({len(prompt)} chars) ---\n")

        try:
            if primary_is_claude:
                print(f"[LLM SERVICE] Calling Claude (primary)...")
                return await self._call_claude(prompt, settings)
            else:
                print(f"[LLM SERVICE] Calling OpenAI (primary)...")
                return await self._call_openai(prompt, settings)
        except Exception as primary_err:
            _print(f"[LLM SERVICE] PRIMARY FAILED: {primary_err}")
            logger.warning(
                "Primary LLM (%s) failed: %s — trying fallback",
                settings.ai_model, primary_err,
            )
            try:
                if primary_is_claude:
                    _print(f"[LLM SERVICE] Falling back to OpenAI...")
                    return await self._call_openai(prompt, settings)
                else:
                    _print(f"[LLM SERVICE] Falling back to Claude...")
                    return await self._call_claude(prompt, settings)
            except Exception as fallback_err:
                _print(f"[LLM SERVICE] FALLBACK ALSO FAILED: {fallback_err}")
                raise RuntimeError(
                    f"Both LLM providers failed. "
                    f"Primary ({settings.ai_model}): {primary_err}. "
                    f"Fallback: {fallback_err}"
                ) from fallback_err

    async def _call_claude(self, prompt: str, settings) -> AllocationDecision:
        import anthropic
        _print(f"[LLM SERVICE] Sending request to Claude claude-sonnet-4-6...")
        client = anthropic.AsyncAnthropic(api_key=settings.anthropic_api_key)
        message = await client.messages.create(
            model="claude-sonnet-4-6",
            max_tokens=2048,
            system=ALLOCATION_SYSTEM_PROMPT,
            messages=[{"role": "user", "content": prompt}],
        )
        raw = message.content[0].text.strip()
        _print(f"\n[LLM SERVICE] --- RAW CLAUDE RESPONSE ---")
        _print(raw)
        _print(f"[LLM SERVICE] --- END OF RESPONSE ({len(raw)} chars) ---\n")

        raw = raw.removeprefix("```json").removeprefix("```").removesuffix("```").strip()
        try:
            data = json.loads(raw)
        except json.JSONDecodeError as e:
            _print(f"[LLM SERVICE] JSON PARSE ERROR: {e}")
            _print(f"[LLM SERVICE] Offending text (first 500 chars): {raw[:500]}")
            raise
        data["model_used"] = "claude-sonnet-4-6"
        data["engine"] = "llm"
        _print(f"[LLM SERVICE] Claude decision parsed OK — status={data.get('status')} "
               f"| bills={len(data.get('bills', []))} | savings={len(data.get('savings', []))} "
               f"| investments={len(data.get('investments', []))} "
               f"| unallocated={data.get('unallocated', 0):,.0f}")
        return AllocationDecision(**data)

    async def _call_openai(self, prompt: str, settings) -> AllocationDecision:
        from openai import AsyncOpenAI
        _print(f"[LLM SERVICE] Sending request to OpenAI gpt-4o...")
        client = AsyncOpenAI(api_key=settings.openai_api_key)
        response = await client.chat.completions.create(
            model="gpt-4o",
            max_tokens=2048,
            response_format={"type": "json_object"},
            messages=[
                {"role": "system", "content": ALLOCATION_SYSTEM_PROMPT},
                {"role": "user", "content": prompt},
            ],
        )
        raw = response.choices[0].message.content or ""
        _print(f"\n[LLM SERVICE] --- RAW OPENAI RESPONSE ---")
        _print(raw)
        _print(f"[LLM SERVICE] --- END OF RESPONSE ({len(raw)} chars) ---\n")

        try:
            data = json.loads(raw.strip())
        except json.JSONDecodeError as e:
            _print(f"[LLM SERVICE] JSON PARSE ERROR: {e}")
            _print(f"[LLM SERVICE] Offending text (first 500 chars): {raw[:500]}")
            raise
        data["model_used"] = "gpt-4o"
        data["engine"] = "llm"
        _print(f"[LLM SERVICE] OpenAI decision parsed OK — status={data.get('status')} "
               f"| bills={len(data.get('bills', []))} | savings={len(data.get('savings', []))} "
               f"| investments={len(data.get('investments', []))} "
               f"| unallocated={data.get('unallocated', 0):,.0f}")
        return AllocationDecision(**data)
