# OpenDur — Documentation Index

> **Your money. Your future. On autopilot.**

OpenDur is a Windows-first personal finance OS: an always-on-top 280×520 sidebar with a voice-controlled AI computer assistant (DUR), a slide-up finance panel (bills, savings, investments, trading), an LLM-powered income allocation engine with self-imposed spending locks, and an evidence-based bill reconciliation layer that verifies "paid" against real SMS/email transactions instead of trusting a checkbox.

For the full feature tour, environment setup, and API reference in one place, start with the [root README](../README.md). This folder holds the deep-dive references.

---

## Core Features

| Feature | Description |
|---------|-------------|
| **Unified Sidebar** | 280×520 always-on-top overlay — voice pill, weather, search, slideshow, API health dots, clock |
| **DUR Computer Control** | Full Windows automation via a 30-tool Claude/Ollama race — apps, windows, mouse/keyboard, browser, files, Spotify |
| **Bills Vault** | Track recurring and one-time bills. Auto-pay, due-date tracking, per-bill verification state |
| **Evidence & Reconciliation** | Parses SMS forwards and Gmail receipts, fuzzy-matches them to bills, and marks payments `verified` instead of just `attested` |
| **Savings Core** | Goal-based savings containers. Emergency fund + general savings always present |
| **Investment Wallet** | Track investment assets across lock-until-maturity, toppable, and ongoing-cashflow types |
| **Allocation Engine v3** | LLM (Claude/GPT-4o) reads the full financial context and decides the entire income split itself, with per-item reasoning and self-imposed 7/14/30-day spending locks |
| **DUR Financial Assistant** | Chat that can directly create/update/pay bills, log income, and trigger allocations |
| **Trading Intelligence** | Claude + live web search analyses forex/gold/silver conditions and returns a structured trade signal |
| **Tier-2 Personality** | Mood-conditioned task confirmations (offline) plus a Mistral Medium opinion layer that can hold and defend positions |
| **Push Notifications** | FCM alerts for overdue bills, underfunded warnings, allocation summaries |

---

## Tech Stack

### Flutter App
- **Language**: Dart (Flutter SDK ^3.11.5)
- **State management**: Riverpod 2 + `riverpod_annotation`
- **Navigation**: `go_router` — root router (auth/sidebar) + a separate `wallpaperRouterProvider` for the finance panel's 6-tab shell
- **Networking**: Dio 5 (REST to FastAPI backend)
- **Database**: Firebase Firestore (real-time, read directly from the client)
- **Auth**: Firebase Auth + Google Sign-In
- **Charts**: `fl_chart`; TradingView candlestick charts via platform-conditional WebView
- **Code generation**: `freezed`, `json_serializable`, `riverpod_generator`
- **Window management**: `window_manager` (frameless, always-on-top, resizable)

### Backend (Python / FastAPI)
- **Language**: Python 3.12
- **Framework**: FastAPI 0.111 + Uvicorn
- **Database**: Google Firestore (via `firebase-admin`)
- **Auth**: Firebase ID token verification
- **AI**: Anthropic Claude (primary), OpenAI GPT-4o (fallback), Ollama (local/cloud third race candidate), Mistral Medium (Tier-2 opinions)
- **Speech**: AssemblyAI (STT, sole provider) + ElevenLabs (TTS, primary) + `flutter_tts` (local fallback)
- **Scheduler**: APScheduler (daily bill reminders, auto-pay, underfunded checks, weekly price sync)
- **Notifications**: Firebase Cloud Messaging (FCM)
- **Matching**: `rapidfuzz` fuzzy string scoring for evidence-to-bill reconciliation

---

## Quick Start

See [SETUP.md](SETUP.md) for full local development instructions.

```bash
# Backend (Python)
cd backend
pip install -r requirements.txt
uvicorn main:app --reload

# Frontend (Flutter)
flutter pub get
flutter run -d windows
```

---

## Documentation Index

| File | Contents |
|------|----------|
| [ARCHITECTURE.md](ARCHITECTURE.md) | System design, data flow, window/auth state machines, LLM routing |
| [BACKEND.md](BACKEND.md) | All API endpoints, models, routers, services |
| [FLUTTER.md](FLUTTER.md) | App structure, screens, navigation, state management, design system |
| [ALLOCATION_ENGINE.md](ALLOCATION_ENGINE.md) | LLM-powered allocation decision schema, prompt, and spending-lock friction system |
| [SETUP.md](SETUP.md) | Local development setup guide |
| [DEPLOYMENT.md](DEPLOYMENT.md) | Production deployment guide |

---

## Repository Structure

```
opendur/
├── backend/                 # FastAPI Python backend
│   ├── core/                # Config, Firebase init, dependencies
│   ├── models/               # Pydantic request/response + Firestore models
│   ├── routers/               # API route handlers (21 routers)
│   ├── services/               # Business logic
│   │   └── evidence/             # SMS/email parsing, matching, normalisation
│   ├── tests/                # Backend tests
│   └── main.py                # App entry point
│
├── lib/                     # Flutter app
│   ├── core/                 # Constants, router, services, utils
│   ├── features/               # Feature modules (auth, bills, savings, unified, ...)
│   ├── shared/                 # Providers, widgets shared across features
│   ├── app.dart                # MaterialApp + Riverpod setup (280×520 ScreenUtil)
│   └── main.dart               # Flutter entry point
│
├── assets/                  # Images, Lottie animations, personality JSON
├── android/                 # Android platform files
├── ios/                     # iOS platform files
├── windows/                 # Windows platform files (custom window_layer channel)
└── docs/                    # This documentation folder
```
