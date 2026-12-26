"""
PICPING Real-Face Verification Accuracy Benchmark (LFW)
=======================================================
Evaluates PICPING's actual production pipeline:
  InsightFace `buffalo_sc` (SCRFD det_500m + ArcFace w600k_mbf.onnx, 512-dim)
  with det_size=(640, 640), det_thresh=0.30, L2-normalized cosine similarity.

Dataset:
  Labeled Faces in the Wild (LFW) official verification pairs protocol,
  downloaded outside the git repository via scikit-learn (`~/scikit_learn_data`).
  Never committed to git.

Run from repository root:
  backend\\venv\\Scripts\\python.exe backend/benchmarks/lfw_accuracy_benchmark.py --subset 10_folds
  backend\\venv\\Scripts\\python.exe backend/benchmarks/lfw_accuracy_benchmark.py --subset test
"""
from __future__ import annotations

import argparse
import json
import os
import platform
import statistics
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

import cv2
import numpy as np
from sklearn.datasets import fetch_lfw_pairs
from sklearn.metrics import auc, roc_curve

REPO_ROOT = Path(__file__).resolve().parents[2]
BACKEND_DIR = REPO_ROOT / "backend"
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from app.services import face_engine  # noqa: E402

OUT_DIR = REPO_ROOT / "benchmarks"
CHARTS_DIR = REPO_ROOT / "docs" / "benchmarks"
RESULTS_JSON = OUT_DIR / "accuracy_results.json"
REPORT_MD = OUT_DIR / "ACCURACY_REPORT.md"
ROC_SVG = CHARTS_DIR / "roc_curve.svg"
DIST_SVG = CHARTS_DIR / "score_distribution.svg"


def _percentile(values: list[float], pct: float) -> float:
    ordered = sorted(values)
    if not ordered:
        return 0.0
    k = (len(ordered) - 1) * (pct / 100.0)
    f = int(np.floor(k))
    c = int(np.ceil(k))
    if f == c:
        return float(ordered[f])
    return float(ordered[f] * (c - k) + ordered[c] * (k - f))


def _metrics_at_threshold(scores: np.ndarray, labels: np.ndarray, thr: float) -> dict:
    preds = (scores >= thr).astype(np.int32)
    tp = int(np.sum((preds == 1) & (labels == 1)))
    tn = int(np.sum((preds == 0) & (labels == 0)))
    fp = int(np.sum((preds == 1) & (labels == 0)))
    fn = int(np.sum((preds == 0) & (labels == 1)))
    total = tp + tn + fp + fn
    acc = (tp + tn) / total if total else 0.0
    prec = tp / (tp + fp) if (tp + fp) else 0.0
    rec = tp / (tp + fn) if (tp + fn) else 0.0  # TAR
    f1 = (2 * prec * rec / (prec + rec)) if (prec + rec) else 0.0
    far = fp / (fp + tn) if (fp + tn) else 0.0
    frr = fn / (fn + tp) if (fn + tp) else 0.0
    return {
        "threshold": round(float(thr), 4),
        "accuracy": round(acc, 5),
        "precision": round(prec, 5),
        "recall_tar": round(rec, 5),
        "f1": round(f1, 5),
        "far": round(far, 5),
        "frr": round(frr, 5),
        "tp": tp,
        "tn": tn,
        "fp": fp,
        "fn": fn,
    }


def _pick_largest_face(faces: list[dict]) -> dict | None:
    if not faces:
        return None
    return max(faces, key=lambda f: max(0, f["bbox"][2]) * max(0, f["bbox"][3]))


def _write_roc_svg(fpr: np.ndarray, tpr: np.ndarray, roc_auc: float, eer_pt: tuple[float, float], prod_pt: tuple[float, float]) -> None:
    CHARTS_DIR.mkdir(parents=True, exist_ok=True)
    w, h = 640, 460
    pad_l, pad_r, pad_t, pad_b = 70, 32, 48, 60
    pw, ph = w - pad_l - pad_r, h - pad_t - pad_b

    def sx(x: float) -> float:
        return pad_l + x * pw

    def sy(y: float) -> float:
        return pad_t + (1.0 - y) * ph

    # Downsample curve for crisp small SVG
    step = max(1, len(fpr) // 300)
    idx = list(range(0, len(fpr), step))
    if idx[-1] != len(fpr) - 1:
        idx.append(len(fpr) - 1)
    pts = " ".join(f"{sx(float(fpr[i])):.1f},{sy(float(tpr[i])):.1f}" for i in idx)

    grid_lines = []
    for t in [0.0, 0.2, 0.4, 0.6, 0.8, 1.0]:
        gx, gy = sx(t), sy(t)
        grid_lines.append(f'<line x1="{pad_l}" y1="{gy:.1f}" x2="{pad_l+pw}" y2="{gy:.1f}" stroke="#e6e4f5" stroke-width="1"/>')
        grid_lines.append(f'<line x1="{gx:.1f}" y1="{pad_t}" x2="{gx:.1f}" y2="{pad_t+ph}" stroke="#e6e4f5" stroke-width="1"/>')
        grid_lines.append(f'<text x="{gx:.1f}" y="{pad_t+ph+22}" font-size="11" fill="#6b6890" text-anchor="middle">{t:.1f}</text>')
        grid_lines.append(f'<text x="{pad_l-10}" y="{gy+4:.1f}" font-size="11" fill="#6b6890" text-anchor="end">{t:.1f}</text>')

    svg = f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" font-family="Plus Jakarta Sans, Arial, sans-serif">
  <rect width="{w}" height="{h}" rx="16" fill="#f9f9fd" stroke="#e6e4f5"/>
  <text x="{w/2}" y="28" font-size="15" font-weight="800" fill="#1e1a4d" text-anchor="middle">PICPING LFW ROC Curve — ArcFace buffalo_sc (AUC = {roc_auc:.4f})</text>
  {''.join(grid_lines)}
  <line x1="{sx(0):.1f}" y1="{sy(0):.1f}" x2="{sx(1):.1f}" y2="{sy(1):.1f}" stroke="#c2bfdc" stroke-dasharray="5 5" stroke-width="1.5"/>
  <polyline fill="none" stroke="#3b2fc9" stroke-width="3" points="{pts}"/>
  <circle cx="{sx(prod_pt[0]):.1f}" cy="{sy(prod_pt[1]):.1f}" r="6" fill="#ff6b5a" stroke="#ffffff" stroke-width="2"/>
  <circle cx="{sx(eer_pt[0]):.1f}" cy="{sy(eer_pt[1]):.1f}" r="6" fill="#16a372" stroke="#ffffff" stroke-width="2"/>
  <rect x="{pad_l+pw-215}" y="{pad_t+ph-86}" width="205" height="74" rx="10" fill="#ffffff" stroke="#e6e4f5"/>
  <circle cx="{pad_l+pw-197}" cy="{pad_t+ph-64}" r="5" fill="#3b2fc9"/>
  <text x="{pad_l+pw-185}" y="{pad_t+ph-60}" font-size="11" fill="#1e1a4d">ROC Curve (AUC {roc_auc:.4f})</text>
  <circle cx="{pad_l+pw-197}" cy="{pad_t+ph-44}" r="5" fill="#ff6b5a"/>
  <text x="{pad_l+pw-185}" y="{pad_t+ph-40}" font-size="11" fill="#1e1a4d">Threshold 0.50 (prod)</text>
  <circle cx="{pad_l+pw-197}" cy="{pad_t+ph-24}" r="5" fill="#16a372"/>
  <text x="{pad_l+pw-185}" y="{pad_t+ph-20}" font-size="11" fill="#1e1a4d">EER point ({eer_pt[0]*100:.2f}%)</text>
  <text x="{pad_l+pw/2}" y="{h-16}" font-size="12" font-weight="700" fill="#1e1a4d" text-anchor="middle">False Accept Rate (FAR)</text>
  <text x="20" y="{pad_t+ph/2}" font-size="12" font-weight="700" fill="#1e1a4d" text-anchor="middle" transform="rotate(-90 20 {pad_t+ph/2})">True Accept Rate (TAR / Recall)</text>
</svg>'''
    ROC_SVG.write_text(svg, encoding="utf-8")


def _write_dist_svg(same_scores: np.ndarray, diff_scores: np.ndarray, prod_thr: float, best_thr: float) -> None:
    CHARTS_DIR.mkdir(parents=True, exist_ok=True)
    w, h = 640, 400
    pad_l, pad_r, pad_t, pad_b = 64, 28, 48, 56
    pw, ph = w - pad_l - pad_r, h - pad_t - pad_b
    xmin, xmax = -0.3, 1.0
    bins = np.linspace(xmin, xmax, 40)
    hs, _ = np.histogram(same_scores, bins=bins, density=True)
    hd, _ = np.histogram(diff_scores, bins=bins, density=True)
    ymax = max(float(hs.max()), float(hd.max()), 1.0) * 1.1

    def sx(x: float) -> float:
        return pad_l + ((x - xmin) / (xmax - xmin)) * pw

    def sy(y: float) -> float:
        return pad_t + (1.0 - y / ymax) * ph

    bars = []
    bw = (pw / (len(bins) - 1)) * 0.92
    for i in range(len(bins) - 1):
        cx = sx(float(bins[i]))
        if hd[i] > 0:
            bars.append(f'<rect x="{cx:.1f}" y="{sy(float(hd[i])):.1f}" width="{bw:.1f}" height="{(pad_t+ph-sy(float(hd[i]))):.1f}" fill="#ff6b5a" opacity="0.55" rx="2"/>')
        if hs[i] > 0:
            bars.append(f'<rect x="{cx:.1f}" y="{sy(float(hs[i])):.1f}" width="{bw:.1f}" height="{(pad_t+ph-sy(float(hs[i]))):.1f}" fill="#3b2fc9" opacity="0.60" rx="2"/>')

    xticks = []
    for t in [-0.2, 0.0, 0.2, 0.4, 0.6, 0.8, 1.0]:
        gx = sx(t)
        xticks.append(f'<line x1="{gx:.1f}" y1="{pad_t}" x2="{gx:.1f}" y2="{pad_t+ph}" stroke="#eceaf7" stroke-width="1"/>')
        xticks.append(f'<text x="{gx:.1f}" y="{pad_t+ph+20}" font-size="11" fill="#6b6890" text-anchor="middle">{t:.1f}</text>')

    svg = f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" font-family="Plus Jakarta Sans, Arial, sans-serif">
  <rect width="{w}" height="{h}" rx="16" fill="#f9f9fd" stroke="#e6e4f5"/>
  <text x="{w/2}" y="28" font-size="15" font-weight="800" fill="#1e1a4d" text-anchor="middle">Cosine Similarity Distribution — Genuine vs. Impostor Pairs (LFW)</text>
  {''.join(xticks)}
  {''.join(bars)}
  <line x1="{sx(prod_thr):.1f}" y1="{pad_t}" x2="{sx(prod_thr):.1f}" y2="{pad_t+ph}" stroke="#1e1a4d" stroke-width="2" stroke-dasharray="6 4"/>
  <text x="{sx(prod_thr)+5:.1f}" y="{pad_t+14}" font-size="10" font-weight="700" fill="#1e1a4d">prod {prod_thr:.2f}</text>
  <line x1="{sx(best_thr):.1f}" y1="{pad_t}" x2="{sx(best_thr):.1f}" y2="{pad_t+ph}" stroke="#16a372" stroke-width="2"/>
  <text x="{sx(best_thr)-5:.1f}" y="{pad_t+28}" font-size="10" font-weight="700" fill="#16a372" text-anchor="end">best {best_thr:.2f}</text>
  <rect x="{pad_l+10}" y="{pad_t+6}" width="170" height="48" rx="8" fill="#ffffff" stroke="#e6e4f5"/>
  <rect x="{pad_l+20}" y="{pad_t+16}" width="12" height="12" rx="3" fill="#3b2fc9" opacity="0.75"/>
  <text x="{pad_l+38}" y="{pad_t+26}" font-size="11" fill="#1e1a4d">Same person (genuine)</text>
  <rect x="{pad_l+20}" y="{pad_t+34}" width="12" height="12" rx="3" fill="#ff6b5a" opacity="0.75"/>
  <text x="{pad_l+38}" y="{pad_t+44}" font-size="11" fill="#1e1a4d">Different (impostor)</text>
  <text x="{pad_l+pw/2}" y="{h-16}" font-size="12" font-weight="700" fill="#1e1a4d" text-anchor="middle">ArcFace Cosine Similarity</text>
  <text x="20" y="{pad_t+ph/2}" font-size="12" font-weight="700" fill="#1e1a4d" text-anchor="middle" transform="rotate(-90 20 {pad_t+ph/2})">Density</text>
</svg>'''
    DIST_SVG.write_text(svg, encoding="utf-8")


def render_markdown(data: dict) -> str:
    env = data["environment"]
    det = data["detection"]
    prod = data["production_threshold_metrics"]
    opt = data["optimal_threshold_metrics"]
    dist = data["score_distributions"]
    lat = data["real_image_latency_ms"]
    sweep = data["threshold_sweep"]

    lines = [
        "# PICPING Face Verification Accuracy Report (LFW)",
        "",
        f"Generated: `{data['generated_at']}`  ",
        f"Model: `{data['model']}` (`det_size=640x640`, `det_thresh=0.30`, 512-dim L2-normalized ArcFace)  ",
        f"Dataset: **LFW (`subset={data['subset']}`)** — **{data['pairs_total']:,} official pairs** (**{data['pairs_evaluated']:,} evaluated**, {data['pairs_skipped_no_face']} skipped due to no face detected)  ",
        f"Environment: `{env['os']}` · `{env['cpu_count']} logical CPUs` · Python `{env['python']}`",
        "",
        "> **Scope note:** LFW evaluates pairwise verification on public celebrity/news photographs. It measures real model accuracy and helps tune `FACE_MATCH_THRESHOLD`, but does **not** replace a consented evaluation on representative event/group photos.",
        "",
        "## Key Results",
        "",
        "| Metric | Value |",
        "| --- | ---: |",
        f"| **ROC-AUC** | **{data['roc_auc']:.5f}** |",
        f"| **Best Verification Accuracy** (at threshold `{opt['threshold']:.2f}`) | **{opt['accuracy']*100:.2f}%** |",
        f"| **Production Threshold (`{prod['threshold']:.2f}`) Accuracy** | **{prod['accuracy']*100:.2f}%** |",
        f"| **Equal Error Rate (EER)** (at threshold `{data['eer_threshold']:.3f}`) | **{data['eer']*100:.2f}%** |",
        f"| **TAR @ FAR = 1.0%** | **{data['tar_at_far_1pct']*100:.2f}%** |",
        f"| **TAR @ FAR = 0.1%** | **{data['tar_at_far_0_1pct']*100:.2f}%** |",
        f"| **Face Detection Rate** | **{det['detection_rate']*100:.2f}%** ({det['images_detected']:,} / {det['images_total']:,} images) |",
        f"| **Real-Image Latency (p50 / p95 / mean)** | **{lat['p50']} ms / {lat['p95']} ms / {lat['mean']} ms** |",
        "",
        "## ROC Curve & Similarity Distribution",
        "",
        "| ROC Curve | Score Distribution |",
        "| :---: | :---: |",
        "| ![ROC Curve](../docs/benchmarks/roc_curve.svg) | ![Score Distribution](../docs/benchmarks/score_distribution.svg) |",
        "",
        "## Production Threshold (`0.50`) vs Optimal Threshold",
        "",
        "| Metric | Production (`0.50`) | Optimal (`{:.2f}`) |".format(opt["threshold"]),
        "| --- | ---: | ---: |",
        f"| Accuracy | {prod['accuracy']*100:.2f}% | {opt['accuracy']*100:.2f}% |",
        f"| Precision | {prod['precision']*100:.2f}% | {opt['precision']*100:.2f}% |",
        f"| Recall / TAR | {prod['recall_tar']*100:.2f}% | {opt['recall_tar']*100:.2f}% |",
        f"| F1 Score | {prod['f1']*100:.2f}% | {opt['f1']*100:.2f}% |",
        f"| FAR (False Accept Rate) | {prod['far']*100:.2f}% | {opt['far']*100:.2f}% |",
        f"| FRR (False Reject Rate) | {prod['frr']*100:.2f}% | {opt['frr']*100:.2f}% |",
        f"| Confusion Matrix (`TP / TN / FP / FN`) | `{prod['tp']} / {prod['tn']} / {prod['fp']} / {prod['fn']}` | `{opt['tp']} / {opt['tn']} / {opt['fp']} / {opt['fn']}` |",
        "",
        "## Cosine Similarity Distributions",
        "",
        "| Pair Type | Mean | Std | Min | Max |",
        "| --- | ---: | ---: | ---: | ---: |",
        f"| Genuine (same person) | {dist['genuine']['mean']:.4f} | {dist['genuine']['std']:.4f} | {dist['genuine']['min']:.4f} | {dist['genuine']['max']:.4f} |",
        f"| Impostor (different people) | {dist['impostor']['mean']:.4f} | {dist['impostor']['std']:.4f} | {dist['impostor']['min']:.4f} | {dist['impostor']['max']:.4f} |",
        "",
        "## Threshold Sweep",
        "",
        "| Threshold | Accuracy | TAR (Recall) | FAR | FRR | F1 |",
        "| ---: | ---: | ---: | ---: | ---: | ---: |",
    ]
    for row in sweep:
        lines.append(
            f"| {row['threshold']:.2f} | {row['accuracy']*100:.2f}% | {row['recall_tar']*100:.2f}% | "
            f"{row['far']*100:.2f}% | {row['frr']*100:.2f}% | {row['f1']*100:.2f}% |"
        )
    lines += [
        "",
        "## Reproduce",
        "",
        "```powershell",
        f"backend\\venv\\Scripts\\python.exe backend/benchmarks/lfw_accuracy_benchmark.py --subset {data['subset']}",
        "```",
        "",
    ]
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--subset", choices=["test", "10_folds"], default="test")
    parser.add_argument("--max-pairs", type=int, default=0, help="0 = all pairs in subset")
    args = parser.parse_args()

    print(f"Fetching LFW pairs (subset={args.subset}) to ~/scikit_learn_data ...")
    t_dl = time.perf_counter()
    dataset = fetch_lfw_pairs(
        subset=args.subset,
        color=True,
        resize=1.0,
        slice_=(slice(0, 250), slice(0, 250)),
        funneled=True,
    )
    print(f"Loaded LFW pairs in {time.perf_counter()-t_dl:.1f}s: pairs={dataset.pairs.shape}, labels={dataset.target.shape}")

    pairs = dataset.pairs
    labels = dataset.target.astype(np.int32)
    if args.max_pairs and args.max_pairs < len(pairs):
        rng = np.random.default_rng(42)
        pos_idx = np.where(labels == 1)[0]
        neg_idx = np.where(labels == 0)[0]
        half = args.max_pairs // 2
        sel = np.concatenate([rng.choice(pos_idx, half, replace=False), rng.choice(neg_idx, half, replace=False)])
        sel.sort()
        pairs = pairs[sel]
        labels = labels[sel]

    # Warm up model once so load time doesn't skew latency stats
    _ = face_engine.get_face_app()

    # Deduplicate identical image arrays across pairs to avoid redundant inference
    cache: dict[bytes, np.ndarray | None] = {}
    latencies_ms: list[float] = []
    images_total = 0
    images_detected = 0

    t_start = time.perf_counter()
    pair_scores: list[float] = []
    pair_labels: list[int] = []
    skipped_pairs = 0

    def embed_rgb_float(arr: np.ndarray) -> np.ndarray | None:
        nonlocal images_total, images_detected
        u8 = np.clip(arr, 0, 255).astype(np.uint8) if arr.max() > 1.5 else np.clip(arr * 255.0, 0, 255).astype(np.uint8)
        key = u8.tobytes()
        if key in cache:
            return cache[key]
        images_total += 1
        bgr = cv2.cvtColor(u8, cv2.COLOR_RGB2BGR)
        ok, buf = cv2.imencode(".jpg", bgr, [int(cv2.IMWRITE_JPEG_QUALITY), 95])
        if not ok:
            cache[key] = None
            return None
        ts = time.perf_counter()
        faces = face_engine.detect_and_embed(buf.tobytes())
        latencies_ms.append((time.perf_counter() - ts) * 1000.0)
        best = _pick_largest_face(faces)
        if best is None:
            cache[key] = None
            return None
        images_detected += 1
        vec = np.asarray(best["embedding"], dtype=np.float32)
        n = float(np.linalg.norm(vec))
        vec = vec / (n if n > 1e-8 else 1.0)
        cache[key] = vec
        return vec

    n_pairs = len(pairs)
    for i in range(n_pairs):
        e1 = embed_rgb_float(pairs[i, 0])
        e2 = embed_rgb_float(pairs[i, 1])
        if e1 is None or e2 is None:
            skipped_pairs += 1
            continue
        pair_scores.append(float(np.dot(e1, e2)))
        pair_labels.append(int(labels[i]))
        if (i + 1) % 200 == 0 or (i + 1) == n_pairs:
            elapsed = time.perf_counter() - t_start
            print(f"  Progress: {i+1}/{n_pairs} pairs ({len(cache)} unique imgs, {elapsed:.1f}s)")

    scores = np.asarray(pair_scores, dtype=np.float32)
    y = np.asarray(pair_labels, dtype=np.int32)

    fpr, tpr, thresholds = roc_curve(y, scores)
    roc_auc = float(auc(fpr, tpr))
    fnr = 1.0 - tpr
    eer_idx = int(np.nanargmin(np.abs(fnr - fpr)))
    eer = float((fpr[eer_idx] + fnr[eer_idx]) / 2.0)
    eer_thr = float(thresholds[eer_idx])

    def tar_at_far(target_far: float) -> float:
        valid = np.where(fpr <= target_far)[0]
        return float(tpr[valid[-1]]) if len(valid) else 0.0

    prod_metrics = _metrics_at_threshold(scores, y, 0.50)

    sweep = [_metrics_at_threshold(scores, y, float(t)) for t in np.arange(0.20, 0.76, 0.05)]
    fine_thresholds = np.arange(0.15, 0.80, 0.01)
    best_metrics = max((_metrics_at_threshold(scores, y, float(t)) for t in fine_thresholds), key=lambda m: m["accuracy"])

    same = scores[y == 1]
    diff = scores[y == 0]

    data = {
        "generated_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "model": "InsightFace buffalo_sc (det_500m + ArcFace w600k_mbf.onnx)",
        "subset": args.subset,
        "pairs_total": int(n_pairs),
        "pairs_evaluated": int(len(y)),
        "pairs_skipped_no_face": int(skipped_pairs),
        "environment": {
            "os": f"{platform.system()} {platform.release()}",
            "cpu_count": os.cpu_count() or 1,
            "python": platform.python_version(),
        },
        "detection": {
            "images_total": int(images_total),
            "images_detected": int(images_detected),
            "detection_rate": round(images_detected / images_total, 5) if images_total else 0.0,
        },
        "roc_auc": round(roc_auc, 5),
        "eer": round(eer, 5),
        "eer_threshold": round(eer_thr, 4),
        "tar_at_far_1pct": round(tar_at_far(0.01), 5),
        "tar_at_far_0_1pct": round(tar_at_far(0.001), 5),
        "production_threshold_metrics": prod_metrics,
        "optimal_threshold_metrics": best_metrics,
        "score_distributions": {
            "genuine": {
                "mean": round(float(np.mean(same)), 4),
                "std": round(float(np.std(same)), 4),
                "min": round(float(np.min(same)), 4),
                "max": round(float(np.max(same)), 4),
            },
            "impostor": {
                "mean": round(float(np.mean(diff)), 4),
                "std": round(float(np.std(diff)), 4),
                "min": round(float(np.min(diff)), 4),
                "max": round(float(np.max(diff)), 4),
            },
        },
        "real_image_latency_ms": {
            "mean": round(statistics.mean(latencies_ms), 2) if latencies_ms else 0.0,
            "p50": round(_percentile(latencies_ms, 50), 2) if latencies_ms else 0.0,
            "p95": round(_percentile(latencies_ms, 95), 2) if latencies_ms else 0.0,
        },
        "threshold_sweep": sweep,
    }

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    RESULTS_JSON.write_text(json.dumps(data, indent=2), encoding="utf-8")
    REPORT_MD.write_text(render_markdown(data), encoding="utf-8")
    _write_roc_svg(fpr, tpr, roc_auc, (eer, 1.0 - eer), (prod_metrics["far"], prod_metrics["recall_tar"]))
    _write_dist_svg(same, diff, 0.50, best_metrics["threshold"])

    print("\n" + render_markdown(data))
    print(f"Saved: {RESULTS_JSON}, {REPORT_MD}, {ROC_SVG}, {DIST_SVG}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
