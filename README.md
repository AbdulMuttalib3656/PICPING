# FaceLinkAI

Face-matching photo sharing app. Backend: FastAPI + Postgres/pgvector +
ArcFace embeddings, with face-matching run as a background task inside the
same web service (no separate worker or Redis needed). Frontend: Flutter
(Web + Android APK from one codebase), dark glassmorphism UI.

## What's in this zip

```
facelinkai/
  backend/           FastAPI app
    app/
      core/           config, db session, security (JWT)
      models/         SQLAlchemy models + Pydantic schemas
      routers/        auth, rooms, photos, face-profile endpoints
      services/       Supabase Storage, ArcFace embedding engine, room codes
      workers/        face embed + match logic (runs as a FastAPI background task)
      main.py         FastAPI app entrypoint
    requirements.txt
    .env.example      <-- copy to .env and fill in real values
  frontend/           Flutter app (Web + Android from one codebase)
    lib/
      screens/        login, signup, home, room, face profile, nearby sharing
      services/       API client, token storage, nearby sharing
      theme/          dark glassmorphism design system
      widgets/        consent dialog, glass card
    android/          Android manifest with required permissions
    pubspec.yaml
```

## Step 1 — Create your free account

Just **one** free account needed — no credit card required:

**Supabase** (Postgres + pgvector + file storage, all in one account) — https://supabase.com
- New project → enable the `vector` extension under Database → Extensions
- Copy the connection string from Project Settings → Database
- Then go to **Storage** (left sidebar) → **New bucket** → name it
  `facelinkai-photos` → make sure **"Public bucket" is turned OFF** (keep
  it private — the backend serves photos only through short-lived signed
  URLs, never a public link)
- Copy your **Project URL** and **service_role key** from Project
  Settings → API (use the `service_role` key, not `anon` — the service
  role key is what lets the backend generate signed URLs on users'
  behalf; never put this key in the Flutter app)
- Note: free tier projects auto-pause after 7 days with no activity —
  just reopen the dashboard to unpause, no data is lost

(Earlier versions of this project also used Upstash Redis for a background
job queue. That's no longer needed — face matching now runs as a background
task inside the same web service, since Render's free tier doesn't offer a
free background worker service.)

## Step 2 — Configure the backend

```bash
cd backend
cp .env.example .env
```

Open `.env` and fill in every value. Each line has a comment saying exactly
where in Supabase's dashboard to find it. You'll also need to generate
a JWT secret:

```bash
openssl rand -hex 32
```

Paste that into `JWT_SECRET_KEY`.

## Step 3 — Run the backend locally

```bash
cd backend
python3 -m venv venv
source venv/bin/activate        # Windows: venv\Scripts\activate
pip install -r requirements.txt
uvicorn app.main:app --reload --port 8000
```

Only **one terminal** is needed now — face matching runs automatically in
the background of this same process after each upload.

Visit `http://localhost:8000/docs` to see the interactive API docs and
confirm everything is wired up.

## Step 4 — Configure and run the frontend

You need Flutter installed: https://docs.flutter.dev/get-started/install

```bash
cd frontend
flutter pub get
```

Point it at your backend. For local testing:

```bash
flutter run -d chrome --web-port=3000 --dart-define=API_BASE_URL=http://localhost:8000
```

(If testing on an Android emulator instead of Chrome, use
`http://10.0.2.2:8000` instead of `localhost` — the emulator can't see
your host machine's localhost directly.)

## Step 5 — Deploy (when ready)

- **Backend** → Render (free web service tier). Deploy `backend/` as a
  single web service (`uvicorn app.main:app --host 0.0.0.0 --port $PORT`),
  with your `.env` values set as Render environment variables (not a
  committed `.env` file). No separate worker service needed.
  - Free tier note: the service spins down after 15 minutes of no traffic,
    and the first request after that takes about 30-60 seconds to wake up.
    This is a Render free-tier limitation with no workaround that stays
    free - it does not cost anything, it's just a brief delay.
- **Frontend Web** → Firebase Hosting or Netlify:
  ```bash
  flutter build web --dart-define=API_BASE_URL=https://your-backend.onrender.com
  ```
  Deploy the `build/web` folder.
- **Frontend APK** →
  ```bash
  flutter build apk --dart-define=API_BASE_URL=https://your-backend.onrender.com
  ```
  Distribute via Firebase App Distribution (no Play Store review needed for this).

## Things to know / tune later

- `FACE_MATCH_THRESHOLD` in `.env` (default 0.55) controls how strict
  face matching is. Test with real photos and adjust between 0.5–0.65.
- The consent flow (checkbox before joining a room or registering a face
  profile) is enforced **server-side**, not just in the Flutter UI — the
  backend rejects requests without `consent_accepted: true` regardless of
  what the client sends.
- The "only creator can upload" room setting is likewise enforced in
  `backend/app/routers/photos.py`, not just hidden in the UI.
- Nearby Sharing (`nearby_share_service.dart` + `nearby_screen.dart`) is
  Android-only by design - the entry point only appears when running on
  Android, and the underlying service throws `UnsupportedError` if called
  on Web or iOS, matching the spec's accepted limitation. It requests
  Bluetooth/Location permissions at runtime, lets you pick an image to
  send to a discovered nearby device, or advertise this device to receive
  one.
- No admin dashboard exists or is planned — see the Privacy Model section
  of the original spec for the reasoning.
- No card, no charge, ever: none of Supabase, Upstash (if still used), or
  Render's free tier require a payment method, so nothing here can bill
  you unexpectedly. Free-tier limits mean things pause/sleep, not charge.
