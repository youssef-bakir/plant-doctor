# Plant Doctor (طبيب النبات)

Bilingual (Arabic RTL / English LTR) plant leaf disease diagnosis, conformal prediction guarantees, soil crop advisor, and farmer-engineer consultation web app built for an academic graduation project.

## How to Run (Clean Clone)

1. Install Python 3.11 and create a virtual environment:
   ```powershell
   py -3.11 -m venv .venv
   .\.venv\Scripts\Activate.ps1
   pip install -r requirements.txt
   ```
2. Place trained artifacts from Kaggle notebooks into `models/` (not tracked in git).
3. Start the web app (always use the venv Python):
   ```powershell
   .\scripts\run_dev.ps1
   ```
   The script stops a stale listener on port 8000 first. Choose another port when needed, for example `.\scripts\run_dev.ps1 -Port 18767`.
   Two-browser demo:
   - Register a farmer on `/register.html` (or an engineer with full name, credential note, and ID card photo, starting as `pending`), then sign in on `/login.html` or edit your account on `/profile.html`.
   - Register an admin user once from `/register.html`, then promote them from the CLI:
     ```powershell
     .\.venv\Scripts\python.exe app/db.py make-admin <username>
     ```
   - Sign in as admin on `/admin.html` to approve pending engineers, manage accounts, and inspect audit logs.
4. Run tests:
   ```powershell
   .\.venv\Scripts\python.exe -m pytest -v
   ```

## Project Files

- `PROJECT_SPEC.md` — Single source of truth specifying product, data, AI, security, and schedule.
- `PROGRESS.md` — Live checkpoint tracker so any session can resume cleanly.
- `config.py` — Central paths, backbone names, crop list, thresholds, and local secret management.
- `requirements.txt` — Pinned Python 3.11 packages for app, notebooks, and tests.
- `notebooks/1_data_and_features.ipynb` — Kaggle notebook that cleans, deduplicates (dHash), splits, and extracts frozen foundation features once.
- `notebooks/1b_add_cotton_wheat.ipynb` — Kaggle add-on notebook that adds Cotton & Wheat (CC0) with cross-check dHash against existing `meta.csv`.
- `notebooks/2_train_and_evaluate.ipynb` — Trains classification heads, conformal calibrator, kNN reference index, and PlantWild benchmark (Day 2).
- `notebooks/3_soil_model.ipynb` — Trains soil crop recommendation model (Day 5).
- `app/main.py` — FastAPI server routes (Days 3-5).
- `app/ai.py` — Local feature extraction, prediction, conformal sets, and nearest-photo search matching Notebook 1 (Day 3).
- `app/db.py` — Plain `sqlite3` tables and parameterized queries for users, scans, consultations, messages, and soil analyses (Day 4).
- `app/knowledge.json` — Verified bilingual disease info and active-ingredient guidance with sources (Day 5).
- `scripts/reset_demo.py` — Resets database and uploads to clean demo accounts (`demo_admin`, `demo_eng`, `demo_farmer` / `demo1234`).
- `web/` — Plain HTML/CSS/JS frontend (`index.html`, `diagnose.html`, `register.html`, `login.html`, `profile.html`, `cases.html`, `expert.html`, `admin.html`, `soil.html`, `about.html`, `404.html`, `css/`, `js/`, `fonts/`, `crops_meta.json`, `ar.json`, `en.json`) (Days 3-6).
- `tests/test_app.py` — Automated pytest suite including feature parity and security checks (Days 3-6).
- `docs/` — Architecture guide ([HOW_IT_WORKS.md](docs/HOW_IT_WORKS.md)), viva questions & cheat sheet ([VIVA_QA.md](docs/VIVA_QA.md)), academic report ([REPORT.md](docs/REPORT.md)), design decisions ([DECISIONS.md](docs/DECISIONS.md)), and 5-minute demo script ([DEMO_SCRIPT.md](docs/DEMO_SCRIPT.md)).

## Data Sources & Licenses (Academic / Non-Commercial Use)

- **PlantVillage** (`abdallahalidev/plantvillage-dataset` on Kaggle, original `color/` subset only) — **CC BY-NC-SA 4.0**.
- **PlantWild v1** (`uqtwei2/PlantWild` on Hugging Face, `plantwild.zip`) — **CC BY-NC-ND 4.0** (non-commercial, academic use; no derivative redistribution of the dataset).
- **PlantDoc** (`abdulhasibuddin/plant-doc-dataset` on Kaggle / `pratikkayal/PlantDoc-Dataset` on GitHub) — **CC BY 4.0** (used strictly as an external test set).
- **Natural Images** (`prasunroy/natural-images` on Kaggle, 6 non-plant classes only) — **CC BY-NC-SA 4.0**.
- **Cotton Disease Dataset** (`janmejaybhoi/cotton-disease-dataset` on Kaggle, single-source) — **CC0-1.0**.
- **Wheat Plant Diseases** (`kushagra3204/wheat-plant-diseases` on Kaggle, classes `>= 150` images, single-source) — **CC0-1.0**.
- *(Optional skipped for scope)* **PlantSeg** (`weitianqi/plantseg`) — **CC BY-NC-ND 4.0**.

> Note: In real-world deployment, agricultural engineer accounts undergo formal syndicate/credential verification; in this academic demo, engineers register as `pending` with credentials and are approved in-site by an `admin` promoted via `.\.venv\Scripts\python.exe app/db.py make-admin <username>`.


## Bundled Frontend Assets & Licenses (100% Offline)

- **Arabic & Latin Webfonts (`web/fonts/*.woff2`, Arabic & Latin subsets):** `Cairo` (400/600/700) and `Inter` (400/500/600/700) — **SIL Open Font License 1.1 (OFL-1.1)**.
- **Visual QA Screenshots & Dev Tooling:** Final multi-viewport screenshots live in `docs/screens/`; `playwright` is isolated in `requirements-dev.txt` (dev-only, not required to run the app).
