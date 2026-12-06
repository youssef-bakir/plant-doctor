# Plant Doctor — Viva Q&A and One-Page Cheat Sheet

## One-Page Cheat Sheet (8 Key Final Numbers)
*Deployed Model: `DINOv2-L-448 + DINOv2-L-224 + CLIP-L` (3072-dim) + `MLP(512,ep=24,T=0.85)` trained on `train` only (`USE_FAST_CPU_BACKBONES=False`).*

1. **Dataset Scale:** `38,611` product images across `90` classes (`40,361` total after dHash dedup).
2. **In-the-Wild Closed-Set (`test_wild_closed`, `n=3,915`):** **82.61% Top-1** (Macro-F1 `82.04%`, Crop Acc `92.59%`).
3. **Unseen External Field (`test_external` / PlantDoc, `n=2,552`):** **71.00% Top-1** (Top-3 `92.01%`).
4. **Controlled Lab (`test_lab` / PlantVillage, `n=1,112`):** **99.37% Top-1** (presented as easy controlled baseline).
5. **Wild-Only Conformal (`alpha=0.10`, `n_cal=1,133`):** **92.63% coverage** on `test_wild` at **1.50** avg set size.
6. **Wild-Only Pesticide Gate (`conf >= 0.74` + single-class conformal):** **93.17% strict precision** on `test_wild` (`32.40%` share).
7. **PlantWild 89-Class Official Benchmark (5 seeds):** **80.79% ± 0.07% Top-1** (beats Fusion3 `80.23% ± 0.41%` by `+0.56` pts).
8. **Laptop CPU Latency (`i9-13900H`):** **9.05s / photo** (<= 15s demo limit; fast switch `2.55s`).

---

## Viva Questions & Answers (42 Questions)

### Section A: Data, Deduplication & Leakage (Q1–Q10)
1. **Why not train on PlantVillage only?** PlantVillage has plain lab backgrounds (`99.37%` Top-1) and collapses on real field photos; mixing in-the-wild PlantWild photos is essential for field robustness (`82.61%` `test_wild_closed`).
2. **Why is PlantDoc kept strictly as `test_external`?** To measure true out-of-distribution generalization on a dataset source never seen during training, calibration, or threshold tuning (`71.00%` Top-1).
3. **How did you prevent near-duplicate leakage across datasets?** An 8x8 perceptual `dHash` (`Hamming distance <= 4`) across all sources assigns shared `group_id`s, and splits are done at the `group_id` level.
4. **Did you find any PlantDoc duplicates against PlantWild/PlantVillage?** Yes; `dHash` flagged near-duplicates and removed overlapping copies from `excluded_overlap` so `test_external` has zero `group_id` overlap with `train`/`val`.
5. **Why cap PlantVillage at 300 images per class?** PlantVillage contains many near-identical studio shots of the same leaf; capping prevents lab images from dominating class priors.
6. **Why drop classes with fewer than 100 training images (150 for wheat)?** Too few examples yield unstable classifiers and unreliable per-class recall estimates; sparse classes are merged into `unknown` or dropped cleanly.
7. **What goes into the `unknown` class?** Non-plant photos from `natural_images` (6 classes) plus unsupported other-plant classes capped at 12 images per original class.
8. **Why are Cotton and Wheat tagged `single_source`?** Both come from single Kaggle CC0 datasets (`janmejaybhoi/cotton-disease-dataset` and `kushagra3204/wheat-plant-diseases`), so same-camera/same-domain test photos (`85.58%`) may look more optimistic than multi-source field photos.
9. **Were any Cotton or Wheat images inside `unknown` before merging?** We verified `0` cotton/wheat rows existed in `unknown`, and `merge_cotton_wheat.py` explicitly removes any matching rows if present.
10. **How did you split `val` into `val_select` and `val_cal`?** Stratified by `group_id` (`50/50`: `1,847` `val_select`, `1,861` `val_cal`) so model selection and conformal calibration never share near-duplicates.

### Section B: AI Architecture & Training (Q11–Q20)
11. **Why frozen foundation backbones instead of fine-tuning ResNet/EfficientNet?** Frozen `DINOv2-L` + `CLIP-L` capture rich semantic and texture features from pretraining, beating fine-tuned `EfficientNet-B0` (~61-63%) by ~20 points with cheap linear/MLP heads.
12. **Why use both `DINOv2-L` at 448px and 224px plus `CLIP-L` at 224px?** `448px` preserves small lesion spots (Septoria, early blight), `224px` captures global leaf context, and `CLIP-L` adds complementary semantic representations (`3072`-dim total).
13. **What is flip averaging and why do `app/ai.py` and Notebook 1 both do it?** Averaging embeddings of the image and its horizontal flip improves invariance and guarantees `> 0.99` cosine parity (`check_features.npz`) between Kaggle GPU and local CPU.
14. **How is the deployed `MLP(512,ep=24,T=0.85)` trained?** Strictly on `train` (`lr=1.5e-3`, `weight_decay=1e-3`, `dropout=0.35`, `CosineAnnealingLR`, `label_smoothing=0.05`); best epoch chosen on `val_select` Macro-F1; scalar temperature `T=0.85` fit on `val_select`.
15. **Was any test split used to train, tune, or calibrate?** No. `test_lab`, `test_wild`, and `test_external` are evaluated once at the end.
16. **Why does temperature scaling (`T=0.85`) not change Top-1 accuracy?** Dividing logits by a positive scalar preserves argmax ordering while calibrating softmax probabilities for conformal and confidence thresholds.
17. **Why serialize MLP weights as NumPy arrays inside `head.joblib`?** Pure NumPy forward pass in `app/ai.py` avoids fragile PyTorch class-pickle dependencies across environments.
18. **How do you guarantee swapping models never breaks class names?** Both `app/ai.py` and `/api/labels` load `models/class_names.json` dynamically (`90` classes).
19. **Why is CPU inference 9.05s and how do you handle slower laptops?** Running 3 large ViT models with flip averaging takes `9.05s` on i9-13900H (`<= 15s` demo limit); setting `USE_FAST_CPU_BACKBONES=True` switches to `dinov2_l_224 + clip_l_224` (`2.55s`).
20. **How does the "Similar Reference Photos" feature work?** Cosine kNN over `neighbors.npz` (L2-normalized train embeddings for `128px` thumbnails in `models/thumbnails/`) returns the 3 closest reference leaves.

### Section C: Safety Gates, Conformal Prediction & Benchmark (Q21–Q30)
21. **How does split conformal prediction work in ~20 lines?** On wild `val_cal` (`n=1,133`), compute `score = 1 - P(true_class)`, take the `(n+1)*(1-alpha)/n` quantile `q_hat = 0.9611`, and at inference include every class with `P >= 1 - q_hat = 0.0389`.
22. **Why calibrate conformal on wild-only `val_cal` instead of lab+wild?** Lab images have ~99% confidence, which artificially lowers `q_hat` and breaks the 90% coverage guarantee on real field photos.
23. **When does the 90% conformal guarantee hold?** Only when the uploaded photo is exchangeable with (resembles) the wild calibration photos (`92.63%` on `test_wild` vs. `86.64%` on unseen `test_external`).
24. **What is the Healthy-Answer Guard?** If top prediction is `___healthy` with confidence `< 0.85`, status becomes `uncertain_healthy` ("no clear symptoms — check again or ask an engineer") to avoid false reassurance on early disease.
25. **How does the Unknown Gate reject non-plant photos?** Rejects if top class is `unknown` or `max(P_known) < 0.30` (`val_select` unknown AUC `0.9786`).
26. **How does the Pesticide Gate work?** Confidence cutoff `0.74` was chosen on wild-only validation (`>= 90%` precision). Because `test_external` precision is `72.81%` (`< 85%`), the app enforces single-class conformal set (`93.17%` on `test_wild`) and shows "Ask an engineer".
27. **What happens for blurry or tiny photos?** Images `< 64px` or with Laplacian variance `< 25.0` are rejected before running ViT backbones (`too_small` / `blurry`).
28. **How do your PlantWild 89-class results compare to the 2026 paper?** Over 5 seeds (`[42..46]`), we achieve **80.79% ± 0.07% Top-1 / 78.08% ± 0.05% Macro-F1**, beating `Fusion3` (`80.23% ± 0.41%`, Frontiers 2026 p. 11 Table 9) by `+0.56` pts (`> 1 std`) and MVPDR (`76.18%`, p. 5 Table 2 footnote).
29. **What are the exact protocol differences vs. Frontiers 2026?** Our official test has `3,577` images vs. `3,677` (`100` dHash near-duplicates removed), and we use `DINOv2-L (448+224) + CLIP-L` instead of `DINOv2-L + DINOv3-L + CLIP-L`.
30. **Why report `test_wild_closed` separately from `test_wild`?** `test_wild_closed` (`82.61%`) measures 84-class disease accuracy without `unknown`, while `test_wild` (`83.22%`) includes open-set `unknown` rejection.

### Section D: Pesticides, Soil Advisor, Architecture & Security (Q31–Q42)
31. **Why do viral classes and `cotton___diseased_*` have no chemical guidance?** Chemicals cannot cure plant viruses (only sanitation/vector control), and generic `diseased_leaf`/`diseased_plant` labels lack a specific pathogen—so only cultural advice and "Ask an engineer" are shown.
32. **How did you ensure no banned pesticides in Egypt are recommended?** Checked Egypt APC cancellations (`chlorpyrifos`, `carbendazim`, `paraquat` excluded), cited UC IPM / FAO URLs for all `47` covered classes, marked `reviewed: false`, and added an Egypt local-registration warning in the UI.
33. **Why does the Soil Advisor warn about 99.92% CV accuracy?** `Crop_recommendation.csv` is **very clean, origin unclear**, and omits 9 staple Egyptian crops (`wheat`, `tomato`, `potato`, etc.), so 5-fold CV does not reflect noisy Egyptian field soils.
34. **Why show "annual water supply incl. irrigation (mm)" instead of "rainfall"?** Egypt relies on Nile/groundwater irrigation rather than rain-fed agriculture.
35. **Why use `sqlite3` with parameterized queries instead of an ORM?** Standard-library `sqlite3` has zero dependencies, prevents SQL injection via `?` placeholders, and `PRAGMA table_info` + `schema_meta` handles migrations cleanly.
36. **How are passwords and sessions secured?** `argon2-cffi` (Argon2id) password hashing, `itsdangerous` signed `HttpOnly` + `SameSite=Lax` cookies, and 5-failure / 15-minute `username+IP` login throttling.
37. **How is CSRF prevented without hidden form tokens?** Every state-changing `/api/*` route requires the custom header `X-Requested-With: fetch`, which browsers block across origins without CORS preflight.
38. **How are farmer leaf photos protected?** Stored ONLY after explicit consent, re-encoded through Pillow as JPEG to strip EXIF/GPS metadata, and served exclusively via `/api/consults/{id}/image` after verifying farmer ownership or approved-engineer role.
39. **How does engineer approval work?** Engineers register on `/register.html` with credentials and an optional/required ID card photo as `pending` (blocked from engineer routes with `403`). An `admin` (first promoted via `.\.venv\Scripts\python.exe app/db.py make-admin <username>`) inspects the ID card and approves/rejects/deactivates in `/admin.html`, writing `audit_logs` and incrementing `session_version` to end active sessions immediately.
40. **Why 5-second HTTP polling instead of WebSockets?** Polling `GET /api/consults/{id}/messages?after=<id>` is stateless, simple to maintain in FastAPI, and fits asynchronous consultations.
41. **What happens when a farmer deletes their account (`DELETE /api/auth/me`)?** Cascading deletes remove the user, their consultations, messages, and all uploaded JPEG files (avatar, ID card, consultation photos, and chat images) from `uploads/`.
42. **What are the main future improvements?** Multi-source Egyptian Cotton/Wheat collection, Egyptian APC local product-brand mapping, lab-calibrated Egyptian soil datasets, and active retraining from exported `labeled_cases.csv`.
