# What it does: Plain SQLite database, Argon2id auth, signed cookies, admin audit, and consultations.
# Input: DB path in config.DB_PATH, user credentials, and consultation/soil payloads.
# Output: Initialized SQLite tables, user/case/message/audit records, and stats/CSV.
# How to run: .\.venv\Scripts\python.exe app/db.py make-admin <username>

import csv
import io
import json
import sqlite3
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

from argon2 import PasswordHasher
from argon2.exceptions import VerifyMismatchError
from itsdangerous import BadSignature, SignatureExpired, URLSafeTimedSerializer

ROOT_DIR = Path(__file__).resolve().parent.parent
if str(ROOT_DIR) not in sys.path:
    sys.path.insert(0, str(ROOT_DIR))

import config

PH = PasswordHasher()
SCHEMA_VERSION = 3
SCHEMA_VERSION = 4

_EXPECTED_COLUMNS = {
    "users": {
        "engineer_status": "TEXT NOT NULL DEFAULT 'none'",
        "full_name": "TEXT NOT NULL DEFAULT ''",
        "credential_note": "TEXT NOT NULL DEFAULT ''",
        "phone": "TEXT NOT NULL DEFAULT ''",
        "bio": "TEXT DEFAULT ''",
        "avatar_file": "TEXT NOT NULL DEFAULT ''",
        "id_card_file": "TEXT NOT NULL DEFAULT ''",
        "rejection_reason": "TEXT NOT NULL DEFAULT ''",
        "is_active": "INTEGER NOT NULL DEFAULT 1",
        "session_version": "INTEGER NOT NULL DEFAULT 1",
        "language": "TEXT NOT NULL DEFAULT 'ar'",
        "created_at": "TEXT NOT NULL DEFAULT ''",
    },
    "audit_logs": {"reason": "TEXT NOT NULL DEFAULT ''", "created_at": "TEXT NOT NULL DEFAULT ''"},
    "scans": {"user_id": "INTEGER NULL", "model_version": "TEXT NOT NULL DEFAULT ''"},
    "consultations": {
        "engineer_id": "INTEGER NULL",
        "farmer_note": "TEXT NOT NULL DEFAULT ''",
        "verdict_label": "TEXT NULL",
        "verdict_note": "TEXT NULL",
        "rating": "INTEGER NULL",
        "rating_note": "TEXT DEFAULT ''",
    },
    "messages": {"images_json": "TEXT NOT NULL DEFAULT '[]'", "created_at": "TEXT NOT NULL DEFAULT ''"},
    "soil_analyses": {"user_id": "INTEGER NULL"},
    "login_attempts": {"fail_count": "INTEGER NOT NULL DEFAULT 0", "locked_until": "TEXT NULL"},
}


def utc_now_iso():
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def get_conn(db_path=None):
    target = Path(db_path or config.DB_PATH)
    target.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(str(target), check_same_thread=False)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    return conn


def init_db(db_path=None):
    with get_conn(db_path) as conn:
        conn.executescript(
            """
            CREATE TABLE IF NOT EXISTS users (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                username TEXT NOT NULL UNIQUE,
                password_hash TEXT NOT NULL,
                role TEXT NOT NULL CHECK(role IN ('farmer', 'engineer', 'admin')),
                engineer_status TEXT NOT NULL DEFAULT 'none' CHECK(engineer_status IN ('none', 'pending', 'approved', 'rejected')),
                full_name TEXT NOT NULL DEFAULT '',
                credential_note TEXT NOT NULL DEFAULT '',
                phone TEXT NOT NULL DEFAULT '',
                bio TEXT DEFAULT '',
                avatar_file TEXT NOT NULL DEFAULT '',
                id_card_file TEXT NOT NULL DEFAULT '',
                rejection_reason TEXT NOT NULL DEFAULT '',
                is_active INTEGER NOT NULL DEFAULT 1,
                session_version INTEGER NOT NULL DEFAULT 1,
                language TEXT NOT NULL DEFAULT 'ar',
                created_at TEXT NOT NULL
            );
            CREATE TABLE IF NOT EXISTS audit_logs (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                admin_id INTEGER NOT NULL,
                target_user_id INTEGER NOT NULL,
                action TEXT NOT NULL,
                reason TEXT NOT NULL DEFAULT '',
                created_at TEXT NOT NULL,
                FOREIGN KEY(admin_id) REFERENCES users(id) ON DELETE CASCADE,
                FOREIGN KEY(target_user_id) REFERENCES users(id) ON DELETE CASCADE
            );
            CREATE TABLE IF NOT EXISTS scans (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                user_id INTEGER NULL,
                created_at TEXT NOT NULL,
                predicted_label TEXT NOT NULL,
                confidence REAL NOT NULL,
                status TEXT NOT NULL,
                model_version TEXT NOT NULL,
                FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE SET NULL
            );
            CREATE TABLE IF NOT EXISTS consultations (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                farmer_id INTEGER NOT NULL,
                engineer_id INTEGER NULL,
                image_file TEXT NOT NULL,
                ai_result_json TEXT NOT NULL,
                farmer_note TEXT NOT NULL DEFAULT '',
                status TEXT NOT NULL CHECK(status IN ('open', 'claimed', 'closed')),
                verdict_label TEXT NULL,
                verdict_note TEXT NULL,
                rating INTEGER NULL,
                rating_note TEXT DEFAULT '',
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL,
                FOREIGN KEY(farmer_id) REFERENCES users(id) ON DELETE CASCADE,
                FOREIGN KEY(engineer_id) REFERENCES users(id) ON DELETE SET NULL
            );
            CREATE TABLE IF NOT EXISTS messages (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                consultation_id INTEGER NOT NULL,
                sender_id INTEGER NOT NULL,
                text TEXT NOT NULL,
                images_json TEXT NOT NULL DEFAULT '[]',
                created_at TEXT NOT NULL,
                FOREIGN KEY(consultation_id) REFERENCES consultations(id) ON DELETE CASCADE,
                FOREIGN KEY(sender_id) REFERENCES users(id) ON DELETE CASCADE
            );
            CREATE TABLE IF NOT EXISTS soil_analyses (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                user_id INTEGER NULL,
                created_at TEXT NOT NULL,
                inputs_json TEXT NOT NULL,
                result_json TEXT NOT NULL,
                FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE SET NULL
            );
            CREATE TABLE IF NOT EXISTS login_attempts (
                attempt_key TEXT PRIMARY KEY,
                fail_count INTEGER NOT NULL DEFAULT 0,
                first_fail_at TEXT NOT NULL,
                locked_until TEXT NULL
            );
            CREATE TABLE IF NOT EXISTS schema_meta (
                key TEXT PRIMARY KEY,
                value TEXT NOT NULL
            );
            """
        )
        _migrate_schema(conn)


def _migrate_schema(conn):
    for table, cols in _EXPECTED_COLUMNS.items():
        existing = {r["name"] for r in conn.execute(f"PRAGMA table_info({table})").fetchall()}
        for col, spec in cols.items():
            if col not in existing:
                conn.execute(f"ALTER TABLE {table} ADD COLUMN {col} {spec}")

    # Rebuild users table if an older DB still enforces CHECK(role IN ('farmer', 'engineer')).
    row = conn.execute("SELECT sql FROM sqlite_master WHERE type='table' AND name='users'").fetchone()
    if row and row["sql"] and "'admin'" not in row["sql"]:
        conn.execute("PRAGMA foreign_keys = OFF")
        conn.executescript(
            """
            CREATE TABLE users_new (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                username TEXT NOT NULL UNIQUE,
                password_hash TEXT NOT NULL,
                role TEXT NOT NULL CHECK(role IN ('farmer', 'engineer', 'admin')),
                engineer_status TEXT NOT NULL DEFAULT 'none' CHECK(engineer_status IN ('none', 'pending', 'approved', 'rejected')),
                full_name TEXT NOT NULL DEFAULT '',
                credential_note TEXT NOT NULL DEFAULT '',
                phone TEXT NOT NULL DEFAULT '',
                bio TEXT DEFAULT '',
                avatar_file TEXT NOT NULL DEFAULT '',
                id_card_file TEXT NOT NULL DEFAULT '',
                rejection_reason TEXT NOT NULL DEFAULT '',
                is_active INTEGER NOT NULL DEFAULT 1,
                session_version INTEGER NOT NULL DEFAULT 1,
                language TEXT NOT NULL DEFAULT 'ar',
                created_at TEXT NOT NULL
            );
            INSERT INTO users_new (id, username, password_hash, role, engineer_status, full_name, credential_note, phone, rejection_reason, is_active, session_version, language, created_at)
            SELECT id, username, password_hash, role, engineer_status, full_name, credential_note, phone, rejection_reason, is_active, session_version, language, created_at FROM users;
            DROP TABLE users;
            ALTER TABLE users_new RENAME TO users;
            """
        )
        conn.execute("PRAGMA foreign_keys = ON")

    conn.execute(f"PRAGMA user_version = {SCHEMA_VERSION}")
    conn.execute(
        "INSERT OR REPLACE INTO schema_meta (key, value) VALUES ('schema_version', ?)",
        (str(SCHEMA_VERSION),),
    )


def _serializer():
    return URLSafeTimedSerializer(config.get_secret_key(), salt="plant-doctor-session")


def sign_session_token(user_id, role, session_version=1):
    return _serializer().dumps({"uid": int(user_id), "role": str(role), "sv": int(session_version)})


def read_session_token(token):
    if not token:
        return None
    try:
        data = _serializer().loads(token, max_age=config.SESSION_MAX_AGE_SECONDS)
        if not isinstance(data, dict) or "uid" not in data:
            return None
        return data
    except (BadSignature, SignatureExpired):
        return None


def create_user(username, password, full_name="", language="ar", role="farmer", credential_note="", phone="", id_card_file="", db_path=None):
    clean_user = str(username or "").strip().lower()
    if len(clean_user) < 3 or len(clean_user) > 40 or not clean_user.replace("_", "").isalnum():
        raise ValueError("INVALID_USERNAME")
    if not password or len(password) < 6:
        raise ValueError("WEAK_PASSWORD")
    if role not in ("farmer", "engineer"):
        raise ValueError("INVALID_ROLE")
    clean_name = str(full_name or "").strip()[:80]
    clean_cred = str(credential_note or "").strip()[:300]
    clean_phone = str(phone or "").strip()[:30]
    if role == "engineer" and (not clean_name or not clean_cred):
        raise ValueError("ENGINEER_DETAILS_REQUIRED")
    eng_status = "pending" if role == "engineer" else "none"
    lang = "en" if language == "en" else "ar"
    pw_hash = PH.hash(password)
    now = utc_now_iso()
    with get_conn(db_path) as conn:
        if conn.execute("SELECT id FROM users WHERE username = ?", (clean_user,)).fetchone():
            raise ValueError("USERNAME_TAKEN")
        cur = conn.execute(
            """
            INSERT INTO users (username, password_hash, role, engineer_status, full_name, credential_note, phone, id_card_file, language, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (clean_user, pw_hash, role, eng_status, clean_name, clean_cred, clean_phone, str(id_card_file or ""), lang, now),
        )
        return int(cur.lastrowid)


def get_engineer_rating_stats(engineer_id, db_path=None):
    if not engineer_id:
        return {"avg_rating": None, "rating_count": 0}
    with get_conn(db_path) as conn:
        row = conn.execute(
            "SELECT AVG(rating) AS avg_rating, COUNT(rating) AS rating_count FROM consultations WHERE engineer_id = ? AND rating IS NOT NULL",
            (int(engineer_id),),
        ).fetchone()
    avg_val = round(float(row["avg_rating"]), 1) if row and row["avg_rating"] is not None else None
    cnt_val = int(row["rating_count"] or 0) if row else 0
    return {"avg_rating": avg_val, "rating_count": cnt_val}


def get_user_by_id(user_id, db_path=None):
    with get_conn(db_path) as conn:
        row = conn.execute(
            """
            SELECT id, username, role, engineer_status, full_name, credential_note, phone, bio,
                   avatar_file, id_card_file, rejection_reason, is_active, session_version, language, created_at
            FROM users WHERE id = ?
            """,
            (int(user_id),),
        ).fetchone()
        if not row:
            return None
        user = dict(row)
        if user["role"] == "engineer":
            user.update(get_engineer_rating_stats(user["id"], db_path=db_path))
        return user


def update_user_profile(user_id, full_name, phone, bio=None, db_path=None):
    with get_conn(db_path) as conn:
        if bio is not None:
            conn.execute(
                "UPDATE users SET full_name = ?, phone = ?, bio = ? WHERE id = ?",
                (str(full_name or "").strip()[:80], str(phone or "").strip()[:30], str(bio or "").strip()[:500], int(user_id)),
            )
        else:
            conn.execute(
                "UPDATE users SET full_name = ?, phone = ? WHERE id = ?",
                (str(full_name or "").strip()[:80], str(phone or "").strip()[:30], int(user_id)),
            )


def set_user_avatar(user_id, avatar_file, uploads_dir=None, db_path=None):
    up_dir = Path(uploads_dir or config.UPLOADS_DIR)
    with get_conn(db_path) as conn:
        old = conn.execute("SELECT avatar_file FROM users WHERE id = ?", (int(user_id),)).fetchone()
        if old and old["avatar_file"]:
            old_p = up_dir / old["avatar_file"]
            if old_p.exists():
                old_p.unlink()
        conn.execute("UPDATE users SET avatar_file = ? WHERE id = ?", (str(avatar_file), int(user_id)))


def change_user_password(user_id, old_password, new_password, db_path=None):
    if not new_password or len(new_password) < 6:
        raise ValueError("WEAK_PASSWORD")
    with get_conn(db_path) as conn:
        row = conn.execute("SELECT password_hash FROM users WHERE id = ?", (int(user_id),)).fetchone()
        if not row:
            raise ValueError("UNAUTHORIZED")
        try:
            PH.verify(row["password_hash"], old_password or "")
        except VerifyMismatchError:
            raise ValueError("WRONG_PASSWORD")
        conn.execute("UPDATE users SET password_hash = ? WHERE id = ?", (PH.hash(new_password), int(user_id)))


def get_user_by_username(username, db_path=None):
    clean_user = str(username or "").strip().lower()
    with get_conn(db_path) as conn:
        row = conn.execute("SELECT * FROM users WHERE username = ?", (clean_user,)).fetchone()
        return dict(row) if row else None


def is_login_locked(username, client_ip, db_path=None):
    key = f"{str(username or '').strip().lower()}|{client_ip or 'local'}"
    now = datetime.now(timezone.utc)
    with get_conn(db_path) as conn:
        row = conn.execute("SELECT locked_until FROM login_attempts WHERE attempt_key = ?", (key,)).fetchone()
        if row and row["locked_until"]:
            until = datetime.strptime(row["locked_until"], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
            if now < until:
                return True
    return False


def record_login_failure(username, client_ip, db_path=None):
    key = f"{str(username or '').strip().lower()}|{client_ip or 'local'}"
    now = datetime.now(timezone.utc)
    now_iso = now.strftime("%Y-%m-%dT%H:%M:%SZ")
    with get_conn(db_path) as conn:
        row = conn.execute("SELECT fail_count, first_fail_at FROM login_attempts WHERE attempt_key = ?", (key,)).fetchone()
        if row:
            first = datetime.strptime(row["first_fail_at"], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
            if now - first > timedelta(minutes=config.LOGIN_LOCK_MINUTES):
                cnt, first_iso = 1, now_iso
            else:
                cnt, first_iso = int(row["fail_count"]) + 1, row["first_fail_at"]
        else:
            cnt, first_iso = 1, now_iso
        locked_until = (now + timedelta(minutes=config.LOGIN_LOCK_MINUTES)).strftime("%Y-%m-%dT%H:%M:%SZ") if cnt >= config.LOGIN_MAX_FAILURES else None
        conn.execute(
            """
            INSERT INTO login_attempts (attempt_key, fail_count, first_fail_at, locked_until)
            VALUES (?, ?, ?, ?)
            ON CONFLICT(attempt_key) DO UPDATE SET
                fail_count = excluded.fail_count, first_fail_at = excluded.first_fail_at, locked_until = excluded.locked_until
            """,
            (key, cnt, first_iso, locked_until),
        )


def clear_login_failures(username, client_ip, db_path=None):
    key = f"{str(username or '').strip().lower()}|{client_ip or 'local'}"
    with get_conn(db_path) as conn:
        conn.execute("DELETE FROM login_attempts WHERE attempt_key = ?", (key,))


def verify_user_login(username, password, client_ip, db_path=None):
    if is_login_locked(username, client_ip, db_path=db_path):
        return None, "TOO_MANY_ATTEMPTS"
    user = get_user_by_username(username, db_path=db_path)
    if not user:
        record_login_failure(username, client_ip, db_path=db_path)
        return None, "INVALID_CREDENTIALS"
    try:
        PH.verify(user["password_hash"], password or "")
    except VerifyMismatchError:
        record_login_failure(username, client_ip, db_path=db_path)
        return None, "INVALID_CREDENTIALS"
    if not int(user.get("is_active", 1)):
        return None, "ACCOUNT_DISABLED"
    clear_login_failures(username, client_ip, db_path=db_path)
    user.pop("password_hash", None)
    return user, None


def make_admin(username, db_path=None):
    clean_user = str(username or "").strip().lower()
    with get_conn(db_path) as conn:
        cur = conn.execute(
            "UPDATE users SET role = 'admin', engineer_status = 'none', is_active = 1, session_version = session_version + 1 WHERE username = ?",
            (clean_user,),
        )
        return cur.rowcount > 0


def set_engineer_decision(admin_id, target_user_id, approve, reason="", uploads_dir=None, db_path=None):
    clean_reason = str(reason or "").strip()[:300]
    new_status = "approved" if approve else "rejected"
    action = "approve_engineer" if approve else "reject_engineer"
    sv_inc = 0 if approve else 1
    up_dir = Path(uploads_dir or config.UPLOADS_DIR)
    now = utc_now_iso()
    with get_conn(db_path) as conn:
        if not approve:
            old = conn.execute("SELECT id_card_file FROM users WHERE id = ?", (int(target_user_id),)).fetchone()
            if old and old["id_card_file"]:
                p = up_dir / old["id_card_file"]
                if p.exists():
                    p.unlink()
        cur = conn.execute(
            """
            UPDATE users
            SET engineer_status = ?, rejection_reason = ?, id_card_file = CASE WHEN ? THEN id_card_file ELSE '' END,
                session_version = session_version + ?
            WHERE id = ? AND role = 'engineer'
            """,
            (new_status, "" if approve else clean_reason, 1 if approve else 0, sv_inc, int(target_user_id)),
        )
        if cur.rowcount == 0:
            return False
        conn.execute(
            "INSERT INTO audit_logs (admin_id, target_user_id, action, reason, created_at) VALUES (?, ?, ?, ?, ?)",
            (int(admin_id), int(target_user_id), action, clean_reason, now),
        )
        return True


def set_user_active(admin_id, target_user_id, active, reason="", db_path=None):
    clean_reason = str(reason or "").strip()[:300]
    action = "reactivate_user" if active else "deactivate_user"
    now = utc_now_iso()
    with get_conn(db_path) as conn:
        cur = conn.execute(
            "UPDATE users SET is_active = ?, session_version = session_version + 1 WHERE id = ? AND id != ?",
            (1 if active else 0, int(target_user_id), int(admin_id)),
        )
        if cur.rowcount == 0:
            return False
        conn.execute(
            "INSERT INTO audit_logs (admin_id, target_user_id, action, reason, created_at) VALUES (?, ?, ?, ?, ?)",
            (int(admin_id), int(target_user_id), action, clean_reason, now),
        )
        return True


def get_admin_dashboard(db_path=None):
    with get_conn(db_path) as conn:
        users = conn.execute(
            """
            SELECT id, username, role, engineer_status, full_name, credential_note, phone,
                   id_card_file, rejection_reason, is_active, created_at
            FROM users ORDER BY id DESC
            """
        ).fetchall()
        logs = conn.execute(
            """
            SELECT a.id, a.action, a.reason, a.created_at, adm.username AS admin_username, tgt.username AS target_username
            FROM audit_logs a
            JOIN users adm ON adm.id = a.admin_id
            JOIN users tgt ON tgt.id = a.target_user_id
            ORDER BY a.id DESC LIMIT 50
            """
        ).fetchall()
        c_open = conn.execute("SELECT COUNT(*) FROM consultations WHERE status != 'closed'").fetchone()[0]
        c_closed = conn.execute("SELECT COUNT(*) FROM consultations WHERE status = 'closed'").fetchone()[0]
        scans = conn.execute("SELECT COUNT(*) FROM scans").fetchone()[0]
    u_list = [dict(r) for r in users]
    pending = [u for u in u_list if u["role"] == "engineer" and u["engineer_status"] == "pending"]
    counts = {
        "total_users": len(u_list),
        "farmers": sum(1 for u in u_list if u["role"] == "farmer"),
        "engineers_pending": len(pending),
        "engineers_approved": sum(1 for u in u_list if u["role"] == "engineer" and u["engineer_status"] == "approved"),
        "consultations_open": int(c_open),
        "consultations_closed": int(c_closed),
        "total_scans": int(scans),
    }
    return {"counts": counts, "pending_engineers": pending, "users": u_list, "audit_logs": [dict(r) for r in logs]}


def delete_user_and_data(user_id, uploads_dir=None, db_path=None):
    up_dir = Path(uploads_dir or config.UPLOADS_DIR)
    with get_conn(db_path) as conn:
        u_row = conn.execute("SELECT avatar_file, id_card_file FROM users WHERE id = ?", (int(user_id),)).fetchone()
        if u_row:
            for col in ("avatar_file", "id_card_file"):
                if u_row[col] and (up_dir / u_row[col]).exists():
                    (up_dir / u_row[col]).unlink()
        for r in conn.execute("SELECT id, image_file FROM consultations WHERE farmer_id = ?", (int(user_id),)).fetchall():
            if r["image_file"] and (up_dir / r["image_file"]).exists():
                (up_dir / r["image_file"]).unlink()
            for mr in conn.execute("SELECT images_json FROM messages WHERE consultation_id = ?", (r["id"],)).fetchall():
                for fname in json.loads(mr["images_json"] or "[]"):
                    if fname and (up_dir / fname).exists():
                        (up_dir / fname).unlink()
        for mr in conn.execute("SELECT images_json FROM messages WHERE sender_id = ?", (int(user_id),)).fetchall():
            for fname in json.loads(mr["images_json"] or "[]"):
                if fname and (up_dir / fname).exists():
                    (up_dir / fname).unlink()
        conn.execute("DELETE FROM users WHERE id = ?", (int(user_id),))


def log_scan(user_id, predicted_label, confidence, status, model_version, db_path=None):
    with get_conn(db_path) as conn:
        conn.execute(
            "INSERT INTO scans (user_id, created_at, predicted_label, confidence, status, model_version) VALUES (?, ?, ?, ?, ?, ?)",
            (user_id, utc_now_iso(), str(predicted_label), float(confidence), str(status), str(model_version)),
        )


def log_soil_analysis(user_id, inputs_dict, result_dict, db_path=None):
    with get_conn(db_path) as conn:
        conn.execute(
            "INSERT INTO soil_analyses (user_id, created_at, inputs_json, result_json) VALUES (?, ?, ?, ?)",
            (user_id, utc_now_iso(), json.dumps(inputs_dict, ensure_ascii=False), json.dumps(result_dict, ensure_ascii=False)),
        )


def create_consultation(farmer_id, image_file, ai_result, farmer_note="", db_path=None):
    now = utc_now_iso()
    with get_conn(db_path) as conn:
        cur = conn.execute(
            "INSERT INTO consultations (farmer_id, engineer_id, image_file, ai_result_json, farmer_note, status, created_at, updated_at) VALUES (?, NULL, ?, ?, ?, 'open', ?, ?)",
            (int(farmer_id), str(image_file), json.dumps(ai_result, ensure_ascii=False), str(farmer_note or "").strip()[:1000], now, now),
        )
        return int(cur.lastrowid)


def _format_consult(row, db_path=None):
    d = dict(row)
    d["ai_result"] = json.loads(d.pop("ai_result_json") or "{}")
    if d.get("engineer_id"):
        stats = get_engineer_rating_stats(d["engineer_id"], db_path=db_path)
        d["engineer_avg_rating"] = stats["avg_rating"]
        d["engineer_rating_count"] = stats["rating_count"]
    else:
        d["engineer_avg_rating"] = None
        d["engineer_rating_count"] = 0
    return d


def list_consultations(user, db_path=None):
    with get_conn(db_path) as conn:
        if user["role"] == "engineer":
            rows = conn.execute(
                """
                SELECT c.*, f.username AS farmer_username, e.username AS engineer_username,
                       e.full_name AS engineer_full_name, e.bio AS engineer_bio, e.avatar_file AS engineer_avatar
                FROM consultations c JOIN users f ON f.id = c.farmer_id LEFT JOIN users e ON e.id = c.engineer_id
                WHERE c.status = 'open' OR c.engineer_id = ?
                ORDER BY CASE c.status WHEN 'open' THEN 0 WHEN 'claimed' THEN 1 ELSE 2 END, c.updated_at DESC
                """,
                (int(user["id"]),),
            ).fetchall()
        else:
            rows = conn.execute(
                """
                SELECT c.*, f.username AS farmer_username, e.username AS engineer_username,
                       e.full_name AS engineer_full_name, e.bio AS engineer_bio, e.avatar_file AS engineer_avatar
                FROM consultations c JOIN users f ON f.id = c.farmer_id LEFT JOIN users e ON e.id = c.engineer_id
                WHERE c.farmer_id = ? ORDER BY c.updated_at DESC
                """,
                (int(user["id"]),),
            ).fetchall()
    return [_format_consult(r, db_path=db_path) for r in rows]


def get_consultation(cid, db_path=None):
    with get_conn(db_path) as conn:
        row = conn.execute(
            """
            SELECT c.*, f.username AS farmer_username, e.username AS engineer_username,
                   e.full_name AS engineer_full_name, e.bio AS engineer_bio, e.avatar_file AS engineer_avatar
            FROM consultations c JOIN users f ON f.id = c.farmer_id LEFT JOIN users e ON e.id = c.engineer_id
            WHERE c.id = ?
            """,
            (int(cid),),
        ).fetchone()
        return _format_consult(row, db_path=db_path) if row else None


def claim_consultation(cid, engineer_id, db_path=None):
    now = utc_now_iso()
    with get_conn(db_path) as conn:
        cur = conn.execute(
            "UPDATE consultations SET engineer_id = ?, status = 'claimed', updated_at = ? WHERE id = ? AND engineer_id IS NULL AND status = 'open'",
            (int(engineer_id), now, int(cid)),
        )
        return cur.rowcount == 1


def unclaim_consultation(cid, engineer_id, db_path=None):
    now = utc_now_iso()
    with get_conn(db_path) as conn:
        cur = conn.execute(
            "UPDATE consultations SET engineer_id = NULL, status = 'open', updated_at = ? WHERE id = ? AND engineer_id = ? AND status = 'claimed'",
            (now, int(cid), int(engineer_id)),
        )
        return cur.rowcount == 1


def close_consultation_with_verdict(cid, engineer_id, verdict_label, verdict_note="", db_path=None):
    now = utc_now_iso()
    with get_conn(db_path) as conn:
        cur = conn.execute(
            """
            UPDATE consultations
            SET status = 'closed', verdict_label = ?, verdict_note = ?, updated_at = ?
            WHERE id = ? AND engineer_id = ? AND status = 'claimed'
            """,
            (str(verdict_label), str(verdict_note or "").strip()[:1000], now, int(cid), int(engineer_id)),
        )
        return cur.rowcount == 1


def rate_consultation(cid, farmer_id, rating, rating_note="", db_path=None):
    stars = int(rating)
    if stars < 1 or stars > 5:
        raise ValueError("INVALID_RATING")
    now = utc_now_iso()
    with get_conn(db_path) as conn:
        cur = conn.execute(
            "UPDATE consultations SET rating = ?, rating_note = ?, updated_at = ? WHERE id = ? AND farmer_id = ? AND status = 'closed' AND rating IS NULL",
            (stars, str(rating_note or "").strip()[:500], now, int(cid), int(farmer_id)),
        )
        return cur.rowcount == 1


def add_message(cid, sender_id, text, images=None, db_path=None):
    clean = str(text or "").strip()[:1000]
    img_list = list(images or [])[:3]
    if not clean and not img_list:
        raise ValueError("EMPTY_MESSAGE")
    now = utc_now_iso()
    with get_conn(db_path) as conn:
        cur = conn.execute(
            "INSERT INTO messages (consultation_id, sender_id, text, images_json, created_at) VALUES (?, ?, ?, ?, ?)",
            (int(cid), int(sender_id), clean, json.dumps(img_list), now),
        )
        conn.execute("UPDATE consultations SET updated_at = ? WHERE id = ?", (now, int(cid)))
        return int(cur.lastrowid)


def list_messages(cid, after_id=0, db_path=None):
    with get_conn(db_path) as conn:
        rows = conn.execute(
            """
            SELECT m.id, m.consultation_id, m.sender_id, u.username AS sender_username, u.role AS sender_role,
                   u.avatar_file AS sender_avatar, m.text, m.images_json, m.created_at
            FROM messages m JOIN users u ON u.id = m.sender_id
            WHERE m.consultation_id = ? AND m.id > ? ORDER BY m.id ASC
            """,
            (int(cid), int(after_id)),
        ).fetchall()
        out = []
        for r in rows:
            d = dict(r)
            d["images"] = json.loads(d.pop("images_json") or "[]")
            out.append(d)
        return out


def get_engineer_stats(db_path=None):
    with get_conn(db_path) as conn:
        rows = conn.execute(
            "SELECT ai_result_json, verdict_label, created_at, updated_at FROM consultations WHERE status = 'closed' AND verdict_label IS NOT NULL"
        ).fetchall()
    total = len(rows)
    top1_agree, top3_agree, resp_mins, per_disease = 0, 0, [], {}
    for r in rows:
        ai_res = json.loads(r["ai_result_json"] or "{}")
        pred = ai_res.get("predicted_label", "unknown")
        top3 = [x.get("label") for x in ai_res.get("top3", [])]
        verdict = r["verdict_label"]
        t1, t3 = int(pred == verdict), int(verdict in top3)
        top1_agree += t1
        top3_agree += t3
        dt = datetime.strptime(r["updated_at"], "%Y-%m-%dT%H:%M:%SZ") - datetime.strptime(r["created_at"], "%Y-%m-%dT%H:%M:%SZ")
        resp_mins.append(max(0.0, dt.total_seconds() / 60.0))
        d_entry = per_disease.setdefault(verdict, {"label": verdict, "cases": 0, "top1_agree": 0, "top3_agree": 0})
        d_entry["cases"] += 1
        d_entry["top1_agree"] += t1
        d_entry["top3_agree"] += t3
    per_list = [
        {"label": d["label"], "cases": d["cases"], "top1_rate": round(d["top1_agree"] / d["cases"], 4), "top3_rate": round(d["top3_agree"] / d["cases"], 4)}
        for d in sorted(per_disease.values(), key=lambda x: -x["cases"])
    ]
    return {
        "cases_answered": total,
        "avg_response_minutes": round(sum(resp_mins) / total, 2) if total else 0.0,
        "top1_agreement_rate": round(top1_agree / total, 4) if total else 0.0,
        "top3_agreement_rate": round(top3_agree / total, 4) if total else 0.0,
        "per_disease": per_list,
    }


def export_labeled_cases_csv(db_path=None):
    with get_conn(db_path) as conn:
        rows = conn.execute(
            "SELECT id, image_file, ai_result_json, verdict_label, verdict_note, created_at, updated_at FROM consultations WHERE status = 'closed' AND verdict_label IS NOT NULL ORDER BY id ASC"
        ).fetchall()
    out = io.StringIO()
    writer = csv.writer(out)
    writer.writerow(["consultation_id", "image_file", "ai_top1", "ai_confidence", "verdict_label", "verdict_note", "created_at", "closed_at"])
    for r in rows:
        ai_res = json.loads(r["ai_result_json"] or "{}")
        writer.writerow([r["id"], r["image_file"], ai_res.get("predicted_label", ""), ai_res.get("confidence", ""), r["verdict_label"], r["verdict_note"] or "", r["created_at"], r["updated_at"]])
    return out.getvalue()


if __name__ == "__main__":
    init_db()
    if len(sys.argv) == 3 and sys.argv[1] == "make-admin":
        ok = make_admin(sys.argv[2])
        print(f"Promoted {sys.argv[2]} to admin." if ok else f"User not found: {sys.argv[2]}")
        sys.exit(0 if ok else 1)
    print(f"Database initialized at {config.DB_PATH}")
