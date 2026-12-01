# Plant Doctor Progress Log

## Hardware & Environment
- Local CPU: 13th Gen Intel i9-13900H (20 threads), 15.64 GB RAM
- Python: `.venv` (Python 3.11.9, PyTorch 2.5.1+cpu, timm 1.0.15, scikit-learn, fastapi/pytest ready)
- GitHub Repo: https://github.com/youssef-bakir/plant-doctor.git

## Completed Checkpoints

### CP1 (`v0.1`) — Day 1: Data Audit, Deduplication, Feature Extraction
- Built and ran `notebooks/1_data_and_features.ipynb` on Kaggle GPU (`v5`, `SMOKE=False`, `53.4 min`).
- Collected `35,621` images (`18,542` PlantWild, `11,227` PlantVillage, `2,552` PlantDoc, `3,300` Natural Images).
- Dropped `659` `excluded_overlap` images across cross-source dHash groups (`34,962` features extracted -> `data/features.npz`, `data/meta.csv`).
- Product splits (`keep_for_product`): `33,212` images across `72` classes (`71` diseases + `unknown`); PlantWild 89-class benchmark subset (`keep_for_pw_bench`): `17,977` images; `5,760` thumbnails saved in `models/thumbnails/`.

### CP2 (`v0.2`) — Day 2: Training, Calibration & Evaluation
- Added `"How I ran Kaggle"` guide in Egyptian Arabic to `docs/HOW_IT_WORKS.md`.
- Built and executed `notebooks/2_train_and_evaluate.ipynb` (`SMOKE=False`) locally from pre-extracted features.
- Selected `ACTIVE_BACKBONES = ['dinov2_l_448', 'dinov2_l_224', 'clip_l_224']` (`val_select` Macro-F1 `0.8646` -> Top-1 `0.8747`).
- Selected `Blend(MLP+LogReg, w=0.7)` (`val_select` Macro-F1 `0.8789`, Top-1 `0.8854`, Top-3 `0.9633`).
- Separate test results:
  - `test_lab` (`1,112` imgs, `38` classes): Top-1 `99.19%`, Macro-F1 `99.20%`, Conformal cov `99.10%`
  - `test_wild` (`3,798` imgs, `67` classes): Top-1 `83.62%`, Macro-F1 `81.58%`, Conformal cov `84.57%`, `non_plant` rejection `100%`, `other_plant` rejection `60.9%`
  - `test_external` (`2,552` PlantDoc imgs, `27` classes): Top-1 `70.38%`, Top-3 `92.59%`, Macro-F1 `73.99%`
- Calibrated conformal prediction (`alpha=0.10`, `q_hat=0.7032` on disjoint `val_cal` `n=1,579` -> `90.12%` cov, avg set `1.01`), pesticide threshold `0.52` (`90.5%` val precision), healthy guard `0.85` (`96.4%` vs `61.5%` on wild), and saved `models/head.joblib`, `models/neighbors.npz` (`5,760` refs), `models/conformal.json`, `models/unknown_threshold.json`, `models/eval_tables.csv`, `models/eval_report.md`.
- PlantWild 89-class official benchmark (`14,400` official train+val, tested once on `3,577` test): **Top-1 = `80.46%`**, **Macro-F1 = `77.22%`** (vs published MVPDR `76.18%`, Frontiers 2026 Table 3 `DINOv2-L+CLIP-L` `79.87%`, Table 9 `Fusion3` `80.23% ± 0.41%`).
