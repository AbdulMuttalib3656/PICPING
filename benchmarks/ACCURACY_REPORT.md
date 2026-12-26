# PICPING Face Verification Accuracy Report (LFW)

Generated: `2026-12-26T18:05:25+00:00`  
Model: `InsightFace buffalo_sc (det_500m + ArcFace w600k_mbf.onnx)` (`det_size=640x640`, `det_thresh=0.30`, 512-dim L2-normalized ArcFace)  
Dataset: **LFW (`subset=test`)** — **1,000 official pairs** (**992 evaluated**, 8 skipped due to no face detected)  
Environment: `Windows 10` · `4 logical CPUs` · Python `3.13.5`

> **Scope note:** LFW evaluates pairwise verification on public celebrity/news photographs. It measures real model accuracy and helps tune `FACE_MATCH_THRESHOLD`, but does **not** replace a consented evaluation on representative event/group photos.

## Key Results

| Metric | Value |
| --- | ---: |
| **ROC-AUC** | **0.99539** |
| **Best Verification Accuracy** (at threshold `0.24`) | **99.19%** |
| **Production Threshold (`0.50`) Accuracy** | **93.65%** |
| **Equal Error Rate (EER)** (at threshold `0.194`) | **1.41%** |
| **TAR @ FAR = 1.0%** | **98.38%** |
| **TAR @ FAR = 0.1%** | **98.38%** |
| **Face Detection Rate** | **99.61%** (1,543 / 1,549 images) |
| **Real-Image Latency (p50 / p95 / mean)** | **146.42 ms / 311.96 ms / 171.68 ms** |

## ROC Curve & Similarity Distribution

| ROC Curve | Score Distribution |
| :---: | :---: |
| ![ROC Curve](../docs/benchmarks/roc_curve.svg) | ![Score Distribution](../docs/benchmarks/score_distribution.svg) |

## Production Threshold (`0.50`) vs Optimal Threshold

| Metric | Production (`0.50`) | Optimal (`0.24`) |
| --- | ---: | ---: |
| Accuracy | 93.65% | 99.19% |
| Precision | 100.00% | 100.00% |
| Recall / TAR | 87.27% | 98.38% |
| F1 Score | 93.20% | 99.19% |
| FAR (False Accept Rate) | 0.00% | 0.00% |
| FRR (False Reject Rate) | 12.73% | 1.62% |
| Confusion Matrix (`TP / TN / FP / FN`) | `432 / 497 / 0 / 63` | `487 / 497 / 0 / 8` |

## Cosine Similarity Distributions

| Pair Type | Mean | Std | Min | Max |
| --- | ---: | ---: | ---: | ---: |
| Genuine (same person) | 0.6159 | 0.1276 | -0.0022 | 0.9217 |
| Impostor (different people) | 0.0037 | 0.0691 | -0.1833 | 0.2358 |

## Threshold Sweep

| Threshold | Accuracy | TAR (Recall) | FAR | FRR | F1 |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 0.20 | 98.69% | 98.38% | 1.01% | 1.62% | 98.68% |
| 0.25 | 99.19% | 98.38% | 0.00% | 1.62% | 99.19% |
| 0.30 | 98.99% | 97.98% | 0.00% | 2.02% | 98.98% |
| 0.35 | 98.79% | 97.58% | 0.00% | 2.42% | 98.77% |
| 0.40 | 98.08% | 96.16% | 0.00% | 3.84% | 98.04% |
| 0.45 | 96.57% | 93.13% | 0.00% | 6.87% | 96.44% |
| 0.50 | 93.65% | 87.27% | 0.00% | 12.73% | 93.20% |
| 0.55 | 86.79% | 73.53% | 0.00% | 26.46% | 84.75% |
| 0.60 | 79.94% | 59.80% | 0.00% | 40.20% | 74.84% |
| 0.65 | 70.77% | 41.41% | 0.00% | 58.59% | 58.57% |
| 0.70 | 61.39% | 22.63% | 0.00% | 77.37% | 36.90% |
| 0.75 | 55.85% | 11.52% | 0.00% | 88.48% | 20.65% |

## Reproduce

```powershell
backend\venv\Scripts\python.exe backend/benchmarks/lfw_accuracy_benchmark.py --subset test
```
