# PROJECT_SPEC.md — Plant Doctor (طبيب النبات)

> You are an AI coding assistant. This file is the single source of truth. Follow it strictly.
> This is a **fresh restart** (new folder, new GitHub repo, NO data on disk). Two earlier attempts failed in specific ways (section 2).
> The owner is a CS student (Egyptian Arabic speaker) with **ONE WEEK** to finish an **academic graduation project** that must impress a university committee. He wants to **understand and learn everything**, so he will run the Kaggle notebooks himself, guided by you. His university allows AI assistance. The code and notebooks must read like clean, simple student work.
> Priorities in order: (1) real, honestly measured **accuracy** and a strong story against competitors, (2) a working system that does not crash during the demo, (3) simplicity and understandability, (4) extra features. Model size, speed and server deployment do NOT matter (the demo runs on the owner's laptop).

---

## 0. How you talk and work

### 0.1 Language and teaching
1. Talk to me in **simple Egyptian Arabic (عامية مصرية بسيطة)**: short sentences, no fancy words.
2. First time you use a technical term, add its Arabic meaning in brackets, e.g. "epoch (دورة تدريب كاملة على كل الصور)". Collect every term in a "Glossary" section at the end of `docs/HOW_IT_WORKS.md`.
3. Code, file names and variable names are in English. **Every notebook cell is preceded by a short Egyptian-Arabic markdown cell** saying what the cell does and why.
4. Before each step: 5 lines max — what we do, why, and which alternative we rejected and why. After each step: what was done, which files changed, how I test it myself, and one question a professor could ask about it.

### 0.2 How we work on Kaggle (I run it, you guide me)
5. You write the notebooks. **I run them on Kaggle myself.** For every notebook give me, in Egyptian Arabic, click-by-click steps: how to create the notebook, upload/paste the code, which GPU to choose, turn Internet ON, which datasets to attach (exact names, verified by you), the run order, what output files to download and where to put them in the project.
6. **Before giving me a notebook, test its logic yourself locally** (run the cells on a tiny fake dataset on CPU, or run `nbconvert` on a SMOKE version) to catch bugs. A bug found on Kaggle wastes my GPU quota and time.
7. Every notebook starts with a `SMOKE = True` switch that runs the WHOLE pipeline on ~300 images in under 5 minutes, including saving every output file. I run SMOKE first, then set `SMOKE = False`.
8. If a Kaggle run fails, I will paste you the error. Diagnose it, fix the notebook, and tell me exactly what to re-run.
9. Time guard in every long cell: print images/second after 20 batches and the projected total time; if the projection is more than 90 minutes, stop and tell me why before continuing. Save outputs to `/kaggle/working` as soon as they exist.

### 0.3 Rhythm and quota safety
10. Work continuously until the next checkpoint (section 10). Stop only at a checkpoint, at a blocker you could not solve in 2 serious attempts, or when you need something only I can give.
11. Keep chat messages short (my AI quota is limited). **No status messages while waiting**; one wait command at a time.
12. Update `PROGRESS.md` after every step so a new chat can resume from `PROJECT_SPEC.md` + `PROGRESS.md` alone. Commit with short plain messages, tag every checkpoint (`v0.1`...), push to GitHub.
13. **Never invent numbers, sources or facts.** Every number in any document comes from a real run. Unknown -> `TODO`. Never "fix" a metric by changing how it is computed unless you explain what was wrong with it. If you must change the plan, say why in 3 lines first.
14. Work only inside the project folder; no destructive commands; no secrets in git.

---

## 1. Product

A bilingual website (Arabic RTL by default, English LTR via a switch) running locally:

1. **Diagnosis:** a user uploads a photo of a plant leaf -> crop + disease (or "no clear symptoms"), a **prediction set with a statistical guarantee** (conformal, see 6.5), top-3 with probabilities, the **3 most similar reference photos**, and honest statuses (`ok`, `uncertain`, `unknown`, `bad_image`). Disease info and (when sourced) pesticide guidance.
2. **Two roles:** `farmer` (normal user) and `engineer` (agricultural engineer). Under any diagnosis the farmer can press **"Ask an engineer"** to open a **consultation on the same photo**. The engineer has a **dashboard** with open cases, claims a case, **chats** with the farmer, and records a **verdict** (confirm or correct the AI). The dashboard shows how often the AI agreed with engineers (live accuracy).
3. **Soil advisor:** soil and climate values -> best crops (its own small model).
4. Accounts, history of diagnoses and soil analyses for logged-in users. Guests can use diagnosis and soil.

---

## 2. Lessons from the two failed attempts (HARD RULES)

| # | What went wrong | Rule now |
|---|---|---|
| L1 | Training took ~950 s per epoch: huge photos (up to 5000 px) were decoded again every epoch from a slow disk, and listing files took 10 minutes. | Decode every image **once**. Extract features in ONE pass over the images (all backbones on the same batch), save them, and never touch the images again. Cap repetitive lab data. Use `PIL` `draft()` for big JPEGs. |
| L2 | A 5.5-hour run failed at the last step (missing library) and lost the model. | SMOKE mode covers the whole pipeline. Save outputs as soon as they exist. Pin library versions. |
| L3 | A run hit Kaggle's 12-hour limit. | Time guard (0.2 item 9). Sessions <= ~90 minutes. |
| L4 | A model trained only on lab photos scored 0.96 on easy tests but 0.06-0.10 on real photos. | Train on lab AND in-the-wild data. Report lab / wild / external results **separately and labeled**. |
| L5 | Macro-F1 was computed over classes absent from the test set. | Compute it over the classes present in that set; print how many images and classes. |
| L6 | Hours were wasted benchmarking models by training them. | Features are cached, so comparing backbones/heads is cheap: do it on the VALIDATION set only. |
| L7 | 20 steps, dozens of files, a huge `kaggle/` folder. | Few files (section 3). Kaggle work is done from notebooks that I run myself; any temporary CLI folders are git-ignored. |
| L8 | The same photo could appear in both train and test. | Perceptual-hash (dHash) groups across ALL sources before splitting; a group never crosses splits. |
| L9 | Claims without evidence. | Real outputs only; explain every number in simple Arabic. |

---

## 3. Project structure (small on purpose)

```
plant-doctor/
├── README.md              # START HERE: what it is, how to run, one line per file
├── PROGRESS.md            # where we are, how to resume (for the AI assistant)
├── config.py              # ALL settings: paths, crop list, thresholds, secret key
├── requirements.txt
├── notebooks/
│   ├── 1_data_and_features.ipynb   # Kaggle: build dataset + extract features
│   ├── 2_train_and_evaluate.ipynb  # Kaggle or laptop: heads, evaluation, conformal, SOTA benchmark
│   └── 3_soil_model.ipynb          # soil/crop model
├── app/
│   ├── main.py            # FastAPI: all routes
│   ├── ai.py              # loads backbones + head, predicts, similar images, conformal sets
│   ├── db.py              # SQLite tables + helper functions (users, scans, consultations, messages)
│   └── knowledge.json     # diseases, advice, pesticide guidance (ar/en) with sources
├── web/
│   ├── index.html         # diagnosis + soil (tabs)
│   ├── login.html         # login / register
│   ├── cases.html         # farmer: my consultations + chat
│   ├── expert.html        # engineer dashboard + chat
│   ├── style.css  app.js  ar.json  en.json
├── tests/test_app.py      # one test file
├── docs/                  # HOW_IT_WORKS.md, VIVA_QA.md, REPORT.md
└── models/ data/ uploads/ # NOT in git
```

Data flow (draw it in `HOW_IT_WORKS.md`):

```
public datasets ─► notebook 1 (Kaggle) ─► features.npz + meta.csv + thumbnails
                                              │ (download ~0.5 GB)
                  notebook 2 ◄────────────────┘ ─► head.joblib, class_names.json, conformal.json, eval tables
                                                          │
          app/ai.py (loads the same backbones + head) ◄───┘ ──► app/main.py ──► web/
                                                                   └─► SQLite (users, scans, consultations, messages)
```

---

## 4. Tech stack (nothing else without asking)

Python 3.11. Notebooks: `torch`, `timm` (or `open_clip`), `numpy`, `pandas`, `Pillow`, `scikit-learn`, `matplotlib`. App: `fastapi`, `uvicorn`, `python-multipart`, CPU `torch` + `timm`, `Pillow`, `numpy`, `scikit-learn`, `joblib`, `argon2-cffi`, `itsdangerous`, **plain `sqlite3`** (standard library, parameterized queries only: I know SQL from PHP, so it is easy to explain). Web: plain HTML + CSS + JavaScript (no framework, no CDN, no build step). Tests: `pytest`, `httpx`.
Forbidden: React/Vue, Flask/Django, TensorFlow, Celery/Redis, WebSockets (use polling), Docker (not needed), any LLM API.
YOLO: **not in the main pipeline**. It is an optional experiment only after everything else is finished (section 11).

---

## 5. Data (downloaded INSIDE Kaggle, not on my laptop)

My home internet is ~1 MB/s, so **never download big datasets locally**. Kaggle notebooks have fast internet: attach public Kaggle datasets with "Add Data", and download Hugging Face datasets inside the notebook (Internet ON).

**Sources (verify each one exists, its size and its license before using it; give me exact names):**
- PlantVillage, original **color** images only (lab domain).
- PlantWild (in-the-wild, web images; official train/val/test split; candidates on Hugging Face: `uqtwei2/PlantWild`, `Voxel51/PlantWild`).
- PlantSeg (in-the-wild; diseased + healthy images) — **optional**: skip it if mapping its classes takes more than about one hour.
- PlantDoc (field photos) — used **only as an external test set**, never in training.
- `natural_images` (non-plant photos: airplane, car, cat, dog, motorbike, person) for the `unknown` class.
PlantWild/PlantSeg licenses are CC BY-NC-ND (non-commercial, academic use): write this in `README.md`.

**Notebook 1 does, in order (print counts after each stage):**
1. List all files ONCE into a pandas table `meta` (path, source, raw_label, domain). Keep the table; never walk the folders again.
2. Map raw labels to one naming scheme `crop___disease` using a dictionary written by hand in the notebook (show me the mapping table). Merge the same class across sources. Skip augmented copies (names with `aug`, rotated/flipped copies). Classes with fewer than 100 training images after merging are dropped. Unsupported other-plant classes (capped at 12 images per original class) and non-plant images become `unknown` (~3,000 train images in total).
3. Caps: lab images <= 300 per class (PlantVillage is very repetitive); wild images: keep all.
4. dHash 8x8 (written by hand, ~15 lines) on all images -> `group_id`; near-duplicates share a group, **across all sources**.
5. Splits by group: PlantVillage -> train 80 / val 10 / `test_lab` 10; PlantWild (+PlantSeg) -> train / val / `test_wild` (keep PlantWild's official test split as `test_wild`; if a group touches a test image the whole group goes to test); PlantDoc -> `test_external` only. Add checks that no group appears in two splits.
6. Save `meta.csv`, `class_names.json`, and a folder of **128-px thumbnails** (up to 80 train images per class) for the "similar photos" feature.
7. Print the class table (counts per class x split x domain) and mark Egyptian crops (tomato, potato, cucumber, pepper, eggplant, onion, squash, maize, wheat, rice, cotton, grape, citrus, strawberry, mango). Crops with too little data stay `unknown`; say so honestly.

---

## 6. The AI (accuracy first, simple to explain)

### 6.1 Idea in one sentence (put it in the docs in simple Arabic)
Big pretrained "foundation" vision models (DINOv2, CLIP) already learned to see from hundreds of millions of images. We use them as frozen eyes, turn each photo into a list of numbers (features) **once**, and train only a small classifier on top. A 2026 paper reports that fusing frozen DINOv2 + DINOv3 + CLIP backbones reaches 80.23% top-1 on PlantWild versus 76.18% for the previous best (Frontiers in Plant Science, 2026, DOI 10.3389/fpls.2026.1860665); verify and cite it from the source. Our own earlier run: EfficientNet-B0 ~61-63% vs DINOv2 ViT-S/B ~68-70% on in-the-wild photos.

### 6.2 Feature extraction (notebook 1, one pass)
- Backbones (verify names): DINOv2 ViT-L/14 (`vit_large_patch14_dinov2.lvd142m`) and CLIP ViT-L/14 (`vit_large_patch14_clip_224.openai`); also DINOv2 ViT-B/14 as a fast fallback. Add a third backbone only if validation shows a clear gain and the laptop can run it.
- Use mixed precision (fp16) on the Kaggle GPU. For each batch, compute the features of the image and of its horizontal flip and average them.
- Resolution: 224 for all; DINOv2-L also at 448 (more lesion detail). Compare 224 vs 448 on the VALIDATION set; keep the better one.
- Save `features.npz` (X per backbone, labels, split, domain, source), plus 5 sample images with their features (`check_features.npz`) so the app can prove it computes the same numbers.
- Expected time: well under 90 minutes in total on a Kaggle GPU. Verify with SMOKE and the time guard; report the projection.

### 6.3 Heads and model choice (notebook 2, cheap, VALIDATION only)
Normalize and concatenate the backbone features; try (a) logistic regression, (b) a small MLP, (c) kNN, (d) an average of the best two. Choose by validation macro-F1 and write the rule BEFORE seeing test numbers. Class `unknown` is a normal class.

### 6.4 Honest evaluation (always separate, always labeled)
`test_lab` (easy), `test_wild` (web photos), `test_external` (PlantDoc, a source never seen). For each: number of images and classes, top-1, top-3, crop accuracy, macro-F1 over present classes, per-class recall, 15 worst mistakes, most confused pairs, and unknown rejection (non-plant photos vs other-plant photos). A table of the Egyptian crops. Lab accuracy is expected to be very high; **always present it next to the wild and external numbers, labeled as "controlled conditions"**.

### 6.5 Standout features (all computed from cached features, so they are cheap)
1. **Conformal prediction (statistical guarantee):** with a calibration set (a part of validation), choose the threshold so that the true class is inside the predicted set with at least 90% probability. The app shows "the disease is one of these 1-3 candidates (90% guarantee)". Report real coverage and the average set size on each test set. Explain it in simple Arabic (about 20 lines of code).
2. **Similar reference photos:** kNN over the cached train features returns the 3 nearest thumbnails with their disease names, so the farmer can compare by eye. It also serves as one of the candidate heads in 6.3.
3. **Protocol-identical benchmark vs published work (the main academic claim):** train a head on PlantWild-train features only and test on the official PlantWild-test with all 89 classes; compare top-1 with the published 76.18% (MVPDR) and 80.23% (fusion). Say clearly whether we beat them and by how much; never claim more than the numbers show.
4. **Healthy-answer guard:** if the answer is "healthy" with confidence below 0.85, show "no clear symptoms — not certain, check again or ask an engineer". Report what share of shown "healthy" answers were actually diseased.
5. **Human-in-the-loop:** engineer verdicts are stored as labeled examples (see section 7); the dashboard shows AI-vs-engineer agreement.
6. *(Could, if time)* attention heat-map for the DINOv2 backbone.

### 6.6 Output files from notebook 2
`head.joblib`, `class_names.json`, `conformal.json` (threshold, alpha, set sizes), `unknown_threshold.json`, `neighbors.npz` (features + thumbnail names + labels), `eval_tables.csv`, `eval_report.md`. They go to `models/` on my laptop.

### 6.7 `app/ai.py` must match the notebook exactly
Load the same backbones, same resolution, same normalization, same flip averaging. `tests/test_app.py` includes a test that recomputes the features of the 5 sample images in `check_features.npz` and asserts cosine similarity > 0.99. At startup read the CPU/RAM of the laptop, load the models once, warm up, and print the time per photo. If one photo takes more than about 6 seconds, use fewer backbones (config switch) and tell me.

---

## 7. Consultations (farmer <-> engineer)

- **Roles:** `farmer`, `engineer`. Registration creates farmers only. Engineers are created by the admin with a command (`python app/db.py make-engineer <username>`). The README notes that in real life engineers would be verified.
- **Tables (SQLite):** `users(id, username unique, password_hash, role, full_name, language, created_at)`; `scans(id, user_id NULL, created_at, predicted_label, confidence, status, model_version)`; `consultations(id, farmer_id, engineer_id NULL, image_file, ai_result_json, farmer_note, status[open|claimed|closed], verdict_label NULL, verdict_note NULL, created_at, updated_at)`; `messages(id, consultation_id, sender_id, text, created_at)`; `soil_analyses(id, user_id, created_at, inputs_json, result_json)`.
- **Flow:** diagnosis result -> button "Ask an engineer" -> a consent checkbox ("my photo will be shown to engineers") + a note -> consultation `open`. The engineer sees open cases (thumbnail, AI top-3, farmer note), **claims** one, chats, then records a **verdict** (confirm the AI label or choose another label) and closes it. The farmer sees the chat and the verdict.
- **Chat = polling** every 5 seconds (`GET /api/consults/{id}/messages?after=<id>`). Say in the docs why: simpler than WebSockets and enough for this use.
- **Images:** stored ONLY for consultations, after consent, under a random filename in `uploads/`. Re-save through Pillow as JPEG (this strips EXIF/GPS). Served only through an authenticated route to the farmer who owns the case and to engineers (never as static files). Deleted when the case or the account is deleted. Max 8 MB; validate with Pillow, not by file extension.
- **Engineer dashboard stats:** cases answered, average response time, and **AI agreement rate** (verdict equals AI top-1; and "AI top-3 contained the verdict"), per disease. A button exports engineer-labeled cases to CSV for future retraining.
- **Security:** argon2id passwords; signed cookie sessions (`HttpOnly`, `SameSite=Lax`); login throttling (5 failures / 15 minutes per username+IP); CSRF defense with the required header `X-Requested-With: fetch` on state-changing requests; generic error messages; role checks on every route (a farmer can never open engineer routes or another farmer's case); `DELETE /api/auth/me` deletes the account and its data.

---

## 8. Soil advisor and pesticide guidance

### 8.1 Soil (notebook `3_soil_model.ipynb` + `/api/soil/recommend`)
First candidate: the public Kaggle "Crop Recommendation Dataset" (N, P, K, temperature, humidity, pH, rainfall -> crop). Search quickly for a better one that includes Egyptian crops; keep only crops relevant to Egypt and list exactly which crops are covered. Compare logistic regression, random forest and gradient boosting by cross-validation (rule written before running). Honest notes in the docs and on the page: such datasets are very clean, so ~99% CV accuracy is NOT real-world accuracy; many Egyptian crops may be missing; "rainfall" is shown as "annual water supply incl. irrigation (mm)"; define N/P/K units after checking the data. The page returns top-3 crops, and per input "inside / outside the usual range for this crop". It says it is an estimate and a lab soil test is needed.

### 8.2 Pesticides (inside `knowledge.json`)
Rules (non-negotiable): only **active ingredients**, each with a cited recognized source found by web search (Egyptian Ministry of Agriculture / Agricultural Research Center, FAO, university extension); no source -> not shown; no ingredient banned in Egypt (if status cannot be verified, leave it out); numeric doses only if the source states them, otherwise "follow the label"; always safety lines (protective equipment, pre-harvest interval, never exceed the label, keep away from children and water); for viral diseases say chemicals do not cure and show hygiene/vector control; every entry `reviewed:false` with a translated "informational only" notice. Work Egyptian crops first. **Chemical guidance is shown only when** status is `ok`, the conformal set has a single class, and the confidence is above a high level chosen on the validation set (the lowest confidence where precision >= 90%). Otherwise show cultural advice and the button "Ask an engineer". Classes without a verified source keep cultural advice only (list them in `docs/REPORT.md`).

---

## 9. Code style (student-readable) and web rules

- Plain beginner-level Python: small functions, clear names, top-to-bottom code. No classes except Pydantic request models if needed; no decorators except FastAPI routes; no clever one-liners; no abstract layers; no "utils" dumping ground.
- Short English comments that explain WHY (e.g. `# same size as in training, otherwise the numbers are different`). No long docstrings, no emojis in code. Each Python file <= ~300 lines (say why if bigger). Each file starts with 4 lines: what it does / input / output / how to run.
- Notebooks: small cells, Arabic markdown before each cell (see 0.1), clear variable names, prints that show progress and counts.
- Web: the API returns **codes** (statuses, class keys, error codes), never display sentences; all visible text in `web/ar.json` and `en.json` with identical keys (a test enforces it); language button on every page, choice remembered, `lang`/`dir` set on the page; logical CSS properties; `textContent` only for server data (never `innerHTML`); client-side resize to max 1024 px before upload; mobile-first.
- Validate every input and return stable error codes; never return stack traces.

---

## 10. Schedule, checkpoints and the cut line (7 days)

| Day | Work | Checkpoint |
|---|---|---|
| 1 | Setup (new folder + repo, venv, structure, `config.py`, `README.md`, `PROGRESS.md`). Verify dataset names and the Kaggle token. Write and test notebook 1 locally; give me the Kaggle steps; I run SMOKE then the full run. | **CP1:** class table and counts (v0.1) |
| 2 | Notebook 2: heads, evaluation, conformal, kNN, PlantWild benchmark. Run it. | **CP2:** results tables, explained in simple Arabic (v0.2) |
| 3 | `ai.py` + `main.py` diagnosis route + `index.html` diagnosis tab, AR/EN, tests incl. the features-match test. | **CP3:** demo (good leaf, non-plant photo, blurry photo) (v0.3) |
| 4 | `db.py`, accounts, roles, consultations, chat, `cases.html`, `expert.html`, dashboard, tests. | **CP4:** demo with 2 browsers (farmer + engineer) (v0.4) |
| 5 | Soil notebook + route + tab. `knowledge.json` + pesticide guidance for Egyptian crops. | **CP5** (v0.5) |
| 6 | `docs/HOW_IT_WORKS.md`, `docs/VIVA_QA.md` (>= 40 questions incl. technical, with OUR numbers), `docs/REPORT.md` (academic structure: abstract, introduction, related work with real citations incl. competitors, method, experiments, results, limitations, conclusion), final tests, README polish. | **CP6** (v1.0) |
| 7 | Buffer: bug fixes, demo rehearsal script, practice questions with me. | **FINAL** |

**MUST** (never cut): sections 5, 6.1-6.4, 6.5 items 1-4, the diagnosis page, accounts + roles + consultation + dashboard, honest docs. **SHOULD:** soil, pesticides for Egyptian crops, report. **COULD** (cut in this order if behind): heat-map, YOLO experiment, manual Plantix comparison, extra backbone. Tell me at the start of each day if we are behind and what we cut.

---

## 11. Optional experiments (only after CP6, one at a time, each with a success rule written BEFORE running)

1. **Leaf finder with YOLO (two-stage pipeline):** detect the leaf in whole-plant photos, crop it, classify the crop. Needs leaf boxes (PlantDoc has them). Keep it only if it beats the no-YOLO pipeline on `test_wild` by at least 2 points. Remember YOLO (Ultralytics) is AGPL-3.0: fine for an academic project; if the repo is public the code must stay open under the same license.
2. **Manual head-to-head with a commercial app (Plantix):** the same 50-100 photos from `test_wild` run through the app by hand; compare to our answers; list photos where the app has no supported crop. Read the app's terms first, state clearly that this is a small informal comparison, and never claim more than it shows.

---

## 12. Quality gates (before every checkpoint)

`pytest` passes; the app starts and works from a clean clone following the README; every number in the docs comes from a real report; `PROGRESS.md` is current; everything is committed, tagged and pushed.

---

## 13. First instruction

Read this whole file. Reply in simple Egyptian Arabic with (1) a 5-line summary of what we are building and the 7-day plan, and (2) the short list of what you need from me now (new GitHub repo URL named `plant-doctor`, confirm the Kaggle token, tell me my laptop's RAM/CPU if you cannot read it). Then start Day 1 and continue until **CP1**.
