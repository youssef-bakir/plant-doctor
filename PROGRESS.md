# Plant Doctor Progress Log

## Hardware & Environment
- Local CPU: 13th Gen Intel i9-13900H (20 threads), 15.64 GB RAM
- Python: `.venv` (Python 3.11.9, PyTorch 2.5.1+cpu, timm 1.0.15, FastAPI 0.115.6, pytest 8.3.4)
- GitHub Repo: https://github.com/youssef-bakir/plant-doctor.git

## Completed & In-Progress Checkpoints

### UI refresh — role navigation and landing page (2026-12-07)
- Replaced repeated headers with one role-aware navigation: guest and farmer menus have four links; engineer has Dashboard and Consultations; admin has Admin. Mobile uses a full-width sheet, and account actions live in the avatar dropdown. Removed the manual motion switch; system reduced-motion support stays enabled.
- Rebuilt the landing page with the animated inline leaf scanner, API-derived crop/disease totals, icon steps, feature cards, crop filters, engineer CTA, FAQ, and final CTA. Crop counts are computed only from `/api/labels`.
- Reset the demo data, then used Playwright against the real server on a free port. Guest, farmer, engineer, and admin passed 390/1440px and Arabic/English navigation, theme, and overflow checks; saved a 390px Arabic landing screenshot in `docs/screens/`.
- `pytest -q`: 18 passed. Browser JavaScript errors: none.

### UI redesign — Navigation & shared design foundation
- Added `AGENTS.md`, mirrored the Arabic/English interface dictionaries under `web/i18n/`, and pointed the shared language loader at those dictionaries. Both dictionaries currently have the same 238 keys.
- Tightened the shared card corner tokens to the requested 10px maximum.
- Initial visual review notes from the existing mobile landing capture: the dark green area dominated the first screen, the hero text wrapped into short lines, and the crop list exposed raw counts. Fresh Playwright checks then used a lightweight local static harness on an ephemeral free port, with stubbed label/auth reads to avoid model startup; public pages had no horizontal overflow at 390/1440 in Arabic/English.
- Landing page: changed the shared header, footer, and hero surfaces to the neutral surface palette, kept the green accent, and removed inline colors so Arabic and English share the same theme rules.
- Diagnose page: technical confidence and similarity percentages now require `?dev=1`; the default result keeps the localized candidates and similar reference photos. Playwright viewport verification remains blocked by local connection refusal.
- Login, registration, and profile pages: reused the shared accessible input, button, and modal styles; the separate account flows remain connected to their existing auth routes.
- Farmer consultations and engineer dashboard: kept the existing image chat and review actions, hid confidence percentages and dashboard model metrics behind `?dev=1`, and increased shared tap targets for navigation and buttons.
- Soil advisor, About, and 404 pages: localized soil result scores and model metric caveats are hidden unless `?dev=1`; added the new translation path and file-by-file Egyptian Arabic guide to the README/demo materials.
- Final checks: Playwright screenshots saved for landing and diagnosis (390px Arabic, 1440px English); `pytest -q` passed all 18 tests, JavaScript syntax checks passed, and the two locale files have matching keys. Authenticated dashboard flows were not exercised in the static harness.

### CP1 (`v0.1`) — Day 1: Data Audit, Deduplication, Feature Extraction
- Ran `notebooks/1_data_and_features.ipynb` on Kaggle GPU (`v5`, `SMOKE=False`, `53.4 min`): `35,621` collected -> `659` `excluded_overlap` dropped -> `34,962` in `data/features.npz` (`33,212` `keep_for_product` across `72` classes; `17,977` `keep_for_pw_bench` across `89` classes; `5,760` thumbnails).

### CP2 Updated — Cotton & Wheat Merged + Notebook 2 Revised Gates (`90` classes)
- Merged Kaggle `NB1b v4` (`SMOKE=False`, `165` near-dupes dropped, `5,399` new images across `4` Cotton + `14` Wheat classes, `1,440` thumbnails) -> `40,361` total (`38,611` product across `90` classes).
- Re-ran `notebooks/2_train_and_evaluate.ipynb` (`SMOKE=False`):
  - **Winning Product Head:** `MLP(512,ep=24,T=0.85)` on full 3-backbone bundle `['dinov2_l_448', 'dinov2_l_224', 'clip_l_224']` (`9.05s/photo <= 15s` on CPU; optional `USE_FAST_CPU_BACKBONES=True` switch uses `['dinov2_l_224', 'clip_l_224']` at `2.55s`).
  - **Wild-only Conformal (`alpha=0.10`, `n_cal=1,133` wild):** `q_hat=0.9611`, `prob_cutoff=0.0389`; real coverage: `test_lab` `99.91%` (1.06), `test_wild` `92.63%` (1.50), `test_external` `86.64%` (1.83).
  - **Wild-only Pesticide Gate (`conf >= 0.74`):** `test_wild` prec `89.09%` (strict `93.17%`, `32.40%` pass), `test_external` prec `72.81%` (strict `78.30%`) -> `ask_engineer_external_flag=True`.
  - **Closed-set `test_wild_closed` (`n=3,915`, 84 classes):** Top-1 `82.61%`, Top-3 `94.69%`, Macro-F1 `82.04%`, Crop Acc `92.59%`.
  - **Single-source Cotton+Wheat (`test_wild_single_source`, `n=541`, 18 classes):** Top-1 `85.58%`, Macro-F1 `86.42%`, Crop Acc `97.60%` (reported separately; may be inflated).
  - **PlantWild 89-class 5-seed official test (`3,577` imgs, `89/89` classes):** `Top-1 = 80.79% ± 0.07%`, `Macro-F1 = 78.08% ± 0.05%` (`beats Fusion3 by >1 std (+0.56 pts)`, vs Frontiers 2026 Table 9 `80.23% ± 0.41%` / p. 11 and MVPDR `76.18%` / p. 5 Table 2 footnote).

### Day 3 (`CP3`, `v0.3`) — Inference Engine, FastAPI & Bilingual Web UI
- Built `app/ai.py` (loads `models/class_names.json` dynamically, `fast_bundle` CPU warmup `5.318s <= 6.0s`, cosine parity `> 0.99` on `models/check_features.npz`), `app/main.py` (`GET /`, `/api/health`, `/api/labels`, `POST /api/diagnose`, `/thumbnails`), `app/knowledge.json` (`90` classes), and plain RTL/LTR `web/` (`index.html`, `style.css`, `app.js`, `ar.json`, `en.json`).
- All 13 `pytest` tests passing (`good leaf`, `non-plant`, `blurry`, safety gates, conformal/pesticide/healthy, i18n, knowledge coverage).


### Day 4 (`CP4`, `v0.4`) — Accounts, Roles, Consultations, Chat & Engineer Dashboard
- Built `app/db.py` (plain `sqlite3` parameterized queries, `argon2-cffi` password hashing, `itsdangerous` signed `HttpOnly`/`SameSite=Lax` cookies, 5-attempt / 15-min login throttling, `make-engineer` CLI, account + image deletion, engineer stats & CSV export).
- Extended `app/main.py` with CSRF (`X-Requested-With: fetch`), auth routes (`/api/auth/register|login|logout|me`), consultation workflow (`/api/consults`, Pillow JPEG re-save stripping EXIF/GPS, `/image`, `/claim`, `/verdict`, `/messages`), and `/api/expert/stats` + `/api/expert/export.csv`.
- Built `web/common.js`, `web/login.html` + `web/auth.js`, `web/cases.html` + `web/cases.js`, `web/expert.html` + `web/expert.js`, and wired consultation submission on `web/index.html` + `web/app.js` with `textContent`-only rendering and identical `ar.json`/`en.json` keys.


### Day 5 (`CP5`, `v0.5`) — Admin Approval Flow, Full Pesticide Guidance & Soil Advisor
- Replaced `make-engineer` with in-site engineer registration (`engineer_status = 'pending'`, credential note required) and `admin` role (`web/admin.html`, `audit_logs`, `session_version` invalidation on reject/deactivate, single CLI command `.\.venv\Scripts\python.exe app/db.py make-admin <username>`).
- Updated `README.md` and docs to use `.\.venv\Scripts\python.exe -m uvicorn ...` and `.\.venv\Scripts\python.exe -m pytest`.
- Enriched `app/knowledge.json` across all 90 classes (`47` with cited UC IPM/FAO active ingredients, `4` viral, `7` non-curative/generic documented in `docs/REPORT.md`, zero Egypt APC banned ingredients).
- Built `notebooks/3_soil_model.ipynb` (`RandomForest` CV Macro-F1 `0.9992` on 13 Egypt-relevant crops), `app/soil.py`, `/api/soil/recommend`, and `web/soil.html` + `web/soil.js`.


### Day 6 (`CP6`, `v1.0`) — Final Docs, Viva Q&A, Academic Report & Demo Script
- Added Egypt local-registration warning in `web/ar.json`, `web/en.json`, `web/index.html`, and `"very clean, origin unclear"` wording on `/soil.html`.
- Completed `docs/REPORT.md` (abstract, intro, related work with PlantVillage/PlantDoc/PlantWild/Frontiers 2026/Plantix/Conformal citations, method, results tables, 47-row pesticide URL table + uncovered classes, limitations, conclusion).
- Finished `docs/HOW_IT_WORKS.md` with Arabic/English Glossary, created `docs/VIVA_QA.md` (one-page 8-number cheat sheet + 42 Viva Q&As), `docs/DEMO_SCRIPT.md` (5-minute demo + fallbacks), and polished `README.md`.


### UI/UX Overhaul (`v1.1`) — Nile Field Design, Offline Fonts, 3D Hero & Visual QA
- Redesigned all pages (`web/css/{fonts,tokens,components,pages}.css`, `web/js/*.js`) with Nile Field palette, real dark mode, reduced-motion switch, locally bundled `.woff2` OFL fonts (`Reem Kufi`, `IBM Plex Sans Arabic`, `Fraunces`, `DM Sans`), and local MIT `three.min.js` 3D leaf hero.
- Added role-aware nav & redirects, `/diagnose.html` (camera modal + `capture="environment"` + drop/paste + scan beam + localized top-3 + tabbed care/treatment + collapsed details), messenger chat with sound cue & history timeline on `/cases.html`, queue cards + CSS stats bars on `/expert.html`, approval dialog + user search on `/admin.html`, localized soil crop cards on `/soil.html`, and `/about.html`.
- Verified visually via dev-only Playwright Chromium (`requirements-dev.txt`) at `390/768/1440px`, Arabic RTL & English LTR, Light & Dark modes (`docs/screens/`).

### Final UI Cleanup, Profile, ID Card & Chat Images (`v1.1`)
- **Phase A:** Removed 3D (`three.min.js` + `hero3d.js`), switched to neutral slate/Nile-green look with local OFL `Cairo` & `Inter` `.woff2` fonts, moved technical details behind `?dev=1`, kept one compact pesticide safety line, added **Browse Plants** (`web/crops_meta.json`, `reviewed: false`) and `@media print` report styles.
- **Phase B & C:** Split `/register.html` & `/login.html`, added `/profile.html` (name/phone/password/square-cropped avatar), engineer ID card upload + admin-only preview (`DELETE` on reject), multi-image chat uploads (<=3 per message + lightbox viewer), `404.html`, `scripts/reset_demo.py`, and Day 7 clean-clone/offline/secrets verification.

### Shared file picker and reliable dev server (2026-12-07)
- Replaced engineer ID, avatar, and farmer/engineer chat uploads with one accessible localized picker, previews, drag-and-drop, clear validation, and removable chat thumbnails; added the dev-only server health readout and stale-port launcher.
- After resetting demo data, Playwright verified all four roles in Arabic and English at 390/1440px, the dev health panel, picker validation/avatar preview, and engineer chat thumbnails/removal; no page errors or overflow.
- `pytest -q`: 18 passed. The demo database was reset again after browser checks.

### Final presentation and audit (`v1.3`, 2026-12-07)
- Restored rounded API match probabilities in diagnosis, farmer consultations, engineer summaries, and print; localized top-candidate scores and labels without changing diagnosis behavior.
- Removed the About page, simplified engineer navigation to one Consultations link, replaced the footer credit with the product name, localized admin statuses/audit actions, showed a default avatar, and added soil-request loading feedback.
- Audited all four locale dictionaries, page translation keys, local images/fonts, tracked artifacts, secrets, notebook structure, README inventory, and cross-document benchmark values; no 3D assets or external UI dependencies remain.
- After `scripts/reset_demo.py`, Playwright exercised real leaf, non-plant, and blurred photos; farmer consultation, image chat, engineer claim/verdict, engineer ID registration and admin approval/rejection, soil, profile, 404/About removal, language/theme, and responsive pages. Expected guest auth and unknown-page HTTP statuses were observed; no broken local assets or uncaught JavaScript errors.
- `pytest -q`: 18 passed (one upstream Starlette deprecation warning). The demo store was reset after verification.

### Pre-defense fixes (`v1.4`, 2026-12-15)
- **Consultation access control:** Atomic `claim_consultation` (`WHERE id = ? AND engineer_id IS NULL AND status = 'open'`, `409 Conflict` if already claimed), `POST /api/consults/{id}/unclaim` (and `/api/consultations/{id}/unclaim`), engineer list scoped to `open` + own cases, and strict `403` guards blocking other engineers and pre-claim engineer chat/verdicts.
- **Engineer bio & 1–5 star rating:** Safe SQLite auto-migration (`SCHEMA_VERSION = 4`, `users.bio`, `consultations.rating`, `consultations.rating_note`), engineer bio + average rating on `/profile.html` and `/expert.html`, and assigned engineer profile card + post-close 1–5 star rating on `/cases.html`.
- **Case filters, lightbox & local scan removal:** Added `All`/`Open`/`In Progress`/`Closed` filter pills with live counts on `/expert.html`, reusable `PD.openLightbox(src, caption)` with 2x zoom across `/cases.html`, `/expert.html`, `/admin.html`, and `/diagnose.html`, and removed the `localStorage` recent scans section from `/cases.html`.
- **Verification:** `compileall -q app scripts`, `import app.main`, i18n parity (`290` keys), zero `innerHTML`/external URLs, and `pytest -q` (`18 passed`).
