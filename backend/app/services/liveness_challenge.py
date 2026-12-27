"""
Lightweight, free-tier server-side live selfie challenge for face enrollment.

How it works:
  1. Client calls GET /face-profile/challenge (authenticated).
  2. Server issues a short-lived (120 s), single-use, HMAC-SHA256 signed token
     bound to `user_id`, a random nonce, and a randomized 3-pose sequence
     (["center", "turn_left", "turn_right"] or ["center", "turn_right", "turn_left"]).
  3. On POST /face-profile/upload, the server verifies:
       - Token signature, expiry, user binding, and single-use nonce (replay check)
       - At least 3 distinct frames (SHA-256 deduplicated)
       - Exactly one face per frame with 5-point landmarks
       - Head-pose variation: one near-frontal frame (|yaw_ratio| <= 0.22) AND
         two opposite side turns (min <= -0.10, max >= +0.10, delta >= 0.30)
       - Identity consistency across all accepted frames vs. the frontal frame
         (cosine similarity >= 0.35)

What this CANNOT stop (known limitations):
  - High-resolution video replay of someone else turning their head on a screen
  - A printed photo rotated/bent left and right in front of the camera
  - Virtual webcam injection or real-time deepfake video
  - Restarting the server clears the in-memory consumed-nonce set until token expiry
  True presentation-attack detection (PAD) requires certified anti-spoofing
  models or depth/IR hardware beyond a free CPU tier.
"""
from __future__ import annotations

import base64
import hashlib
import hmac
import json
import secrets
import threading
import time
from typing import Any

import numpy as np

from app.core.config import settings

CHALLENGE_TTL_SECONDS = 120
_MAX_CONSUMED_CACHE = 10_000

_lock = threading.Lock()
_consumed_nonces: dict[str, float] = {}  # nonce -> expiry timestamp


def _b64url_encode(raw: bytes) -> str:
    return base64.urlsafe_b64encode(raw).rstrip(b"=").decode("ascii")


def _b64url_decode(s: str) -> bytes:
    pad = "=" * ((4 - len(s) % 4) % 4)
    return base64.urlsafe_b64decode(s + pad)


def _sign(payload_b64: str) -> str:
    mac = hmac.new(
        settings.JWT_SECRET_KEY.encode("utf-8"),
        f"picping-liveness:{payload_b64}".encode("utf-8"),
        hashlib.sha256,
    ).digest()
    return _b64url_encode(mac)


def _prune_expired(now: float) -> None:
    expired = [k for k, exp in _consumed_nonces.items() if exp <= now]
    for k in expired:
        _consumed_nonces.pop(k, None)
    if len(_consumed_nonces) > _MAX_CONSUMED_CACHE:
        oldest = sorted(_consumed_nonces.items(), key=lambda kv: kv[1])[: len(_consumed_nonces) - _MAX_CONSUMED_CACHE]
        for k, _ in oldest:
            _consumed_nonces.pop(k, None)


def issue_challenge(user_id: str) -> dict[str, Any]:
    """Create a signed, single-use 3-pose enrollment challenge."""
    now = int(time.time())
    exp = now + CHALLENGE_TTL_SECONDS
    if secrets.randbelow(2) == 0:
        poses = ["center", "turn_left", "turn_right"]
    else:
        poses = ["center", "turn_right", "turn_left"]

    payload = {
        "uid": str(user_id),
        "nonce": secrets.token_urlsafe(16),
        "poses": poses,
        "iat": now,
        "exp": exp,
    }
    payload_b64 = _b64url_encode(json.dumps(payload, separators=(",", ":")).encode("utf-8"))
    token = f"{payload_b64}.{_sign(payload_b64)}"
    return {
        "challenge_token": token,
        "poses": poses,
        "expires_in_seconds": CHALLENGE_TTL_SECONDS,
    }


def verify_and_consume_challenge(token: str, user_id: str) -> dict[str, Any]:
    """
    Verify signature, expiry, user ownership, and mark nonce consumed.
    Raises ValueError with a safe user-facing message on any failure.
    """
    if not token or "." not in token:
        raise ValueError("Missing or malformed live selfie challenge token.")

    parts = token.split(".", 1)
    if len(parts) != 2:
        raise ValueError("Malformed live selfie challenge token.")
    payload_b64, sig = parts
    expected_sig = _sign(payload_b64)
    if not hmac.compare_digest(sig, expected_sig):
        raise ValueError("Invalid live selfie challenge token signature.")

    try:
        payload = json.loads(_b64url_decode(payload_b64).decode("utf-8"))
    except Exception:
        raise ValueError("Could not decode live selfie challenge token.")

    now = time.time()
    exp = float(payload.get("exp", 0))
    if exp <= now:
        raise ValueError("Live selfie challenge expired. Please start a new challenge.")

    if str(payload.get("uid", "")) != str(user_id):
        raise ValueError("Live selfie challenge does not belong to this account.")

    nonce = str(payload.get("nonce", ""))
    if not nonce:
        raise ValueError("Live selfie challenge is missing a nonce.")

    with _lock:
        _prune_expired(now)
        if nonce in _consumed_nonces:
            raise ValueError("Live selfie challenge was already used. Please start a new one.")
        _consumed_nonces[nonce] = exp

    return payload


def estimate_yaw_ratio(kps: list[list[float]] | np.ndarray | None) -> float | None:
    """
    Estimate normalized horizontal head yaw from 5-point landmarks
    [left_eye, right_eye, nose, left_mouth, right_mouth].

    Returns roughly:
       0.0 when facing straight ahead
      < 0  when nose shifts toward the left side of the image
      > 0  when nose shifts toward the right side of the image
    """
    if kps is None:
        return None
    pts = np.asarray(kps, dtype=np.float32)
    if pts.shape != (5, 2):
        return None
    eye_l, eye_r, nose = pts[0], pts[1], pts[2]
    inter_eye = float(np.linalg.norm(eye_r - eye_l))
    if inter_eye < 1e-3:
        return None
    mid_eye_x = float((eye_l[0] + eye_r[0]) / 2.0)
    return float((nose[0] - mid_eye_x) / inter_eye)


def validate_challenge_frames(
    samples: list[dict[str, Any]],
    min_identity_similarity: float = 0.35,
) -> tuple[bool, str | None]:
    """
    Validate that accepted enrollment frames satisfy a live 3-pose check.
    Each sample dict must contain: {"embedding": list[float], "yaw_ratio": float | None}.
    """
    if len(samples) < 3:
        return False, "At least 3 valid live selfie frames (center, left, right) are required."

    yaws = [s["yaw_ratio"] for s in samples if s.get("yaw_ratio") is not None]
    if len(yaws) < 3:
        return False, "Could not estimate head pose from the submitted frames."

    frontal = min(samples, key=lambda s: abs(s["yaw_ratio"]) if s.get("yaw_ratio") is not None else 999.0)
    if abs(frontal["yaw_ratio"]) > 0.22:
        return False, "Live challenge requires a clear front-facing frame."

    min_yaw = min(yaws)
    max_yaw = max(yaws)
    if min_yaw > -0.10 or max_yaw < 0.10 or (max_yaw - min_yaw) < 0.30:
        return (
            False,
            "Live challenge failed: please turn your head clearly to both left and right sides.",
        )

    ref = np.asarray(frontal["embedding"], dtype=np.float32)
    ref_norm = float(np.linalg.norm(ref))
    if ref_norm < 1e-8:
        return False, "Invalid reference face embedding."
    ref = ref / ref_norm

    for s in samples:
        vec = np.asarray(s["embedding"], dtype=np.float32)
        vnorm = float(np.linalg.norm(vec))
        if vnorm < 1e-8:
            return False, "Invalid face embedding in challenge frames."
        sim = float(np.dot(ref, vec / vnorm))
        if sim < min_identity_similarity:
            return (
                False,
                "All challenge frames must show the same person. Please retry alone in good lighting.",
            )

    return True, None
