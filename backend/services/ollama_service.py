"""
Ollama LLM service — local fallback when cloud LLMs (Claude, OpenAI) are unavailable.

Uses Ollama's OpenAI-compatible endpoint via the openai SDK.
Default model: qwen2.5:7b  (best tool-use support on free local inference)

Shared memory: both cloud and local LLMs receive the same messages list and system
prompt, so conversation context is preserved across provider switches.

Install Ollama:  https://ollama.com/download
Pull model:      ollama pull qwen2.5:7b
"""
from __future__ import annotations

import asyncio
import json
import time
from typing import Any


def _client():
    from openai import AsyncOpenAI
    from core.config import get_settings
    s = get_settings()
    base = s.ollama_base_url.rstrip('/')
    if not base.endswith('/v1'):
        base = f"{base}/v1"
    return AsyncOpenAI(
        base_url=base,
        api_key=s.ollama_api_key or "ollama",
    )


def _model() -> str:
    from core.config import get_settings
    return get_settings().ollama_model


def _is_available() -> bool:
    """True if Ollama is configured (it may still be offline — errors are caught at call time)."""
    from core.config import get_settings
    return bool(get_settings().ollama_base_url)


# ── Tool format conversion ─────────────────────────────────────────────────────

def _to_openai_tools(anthropic_tools: list[dict]) -> list[dict]:
    """Convert Anthropic tool definitions to OpenAI format.

    Skips Anthropic-specific tools like web_search_20250305.
    """
    result = []
    for tool in anthropic_tools:
        if tool.get("type") == "web_search_20250305":
            continue
        result.append({
            "type": "function",
            "function": {
                "name": tool["name"],
                "description": tool.get("description", ""),
                "parameters": tool.get("input_schema", {
                    "type": "object",
                    "properties": {},
                }),
            },
        })
    return result


# ── Plain chat (financial assistant, general queries) ─────────────────────────

async def call_ollama_chat(
    system_prompt: str,
    messages: list[dict],
    max_tokens: int = 800,
    timeout: float = 30.0,
) -> str:
    """Send messages to Ollama and return the reply text (30s default timeout)."""
    model = _model()
    print(f"  🦙 [Ollama] Calling {model}…")
    t0 = time.perf_counter()
    client = _client()
    response = await asyncio.wait_for(
        client.chat.completions.create(
            model=model,
            messages=[{"role": "system", "content": system_prompt}, *messages],
            temperature=0.3,
            max_tokens=max_tokens,
        ),
        timeout=timeout,
    )
    elapsed = time.perf_counter() - t0
    reply = response.choices[0].message.content or ""
    print(f"  ✅ [Ollama] {elapsed:.2f}s")
    return reply


# ── Tool-use loop (computer control) ─────────────────────────────────────────

async def call_ollama_mode0(
    system_prompt: str,
    messages: list[dict],
    anthropic_tools: list[dict],
    dispatch_fn,
) -> tuple[str, list[dict]]:
    """Run a tool-use loop with Ollama for computer control.

    Converts Anthropic tool definitions to OpenAI format.
    Screenshot results are sent as data-URIs (supported by vision models;
    text-only models receive a plain description instead).
    """
    model = _model()
    openai_tools = _to_openai_tools(anthropic_tools)
    current_messages: list[dict] = [
        {"role": "system", "content": system_prompt},
        *messages,
    ]
    executed_actions: list[dict] = []
    client = _client()

    print(f"  🦙 [Ollama] Mode0 tool-use loop | model={model}")

    for iteration in range(4):  # 4 max — each iteration can take seconds on CPU
        print(f"  🦙 [Ollama] Iteration {iteration + 1}/4")
        t0 = time.perf_counter()

        kwargs: dict[str, Any] = {
            "model": model,
            "messages": current_messages,
            "temperature": 0.1,
            "max_tokens": 600,  # Mode0 replies are brief; fewer tokens = faster generation
        }
        if openai_tools:
            kwargs["tools"] = openai_tools

        response = await client.chat.completions.create(**kwargs)
        elapsed = time.perf_counter() - t0
        choice = response.choices[0]
        msg = choice.message
        finish = choice.finish_reason
        print(f"  🦙 [Ollama] finish={finish} | {elapsed:.2f}s")

        if finish == "tool_calls" and msg.tool_calls:
            # Append the assistant turn with tool calls
            current_messages.append({
                "role": "assistant",
                "content": msg.content or "",
                "tool_calls": [
                    {
                        "id": tc.id,
                        "type": "function",
                        "function": {"name": tc.function.name, "arguments": tc.function.arguments},
                    }
                    for tc in msg.tool_calls
                ],
            })

            # Execute each tool call
            loop = asyncio.get_event_loop()
            for tc in msg.tool_calls:
                name = tc.function.name
                try:
                    inp = json.loads(tc.function.arguments or "{}")
                except json.JSONDecodeError:
                    inp = {}

                print(f"  🦙 [Ollama] Dispatching: {name}")
                try:
                    result = await asyncio.wait_for(
                        loop.run_in_executor(None, dispatch_fn, name, inp), timeout=20.0
                    )
                except asyncio.TimeoutError:
                    result = {"error": f"{name} timed out after 20s"}

                executed_actions.append({
                    "tool": name,
                    "input": inp,
                    "result": result if not isinstance(result, str) else {"data": result[:200]},
                })

                # Build tool result message
                if name == "capture_screen" and isinstance(result, str) and len(result) > 100:
                    # Send as data-URI so vision-capable models can see the screen
                    tool_content = json.dumps({
                        "type": "image_url",
                        "image_url": {"url": f"data:image/png;base64,{result}"},
                    })
                else:
                    tool_content = json.dumps(result, ensure_ascii=False)

                current_messages.append({
                    "role": "tool",
                    "tool_call_id": tc.id,
                    "content": tool_content,
                })
        else:
            reply = msg.content or ""
            print(f"  ✅ [Ollama] Mode0 done — {len(reply)} chars, {len(executed_actions)} tool(s)")
            return reply, executed_actions

    return "", executed_actions
