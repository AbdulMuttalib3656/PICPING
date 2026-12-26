<p align="center">
  <img src="web/public/picping-logo.svg" width="88" alt="PICPING logo" />
</p>

<h1 align="center">PICPING</h1>
<p align="center">
  <b>Your face. Your photos. Privately.</b><br />
  Privacy-first, end-to-end encrypted face-matching photo sharing for events — built with FastAPI, pgvector, Supabase Storage, React + Vite (Web), and Flutter (Android / iOS).
</p>

<p align="center">
  <img alt="Version" src="https://img.shields.io/badge/version-2.1.0-3B2FC9" />
  <img alt="Encryption" src="https://img.shields.io/badge/encryption-AES--256--GCM-16A372" />
  <img alt="Model" src="https://img.shields.io/badge/embeddings-ArcFace%20512--d-FF6B5A" />
  <img alt="Web" src="https://img.shields.io/badge/web-React%20%2B%20Vite-3B2FC9" />
  <img alt="Mobile" src="https://img.shields.io/badge/mobile-Flutter-5B4FF0" />
</p>

---

## Overview

**PICPING** solves the event-album problem without sacrificing privacy. An organizer creates an encrypted event room and shares a 6-digit code (or a QR / invite URI carrying the AES-256 room key in the `#fragment`). Guests consent to face matching and enroll their face profile. Every uploaded photo is encrypted **on the uploader's device** with AES-256-GCM before leaving the phone or browser, stored as ciphertext in a **private** Supabase Storage bucket, and matched solely through L2-normalized 512-dim ArcFace cosine similarity. Each participant only ever sees the photos they appear in.

### Key Features

- **Client-side AES-256-GCM encryption** (`[12-byte random nonce] + [ciphertext] + [16-byte GCM tag]`) shared across both Flutter and Web (Web Crypto API) with identical wire format.
- **Zero-knowledge key distribution** via QR code or URI fragment (`picping://join#code=XXXXXX&key=BASE64URL`), which browsers never transmit in HTTP requests. Legacy `facelinkai://` invite URIs remain supported.
- **Multi-angle ArcFace 512-d embeddings** (`w600k_mbf.onnx` on-device via ONNX Runtime + Google ML Kit detection on mobile; InsightFace `buffalo_sc` fallback for RAM-only enrollment on the backend).
- **Server-enforced consent & permissions**: joining a room or enrolling a face profile requires explicit `consent_accepted: true`; `creator_only` upload rules and user-scoped match queries are enforced by FastAPI.
- **Full data lifecycle controls**: withdraw consent & leave any room (deletes membership and match records), delete individual photos (uploader or creator), delete face profile, or permanently delete account.
- **Offline peer-to-peer Nearby Sharing** (Android-only via Wi-Fi Direct, cleanly guarded on Web & iOS).
- **Unified Web + Mobile UI**: modern indigo (`#3B2FC9`) / coral (`#FF6B5A`) glassmorphism design system across React + Vite Web and Flutter Mobile.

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
- **Real-Image End-to-End Latency (CPU):** **147.22 ms median (p50)** · 175.38 ms mean · 315.20 ms p95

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
| `POST` | `/face-profile/upload` | JWT | RAM-only multi-angle face enrollment (accepts 1+ valid frames) |
| `POST` | `/face-profile` | JWT | Direct 512-d embedding enrollment |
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

## Known Limitations

- Free-tier Render deployments sleep after inactivity (~30–60 s cold start on first request).
- Nearby Wi-Fi Direct sharing is Android-only; Web and iOS display a friendly unsupported-platform notice.
- On the Web client, photo encryption/decryption runs natively via Web Crypto AES-256-GCM; browser-side on-device face detection (WASM/WebGPU) is planned as a future enhancement — currently web uploads store encrypted blobs while mobile extracts 512-d ArcFace embeddings on-device prior to encryption.
- Real-world biometric accuracy benchmarking on a consented event dataset is required before production claims.
