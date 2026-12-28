# What it does: Plain SQLite database, Argon2id auth, signed cookies, admin audit, and consultations.
# Input: DB path in config.DB_PATH, user credentials, and consultation/soil payloads.
# Output: Initialized SQLite tables, user/case/message/audit records, and stats/CSV.
# How to run: .\.venv\Scripts\python.exe app/db.py make-admin <username>

import csv
import io
import json
import os
import queue
import sqlite3
import sys
import time
from datetime import datetime, timedelta, timezone
from pathlib import Path

from argon2 import PasswordHasher
from argon2.exceptions import VerifyMismatchError
from itsdangerous import BadSignature, SignatureExpired, URLSafeTimedSerializer

ROOT_DIR = Path(__file__).resolve().parent.parent
if str(ROOT_DIR) not in sys.path:
    sys.path.insert(0, str(ROOT_DIR))

import config
from app import storage

PH = PasswordHasher()
SCHEMA_VERSION = 9
MAX_ENGINEER_SWITCHES = 2

_EXPECTED_COLUMNS = {
    "users": {
        "engineer_status": "TEXT NOT NULL DEFAULT 'none'",
        "full_name": "TEXT NOT NULL DEFAULT ''",
        "credential_note": "TEXT NOT NULL DEFAULT ''",
        "phone": "TEXT NOT NULL DEFAULT ''",
        "bio": "TEXT DEFAULT ''",
        "specialty": "TEXT NOT NULL DEFAULT ''",
        "governorate": "TEXT NOT NULL DEFAULT ''",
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
        "engineer_switches": "INTEGER NOT NULL DEFAULT 0",
    },
    "messages": {"images_json": "TEXT NOT NULL DEFAULT '[]'", "created_at": "TEXT NOT NULL DEFAULT ''"},
    "soil_analyses": {"user_id": "INTEGER NULL"},
    "login_attempts": {"fail_count": "INTEGER NOT NULL DEFAULT 0", "locked_until": "TEXT NULL"},
}


def utc_now_iso():
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


class _PgRow(dict):
    def __getitem__(self, key):
        if isinstance(key, int):
            return list(self.values())[key]
        return super().__getitem__(key)


class _PgCursor:
    def __init__(self, cur, lastrowid=None):
        self._cur = cur
        self.lastrowid = lastrowid
        self.rowcount = cur.rowcount

    def fetchone(self):
        row = self._cur.fetchone()
        return _PgRow(row) if row is not None else None

    def fetchall(self):
        return [_PgRow(r) for r in self._cur.fetchall()]


_PG_POOL = queue.Queue(maxsize=8)


def _acquire_pg_conn(dsn):
    import psycopg
    from psycopg.rows import dict_row
    while not _PG_POOL.empty():
        try:
            c = _PG_POOL.get_nowait()
            if not c.closed:
                return c
        except Exception:
            break
    return psycopg.connect(dsn, row_factory=dict_row, connect_timeout=10)


def _release_pg_conn(c):
    try:
        if c and not c.closed:
            _PG_POOL.put_nowait(c)
            return
    except Exception:
        pass
    try:
        if c and not c.closed:
            c.close()
    except Exception:
        pass


class _PgConn:
    def __init__(self, dsn):
        self._dsn = dsn
        self._conn = _acquire_pg_conn(dsn)

    def execute(self, sql, params=()):
        pg_sql = sql.strip().replace("?", "%s")
        lastrowid = None
        add_ret = (
            pg_sql.upper().startswith("INSERT INTO ")
            and "RETURNING" not in pg_sql.upper()
            and not pg_sql.upper().startswith("INSERT INTO LOGIN_ATTEMPTS")
            and not pg_sql.upper().startswith("INSERT INTO SCHEMA_META")
        )
        if add_ret:
            pg_sql = pg_sql + " RETURNING id"
        try:
            cur = self._conn.execute(pg_sql, tuple(params))
        except Exception:
            # Reconnect once if pooled socket was closed by Supabase idle timeout.
            try:
                self._conn.close()
            except Exception:
                pass
            self._conn = _acquire_pg_conn(self._dsn)
            cur = self._conn.execute(pg_sql, tuple(params))
        if add_ret:
            row = cur.fetchone()
            if row and "id" in row:
                lastrowid = int(row["id"])
        return _PgCursor(cur, lastrowid=lastrowid)

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc, tb):
        try:
            if exc_type:
                self._conn.rollback()
            else:
                self._conn.commit()
        finally:
            _release_pg_conn(self._conn)


def _pg_dsn(db_path=None):
    if db_path is not None:
        return ""
    return os.environ.get("DATABASE_URL", "").strip()


def get_conn(db_path=None):
    dsn = _pg_dsn(db_path)
    if dsn:
        return _PgConn(dsn)
    target = Path(db_path or config.DB_PATH)
    target.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(str(target), check_same_thread=False)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    return conn


def _init_pg_db(conn):
    stmts = [
        """CREATE TABLE IF NOT EXISTS users (
            id SERIAL PRIMARY KEY,
            username TEXT NOT NULL UNIQUE,
            password_hash TEXT NOT NULL,
            role TEXT NOT NULL CHECK(role IN ('farmer', 'engineer', 'admin')),
            engineer_status TEXT NOT NULL DEFAULT 'none' CHECK(engineer_status IN ('none', 'pending', 'approved', 'rejected')),
            full_name TEXT NOT NULL DEFAULT '',
            credential_note TEXT NOT NULL DEFAULT '',
            phone TEXT NOT NULL DEFAULT '',
            bio TEXT DEFAULT '',
            specialty TEXT NOT NULL DEFAULT '',
            governorate TEXT NOT NULL DEFAULT '',
            avatar_file TEXT NOT NULL DEFAULT '',
            id_card_file TEXT NOT NULL DEFAULT '',
            rejection_reason TEXT NOT NULL DEFAULT '',
            is_active INTEGER NOT NULL DEFAULT 1,
            session_version INTEGER NOT NULL DEFAULT 1,
            language TEXT NOT NULL DEFAULT 'ar',
            created_at TEXT NOT NULL
        )""",
        """CREATE TABLE IF NOT EXISTS audit_logs (
            id SERIAL PRIMARY KEY,
            admin_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
            target_user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
            action TEXT NOT NULL,
            reason TEXT NOT NULL DEFAULT '',
            created_at TEXT NOT NULL
        )""",
        """CREATE TABLE IF NOT EXISTS scans (
            id SERIAL PRIMARY KEY,
            user_id INTEGER NULL REFERENCES users(id) ON DELETE SET NULL,
            created_at TEXT NOT NULL,
            predicted_label TEXT NOT NULL,
            confidence DOUBLE PRECISION NOT NULL,
            status TEXT NOT NULL,
            model_version TEXT NOT NULL
        )""",
        """CREATE TABLE IF NOT EXISTS consultations (
            id SERIAL PRIMARY KEY,
            farmer_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
            engineer_id INTEGER NULL REFERENCES users(id) ON DELETE SET NULL,
            image_file TEXT NOT NULL,
            ai_result_json TEXT NOT NULL,
            farmer_note TEXT NOT NULL DEFAULT '',
            status TEXT NOT NULL CHECK(status IN ('open', 'claimed', 'closed')),
            verdict_label TEXT NULL,
            verdict_note TEXT NULL,
            rating INTEGER NULL,
            rating_note TEXT DEFAULT '',
            engineer_switches INTEGER NOT NULL DEFAULT 0,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL
        )""",
        """CREATE TABLE IF NOT EXISTS messages (
            id SERIAL PRIMARY KEY,
            consultation_id INTEGER NOT NULL REFERENCES consultations(id) ON DELETE CASCADE,
            sender_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
            text TEXT NOT NULL,
            images_json TEXT NOT NULL DEFAULT '[]',
            created_at TEXT NOT NULL
        )""",
        """CREATE TABLE IF NOT EXISTS soil_analyses (
            id SERIAL PRIMARY KEY,
            user_id INTEGER NULL REFERENCES users(id) ON DELETE SET NULL,
            created_at TEXT NOT NULL,
            inputs_json TEXT NOT NULL,
            result_json TEXT NOT NULL
        )""",
        """CREATE TABLE IF NOT EXISTS login_attempts (
            attempt_key TEXT PRIMARY KEY,
            fail_count INTEGER NOT NULL DEFAULT 0,
            first_fail_at TEXT NOT NULL,
            locked_until TEXT NULL
        )""",
        """CREATE TABLE IF NOT EXISTS claim_requests (
            id SERIAL PRIMARY KEY,
            consultation_id INTEGER NOT NULL REFERENCES consultations(id) ON DELETE CASCADE,
            engineer_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
            message TEXT NOT NULL DEFAULT '',
            status TEXT NOT NULL DEFAULT 'pending' CHECK(status IN ('pending', 'accepted', 'rejected')),
            created_at TEXT NOT NULL,
            UNIQUE(consultation_id, engineer_id)
        )""",
        """CREATE TABLE IF NOT EXISTS notifications (
            id SERIAL PRIMARY KEY,
            user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
            kind TEXT NOT NULL DEFAULT '',
            title TEXT NOT NULL DEFAULT '',
            body TEXT NOT NULL DEFAULT '',
            link TEXT NOT NULL DEFAULT '',
            is_read INTEGER NOT NULL DEFAULT 0,
            created_at TEXT NOT NULL
        )""",
        """CREATE TABLE IF NOT EXISTS tickets (
            id SERIAL PRIMARY KEY,
            user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
            category TEXT NOT NULL DEFAULT 'complaint',
            subject TEXT NOT NULL,
            description TEXT NOT NULL,
            governorate TEXT NOT NULL DEFAULT '',
            status TEXT NOT NULL DEFAULT 'open' CHECK(status IN ('open', 'in_review', 'resolved', 'rejected')),
            admin_reply TEXT NOT NULL DEFAULT '',
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL
        )""",
        """CREATE TABLE IF NOT EXISTS job_posts (
            id SERIAL PRIMARY KEY,
            user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
            title TEXT NOT NULL,
            governorate TEXT NOT NULL DEFAULT '',
            job_type TEXT NOT NULL DEFAULT 'general',
            workers_needed INTEGER NOT NULL DEFAULT 1,
            daily_wage TEXT NOT NULL DEFAULT '',
            contact_phone TEXT NOT NULL DEFAULT '',
            notes TEXT NOT NULL DEFAULT '',
            status TEXT NOT NULL DEFAULT 'open' CHECK(status IN ('open', 'closed')),
            created_at TEXT NOT NULL
        )""",
        """CREATE TABLE IF NOT EXISTS market_listings (
            id SERIAL PRIMARY KEY,
            user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
            crop TEXT NOT NULL,
            quantity_text TEXT NOT NULL DEFAULT '',
            price_text TEXT NOT NULL DEFAULT '',
            governorate TEXT NOT NULL DEFAULT '',
            contact_phone TEXT NOT NULL DEFAULT '',
            notes TEXT NOT NULL DEFAULT '',
            status TEXT NOT NULL DEFAULT 'available' CHECK(status IN ('available', 'sold')),
            created_at TEXT NOT NULL
        )""",
        """CREATE TABLE IF NOT EXISTS supply_items (
            id SERIAL PRIMARY KEY,
            category TEXT NOT NULL DEFAULT 'seed' CHECK(category IN ('seed', 'fertilizer', 'outlet')),
            name TEXT NOT NULL,
            crop_hint TEXT NOT NULL DEFAULT '',
            price_info TEXT NOT NULL DEFAULT '',
            availability TEXT NOT NULL DEFAULT 'available',
            governorate TEXT NOT NULL DEFAULT '',
            outlet_location TEXT NOT NULL DEFAULT '',
            notes TEXT NOT NULL DEFAULT '',
            updated_by INTEGER NULL REFERENCES users(id) ON DELETE SET NULL,
            updated_at TEXT NOT NULL
        )""",
        """CREATE TABLE IF NOT EXISTS contact_messages (
            id SERIAL PRIMARY KEY,
            name TEXT NOT NULL,
            email TEXT NOT NULL,
            subject TEXT NOT NULL DEFAULT '',
            message TEXT NOT NULL,
            created_at TEXT NOT NULL
        )""",
        "CREATE TABLE IF NOT EXISTS schema_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)",
    ]
    for s in stmts:
        conn.execute(s)
    for table, cols in _EXPECTED_COLUMNS.items():
        for col, spec in cols.items():
            conn.execute(f"ALTER TABLE {table} ADD COLUMN IF NOT EXISTS {col} {spec}")
    conn.execute(
        "INSERT INTO schema_meta (key, value) VALUES (?, ?) ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value",
        ("schema_version", str(SCHEMA_VERSION)),
    )


def init_db(db_path=None):
    with get_conn(db_path) as conn:
        if isinstance(conn, _PgConn):
            _init_pg_db(conn)
            return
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
                specialty TEXT NOT NULL DEFAULT '',
                governorate TEXT NOT NULL DEFAULT '',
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
                engineer_switches INTEGER NOT NULL DEFAULT 0,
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
            CREATE TABLE IF NOT EXISTS claim_requests (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                consultation_id INTEGER NOT NULL,
                engineer_id INTEGER NOT NULL,
                message TEXT NOT NULL DEFAULT '',
                status TEXT NOT NULL DEFAULT 'pending' CHECK(status IN ('pending', 'accepted', 'rejected')),
                created_at TEXT NOT NULL,
                UNIQUE(consultation_id, engineer_id),
                FOREIGN KEY(consultation_id) REFERENCES consultations(id) ON DELETE CASCADE,
                FOREIGN KEY(engineer_id) REFERENCES users(id) ON DELETE CASCADE
            );
            CREATE TABLE IF NOT EXISTS notifications (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                user_id INTEGER NOT NULL,
                kind TEXT NOT NULL DEFAULT '',
                title TEXT NOT NULL DEFAULT '',
                body TEXT NOT NULL DEFAULT '',
                link TEXT NOT NULL DEFAULT '',
                is_read INTEGER NOT NULL DEFAULT 0,
                created_at TEXT NOT NULL,
                FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
            );
            CREATE TABLE IF NOT EXISTS tickets (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                user_id INTEGER NOT NULL,
                category TEXT NOT NULL DEFAULT 'complaint',
                subject TEXT NOT NULL,
                description TEXT NOT NULL,
                governorate TEXT NOT NULL DEFAULT '',
                status TEXT NOT NULL DEFAULT 'open' CHECK(status IN ('open', 'in_review', 'resolved', 'rejected')),
                admin_reply TEXT NOT NULL DEFAULT '',
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL,
                FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
            );
            CREATE TABLE IF NOT EXISTS job_posts (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                user_id INTEGER NOT NULL,
                title TEXT NOT NULL,
                governorate TEXT NOT NULL DEFAULT '',
                job_type TEXT NOT NULL DEFAULT 'general',
                workers_needed INTEGER NOT NULL DEFAULT 1,
                daily_wage TEXT NOT NULL DEFAULT '',
                contact_phone TEXT NOT NULL DEFAULT '',
                notes TEXT NOT NULL DEFAULT '',
                status TEXT NOT NULL DEFAULT 'open' CHECK(status IN ('open', 'closed')),
                created_at TEXT NOT NULL,
                FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
            );
            CREATE TABLE IF NOT EXISTS market_listings (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                user_id INTEGER NOT NULL,
                crop TEXT NOT NULL,
                quantity_text TEXT NOT NULL DEFAULT '',
                price_text TEXT NOT NULL DEFAULT '',
                governorate TEXT NOT NULL DEFAULT '',
                contact_phone TEXT NOT NULL DEFAULT '',
                notes TEXT NOT NULL DEFAULT '',
                status TEXT NOT NULL DEFAULT 'available' CHECK(status IN ('available', 'sold')),
                created_at TEXT NOT NULL,
                FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
            );
            CREATE TABLE IF NOT EXISTS supply_items (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                category TEXT NOT NULL DEFAULT 'seed' CHECK(category IN ('seed', 'fertilizer', 'outlet')),
                name TEXT NOT NULL,
                crop_hint TEXT NOT NULL DEFAULT '',
                price_info TEXT NOT NULL DEFAULT '',
                availability TEXT NOT NULL DEFAULT 'available',
                governorate TEXT NOT NULL DEFAULT '',
                outlet_location TEXT NOT NULL DEFAULT '',
                notes TEXT NOT NULL DEFAULT '',
                updated_by INTEGER NULL,
                updated_at TEXT NOT NULL,
                FOREIGN KEY(updated_by) REFERENCES users(id) ON DELETE SET NULL
            );
            CREATE TABLE IF NOT EXISTS contact_messages (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT NOT NULL,
                email TEXT NOT NULL,
                subject TEXT NOT NULL DEFAULT '',
                message TEXT NOT NULL,
                created_at TEXT NOT NULL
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
                specialty TEXT NOT NULL DEFAULT '',
                governorate TEXT NOT NULL DEFAULT '',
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


_USER_CACHE = {}
_USER_CACHE_TTL = 15.0


def _invalidate_user_cache(user_id=None):
    if user_id is None:
        _USER_CACHE.clear()
        return
    uid = int(user_id)
    for k in [k for k in _USER_CACHE if k[1] == uid]:
        _USER_CACHE.pop(k, None)


def get_user_by_id(user_id, db_path=None):
    cache_key = (_pg_dsn(db_path) or str(db_path or config.DB_PATH), int(user_id))
    now_m = time.monotonic()
    hit = _USER_CACHE.get(cache_key)
    if hit and (now_m - hit[0]) < _USER_CACHE_TTL:
        return dict(hit[1]) if hit[1] is not None else None
    with get_conn(db_path) as conn:
        row = conn.execute(
            """
            SELECT id, username, role, engineer_status, full_name, credential_note, phone, bio,
                   specialty, governorate,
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
        _USER_CACHE[cache_key] = (now_m, dict(user))
        return user


def update_user_profile(user_id, full_name, phone, bio=None, specialty=None, governorate=None, db_path=None):
    with get_conn(db_path) as conn:
        fields = ["full_name = ?", "phone = ?"]
        params = [str(full_name or "").strip()[:80], str(phone or "").strip()[:30]]
        if bio is not None:
            fields.append("bio = ?")
            params.append(str(bio or "").strip()[:500])
        if specialty is not None:
            fields.append("specialty = ?")
            params.append(str(specialty or "").strip()[:40])
        if governorate is not None:
            fields.append("governorate = ?")
            params.append(str(governorate or "").strip()[:40])
        params.append(int(user_id))
        conn.execute(f"UPDATE users SET {', '.join(fields)} WHERE id = ?", tuple(params))
    _invalidate_user_cache(user_id)


def set_user_avatar(user_id, avatar_file, uploads_dir=None, db_path=None):
    with get_conn(db_path) as conn:
        old = conn.execute("SELECT avatar_file FROM users WHERE id = ?", (int(user_id),)).fetchone()
        if old and old["avatar_file"]:
            storage.delete_file(old["avatar_file"], uploads_dir=uploads_dir)
        conn.execute("UPDATE users SET avatar_file = ? WHERE id = ?", (str(avatar_file), int(user_id)))
    _invalidate_user_cache(user_id)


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
        ok = cur.rowcount > 0
    if ok:
        _invalidate_user_cache()
    return ok


def set_engineer_decision(admin_id, target_user_id, approve, reason="", uploads_dir=None, db_path=None):
    clean_reason = str(reason or "").strip()[:300]
    new_status = "approved" if approve else "rejected"
    action = "approve_engineer" if approve else "reject_engineer"
    sv_inc = 0 if approve else 1
    now = utc_now_iso()
    with get_conn(db_path) as conn:
        if not approve:
            old = conn.execute("SELECT id_card_file FROM users WHERE id = ?", (int(target_user_id),)).fetchone()
            if old and old["id_card_file"]:
                storage.delete_file(old["id_card_file"], uploads_dir=uploads_dir)
        cur = conn.execute(
            """
            UPDATE users
            SET engineer_status = ?, rejection_reason = ?, id_card_file = CASE WHEN ? = 1 THEN id_card_file ELSE '' END,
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
    _invalidate_user_cache(target_user_id)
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
    _invalidate_user_cache(target_user_id)
    return True


def get_admin_dashboard(db_path=None):
    with get_conn(db_path) as conn:
        users = conn.execute(
            """
            SELECT id, username, role, engineer_status, full_name, credential_note, phone,
                   specialty, governorate,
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
    with get_conn(db_path) as conn:
        u_row = conn.execute("SELECT avatar_file, id_card_file FROM users WHERE id = ?", (int(user_id),)).fetchone()
        if u_row:
            for col in ("avatar_file", "id_card_file"):
                if u_row[col]:
                    storage.delete_file(u_row[col], uploads_dir=uploads_dir)
        for r in conn.execute("SELECT id, image_file FROM consultations WHERE farmer_id = ?", (int(user_id),)).fetchall():
            if r["image_file"]:
                storage.delete_file(r["image_file"], uploads_dir=uploads_dir)
            for mr in conn.execute("SELECT images_json FROM messages WHERE consultation_id = ?", (r["id"],)).fetchall():
                for fname in json.loads(mr["images_json"] or "[]"):
                    storage.delete_file(fname, uploads_dir=uploads_dir)
        for mr in conn.execute("SELECT images_json FROM messages WHERE sender_id = ?", (int(user_id),)).fetchall():
            for fname in json.loads(mr["images_json"] or "[]"):
                storage.delete_file(fname, uploads_dir=uploads_dir)
        conn.execute("DELETE FROM users WHERE id = ?", (int(user_id),))
    _invalidate_user_cache(user_id)


def delete_unassigned_consultation(cid, farmer_id, uploads_dir=None, db_path=None):
    """Allow the owning farmer to delete an open consultation with no assigned engineer,
    cleaning up its leaf image, chat attachments, requests, and messages."""
    with get_conn(db_path) as conn:
        row = conn.execute(
            "SELECT id, farmer_id, engineer_id, status, image_file FROM consultations WHERE id = ?",
            (int(cid),),
        ).fetchone()
        if not row:
            return "NOT_FOUND"
        if int(row["farmer_id"]) != int(farmer_id):
            return "FORBIDDEN"
        if row["status"] != "open" or row["engineer_id"] is not None:
            return "ALREADY_ASSIGNED"
        if row["image_file"]:
            storage.delete_file(row["image_file"], uploads_dir=uploads_dir)
        for mr in conn.execute("SELECT images_json FROM messages WHERE consultation_id = ?", (int(cid),)).fetchall():
            for fname in json.loads(mr["images_json"] or "[]"):
                storage.delete_file(fname, uploads_dir=uploads_dir)
        conn.execute("DELETE FROM messages WHERE consultation_id = ?", (int(cid),))
        conn.execute("DELETE FROM claim_requests WHERE consultation_id = ?", (int(cid),))
        conn.execute("DELETE FROM consultations WHERE id = ?", (int(cid),))
    return None


def list_all_consultations(limit=200, db_path=None):
    with get_conn(db_path) as conn:
        rows = conn.execute(
            """SELECT c.id, c.farmer_id, c.engineer_id, c.status, c.ai_result_json, c.farmer_note,
                      c.created_at, f.username AS farmer_username, e.username AS engineer_username
               FROM consultations c
               LEFT JOIN users f ON f.id = c.farmer_id
               LEFT JOIN users e ON e.id = c.engineer_id
               ORDER BY c.id DESC LIMIT ?""",
            (int(limit),),
        ).fetchall()
    out = []
    for r in rows:
        ai_res = {}
        try:
            ai_res = json.loads(r["ai_result_json"] or "{}")
        except Exception:
            pass
        out.append({
            "id": r["id"],
            "status": r["status"],
            "predicted_label": ai_res.get("predicted_label", "unknown"),
            "farmer_username": r["farmer_username"] or "",
            "engineer_username": r["engineer_username"] or "",
            "farmer_note": r["farmer_note"] or "",
            "created_at": r["created_at"],
        })
    return out


def admin_delete_consultation(cid, uploads_dir=None, db_path=None):
    with get_conn(db_path) as conn:
        row = conn.execute("SELECT id, image_file FROM consultations WHERE id = ?", (int(cid),)).fetchone()
        if not row:
            return "NOT_FOUND"
        if row["image_file"]:
            storage.delete_file(row["image_file"], uploads_dir=uploads_dir)
        for mr in conn.execute("SELECT images_json FROM messages WHERE consultation_id = ?", (int(cid),)).fetchall():
            for fname in json.loads(mr["images_json"] or "[]"):
                storage.delete_file(fname, uploads_dir=uploads_dir)
        conn.execute("DELETE FROM messages WHERE consultation_id = ?", (int(cid),))
        conn.execute("DELETE FROM claim_requests WHERE consultation_id = ?", (int(cid),))
        conn.execute("DELETE FROM consultations WHERE id = ?", (int(cid),))
    return None


def list_contact_messages(limit=200, db_path=None):
    with get_conn(db_path) as conn:
        rows = conn.execute(
            "SELECT id, name, email, subject, message, created_at FROM contact_messages ORDER BY id DESC LIMIT ?",
            (int(limit),),
        ).fetchall()
    return [dict(r) for r in rows]


def delete_contact_message(mid, db_path=None):
    with get_conn(db_path) as conn:
        conn.execute("DELETE FROM contact_messages WHERE id = ?", (int(mid),))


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
                       e.full_name AS engineer_full_name, e.bio AS engineer_bio, e.avatar_file AS engineer_avatar,
                       e.specialty AS engineer_specialty, e.governorate AS engineer_governorate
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
                       e.full_name AS engineer_full_name, e.bio AS engineer_bio, e.avatar_file AS engineer_avatar,
                       e.specialty AS engineer_specialty, e.governorate AS engineer_governorate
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
                   e.full_name AS engineer_full_name, e.bio AS engineer_bio, e.avatar_file AS engineer_avatar,
                   e.specialty AS engineer_specialty, e.governorate AS engineer_governorate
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


def farmer_unassign_engineer(cid, farmer_id, max_switches=MAX_ENGINEER_SWITCHES, db_path=None):
    now = utc_now_iso()
    with get_conn(db_path) as conn:
        case = conn.execute(
            "SELECT id, farmer_id, engineer_id, status, COALESCE(engineer_switches, 0) AS switches FROM consultations WHERE id = ?",
            (int(cid),),
        ).fetchone()
        if not case:
            return None, 0, "NOT_FOUND"
        if int(case["farmer_id"]) != int(farmer_id):
            return None, 0, "FORBIDDEN"
        if case["status"] != "claimed" or case["engineer_id"] is None:
            return None, 0, "CANNOT_UNASSIGN"
        cur_switches = int(case["switches"])
        if cur_switches >= int(max_switches):
            return None, cur_switches, "SWITCH_LIMIT_REACHED"
        prev_eng_id = int(case["engineer_id"])
        cur = conn.execute(
            """
            UPDATE consultations
            SET engineer_id = NULL, status = 'open', engineer_switches = COALESCE(engineer_switches, 0) + 1, updated_at = ?
            WHERE id = ? AND farmer_id = ? AND status = 'claimed' AND engineer_id IS NOT NULL
            """,
            (now, int(cid), int(farmer_id)),
        )
        if cur.rowcount != 1:
            return None, cur_switches, "CANNOT_UNASSIGN"
        # Reset old accepted request so farmer can pick another engineer cleanly.
        conn.execute(
            "UPDATE claim_requests SET status = 'rejected' WHERE consultation_id = ? AND engineer_id = ? AND status = 'accepted'",
            (int(cid), prev_eng_id),
        )
        return prev_eng_id, cur_switches + 1, None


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
        ok = cur.rowcount == 1
    if ok:
        case = get_consultation(cid, db_path=db_path)
        if case and case.get("engineer_id"):
            _invalidate_user_cache(case["engineer_id"])
    return ok


def add_notification(user_id, kind, title, body="", link="", db_path=None):
    if not user_id:
        return None
    now = utc_now_iso()
    with get_conn(db_path) as conn:
        cur = conn.execute(
            "INSERT INTO notifications (user_id, kind, title, body, link, is_read, created_at) VALUES (?, ?, ?, ?, ?, 0, ?)",
            (int(user_id), str(kind or "")[:40], str(title or "")[:120], str(body or "")[:300], str(link or "")[:200], now),
        )
        return cur.lastrowid


def list_notifications(user_id, limit=25, db_path=None):
    with get_conn(db_path) as conn:
        rows = conn.execute(
            "SELECT id, kind, title, body, link, is_read, created_at FROM notifications WHERE user_id = ? ORDER BY id DESC LIMIT ?",
            (int(user_id), int(limit)),
        ).fetchall()
        unread = conn.execute(
            "SELECT COUNT(*) FROM notifications WHERE user_id = ? AND is_read = 0",
            (int(user_id),),
        ).fetchone()[0]
    return {"notifications": [dict(r) for r in rows], "unread_count": int(unread)}


def mark_notifications_read(user_id, notif_id=None, db_path=None):
    with get_conn(db_path) as conn:
        if notif_id is not None:
            conn.execute("UPDATE notifications SET is_read = 1 WHERE id = ? AND user_id = ?", (int(notif_id), int(user_id)))
        else:
            conn.execute("UPDATE notifications SET is_read = 1 WHERE user_id = ? AND is_read = 0", (int(user_id),))


def create_claim_request(cid, engineer_id, message="", db_path=None):
    clean_msg = str(message or "").strip()[:400]
    now = utc_now_iso()
    with get_conn(db_path) as conn:
        case = conn.execute("SELECT id, status, engineer_id FROM consultations WHERE id = ?", (int(cid),)).fetchone()
        if not case:
            return None, "NOT_FOUND"
        if case["status"] != "open" or case["engineer_id"] is not None:
            return None, "ALREADY_CLAIMED"
        existing = conn.execute(
            "SELECT id, status FROM claim_requests WHERE consultation_id = ? AND engineer_id = ?",
            (int(cid), int(engineer_id)),
        ).fetchone()
        if existing:
            if existing["status"] == "pending":
                return None, "ALREADY_REQUESTED"
            conn.execute(
                "UPDATE claim_requests SET message = ?, status = 'pending', created_at = ? WHERE id = ?",
                (clean_msg, now, int(existing["id"])),
            )
            return int(existing["id"]), None
        cur = conn.execute(
            "INSERT INTO claim_requests (consultation_id, engineer_id, message, status, created_at) VALUES (?, ?, ?, 'pending', ?)",
            (int(cid), int(engineer_id), clean_msg, now),
        )
        return cur.lastrowid, None


def list_claim_requests(cid, engineer_only_id=None, db_path=None):
    with get_conn(db_path) as conn:
        if engineer_only_id is not None:
            rows = conn.execute(
                """
                SELECT r.id, r.consultation_id, r.engineer_id, r.message, r.status, r.created_at,
                       u.username AS engineer_username, u.full_name AS engineer_full_name,
                       u.bio AS engineer_bio, u.avatar_file AS engineer_avatar,
                       u.specialty AS engineer_specialty, u.governorate AS engineer_governorate
                FROM claim_requests r JOIN users u ON u.id = r.engineer_id
                WHERE r.consultation_id = ? AND r.engineer_id = ?
                ORDER BY r.id DESC
                """,
                (int(cid), int(engineer_only_id)),
            ).fetchall()
        else:
            rows = conn.execute(
                """
                SELECT r.id, r.consultation_id, r.engineer_id, r.message, r.status, r.created_at,
                       u.username AS engineer_username, u.full_name AS engineer_full_name,
                       u.bio AS engineer_bio, u.avatar_file AS engineer_avatar,
                       u.specialty AS engineer_specialty, u.governorate AS engineer_governorate
                FROM claim_requests r JOIN users u ON u.id = r.engineer_id
                WHERE r.consultation_id = ?
                ORDER BY CASE r.status WHEN 'accepted' THEN 0 WHEN 'pending' THEN 1 ELSE 2 END, r.id ASC
                """,
                (int(cid),),
            ).fetchall()
    out = []
    for r in rows:
        d = dict(r)
        stats = get_engineer_rating_stats(d["engineer_id"], db_path=db_path)
        d["engineer_avg_rating"] = stats["avg_rating"]
        d["engineer_rating_count"] = stats["rating_count"]
        out.append(d)
    return out


def accept_claim_request(cid, req_id, farmer_id, db_path=None):
    now = utc_now_iso()
    with get_conn(db_path) as conn:
        req = conn.execute(
            "SELECT id, consultation_id, engineer_id, status FROM claim_requests WHERE id = ? AND consultation_id = ?",
            (int(req_id), int(cid)),
        ).fetchone()
        if not req:
            return None, [], "NOT_FOUND"
        case = conn.execute(
            "SELECT id, farmer_id, status, engineer_id FROM consultations WHERE id = ?",
            (int(cid),),
        ).fetchone()
        if not case:
            return None, [], "NOT_FOUND"
        if int(case["farmer_id"]) != int(farmer_id):
            return None, [], "FORBIDDEN"
        if case["status"] != "open" or case["engineer_id"] is not None:
            return None, [], "ALREADY_CLAIMED"
        # Atomic claim so only one engineer can be assigned.
        cur = conn.execute(
            "UPDATE consultations SET engineer_id = ?, status = 'claimed', updated_at = ? WHERE id = ? AND engineer_id IS NULL AND status = 'open'",
            (int(req["engineer_id"]), now, int(cid)),
        )
        if cur.rowcount != 1:
            return None, [], "ALREADY_CLAIMED"
        others = [
            int(r["engineer_id"])
            for r in conn.execute(
                "SELECT engineer_id FROM claim_requests WHERE consultation_id = ? AND id != ? AND status = 'pending'",
                (int(cid), int(req_id)),
            ).fetchall()
        ]
        conn.execute("UPDATE claim_requests SET status = 'accepted' WHERE id = ?", (int(req_id),))
        conn.execute(
            "UPDATE claim_requests SET status = 'rejected' WHERE consultation_id = ? AND id != ? AND status = 'pending'",
            (int(cid), int(req_id)),
        )
        return int(req["engineer_id"]), others, None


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


def create_ticket(user_id, category, subject, description, governorate="", db_path=None):
    subj = str(subject or "").strip()[:140]
    desc = str(description or "").strip()[:1500]
    if not subj or not desc:
        raise ValueError("MISSING_FIELDS")
    cat = str(category or "complaint").strip()
    if cat not in ("complaint", "support", "supply_issue", "suggestion"):
        cat = "complaint"
    now = utc_now_iso()
    with get_conn(db_path) as conn:
        cur = conn.execute(
            "INSERT INTO tickets (user_id, category, subject, description, governorate, status, admin_reply, created_at, updated_at) VALUES (?, ?, ?, ?, ?, 'open', '', ?, ?)",
            (int(user_id), cat, subj, desc, str(governorate or "")[:40], now, now),
        )
        return cur.lastrowid


def list_tickets(user_id=None, status="", db_path=None):
    sql = """
        SELECT t.*, u.username, u.full_name, u.role
        FROM tickets t JOIN users u ON u.id = t.user_id
    """
    clauses, params = [], []
    if user_id is not None:
        clauses.append("t.user_id = ?")
        params.append(int(user_id))
    if status in ("open", "in_review", "resolved", "rejected"):
        clauses.append("t.status = ?")
        params.append(status)
    if clauses:
        sql += " WHERE " + " AND ".join(clauses)
    sql += " ORDER BY t.id DESC LIMIT 200"
    with get_conn(db_path) as conn:
        return [dict(r) for r in conn.execute(sql, tuple(params)).fetchall()]


def update_ticket_status(admin_id, ticket_id, status, reply="", db_path=None):
    if status not in ("open", "in_review", "resolved", "rejected"):
        raise ValueError("INVALID_STATUS")
    clean_reply = str(reply or "").strip()[:800]
    now = utc_now_iso()
    with get_conn(db_path) as conn:
        t = conn.execute("SELECT id, user_id FROM tickets WHERE id = ?", (int(ticket_id),)).fetchone()
        if not t:
            return None
        conn.execute(
            "UPDATE tickets SET status = ?, admin_reply = ?, updated_at = ? WHERE id = ?",
            (status, clean_reply, now, int(ticket_id)),
        )
        conn.execute(
            "INSERT INTO audit_logs (admin_id, target_user_id, action, reason, created_at) VALUES (?, ?, ?, ?, ?)",
            (int(admin_id), int(t["user_id"]), f"ticket_{status}", clean_reply[:300], now),
        )
        return int(t["user_id"])


def create_job_post(user_id, title, governorate, job_type, workers_needed, daily_wage, contact_phone, notes="", db_path=None):
    clean_title = str(title or "").strip()[:140]
    clean_phone = str(contact_phone or "").strip()[:40]
    if not clean_title or not clean_phone:
        raise ValueError("MISSING_FIELDS")
    jt = str(job_type or "general").strip()
    if jt not in (
        "engineer", "supervisor", "technician", "sales", "livestock",
        "harvest", "planting", "spraying", "irrigation", "general",
    ):
        jt = "general"
    try:
        workers = max(1, min(500, int(workers_needed or 1)))
    except Exception:
        workers = 1
    with get_conn(db_path) as conn:
        cur = conn.execute(
            """INSERT INTO job_posts (user_id, title, governorate, job_type, workers_needed, daily_wage, contact_phone, notes, status, created_at)
               VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'open', ?)""",
            (int(user_id), clean_title, str(governorate or "")[:40], jt, workers, str(daily_wage or "").strip()[:60], clean_phone, str(notes or "").strip()[:600], utc_now_iso()),
        )
        return cur.lastrowid


def list_job_posts(gov="", job_type="", db_path=None):
    sql = """
        SELECT j.*, u.username, u.full_name
        FROM job_posts j JOIN users u ON u.id = j.user_id
    """
    clauses, params = [], []
    if gov:
        clauses.append("j.governorate = ?")
        params.append(str(gov)[:40])
    if job_type in (
        "engineer", "supervisor", "technician", "sales", "livestock",
        "harvest", "planting", "spraying", "irrigation", "general",
    ):
        clauses.append("j.job_type = ?")
        params.append(job_type)
    if clauses:
        sql += " WHERE " + " AND ".join(clauses)
    sql += " ORDER BY CASE j.status WHEN 'open' THEN 0 ELSE 1 END, j.id DESC LIMIT 200"
    with get_conn(db_path) as conn:
        return [dict(r) for r in conn.execute(sql, tuple(params)).fetchall()]


def set_job_status(job_id, user, status, db_path=None):
    if status not in ("open", "closed"):
        raise ValueError("INVALID_STATUS")
    with get_conn(db_path) as conn:
        row = conn.execute("SELECT user_id FROM job_posts WHERE id = ?", (int(job_id),)).fetchone()
        if not row:
            return "NOT_FOUND"
        if user["role"] != "admin" and int(row["user_id"]) != int(user["id"]):
            return "FORBIDDEN"
        conn.execute("UPDATE job_posts SET status = ? WHERE id = ?", (status, int(job_id)))
        return None


def delete_job_post(job_id, user, db_path=None):
    with get_conn(db_path) as conn:
        row = conn.execute("SELECT user_id FROM job_posts WHERE id = ?", (int(job_id),)).fetchone()
        if not row:
            return "NOT_FOUND"
        if user["role"] != "admin" and int(row["user_id"]) != int(user["id"]):
            return "FORBIDDEN"
        conn.execute("DELETE FROM job_posts WHERE id = ?", (int(job_id),))
        return None


def create_market_listing(user_id, crop, quantity_text, price_text, governorate, contact_phone, notes="", db_path=None):
    clean_crop = str(crop or "").strip()[:50]
    clean_phone = str(contact_phone or "").strip()[:40]
    if not clean_crop or not clean_phone:
        raise ValueError("MISSING_FIELDS")
    with get_conn(db_path) as conn:
        cur = conn.execute(
            """INSERT INTO market_listings (user_id, crop, quantity_text, price_text, governorate, contact_phone, notes, status, created_at)
               VALUES (?, ?, ?, ?, ?, ?, ?, 'available', ?)""",
            (int(user_id), clean_crop, str(quantity_text or "").strip()[:80], str(price_text or "").strip()[:80], str(governorate or "")[:40], clean_phone, str(notes or "").strip()[:600], utc_now_iso()),
        )
        return cur.lastrowid


def list_market_listings(gov="", crop="", db_path=None):
    sql = """
        SELECT m.*, u.username, u.full_name
        FROM market_listings m JOIN users u ON u.id = m.user_id
    """
    clauses, params = [], []
    if gov:
        clauses.append("m.governorate = ?")
        params.append(str(gov)[:40])
    if crop:
        clauses.append("m.crop = ?")
        params.append(str(crop)[:50])
    if clauses:
        sql += " WHERE " + " AND ".join(clauses)
    sql += " ORDER BY CASE m.status WHEN 'available' THEN 0 ELSE 1 END, m.id DESC LIMIT 200"
    with get_conn(db_path) as conn:
        return [dict(r) for r in conn.execute(sql, tuple(params)).fetchall()]


def set_market_status(listing_id, user, status, db_path=None):
    if status not in ("available", "sold"):
        raise ValueError("INVALID_STATUS")
    with get_conn(db_path) as conn:
        row = conn.execute("SELECT user_id FROM market_listings WHERE id = ?", (int(listing_id),)).fetchone()
        if not row:
            return "NOT_FOUND"
        if user["role"] != "admin" and int(row["user_id"]) != int(user["id"]):
            return "FORBIDDEN"
        conn.execute("UPDATE market_listings SET status = ? WHERE id = ?", (status, int(listing_id)))
        return None


def delete_market_listing(listing_id, user, db_path=None):
    with get_conn(db_path) as conn:
        row = conn.execute("SELECT user_id FROM market_listings WHERE id = ?", (int(listing_id),)).fetchone()
        if not row:
            return "NOT_FOUND"
        if user["role"] != "admin" and int(row["user_id"]) != int(user["id"]):
            return "FORBIDDEN"
        conn.execute("DELETE FROM market_listings WHERE id = ?", (int(listing_id),))
        return None


def create_supply_item(admin_id, category, name, crop_hint="", price_info="", availability="available", governorate="", outlet_location="", notes="", db_path=None):
    clean_name = str(name or "").strip()[:140]
    if not clean_name:
        raise ValueError("MISSING_FIELDS")
    cat = str(category or "seed").strip()
    if cat not in ("seed", "fertilizer", "outlet"):
        cat = "seed"
    avail = str(availability or "available").strip()
    if avail not in ("available", "limited", "out_of_stock"):
        avail = "available"
    with get_conn(db_path) as conn:
        cur = conn.execute(
            """INSERT INTO supply_items (category, name, crop_hint, price_info, availability, governorate, outlet_location, notes, updated_by, updated_at)
               VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
            (cat, clean_name, str(crop_hint or "").strip()[:80], str(price_info or "").strip()[:100], avail, str(governorate or "")[:40], str(outlet_location or "").strip()[:160], str(notes or "").strip()[:600], int(admin_id), utc_now_iso()),
        )
        return cur.lastrowid


def list_supply_items(category="", gov="", db_path=None):
    sql = "SELECT * FROM supply_items"
    clauses, params = [], []
    if category in ("seed", "fertilizer", "outlet"):
        clauses.append("category = ?")
        params.append(category)
    if gov:
        clauses.append("governorate = ?")
        params.append(str(gov)[:40])
    if clauses:
        sql += " WHERE " + " AND ".join(clauses)
    sql += " ORDER BY id DESC LIMIT 200"
    with get_conn(db_path) as conn:
        return [dict(r) for r in conn.execute(sql, tuple(params)).fetchall()]


def delete_supply_item(item_id, db_path=None):
    with get_conn(db_path) as conn:
        cur = conn.execute("DELETE FROM supply_items WHERE id = ?", (int(item_id),))
        return cur.rowcount == 1


def seed_reference_supplies(db_path=None):
    """Seed verified Egyptian crop variety names, fertilizer types, and official ministry contacts.
    Never invents official EGP prices or store stock quantities."""
    with get_conn(db_path) as conn:
        now = utc_now_iso()
        done_v2 = conn.execute("SELECT value FROM schema_meta WHERE key = 'supplies_official_v2'").fetchone()
        if done_v2:
            return 0

        existing_names = {r[0] for r in conn.execute("SELECT name FROM supply_items").fetchall()}
        refs = [
            # Official Outlets & Government Institutions (verified public details)
            ("outlet", "وزارة الزراعة واستصلاح الأراضي — مجمع الدقي", "الديوان والقطاعات الخدمية", "هاتف: 0233372253 | 0233374062", "available", "giza", "شارع وزارة الزراعة (متفرع من شارع نادي الصيد)، الدقي، الجيزة", "المقر التاريخي والرئيسي للخدمات المرتبطة بالمواطنين والمزارعين. الموقع الرسمي: https://moa.gov.eg/"),
            ("outlet", "وزارة الزراعة — الديوان العام (العاصمة الإدارية)", "الديوان العام الجديد", "هاتف: 0220541471", "available", "cairo", "الحي الحكومي، العاصمة الإدارية الجديدة، القاهرة", "مقر الديوان العام الجديد لوزارة الزراعة واستصلاح الأراضي. الموقع الرسمي: https://moa.gov.eg/"),
            ("outlet", "مركز البحوث الزراعية (ARC)", "البحوث والإرشاد واستنباط الأصناف", "هاتف: 0235723000 | 0235722069", "available", "giza", "9 شارع جامعة القاهرة، الجيزة", "المرجع العلمي الرسمي للأصناف المعتمدة ومكافحة الآفات والإرشاد الزراعي. الموقع الرسمي: http://www.arc.sci.eg/"),
            ("outlet", "الإدارة المركزية لإنتاج التقاوي", "التقاوي المعتمدة والمنتقاة", "هاتف: 0235725986 | 0235722069", "available", "giza", "شارع جامعة القاهرة، داخل نطاق مركز البحوث الزراعية، الجيزة", "الجهة الرسمية لإنتاج وتوزيع تقاوي المحاصيل الاستراتيجية (قمح، قطن، ذرة، أرز)."),
            ("outlet", "البنك الزراعي المصري (تمويل الفلاح)", "التمويل والخدمات المصرفية الزراعية", "الخط الساخن: 19080", "available", "", "فروع منتشرة في جميع محافظات ومراكز الجمهورية", "تمويل مستلزمات الإنتاج الزراعي وخدمات كارت الفلاح. الموقع الرسمي: https://www.abe.com.eg/"),
            ("outlet", "الجمعية الزراعية المحلية (كارت الفلاح)", "صرف الأسمدة والتقاوي المدعومة", "وفق الحصص والأسعار الرسمية المعلنة", "available", "", "الجمعيات التعاونية الزراعية بكل القرى والمراكز", "الجهة الأساسية لصرف الأسمدة المدعومة بموجب الحيازة الزراعية وكارت الفلاح."),
            # Verified Egyptian certified seed varieties (no invented EGP prices)
            ("seed", "تقاوي قمح — جيزة 171", "القمح (Wheat)", "يُراجع سعر الشيكارة عند الصرف الرسمي", "available", "", "منافذ الإدارة المركزية لإنتاج التقاوي والجمعيات الزراعية", "صنف معتمد من مركز البحوث الزراعية — مقاوم للأصداء وعالي الإنتاجية."),
            ("seed", "تقاوي قمح — سدس 14", "القمح (Wheat)", "يُراجع السعر الرسمي عند الصرف", "available", "", "منافذ الإدارة المركزية لإنتاج التقاوي", "صنف عالي الإنتاجية مناسب للوجه القبلي ومصر الوسطى."),
            ("seed", "تقاوي قمح — مصر 3", "القمح (Wheat)", "يُراجع السعر الرسمي عند الصرف", "available", "", "الجمعيات الزراعية المعتمدة", "صنف خبز مقاوم للصدأ الأصفر وعالي التفريع."),
            ("seed", "تقاوي قمح — سخا 95", "القمح (Wheat)", "يُراجع السعر الرسمي عند الصرف", "available", "", "الجمعيات الزراعية المعتمدة", "متحمل للحرارة والملوحة النسبية في الأراضي الجديدة."),
            ("seed", "تقاوي قطن — جيزة 94", "القطن (Cotton)", "يُراجع السعر الرسمي عند الصرف", "available", "", "الإدارة المركزية لإنتاج التقاوي", "طويل التيلة ومبكر النضج ومنتشر بالوجه البحري."),
            ("seed", "تقاوي ذرة شامية — هجين فردي 10", "الذرة (Maize)", "يُراجع السعر الرسمي عند الصرف", "available", "", "منافذ التقاوي المعتمدة", "هجين أبيض عالي الإنتاجية مقاوم للذبول المتأخر."),
            ("seed", "تقاوي ذرة شامية — هجين ثلاثي 321", "الذرة (Maize)", "يُراجع السعر الرسمي عند الصرف", "available", "", "الجمعيات الزراعية المعتمدة", "هجين أبيض متأقلم مع مختلف الأراضي المصرية."),
            ("seed", "تقاوي أرز — جيزة 179", "الأرز (Rice)", "يُراجع السعر الرسمي عند الصرف", "available", "", "منافذ وزارة الزراعة والجمعيات", "قصير العمر وموفر نسبياً للمياه."),
            # Common fertilizers (no invented EGP prices)
            ("fertilizer", "يوريا 46.5% أزوت", "كل المحاصيل", "حسب التسعيرة الرسمية الحالية بكارت الفلاح", "available", "", "الجمعية الزراعية التابع لها الحيازة", "سماد أزوتي سريع الذوبان — يُصرف طبقاً للحصة المقررة بالحيازة."),
            ("fertilizer", "نترات نشادر 33.5% أزوت", "كل المحاصيل", "حسب التسعيرة الرسمية الحالية بكارت الفلاح", "available", "", "الجمعية الزراعية التابع لها الحيازة", "مناسب للتربة القلوية ومعظم المحاصيل الحقلية والخضر."),
            ("fertilizer", "سوبر فوسفات أحادي 15.5%", "تأسيس التربة", "حسب سعر السوق / المنفذ المعتمد", "available", "", "الجمعيات ومنافذ المستلزمات المعتمدة", "يُضاف عند تجهيز الأرض قبل الزراعة لدعم الجذور."),
            ("fertilizer", "سلفات بوتاسيوم 50%", "التزهير وعقد الثمار", "حسب سعر السوق / المنفذ المعتمد", "available", "", "منافذ المستلزمات الزراعية المعتمدة", "يرفع جودة الثمار وتحمل النبات للإجهاد المائي والحراري."),
        ]
        # Replace old vague outlet row if present
        conn.execute("DELETE FROM supply_items WHERE name = ?", ("منافذ الإدارة المركزية لإنتاج التقاوي",))
        added = 0
        for cat, name, crop_hint, price, avail, gov, loc, notes in refs:
            if name in existing_names:
                continue
            conn.execute(
                """INSERT INTO supply_items (category, name, crop_hint, price_info, availability, governorate, outlet_location, notes, updated_by, updated_at)
                   VALUES (?, ?, ?, ?, ?, ?, ?, ?, NULL, ?)""",
                (cat, name, crop_hint, price, avail, gov, loc, notes, now),
            )
            added += 1
        conn.execute(
            "INSERT INTO schema_meta (key, value) VALUES (?, ?) ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value"
            if isinstance(conn, _PgConn)
            else "INSERT OR REPLACE INTO schema_meta (key, value) VALUES (?, ?)",
            ("supplies_official_v2", "1"),
        )
        return added


def seed_more_supply_locations(db_path=None):
    """Add verified governorate agricultural directorate outlets (addresses & landlines from moa.gov.eg)
    once, without deleting or duplicating existing supply entries."""
    with get_conn(db_path) as conn:
        done = conn.execute("SELECT value FROM schema_meta WHERE key = 'supplies_locations_v3'").fetchone()
        if done:
            return 0
        now = utc_now_iso()
        existing = {r[0] for r in conn.execute("SELECT name FROM supply_items").fetchall()}
        extra_outlets = [
            ("outlet", "مديرية الزراعة بالشرقية (مقر الزقازيق)", "صرف الأسمدة المدعومة · التقاوي المعتمدة · الإرشاد الزراعي", "هاتف: 0552302231 | مواعيد العمل الرسمية: الأحد–الخميس صباحاً", "available", "sharqia", "شارع مجمع المصالح، الزقازيق (بجوار ديوان عام محافظة الشرقية)", "مرجع المزارع لتفعيل كارت الفلاح، متابعة حصص الأسمدة، والاستفسار عن التقاوي المعتمدة في مراكز الشرقية. الموقع الرسمي: https://moa.gov.eg/"),
            ("outlet", "مديرية الزراعة بالدقهلية (المنصورة)", "صرف الأسمدة المدعومة · التقاوي المعتمدة · الإرشاد الزراعي", "هاتف: 0502244346 | 0502752291", "available", "dakahlia", "شارع الجيش، المنصورة (أمام استاد المنصورة الرياضي)", "جهة الإشراف على الجمعيات الزراعية بالمنصورة ومراكز الدقهلية، وحل مشاكل صرف الأسمدة والتقاوي المعتمدة. الموقع الرسمي: https://moa.gov.eg/"),
            ("outlet", "مديرية الزراعة بالبحيرة (دمنهور)", "صرف الأسمدة · التقاوي · متابعة الجمعيات", "هاتف: 0453288126 | 0453349072", "available", "beheira", "الطريق الزراعي السريع (القاهرة–الإسكندرية)، دمنهور", "خدمة مزارعي دمنهور وكوم حمادة وبدر ووادي النطرون لخدمات كارت الفلاح والأسمدة والتقاوي المعتمدة. الموقع الرسمي: https://moa.gov.eg/"),
            ("outlet", "مديرية الزراعة بكفر الشيخ", "تقاوي الأرز والقمح · الأسمدة · الإرشاد", "هاتف: 0473234359", "available", "kafr_el_sheikh", "وسط البلد، شارع الجيش (مبنى الإرشاد الزراعي الجديد)، كفر الشيخ", "نقطة الدعم الرئيسية لمزارعي الأرز والقمح والقطن في محافظة كفر الشيخ لمتابعة الحصص السمادية. الموقع الرسمي: https://moa.gov.eg/"),
            ("outlet", "مديرية الزراعة بالغربية (طنطا)", "الأسمدة المدعومة · التقاوي · الإرشاد الزراعي", "هاتف: 0403305747 | 0403305811", "available", "gharbia", "شارع الجيش، طنطا (بالقرب من مستشفى الجامعة)", "الإشراف على منافذ صرف الأسمدة والتقاوي المعتمدة بجميع مراكز محافظة الغربية. الموقع الرسمي: https://moa.gov.eg/"),
            ("outlet", "مديرية الزراعة بالمنوفية (شبين الكوم)", "الأسمدة · التقاوي · كارت الفلاح", "هاتف: 0482175059 | 0482263371", "available", "menofia", "شبين الكوم، البر الشرقي، شارع محمد فريد (بجوار برج الزراعيين على بحر شبين)", "متابعة شكاوى صرف الأسمدة ومنافذ التقاوي المعتمدة لمزارعي المنوفية. الموقع الرسمي: https://moa.gov.eg/"),
            ("outlet", "مديرية الزراعة بالقليوبية (بنها)", "الأسمدة · التقاوي · خدمة الخضر والموالح", "هاتف: 0133261186", "available", "qalyubia", "بنها، شارع الرياح التوفيقي (منشية الزهور)", "دعم مزارعي طوخ وبنها وقليوب في إجراءات الحيازة والأسمدة المدعومة والتقاوي. الموقع الرسمي: https://moa.gov.eg/"),
            ("outlet", "مديرية الزراعة بالإسماعيلية", "الأسمدة · التقاوي · البساتين والموالح", "هاتف: 0644336208 | 0643324869", "available", "ismailia", "حي ثالث، شارع جمال عبد الناصر (شبين الكوم سابقاً)، خلف نادي الإسماعيلية الرياضي", "خدمة مزارعي الإسماعيلية والقنطرة في التقاوي المعتمدة ومتابعة صرف الأسمدة. الموقع الرسمي: https://moa.gov.eg/"),
            ("outlet", "مديرية الزراعة بالفيوم", "الأسمدة · التقاوي · الإرشاد الزراعي", "هاتف: 0842169102 | 0846337322", "available", "fayoum", "شارع سعد زغلول، منطقة دلة، الفيوم (أمام ديوان عام المحافظة)", "متابعة منافذ الجمعيات الزراعية بالفيوم وسنورس ويوسف الصديق لصرف الأسمدة والتقاوي. الموقع الرسمي: https://moa.gov.eg/"),
            ("outlet", "مديرية الزراعة ببني سويف", "الأسمدة · التقاوي · المحاصيل الشتوية والصيفية", "هاتف: 0822142366", "available", "beni_suef", "ميدان العبور، شارع بورسعيد، بني سويف", "الجهة الرسمية لمتابعة صرف الأسمدة والتقاوي المعتمدة لمزارعي بني سويف وناصر. الموقع الرسمي: https://moa.gov.eg/"),
            ("outlet", "مديرية الزراعة بالمنيا", "الأسمدة · التقاوي · الإرشاد الزراعي", "هاتف: 0862363718 | 0862330997", "available", "minya", "طريق مصر–أسوان الزراعي، وسط البلد، المنيا (بجوار قسم شرطة المنيا)", "خدمة مزارعي المنيا وبني مزار وسمالوط وملوي في متابعة الأسمدة والتقاوي المعتمدة. الموقع الرسمي: https://moa.gov.eg/"),
            ("outlet", "مديرية الزراعة بأسيوط", "الأسمدة · التقاوي · المحاصيل الاستراتيجية", "هاتف: 0882323699 | 0882053746", "available", "assiut", "شارع الجلاء، أسيوط (أمام الترعة الإبراهيمية)", "متابعة شكاوى الأسمدة المدعومة ومنافذ التقاوي المعتمدة في محافظة أسيوط. الموقع الرسمي: https://moa.gov.eg/"),
            ("outlet", "مديرية الزراعة بسوهاج", "الأسمدة · التقاوي · الإرشاد الزراعي", "هاتف: 0932323103 | 0932327944", "available", "sohag", "شارع التحرير، متفرع من شارع 15 (منطقة الإستاد/أخميم)، سوهاج", "خدمة مزارعي محافظة سوهاج في تفعيل كارت الفلاح وصرف الأسمدة والتقاوي. الموقع الرسمي: https://moa.gov.eg/"),
            ("outlet", "مديرية الزراعة بأسوان", "الأسمدة · التقاوي · الإرشاد والمحاصيل الحارة", "هاتف: 0972428061", "available", "aswan", "شارع أبطال التحرير، منطقة أطلس (أمام نادي أسوان الرياضي)، أسوان", "متابعة الجمعيات ومنافذ الصرف الرسمية لمزارعي محافظة أسوان. الموقع الرسمي: https://moa.gov.eg/"),
        ]
        added = 0
        for cat, name, crop_hint, price, avail, gov, loc, notes in extra_outlets:
            if name in existing:
                continue
            conn.execute(
                """INSERT INTO supply_items (category, name, crop_hint, price_info, availability, governorate, outlet_location, notes, updated_by, updated_at)
                   VALUES (?, ?, ?, ?, ?, ?, ?, ?, NULL, ?)""",
                (cat, name, crop_hint, price, avail, gov, loc, notes, now),
            )
            added += 1
        conn.execute(
            "INSERT INTO schema_meta (key, value) VALUES (?, ?) ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value"
            if isinstance(conn, _PgConn)
            else "INSERT OR REPLACE INTO schema_meta (key, value) VALUES (?, ?)",
            ("supplies_locations_v3", "1"),
        )
        return added


def seed_demo_listings(db_path=None):
    """Seed realistic job posts and crop market listings once (flagged in schema_meta)
    using the owner's contact phone and real 2026 Egyptian wholesale price ranges."""
    import secrets
    with get_conn(db_path) as conn:
        done = conn.execute("SELECT value FROM schema_meta WHERE key = 'demo_market_jobs_v2'").fetchone()
        if done:
            return 0
        # Remove earlier v1 placeholder rows (01000000000) without touching any user-created posts.
        conn.execute("DELETE FROM job_posts WHERE contact_phone = ?", ("01000000000",))
        conn.execute("DELETE FROM market_listings WHERE contact_phone = ?", ("01000000000",))

        row = conn.execute("SELECT id FROM users WHERE role = 'admin' ORDER BY id ASC LIMIT 1").fetchone()
        if not row:
            row = conn.execute("SELECT id FROM users ORDER BY id ASC LIMIT 1").fetchone()
        if row:
            owner_id = row["id"] if isinstance(row, dict) or hasattr(row, "keys") else row[0]
        else:
            pw_hash = PH.hash(secrets.token_urlsafe(32))
            cur = conn.execute(
                """INSERT INTO users (username, password_hash, role, engineer_status, full_name, is_active, created_at)
                   VALUES (?, ?, 'farmer', 'none', ?, 0, ?)""",
                ("thimar_samples", pw_hash, "منصة ثمار", utc_now_iso()),
            )
            owner_id = cur.lastrowid

        now = utc_now_iso()
        jobs = [
            ("مطلوب عمال جمع طماطم — مركز بلبيس", "sharqia", "harvest", 8, "280 ج/يوم", "01096150298", "الدوام من 6 صباحاً حتى 1 ظهراً. الأرض على طريق الإسماعيلية الصحراوي، الإفطار والماء متاحان، الحساب يومي نقداً."),
            ("عمال رش ومكافحة وقائية لمزرعة موالح", "ismailia", "spraying", 4, "350 ج/يوم", "01096150298", "مطلوب خبرة في تشغيل موتور الرش الظهري والتعامل الآمن مع المبيدات، أدوات الوقاية متوفرة بالمزرعة، لمدة 3 أيام متتالية."),
            ("مطلوب فريق شتل بطاطس (أراضي طينية)", "dakahlia", "planting", 10, "260 ج/يوم", "01096150298", "الموقع: مركز المنصورة. مساحة 12 فدان جاهزة للزراعة، متاح وسيلة نقل من موقف المركز صباحاً، الحساب في نهاية اليوم."),
            ("عمال ري وتنظيف مساقي (دوام صباحي)", "beheira", "irrigation", 3, "290 ج/يوم", "01096150298", "مزرعة 8 أفدنة بري بالتنقيط في مركز بدر. مطلوب متابعة المحابس وتطهير الخطوط الرئيسية، عمل مستمر أو بنظام اليومية."),
            ("فرز وتعبئة فراولة للتصدير", "qalyubia", "harvest", 12, "270 ج/يوم", "01096150298", "العمل داخل محطة تعبئة مظللة بمركز طوخ. مطلوب دقة في الفرز وتعبئة البانيت، شفت صباحي من 7 إلى 3 عصراً."),
            ("مطلوب عمال حصاد قمح وجمع تبن", "kafr_el_sheikh", "harvest", 6, "300 ج/يوم", "01096150298", "مساحة 10 أفدنة بمركز دسوق. التجميع والتحميل مع توفر وجبة الغداء، مدة العمل 5 أيام متواصلة."),
            ("تقليم وتربية أشجار عنب (خبرة مطلوبة)", "minya", "general", 5, "320 ج/يوم", "01096150298", "مزرعة عنب فليم وبناتى بمركز سمالوط. العمل تحت إشراف المهندس الزراعي، يُفضل من لديه أدواته الخاصة."),
            ("عمال زراعة وخدمة خضار داخل صوبات محمية", "fayoum", "planting", 4, "260 ج/يوم", "01096150298", "5 صوبات خيار وفلفل بمركز سنورس. شتل وتقليم وجمع أسبوعي، إجازة يوم الجمعة، متاح استمرار شهري للملتزمين."),
        ]
        for title, gov, jt, workers, wage, phone, notes in jobs:
            conn.execute(
                """INSERT INTO job_posts (user_id, title, governorate, job_type, workers_needed, daily_wage, contact_phone, notes, status, created_at)
                   VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'open', ?)""",
                (int(owner_id), title, gov, jt, workers, wage, phone, notes, now),
            )

        market = [
            ("tomato", "4 طن (أقفاص 20 كجم)", "15 ج/كيلو — 15,000 ج/طن", "giza", "01096150298", "طماطم فرز أول صلبة ومناسبة للشحن، قطفة الصباح من مزرعة البدرشين. المعاينة والتحميل مباشرة من المزرعة."),
            ("potato", "6 طن (شكائر 50 كجم)", "12 ج/كيلو — 12,000 ج/طن", "dakahlia", "01096150298", "بطاطس أسبونتا تخزين وقلي، حجم متوسط إلى كبير، نظيفة ومفرزة خالية من التالف. مركز أجا، السعر قابل للتفاوض للكمية كاملة."),
            ("wheat", "20 أردب (وزن 150 كجم/أردب)", "2,850 ج/أردب (درجة 23.5)", "sharqia", "01096150298", "قمح بلدي صنف جيزة 171 درجة نقاوة عالية 23.5 قيراط، مطابق لمواصفات التوريد الرسمية لموسم 2026، جاهز للتحميل بمركز الزقازيق."),
            ("citrus", "5 طن (صناديق بلاستيك)", "11 ج/كيلو — 11,000 ج/طن", "ismailia", "01096150298", "برتقال بلدي وأبو سرة طازج عصير ومائدة، مقاسات موحدة. التحميل متاح من المزرعة مباشرة بالقنطرة غرب."),
            ("onion", "3.5 طن (شكائر شبك)", "18 ج/كيلو — 18,000 ج/طن", "beni_suef", "01096150298", "بصل أحمر جاف جيد التهوية ومفرز، مناسب للتخزين أو البيع الفوري في أسواق الجملة. مركز ناصر."),
            ("corn", "15 أردب (140 كجم/أردب)", "1,950 ج/أردب", "minya", "01096150298", "ذرة شامية بيضاء هجين فردي 10 جافة ونظيفة من الشوائب، نسبة رطوبة منخفضة مناسبة للعلف والتخزين. مركز بني مزار."),
            ("strawberry", "800 كجم (بانيت/كراتين)", "26 ج/كيلو جملة", "beheira", "01096150298", "فراولة فرتونا قطفة أولى طازجة يومياً، لون وحجم ممتازين. متاح التسليم في محطة الفرز بكوم حمادة."),
            ("mango", "2 طن (كراتين 10 كجم)", "55 ج/كيلو (ثلاجة/أصناف متأخرة)", "aswan", "01096150298", "مانجو كيت ونعومي حفظ تبريد سليم وممتاز، كمية محدودة متاحة للشحن المبرد للتجار والمحلات."),
        ]
        for crop, qty, price, gov, phone, notes in market:
            conn.execute(
                """INSERT INTO market_listings (user_id, crop, quantity_text, price_text, governorate, contact_phone, notes, status, created_at)
                   VALUES (?, ?, ?, ?, ?, ?, ?, 'available', ?)""",
                (int(owner_id), crop, qty, price, gov, phone, notes, now),
            )

        conn.execute(
            "INSERT INTO schema_meta (key, value) VALUES (?, ?) ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value"
            if isinstance(conn, _PgConn)
            else "INSERT OR REPLACE INTO schema_meta (key, value) VALUES (?, ?)",
            ("demo_market_jobs_v2", "1"),
        )
        return len(jobs) + len(market)


def seed_domain_jobs(db_path=None):
    """Add realistic non-labor agricultural domain jobs (engineers, supervisors, technicians,
    sales, livestock) once, without modifying existing job posts or market listings."""
    import secrets
    with get_conn(db_path) as conn:
        # Idempotent rebrand of legacy sample account (preserves all real users and data)
        try:
            conn.execute(
                "UPDATE users SET username = 'thimar_samples', full_name = 'منصة ثمار' WHERE username = 'raheeq_samples'"
            )
            conn.execute(
                "UPDATE users SET full_name = 'منصة ثمار' WHERE full_name = 'منصة رحيق'"
            )
        except Exception:
            pass
        done = conn.execute("SELECT value FROM schema_meta WHERE key = 'demo_domain_jobs_v3'").fetchone()
        if done:
            return 0
        row = conn.execute("SELECT id FROM users WHERE role = 'admin' ORDER BY id ASC LIMIT 1").fetchone()
        if not row:
            row = conn.execute("SELECT id FROM users ORDER BY id ASC LIMIT 1").fetchone()
        if row:
            owner_id = row["id"] if isinstance(row, dict) or hasattr(row, "keys") else row[0]
        else:
            pw_hash = PH.hash(secrets.token_urlsafe(32))
            cur = conn.execute(
                """INSERT INTO users (username, password_hash, role, engineer_status, full_name, is_active, created_at)
                   VALUES (?, ?, 'farmer', 'none', ?, 0, ?)""",
                ("thimar_samples", pw_hash, "منصة ثمار", utc_now_iso()),
            )
            owner_id = cur.lastrowid

        now = utc_now_iso()
        extra_jobs = [
            ("مهندس زراعي (بساتين وموالح) — خبرة سنتين", "ismailia", "engineer", 1, "11,000 – 14,000 ج/شهر", "01096150298", "إشراف كامل على برامج التسميد والري والتقليم لمزرعة 120 فدان بالقنطرة شرق. متاح سكن مهندسين وبدل انتقال."),
            ("مشرف مزرعة خضار وصوبات محمية", "beheira", "supervisor", 1, "9,500 – 12,000 ج/شهر", "01096150298", "إدارة فريق العمل اليومي، متابعة جدول الرش والري، ورفع تقارير الإنتاج الأسبوعية لمزرعة بوادي النطرون."),
            ("فني شبكات ري بالتنقيط وصوبات", "fayoum", "technician", 2, "6,500 – 8,500 ج/شهر", "01096150298", "خبرة في صيانة المحابس والفلاتر ومواتير التسميد (الفنشوري). دوام كامل بمركز يوسف الصديق."),
            ("مهندس مبيعات ودعم فني (أسمدة ومبيدات)", "dakahlia", "sales", 2, "10,000 ج/شهر + عمولة", "01096150298", "تغطية مزارع ومحلات مستلزمات الدقهلية والشرقية، يُشترط بكالوريوس زراعة ورخصة قيادة سارية."),
            ("مهندس إنتاج داجني وحيواني — دوام كامل", "sharqia", "livestock", 1, "12,000 – 15,000 ج/شهر", "01096150298", "إشراف على عنابر التسمين، برامج التغذية والتحصين، وضبط الحرارة والتهوية. الموقع: الصالحية الجديدة."),
            ("مهندس جودة وفرز حاصلات للتصدير", "qalyubia", "engineer", 1, "11,500 – 14,500 ج/شهر", "01096150298", "فحص مطابقة المعايير (GlobalG.A.P) ومتابعة شهادات متبقيات المبيدات داخل محطة تعبئة بطوخ."),
        ]
        for title, gov, jt, workers, wage, phone, notes in extra_jobs:
            conn.execute(
                """INSERT INTO job_posts (user_id, title, governorate, job_type, workers_needed, daily_wage, contact_phone, notes, status, created_at)
                   VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'open', ?)""",
                (int(owner_id), title, gov, jt, workers, wage, phone, notes, now),
            )
        conn.execute(
            "INSERT INTO schema_meta (key, value) VALUES (?, ?) ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value"
            if isinstance(conn, _PgConn)
            else "INSERT OR REPLACE INTO schema_meta (key, value) VALUES (?, ?)",
            ("demo_domain_jobs_v3", "1"),
        )
        return len(extra_jobs)


def create_contact_message(name, email, subject, message, db_path=None):
    clean_name = str(name or "").strip()[:100]
    clean_email = str(email or "").strip()[:160]
    clean_subj = str(subject or "").strip()[:160]
    clean_msg = str(message or "").strip()[:3000]
    if not clean_name:
        raise ValueError("NAME_REQUIRED")
    if not clean_email or "@" not in clean_email or "." not in clean_email:
        raise ValueError("EMAIL_INVALID")
    if len(clean_msg) < 5:
        raise ValueError("MESSAGE_TOO_SHORT")
    with get_conn(db_path) as conn:
        cur = conn.execute(
            """INSERT INTO contact_messages (name, email, subject, message, created_at)
               VALUES (?, ?, ?, ?, ?)""",
            (clean_name, clean_email, clean_subj, clean_msg, utc_now_iso()),
        )
        return cur.lastrowid


if __name__ == "__main__":
    init_db()
    if len(sys.argv) == 3 and sys.argv[1] == "make-admin":
        ok = make_admin(sys.argv[2])
        print(f"Promoted {sys.argv[2]} to admin." if ok else f"User not found: {sys.argv[2]}")
        sys.exit(0 if ok else 1)
    print(f"Database initialized at {config.DB_PATH}")
