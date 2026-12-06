# What it does: Resets the local demo database and uploads with 1 admin, 1 approved engineer, and 1 farmer.
# Input: None (uses config.DB_PATH and config.UPLOADS_DIR).
# Output: Fresh SQLite DB with demo_admin, demo_eng (approved), and demo_farmer (password: demo1234).
# How to run: .\.venv\Scripts\python.exe scripts/reset_demo.py

import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

import config
from app import db


def reset_demo():
    if config.DB_PATH.exists():
        config.DB_PATH.unlink()
    if config.UPLOADS_DIR.exists():
        shutil.rmtree(config.UPLOADS_DIR)
    config.ensure_runtime_dirs()
    db.init_db()

    adm_id = db.create_user("demo_admin", "demo1234", full_name="Demo Admin", role="farmer")
    db.make_admin("demo_admin")

    eng_id = db.create_user(
        "demo_eng", "demo1234", full_name="Eng. Sara Ahmed",
        role="engineer", credential_note="Agricultural Syndicate #4412, Giza", phone="0100000001",
    )
    db.set_engineer_decision(adm_id, eng_id, True, "Demo approved")

    db.create_user("demo_farmer", "demo1234", full_name="Ali Hassan", role="farmer", phone="0100000002")
    print("Demo reset complete: demo_admin / demo_eng / demo_farmer (password: demo1234)")


if __name__ == "__main__":
    reset_demo()
