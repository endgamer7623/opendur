"""
Computer control router — Mode 0 endpoints.
Provides chat (with tool-use AI), system info, and screenshot APIs.
"""
from __future__ import annotations

import asyncio
from datetime import datetime, timezone
from uuid import uuid4

from fastapi import APIRouter, BackgroundTasks, Depends
from google.cloud.firestore_v1 import Client, SERVER_TIMESTAMP
from pydantic import BaseModel

from core.dependencies import get_current_uid, get_firestore
from services.computer_service import get_system_info, capture_screen
from services.fast_path_service import try_fast_path
from services.mode0_assistant import call_mode0_llm

router = APIRouter(prefix="/computer", tags=["computer"])


# ── Request / Response models ──────────────────────────────────────────────────

class ChatMessage(BaseModel):
    role: str   # "user" | "assistant"
    content: str


class ComputerChatRequest(BaseModel):
    message: str
    history: list[ChatMessage] = []


class ComputerChatResponse(BaseModel):
    reply: str
    executed_actions: list[dict] = []


# ── Helpers ────────────────────────────────────────────────────────────────────

async def _load_recent_commands(uid: str, db: Client, limit: int = 10) -> list[dict]:
    """Load the last `limit` computer commands from Firestore for context injection."""
    try:
        docs = (
            db.collection("users").document(uid)
            .collection("computer_commands")
            .order_by("timestamp", direction="DESCENDING")
            .limit(limit)
            .stream()
        )
        return [d.to_dict() for d in docs]
    except Exception as e:
        print(f"  ⚠️  [computer.py] Could not load recent commands: {e}")
        return []


def _save_command_memory(uid: str, db: Client, command: str, actions: list[dict]) -> None:
    """Persist a computer command to Firestore (called as a background task)."""
    try:
        ref = (
            db.collection("users").document(uid)
            .collection("computer_commands")
            .document(str(uuid4()))
        )
        ref.set({
            "command": command,
            "actions": actions,
            "timestamp": SERVER_TIMESTAMP,
            "mode": "mode0",
        })
        print(f"  🖥️  [computer.py] Saved command to Firestore: {command[:60]}")
    except Exception as e:
        print(f"  ❌ [computer.py] Failed to save command: {e}")


def _save_message_to_firestore(uid: str, db: Client, role: str, content: str) -> None:
    """Persist a chat message to the shared chat_messages collection with context='computer'."""
    try:
        ref = (
            db.collection("users").document(uid)
            .collection("chat_messages")
            .document(str(uuid4()))
        )
        ref.set({
            "role": role,
            "content": content,
            "timestamp": SERVER_TIMESTAMP,
            "context": "computer",
            "contextTags": ["computer", "mode0"],
            "decisionMade": False,
        })
    except Exception as e:
        print(f"  ⚠️  [computer.py] Failed to save message: {e}")


# ── Endpoints ─────────────────────────────────────────────────────────────────

@router.post("/chat", response_model=ComputerChatResponse)
async def computer_chat(
    req: ComputerChatRequest,
    background_tasks: BackgroundTasks,
    uid: str = Depends(get_current_uid),
    db: Client = Depends(get_firestore),
) -> ComputerChatResponse:
    """Mode 0 chat — DUR with computer control tools."""
    print(f"\n  🖥️  [computer.py] /chat | uid={uid[:8]}… | msg={req.message[:60]}")

    # ── Fast path: simple deterministic commands bypass the LLM entirely ──────
    fast = await try_fast_path(req.message)
    if fast is not None:
        print(f"  ⚡ [computer.py] Fast-path matched — skipping LLM")
        background_tasks.add_task(_save_message_to_firestore, uid, db, "user", req.message)
        background_tasks.add_task(_save_message_to_firestore, uid, db, "assistant", fast.reply)
        if fast.actions:
            background_tasks.add_task(_save_command_memory, uid, db, req.message, fast.actions)
        return ComputerChatResponse(reply=fast.reply, executed_actions=fast.actions)

    # ── LLM path: complex commands go through the Claude tool-use loop ────────
    messages = [
        {"role": m.role, "content": m.content}
        for m in req.history[-30:]  # last 30 turns
    ]
    messages.append({"role": "user", "content": req.message})

    # Load recent command memory for context injection
    recent_commands = await _load_recent_commands(uid, db)

    # Call Mode 0 LLM (tool-use loop)
    reply, executed_actions = await call_mode0_llm(messages, recent_commands)

    # Persist to Firestore in background
    background_tasks.add_task(_save_message_to_firestore, uid, db, "user", req.message)
    background_tasks.add_task(_save_message_to_firestore, uid, db, "assistant", reply)
    if executed_actions:
        background_tasks.add_task(_save_command_memory, uid, db, req.message, executed_actions)

    return ComputerChatResponse(reply=reply, executed_actions=executed_actions)


@router.get("/info")
async def system_info(uid: str = Depends(get_current_uid)) -> dict:
    """Return current system resource usage (CPU, RAM, disk, uptime).

    get_system_info() calls psutil.cpu_percent(interval=0.5), which blocks
    synchronously for that half-second — run it in a thread so it doesn't
    stall the whole event loop (and every other client) for the duration.
    """
    print(f"  🖥️  [computer.py] /info | uid={uid[:8]}…")
    loop = asyncio.get_running_loop()
    return await loop.run_in_executor(None, get_system_info)


@router.post("/screenshot")
async def take_screenshot(
    uid: str = Depends(get_current_uid),
    monitor: int = 1,
) -> dict:
    """Capture the primary monitor and return a base64-encoded PNG."""
    print(f"  📸 [computer.py] /screenshot | uid={uid[:8]}… monitor={monitor}")
    loop = asyncio.get_running_loop()
    b64 = await loop.run_in_executor(None, capture_screen, monitor)
    return {
        "image_base64": b64,
        "has_image": bool(b64),
        "timestamp": datetime.now(timezone.utc).isoformat(),
    }
