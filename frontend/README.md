# PICPING Mobile (Flutter)

Face-matching photo sharing mobile client with client-side AES-256-GCM encrypted photo storage and server-side embedding matching.

- **UI:** Unified PICPING indigo (`#3B2FC9`) / coral (`#FF6B5A`) / lavender (`#F6F5FF`) theme (`lib/theme/app_theme.dart`).
- **On-device photo embeddings:** Google ML Kit face detection (5 landmarks) + ArcFace 112×112 similarity alignment (`lib/services/face_alignment.dart`) + `assets/models/w600k_mbf.onnx`.
- **Encryption:** Client-side AES-256-GCM (`lib/services/crypto_service.dart`) using random 256-bit keys shared only by QR code or invite URI fragment (`picping://join#code=XXXXXX&key=...`). Keys are never derived from the room code.
- **Enrollment:** Requires a live 3-pose camera challenge verified on the server; raw selfie frames are sent to the server in RAM to compute and store 512-dim face embeddings, then discarded.
- **Model license:** Pretrained InsightFace models (`buffalo_sc` / `w600k_mbf.onnx`) are for **non-commercial research use only**.

See the root [README.md](../README.md) for full setup, benchmarks, limitations, and architecture.
