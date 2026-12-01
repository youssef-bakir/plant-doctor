# PROGRESS.md — Plant Doctor

## Current Status
- **Active Day:** Day 1 (Setup + Notebook 1 verified locally; awaiting user's Kaggle runs for CP1)
- **Next Checkpoint:** CP1 — class table and counts (`v0.1`)
- **Laptop Hardware:** `13th Gen Intel(R) Core(TM) i9-13900H` (20 logical CPUs), `15.64 GB` RAM, Python 3.11.9 (64-bit).

## Completed
- [x] Read `PROJECT_SPEC.md` completely.
- [x] Verified dataset sources, licenses, and exact slugs:
  - PlantVillage (`abdallahalidev/plantvillage-dataset`, `color/` only, CC BY-NC-SA 4.0)
  - PlantWild v1 (`uqtwei2/PlantWild` `plantwild.zip` on Hugging Face, 89 classes, CC BY-NC-ND 4.0)
  - PlantDoc (`abdulhasibuddin/plant-doc-dataset` on Kaggle / `pratikkayal/PlantDoc-Dataset`, 27 classes, CC BY 4.0, external test only)
  - Natural Images (`prasunroy/natural-images` on Kaggle, 6 non-plant classes for `unknown`, CC BY-NC-SA 4.0)
- [x] Verified `timm` backbone names (`vit_large_patch14_dinov2.lvd142m`, `vit_large_patch14_clip_224.openai`, `vit_base_patch14_dinov2.lvd142m`) and Frontiers 2026 citation (`10.3389/fpls.2026.1860665`).
- [x] Initialized git repo (`main`), folder layout, `.gitignore`, `config.py`, `requirements.txt`, `README.md`, `PROGRESS.md`, `tests/test_app.py`, and `notebooks/1_data_and_features.ipynb`.
- [x] Created Python 3.11 `.venv` with pinned CPU `torch==2.5.1+cpu` and `timm==1.0.15`.
- [x] Executed `notebooks/1_data_and_features.ipynb` locally via `nbconvert` in offline synthetic SMOKE mode (`PLANT_DOCTOR_OFFLINE_TEST=1`) — caught and fixed `clip_l_224` embedding dimension (1024, not 768), Windows case-insensitive folder deduplication, and CPU low-RAM model sequential execution; all 8 code cells passed and saved all 7 outputs cleanly.
- [x] Verified `pytest` passes (`3 passed`).

## Waiting on User (Before CP1 Tag `v0.1`)
- [ ] User shares new GitHub repo URL named `plant-doctor` and confirms Kaggle token.
- [ ] User runs `notebooks/1_data_and_features.ipynb` on Kaggle with `SMOKE = True` (<5 min) and pastes printed class mapping / counts.
- [ ] User runs `notebooks/1_data_and_features.ipynb` on Kaggle with `SMOKE = False`, downloads outputs (`data/` and `models/`), and shares final class table & counts.
- [ ] Inspect CP1 outputs, tag `v0.1`, push to GitHub, then move to Day 2 (`2_train_and_evaluate.ipynb`).

## Key Decisions (Day 1)
- **Skip PlantSeg (optional):** PlantWild v1 (18,542 wild images, 89 classes, official splits) + PlantVillage (lab, capped at 300/class) + PlantDoc (external test) + Natural Images (non-plant) satisfy all requirements cleanly within the <=90 min Kaggle GPU limit without spending >1 hr mapping PlantSeg's 115 separate folders.
- **Preserve `raw_label` & `pw_official_split`:** Notebook 1 extracts features for all PlantWild v1 images (keeping `pw_official_split` and `raw_label`) even when a rare class has <100 train images for the main product model, so Notebook 2 can still run the protocol-identical 89-class PlantWild benchmark (Section 6.5.3).
- **`clip_l_224` dim is 1024 (`num_classes=0`):** In `timm`, `vit_large_patch14_clip_224.openai` with `num_classes=0` returns the 1024-dim pre-projection visual embedding; `config.py` and Notebook 1 use `model.num_features` dynamically.
