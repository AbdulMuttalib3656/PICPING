<p align="center">
  <img src="web/public/picping-logo.svg" width="88" alt="PICPING logo" />
</p>

<h1 align="center">PICPING</h1>
<p align="center">
  <b>Your face. Your photos.</b><br />
  Face-matching photo sharing for events with client-side AES-256-GCM encrypted photo storage and server-side embedding matching — built with FastAPI, pgvector, Supabase Storage, React + Vite (Web), and Flutter (Android / iOS).
</p>

<p align="center">
  <img alt="Version" src="https://img.shields.io/badge/version-2.2.0-3B2FC9" />
  <img alt="Encryption" src="https://img.shields.io/badge/encryption-AES--256--GCM-16A372" />
  <img alt="Model" src="https://img.shields.io/badge/embeddings-ArcFace%20512--d-FF6B5A" />
  <img alt="Web" src="https://img.shields.io/badge/web-React%20%2B%20Vite-3B2FC9" />
  <img alt="Mobile" src="https://img.shields.io/badge/mobile-Flutter-5B4FF0" />
</p>

---

## Overview

**PICPING** helps event guests find the photos they appear in without scrolling through an entire album. An organizer creates a room with a cryptographically random 6-digit code (`secrets.randbelow`) and shares the room's random 256-bit key only via invite link (`picping://join#code=XXXXXX&key=BASE64URL`) or QR code. Stored photo blobs in Supabase Storage are encrypted client-side with AES-256-GCM, and matching runs server-side using L2-normalized 512-dim ArcFace cosine similarity (`FACE_MATCH_THRESHOLD=0.35`).

> **Important privacy & licensing disclosures**
> - **Not zero-knowledge / not full E2E encryption:** The server **stores each user's 512-dim face embeddings** in Postgres for server-side matching. During **enrollment** (web and mobile), live selfie frames are sent unencrypted to the server to verify head poses and extract embeddings in RAM before discarding the images. When **automatic matching is enabled on the web app**, unencrypted event photos are sent to the server temporarily in RAM for face detection before the browser encrypts and uploads the ciphertext.
> - **Non-commercial model license:** InsightFace pretrained models (`buffalo_sc` / `w600k_mbf.onnx`) are licensed for **non-commercial research use only**. Do not use them in commercial products without obtaining appropriate model rights or replacing the model.

### Key Features

- **Client-side AES-256-GCM encrypted storage** (`[12-byte random nonce] + [ciphertext] + [16-byte GCM tag]`) with identical wire format on Flutter and Web (Web Crypto API).
- **Random invite-only room keys**: 256-bit CSPRNG keys generated on the creator's device and shared only via QR code or URI fragment (`picping://join#code=XXXXXX&key=BASE64URL`). Keys are **never** derived from the room ID or room code; a device without the key must import the invite link or scan the QR code.
- **Mobile 5-point ArcFace alignment**: Flutter aligns detected faces using 5 ML Kit landmarks to the exact InsightFace `arcface_dst` 112×112 template before running `w600k_mbf.onnx` (verified parity cosine similarity `min=0.999909`, `mean=0.999937` vs. old unaligned bbox crop `mean=0.390443` on `t1.jpg`).
- **Live selfie challenge for enrollment**: raw embedding submission (`POST /face-profile`) has been removed. Enrollment requires a single-use, 120 s server-signed pose challenge (`GET /face-profile/challenge`) with 3+ distinct live frames (center + opposite left/right turns) of the same person.
- **Abuse protections**: sliding-window rate limits on `POST /auth/login` and `POST /rooms/join`, CSPRNG 6-digit room codes (`secrets.randbelow`), and server-enforced consent & `creator_only` upload rules.
- **Data lifecycle controls**: withdraw consent & leave any room (deletes membership and match records), delete individual photos (uploader or creator), delete face profile, or permanently delete account (cascades owned rooms/photos/matches).
- **Offline peer-to-peer Nearby Sharing** (Android-only via Wi-Fi Direct, cleanly guarded on Web & iOS).
- **Unified Web + Mobile UI**: indigo (`#3B2FC9`) / coral (`#FF6B5A`) theme across React + Vite Web and Flutter Mobile.

---

## Screenshots

### Web (Desktop)

| Welcome & Sign In | Workspace Dashboard |
| :---: | :---: |
| ![PICPING Web Welcome](docs/screenshots/web/01-welcome.png) | ![PICPING Web Dashboard](docs/screenshots/web/02-dashboard.png) |

| Encrypted Room & Matched Gallery | Face Profile & Privacy Controls |
| :---: | :---: |
| ![PICPING Web Room Gallery](docs/screenshots/web/03-room-gallery.png) | ![PICPING Web Privacy Controls](docs/screenshots/web/04-privacy-profile.png) |

### Mobile Viewport (Phone Web)

| Welcome | Dashboard | Matched Gallery |
| :---: | :---: | :---: |
| ![PICPING Mobile Welcome](docs/screenshots/mobile/01-welcome.png) | ![PICPING Mobile Dashboard](docs/screenshots/mobile/02-dashboard.png) | ![PICPING Mobile Gallery](docs/screenshots/mobile/03-room-gallery.png) |

> *Preview-mode screenshots use placeholder geometric silhouettes so no real individuals' faces are exposed.*

---

## Architecture

```mermaid
flowchart LR
  subgraph Client["Client (Flutter Mobile / React Web)"]
    A["Photo / Selfie"] --> B["AES-256-GCM Encrypt\n(12B nonce + CT + 16B tag)"]
    A --> C["Face Detect + ArcFace\n(512-d L2-norm vector)"]
    K["Room Key (256-bit)\nQR / URI #fragment"] -.-> B
    K -.-> G["Local Decrypt & View"]
  end

  subgraph Backend["FastAPI Backend"]
    D["Auth (JWT + bcrypt)\nConsent & Permission Gates"]
    E["Cosine Similarity Matcher\n(Deduplicated PhotoMatch)"]
  end

  subgraph Storage["Supabase (Private)"]
    F[("Postgres + pgvector\n(users, rooms, vectors, matches)")]
    S[("Private Storage Bucket\n(encrypted blobs only)")]
  end

  B -->|"ciphertext only"| D
  C -->|"512-d float32"| D
  D --> S
  D --> E
  E <--> F
  S -->|"short-lived signed URL"| G
```

---

## Benchmarks

Measured with [`backend/benchmarks/benchmark.py`](backend/benchmarks/benchmark.py) on Windows 10 · Intel64 (4 logical CPUs) · Python `3.13.5` · `onnxruntime 1.20.1` · `cryptography 49.0.0`. Full JSON & Markdown output in [`benchmarks/BENCHMARK_REPORT.md`](benchmarks/BENCHMARK_REPORT.md) and [`benchmarks/results.json`](benchmarks/results.json).

### 1. ArcFace MobileFaceNet ONNX (`frontend/assets/models/w600k_mbf.onnx`, 12.99 MB)

| Metric | Value |
| --- | --- |
| Cold session load | **611.65 ms** |
| Mean latency (30 runs, CPU, 2 threads) | **83.38 ms** |
| Median (p50) | **61.05 ms** |
| p95 / p99 | 219.09 ms / 273.65 ms |
| Throughput | **11.99 faces/sec** |
| Determinism (cosine similarity) | `1.0` |

### 2. Cosine Similarity Matching (512-dim float32, NumPy)

| Enrolled Embeddings | Mean Latency (ms) | p95 Latency (ms) | Throughput (comparisons/sec) |
| ---: | ---: | ---: | ---: |
| 10 | 0.0677 | 0.1191 | 147,645 |
| 100 | 0.0238 | 0.0282 | 4,196,753 |
| 1,000 | 0.1506 | 0.2301 | 6,640,899 |
| 10,000 | 2.3009 | 4.3238 | 4,346,054 |

### 3. Client-Side AES-256-GCM Encryption (28 bytes overhead/photo)

| Photo Size | Encrypt Mean (ms) | Encrypt (MB/s) | Decrypt Mean (ms) | Decrypt (MB/s) | Roundtrip |
| --- | ---: | ---: | ---: | ---: | :---: |
| 100 KB (compressed) | 0.120 | 816.9 | 0.104 | 937.6 | ✅ |
| 500 KB (typical phone photo) | 0.652 | 748.9 | 0.654 | 746.3 | ✅ |
| 2 MB (high-res photo) | 6.268 | 319.1 | 6.993 | 286.0 | ✅ |

### 4. Real-Face Verification Accuracy (Official LFW 6,000-Pair 10-Fold CV)

Evaluated with [`backend/benchmarks/lfw_accuracy_benchmark.py`](backend/benchmarks/lfw_accuracy_benchmark.py) on PICPING's production pipeline (**InsightFace `buffalo_sc`**: SCRFD `det_500m` + ArcFace `w600k_mbf.onnx`, `det_size=640x640`, `det_thresh=0.30`) across **all 6,000 official LFW verification pairs** (**5,981 evaluated**, 19 skipped due to no face detected, **7,701 unique images**). Full report: [`benchmarks/ACCURACY_REPORT.md`](benchmarks/ACCURACY_REPORT.md) · [`benchmarks/accuracy_results.json`](benchmarks/accuracy_results.json).

| Metric | Production (`0.50`) | Tuned (`0.35`) | Optimal (`0.22`) |
| --- | ---: | ---: | ---: |
| **10-Fold CV Accuracy (leak-free)** | — | — | **99.30% ± 0.35%** *(thr `0.221`)* |
| **ROC-AUC** | **0.99710** | **0.99710** | **0.99710** |
| **Accuracy** | **91.87%** | **98.75%** | **99.40%** |
| **Recall / TAR** | 83.75% | 97.49% | 98.96% |
| **FAR (False Accept Rate)** | 0.00% (`0` FP) | 0.00% (`0` FP) | 0.17% (`5` FP) |
| **FRR (False Reject Rate)** | 16.25% (`486` FN) | 2.51% (`75` FN) | 1.04% (`31` FN) |
| **F1 Score** | 91.15% | 98.73% | 99.39% |

- **Equal Error Rate (EER):** **0.97%** (at threshold `0.167`)
- **TAR @ FAR = 1.0% / 0.1%:** **99.16%** / **98.80%**
- **Face Detection Rate:** **99.83%** (`7,688 / 7,701` unique images)
- **Cosine Similarity Separation:** genuine mean **0.6064** (±0.1261, P05 `0.3987`) vs. impostor mean **0.0047** (±0.0662, max **`0.3320`**)
- **Real-Image Processing Latency (CPU):** **147.22 ms median (p50)** · 175.38 ms mean · 315.20 ms p95

| ROC Curve | Genuine vs. Impostor Distribution |
| :---: | :---: |
| ![PICPING LFW ROC Curve](docs/benchmarks/roc_curve.svg) | ![PICPING LFW Score Distribution](docs/benchmarks/score_distribution.svg) |

> **Scope note:** LFW evaluates pairwise verification on public celebrity/news photographs (dataset stored outside git at `~/scikit_learn_data/lfw_home/lfw_funneled`). Lowering `FACE_MATCH_THRESHOLD` from `0.50` to **`0.35–0.40`** cuts missed matches from **16.25% → 2.51%–5.05%** while remaining above the highest impostor score (`0.3320`) observed on LFW. Does **not** replace a consented real event/group photo evaluation.

Reproduce locally:

```powershell
backend\venv\Scripts\python.exe backend/benchmarks/benchmark.py
backend\venv\Scripts\python.exe backend/benchmarks/lfw_accuracy_benchmark.py --subset 10_folds
```

---

## Project Structure

```text
.
├── backend/
│   ├── app/
│   │   ├── core/          # config (pydantic-settings), SQLAlchemy DB, JWT + bcrypt security
│   │   ├── models/        # SQLAlchemy ORM + Pydantic v2 schemas
│   │   ├── routers/       # auth, rooms, photos, face_profile
│   │   ├── services/      # InsightFace engine, Supabase Storage wrapper, room codes
│   │   ├── workers/       # background face matching & match deduplication
│   │   └── main.py        # FastAPI entrypoint (PICPING API v2.1.0)
│   ├── benchmarks/        # reproducible ONNX, cosine matching, and AES-GCM benchmarks
│   ├── tests/             # offline unit tests
│   ├── .env.example       # template — never commit real .env
│   └── requirements.txt
├── web/                   # React 18 + TypeScript + Vite web app (Web Crypto AES-256-GCM)
│   ├── public/            # PICPING SVG brand logo & favicon
│   ├── src/
│   │   ├── lib/           # typed FastAPI client & Web Crypto AES-256-GCM module
│   │   ├── App.tsx        # welcome, dashboard, create/join, room workspace, privacy
│   │   ├── style.css      # PICPING layout design system
│   │   ├── depth.css      # indigo/coral glassmorphism depth layer
│   │   └── extras.css     # stats strip, photo gallery, lightbox, consent controls
│   └── .env.example
├── frontend/              # Flutter mobile app (Android + iOS)
│   ├── assets/
│   │   ├── brand/         # picping-logo.svg
│   │   └── models/        # w600k_mbf.onnx (ArcFace MobileFaceNet, 512-d)
│   ├── lib/
│   │   ├── screens/       # login, signup, home, room, room_key, face_profile, guided_enrollment, nearby, settings
│   │   ├── services/      # api_client, crypto_service, face_inference_service, room_key_service, nearby_share_service
│   │   ├── theme/         # unified PICPING indigo/coral light glassmorphism theme
│   │   └── widgets/       # consent_dialog, glass_card
│   └── test/              # crypto & URI compatibility tests, widget smoke test
├── benchmarks/            # generated BENCHMARK_REPORT.md & results.json
└── docs/screenshots/      # desktop web & mobile viewport screenshots
```

---

## Quick Start

### 1. Backend (FastAPI + Postgres/pgvector + Supabase Storage)

1. Create a free [Supabase](https://supabase.com) project:
   - Enable the `vector` extension (**Database → Extensions**).
   - Create a **private** Storage bucket named `facelinkai-photos` (*Public bucket OFF*).
2. Configure environment variables:
   ```powershell
   cd backend
   copy .env.example .env
   ```
   Fill in `DATABASE_URL`, `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, and a random `JWT_SECRET_KEY` (`openssl rand -hex 32`).
   > **Security:** `.env` is ignored by `.gitignore` and must never be committed.
3. Install & run:
   ```powershell
   python -m venv venv
   venv\Scripts\activate
   pip install -r requirements.txt
   uvicorn app.main:app --reload --port 8000
   ```
   Interactive API docs: `http://localhost:8000/docs`

### 2. Web App (React + Vite)

```powershell
cd web
copy .env.example .env.local   # set VITE_API_BASE_URL=http://localhost:8000
npm install
npm run dev                    # http://127.0.0.1:5173
```

Production build:

```powershell
npm run build                  # outputs to web/dist
```

You can also click **Open interactive preview** on the Welcome screen to explore every view locally without a running backend.

### 3. Mobile App (Flutter)

```powershell
cd frontend
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

Release Android APK:

```powershell
flutter build apk --release --dart-define=API_BASE_URL=https://your-backend.onrender.com
```

---

## API Reference

| Method | Path | Auth | Description |
| --- | --- | :---: | --- |
| `GET` | `/health` | — | Service status, app name, version, environment |
| `POST` | `/auth/signup` | — | Register account and issue JWT |
| `POST` | `/auth/login` | — | Authenticate and issue JWT |
| `GET` | `/auth/me` | JWT | Current user profile |
| `DELETE` | `/auth/account` | JWT | Delete account, face vector, memberships & matches (password required) |
| `POST` | `/rooms` | JWT | Create room (`upload_permission`: `anyone` / `creator_only`) |
| `POST` | `/rooms/join` | JWT | Join by 6-digit code (`consent_accepted: true` required) |
| `GET` | `/rooms/mine` | JWT | List rooms the user created or joined |
| `GET` | `/rooms/{room_id}/members` | JWT | List room members |
| `DELETE` | `/rooms/{room_id}/leave` | JWT | Withdraw consent, leave room & delete match records |
| `POST` | `/rooms/{room_id}/photos` | JWT | Upload encrypted photo blob + optional client embeddings |
| `GET` | `/rooms/{room_id}/photos` | JWT | Privacy-safe photo processing status & face counts (no URLs) |
| `GET` | `/rooms/{room_id}/photos/stats` | JWT | Room summary counts & current user's match count |
| `GET` | `/rooms/{room_id}/photos/mine` | JWT | Short-lived signed URLs for photos matched to the current user only |
| `DELETE` | `/rooms/{room_id}/photos/{photo_id}` | JWT | Delete photo blob & matches (uploader or creator only) |
| `GET` | `/face-profile/challenge` | JWT | Issue short-lived single-use 3-pose live selfie challenge |
| `POST` | `/face-profile/upload` | JWT | RAM-only live selfie challenge enrollment (min 3 distinct frames) |
| `POST` | `/face-profile/detect-embeddings` | JWT | RAM-only face detection helper for web uploads (image discarded) |
| `GET` | `/face-profile/status` | JWT | Enrollment status |
| `DELETE` | `/face-profile` | JWT | Permanently delete face profile |

---

## Testing & Verification

| Suite | Command | Status |
| --- | --- | --- |
| Backend unit tests | `python backend/tests/test_core.py` (or `pytest`) | ✅ 7/7 passed |
| Web TypeScript + Vite build | `cd web && npm run build` | ✅ Pass (0 errors, 0 vulnerabilities) |
| Flutter crypto & URI tests | `cd frontend && flutter test` | ✅ 7/7 passed |
| Benchmarks | `backend\venv\Scripts\python.exe backend/benchmarks/benchmark.py` | ✅ Report generated |

---

## Privacy & Security Hygiene

- Never commit `.env`, API keys, Supabase `service_role` keys, or Android keystores.
- A repository-wide git history audit confirmed **no `.env` files, private keys, or real credentials** are tracked or present in commit history.
- Keep the Supabase Storage bucket **private** — all reads go through short-lived signed URLs.
- Room encryption keys live on client devices and inside `#fragment` invite URIs.

## Known Limitations & Existing Rooms

- **Web automatic matching touches plaintext in RAM:** The web app does not yet run an in-browser face model. When automatic matching is enabled, unencrypted photos are sent to the server to extract 512-dim embeddings in RAM and discarded; only AES-256-GCM ciphertext is stored.
- **Stored biometric vectors:** The server stores 512-dim ArcFace embeddings in Postgres for server-side matching. Anyone with full DB access can see embeddings, metadata, and match graphs (though not photo plaintext without the random room key).
- **Live selfie challenge limits:** Checking head-turn pose variation, distinct frame hashes, and identity consistency blocks static gallery uploads and raw embedding spoofing, but **cannot stop** high-resolution video replay, rotated printed photos, or deepfake/virtual-camera injection.
- **In-memory abuse protections:** Rate limits and consumed challenge nonces live in process RAM (suited for single-instance free-tier Render `WEB_CONCURRENCY=1`). They reset on restart and are not shared across multiple replicas.
- **Existing rooms created before random invite-only keys:** Old rooms that relied on the removed `SHA-256(room_id + room_code)` fallback can no longer derive their key. Existing photos were **not deleted**. Devices that already saved the key locally keep working; devices without it must import the original invite link/QR code.
- **Model license:** InsightFace pretrained models (`buffalo_sc` / `w600k_mbf.onnx`) are for **non-commercial research use only**.
- **Hosting limits:** Free-tier Render services sleep after inactivity (~30–60 s cold start). Nearby Wi-Fi Direct sharing is Android-only.
