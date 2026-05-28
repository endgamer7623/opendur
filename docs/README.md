# OpenDur — Personal Finance OS

> **Your money. Your future. On autopilot.**

OpenDur is an AI-powered personal finance app built for the Ugandan market (UGX). It intelligently allocates your income across bills, savings goals, and investments using a priority-based engine that thinks like a financial advisor.

---

## Core Features

| Feature | Description |
|---------|-------------|
| **Bills Vault** | Track recurring and one-time bills. Auto-pay, due-date tracking, progress bars per bill. |
| **Savings Core** | Goal-based savings containers. Emergency fund + general savings always present. |
| **Investment Wallet** | Track investment assets. AI suggests top-ups per income event. |
| **Allocation Engine** | Smart 8-step income splitter — urgency scoring, reserve buffer, emergency mode. |
| **AI Assistant** | Chat with your finances. Powered by OpenAI / Anthropic. |
| **Push Notifications** | FCM alerts for overdue bills, underfunded warnings, allocation summaries. |

---

## Tech Stack

### Mobile App (Flutter)
- **Language**: Dart (Flutter SDK ^3.11.5)
- **State management**: Riverpod 2 + `riverpod_annotation`
- **Navigation**: `go_router` 13
- **Networking**: Dio 5 (REST to FastAPI backend)
- **Database**: Firebase Firestore (real-time), Hive (local cache)
- **Auth**: Firebase Auth + Google Sign-In
- **Charts**: `fl_chart`
- **Code generation**: `freezed`, `json_serializable`

### Backend (Python / FastAPI)
- **Language**: Python 3.12
- **Framework**: FastAPI 0.111 + Uvicorn
- **Database**: Google Firestore (via `firebase-admin`)
- **Auth**: Firebase ID token verification
- **AI**: OpenAI 1.30 + Anthropic 0.27
- **Scheduler**: APScheduler 3.10 (daily bill reminders, auto-pay)
- **Notifications**: Firebase Cloud Messaging (FCM)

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
flutter run
```

---

## Documentation Index

| File | Contents |
|------|----------|
| [ARCHITECTURE.md](ARCHITECTURE.md) | System design, data flow, key decisions |
| [BACKEND.md](BACKEND.md) | All API endpoints, models, routers |
| [FLUTTER.md](FLUTTER.md) | App structure, screens, state management |
| [ALLOCATION_ENGINE.md](ALLOCATION_ENGINE.md) | 8-step income allocation algorithm |
| [SETUP.md](SETUP.md) | Local development setup guide |
| [DEPLOYMENT.md](DEPLOYMENT.md) | Production deployment guide |

---

## Repository Structure

```
opendur/
├── backend/                # FastAPI Python backend
│   ├── core/               # Config, Firebase init, dependencies
│   ├── models/             # Pydantic request/response models
│   ├── routers/            # API route handlers (8 routers)
│   ├── services/           # Business logic (engine, notifications, scheduler)
│   ├── tests/              # Backend tests
│   └── main.py             # App entry point
│
├── lib/                    # Flutter app
│   ├── core/               # Constants, router, services, utils
│   ├── features/           # Feature modules (auth, bills, savings, ...)
│   ├── shared/             # Providers, widgets shared across features
│   ├── app.dart            # MaterialApp + Riverpod setup
│   └── main.dart           # Flutter entry point
│
├── assets/                 # Images, Lottie animations
├── android/                # Android platform files
├── ios/                    # iOS platform files
└── docs/                   # This documentation folder
```
