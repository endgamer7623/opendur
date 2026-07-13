# OpenDur — Local Development Setup

## Prerequisites

| Tool | Version | Install |
|------|---------|---------|
| Flutter SDK | ≥ 3.11.5 | [flutter.dev/get-started](https://flutter.dev/docs/get-started/install) |
| Dart SDK | ≥ 3.11.5 | Bundled with Flutter |
| Python | 3.12 | [python.org](https://python.org) |
| pip | latest | Bundled with Python |
| Firebase CLI | latest | `npm install -g firebase-tools` |
| Node.js | ≥ 18 | Required by Firebase CLI |
| Android Studio | latest | Android emulator + SDK |
| Xcode | latest | iOS simulator (macOS only) |

---

## Step 1 — Clone the repository

```bash
git clone https://github.com/your-org/opendur.git
cd opendur
```

---

## Step 2 — Firebase project setup

You need a Firebase project connected to this app. If one already exists, get the config files from a teammate and skip to Step 3.

### Create a new Firebase project

1. Go to [console.firebase.google.com](https://console.firebase.google.com)
2. Click **Add project** → name it `opendur` (or any name)
3. Disable Google Analytics if not needed → **Create project**

### Enable services

1. **Authentication** → Get started → Sign-in method:
   - Enable **Email/Password**
   - Enable **Google** (set your project's support email)
2. **Firestore Database** → Create database → Start in **production mode** → choose a region close to Uganda (e.g. `europe-west1`)
3. **Cloud Messaging** → Already enabled by default

### Register the Android app

1. Firebase Console → Project Overview → Add app → Android
2. Package name: `com.opendur.app`
3. Download `google-services.json`
4. Place it at `android/app/google-services.json`

### Register the iOS app (macOS only)

1. Add app → iOS
2. Bundle ID: `com.opendur.app`
3. Download `GoogleService-Info.plist`
4. Place it at `ios/Runner/GoogleService-Info.plist`
5. Open `ios/Runner.xcworkspace` in Xcode → drag the plist into Runner group

### Generate Flutter Firebase options

```bash
dart pub global activate flutterfire_cli
flutterfire configure
```

This regenerates `lib/firebase_options.dart` with your project's API keys.

### Create a service account key (for the backend)

1. Firebase Console → Project Settings → **Service Accounts**
2. Click **Generate new private key** → download the JSON file
3. Save as `backend/serviceAccountKey.json` (the path `core/config.py` defaults to — override with `FIREBASE_SERVICE_ACCOUNT_KEY` in `.env` if you name it differently)

> **Never commit this file.** It grants admin access to your entire Firebase project — make sure it's listed in `backend/.gitignore` before your first commit.

---

## Step 3 — Backend setup

```bash
cd backend

# Create a Python virtual environment
python -m venv .venv

# Activate — Windows PowerShell
.venv\Scripts\Activate.ps1

# Activate — macOS / Linux
source .venv/bin/activate

# Install all dependencies
pip install -r requirements.txt

# Browser automation (Playwright) for computer-control tools
playwright install chromium

# Create your local environment file (no .env.example is committed — create it fresh)
touch .env   # or: New-Item .env  on PowerShell
```

### Edit `.env`

```env
# Required
FIREBASE_SERVICE_ACCOUNT_KEY=./serviceAccountKey.json
ANTHROPIC_API_KEY=sk-ant-api03-...
OPENAI_API_KEY=sk-...
ALLOWED_ORIGINS=http://localhost:3000,http://10.0.2.2:8000,http://localhost:8000

# Optional — voice input/output
ASSEMBLYAI_API_KEY=...       # STT — without this, voice input is silently disabled
ELEVENLABS_API_KEY=sk_...    # TTS — without this, the app falls back to local flutter_tts

# Optional — Tier-2 opinion layer
MISTRAL_API_KEY=...
ENABLE_OPINION_LAYER=true

# Optional — Gmail receipt sync for Evidence & Reconciliation
GMAIL_CLIENT_ID=...
GMAIL_CLIENT_SECRET=...

# Optional — Spotify Web API playback
SPOTIFY_CLIENT_ID=...
SPOTIFY_CLIENT_SECRET=...

ENVIRONMENT=development
SECRET_KEY=your-secret-key-here
```

At least one of `ANTHROPIC_API_KEY` or `OPENAI_API_KEY` must be set for the AI assistant, allocation, and trading-intelligence features to work — Claude is the primary LLM, OpenAI is the fallback. Every other key is optional and its feature degrades gracefully (silently disabled, not a crash) when absent — see [BACKEND.md § Environment Variables](BACKEND.md#environment-variables) for exactly what each one gates.

> **AssemblyAI is the app's only speech-to-text engine** — there is no bundled local/offline fallback. Without `ASSEMBLYAI_API_KEY`, `POST /transcribe/audio` returns an empty transcript rather than erroring, and the voice pill simply won't produce results.

### Start the backend

```bash
uvicorn main:app --reload --host 0.0.0.0 --port 8000
```

Verify it started:
- Health check: [http://localhost:8000/health](http://localhost:8000/health) → `{"status": "healthy"}`
- Swagger UI: [http://localhost:8000/docs](http://localhost:8000/docs)

The `--reload` flag restarts the server automatically when Python files change.

---

## Step 4 — Flutter setup

```bash
# From project root
flutter pub get

# Generate all freezed + riverpod code
flutter pub run build_runner build --delete-conflicting-outputs
```

### Configure the API base URL

The app reads the backend URL from a compile-time constant (`--dart-define`). The default in `AppConstants` points to the Android emulator convention.

| Device | URL to use |
|--------|-----------|
| Android emulator | `http://10.0.2.2:8000/api/v1` (default) |
| iOS simulator | `http://localhost:8000/api/v1` |
| Physical Android / iOS | `http://<your-machine-local-IP>:8000/api/v1` |
| Any device via ngrok | `https://<ngrok-subdomain>.ngrok.io/api/v1` |

To find your machine's local IP on Windows:
```powershell
ipconfig | findstr "IPv4"
```

### Run the app

```bash
# List connected devices and emulators
flutter devices

# Run on a specific device (Android emulator — uses default URL)
flutter run -d emulator-5554

# Run on physical device with custom API URL
flutter run -d <device-id> --dart-define=API_BASE_URL=http://192.168.1.42:8000/api/v1

# Run with verbose output
flutter run -v
```

### Android emulator setup

1. Open Android Studio → Device Manager → Create Virtual Device
2. Choose Pixel 6 (or similar) → API 34 → Download if needed → Finish
3. Start the emulator, then `flutter run -d emulator-5554`

### Physical Android device

1. Enable Developer Options (tap Build Number 7 times)
2. Enable USB Debugging
3. Connect via USB → `flutter devices` should show the device
4. Use your machine's local IP as the API URL

### Google Sign-In on Android (physical device)

The debug keystore's SHA-1 fingerprint must be registered with Firebase:

```bash
keytool -list -v -alias androiddebugkey -keystore ~/.android/debug.keystore
# Password: android
```

Copy the SHA-1 → Firebase Console → Project Settings → your Android app → **SHA certificate fingerprints** → Add.

---

## Step 5 — First run

1. Start the backend (`uvicorn ...`)
2. Launch the app (`flutter run`)
3. Tap **Sign in with Google** (or email/password)
4. On first login, the app calls `POST /auth/register`, which creates:
   - `users/{uid}/profile` document
   - `Emergency Fund` savings goal (`isSystem: true`)
   - `General Savings` goal (`isSystem: true`)
5. You're in. The dashboard shows all zeros until you add bills, income, or goals.

---

## Code Generation

Run this whenever you:
- Add or modify any `@freezed` model (`.dart` file with `@freezed` annotation)
- Add or modify any `@riverpod` provider
- Change JSON field mappings in `@JsonSerializable` classes

```bash
# One-shot build (recommended)
flutter pub run build_runner build --delete-conflicting-outputs

# Watch mode (re-runs on every file save)
flutter pub run build_runner watch --delete-conflicting-outputs
```

Generated files (all committed to git — do not edit manually):
- `*.freezed.dart` — immutable class boilerplate
- `*.g.dart` — JSON serialization + Riverpod provider factories

---

## Firestore Indexes

The app uses **single-field Firestore queries only**. No composite indexes are required. If you see an error in the backend logs like:

```
FAILED_PRECONDITION: The query requires an index. You can create it here: https://console.firebase.google.com/...
```

It means a compound `.where()` was added somewhere. Find it in `backend/routers/*.py` and refactor to a single `.where()` + Python filtering. See [ARCHITECTURE.md](ARCHITECTURE.md#3-single-field-firestore-queries-only) for the pattern.

---

## Running Tests

### Backend

```bash
cd backend
pytest tests/ -v
```

### Flutter

```bash
flutter test
```

### Flutter with coverage

```bash
flutter test --coverage
genhtml coverage/lcov.info -o coverage/html
open coverage/html/index.html
```

---

## Updating Dependencies

### Flutter

```bash
flutter pub upgrade
flutter pub run build_runner build --delete-conflicting-outputs
```

### Backend

```bash
pip install --upgrade -r requirements.txt
pip freeze > requirements.txt   # update the lockfile
```

---

## Troubleshooting

### "Bills not appearing after allocation"

The backend queries Firestore using camelCase field names (`isPaid`, `nextDueDate`). Check that documents in Firestore actually have camelCase keys. They should if written by the Flutter app, but manually created documents might use snake_case.

Verify in Firebase Console → Firestore → `users/{uid}/bills/{id}` — you should see `isPaid`, `nextDueDate`, `allocatedAmount` etc.

---

### "Allocation endpoint returns 500 with a Firestore URL in the logs"

A compound query hit Firestore without a composite index. Look for the URL in the backend console output — it links directly to the Firebase Console page to create the index. But first, check if the query can be rewritten to use a single `.where()` clause (preferred — avoids index management).

---

### "push notifications not received on device"

1. Check the device has an FCM token:
   - Firebase Console → Firestore → `users/{uid}/profile.fcmToken` — should be a long string
   - If empty, the `POST /auth/fcm-token` call after login failed
2. On physical Android: ensure the app has notification permissions (Settings → Apps → OpenDur → Notifications)
3. Check `notification_service.py` logs for `🔔❌` errors — usually indicates the FCM token is expired or the service account lacks FCM permissions

---

### "Google Sign-In fails on Android emulator"

Google Sign-In does not work on emulators without Google Play Services. Options:
- Use **email/password** sign-in on the emulator
- Use a physical device for Google Sign-In testing
- Use an emulator image **with** Google Play Services (marked with the Play Store icon in Device Manager)

---

### "Dart code generation fails"

```bash
flutter clean
flutter pub get
flutter pub run build_runner build --delete-conflicting-outputs
```

If it still fails, check for syntax errors in the model file you just modified. `build_runner` aborts on the first parse error.

---

### "Backend imports fail on Windows"

If `firebase_admin` or other packages fail to import on Windows, ensure you activated the virtual environment:

```powershell
# Check: your prompt should show (.venv) prefix
.venv\Scripts\Activate.ps1
pip install -r requirements.txt
```

---

### "App shows blank screen or crashes on first launch"

Check that `lib/firebase_options.dart` exists and matches your Firebase project. If it's outdated, regenerate it:

```bash
flutterfire configure
```

---

## Environment Quick-Reference

```
Terminal 1 (backend):
  cd backend
  .venv\Scripts\Activate.ps1
  uvicorn main:app --reload --host 0.0.0.0 --port 8000

Terminal 2 (Flutter):
  flutter run -d emulator-5554
  # or
  flutter run -d <device-id> --dart-define=API_BASE_URL=http://192.168.1.x:8000/api/v1
```
