"""
OpenDur FastAPI Backend
========================
Entry point. Initialises Firebase, registers all routers,
and starts the APScheduler background jobs.
"""
import sys
import io
# Force UTF-8 stdout so debug prints with emojis don't crash on Windows
if sys.stdout and hasattr(sys.stdout, "buffer"):
    sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding="utf-8", errors="replace", line_buffering=True)

from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from core.config import get_settings
from core.firebase_admin import init_firebase
from routers.auth import router as auth_router
from routers.income import router as income_router
from routers.bills import router as bills_router
from routers.savings import router as savings_router
from routers.investments import router as investments_router
from routers.live_accounts import router as live_accounts_router
from routers.allocation import router as allocation_router
from routers.assistant import router as assistant_router
from routers.settings_router import router as settings_router
from routers.rates import router as rates_router
from routers.computer import router as computer_router
from routers.transcribe import router as transcribe_router
from routers.tts import router as tts_router
from routers.news import router as news_router
from routers.insight import router as insight_router
from routers.spotify_auth import router as spotify_router
from routers.health import router as health_router
from routers.evidence import router as evidence_router
from routers.gmail_auth import router as gmail_router
from routers.sports import router as sports_router
from services.scheduler import create_scheduler

settings = get_settings()
scheduler = create_scheduler()


@asynccontextmanager
async def lifespan(app: FastAPI):
    # Startup
    init_firebase()
    scheduler.start()
    print("🚀 Firebase initialised")
    print("🚀 APScheduler started")
    yield
    # Shutdown
    scheduler.shutdown(wait=False)


app = FastAPI(
    title="OpenDur API",
    description="Personal Finance OS — Bills Vault, Savings Core, Investment Wallet",
    version="1.0.0",
    lifespan=lifespan,
)

# ── CORS ──────────────────────────────────────────────────────────────────────
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.origins_list,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# ── Routers ───────────────────────────────────────────────────────────────────
API_PREFIX = "/api/v1"

app.include_router(auth_router, prefix=API_PREFIX)
app.include_router(income_router, prefix=API_PREFIX)
app.include_router(bills_router, prefix=API_PREFIX)
app.include_router(savings_router, prefix=API_PREFIX)
app.include_router(investments_router, prefix=API_PREFIX)
app.include_router(live_accounts_router, prefix=API_PREFIX)
app.include_router(allocation_router, prefix=API_PREFIX)
app.include_router(assistant_router, prefix=API_PREFIX)
app.include_router(settings_router, prefix=API_PREFIX)
app.include_router(rates_router, prefix=API_PREFIX)
app.include_router(computer_router, prefix=API_PREFIX)
app.include_router(transcribe_router, prefix=API_PREFIX)
app.include_router(tts_router, prefix=API_PREFIX)
app.include_router(news_router, prefix=API_PREFIX)
app.include_router(insight_router, prefix=API_PREFIX)
app.include_router(spotify_router, prefix=API_PREFIX)
app.include_router(health_router, prefix=API_PREFIX)
app.include_router(evidence_router, prefix=API_PREFIX)
app.include_router(gmail_router, prefix=API_PREFIX)
app.include_router(sports_router, prefix=API_PREFIX)


@app.get("/")
def root():
    return {
        "app": "OpenDur API",
        "version": "1.0.0",
        "status": "running",
        "docs": "/docs",
    }


@app.get("/health")
def health():
    return {"status": "healthy"}
