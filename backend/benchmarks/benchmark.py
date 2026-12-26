"""
PICPING Performance & Crypto Benchmark Suite
============================================
Measures real performance of PICPING's core privacy-first pipeline on this machine:
  1. On-device ArcFace MobileFaceNet ONNX model (`w600k_mbf.onnx`) load & inference latency
  2. 512-dim L2-normalized cosine similarity matching throughput (vectorized NumPy)
  3. AES-256-GCM photo encryption & decryption throughput (exact 12B nonce + CT + 16B tag format)

Run from repository root:
  backend\\venv\\Scripts\\python.exe backend/benchmarks/benchmark.py
"""
from __future__ import annotations

import json
import os
import platform
import statistics
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

import numpy as np

REPO_ROOT = Path(__file__).resolve().parents[2]
MODEL_PATH = REPO_ROOT / "frontend" / "assets" / "models" / "w600k_mbf.onnx"
OUT_DIR = REPO_ROOT / "benchmarks"
RESULTS_JSON = OUT_DIR / "results.json"
REPORT_MD = OUT_DIR / "BENCHMARK_REPORT.md"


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


def benchmark_onnx_model(warmup: int = 5, runs: int = 30) -> dict:
    import onnxruntime as ort

    if not MODEL_PATH.exists():
        return {"available": False, "reason": f"Model not found at {MODEL_PATH}"}

    size_mb = round(MODEL_PATH.stat().st_size / (1024 * 1024), 2)

    t0 = time.perf_counter()
    opts = ort.SessionOptions()
    opts.intra_op_num_threads = max(1, (os.cpu_count() or 2) // 2)
    session = ort.InferenceSession(
        str(MODEL_PATH),
        sess_options=opts,
        providers=["CPUExecutionProvider"],
    )
    load_ms = (time.perf_counter() - t0) * 1000.0

    input_meta = session.get_inputs()[0]
    output_meta = session.get_outputs()[0]
    input_name = input_meta.name

    rng = np.random.default_rng(12345)
    sample = rng.uniform(-1.0, 1.0, size=(1, 3, 112, 112)).astype(np.float32)

    for _ in range(warmup):
        session.run(None, {input_name: sample})

    latencies_ms: list[float] = []
    first_emb = None
    last_emb = None
    for _ in range(runs):
        ts = time.perf_counter()
        out = session.run(None, {input_name: sample})[0].reshape(-1)
        latencies_ms.append((time.perf_counter() - ts) * 1000.0)
        norm = float(np.linalg.norm(out))
        normed = out / (norm if norm > 1e-8 else 1.0)
        if first_emb is None:
            first_emb = normed
        last_emb = normed

    det_cos = float(np.dot(first_emb, last_emb))
    mean_ms = statistics.mean(latencies_ms)
    return {
        "available": True,
        "model_file": "frontend/assets/models/w600k_mbf.onnx",
        "model_size_mb": size_mb,
        "input_name": input_name,
        "input_shape": list(input_meta.shape),
        "output_shape": list(output_meta.shape),
        "embedding_dim": int(first_emb.shape[0]),
        "provider": "CPUExecutionProvider",
        "threads": opts.intra_op_num_threads,
        "warmup_runs": warmup,
        "measured_runs": runs,
        "load_time_ms": round(load_ms, 2),
        "mean_ms": round(mean_ms, 2),
        "p50_ms": round(_percentile(latencies_ms, 50), 2),
        "p95_ms": round(_percentile(latencies_ms, 95), 2),
        "p99_ms": round(_percentile(latencies_ms, 99), 2),
        "min_ms": round(min(latencies_ms), 2),
        "max_ms": round(max(latencies_ms), 2),
        "throughput_faces_per_sec": round(1000.0 / mean_ms, 2),
        "determinism_cosine": round(det_cos, 6),
    }


def benchmark_cosine_matching(repeats: int = 50) -> list[dict]:
    rng = np.random.default_rng(7)
    results = []
    for n in (10, 100, 1_000, 10_000):
        gallery = rng.normal(size=(n, 512)).astype(np.float32)
        gallery /= np.linalg.norm(gallery, axis=1, keepdims=True)
        query = rng.normal(size=(512,)).astype(np.float32)
        query /= np.linalg.norm(query)

        # Warmup
        _ = gallery @ query

        times_ms = []
        for _ in range(repeats):
            t0 = time.perf_counter()
            scores = gallery @ query
            _ = int(np.argmax(scores))
            times_ms.append((time.perf_counter() - t0) * 1000.0)

        mean_ms = statistics.mean(times_ms)
        throughput = (n / mean_ms) * 1000.0
        results.append({
            "gallery_size": n,
            "mean_ms": round(mean_ms, 4),
            "p95_ms": round(_percentile(times_ms, 95), 4),
            "comparisons_per_sec": int(round(throughput)),
        })
    return results


def benchmark_aes_gcm(repeats: int = 20) -> dict:
    try:
        from cryptography.hazmat.primitives.ciphers.aead import AESGCM
    except ImportError:
        return {"available": False, "reason": "cryptography package not installed"}

    key = os.urandom(32)
    aesgcm = AESGCM(key)
    sizes = [
        ("100 KB (compressed)", 100 * 1024),
        ("500 KB (typical phone photo)", 500 * 1024),
        ("2 MB (high-res photo)", 2 * 1024 * 1024),
    ]
    rows = []
    for label, nbytes in sizes:
        payload = os.urandom(nbytes)
        enc_times = []
        dec_times = []
        for _ in range(repeats):
            nonce = os.urandom(12)
            t0 = time.perf_counter()
            ct = aesgcm.encrypt(nonce, payload, None)
            blob = nonce + ct  # exact PICPING format: [12B nonce][ciphertext][16B tag]
            enc_times.append((time.perf_counter() - t0) * 1000.0)

            t1 = time.perf_counter()
            plain = aesgcm.decrypt(blob[:12], blob[12:], None)
            dec_times.append((time.perf_counter() - t1) * 1000.0)
            assert len(plain) == nbytes

        enc_mean = statistics.mean(enc_times)
        dec_mean = statistics.mean(dec_times)
        mb = nbytes / (1024 * 1024)
        rows.append({
            "payload_label": label,
            "payload_bytes": nbytes,
            "overhead_bytes": 28,
            "encrypt_mean_ms": round(enc_mean, 3),
            "encrypt_mb_per_sec": round(mb / (enc_mean / 1000.0), 1),
            "decrypt_mean_ms": round(dec_mean, 3),
            "decrypt_mb_per_sec": round(mb / (dec_mean / 1000.0), 1),
            "roundtrip_verified": True,
        })
    return {"available": True, "algorithm": "AES-256-GCM", "wire_format": "12B nonce + ciphertext + 16B tag", "results": rows}


def render_markdown(data: dict) -> str:
    env = data["environment"]
    onnx = data["onnx_face_embedding"]
    match_rows = data["cosine_matching"]
    crypto = data["aes_256_gcm"]

    lines = [
        "# PICPING Benchmark Report",
        "",
        f"Generated: `{data['generated_at']}`  ",
        f"Environment: `{env['os']}` · `{env['processor']}` · `{env['cpu_count']} logical CPUs` · Python `{env['python']}`",
        "",
        "> **Scope note:** This is a micro-benchmark of model inference speed, vector matching throughput, and AES-256-GCM encryption/decryption overhead on synthetic inputs. Real-world recognition accuracy (FAR/FRR/TAR@FAR) requires evaluation on a consented, representative event photo dataset.",
        "",
        "## 1. ArcFace MobileFaceNet ONNX Inference (`w600k_mbf.onnx`)",
        "",
    ]

    if onnx.get("available"):
        lines += [
            "| Metric | Value |",
            "|---|---|",
            f"| Model file | `{onnx['model_file']}` ({onnx['model_size_mb']} MB) |",
            f"| Embedding dimension | `{onnx['embedding_dim']}` (L2-normalized float32) |",
            f"| Provider / threads | `{onnx['provider']}` ({onnx['threads']} threads) |",
            f"| Cold session load | **{onnx['load_time_ms']} ms** |",
            f"| Mean latency ({onnx['measured_runs']} runs) | **{onnx['mean_ms']} ms** |",
            f"| Median (p50) | **{onnx['p50_ms']} ms** |",
            f"| p95 / p99 | {onnx['p95_ms']} ms / {onnx['p99_ms']} ms |",
            f"| Min / Max | {onnx['min_ms']} ms / {onnx['max_ms']} ms |",
            f"| Throughput | **{onnx['throughput_faces_per_sec']} faces/sec** |",
            f"| Determinism (cosine sim) | `{onnx['determinism_cosine']}` |",
            "",
        ]
    else:
        lines += [f"_Unavailable: {onnx.get('reason')}_", ""]

    lines += [
        "## 2. Cosine Similarity Matching Throughput (512-dim float32)",
        "",
        "| Enrolled Embeddings | Mean Latency (ms) | p95 Latency (ms) | Throughput (comparisons/sec) |",
        "|---:|---:|---:|---:|",
    ]
    for row in match_rows:
        lines.append(
            f"| {row['gallery_size']:,} | {row['mean_ms']:.4f} | {row['p95_ms']:.4f} | {row['comparisons_per_sec']:,} |"
        )
    lines.append("")

    lines += ["## 3. Client-Side Photo Encryption (AES-256-GCM)", ""]
    if crypto.get("available"):
        lines += [
            f"Wire format: `{crypto['wire_format']}` (28 bytes total overhead per photo).",
            "",
            "| Photo Size | Encrypt Mean (ms) | Encrypt (MB/s) | Decrypt Mean (ms) | Decrypt (MB/s) | Verified |",
            "|---|---:|---:|---:|---:|:---:|",
        ]
        for row in crypto["results"]:
            lines.append(
                f"| {row['payload_label']} | {row['encrypt_mean_ms']:.3f} | {row['encrypt_mb_per_sec']:.1f} | "
                f"{row['decrypt_mean_ms']:.3f} | {row['decrypt_mb_per_sec']:.1f} | {'✅' if row['roundtrip_verified'] else '❌'} |"
            )
        lines.append("")
    else:
        lines += [f"_Unavailable: {crypto.get('reason')}_", ""]

    lines += [
        "## Reproduce",
        "",
        "```powershell",
        "backend\\venv\\Scripts\\python.exe backend/benchmarks/benchmark.py",
        "```",
        "",
    ]
    return "\n".join(lines)


def main() -> int:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    data = {
        "generated_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "environment": {
            "os": f"{platform.system()} {platform.release()}",
            "machine": platform.machine(),
            "processor": platform.processor() or "Unknown CPU",
            "cpu_count": os.cpu_count() or 1,
            "python": platform.python_version(),
        },
        "onnx_face_embedding": benchmark_onnx_model(),
        "cosine_matching": benchmark_cosine_matching(),
        "aes_256_gcm": benchmark_aes_gcm(),
    }
    RESULTS_JSON.write_text(json.dumps(data, indent=2), encoding="utf-8")
    REPORT_MD.write_text(render_markdown(data), encoding="utf-8")
    print(f"Wrote {RESULTS_JSON}")
    print(f"Wrote {REPORT_MD}")
    print(render_markdown(data))
    return 0


if __name__ == "__main__":
    sys.exit(main())
