"""
Unit tests for the server-side live selfie challenge and removal of raw
embedding enrollment.
"""
import os
import sys

import numpy as np

os.environ.setdefault("DATABASE_URL", "postgresql://test:test@localhost:5432/test")
os.environ.setdefault("SUPABASE_URL", "https://example.supabase.co")
os.environ.setdefault("SUPABASE_SERVICE_ROLE_KEY", "test-service-role-key")
os.environ.setdefault("JWT_SECRET_KEY", "test-jwt-secret-key-for-unit-tests-only")

BACKEND_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
if BACKEND_DIR not in sys.path:
    sys.path.insert(0, BACKEND_DIR)

from app.main import app  # noqa: E402
from app.services import liveness_challenge  # noqa: E402


def _unit(seed: int) -> list[float]:
    rng = np.random.default_rng(seed)
    v = rng.normal(size=512).astype(np.float32)
    return (v / np.linalg.norm(v)).tolist()


def test_raw_embedding_endpoint_removed():
    routes = {(r.path, tuple(sorted(r.methods or []))) for r in app.routes}
    for path, methods in routes:
        if path == "/face-profile" and "POST" in methods:
            raise AssertionError("POST /face-profile raw embedding endpoint must be removed")
    assert any(path == "/face-profile/challenge" for path, _ in routes)


def test_challenge_roundtrip_and_replay_rejected():
    ch = liveness_challenge.issue_challenge("user-1")
    token = ch["challenge_token"]
    assert len(ch["poses"]) == 3
    payload = liveness_challenge.verify_and_consume_challenge(token, "user-1")
    assert payload["uid"] == "user-1"

    # Replay must fail
    try:
        liveness_challenge.verify_and_consume_challenge(token, "user-1")
        raise AssertionError("Replayed challenge token must be rejected")
    except ValueError:
        pass


def test_challenge_wrong_user_rejected():
    ch = liveness_challenge.issue_challenge("user-a")
    try:
        liveness_challenge.verify_and_consume_challenge(ch["challenge_token"], "user-b")
        raise AssertionError("Challenge token for another user must be rejected")
    except ValueError:
        pass


def test_challenge_pose_and_identity_validation():
    base = _unit(7)
    # Valid: center + left + right, same identity
    ok, err = liveness_challenge.validate_challenge_frames([
        {"embedding": base, "yaw_ratio": 0.02},
        {"embedding": base, "yaw_ratio": -0.25},
        {"embedding": base, "yaw_ratio": 0.24},
    ])
    assert ok and err is None, err

    # Static / no turn must fail
    ok, _ = liveness_challenge.validate_challenge_frames([
        {"embedding": base, "yaw_ratio": 0.01},
        {"embedding": base, "yaw_ratio": 0.03},
        {"embedding": base, "yaw_ratio": -0.02},
    ])
    assert not ok

    # Mixed identities must fail
    other = _unit(999)
    ok, _ = liveness_challenge.validate_challenge_frames([
        {"embedding": base, "yaw_ratio": 0.02},
        {"embedding": base, "yaw_ratio": -0.25},
        {"embedding": other, "yaw_ratio": 0.24},
    ])
    assert not ok


def test_yaw_ratio_estimator():
    frontal = [[30, 50], [70, 50], [50, 70], [35, 90], [65, 90]]
    left = [[30, 50], [70, 50], [38, 70], [35, 90], [65, 90]]
    right = [[30, 50], [70, 50], [62, 70], [35, 90], [65, 90]]
    assert abs(liveness_challenge.estimate_yaw_ratio(frontal)) < 1e-4
    assert liveness_challenge.estimate_yaw_ratio(left) < -0.2
    assert liveness_challenge.estimate_yaw_ratio(right) > 0.2
