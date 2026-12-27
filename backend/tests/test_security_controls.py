"""
Unit tests for rate limiting and CSPRNG room code generation.
"""
import inspect
import os
import sys
from unittest.mock import MagicMock

from fastapi import HTTPException

os.environ.setdefault("DATABASE_URL", "postgresql://test:test@localhost:5432/test")
os.environ.setdefault("SUPABASE_URL", "https://example.supabase.co")
os.environ.setdefault("SUPABASE_SERVICE_ROLE_KEY", "test-service-role-key")
os.environ.setdefault("JWT_SECRET_KEY", "test-jwt-secret-key-for-unit-tests-only")

BACKEND_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
if BACKEND_DIR not in sys.path:
    sys.path.insert(0, BACKEND_DIR)

from app.services import rate_limit, room_code  # noqa: E402


def test_room_code_uses_secrets_not_random():
    src = inspect.getsource(room_code)
    assert "import secrets" in src
    assert "random.randint" not in src

    db = MagicMock()
    db.query.return_value.filter.return_value.first.side_effect = [object(), None]
    code = room_code.generate_unique_room_code(db)
    assert len(code) == 6 and code.isdigit()


def test_sliding_window_limiter_enforces_and_resets():
    lim = rate_limit.SlidingWindowLimiter(max_requests=3, window_seconds=60)
    assert lim.check("k1", now=0.0) == (True, 0)
    assert lim.check("k1", now=10.0) == (True, 0)
    assert lim.check("k1", now=20.0) == (True, 0)
    allowed, retry = lim.check("k1", now=25.0)
    assert not allowed and retry >= 30
    # Independent key is unaffected
    assert lim.check("k2", now=25.0) == (True, 0)
    # After window expires, requests are allowed again
    assert lim.check("k1", now=61.0) == (True, 0)


def test_default_face_match_threshold_is_035():
    from app.core.config import Settings

    s = Settings(
        DATABASE_URL="postgresql://test:test@localhost:5432/test",
        SUPABASE_URL="https://example.supabase.co",
        SUPABASE_SERVICE_ROLE_KEY="test-key",
        JWT_SECRET_KEY="test-secret",
        _env_file=None,
    )
    assert s.FACE_MATCH_THRESHOLD == 0.35
    env_example = open(os.path.join(BACKEND_DIR, ".env.example"), encoding="utf-8").read()
    assert "FACE_MATCH_THRESHOLD=0.35" in env_example


def test_enforce_rate_limit_raises_429():
    lim = rate_limit.SlidingWindowLimiter(max_requests=1, window_seconds=60)
    rate_limit.enforce_rate_limit(lim, "u1", "slow down")
    try:
        rate_limit.enforce_rate_limit(lim, "u1", "slow down")
        raise AssertionError("Expected HTTPException 429")
    except HTTPException as exc:
        assert exc.status_code == 429
        assert "Retry-After" in (exc.headers or {})
