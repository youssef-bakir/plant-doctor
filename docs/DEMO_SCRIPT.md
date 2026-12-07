# 5-Minute Live Demo Script (with Fallbacks)

## Pre-Demo Setup (Before Entering Room)
1. Start the server in PowerShell:
   ```powershell
   .\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8001
   ```
2. Wait until startup prints `[AI] Loaded backbones=['dinov2_l_448', 'dinov2_l_224', 'clip_l_224'] | classes=90`.
3. Open **Browser 1** (`http://127.0.0.1:8000/`) and **Browser 2 (Incognito)** (`http://127.0.0.1:8000/login.html`).
4. Keep 3 test images ready: (a) clear diseased leaf, (b) non-plant photo (car/cat), (c) blurry/uniform photo.

## Minute-by-Minute Walkthrough
- **0:00 – 1:30 | Landing & Leaf Diagnosis (`/` -> `/diagnose.html`):**
  - Show the **Browse Plants** type/season filters on `/`, toggle AR/EN and Light/Dark mode.
  - Open `/diagnose.html` (append `?dev=1` to show the hidden committee technical panel), upload **blurry photo** -> instant `blurry` card; upload **non-plant photo** -> `unknown` card.
  - Upload **clear diseased leaf** -> animated scan beam, confidence ring, localized top-3 chips, reference thumbnails, `Symptoms/Care/Treatment` tabs (with compact Egypt registration warning), and `Print Report`.
- **1:30 – 3:30 | 2-Browser Farmer + Admin + Engineer Flow:**
  - In Browser 1 (`/register.html`), register farmer `demo_farmer` (or use `scripts/reset_demo.py`), open `/diagnose.html`, check consent, and submit consultation (also show `/profile.html` avatar/name edit).
  - In Browser 2 (`/register.html`), register engineer `demo_eng` with credentials + ID card photo -> show `pending` lock (`403` on `/expert.html`).
  - Run `.\.venv\Scripts\python.exe app/db.py make-admin <admin_user>` (or sign in as `demo_admin`), open `/admin.html`, inspect the ID card thumbnail, and approve `demo_eng` (show `audit_logs`).
  - Refresh Browser 2 on `/expert.html` -> claim case, send a chat message with up to 3 photos (appears in Browser 1 via 5s polling), submit final verdict, and click **Export Labeled Cases CSV**.
- **3:30 – 4:30 | Soil Advisor (`/soil.html`):**
  - Submit NPK/temperature/humidity/pH/water supply -> show **Top-3 crops**, per-feature `inside/outside` ranges, and honest missing-crop / clean-dataset caveat.
- **4:30 – 5:00 | Cheat Sheet Summary:**
  - Highlight **82.61%** `test_wild_closed` Top-1, **71.00%** unseen `PlantDoc`, **92.63%** conformal coverage, and **80.79% ± 0.07%** on PlantWild 89-class 5-seed benchmark.

## Fallbacks (If Something Fails During Demo)
- **If CPU inference feels slow (>15s on battery):** Set `USE_FAST_CPU_BACKBONES = True` in `config.py` and restart server (`2.55s/photo`).
- **If live upload/browser stalls:** Run `.\.venv\Scripts\python.exe -m pytest -v` to show all 18 automated end-to-end tests passing live in terminal.
- **If DB state gets messy:** Run `.\.venv\Scripts\python.exe scripts/reset_demo.py` to reset DB & uploads to clean demo accounts (`demo_admin`, `demo_eng`, `demo_farmer` / `demo1234`).
