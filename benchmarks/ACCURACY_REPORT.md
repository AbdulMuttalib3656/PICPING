# PICPING Face Verification Accuracy Report (LFW)

Generated: `2026-12-26T18:47:44+00:00`  
Model: `InsightFace buffalo_sc (det_500m + ArcFace w600k_mbf.onnx)` (`det_size=640x640`, `det_thresh=0.30`, 512-dim L2-normalized ArcFace)  
Dataset: **LFW (`subset=10_folds`)** — **6,000 official pairs** (**5,981 evaluated**, 19 skipped due to no face detected)  
Dataset location on disk: `C:\Users\user\scikit_learn_data\lfw_home\lfw_funneled` (kept outside git)  
Environment: `Windows 10` · `4 logical CPUs` · Python `3.13.5`

> **Scope note:** LFW evaluates pairwise verification on public celebrity/news photographs (13,233 images, 5,749 identities). These results are **in line with published ArcFace MobileFaceNet (`buffalo_sc` / `w600k_mbf`) LFW benchmarks (~99%+)**, and help tune `FACE_MATCH_THRESHOLD`, but do **not** replace a consented evaluation on real event/group photos with occlusions, heavy blur, or dim lighting.

## Key Results

| Metric | Value |
| --- | ---: |
| **10-Fold Cross-Validated Accuracy (leak-free)** | **99.30% ± 0.35%** (mean thr `0.221`) |
| **ROC-AUC** | **0.99710** |
| **Global Best Accuracy** (at threshold `0.22`) | **99.40%** |
| **Production Threshold (`0.50`) Accuracy** | **91.87%** |
| **Equal Error Rate (EER)** (at threshold `0.167`) | **0.97%** |
| **TAR @ FAR = 1.0%** | **99.16%** |
| **TAR @ FAR = 0.1%** | **98.80%** |
| **Face Detection Rate** | **99.83%** (7,688 / 7,701 unique images) |
| **Real-Image Latency (p50 / p95 / mean)** | **147.22 ms / 315.2 ms / 175.38 ms** |

## ROC Curve & Similarity Distribution

| ROC Curve | Score Distribution |
| :---: | :---: |
| ![ROC Curve](../docs/benchmarks/roc_curve.svg) | ![Score Distribution](../docs/benchmarks/score_distribution.svg) |

## Production Threshold (`0.50`) vs Optimal Threshold

| Metric | Production (`0.50`) | Optimal (`0.22`) |
| --- | ---: | ---: |
| Accuracy | 91.87% | 99.40% |
| Precision | 100.00% | 99.83% |
| Recall / TAR | 83.75% | 98.96% |
| F1 Score | 91.15% | 99.39% |
| FAR (False Accept Rate) | 0.00% | 0.17% |
| FRR (False Reject Rate) | 16.25% | 1.04% |
| Confusion Matrix (`TP / TN / FP / FN`) | `2504 / 2991 / 0 / 486` | `2959 / 2986 / 5 / 31` |

## Cosine Similarity Distributions

| Pair Type | Mean | Std | Min | Max | P05 | P95 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Genuine (same person) | 0.6064 | 0.1261 | -0.0743 | 0.9595 | 0.3987 | 0.7922 |
| Impostor (different people) | 0.0047 | 0.0662 | -0.2101 | 0.3320 | -0.1023 | 0.1129 |

## Threshold Sweep

| Threshold | Accuracy | TAR (Recall) | FAR | FRR | FP | FN | F1 |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 0.15 | 98.66% | 99.20% | 1.87% | 0.80% | 56 | 24 | 98.67% |
| 0.20 | 99.35% | 99.03% | 0.33% | 0.97% | 10 | 29 | 99.35% |
| 0.25 | 99.35% | 98.80% | 0.10% | 1.20% | 3 | 36 | 99.34% |
| 0.30 | 99.18% | 98.39% | 0.03% | 1.60% | 1 | 48 | 99.17% |
| 0.35 | 98.75% | 97.49% | 0.00% | 2.51% | 0 | 75 | 98.73% |
| 0.40 | 97.47% | 94.95% | 0.00% | 5.05% | 0 | 151 | 97.41% |
| 0.45 | 95.52% | 91.04% | 0.00% | 8.96% | 0 | 268 | 95.31% |
| 0.50 | 91.87% | 83.75% | 0.00% | 16.25% | 0 | 486 | 91.15% |
| 0.55 | 85.32% | 70.64% | 0.00% | 29.37% | 0 | 878 | 82.79% |
| 0.60 | 77.16% | 54.31% | 0.00% | 45.69% | 0 | 1366 | 70.39% |
| 0.65 | 68.85% | 37.69% | 0.00% | 62.31% | 0 | 1863 | 54.75% |
| 0.70 | 61.08% | 22.14% | 0.00% | 77.86% | 0 | 2328 | 36.25% |
| 0.75 | 55.23% | 10.44% | 0.00% | 89.56% | 0 | 2678 | 18.90% |

## 10-Fold Cross-Validation Breakdown (Official LFW Protocol)

| Fold | Accuracy | Held-out Thr |
| ---: | ---: | ---: |
| 1 | 99.00% | 0.220 |
| 2 | 99.67% | 0.220 |
| 3 | 99.00% | 0.260 |
| 4 | 99.16% | 0.220 |
| 5 | 99.17% | 0.220 |
| 6 | 99.16% | 0.220 |
| 7 | 98.83% | 0.220 |
| 8 | 100.00% | 0.220 |
| 9 | 99.66% | 0.220 |
| 10 | 99.33% | 0.190 |

## Reproduce

```powershell
backend\venv\Scripts\python.exe backend/benchmarks/lfw_accuracy_benchmark.py --subset 10_folds
```
