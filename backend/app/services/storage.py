"""
Supabase Storage wrapper (replaces Cloudflare R2 - card-free free tier).
Uses Supabase's Storage REST API directly via `requests`, since Supabase
Storage isn't S3-compatible in the same way R2 is.

Bucket must be created as PRIVATE (not public) - all reads go through
short-lived signed URLs, never permanent public links.
"""
import requests

from app.core.config import settings

_BASE = None


def _base_url() -> str:
    global _BASE
    if _BASE is None:
        _BASE = f"{settings.SUPABASE_URL}/storage/v1"
    return _BASE


def _headers(content_type: str | None = None) -> dict:
    headers = {
        "Authorization": f"Bearer {settings.SUPABASE_SERVICE_ROLE_KEY}",
        "apikey": settings.SUPABASE_SERVICE_ROLE_KEY,
    }
    if content_type:
        headers["Content-Type"] = content_type
    return headers


def ensure_bucket_exists() -> None:
    """Auto-creates the private storage bucket in Supabase if it does not exist."""
    try:
        url = f"{_base_url()}/bucket"
        res = requests.get(url, headers=_headers(), timeout=10)
        if res.status_code == 200:
            buckets = [b["name"] for b in res.json() if isinstance(b, dict) and "name" in b]
            if settings.SUPABASE_STORAGE_BUCKET not in buckets:
                requests.post(
                    url,
                    headers=_headers("application/json"),
                    json={"name": settings.SUPABASE_STORAGE_BUCKET, "public": False},
                    timeout=10,
                )
    except Exception:
        pass


def upload_bytes(key: str, data: bytes, content_type: str = "image/jpeg") -> None:
    url = f"{_base_url()}/object/{settings.SUPABASE_STORAGE_BUCKET}/{key}"
    res = requests.post(url, headers=_headers(content_type), data=data, timeout=30)
    if res.status_code not in (200, 201):
        raise RuntimeError(f"Supabase Storage upload failed ({res.status_code}): {res.text}")


def download_bytes(key: str) -> bytes:
    url = f"{_base_url()}/object/{settings.SUPABASE_STORAGE_BUCKET}/{key}"
    res = requests.get(url, headers=_headers(), timeout=30)
    if res.status_code != 200:
        raise RuntimeError(f"Supabase Storage download failed ({res.status_code}): {res.text}")
    return res.content


def delete_object(key: str) -> None:
    """Deletes an object from the private Supabase Storage bucket (best effort)."""
    url = f"{_base_url()}/object/{settings.SUPABASE_STORAGE_BUCKET}/{key}"
    res = requests.delete(url, headers=_headers(), timeout=30)
    if res.status_code not in (200, 204, 404):
        raise RuntimeError(f"Supabase Storage delete failed ({res.status_code}): {res.text}")


def generate_signed_url(key: str, expires_in: int | None = None) -> str:
    """
    Generates a time-limited signed URL for reading a single object.
    This is the ONLY way photos are ever served to clients - the bucket
    itself stays private with no permanent public links.
    """
    expires_in = expires_in or settings.SIGNED_URL_EXPIRE_SECONDS
    url = f"{_base_url()}/object/sign/{settings.SUPABASE_STORAGE_BUCKET}/{key}"
    res = requests.post(url, headers=_headers("application/json"), json={"expiresIn": expires_in}, timeout=30)
    if res.status_code != 200:
        raise RuntimeError(f"Supabase Storage signing failed ({res.status_code}): {res.text}")
    signed_path = res.json()["signedURL"]
    return f"{settings.SUPABASE_URL}/storage/v1{signed_path}"
