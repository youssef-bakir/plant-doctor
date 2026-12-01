# What it does: FastAPI backend serving static web pages, labels, and /api/diagnose.
# Input: HTTP requests from browser/clients and trained artifacts in models/.
# Output: JSON codes/predictions and static UI assets (never exposes stack traces).
# How to run: uvicorn app.main:app --host 127.0.0.1 --port 8000

import json
from pathlib import Path

from fastapi import FastAPI, File, UploadFile
from fastapi.responses import FileResponse, JSONResponse
from fastapi.staticfiles import StaticFiles

import config
from app import ai

app = FastAPI(title="Plant Doctor API", version=config.MODEL_VERSION)

if config.WEB_DIR.exists():
    app.mount("/static", StaticFiles(directory=str(config.WEB_DIR)), name="static")
if config.THUMBNAILS_DIR.exists():
    app.mount("/thumbnails", StaticFiles(directory=str(config.THUMBNAILS_DIR)), name="thumbnails")

def _startup_load():
    ai.ensure_loaded()


app.add_event_handler("startup", _startup_load)


def _format_label_en(cls_name):
    if cls_name == "unknown":
        return "Unknown / Unsupported"
    parts = cls_name.split("___")
    return " — ".join(p.replace("_", " ").title() for p in parts)


@app.get("/")
def home_page():
    return FileResponse(str(config.WEB_DIR / "index.html"))


@app.get("/api/health")
def health_check():
    return {
        "status": "ok",
        "model_loaded": bool(ai.STATE["loaded"]),
        "num_classes": len(ai.STATE["class_names"]),
        "active_backbones": ai.STATE["active_backbones"],
        "warmup_seconds": ai.STATE["warmup_seconds"],
    }


@app.get("/api/labels")
def list_labels():
    ai.ensure_loaded()
    knowledge = ai.STATE.get("knowledge", {})
    labels_out = {}
    for cls_name in ai.STATE["class_names"]:
        entry = knowledge.get(cls_name, {})
        labels_out[cls_name] = {
            "ar": entry.get("ar") or _format_label_en(cls_name),
            "en": entry.get("en") or _format_label_en(cls_name),
            "cultural_ar": entry.get("cultural_ar", ""),
            "cultural_en": entry.get("cultural_en", ""),
        }
    return {"model_version": config.MODEL_VERSION, "labels": labels_out}


@app.post("/api/diagnose")
async def diagnose_leaf(file: UploadFile = File(...)):
    try:
        raw = await file.read(config.MAX_UPLOAD_BYTES + 1)
        if not raw:
            return JSONResponse({"error_code": "EMPTY_FILE"}, status_code=400)
        if len(raw) > config.MAX_UPLOAD_BYTES:
            return JSONResponse({"error_code": "FILE_TOO_LARGE"}, status_code=413)
        result = ai.diagnose_image_bytes(raw)
        return JSONResponse(result, status_code=200)
    except Exception:
        return JSONResponse({"error_code": "INFERENCE_FAILED"}, status_code=500)
