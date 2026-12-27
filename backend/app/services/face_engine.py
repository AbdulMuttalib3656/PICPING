"""
Face detection + embedding using InsightFace (ArcFace, 512-dim, ONNX Runtime).
Configured with det_size=(640, 640) and det_thresh=0.30 for high recall across
group photographs (20-30 people), side angles, small faces, and varying lighting.
"""
import gc
import logging
import threading
import numpy as np
import cv2
from insightface.app import FaceAnalysis

logger = logging.getLogger(__name__)

_face_app: FaceAnalysis | None = None
_processing_lock = threading.Lock()

# Preserve high-resolution details for distant/small faces in large group photos
_MAX_DIM = 1600


def get_face_app() -> FaceAnalysis:
    """Singleton loader for InsightFace with CPU provider."""
    global _face_app
    if _face_app is None:
        logger.info("Initializing InsightFace buffalo_sc with 640x640 detection (det_thresh=0.30)...")
        _face_app = FaceAnalysis(
            name="buffalo_sc",
            providers=["CPUExecutionProvider"],
            allowed_modules=["detection", "recognition"],
        )
        # det_thresh=0.30 allows detecting small, side-angle, and distant faces in group photos
        _face_app.prepare(ctx_id=0, det_size=(640, 640), det_thresh=0.30)
        logger.info("InsightFace buffalo_sc initialized successfully.")
    return _face_app


def detect_and_embed(image_bytes: bytes) -> list[dict]:
    """
    Detects all candidate faces in raw image bytes and returns 512-dim ArcFace embeddings.
    
    Returns:
        List of dicts: [
            {
                "embedding": list[float] (512-dim L2-normalized vector),
                "bbox": [x, y, w, h],
                "det_score": float
            }, ...
        ]
    """
    arr = np.frombuffer(image_bytes, dtype=np.uint8)
    img = cv2.imdecode(arr, cv2.IMREAD_COLOR)
    del arr
    if img is None:
        raise ValueError("Could not decode image bytes")

    try:
        # Scale image if exceeding _MAX_DIM while preserving high-resolution details
        h, w = img.shape[:2]
        if max(h, w) > _MAX_DIM:
            scale = _MAX_DIM / max(h, w)
            new_w, new_h = int(w * scale), int(h * scale)
            img = cv2.resize(img, (new_w, new_h), interpolation=cv2.INTER_AREA)

        app = get_face_app()
        with _processing_lock:
            faces = app.get(img)

        results = []
        for face in faces:
            x1, y1, x2, y2 = face.bbox.astype(int)
            normed_emb = face.normed_embedding
            if isinstance(normed_emb, np.ndarray):
                emb_list = normed_emb.tolist()
            else:
                emb_list = list(normed_emb)

            det_score = float(face.det_score) if hasattr(face, "det_score") else 1.0
            kps_list = (
                face.kps.astype(float).tolist()
                if hasattr(face, "kps") and face.kps is not None
                else None
            )

            results.append({
                "embedding": emb_list,
                "bbox": [int(x1), int(y1), int(x2 - x1), int(y2 - y1)],
                "det_score": det_score,
                "kps": kps_list,
            })

        return results

    finally:
        del img
        gc.collect()


def cosine_similarity(a: list[float] | np.ndarray, b: list[float] | np.ndarray) -> float:
    """Calculates cosine similarity between two 512-dim vectors."""
    va = np.asarray(a, dtype=np.float32)
    vb = np.asarray(b, dtype=np.float32)
    denom = np.linalg.norm(va) * np.linalg.norm(vb)
    if denom < 1e-8:
        return 0.0
    return float(np.dot(va, vb) / denom)
