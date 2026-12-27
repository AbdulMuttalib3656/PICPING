"""
Lightweight in-memory sliding-window rate limiter (zero extra cost/deps).

Designed for a single-process free-tier deployment (Render WEB_CONCURRENCY=1).
Limitation: state is stored in RAM per process, so limits reset on server
restart and are not shared across multiple horizontal replicas. A multi-worker
production deployment should use a shared store (e.g., Redis).
"""
from __future__ import annotations

import math
import threading
import time
from collections import deque

from fastapi import HTTPException, Request, status


class SlidingWindowLimiter:
    def __init__(self, max_requests: int, window_seconds: int, max_keys: int = 20_000):
        self.max_requests = max_requests
        self.window_seconds = window_seconds
        self.max_keys = max_keys
        self._hits: dict[str, deque[float]] = {}
        self._lock = threading.Lock()

    def check(self, key: str, now: float | None = None) -> tuple[bool, int]:
        """Record a hit for `key`. Returns (allowed, retry_after_seconds)."""
        ts = time.monotonic() if now is None else now
        cutoff = ts - self.window_seconds

        with self._lock:
            if len(self._hits) > self.max_keys:
                stale = [k for k, dq in self._hits.items() if not dq or dq[-1] <= cutoff]
                for k in stale:
                    self._hits.pop(k, None)

            dq = self._hits.get(key)
            if dq is None:
                dq = deque()
                self._hits[key] = dq

            while dq and dq[0] <= cutoff:
                dq.popleft()

            if len(dq) >= self.max_requests:
                retry_after = max(1, int(math.ceil(self.window_seconds - (ts - dq[0]))))
                return False, retry_after

            dq.append(ts)
            return True, 0

    def reset(self) -> None:
        with self._lock:
            self._hits.clear()


def client_ip(request: Request) -> str:
    """Resolve best-effort client IP (first X-Forwarded-For hop behind proxy)."""
    forwarded = request.headers.get("x-forwarded-for", "")
    if forwarded:
        first = forwarded.split(",")[0].strip()
        if first:
            return first
    return request.client.host if request.client else "unknown"


login_ip_limiter = SlidingWindowLimiter(max_requests=10, window_seconds=60)
login_email_limiter = SlidingWindowLimiter(max_requests=10, window_seconds=300)
room_join_user_limiter = SlidingWindowLimiter(max_requests=10, window_seconds=60)
room_join_ip_limiter = SlidingWindowLimiter(max_requests=20, window_seconds=60)


def enforce_rate_limit(limiter: SlidingWindowLimiter, key: str, message: str) -> None:
    allowed, retry_after = limiter.check(key)
    if not allowed:
        raise HTTPException(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            detail=message,
            headers={"Retry-After": str(retry_after)},
        )
