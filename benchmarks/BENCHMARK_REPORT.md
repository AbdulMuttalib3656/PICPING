# PICPING Benchmark Report

Generated: `2026-12-26T10:02:10+00:00`  
Environment: `Windows 10` · `Intel64 Family 6 Model 78 Stepping 3, GenuineIntel` · `4 logical CPUs` · Python `3.13.5`

> **Scope note:** This is a micro-benchmark of model inference speed, vector matching throughput, and AES-256-GCM encryption/decryption overhead on synthetic inputs. Real-world recognition accuracy (FAR/FRR/TAR@FAR) requires evaluation on a consented, representative event photo dataset.

## 1. ArcFace MobileFaceNet ONNX Inference (`w600k_mbf.onnx`)

| Metric | Value |
|---|---|
| Model file | `frontend/assets/models/w600k_mbf.onnx` (12.99 MB) |
| Embedding dimension | `512` (L2-normalized float32) |
| Provider / threads | `CPUExecutionProvider` (2 threads) |
| Cold session load | **611.65 ms** |
| Mean latency (30 runs) | **83.38 ms** |
| Median (p50) | **61.05 ms** |
| p95 / p99 | 219.09 ms / 273.65 ms |
| Min / Max | 36.35 ms / 280.88 ms |
| Throughput | **11.99 faces/sec** |
| Determinism (cosine sim) | `1.0` |

## 2. Cosine Similarity Matching Throughput (512-dim float32)

| Enrolled Embeddings | Mean Latency (ms) | p95 Latency (ms) | Throughput (comparisons/sec) |
|---:|---:|---:|---:|
| 10 | 0.0677 | 0.1191 | 147,645 |
| 100 | 0.0238 | 0.0282 | 4,196,753 |
| 1,000 | 0.1506 | 0.2301 | 6,640,899 |
| 10,000 | 2.3009 | 4.3238 | 4,346,054 |

## 3. Client-Side Photo Encryption (AES-256-GCM)

Wire format: `12B nonce + ciphertext + 16B tag` (28 bytes total overhead per photo).

| Photo Size | Encrypt Mean (ms) | Encrypt (MB/s) | Decrypt Mean (ms) | Decrypt (MB/s) | Verified |
|---|---:|---:|---:|---:|:---:|
| 100 KB (compressed) | 0.120 | 816.9 | 0.104 | 937.6 | ✅ |
| 500 KB (typical phone photo) | 0.652 | 748.9 | 0.654 | 746.3 | ✅ |
| 2 MB (high-res photo) | 6.268 | 319.1 | 6.993 | 286.0 | ✅ |

## Reproduce

```powershell
backend\venv\Scripts\python.exe backend/benchmarks/benchmark.py
```
