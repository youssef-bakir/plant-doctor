# PROGRESS.md — Plant Doctor

## Current Status
- **Active Day:** Day 1 complete — **CP1 (`v0.1`) reached!**
- **Next Day:** Day 2 (`notebooks/2_train_and_evaluate.ipynb` — heads, validation selection, conformal prediction, kNN, PlantWild 89-class benchmark -> CP2 `v0.2`)
- **Laptop Hardware:** `13th Gen Intel(R) Core(TM) i9-13900H` (20 logical CPUs), `15.64 GB` RAM, Python 3.11.9 (64-bit).
- **GitHub Remote:** `https://github.com/youssef-bakir/plant-doctor.git`
- **Kaggle Notebook:** `https://www.kaggle.com/code/youssefbakir/plant-doctor-nb1-data-features` (v5 full run complete)

## Completed (Day 1 -> CP1)
- [x] Setup git repo, `.gitignore`, `config.py`, `requirements.txt`, `README.md`, `PROGRESS.md`, `tests/test_app.py`, Python 3.11 `.venv` (`torch==2.5.1+cpu`, `timm==1.0.15`).
- [x] Verified datasets and licenses: PlantVillage (`abdallahalidev/plantvillage-dataset`, `color/` only), PlantWild v1 (`uqtwei2/PlantWild`, 18,542 images / 89 classes), PlantDoc (`abdulhasibuddin/plant-doc-dataset`, 2,552 external test images), Natural Images (`prasunroy/natural-images`, 6 non-plant classes).
- [x] Tested `notebooks/1_data_and_features.ipynb` locally (`nbconvert` offline SMOKE) and on Kaggle 2x T4 GPU (`SMOKE = True` v1/v2/v3, then `SMOKE = False` v5).
- [x] Real Kaggle Full Run (`v5`, 53.4 min total, 12.19 img/s across 34,962 images):
  - Listed 35,621 images (`plantwild`: 18,542 matched 18,542/18,542 splits, `plantvillage`: 11,227, `plantdoc`: 2,552, `natural_images`: 3,300); 160 raw labels mapped explicitly (0 auto-mapped).
  - dHash 8x8 grouped 33,941 unique groups (`413` cross-source duplicate groups isolated; 0 leakage across splits).
  - Final product dataset: **72 classes** (71 `crop___disease` + `unknown`): `train` 22,591 (`8,910` lab + `11,046` wild + `2,635` non_plant), `val` 3,159 (`1,116` lab + `1,715` wild + `328` non_plant), `test_lab` 1,112, `test_wild` 3,798 (`3,466` wild + `332` non_plant), `test_external` 2,552.
  - Egyptian crops (11/15 supported, 4 below 100 train images -> `unknown`): supported (`citrus`, `cucumber`, `eggplant`, `grape`, `maize`, `pepper`, `potato`, `rice`, `squash`, `strawberry`, `tomato`); insufficient (`cotton`, `mango`, `onion`, `wheat`).
  - Downloaded outputs into `data/` (`features.npz` 289.70 MB, `meta.csv` 9.16 MB, `class_table.csv`) and `models/` (`class_names.json`, `check_features.npz` 3.68 MB, `versions.json`, `thumbnails/` with 5,760 images).
- [x] `pytest` passes (`3 passed`).

## Key Decisions (Day 1)
- **Skip PlantSeg (optional):** PlantWild v1 + PlantVillage + PlantDoc + Natural Images cover all requirements within the <=90 min Kaggle GPU limit.
- **Cross-source domain isolation:** Lab (`plantvillage`) images sharing a dHash group with `test_wild` (`plantwild`) or `test_external` (`plantdoc`) are marked `excluded_overlap` so test sets stay 100% domain-pure with 0 leakage.
- **Preserve `raw_label` & `pw_official_split`:** Kept all PlantWild images in `features.npz` (`keep_for_pw_bench=True`) so Notebook 2 can evaluate the protocol-identical 89-class PlantWild SOTA benchmark.
