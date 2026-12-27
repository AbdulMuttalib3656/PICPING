"""
Parity test comparing PICPING mobile 5-point ArcFace alignment algorithm
(exact port of frontend/lib/services/face_alignment.dart) against the server's
InsightFace `buffalo_sc` (`face_align.norm_crop` + `ArcFaceONNX.get_feat`).

Also measures the improvement over the previous unaligned bbox-crop approach.
"""
from __future__ import annotations

import os
import sys
from pathlib import Path

import cv2
import numpy as np

REPO_ROOT = Path(__file__).resolve().parents[2]
BACKEND_DIR = REPO_ROOT / "backend"
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from insightface.utils import face_align  # noqa: E402
from app.services import face_engine  # noqa: E402

ARCFACE_DST_112 = np.array(
    [
        [38.2946, 51.6963],
        [73.5318, 51.5014],
        [56.0252, 71.7366],
        [41.5493, 92.3655],
        [70.7299, 92.2041],
    ],
    dtype=np.float64,
)


def mobile_similarity_transform(src: np.ndarray, dst: np.ndarray) -> tuple[float, float, float, float]:
    """Exact port of computeSimilarityTransform() in face_alignment.dart."""
    src = src.astype(np.float64)
    dst = dst.astype(np.float64)
    ms = src.mean(axis=0)
    md = dst.mean(axis=0)
    sc = src - ms
    dc = dst - md
    var_src = float(np.sum(sc[:, 0] ** 2 + sc[:, 1] ** 2))
    num_a = float(np.sum(sc[:, 0] * dc[:, 0] + sc[:, 1] * dc[:, 1]))
    num_b = float(np.sum(sc[:, 0] * dc[:, 1] - sc[:, 1] * dc[:, 0]))
    a = num_a / var_src
    b = num_b / var_src
    tx = float(md[0] - (a * ms[0] - b * ms[1]))
    ty = float(md[1] - (b * ms[0] + a * ms[1]))
    return a, b, tx, ty


def mobile_align_and_tensor(bgr_img: np.ndarray, kps: np.ndarray) -> np.ndarray:
    """Exact port of alignFaceTo112() + toArcFaceNchwFloat32() in face_alignment.dart."""
    rgb = cv2.cvtColor(bgr_img, cv2.COLOR_BGR2RGB).astype(np.float64)
    h, w, _ = rgb.shape
    a, b, tx, ty = mobile_similarity_transform(kps, ARCFACE_DST_112)
    det = a * a + b * b
    ys, xs = np.mgrid[0:112, 0:112].astype(np.float64)
    ux = xs - tx
    uy = ys - ty
    sx = (a * ux + b * uy) / det
    sy = (-b * ux + a * uy) / det

    valid = (sx >= 0) & (sy >= 0) & (sx <= w - 1) & (sy <= h - 1)
    sx_c = np.clip(sx, 0, w - 1)
    sy_c = np.clip(sy, 0, h - 1)
    x0 = np.floor(sx_c).astype(np.int32)
    y0 = np.floor(sy_c).astype(np.int32)
    x1 = np.clip(x0 + 1, 0, w - 1)
    y1 = np.clip(y0 + 1, 0, h - 1)
    fx = (sx_c - x0)[..., None]
    fy = (sy_c - y0)[..., None]

    out = (
        rgb[y0, x0] * (1 - fx) * (1 - fy)
        + rgb[y0, x1] * fx * (1 - fy)
        + rgb[y1, x0] * (1 - fx) * fy
        + rgb[y1, x1] * fx * fy
    )
    out = np.round(out).clip(0, 255)
    out[~valid] = 0.0
    # NCHW float32 normalized to [-1, 1]
    tensor = ((out - 127.5) / 127.5).transpose(2, 0, 1)[None, ...].astype(np.float32)
    return tensor


def _cosine(u: np.ndarray, v: np.ndarray) -> float:
    return float(np.dot(u, v) / (np.linalg.norm(u) * np.linalg.norm(v)))


def run_parity_test() -> None:
    sample_img = (
        REPO_ROOT
        / "backend"
        / "venv"
        / "Lib"
        / "site-packages"
        / "insightface"
        / "data"
        / "images"
        / "t1.jpg"
    )
    assert sample_img.exists(), f"Missing sample image: {sample_img}"
    bgr = cv2.imread(str(sample_img))
    app = face_engine.get_face_app()
    rec_model = app.models["recognition"]
    faces = app.get(bgr)
    assert len(faces) >= 3, f"Expected >=3 faces in t1.jpg, got {len(faces)}"

    aligned_sims = []
    bbox_sims = []
    for f in faces:
        server_emb = f.normed_embedding
        # Server aligned crop reference
        server_crop = face_align.norm_crop(bgr, landmark=f.kps, image_size=112)
        assert server_crop.shape == (112, 112, 3)

        # Mobile 5-point aligned embedding
        mob_tensor = mobile_align_and_tensor(bgr, f.kps)
        mob_out = rec_model.session.run(rec_model.output_names, {rec_model.input_name: mob_tensor})[0].reshape(-1)
        aligned_sims.append(_cosine(server_emb, mob_out))

        # Old mobile bbox-crop (unaligned) embedding for comparison
        x1, y1, x2, y2 = np.clip(f.bbox.astype(int), [0, 0, 0, 0], [bgr.shape[1]-1, bgr.shape[0]-1, bgr.shape[1], bgr.shape[0]])
        crop = cv2.resize(cv2.cvtColor(bgr[y1:y2, x1:x2], cv2.COLOR_BGR2RGB), (112, 112))
        bbox_tensor = ((crop.astype(np.float32) - 127.5) / 127.5).transpose(2, 0, 1)[None, ...]
        bbox_out = rec_model.session.run(rec_model.output_names, {rec_model.input_name: bbox_tensor})[0].reshape(-1)
        bbox_sims.append(_cosine(server_emb, bbox_out))

    min_aligned = min(aligned_sims)
    mean_aligned = float(np.mean(aligned_sims))
    mean_bbox = float(np.mean(bbox_sims))
    print(f"Parity across {len(faces)} faces in t1.jpg:")
    print(f"  Aligned mobile vs server cosine: min={min_aligned:.6f} mean={mean_aligned:.6f}")
    print(f"  Old bbox crop vs server cosine:  min={min(bbox_sims):.6f} mean={mean_bbox:.6f}")
    assert min_aligned >= 0.995, f"Parity too low: {min_aligned}"
    assert mean_aligned > mean_bbox, "5-point alignment must beat unaligned bbox crop"


def test_mobile_server_alignment_parity() -> None:
    run_parity_test()


if __name__ == "__main__":
    run_parity_test()
    print("PASS: test_mobile_server_alignment_parity")
