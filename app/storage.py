# What it does: Stores and serves uploaded JPEGs locally (config.UPLOADS_DIR) or in Supabase Storage when configured.
# Input: SUPABASE_URL, SUPABASE_SERVICE_KEY, SUPABASE_BUCKET env vars (optional).
# Output: Saved JPEGs, FastAPI FileResponse/Response, and file deletion.

import os
from pathlib import Path

import httpx
from fastapi.responses import FileResponse, JSONResponse, Response

import config


def _supa_cfg():
    url = os.environ.get("SUPABASE_URL", "").strip().rstrip("/")
    key = os.environ.get("SUPABASE_SERVICE_KEY", "").strip()
    bucket = os.environ.get("SUPABASE_BUCKET", "plant-doctor-uploads").strip() or "plant-doctor-uploads"
    return (url, key, bucket) if (url and key) else None


def save_jpeg_bytes(fname: str, data: bytes) -> str:
    safe = Path(fname).name
    cfg = _supa_cfg()
    if cfg:
        url, key, bucket = cfg
        r = httpx.post(
            f"{url}/storage/v1/object/{bucket}/{safe}",
            headers={"Authorization": f"Bearer {key}", "apikey": key, "Content-Type": "image/jpeg", "x-upsert": "true"},
            content=data,
            timeout=20.0,
        )
        r.raise_for_status()
        return safe
    config.UPLOADS_DIR.mkdir(parents=True, exist_ok=True)
    (config.UPLOADS_DIR / safe).write_bytes(data)
    return safe


def serve_jpeg(fname: str):
    safe = Path(fname).name
    cfg = _supa_cfg()
    if cfg:
        url, key, bucket = cfg
        r = httpx.get(
            f"{url}/storage/v1/object/{bucket}/{safe}",
            headers={"Authorization": f"Bearer {key}", "apikey": key},
            timeout=20.0,
        )
        if r.status_code == 200:
            return Response(content=r.content, media_type="image/jpeg")
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    fpath = config.UPLOADS_DIR / safe
    if not fpath.exists():
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    return FileResponse(str(fpath), media_type="image/jpeg")


def delete_file(fname: str, uploads_dir=None):
    if not fname:
        return
    safe = Path(fname).name
    if uploads_dir is not None:
        p = Path(uploads_dir) / safe
        if p.exists():
            p.unlink()
        return
    cfg = _supa_cfg()
    if cfg:
        url, key, bucket = cfg
        try:
            httpx.delete(
                f"{url}/storage/v1/object/{bucket}/{safe}",
                headers={"Authorization": f"Bearer {key}", "apikey": key},
                timeout=15.0,
            )
        except Exception:
            pass
        return
    p = config.UPLOADS_DIR / safe
    if p.exists():
        p.unlink()
