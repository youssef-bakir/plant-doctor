# What it does: Central settings for paths, backbones, Egyptian crops, and thresholds.
# Input: Project directory layout and optional PLANT_DOCTOR_SECRET env var.
# Output: Shared configuration constants imported by app/ and notebooks/.
# How to run: python config.py

import os
import secrets
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
DATA_DIR = BASE_DIR / "data"
MODELS_DIR = BASE_DIR / "models"
UPLOADS_DIR = BASE_DIR / "uploads"
WEB_DIR = BASE_DIR / "web"
DOCS_DIR = BASE_DIR / "docs"

DB_PATH = DATA_DIR / "plant_doctor.db"
THUMBNAILS_DIR = MODELS_DIR / "thumbnails"
KNOWLEDGE_PATH = BASE_DIR / "app" / "knowledge.json"
MODEL_VERSION = "v0.5-cp5"

# Keep backbone identifiers identical between Notebook 1 and app/ai.py.
BACKBONES = {
    "dinov2_l_448": {
        "timm_name": "vit_large_patch14_dinov2.lvd142m",
        "img_size": 448,
        "dim": 1024,
    },
   "dinov2_l_224": {
        "timm_name": "vit_large_patch14_dinov2.lvd142m",
        "img_size": 224,
        "dim": 1024,
    },
    "clip_l_224": {
        "timm_name": "vit_large_patch14_clip_224.openai",
        "img_size": 224,
        "dim": 1024,
    },
    "dinov2_b_224": {
        "timm_name": "vit_base_patch14_dinov2.lvd142m",
        "img_size": 224,
        "dim": 768,
    },
}

# Final active backbones deployed by default (~9.0s/photo <= 15s on CPU).
ACTIVE_BACKBONES = ["dinov2_l_448", "dinov2_l_224", "clip_l_224"]
FAST_BACKBONES = ["dinov2_l_224", "clip_l_224"]
# Optional fast switch (~2.6s/photo) when speed is preferred over full 3-backbone accuracy.
USE_FAST_CPU_BACKBONES = False
MAX_INFERENCE_SECONDS = 15.0

# Dataset caps and split rules (Section 5).
LAB_CAP_PER_CLASS = 300
MIN_TRAIN_IMAGES_PER_CLASS = 100
OTHER_PLANT_CAP_PER_CLASS = 12
THUMBNAIL_SIZE = 128
MAX_THUMBNAILS_PER_CLASS = 80
DHASH_THRESHOLD = 4

# Fifteen priority crops grown in Egypt (Section 5.7).
EGYPTIAN_CROPS = [
    "tomato",
    "potato",
    "cucumber",
    "pepper",
    "eggplant",
    "onion",
    "squash",
    "maize",
    "wheat",
    "rice",
    "cotton",
    "grape",
    "citrus",
    "strawberry",
    "mango",
]

# Diagnosis and safety thresholds (Sections 6.5, 7, 8.2).
HEALTHY_CONFIDENCE_THRESHOLD = 0.85
CONFORMAL_ALPHA = 0.10
PESTICIDE_MIN_CONFIDENCE = 0.90
MAX_UPLOAD_BYTES = 8 * 1024 * 1024
CLIENT_MAX_IMAGE_PX = 1024
MIN_IMAGE_SIDE = 64
BLUR_LAPLACIAN_THRESHOLD = 25.0

# Auth, session, and polling settings (Section 7).
LOGIN_MAX_FAILURES = 5
LOGIN_LOCK_MINUTES = 15
SESSION_MAX_AGE_SECONDS = 7 * 24 * 3600
CHAT_POLL_SECONDS = 5


def ensure_runtime_dirs():
    # Create git-ignored runtime folders if starting from a clean clone.
    for folder in (DATA_DIR, MODELS_DIR, UPLOADS_DIR, THUMBNAILS_DIR):
        folder.mkdir(parents=True, exist_ok=True)


def get_secret_key():
    # Keep secrets out of git while persisting a local key across restarts.
    env_key = os.environ.get("PLANT_DOCTOR_SECRET")
    if env_key:
        return env_key
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    key_file = DATA_DIR / ".secret_key"
    if key_file.exists():
        return key_file.read_text(encoding="utf-8").strip()
    new_key = secrets.token_hex(32)
    key_file.write_text(new_key, encoding="utf-8")
    return new_key


if __name__ == "__main__":
    ensure_runtime_dirs()
    print(f"BASE_DIR: {BASE_DIR}")
    print(f"BACKBONES: {list(BACKBONES.keys())}")
    print(f"EGYPTIAN_CROPS ({len(EGYPTIAN_CROPS)}): {EGYPTIAN_CROPS}")
