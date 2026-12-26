# PICPING Mobile (Flutter)

Privacy-first, end-to-end encrypted face-matching photo sharing mobile client.

- **UI:** Unified PICPING indigo (`#3B2FC9`) / coral (`#FF6B5A`) / lavender (`#F6F5FF`) glassmorphism design system (`lib/theme/app_theme.dart`).
- **On-device AI:** Google ML Kit face detection + ArcFace MobileFaceNet ONNX (`assets/models/w600k_mbf.onnx`).
- **Encryption:** Client-side AES-256-GCM (`lib/services/crypto_service.dart`).
- **QR Key Exchange:** Fragment-based invite URIs (`picping://join#code=XXXXXX&key=...`) with legacy `facelinkai://` compatibility.

See the root [README.md](../README.md) for full setup, benchmarks, and architecture.
