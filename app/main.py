# What it does: FastAPI backend serving pages, diagnosis, auth, admin, consults, chat, and soil.
# Input: HTTP requests, cookies, uploaded leaf images, and models/ + SQLite DB.
# Output: JSON codes, authenticated consultation images, CSV export, and static web pages.
# How to run: .\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000

import io
import json
import math
import time
import uuid
from contextlib import asynccontextmanager
from datetime import datetime, timezone
from pathlib import Path

from fastapi import FastAPI, File, Form, Request, UploadFile
from fastapi.middleware.gzip import GZipMiddleware
from fastapi.responses import FileResponse, JSONResponse, PlainTextResponse
from fastapi.staticfiles import StaticFiles
from PIL import Image, ImageOps
from pydantic import BaseModel

import config
from app import ai, db, soil, storage

def _startup_load():
    config.ensure_runtime_dirs()
    db.init_db()
    db.seed_reference_supplies()
    db.seed_more_supply_locations()
    db.seed_demo_listings()
    db.seed_domain_jobs()
    ai.ensure_loaded()


@asynccontextmanager
async def _lifespan(_app):
    _startup_load()
    yield


app = FastAPI(title="Plant Doctor API", version=config.MODEL_VERSION, lifespan=_lifespan)
app.add_middleware(GZipMiddleware, minimum_size=500)


@app.middleware("http")
async def _static_cache_headers(request: Request, call_next):
    resp = await call_next(request)
    p = request.url.path
    if p.startswith("/static/fonts/"):
        resp.headers.setdefault("Cache-Control", "public, max-age=31536000, immutable")
    elif p.startswith("/static/") or p.startswith("/thumbnails/"):
        resp.headers.setdefault("Cache-Control", "public, max-age=86400")
    elif p == "/" or p.endswith(".html"):
        resp.headers.setdefault("Cache-Control", "no-cache")
    return resp


APP_STARTED_AT = datetime.now(timezone.utc).isoformat()

if config.WEB_DIR.exists():
    app.mount("/static", StaticFiles(directory=str(config.WEB_DIR)), name="static")
if config.THUMBNAILS_DIR.exists():
    app.mount("/thumbnails", StaticFiles(directory=str(config.THUMBNAILS_DIR)), name="thumbnails")


class AuthPayload(BaseModel):
    username: str
    password: str
    full_name: str = ""
    language: str = "ar"
    role: str = "farmer"
    credential_note: str = ""
    phone: str = ""


class MessagePayload(BaseModel):
    text: str


class VerdictPayload(BaseModel):
    verdict_label: str
    verdict_note: str = ""


class AdminDecisionPayload(BaseModel):
    reason: str = ""


class ClaimRequestPayload(BaseModel):
    message: str = ""


class NotifReadPayload(BaseModel):
    id: int | None = None


class SoilPayload(BaseModel):
    N: float
    P: float
    K: float
    temperature: float
    humidity: float
    ph: float
    rainfall: float


# Startup runs inside _lifespan above.


def _format_label_en(cls_name):
    if cls_name == "unknown":
        return "Unknown / Unsupported"
    return " — ".join(p.replace("_", " ").title() for p in cls_name.split("___"))


def _has_csrf(request):
    return request.headers.get("x-requested-with") == "fetch"


def _current_user(request):
    tok = db.read_session_token(request.cookies.get("pd_session"))
    if not tok:
        return None
    user = db.get_user_by_id(tok["uid"])
    if not user or not int(user.get("is_active", 1)):
        return None
    if int(tok.get("sv", 1)) != int(user.get("session_version", 1)):
        return None
    return user


def _is_https_request(request):
    if not request:
        return False
    proto = (request.headers.get("x-forwarded-proto") or request.url.scheme or "").lower()
    return proto == "https"


def _set_session_cookie(resp, user, request=None):
    token = db.sign_session_token(user["id"], user["role"], user.get("session_version", 1))
    https = _is_https_request(request)
    resp.set_cookie(
        "pd_session",
        token,
        httponly=True,
        samesite="none" if https else "lax",
        secure=https,
        max_age=config.SESSION_MAX_AGE_SECONDS,
        path="/",
    )


def _clear_session_cookie(resp, request=None):
    https = _is_https_request(request)
    resp.delete_cookie("pd_session", path="/", samesite="none" if https else "lax", secure=https)


def _is_approved_engineer(user):
    return user is not None and user["role"] == "engineer" and user.get("engineer_status") == "approved"


def _save_clean_jpeg(raw_bytes, prefix, square_size=None):
    with Image.open(io.BytesIO(raw_bytes)) as im:
        im.load()
        clean = ImageOps.exif_transpose(im).convert("RGB")
        if square_size:
            w, h = clean.size
            side = min(w, h)
            left, top = (w - side) // 2, (h - side) // 2
            clean = clean.crop((left, top, left + side, top + side)).resize((square_size, square_size), Image.LANCZOS)
        fname = f"{prefix}_{uuid.uuid4().hex}.jpg"
        buf = io.BytesIO()
        # Re-saving via Pillow strips EXIF/GPS metadata before storing outside static/.
        clean.save(buf, format="JPEG", quality=90)
        return storage.save_jpeg_bytes(fname, buf.getvalue())


def _can_access_consult(user, case):
    if user is None or case is None:
        return False
    if int(case["farmer_id"]) == int(user["id"]) or user["role"] == "admin":
        return True
    if _is_approved_engineer(user):
        return case.get("engineer_id") is None or int(case["engineer_id"]) == int(user["id"])
    return False


def _can_chat_consult(user, case, is_post=False):
    if user is None or case is None:
        return False
    if int(case["farmer_id"]) == int(user["id"]):
        return True
    if not is_post and user["role"] == "admin":
        return True
    if _is_approved_engineer(user):
        return case.get("engineer_id") is not None and int(case["engineer_id"]) == int(user["id"])
    return False


@app.get("/")
def home_page():
    return FileResponse(str(config.WEB_DIR / "index.html"))


@app.get("/diagnose.html")
def diagnose_page():
    return FileResponse(str(config.WEB_DIR / "diagnose.html"))


@app.get("/login.html")
def login_page():
    return FileResponse(str(config.WEB_DIR / "login.html"))


@app.get("/register.html")
def register_page():
    return FileResponse(str(config.WEB_DIR / "register.html"))


@app.get("/profile.html")
def profile_page():
    return FileResponse(str(config.WEB_DIR / "profile.html"))


@app.get("/cases.html")
def cases_page():
    return FileResponse(str(config.WEB_DIR / "cases.html"))


@app.get("/expert.html")
def expert_page():
    return FileResponse(str(config.WEB_DIR / "expert.html"))


@app.get("/admin.html")
def admin_page():
    return FileResponse(str(config.WEB_DIR / "admin.html"))


@app.get("/soil.html")
def soil_page():
    return FileResponse(str(config.WEB_DIR / "soil.html"))


@app.get("/weather.html")
def weather_page():
    return FileResponse(str(config.WEB_DIR / "weather.html"))


@app.get("/hub.html")
def hub_page():
    return FileResponse(str(config.WEB_DIR / "hub.html"))


@app.get("/jobs.html")
def jobs_page():
    return FileResponse(str(config.WEB_DIR / "jobs.html"))


@app.get("/market.html")
def market_page():
    return FileResponse(str(config.WEB_DIR / "market.html"))


@app.get("/supplies.html")
def supplies_page():
    return FileResponse(str(config.WEB_DIR / "supplies.html"))


@app.get("/support.html")
def support_page():
    return FileResponse(str(config.WEB_DIR / "support.html"))


@app.get("/calendar.html")
def calendar_page():
    return FileResponse(str(config.WEB_DIR / "calendar.html"))


@app.get("/calc.html")
def calc_page():
    return FileResponse(str(config.WEB_DIR / "calc.html"))


@app.get("/contact.html")
def contact_page():
    return FileResponse(str(config.WEB_DIR / "contact.html"))


@app.get("/manifest.webmanifest")
def pwa_manifest():
    return FileResponse(
        str(config.WEB_DIR / "manifest.webmanifest"),
        media_type="application/manifest+json",
        headers={"Cache-Control": "public, max-age=3600"},
    )


@app.get("/sw.js")
def pwa_service_worker():
    return FileResponse(
        str(config.WEB_DIR / "sw.js"),
        media_type="application/javascript",
        headers={"Cache-Control": "no-cache", "Service-Worker-Allowed": "/"},
    )


@app.get("/api/health")
def health_check(db_ping: int = 0):
    if db_ping:
        with db.get_conn() as conn:
            conn.execute("SELECT 1").fetchone()
    return {
        "status": "ok",
        "project": "plant-doctor",
        "started_at": APP_STARTED_AT,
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
            "symptoms_ar": entry.get("symptoms_ar", ""),
            "symptoms_en": entry.get("symptoms_en", ""),
            "prevention_ar": entry.get("prevention_ar", ""),
            "prevention_en": entry.get("prevention_en", ""),
            "cultural_ar": entry.get("cultural_ar", ""),
            "cultural_en": entry.get("cultural_en", ""),
            "source_name": entry.get("source_name", ""),
            "source_url": entry.get("source_url", ""),
            "is_viral": bool(entry.get("is_viral", False)),
            "reviewed": bool(entry.get("reviewed", False)),
            "active_ingredients": entry.get("active_ingredients", []),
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
            # Guest diagnosis must never fail if accounts/scans DB lookup has an issue.
            try:
                user = _current_user(request)
                db.log_scan(user["id"] if user else None, result["predicted_label"], result["confidence"], result["status"], config.MODEL_VERSION)
            except Exception:
                pass
        return JSONResponse(result, status_code=200)
    except Exception:
        return JSONResponse({"error_code": "INFERENCE_FAILED"}, status_code=500)


@app.post("/api/auth/register")
async def auth_register(request: Request):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    ctype = (request.headers.get("content-type") or "").lower()
    id_card_file = ""
    if "multipart/form-data" in ctype:
        form = await request.form()
        username = str(form.get("username") or "")
        password = str(form.get("password") or "")
        full_name = str(form.get("full_name") or "")
        language = str(form.get("language") or "ar")
        role = str(form.get("role") or "farmer")
        credential_note = str(form.get("credential_note") or "")
        phone = str(form.get("phone") or "")
        up_card = form.get("id_card")
        if role == "engineer":
            if up_card is None or not hasattr(up_card, "read"):
                return JSONResponse({"error_code": "ID_CARD_REQUIRED"}, status_code=400)
            raw_card = await up_card.read(config.MAX_UPLOAD_BYTES + 1)
            if not raw_card or len(raw_card) > config.MAX_UPLOAD_BYTES:
                return JSONResponse({"error_code": "INVALID_FILE_SIZE"}, status_code=400)
            try:
                id_card_file = _save_clean_jpeg(raw_card, "idcard")
            except Exception:
                return JSONResponse({"error_code": "INVALID_IMAGE"}, status_code=400)
    else:
        body = await request.json()
        username = body.get("username", "")
        password = body.get("password", "")
        full_name = body.get("full_name", "")
        language = body.get("language", "ar")
        role = body.get("role", "farmer")
        credential_note = body.get("credential_note", "")
        phone = body.get("phone", "")
    try:
        uid = db.create_user(username, password, full_name, language, role, credential_note, phone, id_card_file=id_card_file)
    except ValueError as err:
        if id_card_file:
            storage.delete_file(id_card_file)
        return JSONResponse({"error_code": str(err)}, status_code=400)
    user = db.get_user_by_id(uid)
    resp = JSONResponse({"user": user}, status_code=201)
    _set_session_cookie(resp, user, request)
    return resp


@app.post("/api/auth/profile")
async def auth_update_profile(request: Request):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    body = await request.json()
    bio = body.get("bio") if user["role"] == "engineer" else None
    specialty = body.get("specialty") if user["role"] == "engineer" else None
    governorate = body.get("governorate")
    valid_specs = {"", "plant_pathology", "pests", "crops", "soil", "irrigation", "general"}
    if specialty is not None and specialty not in valid_specs:
        specialty = ""
    if governorate is not None and governorate not in EGYPT_GOV_COORDS and governorate != "":
        governorate = ""
    db.update_user_profile(
        user["id"],
        body.get("full_name", ""),
        body.get("phone", ""),
        bio=bio,
        specialty=specialty,
        governorate=governorate,
    )
    return {"user": db.get_user_by_id(user["id"])}


@app.post("/api/auth/password")
async def auth_change_password(request: Request):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    body = await request.json()
    try:
        db.change_user_password(user["id"], body.get("old_password", ""), body.get("new_password", ""))
    except ValueError as err:
        return JSONResponse({"error_code": str(err)}, status_code=400)
    return {"status": "ok"}


@app.post("/api/auth/avatar")
async def auth_upload_avatar(request: Request, file: UploadFile = File(...)):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    raw = await file.read(config.MAX_UPLOAD_BYTES + 1)
    if not raw or len(raw) > config.MAX_UPLOAD_BYTES:
        return JSONResponse({"error_code": "INVALID_FILE_SIZE"}, status_code=400)
    try:
        fname = _save_clean_jpeg(raw, f"avatar_{user['id']}", square_size=256)
    except Exception:
        return JSONResponse({"error_code": "INVALID_IMAGE"}, status_code=400)
    db.set_user_avatar(user["id"], fname)
    return {"user": db.get_user_by_id(user["id"])}


@app.get("/api/auth/avatar/{fname}")
def get_avatar_image(request: Request, fname: str):
    if not _current_user(request):
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    safe = Path(fname).name
    if not safe.startswith("avatar_"):
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    return storage.serve_jpeg(safe)


@app.post("/api/auth/login")
def auth_login(request: Request, payload: AuthPayload):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    client_ip = request.client.host if request.client else "local"
    user, err_code = db.verify_user_login(payload.username, payload.password, client_ip)
    if err_code:
        status = 429 if err_code == "TOO_MANY_ATTEMPTS" else (403 if err_code == "ACCOUNT_DISABLED" else 401)
        return JSONResponse({"error_code": err_code}, status_code=status)
    resp = JSONResponse({"user": user}, status_code=200)
    _set_session_cookie(resp, user, request)
    return resp


@app.post("/api/auth/logout")
def auth_logout(request: Request):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    resp = JSONResponse({"status": "ok"}, status_code=200)
    _clear_session_cookie(resp, request)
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
    _clear_session_cookie(resp, request)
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
        filename = _save_clean_jpeg(raw, "consult")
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
    if user["role"] == "engineer" and not _is_approved_engineer(user):
        return JSONResponse({"error_code": "ENGINEER_NOT_APPROVED"}, status_code=403)
    if user["role"] not in ("farmer", "engineer"):
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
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
    return storage.serve_jpeg(case["image_file"])


@app.post("/api/consults/{cid}/claim")
def claim_consult(request: Request, cid: int):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    if not _is_approved_engineer(user):
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    case = db.get_consultation(cid)
    if not case:
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    if not db.claim_consultation(cid, user["id"]):
        return JSONResponse({"error_code": "ALREADY_CLAIMED"}, status_code=409)
    return {"status": "claimed"}


@app.post("/api/consults/{cid}/unclaim")
@app.post("/api/consultations/{cid}/unclaim")
def unclaim_consult(request: Request, cid: int):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    if not _is_approved_engineer(user):
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    case = db.get_consultation(cid)
    if not case:
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    if case.get("engineer_id") is None or int(case["engineer_id"]) != int(user["id"]):
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    if case["status"] == "closed":
        return JSONResponse({"error_code": "CANNOT_UNCLAIM"}, status_code=409)
    if not db.unclaim_consultation(cid, user["id"]):
        return JSONResponse({"error_code": "CANNOT_UNCLAIM"}, status_code=409)
    eng_name = user.get("full_name") or user["username"]
    db.add_notification(case["farmer_id"], "eng_unclaimed", "notif_eng_unclaimed", eng_name, f"/cases.html?id={cid}")
    db.add_notification(user["id"], "eng_unclaimed", "notif_eng_unclaimed_self", "", f"/expert.html?id={cid}")
    return {"status": "open"}


@app.delete("/api/consults/{cid}")
@app.delete("/api/consultations/{cid}")
def delete_consult(request: Request, cid: int):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    err = db.delete_unassigned_consultation(cid, user["id"])
    if err == "NOT_FOUND":
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    if err == "FORBIDDEN":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    if err == "ALREADY_ASSIGNED":
        return JSONResponse({"error_code": "ALREADY_ASSIGNED"}, status_code=409)
    return {"deleted": True, "id": cid}


@app.post("/api/consults/{cid}/unassign")
@app.post("/api/consultations/{cid}/unassign")
def unassign_engineer(request: Request, cid: int):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    prev_eng_id, switches_used, err = db.farmer_unassign_engineer(cid, user["id"])
    if err == "NOT_FOUND":
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    if err == "FORBIDDEN":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    if err == "SWITCH_LIMIT_REACHED":
        return JSONResponse({"error_code": "SWITCH_LIMIT_REACHED"}, status_code=409)
    if err:
        return JSONResponse({"error_code": err}, status_code=409)
    db.add_notification(prev_eng_id, "unassigned", "notif_unassigned_eng", user["username"], f"/expert.html?id={cid}")
    db.add_notification(user["id"], "unassigned", "notif_unassigned_farmer", "", f"/cases.html?id={cid}")
    return {"status": "open", "engineer_switches": switches_used, "consultation": db.get_consultation(cid)}


@app.post("/api/consults/{cid}/verdict")
def verdict_consult(request: Request, cid: int, payload: VerdictPayload):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    if not _is_approved_engineer(user):
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    case = db.get_consultation(cid)
    if not case:
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    if case.get("engineer_id") is None or int(case["engineer_id"]) != int(user["id"]):
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    ai.ensure_loaded()
    if payload.verdict_label not in ai.STATE["class_names"]:
        return JSONResponse({"error_code": "INVALID_LABEL"}, status_code=400)
    if not db.close_consultation_with_verdict(cid, user["id"], payload.verdict_label, payload.verdict_note):
        return JSONResponse({"error_code": "CANNOT_CLOSE"}, status_code=400)
    db.add_notification(case["farmer_id"], "verdict", "notif_verdict", payload.verdict_note[:120], f"/cases.html?id={cid}")
    return {"status": "closed"}


@app.post("/api/consults/{cid}/request-claim")
def request_claim_consult(request: Request, cid: int, payload: ClaimRequestPayload):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    if not _is_approved_engineer(user):
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    case = db.get_consultation(cid)
    if not case:
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    req_id, err = db.create_claim_request(cid, user["id"], payload.message)
    if err == "NOT_FOUND":
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    if err == "ALREADY_CLAIMED":
        return JSONResponse({"error_code": "ALREADY_CLAIMED"}, status_code=409)
    if err == "ALREADY_REQUESTED":
        return JSONResponse({"error_code": "ALREADY_REQUESTED"}, status_code=409)
    eng_name = user.get("full_name") or user["username"]
    db.add_notification(case["farmer_id"], "claim_request", "notif_new_request", eng_name, f"/cases.html?id={cid}")
    return JSONResponse({"id": req_id, "status": "pending"}, status_code=201)


@app.get("/api/consults/{cid}/requests")
def get_consult_requests(request: Request, cid: int):
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    case = db.get_consultation(cid)
    if not case:
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    if int(case["farmer_id"]) == int(user["id"]) or user["role"] == "admin":
        return {"requests": db.list_claim_requests(cid)}
    if _is_approved_engineer(user):
        return {"requests": db.list_claim_requests(cid, engineer_only_id=user["id"])}
    return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)


@app.post("/api/consults/{cid}/accept-request/{req_id}")
def accept_consult_request(request: Request, cid: int, req_id: int):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    accepted_eng_id, rejected_eng_ids, err = db.accept_claim_request(cid, req_id, user["id"])
    if err == "NOT_FOUND":
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    if err == "FORBIDDEN":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    if err == "ALREADY_CLAIMED":
        return JSONResponse({"error_code": "ALREADY_CLAIMED"}, status_code=409)
    db.add_notification(accepted_eng_id, "request_accepted", "notif_accepted", user["username"], f"/expert.html?id={cid}")
    for rid in rejected_eng_ids:
        db.add_notification(rid, "request_rejected", "notif_rejected", "", f"/expert.html?id={cid}")
    return {"status": "claimed", "consultation": db.get_consultation(cid)}


@app.get("/api/notifications")
def get_notifications(request: Request):
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    return db.list_notifications(user["id"])


@app.post("/api/notifications/read")
def read_notifications(request: Request, payload: NotifReadPayload):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    db.mark_notifications_read(user["id"], payload.id)
    return {"status": "ok"}


@app.post("/api/consults/{cid}/rate")
@app.post("/api/consultations/{cid}/rate")
async def rate_consult(request: Request, cid: int):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    case = db.get_consultation(cid)
    if not case:
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    if int(case["farmer_id"]) != int(user["id"]):
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    if case["status"] != "closed":
        return JSONResponse({"error_code": "NOT_CLOSED"}, status_code=400)
    if case.get("rating") is not None:
        return JSONResponse({"error_code": "ALREADY_RATED"}, status_code=409)
    body = await request.json()
    try:
        stars = int(body.get("rating", 0))
        note = str(body.get("rating_note", "") or "")
        if not db.rate_consultation(cid, user["id"], stars, note):
            return JSONResponse({"error_code": "ALREADY_RATED"}, status_code=409)
    except (ValueError, TypeError):
        return JSONResponse({"error_code": "INVALID_RATING"}, status_code=400)
    if case.get("engineer_id"):
        db.add_notification(case["engineer_id"], "rated", "notif_rated", f"{stars}/5", f"/expert.html?id={cid}")
    return {"status": "rated", "consultation": db.get_consultation(cid)}


@app.get("/api/consults/{cid}/messages")
def get_messages(request: Request, cid: int, after: int = 0):
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    case = db.get_consultation(cid)
    if not case:
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    if not _can_chat_consult(user, case, is_post=False):
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    return {"messages": db.list_messages(cid, after_id=after)}


@app.post("/api/consults/{cid}/messages")
async def post_message(request: Request, cid: int):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    case = db.get_consultation(cid)
    if not case:
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    if not _can_chat_consult(user, case, is_post=True):
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    ctype = (request.headers.get("content-type") or "").lower()
    saved_imgs = []
    if "multipart/form-data" in ctype:
        form = await request.form()
        text = str(form.get("text") or "")
        files = [f for f in form.getlist("files") if hasattr(f, "read")]
        if len(files) > 3:
            return JSONResponse({"error_code": "TOO_MANY_IMAGES"}, status_code=400)
        for f in files:
            raw = await f.read(config.MAX_UPLOAD_BYTES + 1)
            if not raw or len(raw) > config.MAX_UPLOAD_BYTES:
                return JSONResponse({"error_code": "INVALID_FILE_SIZE"}, status_code=400)
            try:
                saved_imgs.append(_save_clean_jpeg(raw, f"chat_{cid}"))
            except Exception:
                return JSONResponse({"error_code": "INVALID_IMAGE"}, status_code=400)
    else:
        body = await request.json()
        text = str(body.get("text") or "")
    try:
        mid = db.add_message(cid, user["id"], text, images=saved_imgs)
    except ValueError as err:
        return JSONResponse({"error_code": str(err)}, status_code=400)
    if int(user["id"]) == int(case["farmer_id"]) and case.get("engineer_id"):
        db.add_notification(case["engineer_id"], "new_message", "notif_new_msg", (text or user["username"])[:80], f"/expert.html?id={cid}")
    elif case.get("farmer_id") and int(user["id"]) != int(case["farmer_id"]):
        db.add_notification(case["farmer_id"], "new_message", "notif_new_msg", (text or user["username"])[:80], f"/cases.html?id={cid}")
    return JSONResponse({"id": mid, "images": saved_imgs}, status_code=201)


@app.get("/api/consults/{cid}/chat-image/{fname}")
def get_chat_image(request: Request, cid: int, fname: str):
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    case = db.get_consultation(cid)
    if not case:
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    if not _can_access_consult(user, case):
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    safe = Path(fname).name
    if not safe.startswith(f"chat_{cid}_"):
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    return storage.serve_jpeg(safe)


@app.get("/api/expert/stats")
def expert_stats(request: Request):
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    if not _is_approved_engineer(user):
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    return db.get_engineer_stats()


@app.get("/api/expert/export.csv")
def expert_export_csv(request: Request):
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    if not _is_approved_engineer(user):
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    csv_text = db.export_labeled_cases_csv()
    return PlainTextResponse(csv_text, media_type="text/csv", headers={"Content-Disposition": "attachment; filename=labeled_cases.csv"})


@app.get("/api/admin/dashboard")
def admin_dashboard(request: Request):
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    if user["role"] != "admin":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    return db.get_admin_dashboard()


@app.get("/api/admin/engineers/{uid}/id-card")
def admin_get_id_card(request: Request, uid: int):
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    if user["role"] != "admin":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    target = db.get_user_by_id(uid)
    if not target or not target.get("id_card_file"):
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    return storage.serve_jpeg(target["id_card_file"])


@app.post("/api/admin/engineers/{uid}/approve")
def admin_approve_engineer(request: Request, uid: int, payload: AdminDecisionPayload):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    if user["role"] != "admin":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    if not db.set_engineer_decision(user["id"], uid, True, payload.reason):
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    return {"status": "approved"}


@app.post("/api/admin/engineers/{uid}/reject")
def admin_reject_engineer(request: Request, uid: int, payload: AdminDecisionPayload):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    if user["role"] != "admin":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    if not db.set_engineer_decision(user["id"], uid, False, payload.reason):
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    return {"status": "rejected"}


@app.post("/api/admin/users/{uid}/deactivate")
def admin_deactivate_user(request: Request, uid: int, payload: AdminDecisionPayload):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    if user["role"] != "admin":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    if not db.set_user_active(user["id"], uid, False, payload.reason):
        return JSONResponse({"error_code": "CANNOT_MODIFY"}, status_code=400)
    return {"status": "deactivated"}


@app.post("/api/admin/users/{uid}/reactivate")
def admin_reactivate_user(request: Request, uid: int, payload: AdminDecisionPayload):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    if user["role"] != "admin":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    if not db.set_user_active(user["id"], uid, True, payload.reason):
        return JSONResponse({"error_code": "CANNOT_MODIFY"}, status_code=400)
    return {"status": "reactivated"}


EGYPT_GOV_COORDS = {
    "cairo": (30.0444, 31.2357),
    "giza": (30.0131, 31.2089),
    "alexandria": (31.2001, 29.9187),
    "dakahlia": (31.0409, 31.3785),
    "sharqia": (30.5877, 31.5020),
    "gharbia": (30.7865, 31.0004),
    "menoufia": (30.5526, 31.0091),
    "qalyubia": (30.4660, 31.1848),
    "beheira": (31.0364, 30.4682),
    "kafr_el_sheikh": (31.1107, 30.9388),
    "damietta": (31.4175, 31.8144),
    "ismailia": (30.5965, 32.2715),
    "suez": (29.9668, 32.5498),
    "port_said": (31.2653, 32.3019),
    "fayoum": (29.3084, 30.8428),
    "beni_suef": (29.0661, 31.0994),
    "minya": (28.0871, 30.7618),
    "assiut": (27.1809, 31.1837),
    "sohag": (26.5569, 31.6948),
    "qena": (26.1551, 32.7160),
    "luxor": (25.6872, 32.6396),
    "aswan": (24.0889, 32.8998),
    "red_sea": (27.2579, 33.8116),
    "new_valley": (25.4390, 30.5586),
    "matrouh": (31.3543, 27.2373),
    "north_sinai": (31.1321, 33.8033),
    "south_sinai": (28.5091, 33.9750),
}
_WEATHER_CACHE = {}
_WEATHER_TTL = 900.0


_WEATHER_RULES_PATH = Path(__file__).resolve().parent / "weather_rules.json"
_WEATHER_RULES_CACHE = None


def _load_weather_rules():
    global _WEATHER_RULES_CACHE
    if _WEATHER_RULES_CACHE is None:
        _WEATHER_RULES_CACHE = json.loads(_WEATHER_RULES_PATH.read_text(encoding="utf-8"))
    return _WEATHER_RULES_CACHE


@app.get("/api/weather/crops")
def get_weather_crops():
    rules = _load_weather_rules()
    crops = rules.get("crops", {})
    out = [{"key": k, **v} for k, v in crops.items()]
    return {"crops": out, "defaults": rules.get("defaults", {})}


def _build_weather_tips(temp, humidity, wind, rain, max_rain_prob, crop_key, crop_rule, soil, defaults):
    tips = []
    rain_avoid = float(defaults.get("rain_avoid_mm", 0.5))
    frost_c = float(defaults.get("frost_alert_c", 5.0))
    if rain >= rain_avoid or max_rain_prob >= 60:
        tips.append("tip_rain_wash")
    if wind >= float(crop_rule.get("spray_wind_max", 14.0)):
        tips.append("tip_wind_drift")
    if humidity >= float(crop_rule.get("hum_fungal_risk", 75.0)):
        tips.append("tip_fungal_risk")
    if temp >= float(crop_rule.get("temp_max", 34.0)):
        tips.append("tip_heat_stress")
    if temp <= frost_c and bool(crop_rule.get("frost_sensitive", True)):
        tips.append("tip_frost_risk")
    elif temp < float(crop_rule.get("temp_min", 10.0)):
        tips.append("tip_cool_crop")
    wn = crop_rule.get("water_need", "medium")
    if wn == "high":
        tips.append("tip_water_high")
    elif wn == "low":
        tips.append("tip_water_low")
    if soil == "sandy":
        tips.append("tip_soil_sandy")
    elif soil == "clay":
        tips.append("tip_soil_clay")
    else:
        tips.append("tip_soil_loamy")
    if crop_key in ("tomato", "potato", "wheat", "cotton", "maize", "grape", "citrus"):
        tips.append(f"tip_crop_{crop_key}")
    return tips


def _nearest_gov(lat, lon):
    best_key, best_km = "cairo", 99999.0
    r_lat1, r_lon1 = math.radians(lat), math.radians(lon)
    for k, (g_lat, g_lon) in EGYPT_GOV_COORDS.items():
        r_lat2, r_lon2 = math.radians(g_lat), math.radians(g_lon)
        dlat, dlon = r_lat2 - r_lat1, r_lon2 - r_lon1
        a = math.sin(dlat / 2) ** 2 + math.cos(r_lat1) * math.cos(r_lat2) * math.sin(dlon / 2) ** 2
        km = 6371.0 * 2.0 * math.atan2(math.sqrt(a), math.sqrt(max(0.0, 1.0 - a)))
        if km < best_km:
            best_key, best_km = k, km
    return best_key, round(best_km, 1)


def _compute_spray_score(temp, humidity, wind, rain, rain_prob, spray_t_min, spray_t_max, spray_w_max):
    score = 100
    if rain >= 0.5:
        score -= 55
    elif rain >= 0.1:
        score -= 25
    score -= min(25, int(rain_prob * 0.35))
    if wind >= spray_w_max:
        score -= min(40, 20 + int((wind - spray_w_max) * 2.5))
    elif wind >= spray_w_max * 0.7:
        score -= 10
    if temp > spray_t_max:
        score -= min(35, 15 + int((temp - spray_t_max) * 3))
    elif temp < spray_t_min:
        score -= min(25, int((spray_t_min - temp) * 2.5))
    if humidity >= 85:
        score -= 12
    elif humidity <= 20:
        score -= 10
    return max(0, min(100, int(score)))


@app.get("/api/weather")
def get_weather(gov: str = "", lat: float | None = None, lon: float | None = None, crop: str = "general", soil: str = "loamy"):
    rules_doc = _load_weather_rules()
    all_crops = rules_doc.get("crops", {})
    defaults = rules_doc.get("defaults", {})
    aliases = {"grapes": "grape", "orange": "citrus", "corn": "maize"}

    gov_key = str(gov or "").strip().lower()
    crop_key = str(crop or "general").strip().lower()
    crop_key = aliases.get(crop_key, crop_key)
    if crop_key not in all_crops:
        crop_key = "general"
    crop_rule = all_crops[crop_key]

    soil_key = str(soil or "loamy").strip().lower()
    if soil_key not in ("loamy", "sandy", "clay"):
        soil_key = "loamy"

    distance_km = 0.0
    if lat is not None and lon is not None:
        if not (-90.0 <= lat <= 90.0 and -180.0 <= lon <= 180.0):
            return JSONResponse({"error_code": "INVALID_COORDS"}, status_code=400)
        q_lat, q_lon = round(lat, 2), round(lon, 2)
        cache_key = f"gps:{q_lat},{q_lon}"
        resolved_gov, distance_km = _nearest_gov(q_lat, q_lon)
        location_source = "gps"
    else:
        if gov_key not in EGYPT_GOV_COORDS:
            gov_key = "cairo"
        q_lat, q_lon = EGYPT_GOV_COORDS[gov_key]
        cache_key = f"gov:{gov_key}"
        resolved_gov = gov_key
        location_source = "governorate"

    now_m = time.monotonic()
    hit = _WEATHER_CACHE.get(cache_key)
    if hit and (now_m - hit[0]) < _WEATHER_TTL:
        raw = hit[1]
    else:
        try:
            import httpx
            resp = httpx.get(
                "https://api.open-meteo.com/v1/forecast",
                params={
                    "latitude": q_lat,
                    "longitude": q_lon,
                    "current": "temperature_2m,relative_humidity_2m,wind_speed_10m,precipitation,apparent_temperature,weather_code",
                    "hourly": "temperature_2m,relative_humidity_2m,wind_speed_10m,precipitation_probability,precipitation",
                    "daily": "temperature_2m_max,temperature_2m_min,precipitation_sum,precipitation_probability_max,wind_speed_10m_max,sunrise,sunset",
                    "forecast_days": 5,
                    "timezone": "Africa/Cairo",
                },
                timeout=7.0,
            )
            resp.raise_for_status()
            raw = resp.json()
            _WEATHER_CACHE[cache_key] = (now_m, raw)
        except Exception:
            return JSONResponse({"error_code": "WEATHER_UNAVAILABLE"}, status_code=503)

    cur = raw.get("current") or {}
    hourly = raw.get("hourly") or {}
    daily = raw.get("daily") or {}

    temp = float(cur.get("temperature_2m", 0.0))
    feels = float(cur.get("apparent_temperature", temp))
    humidity = float(cur.get("relative_humidity_2m", 0.0))
    wind = float(cur.get("wind_speed_10m", 0.0))
    rain = float(cur.get("precipitation", 0.0))

    spray_t_min = float(defaults.get("spray_temp_min_c", 12.0))
    spray_t_max = float(crop_rule.get("spray_temp_max", 30.0))
    spray_w_max = float(crop_rule.get("spray_wind_max", 14.0))
    rain_avoid = float(defaults.get("rain_avoid_mm", 0.5))
    rain_prob_avoid = int(defaults.get("rain_prob_avoid_pct", 25))
    irr_rain_mm = float(defaults.get("irr_rain_avoid_mm", 1.0))
    irr_rain_prob = int(defaults.get("irr_rain_prob_avoid_pct", 50))

    if rain >= rain_avoid:
        spray_code = "spray_avoid_rain"
        spray_level = "warn"
    elif wind >= spray_w_max:
        spray_code = "spray_avoid_wind"
        spray_level = "warn"
    elif temp >= spray_t_max:
        spray_code = "spray_avoid_heat"
        spray_level = "warn"
    else:
        spray_code = "spray_ok"
        spray_level = "ok"

    if rain >= irr_rain_mm:
        irr_code = "irrigate_delay_rain"
    elif temp >= float(crop_rule.get("temp_max", 32.0)):
        irr_code = "irrigate_evening"
    else:
        irr_code = "irrigate_normal"

    h_times = hourly.get("time") or []
    h_temp = hourly.get("temperature_2m") or []
    h_hum = hourly.get("relative_humidity_2m") or []
    h_wind = hourly.get("wind_speed_10m") or []
    h_prob = hourly.get("precipitation_probability") or []
    h_rain = hourly.get("precipitation") or []

    cur_time = str(cur.get("time") or "")[:13]
    start_idx = 0
    for i, t in enumerate(h_times):
        if str(t)[:13] >= cur_time:
            start_idx = i
            break

    hourly_next = []
    best_spray = []
    best_irrigate = []
    max_rain_prob_24 = 0
    for i in range(start_idx, min(start_idx + 24, len(h_times))):
        t_str = str(h_times[i])
        hh = t_str[11:16] if len(t_str) >= 16 else t_str
        hour_num = int(hh[:2]) if hh[:2].isdigit() else 12
        ht = float(h_temp[i]) if i < len(h_temp) and h_temp[i] is not None else temp
        hhum = float(h_hum[i]) if i < len(h_hum) and h_hum[i] is not None else humidity
        hw = float(h_wind[i]) if i < len(h_wind) and h_wind[i] is not None else wind
        hp = int(h_prob[i]) if i < len(h_prob) and h_prob[i] is not None else 0
        hr = float(h_rain[i]) if i < len(h_rain) and h_rain[i] is not None else 0.0
        max_rain_prob_24 = max(max_rain_prob_24, hp)

        spray_good = (spray_t_min <= ht <= spray_t_max) and (hw < spray_w_max) and (hp < rain_prob_avoid) and (hr < 0.2)
        irr_good = ((5 <= hour_num <= 9) or (17 <= hour_num <= 21)) and (hp < irr_rain_prob) and (hr < rain_avoid)
        if spray_good and len(best_spray) < 4:
            best_spray.append(hh)
        if irr_good and len(best_irrigate) < 4:
            best_irrigate.append(hh)

        if len(hourly_next) < 12:
            hourly_next.append({
                "time": hh,
                "temp": round(ht, 1),
                "humidity": round(hhum),
                "wind": round(hw, 1),
                "rain_prob": hp,
                "spray_good": spray_good,
            })

    d_times = daily.get("time") or []
    d_max = daily.get("temperature_2m_max") or []
    d_min = daily.get("temperature_2m_min") or []
    d_rain = daily.get("precipitation_sum") or []
    d_prob = daily.get("precipitation_probability_max") or []
    d_wind = daily.get("wind_speed_10m_max") or []
    daily_list = []
    for i in range(min(5, len(d_times))):
        daily_list.append({
            "date": str(d_times[i]),
            "t_max": round(float(d_max[i]), 1) if i < len(d_max) and d_max[i] is not None else 0.0,
            "t_min": round(float(d_min[i]), 1) if i < len(d_min) and d_min[i] is not None else 0.0,
            "rain_mm": round(float(d_rain[i]), 1) if i < len(d_rain) and d_rain[i] is not None else 0.0,
            "rain_prob": int(d_prob[i]) if i < len(d_prob) and d_prob[i] is not None else 0,
            "wind_max": round(float(d_wind[i]), 1) if i < len(d_wind) and d_wind[i] is not None else 0.0,
        })

    d_sunrise = daily.get("sunrise") or []
    d_sunset = daily.get("sunset") or []
    sunrise_str = str(d_sunrise[0])[11:16] if d_sunrise and len(str(d_sunrise[0])) >= 16 else ""
    sunset_str = str(d_sunset[0])[11:16] if d_sunset and len(str(d_sunset[0])) >= 16 else ""
    spray_score = _compute_spray_score(temp, humidity, wind, rain, max_rain_prob_24, spray_t_min, spray_t_max, spray_w_max)
    updated_at = str(cur.get("time") or "")[11:16] if len(str(cur.get("time") or "")) >= 16 else ""

    return {
        "gov": resolved_gov,
        "detected_gov": resolved_gov,
        "location_source": location_source,
        "distance_km": distance_km,
        "lat": q_lat,
        "lon": q_lon,
        "updated_at": updated_at,
        "sunrise": sunrise_str,
        "sunset": sunset_str,
        "spray_score": spray_score,
        "crop": crop_key,
        "soil": soil_key,
        "temperature_c": round(temp, 1),
        "feels_like_c": round(feels, 1),
        "humidity_pct": round(humidity),
        "wind_kmh": round(wind, 1),
        "rain_mm": round(rain, 1),
        "max_rain_prob_24": max_rain_prob_24,
        "spray_code": spray_code,
        "spray_level": spray_level,
        "irrigation_code": irr_code,
        "best_spray_windows": best_spray,
        "best_irrigate_windows": best_irrigate,
        "tips": _build_weather_tips(temp, humidity, wind, rain, max_rain_prob_24, crop_key, crop_rule, soil_key, defaults),
        "rules_used": {
            "crop_temp_min": crop_rule.get("temp_min"),
            "crop_temp_max": crop_rule.get("temp_max"),
            "spray_temp_min": spray_t_min,
            "spray_temp_max": spray_t_max,
            "spray_wind_max": spray_w_max,
            "hum_fungal_risk": crop_rule.get("hum_fungal_risk"),
            "rain_avoid_mm": rain_avoid,
            "rain_prob_avoid_pct": rain_prob_avoid,
            "irr_rain_prob_avoid_pct": irr_rain_prob,
            "water_need": crop_rule.get("water_need", "medium"),
            "frost_sensitive": bool(crop_rule.get("frost_sensitive", True)),
        },
        "hourly_next": hourly_next,
        "daily": daily_list,
    }


@app.post("/api/soil/recommend")
def soil_recommend(request: Request, payload: SoilPayload):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    inputs = payload.model_dump()
    result = soil.recommend_crops(inputs)
    user = _current_user(request)
    db.log_soil_analysis(user["id"] if user else None, inputs, result)
    return result


# --- Support & Complaints (with admin audit + notifications) ---
@app.get("/api/tickets")
def get_my_tickets(request: Request):
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    return {"tickets": db.list_tickets(user_id=user["id"])}


@app.post("/api/tickets")
async def post_ticket(request: Request):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    body = await request.json()
    try:
        tid = db.create_ticket(
            user["id"],
            body.get("category", "complaint"),
            body.get("subject", ""),
            body.get("description", ""),
            body.get("governorate", ""),
        )
    except ValueError as err:
        return JSONResponse({"error_code": str(err)}, status_code=400)
    return JSONResponse({"id": tid}, status_code=201)


@app.get("/api/admin/tickets")
def admin_list_tickets(request: Request, status: str = ""):
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    if user["role"] != "admin":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    return {"tickets": db.list_tickets(status=status)}


@app.post("/api/admin/tickets/{tid}")
async def admin_update_ticket(request: Request, tid: int):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    if user["role"] != "admin":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    body = await request.json()
    try:
        owner_id = db.update_ticket_status(user["id"], tid, body.get("status", "in_review"), body.get("admin_reply", ""))
    except ValueError as err:
        return JSONResponse({"error_code": str(err)}, status_code=400)
    if owner_id is None:
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    db.add_notification(owner_id, "ticket_update", "notif_ticket_updated", str(body.get("admin_reply", ""))[:80], "/support.html")
    return {"status": "ok"}


# --- Agricultural Labor / Jobs Board ---
@app.get("/api/jobs")
def get_jobs(gov: str = "", job_type: str = ""):
    return {"jobs": db.list_job_posts(gov=gov, job_type=job_type)}


@app.post("/api/jobs")
async def post_job(request: Request):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    body = await request.json()
    try:
        jid = db.create_job_post(
            user["id"],
            body.get("title", ""),
            body.get("governorate", ""),
            body.get("job_type", "general"),
            body.get("workers_needed", 1),
            body.get("daily_wage", ""),
            body.get("contact_phone", ""),
            body.get("notes", ""),
        )
    except ValueError as err:
        return JSONResponse({"error_code": str(err)}, status_code=400)
    return JSONResponse({"id": jid}, status_code=201)


@app.post("/api/jobs/{jid}/status")
async def set_job_status(request: Request, jid: int):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    body = await request.json()
    try:
        err = db.set_job_status(jid, user, body.get("status", "closed"))
    except ValueError as ve:
        return JSONResponse({"error_code": str(ve)}, status_code=400)
    if err == "NOT_FOUND":
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    if err == "FORBIDDEN":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    return {"status": "ok"}


@app.delete("/api/jobs/{jid}")
def delete_job(request: Request, jid: int):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    err = db.delete_job_post(jid, user)
    if err == "NOT_FOUND":
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    if err == "FORBIDDEN":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    return {"status": "deleted"}


# --- Direct Crop Market (Farmer -> Buyer) ---
@app.get("/api/market")
def get_market(gov: str = "", crop: str = ""):
    return {"listings": db.list_market_listings(gov=gov, crop=crop)}


@app.post("/api/market")
async def post_market(request: Request):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    body = await request.json()
    try:
        mid = db.create_market_listing(
            user["id"],
            body.get("crop", ""),
            body.get("quantity_text", ""),
            body.get("price_text", ""),
            body.get("governorate", ""),
            body.get("contact_phone", ""),
            body.get("notes", ""),
        )
    except ValueError as err:
        return JSONResponse({"error_code": str(err)}, status_code=400)
    return JSONResponse({"id": mid}, status_code=201)


@app.post("/api/market/{mid}/status")
async def set_market_status(request: Request, mid: int):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    body = await request.json()
    try:
        err = db.set_market_status(mid, user, body.get("status", "sold"))
    except ValueError as ve:
        return JSONResponse({"error_code": str(ve)}, status_code=400)
    if err == "NOT_FOUND":
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    if err == "FORBIDDEN":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    return {"status": "ok"}


@app.delete("/api/market/{mid}")
def delete_market(request: Request, mid: int):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    err = db.delete_market_listing(mid, user)
    if err == "NOT_FOUND":
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    if err == "FORBIDDEN":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    return {"status": "deleted"}


# --- Official Supplies Guide (Admin-managed, zero fake prices) ---
@app.get("/api/supplies")
def get_supplies(category: str = "", gov: str = ""):
    return {"items": db.list_supply_items(category=category, gov=gov)}


@app.post("/api/admin/supplies")
async def admin_create_supply(request: Request):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    if user["role"] != "admin":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    body = await request.json()
    try:
        sid = db.create_supply_item(
            user["id"],
            body.get("category", "seed"),
            body.get("name", ""),
            body.get("crop_hint", ""),
            body.get("price_info", ""),
            body.get("availability", "available"),
            body.get("governorate", ""),
            body.get("outlet_location", ""),
            body.get("notes", ""),
        )
    except ValueError as err:
        return JSONResponse({"error_code": str(err)}, status_code=400)
    return JSONResponse({"id": sid}, status_code=201)


@app.delete("/api/admin/supplies/{sid}")
def admin_delete_supply(request: Request, sid: int):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user:
        return JSONResponse({"error_code": "UNAUTHORIZED"}, status_code=401)
    if user["role"] != "admin":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    if not db.delete_supply_item(sid):
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    return {"status": "deleted"}


@app.get("/api/admin/consults")
def admin_list_consults(request: Request):
    user = _current_user(request)
    if not user or user["role"] != "admin":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    return {"consultations": db.list_all_consultations(limit=200)}


@app.delete("/api/admin/consults/{cid}")
def admin_remove_consult(request: Request, cid: int):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user or user["role"] != "admin":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    err = db.admin_delete_consultation(cid)
    if err == "NOT_FOUND":
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    db.log_admin_action(user["id"], "delete_consultation", "consultation", cid, "")
    return {"deleted": True, "id": cid}


@app.get("/api/admin/contact-messages")
def admin_list_contacts(request: Request):
    user = _current_user(request)
    if not user or user["role"] != "admin":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    return {"messages": db.list_contact_messages(limit=200)}


@app.delete("/api/admin/contact-messages/{mid}")
def admin_remove_contact(request: Request, mid: int):
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    user = _current_user(request)
    if not user or user["role"] != "admin":
        return JSONResponse({"error_code": "FORBIDDEN"}, status_code=403)
    db.delete_contact_message(mid)
    db.log_admin_action(user["id"], "delete_contact_message", "contact", mid, "")
    return {"deleted": True, "id": mid}


# --- Public Contact Form (stored in DB + optional SMTP email delivery) ---
def _send_contact_email(name: str, sender_email: str, subject: str, message: str) -> bool:
    import os, json, smtplib, urllib.request
    from email.message import EmailMessage

    # 1) Preferred on Hugging Face Spaces: HTTPS API (port 443, never blocked by SMTP firewalls)
    w3f_key = os.environ.get("WEB3FORMS_ACCESS_KEY", "").strip()
    if w3f_key:
        payload = json.dumps({
            "access_key": w3f_key,
            "subject": f"[Thimar] {subject or 'New contact message'}",
            "from_name": f"{name} ({sender_email})",
            "replyto": sender_email,
            "message": f"Name: {name}\nEmail: {sender_email}\n\n{message}",
        }).encode("utf-8")
        req = urllib.request.Request(
            "https://api.web3forms.com/submit",
            data=payload,
            headers={"Content-Type": "application/json", "Accept": "application/json", "User-Agent": "Thimar-App/1.0"},
            method="POST",
        )
        with urllib.request.urlopen(req, timeout=10) as resp:
            data = json.loads(resp.read().decode("utf-8"))
            if data.get("success"):
                return True
            print(f"[CONTACT] Web3Forms returned: {data}")
            return False

    # 2) Fallback: SMTP (works locally or on hosts that allow outbound SMTP ports)
    smtp_user = os.environ.get("SMTP_USER", "").strip()
    smtp_pass = os.environ.get("SMTP_APP_PASSWORD", "").strip().replace(" ", "")
    to_email = os.environ.get("CONTACT_TO_EMAIL", "youssebakir19@gmail.com").strip()
    smtp_host = os.environ.get("SMTP_HOST", "smtp.gmail.com").strip()
    smtp_port = int(os.environ.get("SMTP_PORT", "587"))
    if not smtp_user or not smtp_pass:
        return False

    msg = EmailMessage()
    msg["From"] = smtp_user
    msg["To"] = to_email
    msg["Reply-To"] = sender_email
    msg["Subject"] = f"[Thimar] {subject or 'New contact message'}"
    msg.set_content(f"Name: {name}\nEmail: {sender_email}\n\n{message}")
    if smtp_port == 465:
        with smtplib.SMTP_SSL(smtp_host, smtp_port, timeout=10) as server:
            server.login(smtp_user, smtp_pass)
            server.send_message(msg)
    else:
        with smtplib.SMTP(smtp_host, smtp_port, timeout=10) as server:
            server.starttls()
            server.login(smtp_user, smtp_pass)
            server.send_message(msg)
    return True


@app.post("/api/contact")
async def submit_contact(request: Request):
    try:
        body = await request.json()
    except Exception:
        return JSONResponse({"error_code": "BAD_JSON"}, status_code=400)
    name = str(body.get("name", "")).strip()
    email = str(body.get("email", "")).strip()
    subject = str(body.get("subject", "")).strip()
    message = str(body.get("message", "")).strip()
    try:
        mid = db.create_contact_message(name, email, subject, message)
    except ValueError as err:
        return JSONResponse({"error_code": str(err)}, status_code=400)
    emailed = False
    try:
        emailed = _send_contact_email(name, email, subject, message)
    except Exception as exc:
        print(f"[CONTACT] SMTP send failed: {exc}")
    return JSONResponse({"ok": True, "id": mid, "emailed": emailed}, status_code=201)



# --- Lightweight Arabic/English TTS Audio Proxy (zero extra packages) ---
def _split_tts_chunks(text: str, limit: int = 175) -> list[str]:
    cleaned = " ".join(str(text or "").split()).strip()[:900]
    if not cleaned:
        return []
    chunks, cur = [], ""
    for part in cleaned.replace("،", "،|").replace(".", ".|").replace("؟", "؟|").split("|"):
        p = part.strip()
        if not p:
            continue
        if len(cur) + len(p) + 1 <= limit:
            cur = (cur + " " + p).strip()
        else:
            if cur:
                chunks.append(cur)
            while len(p) > limit:
                cut = p.rfind(" ", 0, limit)
                if cut < 40:
                    cut = limit
                chunks.append(p[:cut].strip())
                p = p[cut:].strip()
            cur = p
    if cur:
        chunks.append(cur)
    return chunks[:6]


_TTS_CACHE: dict[tuple[str, str, str], bytes] = {}


@app.get("/api/tts")
async def tts_audio(text: str = "", lang: str = "ar", voice_mode: str = "male"):
    import asyncio, base64, io, json, os, urllib.request, wave
    from fastapi.responses import Response, StreamingResponse

    tl = "ar" if str(lang).lower().startswith("ar") else "en"
    cleaned = " ".join(str(text or "").split()).strip()[:2000]
    if not cleaned:
        return JSONResponse({"error_code": "EMPTY_TEXT"}, status_code=400)

    if tl == "ar":
        voice = "ar-EG-SalmaNeural" if voice_mode == "female" else "ar-EG-ShakirNeural"
    else:
        voice = "en-US-AndrewNeural" if voice_mode == "male" else "en-US-AriaNeural"

    cache_key = (tl, voice, cleaned)
    cached = _TTS_CACHE.get(cache_key)
    if cached:
        audio_bytes, media_type = cached
        return Response(
            content=audio_bytes,
            media_type=media_type,
            headers={"Cache-Control": "public, max-age=3600"},
        )

    # 1) Primary: Gemini TTS model pool (starts with ultra-fast gemini-3.8-flash-lite-tts ~3s,
    # keeping the exact same Charon voice across fallback models so the voice never jumps!).
    diag_err = "gem_missing"
    gem_key = os.environ.get("GEMINI_API_KEY", "").strip()
    if gem_key:
        import urllib.error
        gem_models = [
            "gemini-3.8-flash-lite-tts",
            "gemini-3.8-flash-tts",
            "gemini-3.1-flash-tts-preview",
            "gemini-2.5-flash-preview-tts",
        ]
        # Send only the exact text to speak so Gemini 3.8 TTS never reads style instructions aloud.
        gem_voice = "Aoede" if voice_mode == "female" else "Charon"
        payload = json.dumps({
            "contents": [{"parts": [{"text": cleaned}]}],
            "generationConfig": {
                "responseModalities": ["AUDIO"],
                "speechConfig": {
                    "voiceConfig": {
                        "prebuiltVoiceConfig": {"voiceName": gem_voice}
                    }
                },
            },
        }).encode("utf-8")

        for gm in gem_models:
            url = f"https://generativelanguage.googleapis.com/v1beta/models/{gm}:generateContent?key={gem_key}"
            try:
                def _call_gemini(u=url):
                    req = urllib.request.Request(
                        u, data=payload,
                        headers={"Content-Type": "application/json", "User-Agent": "Thimar-App/1.0"},
                        method="POST",
                    )
                    with urllib.request.urlopen(req, timeout=25) as resp:
                        return json.loads(resp.read().decode("utf-8"))

                data = await asyncio.to_thread(_call_gemini)
                inline = data["candidates"][0]["content"]["parts"][0]["inlineData"]
                raw_audio = base64.b64decode(inline["data"])
                mime = str(inline.get("mimeType") or "").lower()
                if "wav" in mime or raw_audio[:4] == b"RIFF":
                    wav_bytes = raw_audio
                else:
                    wav_buf = io.BytesIO()
                    with wave.open(wav_buf, "wb") as wf:
                        wf.setnchannels(1)
                        wf.setsampwidth(2)
                        wf.setframerate(24000)
                        wf.writeframes(raw_audio)
                    wav_bytes = wav_buf.getvalue()
                if len(_TTS_CACHE) >= 64:
                    _TTS_CACHE.pop(next(iter(_TTS_CACHE)))
                _TTS_CACHE[cache_key] = (wav_bytes, "audio/wav")
                return Response(
                    content=wav_bytes,
                    media_type="audio/wav",
                    headers={"Cache-Control": "public, max-age=3600", "X-TTS-Model": gm},
                )
            except urllib.error.HTTPError as he:
                diag_err = f"{gm}_http_{he.code}"
                print(f"[TTS] {gm} HTTP {he.code}")
            except Exception as exc:
                diag_err = f"{gm}_{type(exc).__name__}"
                print(f"[TTS] {gm} failed: {exc}")

    # 2) Secondary: Official Azure Speech API (if AZURE_SPEECH_KEY is set)
    az_key = os.environ.get("AZURE_SPEECH_KEY", "").strip()
    az_region = os.environ.get("AZURE_SPEECH_REGION", "eastus").strip()
    if az_key:
        try:
            xml_lang = "ar-EG" if tl == "ar" else "en-US"
            safe_txt = cleaned.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
            ssml = (
                f"<speak version='1.0' xml:lang='{xml_lang}'>"
                f"<voice xml:lang='{xml_lang}' name='{voice}'>"
                f"<prosody rate='-4%'>{safe_txt}</prosody>"
                f"</voice></speak>"
            ).encode("utf-8")
            url = f"https://{az_region}.tts.speech.microsoft.com/cognitiveservices/v1"
            req = urllib.request.Request(
                url,
                data=ssml,
                headers={
                    "Ocp-Apim-Subscription-Key": az_key,
                    "Content-Type": "application/ssml+xml",
                    "X-Microsoft-OutputFormat": "audio-24khz-48kbitrate-mono-mp3",
                    "User-Agent": "Thimar-App/1.0",
                },
                method="POST",
            )
            with urllib.request.urlopen(req, timeout=10) as resp:
                audio_bytes = resp.read()
            if audio_bytes:
                if len(_TTS_CACHE) >= 64:
                    _TTS_CACHE.pop(next(iter(_TTS_CACHE)))
                _TTS_CACHE[cache_key] = (audio_bytes, "audio/mpeg")
                return Response(
                    content=audio_bytes,
                    media_type="audio/mpeg",
                    headers={"Cache-Control": "public, max-age=3600"},
                )
        except Exception as exc:
            print(f"[TTS] Azure official API failed: {exc}")

    # 3) Free edge-tts with strict timeout (never hangs 30s+)
    try:
        import edge_tts
        comm = edge_tts.Communicate(cleaned, voice, rate="-6%", pitch="+0Hz")
        stream = comm.stream()

        async def _first_chunk():
            async for chunk in stream:
                if chunk.get("type") == "audio" and chunk.get("data"):
                    return chunk["data"]
            return None

        first_audio = await asyncio.wait_for(_first_chunk(), timeout=12.0)
        if first_audio:
            async def _gen(first_chunk, remaining_stream):
                buf = bytearray(first_chunk)
                yield first_chunk
                try:
                    async for ch in remaining_stream:
                        if ch.get("type") == "audio" and ch.get("data"):
                            data = ch["data"]
                            buf.extend(data)
                            yield data
                    if len(_TTS_CACHE) >= 64:
                        _TTS_CACHE.pop(next(iter(_TTS_CACHE)))
                    _TTS_CACHE[cache_key] = (bytes(buf), "audio/mpeg")
                except Exception as stream_err:
                    print(f"[TTS] mid-stream error: {stream_err}")

            return StreamingResponse(
                _gen(first_audio, stream),
                media_type="audio/mpeg",
                headers={"Cache-Control": "public, max-age=3600"},
            )
    except Exception as exc:
        print(f"[TTS] edge-tts fast-fail: {exc}")

    return JSONResponse({"error_code": "TTS_UNAVAILABLE", "reason": diag_err}, status_code=503)


@app.post("/api/chat")
async def ai_assistant_chat(request: Request):
    """Grounded agricultural chatbot assistant powered by Gemini (never overrides CV model or invents doses)."""
    if not _has_csrf(request):
        return JSONResponse({"error_code": "CSRF_MISSING"}, status_code=403)
    import asyncio, json, os, urllib.error, urllib.request

    try:
        body = await request.json()
    except Exception:
        return JSONResponse({"error_code": "INVALID_JSON"}, status_code=400)

    lang = "ar" if str(body.get("lang") or "ar").lower().startswith("ar") else "en"
    message = str(body.get("message") or "").strip()[:1000]
    if not message:
        return JSONResponse({"error_code": "EMPTY_MESSAGE"}, status_code=400)

    gem_key = os.environ.get("GEMINI_API_KEY", "").strip()
    if not gem_key:
        return JSONResponse({"error_code": "CHAT_UNAVAILABLE", "reason": "gem_missing"}, status_code=503)

    # Current page awareness so the assistant knows which section the user is viewing
    raw_page = str(body.get("page") or "").strip().split("?")[0].lower()
    page_labels_ar = {
        "/": "الرئيسية",
        "/index.html": "الرئيسية",
        "/diagnose.html": "تشخيص الورقة",
        "/soil.html": "مستشار التربة",
        "/weather.html": "طقس الرش والري",
        "/calendar.html": "التقويم الزراعي",
        "/calc.html": "حاسبة التسميد",
        "/supplies.html": "مستلزمات الإنتاج",
        "/market.html": "السوق المباشر",
        "/jobs.html": "فرص العمل الزراعية",
        "/support.html": "الدعم والشكاوى",
        "/cases.html": "استشاراتي مع المهندسين",
        "/hub.html": "خدمات المزارع",
        "/contact.html": "تواصل معنا",
        "/expert.html": "لوحة المهندس",
    }
    page_labels_en = {
        "/": "Home",
        "/index.html": "Home",
        "/diagnose.html": "Leaf Diagnosis",
        "/soil.html": "Soil Advisor",
        "/weather.html": "Spray Weather",
        "/calendar.html": "Crop Calendar",
        "/calc.html": "Fertilizer Calculator",
        "/supplies.html": "Supplies & Seeds",
        "/market.html": "Crop Market",
        "/jobs.html": "Agricultural Jobs",
        "/support.html": "Support & Complaints",
        "/cases.html": "My Engineer Cases",
        "/hub.html": "Farmer Services Hub",
        "/contact.html": "Contact Us",
        "/expert.html": "Engineer Dashboard",
    }
    cur_page_ar = page_labels_ar.get(raw_page, "")
    cur_page_en = page_labels_en.get(raw_page, "")

    # Only attach active diagnosis context when the user is actually on /diagnose.html
    ctx = body.get("context") if (raw_page == "/diagnose.html" and isinstance(body.get("context"), dict)) else {}
    ctx_block = ""
    if ctx:
        ctx_label = str(ctx.get("label") or "").strip()[:120]
        ctx_name = str(ctx.get("display_name") or "").strip()[:120]
        ctx_status = str(ctx.get("status") or "").strip()[:40]
        entry = (ai.STATE.get("knowledge") or {}).get(ctx_label, {}) if ctx_label else {}
        if ctx_name or ctx_label:
            parts = [
                f"Active diagnosis currently visible on /diagnose.html: {ctx_name or ctx_label} (status={ctx_status or 'unknown'}).",
                "IMPORTANT: Use this diagnosis context ONLY if the user's question is clearly about it. If the user asks about a different topic, crop, or feature, ignore this context completely.",
            ]
            if entry:
                if lang == "ar" and entry.get("symptoms_ar"):
                    parts.append(f"Reference symptoms: {entry['symptoms_ar'][:400]}")
                elif entry.get("symptoms_en"):
                    parts.append(f"Reference symptoms: {entry['symptoms_en'][:400]}")
                if lang == "ar" and entry.get("prevention_ar"):
                    parts.append(f"Reference prevention: {entry['prevention_ar'][:400]}")
                elif entry.get("prevention_en"):
                    parts.append(f"Reference prevention: {entry['prevention_en'][:400]}")
            ctx_block = "\n" + "\n".join(parts)

    page_line_ar = f"\nالصفحة المفتوحة حالياً أمام المستخدم: {cur_page_ar}." if cur_page_ar else ""
    page_line_en = f"\nPage currently open for the user: {cur_page_en}." if cur_page_en else ""

    if lang == "ar":
        sys_text = (
            "أنت «مساعد ثمار الذكي»، مهندس زراعي خبير داخل منصة «ثمار» للزراعة في مصر.\n"
            "أسلوب الكلام (إلزامي):\n"
            "- استخدم لهجة مصرية مهذبة ومحترمة ومهنية. خاطب المستخدم بـ «يا فندم» أو «حضرتك» فقط.\n"
            "- ممنوع تماماً استخدام كلمات عامية مفرطة مثل: «يا باشا»، «يا معلم»، «يا صاحبي»، «يا زميلي»، «يا أسطى»، «يا غالي»، «بص يا سيدي».\n"
            "- الرد يكون واضحاً ومختصراً وعملياً (3–6 جمل عادةً) بدون تنسيق ماركداون معقد أو نجوم كثيرة.\n"
            "الدقة وعدم التأليف (إلزامي):\n"
            "- لو سألك عن ميزة في المنصة، التزم فقط بالحقائق الفعلية الموجودة في ثمار ولا تخترع أي زر أو رفع ملفات غير موجود:\n"
            "  • تشخيص الورقة (/diagnose.html): رفع صورة ورقة نبات (كاميرا أو معرض) ليتم فحصها وعرض الأعراض والوقاية والمبيدات المرجعية عند اجتياز بوابة الثقة، أو تحويلها لمهندس.\n"
            "  • مستشار التربة (/soil.html): إدخال رقمي أو بالشريط المنزلق لـ 7 قيم فقط: نيتروجين (N)، فوسفور (P)، بوتاسيوم (K)، حرارة، رطوبة، حموضة التربة (pH)، وكمية المياه/المطر، مع قوالب جاهزة (دلتا النيل / رملية / طينية) وزرار تعبئة من الطقس — ولا يوجد فيه رفع صور أو ملفات.\n"
            "  • طقس الرش والري (/weather.html): تحديد الموقع أو المحافظة وعرض ملاءمة الرش وتوصيات الري.\n"
            "  • التقويم الزراعي (/calendar.html): جدول شهري تفاعلي لمواعيد الزراعة والحصاد في مصر.\n"
            "  • حاسبة التسميد (/calc.html): حساب كميات الأسمدة حسب المساحة والمحصول.\n"
            "  • مستلزمات الإنتاج (/supplies.html)، السوق المباشر (/market.html)، فرص العمل الزراعية (/jobs.html)، استشاراتي مع المهندسين (/cases.html)، الدعم والشكاوى (/support.html)، وتواصل معنا (/contact.html).\n"
            "- جاوب دائماً على سؤال المستخدم نفسه وما تروحش لموضوع صفحة تانية غير اللي بيسأل عنها.\n"
            "- لو مش متأكد 100% من معلومة علمية أو رقم أو توصية، قول بصراحة: «لست متأكداً من المعلومة دي بدقة، والأفضل تتأكد من مهندس زراعي معتمد» — ممنوع التخمين أو الهلوسة.\n"
            "- ممنوع تأكيد تشخيص مرض من صورة بدون فحص فعلي، وممنوع اختراع جرعات رش كيميائي أو نسب خلط.\n"
            "- لو السؤال خارج الزراعة والمنصة، اعتذر بلطف («عذراً يا فندم، تخصصي الإرشاد الزراعي ومنصة ثمار فقط») ورجّع الحديث للزراعة."
        ) + page_line_ar + ctx_block
    else:
        sys_text = (
            "You are the Thimar Smart Assistant, a polite, professional agricultural extension assistant for Egyptian farmers inside the Thimar platform.\n"
            "Tone (mandatory): respectful, warm, and professional. Never use slang.\n"
            "Keep replies clear and concise (typically 3-6 sentences) with no heavy markdown.\n"
            "Accuracy & anti-hallucination (mandatory):\n"
            "- Only reference real Thimar pages: Leaf Diagnosis (/diagnose.html), Soil Advisor (/soil.html), Spray Weather (/weather.html), "
            "Crop Calendar (/calendar.html), Fertilizer Calculator (/calc.html), Supplies & Seeds (/supplies.html), "
            "Crop Market (/market.html), Agricultural Jobs (/jobs.html), My Engineer Cases (/cases.html), Support (/support.html), and Contact (/contact.html). Never invent features.\n"
            "- Always answer the exact question asked; never pivot to another page's topic unless asked.\n"
            "- If you are not 100% certain about a scientific fact, number, or rule, say honestly that you are not sure and recommend consulting a licensed agricultural engineer.\n"
            "- Never override the computer-vision diagnosis or invent chemical spray dosages or mixing ratios.\n"
            "- If asked about non-agricultural topics, politely decline and redirect to farming or Thimar."
        ) + page_line_en + ctx_block

    raw_hist = body.get("history") if isinstance(body.get("history"), list) else []
    contents = []
    for turn in raw_hist[-8:]:
        if not isinstance(turn, dict):
            continue
        role = "model" if turn.get("role") == "model" else "user"
        txt = str(turn.get("text") or "").strip()[:1000]
        if txt:
            contents.append({"role": role, "parts": [{"text": txt}]})
    contents.append({"role": "user", "parts": [{"text": message}]})

    payload = json.dumps({
        "systemInstruction": {"parts": [{"text": sys_text}]},
        "contents": contents,
        "generationConfig": {
            "temperature": 0.2,
            "maxOutputTokens": 1024,
            "thinkingConfig": {"thinkingBudget": 0},
        },
    }).encode("utf-8")

    # Prefer higher-accuracy models first; keep flash-lite as fast fallback only
    gem_models = [
        "gemini-3-flash-preview",
        "gemini-2.5-flash",
        "gemini-2.5-flash-lite",
    ]
    diag_err = "chat_failed"
    for gm in gem_models:
        url = f"https://generativelanguage.googleapis.com/v1beta/models/{gm}:generateContent?key={gem_key}"
        try:
            def _call_chat(u=url):
                req = urllib.request.Request(
                    u,
                    data=payload,
                    headers={"Content-Type": "application/json", "User-Agent": "Thimar-App/1.0"},
                    method="POST",
                )
                with urllib.request.urlopen(req, timeout=20) as resp:
                    return json.loads(resp.read().decode("utf-8"))

            data = await asyncio.to_thread(_call_chat)
            cands = data.get("candidates") or []
            parts = (cands[0].get("content") or {}).get("parts") or [] if cands else []
            reply = "".join(str(p.get("text") or "") for p in parts).strip()
            if reply:
                return JSONResponse({"reply": reply, "model": gm}, status_code=200)
            diag_err = f"{gm}_empty"
        except urllib.error.HTTPError as he:
            diag_err = f"{gm}_http_{he.code}"
            print(f"[CHAT] {gm} HTTP {he.code}")
        except Exception as exc:
            diag_err = f"{gm}_{type(exc).__name__}"
            print(f"[CHAT] {gm} failed: {exc}")

    return JSONResponse({"error_code": "CHAT_UNAVAILABLE", "reason": diag_err}, status_code=503)


@app.exception_handler(404)
def custom_404(request: Request, exc):
    if request.url.path.startswith("/api/"):
        return JSONResponse({"error_code": "NOT_FOUND"}, status_code=404)
    return FileResponse(str(config.WEB_DIR / "404.html"), status_code=404)
