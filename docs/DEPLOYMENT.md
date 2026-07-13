# OpenDur — Deployment Guide

## Overview

| Component | What to deploy | Where |
|-----------|---------------|-------|
| FastAPI backend | Python ASGI app | Railway / Cloud Run / VPS |
| Flutter app | APK / AAB / IPA | Google Play / App Store / direct |
| Firebase | Firestore rules + indexes | Firebase CLI |

---

## Part 1 — Backend Deployment

### Option A: Railway (Recommended — quickest)

Railway auto-detects `requirements.txt` and runs Uvicorn.

1. Push your code to GitHub (backend can be a subdirectory — Railway handles it)
2. Create an account at [railway.app](https://railway.app)
3. **New Project** → **Deploy from GitHub repo** → select your repo
4. Set the **Root Directory** to `backend`
5. Set environment variables in the Railway dashboard:

```
FIREBASE_SERVICE_ACCOUNT_KEY=/app/serviceAccountKey.json
ANTHROPIC_API_KEY=sk-ant-api03-...
OPENAI_API_KEY=sk-...
ASSEMBLYAI_API_KEY=...          # optional — voice input
ELEVENLABS_API_KEY=sk_...       # optional — cloud TTS voice
MISTRAL_API_KEY=...             # optional — Tier-2 opinion layer
SPOTIFY_CLIENT_ID=...           # optional — Spotify Web API playback
SPOTIFY_CLIENT_SECRET=...
GMAIL_CLIENT_ID=...             # optional — Evidence & Reconciliation email sync
GMAIL_CLIENT_SECRET=...
ALLOWED_ORIGINS=https://yourapp.com
ENVIRONMENT=production
```

6. Add the Firebase service account:
   - Either: upload `serviceAccountKey.json` as a file mount at `/app/serviceAccountKey.json`
   - Or: base64-encode the JSON, store as `FIREBASE_SA_B64` env var, and decode it in `core/firebase_admin.py` on startup

7. Railway generates a public URL (e.g. `https://opendur-backend.up.railway.app`). Use this as your production API base URL.

**Procfile** (create in `backend/` if Railway doesn't auto-detect):
```
web: uvicorn main:app --host 0.0.0.0 --port $PORT
```

---

### Option B: Google Cloud Run (Serverless containers)

Cloud Run is a good fit because it scales to zero when idle and integrates natively with Firebase.

#### 1. Create a Dockerfile

Create `backend/Dockerfile`:

```dockerfile
FROM python:3.12-slim

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY . .

# Service account is mounted at runtime via Cloud Run secret
ENV FIREBASE_SERVICE_ACCOUNT_KEY=/secrets/firebase-sa

CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8080"]
```

#### 2. Store the Firebase service account in Secret Manager

```bash
gcloud secrets create firebase-sa \
  --data-file=./serviceAccountKey.json \
  --project=YOUR_GCP_PROJECT_ID
```

#### 3. Build and push the image

```bash
gcloud builds submit \
  --tag gcr.io/YOUR_GCP_PROJECT_ID/opendur-backend \
  ./backend
```

#### 4. Deploy to Cloud Run

```bash
gcloud run deploy opendur-backend \
  --image gcr.io/YOUR_GCP_PROJECT_ID/opendur-backend \
  --platform managed \
  --region europe-west1 \
  --allow-unauthenticated \
  --set-secrets /secrets/firebase-sa=firebase-sa:latest \
  --set-env-vars \
    ANTHROPIC_API_KEY=sk-ant-...,\
    OPENAI_API_KEY=sk-...,\
    ALLOWED_ORIGINS=https://yourapp.com,\
    ENVIRONMENT=production
```

Cloud Run provides a URL like `https://opendur-backend-xxxx-ew.a.run.app`.

---

### Option C: VPS (Ubuntu + Nginx + Systemd)

For full control and lowest cost at scale.

#### 1. Server setup

```bash
# On your VPS (Ubuntu 22.04+)
sudo apt update && sudo apt upgrade -y
sudo apt install python3.12 python3.12-venv nginx certbot python3-certbot-nginx -y
```

#### 2. Clone and install

```bash
git clone https://github.com/your-org/opendur.git /opt/opendur
cd /opt/opendur/backend
python3.12 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

Upload `serviceAccountKey.json`:
```bash
scp serviceAccountKey.json user@your-server:/opt/opendur/backend/
```

Create `/opt/opendur/backend/.env`:
```env
FIREBASE_SERVICE_ACCOUNT_KEY=/opt/opendur/backend/serviceAccountKey.json
ANTHROPIC_API_KEY=sk-ant-...
OPENAI_API_KEY=sk-...
ALLOWED_ORIGINS=https://api.yourapp.com
ENVIRONMENT=production
```

#### 3. Systemd service

Create `/etc/systemd/system/opendur.service`:

```ini
[Unit]
Description=OpenDur FastAPI Backend
After=network.target

[Service]
User=ubuntu
Group=ubuntu
WorkingDirectory=/opt/opendur/backend
EnvironmentFile=/opt/opendur/backend/.env
ExecStart=/opt/opendur/backend/.venv/bin/uvicorn main:app \
          --host 127.0.0.1 \
          --port 8000 \
          --workers 2
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
```

```bash
sudo systemctl daemon-reload
sudo systemctl enable opendur
sudo systemctl start opendur
sudo systemctl status opendur   # should show active (running)
```

#### 4. Nginx reverse proxy

Create `/etc/nginx/sites-available/opendur`:

```nginx
server {
    listen 80;
    server_name api.yourapp.com;
    return 301 https://$server_name$request_uri;
}

server {
    listen 443 ssl http2;
    server_name api.yourapp.com;

    ssl_certificate /etc/letsencrypt/live/api.yourapp.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/api.yourapp.com/privkey.pem;

    location / {
        proxy_pass http://127.0.0.1:8000;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_read_timeout 120s;
    }
}
```

```bash
sudo ln -s /etc/nginx/sites-available/opendur /etc/nginx/sites-enabled/
sudo nginx -t
sudo systemctl reload nginx
sudo certbot --nginx -d api.yourapp.com   # get TLS cert
```

Verify: `curl https://api.yourapp.com/health` → `{"status":"healthy"}`

---

## Part 2 — Firebase Production Configuration

### Firestore Security Rules

The default rules allow unauthenticated writes. Replace them before going to production:

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {

    // Users can only access their own data
    match /users/{userId}/{document=**} {
      allow read, write: if request.auth != null
                         && request.auth.uid == userId;
    }

    // Deny everything else
    match /{document=**} {
      allow read, write: if false;
    }
  }
}
```

Deploy:
```bash
firebase deploy --only firestore:rules
```

### Firestore Indexes

No composite indexes are required (the app uses single-field queries only). If you ever add a compound query, create the index via:
```bash
firebase deploy --only firestore:indexes
```

### Firebase Auth — Authorized Domains

Firebase Console → Authentication → Settings → **Authorized domains** → add your production domain (e.g. `yourapp.com`).

---

## Part 3 — Flutter App Production Builds

### Configure production API URL

The API base URL is set at build time via `--dart-define`:

```bash
# Anywhere you use the API URL, read it as:
const String kApiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://10.0.2.2:8000/api/v1',
);
```

Pass it on every production build:
```
--dart-define=API_BASE_URL=https://api.yourapp.com/api/v1
```

---

### Android — APK or AAB

#### Create a release keystore (once)

```bash
keytool -genkey -v \
  -keystore opendur-release.jks \
  -alias opendur \
  -keyalg RSA \
  -keysize 2048 \
  -validity 10000
```

Store it securely — losing it means you cannot update your Play Store app.

#### Create `android/key.properties`

```
storePassword=YOUR_STORE_PASSWORD
keyPassword=YOUR_KEY_PASSWORD
keyAlias=opendur
storeFile=../../opendur-release.jks
```

> Do not commit `key.properties` or the `.jks` file — add both to `.gitignore`.

#### Update `android/app/build.gradle`

```groovy
def keystoreProperties = new Properties()
def keystorePropertiesFile = rootProject.file('key.properties')
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(new FileInputStream(keystorePropertiesFile))
}

android {
    ...
    signingConfigs {
        release {
            keyAlias keystoreProperties['keyAlias']
            keyPassword keystoreProperties['keyPassword']
            storeFile keystoreProperties['storeFile'] ? file(keystoreProperties['storeFile']) : null
            storePassword keystoreProperties['storePassword']
        }
    }
    buildTypes {
        release {
            signingConfig signingConfigs.release
            minifyEnabled true
            shrinkResources true
        }
    }
}
```

#### Build

```bash
# Direct install APK
flutter build apk --release \
  --dart-define=API_BASE_URL=https://api.yourapp.com/api/v1

# Play Store upload AAB (smaller, recommended)
flutter build appbundle --release \
  --dart-define=API_BASE_URL=https://api.yourapp.com/api/v1
```

Output:
- APK: `build/app/outputs/flutter-apk/app-release.apk`
- AAB: `build/app/outputs/bundle/release/app-release.aab`

---

### iOS — IPA

```bash
flutter build ipa --release \
  --dart-define=API_BASE_URL=https://api.yourapp.com/api/v1
```

Or from Xcode:
1. Open `ios/Runner.xcworkspace`
2. Set your Team in Signing & Capabilities
3. Product → Archive
4. Distribute App → App Store Connect or Ad Hoc

---

## Part 4 — CI/CD (GitHub Actions)

Create `.github/workflows/deploy.yml`:

```yaml
name: Deploy Backend

on:
  push:
    branches: [main]
    paths: [backend/**]

jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Set up Python
        uses: actions/setup-python@v5
        with:
          python-version: "3.12"

      - name: Install dependencies
        run: |
          cd backend
          pip install -r requirements.txt

      - name: Write Firebase service account
        run: echo '${{ secrets.FIREBASE_SA_JSON }}' > backend/serviceAccountKey.json

      - name: Deploy to Railway
        run: railway up
        env:
          RAILWAY_TOKEN: ${{ secrets.RAILWAY_TOKEN }}
```

Store secrets in GitHub → Settings → Secrets and variables → Actions:
- `FIREBASE_SA_JSON` — contents of `serviceAccountKey.json`
- `RAILWAY_TOKEN` — your Railway API token
- `ANTHROPIC_API_KEY`
- `OPENAI_API_KEY`

---

## Post-Deployment Checklist

### Backend
- [ ] `GET /health` returns `{"status": "healthy"}`
- [ ] `GET /docs` loads Swagger UI (disable in production if desired)
- [ ] Logs show emoji debug output for a test request
- [ ] APScheduler jobs are running (check startup logs for `🚀 Scheduler started`)
- [ ] Firebase service account has only the permissions it needs (not owner role)

### Firebase
- [ ] Firestore security rules deployed (not in test/open mode)
- [ ] Auth → Authorized domains includes your production domain
- [ ] FCM notifications tested on a real device

### Flutter app
- [ ] `API_BASE_URL` points to production backend (not `10.0.2.2`)
- [ ] `firebase_options.dart` reflects the production Firebase project
- [ ] App bundle signed with release keystore
- [ ] Google Sign-In: SHA-1 of release keystore registered with Firebase
- [ ] Push notifications work on physical device (not just emulator)

### Security
- [ ] `ALLOWED_ORIGINS` in backend `.env` is restricted to your app's domain only
- [ ] `serviceAccountKey.json` is **not** committed to git
- [ ] `key.properties` and `.jks` keystore are **not** committed to git
- [ ] Backend `.env` file is **not** committed to git
- [ ] HTTPS enforced on all backend endpoints (no HTTP in production)

---

## Environment Variables Reference

| Variable | Backend | Description |
|----------|---------|-------------|
| `FIREBASE_SERVICE_ACCOUNT_KEY` | Required | Path to service account JSON |
| `ANTHROPIC_API_KEY` | Required* | Anthropic Claude key (primary LLM) |
| `OPENAI_API_KEY` | Required* | OpenAI GPT-4o key (fallback LLM) |
| `ALLOWED_ORIGINS` | Required | CORS origins (comma-separated) |
| `ENVIRONMENT` | Optional | `development` or `production` |
| `SECRET_KEY` | Optional | App signing secret |
| `ASSEMBLYAI_API_KEY` | Optional | STT — voice input disabled (not erroring) without it |
| `ELEVENLABS_API_KEY` | Optional | Cloud TTS — falls back to local `flutter_tts` without it |
| `MISTRAL_API_KEY` / `ENABLE_OPINION_LAYER` | Optional | Tier-2 opinion layer |
| `OLLAMA_BASE_URL` / `OLLAMA_MODEL` / `OLLAMA_API_KEY` | Optional | Third LLM race candidate (local or cloud OpenAI-compatible endpoint) |
| `SPOTIFY_CLIENT_ID` / `SPOTIFY_CLIENT_SECRET` | Optional | Spotify Web API playback |
| `GMAIL_CLIENT_ID` / `GMAIL_CLIENT_SECRET` | Optional | Evidence & Reconciliation email receipt sync |

*At least one LLM key required for the assistant, allocation, and trading-intelligence features.

| Variable | Flutter | Description |
|----------|---------|-------------|
| `API_BASE_URL` | `--dart-define` | Backend base URL including `/api/v1` |

---

## Monitoring & Logs

### Railway
Dashboard → your service → **Deployments** → click a deployment → **View Logs**

### Cloud Run
```bash
gcloud logging read "resource.type=cloud_run_revision AND resource.labels.service_name=opendur-backend" \
  --limit 50 \
  --format "table(timestamp, textPayload)"
```

### VPS (systemd)
```bash
sudo journalctl -u opendur -f        # live tail
sudo journalctl -u opendur -n 200    # last 200 lines
```

The emoji convention makes log scanning fast:
```
🤖 DUR ASSISTANT — NEW REQUEST
📡 Fetching financial context…
🧠 Building system prompt…
🟣 Claude responding in 1.84s
✅ Reply received (148 tokens)
💾 Messages persisted
🏁 Request complete
```
