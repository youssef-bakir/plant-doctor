# What it does: FastAPI backend serving pages, diagnosis, auth, consultations, chat, and expert stats.
# Input: HTTP requests, cookies, uploaded leaf images, and models/ + SQLite DB.
# Output: JSON codes, authenticated consultation images, CSV export, and static web pages.
# How to run: uvicorn app.main:app --host 127.0.0.1 --port 8000

import io
import json
import uuid
from pathlib import Path

from fastapi import FastAPI, File, Form, Request, UploadFile
from fastapi.responses import FileResponse, JSONResponse, PlainTextResponse
from fastapi.staticfiles import StaticFiles
from PIL import Image, ImageOps
from pydantic import BaseModel

import config
from app import ai, db

app = FastAPI(title="Plant Doctor API", version=config.MODEL_VERSION)

if config.WEB_DIR.exists():
    app.mount("/static", StaticFiles(directory=str(config.WEB_DIR)), name="static")
if config.THUMBNAILS_DIR.exists():
    app.mount("/thumbnails", StaticFiles(directory=str(config.THUMBNAILS_DIR)), name="thumbnails")


class AuthPayload(BaseModel):
    username: str
    password: str
    full_name: str = ""
    language: str = "ar"


class MessagePayload(BaseModel):
    text: str


class VerdictPayload(BaseModel):
    verdict_label: str
    verdict_note: str = ""


def _startup_load():
    config.ensure_runtime_dirs()
    db.init_db()
    ai.ensure_loaded()


app.add_event_handler("startup", _startup_load)


def _format_label_en(cls_name):
    if cls_name == "unknown":
        return "Unknown / Unsupported"
    return " — ".join(p.replace("_", " ").title() for p in cls_name.split("___"))


def _has_csrf(request):
    return request.headers.get("x-requested-with") == "fetch"


def _current_user(request):
    tok = db.read_session_token(request.cookies.get("pd_session"))
    return db.get_user_by_id(tok["uid"]) if tok else None


def _set_session_cookie(resp, user):
    token = db.sign_session_token(user["id"], user["role"])
    resp.set_cookie("pd_session", token, httponly=True, samesite="lax", max_age=config.SESSION_MAX_AGE_SECONDS, path="/")


def _can_access_consult(user, case):
    return user is not None and case is not None and (user["role"] == "engineer" or int(case["farmer_id"]) == int(user["id"]))


@app.get("/")
def home_page():
    return FileResponse(str(config.WEB_DIR / "index.html"))


@app.get("/login.html")
def login_page():
    return FileResponse(str(config.WEB_DIR / "login.html"))


@app.get("/cases.html")
def cases_page():
    return FileResponse(str(config.WEB_DIR / "cases.html"))


@app.get("/expert.html")
def expert_page():
    return FileResponse(str(config.WEB_DIR / "expert.html"))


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
async def diagnose_leaf(request: Request, file: UploadFile = File(...)):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    try:
        raw = await file.read(config.MAX_UPLOAD_BYTES + 1)
        if not raw:
            return JSONResponse({"error_code": "EMPTY_FILE"}, status_code=400)
        if len(raw) > config.MAX_UPLOAD_BYTES:
            return JSONResponse({"error_code": "FILE_TOO_LARGE"}, status_code=413)
        result = ai.diagnose_image_bytes(raw)
        if result.get("status") in ("ok", "uncertain_healthy", "unknown"):
            user = _current_user(request)
            db.log_scan(user["id"] if user else None, result["predicted_label"], result["confidence"], result["status"], config.MODEL_VERSION)
        return JSONResponse(result, status_code=200)
    except Exception:
        return JSONResponse({"error_code": "INFERENCE_FAILED"}, status_code=500)


@app.post("/api/auth/register")
def auth_register(request: Request, payload: AuthPayload):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    try:
        uid = db.create_user(payload.username, payload.password, payload.full_name, payload.language)
    except ValueError as err:
        return JSONResponse({"error_code": str(err)}, status_code=400)
    user = db.get_user_by_id(uid)
    resp = JSONResponse({"user": user}, status_code=201)
    _set_session_cookie(resp, user)
    return resp


@app.post("/api/auth/login")
def auth_login(request: Request, payload: AuthPayload):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    client_ip = request.client.host if request.client else "local"
    user, err_code = db.verify_user_login(payload.username, payload.password, client_ip)
    if err_code:
        status = 429 if err_code == "TOO_MANY_ATTEMPTS" else 401
        return JSONResponse({"error_code": err_code}, status_code=status)
    resp = JSONResponse({"user": user}, status_code=200)
    _set_session_cookie(resp, user)
    return resp


@app.post("/api/auth/logout")
def auth_logout(request: Request):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    resp = JSONResponse({"status": "ok"}, status_code=200)
    resp.delete_cookie("pd_session", path="/")
    return resp


@app.get("/api/auth/me")
def auth_me(request: Request):
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    return {"user": user}


@app.delete("/api/auth/me")
def auth_delete_me(request: Request):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    db.delete_user_and_data(user["id"])
    resp = JSONResponse({"status": "deleted"}, status_code=200)
    resp.delete_cookie("pd_session", path="/")
    return resp


@app.post("/api/consults")
async def create_consult(
    request: Request,
    file: UploadFile = File(...),
    consent: str = Form("false"),
    farmer_note: str = Form(""),
    ai_result_json: str = Form("{}"),
):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    if user["role"] != "farmer":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    if str(consent).lower() not in ("true", "1", "yes", "on"):
        return JSONResponse({"error_code": "CONSENT_REQUIRED"}, status_code=400)
    raw = await file.read(config.MAX_UPLOAD_BYTES + 1)
    if not raw or len(raw) > config.MAX_UPLOAD_BYTES:
        return JSONResponse({"error_code": "INVALID_FILE_SIZE"}, status_code=400)
    try:
        with Image.open(io.BytesIO(raw)) as im:
            im.load()
            clean_img = ImageOps.exif_transpose(im).convert("RGB")
        filename = f"{uuid.uuid4().hex}.jpg"
        config.UPLOADS_DIR.mkdir(parents=True, exist_ok=True)
        # Re-saving via Pillow strips EXIF/GPS metadata before storing on disk.
        clean_img.save(config.UPLOADS_DIR / filename, format="JPEG", quality=90)
    except Exception:
        return JSONResponse({"error_code": "INVALID_IMAGE"}, status_code=400)
    try:
        ai_result = json.loads(ai_result_json)
        if not isinstance(ai_result, dict):
            ai_result = {}
    except Exception:
        ai_result = {}
    cid = db.create_consultation(user["id"], filename, ai_result, farmer_note)
    return JSONResponse({"id": cid, "status": "open"}, status_code=201)


@app.get("/api/consults")
def get_consults(request: Request):
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    return {"consultations": db.list_consultations(user)}


@app.get("/api/consults/{cid}")
def get_consult_detail(request: Request, cid: int):
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    case = db.get_consultation(cid)
    if not case:
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    if not _can_access_consult(user, case):
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    return {"consultation": case}


@app.get("/api/consults/{cid}/image")
def get_consult_image(request: Request, cid: int):
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    case = db.get_consultation(cid)
    if not case:
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    if not _can_access_consult(user, case):
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    fpath = config.UPLOADS_DIR / case["image_file"]
    if not fpath.exists():
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    return FileResponse(str(fpath), media_type="image/jpeg")


@app.post("/api/consults/{cid}/claim")
def claim_consult(request: Request, cid: int):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    if user["role"] != "engineer":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    if not db.claim_consultation(cid, user["id"]):
        return JSONResponse({"error_code": "CANNOT_CLAIM"}, status_code=400)
    return {"status": "claimed"}


@app.post("/api/consults/{cid}/verdict")
def verdict_consult(request: Request, cid: int, payload: VerdictPayload):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    if user["role"] != "engineer":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    ai.ensure_loaded()
    if payload.verdict_label not in ai.STATE["class_names"]:
        return JSONResponse({"error_code": "INVALID_LABEL"}, status_code=400)
    if not db.close_consultation_with_verdict(cid, user["id"], payload.verdict_label, payload.verdict_note):
        return JSONResponse({"error_code": "CANNOT_CLOSE"}, status_code=400)
    return {"status": "closed"}


@app.get("/api/consults/{cid}/messages")
def get_messages(request: Request, cid: int, after: int = 0):
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    case = db.get_consultation(cid)
    if not case:
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    if not _can_access_consult(user, case):
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    return {"messages": db.list_messages(cid, after_id=after)}


@app.post("/api/consults/{cid}/messages")
def post_message(request: Request, cid: int, payload: MessagePayload):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    case = db.get_consultation(cid)
    if not case:
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    if not _can_access_consult(user, case):
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    try:
        mid = db.add_message(cid, user["id"], payload.text)
    except ValueError as err:
        return JSONResponse({"error_code": str(err)}, status_code=400)
    return JSONResponse({"id": mid}, status_code=201)


@app.get("/api/expert/stats")
def expert_stats(request: Request):
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    if user["role"] != "engineer":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    return db.get_engineer_stats()


@app.get("/api/expert/export.csv")
def expert_export_csv(request: Request):
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    if user["role"] != "engineer":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    csv_text = db.export_labeled_cases_csv()
    return PlainTextResponse(csv_text, media_type="text/csv", headers={"Content-Disposition": "attachment; filename=labeled_cases.csv"})
