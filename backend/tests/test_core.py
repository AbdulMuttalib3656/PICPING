"""
Unit tests for PICPING core logic (runs offline without Postgres or Supabase).
"""
import os
import sys
import uuid
from unittest.mock import MagicMock

import numpy as np

# Ensure env vars exist before importing app config in CI / local offline runs
os.environ.setdefault("DATABASE_URL", "postgresql://test:test@localhost:5432/test")
os.environ.setdefault("SUPABASE_URL", "https://example.supabase.co")
os.environ.setdefault("SUPABASE_SERVICE_ROLE_KEY", "test-service-role-key")
os.environ.setdefault("JWT_SECRET_KEY", "test-jwt-secret-key-for-unit-tests-only")

BACKEND_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
if BACKEND_DIR not in sys.path:
    sys.path.insert(0, BACKEND_DIR)

from app.core.security import (  # noqa: E402
    create_access_token,
    decode_access_token,
    hash_password,
    verify_password,
)
from app.services.room_code import generate_unique_room_code  # noqa: E402
from app.workers.process_photo import _cosine_similarity  # noqa: E402


def test_cosine_similarity_identical():
    rng = np.random.default_rng(42)
    vec = rng.normal(size=512).astype(np.float32)
    vec /= np.linalg.norm(vec)
    score = _cosine_similarity(vec.tolist(), vec.tolist())
    assert abs(score - 1.0) < 1e-5


def test_cosine_similarity_orthogonal():
    a = [0.0] * 512
    b = [0.0] * 512
    a[0] = 1.0
    b[1] = 1.0
    assert abs(_cosine_similarity(a, b)) < 1e-6


def test_cosine_similarity_zero_vector():
    zero = [0.0] * 512
    unit = [0.0] * 512
    unit[0] = 1.0
    assert _cosine_similarity(zero, unit) == 0.0


def test_cosine_similarity_opposite():
    a = [0.0] * 512
    b = [0.0] * 512
    a[0] = 1.0
    b[0] = -1.0
    assert abs(_cosine_similarity(a, b) + 1.0) < 1e-6


def test_password_hash_and_verify():
    pw = "SuperSecret!123"
    hashed = hash_password(pw)
    assert hashed != pw
    assert verify_password(pw, hashed) is True
    assert verify_password("WrongPassword", hashed) is False


def test_jwt_roundtrip():
    uid = uuid.uuid4()
    token = create_access_token(uid)
    assert isinstance(token, str) and len(token) > 20
    decoded = decode_access_token(token)
    assert decoded == uid


def test_room_code_is_six_digits():
    db = MagicMock()
    db.query.return_value.filter.return_value.first.return_value = None
    code = generate_unique_room_code(db)
    assert len(code) == 6
    assert code.isdigit()


def test_health_endpoint():
    from fastapi.testclient import TestClient
    from app.main import app

    # Skip startup side effects (Postgres/Supabase) for unit test
    client = TestClient(app)
    res = client.get("/health")
    assert res.status_code == 200
    body = res.json()
    assert body["status"] == "ok"
    assert body["app"] == "PICPING"
    assert "version" in body
