# Plant Doctor AI: Bilingual Leaf Diagnosis, Conformal Safety Gates, Soil Advisor, and Farmer-Engineer Consultation Platform

## Abstract
Plant Doctor is a bilingual (Arabic RTL / English LTR) agricultural decision-support web application designed for Egyptian smallholder farmers and agricultural engineers. Rather than fine-tuning a brittle end-to-end convolutional network, the system extracts frozen multi-scale representations (`DINOv2 ViT-L/14` at 448px and 224px plus `CLIP ViT-L/14` at 224px, 3072 dimensions total with horizontal-flip averaging) and trains a lightweight regularized MLP head (`MLP(512,ep=24,T=0.85)`) strictly on the deduplicated training split (`38,611` product images across `90` classes, `40,361` total after dHash deduplication). To prevent overconfident field errors, the pipeline pairs wild-only split conformal prediction (`alpha=0.10`, `q_hat=0.9611`, `prob_cutoff=0.0389`), a healthy-answer guard (`< 0.85`), an open-set `unknown` gate (`AUC = 0.9786`), and a strict wild-calibrated pesticide confidence cutoff (`0.74`). On the `3,915`-image closed-set `test_wild_closed` benchmark (`84` classes), the deployed model achieves **82.61% Top-1**, **94.69% Top-3**, **82.04% Macro-F1**, and **92.59% crop accuracy**, while reaching **80.79% ± 0.07% Top-1** across 5 seeds on the `89`-class PlantWild official test split. A Random Forest soil advisor (`13` Egypt-relevant crops), cited active-ingredient guidance (`47` disease classes), and an authenticated farmer-engineer-admin consultation workflow complete the platform.

## 1. Introduction
Automated plant disease diagnosis often fails when models trained on controlled laboratory images (plain backgrounds, uniform lighting) are deployed on real smartphone photos from fields. Furthermore, unconstrained classifiers force every image—including blurry shots, unsupported crops, or non-plant objects—into a closed disease label and may encourage unsafe pesticide spraying. Plant Doctor addresses these failure modes through: (1) frozen foundation vision features evaluated separately across lab (`test_lab`), in-the-wild (`test_wild`), and unseen external field (`test_external` / PlantDoc) domains; (2) explicit statistical uncertainty sets (wild-only conformal prediction) and conservative safety gates; and (3) a human-in-the-loop consultation workflow where pending agricultural engineers are verified by an administrator (`audit_logs`) before reviewing farmer cases.

## 2. Related Work
- **Controlled vs. Field Datasets:** Mohanty et al. (2016) introduced *PlantVillage* (`54,306` lab-stage leaf images), demonstrating >99% accuracy under controlled backgrounds but sharp degradation in field photos. Singh et al. (2020) introduced *PlantDoc* (`2,598` real-world field images) specifically to expose this domain gap.
- **In-the-Wild Plant Benchmarks & Foundation Models:** Wei et al. (2024a) introduced *PlantWild* (`89` classes) with the MVPDR baseline (**76.18%** Top-1, cited in El Karch et al., 2026, p. 5, Table 2 footnote; reproduced under unified protocol at **72.27% ± 0.42%**, p. 11, Sec. 4.6.6). Recently, El Karch et al. (2026, *Frontiers in Plant Science*, DOI `10.3389/fpls.2026.1860665`) showed that fusing frozen foundation backbones (`DINOv2-L + DINOv3-L + CLIP-L`, `Fusion3`) reaches **80.23% ± 0.41% Top-1 / 77.48% ± 0.45% Macro-F1** across 5 seeds (p. 11, Table 9), outperforming `DINOv2-L + CLIP-L` (**79.66% ± 0.30%**, p. 11, Table 9).
- **Commercial Comparison Context:** Commercial apps such as *Plantix* offer wide crop coverage via proprietary mobile pipelines, whereas Plant Doctor prioritizes transparent academic benchmarking, open-set rejection, statistical set guarantees, and local Egyptian crop/pesticide safety constraints.
- **Uncertainty Quantification:** Angelopoulos & Bates (2021) formalized split conformal prediction, providing finite-sample coverage guarantees (`>= 1 - alpha`) when test inputs are exchangeable with calibration data.

## 3. Method
1. **Data Curation & Leakage Prevention:** Collected `PlantVillage` (original `color/` only, capped at 300/class), `PlantWild` (in-the-wild, official test preserved), `PlantDoc` (strictly `test_external`), `natural_images` (non-plant `unknown`), plus `Cotton` (`janmejaybhoi/cotton-disease-dataset`, CC0) and `Wheat` (`kushagra3204/wheat-plant-diseases`, CC0, classes `>= 150` images, capped at 300/class, tagged `single_source`). An 8x8 perceptual `dHash` (`threshold <= 4`) grouped near-duplicates across all sources so no group ever crosses `train`/`val`/`test`.
2. **Feature Extraction & Deployed Head:** Images are resized and averaged with their horizontal flip (`fp16` on Kaggle GPU, reproduced in `fp32` locally in `app/ai.py` with `> 0.99` cosine parity) using `vit_large_patch14_dinov2.lvd142m` (`448` and `224`) and `vit_large_patch14_clip_224.openai` (`224`), L2-normalized per block and concatenated (`3072`-dim). The deployed head (`MLP(512,ep=24,T=0.85)`) is trained **strictly on `train`** (`lr=1.5e-3`, `weight_decay=1e-3`, `dropout=0.35`, `CosineAnnealingLR`, `label_smoothing=0.05`, checkpoint selected by `val_select` Macro-F1, scalar temperature `T=0.85` fit on `val_select`). No test data is ever used for training, checkpointing, calibration, or threshold selection. On this laptop's CPU (`i9-13900H`), inference averages **9.048s/photo** (`<= 15s` demo limit); an optional fast 2-backbone switch (`USE_FAST_CPU_BACKBONES=True`, `dinov2_l_224 + clip_l_224`) runs in **2.551s/photo**.
3. **Safety Gates (Wild-Only Calibrated):**
   - *Image Quality:* Minimum side `>= 64px` and Laplacian variance `>= 25.0` (blur filter).
   - *Unknown Gate:* Rejects `unknown` top class or `max(P_known) < 0.30` (`val_select` AUC `0.9786`, balanced acc `0.9461`).
   - *Healthy Guard:* If top label ends with `___healthy` and confidence `< 0.85`, returns `uncertain_healthy`.
   - *Conformal Prediction:* Calibrated on **wild-only** `val_cal` (`n=1,133`, `alpha=0.10`), yielding `q_hat=0.9611` (`prob_cutoff=0.0389`). Coverage holds only when input photos resemble the wild calibration distribution.
   - *Pesticide Gate:* Confidence threshold `0.74` chosen on wild-only validation (`prec >= 90%`). Because `test_external` pesticide precision is `72.81%` (`< 85%`), `ask_engineer_external_flag=True` requires a single-class conformal set and prompts "Ask an engineer".
4. **Platform & Security:** Plain `sqlite3` (`PRAGMA table_info` schema migration, `schema_version=2`), `argon2-cffi` passwords, `itsdangerous` `HttpOnly`/`SameSite=Lax` cookies, 5-failure/15-min login throttling, `X-Requested-With: fetch` CSRF header, Pillow EXIF/GPS stripping on upload, 5-second HTTP polling chat, and in-site `admin` approval (`audit_logs` + `session_version` invalidation).

## 4. Experiments & Results

### 4.1 Product Evaluation Across Splits (Deployed 3-Backbone Model, `90` Classes)

| Split | Images | Classes | Top-1 | Top-3 | Macro-F1 | Crop Acc | Conformal Cov | Avg Set Size | Pest Prec (Strict) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `val_select` | 1,847 | 90 | 0.8993 | 0.9691 | 0.8897 | 0.9496 | 0.9524 | 1.37 | 0.9415 (0.9676) |
| `val_cal` | 1,861 | 90 | 0.8839 | 0.9575 | 0.8804 | 0.9447 | 0.9398 | 1.37 | 0.9310 (0.9567) |
| `test_lab` *(controlled)* | 1,112 | 38 | 0.9937 | 1.0000 | 0.9938 | 1.0000 | 0.9991 | 1.06 | 0.9960 (0.9986) |
| `test_wild` *(open-set)* | 4,339 | 85 | 0.8322 | 0.9470 | 0.8172 | 0.9223 | 0.9263 | 1.50 | 0.8909 (0.9317) |
| `test_wild_closed` *(no unknown)* | 3,915 | 84 | 0.8261 | 0.9469 | 0.8204 | 0.9259 | 0.9257 | 1.53 | 0.8955 (0.9344) |
| `test_external` *(PlantDoc)* | 2,552 | 27 | 0.7100 | 0.9201 | 0.7455 | 0.8954 | 0.8664 | 1.83 | 0.7281 (0.7830) |
| `test_wild_single_source` *(Cotton+Wheat)* | 541 | 18 | 0.8558 | 0.9649 | 0.8642 | 0.9760 | 0.9630 | 1.40 | 0.9614 (0.9859) |

### 4.2 PlantWild 89-Class Official-Split Benchmark (5 Seeds `[42..46]`)

| Method / Paper | Top-1 | Macro-F1 | Reference & Protocol Notes |
| --- | --- | --- | --- |
| Wei et al. (2024a) MVPDR | 76.18% | - | Frontiers 2026 p. 5, Table 2 footnote (repro: `72.27% ± 0.42%`, p. 11 Sec. 4.6.6) |
| `DINOv2-L hybrid` (El Karch et al., 2026) | 77.56% ± 0.08% | 74.82% ± 0.10% | p. 11, Table 9 (5-seed; 1-seed `77.67% / 74.98%`, p. 5, Table 2) |
| `DINOv2-L + CLIP-L` (El Karch et al., 2026) | 79.66% ± 0.30% | 76.93% ± 0.41% | p. 11, Table 9 (5-seed; 1-seed `79.87% / 77.30%`, p. 6, Table 3) |
| `Fusion3` (El Karch et al., 2026) | 80.23% ± 0.41% | 77.48% ± 0.45% | p. 11, Table 9 (5-seed; 1-seed `80.17% / 77.49%`, p. 6, Table 3) |
| **Ours (`DINOv2-L 448+224 + CLIP-L`)** | **80.79% ± 0.07%** | **78.08% ± 0.05%** | **Beats Fusion3 by >1 std (+0.56 pts)**; test `3,577` vs `3,677` (`100` dHash dupes removed); no DINOv3 |

### 4.3 Soil Crop Advisor (`notebooks/3_soil_model.ipynb`, 5-Fold Stratified CV)
- **Dataset:** `atharvaingle/crop-recommendation-dataset` (Apache-2.0), filtered to **13 Egypt-relevant crops** (`apple`, `banana`, `chickpea`, `cotton`, `grapes`, `lentil`, `maize`, `mango`, `muskmelon`, `orange`, `pomegranate`, `rice`, `watermelon`). Missing priority Egyptian crops: `wheat`, `tomato`, `potato`, `cucumber`, `pepper`, `eggplant`, `onion`, `squash`, `strawberry`.
- **CV Results (Selection Rule: highest CV Macro-F1):** `RandomForest` = **0.9992** (Winner) vs. `LogisticRegression` = 0.9985 vs. `GradientBoosting` = 0.9985.
- **Honest Caveat:** This soil dataset is **very clean, origin unclear**, so ~99.9% CV accuracy is **not** real-world Egyptian field accuracy; outputs are estimates requiring a lab soil test.

## 5. Pesticide Guidance Table & Uncovered Classes (Spec 8.2)
All `47` covered disease/pest classes carry `reviewed: false`, `"Informational only"`, an **Egypt registration warning** (verify local Egyptian APC registration before purchase/use), and standard safety lines (PPE, PHI, label rate, away from children/water). Egypt APC banned ingredients (`chlorpyrifos`, `carbendazim`, `paraquat`) are strictly excluded.

| Class | Active Ingredients | Dose | Recognized Source URL |
| --- | --- | --- | --- |
| `apple___apple_scab` | Fixed copper, Myclobutanil | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `apple___black_rot` | Captan, Myclobutanil | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `apple___cedar_apple_rust` | Myclobutanil, Sulfur | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `bean___rust` | Azoxystrobin, Chlorothalonil | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `cherry___powdery_mildew` | Wettable sulfur, Myclobutanil | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `cherry___spot` | Captan, Chlorothalonil | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `citrus___canker` | Copper hydroxide / Fixed copper | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `coffee___leaf_rust` | Copper hydroxide, Tebuconazole | Follow the label | FAO Plant Production & Protection (https://www.fao.org/); FAO Plant Production & Protection (https://www.fao.org/) |
| `cucumber___angular_leaf_spot` | Copper hydroxide / Fixed copper | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `cucumber___powdery_mildew` | Wettable sulfur, Azoxystrobin | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `garlic___blight` | Azoxystrobin, Chlorothalonil | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `garlic___rust` | Tebuconazole, Azoxystrobin | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `grape___black_rot` | Captan, Myclobutanil | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `grape___downy_mildew` | Copper hydroxide / Bordeaux mixture, Cymoxanil | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `grape___leaf_blight` | Fixed copper, Captan | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `maize___common_rust` | Azoxystrobin, Propiconazole | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `maize___gray_leaf_spot` | Azoxystrobin, Propiconazole | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `maize___northern_leaf_blight` | Azoxystrobin, Propiconazole | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `peach___bacterial_spot` | Copper hydroxide (dormant/early) | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `peach___curl` | Fixed copper / Bordeaux mixture (dormant) | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `pepper___bacterial_spot` | Copper hydroxide | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `potato___early_blight` | Chlorothalonil, Azoxystrobin | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `potato___late_blight` | Copper hydroxide, Cymoxanil, Mandipropamid | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `rice___blast` | Tricyclazole, Azoxystrobin | Follow the label | FAO Plant Production & Protection (https://www.fao.org/); FAO Plant Production & Protection (https://www.fao.org/) |
| `rice___sheath_blight` | Azoxystrobin + Difenoconazole, Flutolanil | Follow the label | FAO Plant Production & Protection (https://www.fao.org/); FAO Plant Production & Protection (https://www.fao.org/) |
| `squash___powdery_mildew` | Wettable sulfur, Bacillus subtilis | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `strawberry___leaf_scorch` | Captan, Difenoconazole | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `tomato___bacterial_spot` | Copper hydroxide, Bacillus amyloliquefaciens | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `tomato___early_blight` | Chlorothalonil, Azoxystrobin + Difenoconazole | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `tomato___late_blight` | Cymoxanil, Mandipropamid, Fixed copper | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `tomato___leaf_mold` | Chlorothalonil, Fixed copper | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `tomato___septoria_leaf_spot` | Chlorothalonil, Fixed copper | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `tomato___spider_mites` | Abamectin, Wettable sulfur | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `tomato___target_spot` | Chlorothalonil, Azoxystrobin | Follow the label | UC IPM (University of California) (https://ipm.ucanr.edu/); UC IPM (University of California) (https://ipm.ucanr.edu/) |
| `wheat___aphid` | Acetamiprid, Flonicamid | Follow the label | FAO Plant Production & Protection (https://www.fao.org/); FAO Plant Production & Protection (https://www.fao.org/) |
| `wheat___black_rust` | Tebuconazole, Propiconazole | Follow the label | FAO Plant Production & Protection (https://www.fao.org/); FAO Plant Production & Protection (https://www.fao.org/) |
| `wheat___blast` | Azoxystrobin + Tebuconazole | Follow the label | FAO Plant Production & Protection (https://www.fao.org/) |
| `wheat___brown_rust` | Tebuconazole, Azoxystrobin | Follow the label | FAO Plant Production & Protection (https://www.fao.org/); FAO Plant Production & Protection (https://www.fao.org/) |
| `wheat___fusarium_head_blight` | Prothioconazole, Tebuconazole | Follow the label | FAO Plant Production & Protection (https://www.fao.org/); FAO Plant Production & Protection (https://www.fao.org/) |
| `wheat___leaf_blight` | Propiconazole, Azoxystrobin | Follow the label | FAO Plant Production & Protection (https://www.fao.org/); FAO Plant Production & Protection (https://www.fao.org/) |
| `wheat___mite` | Abamectin, Wettable sulfur | Follow the label | FAO Plant Production & Protection (https://www.fao.org/); FAO Plant Production & Protection (https://www.fao.org/) |
| `wheat___powdery_mildew` | Tebuconazole, Fluxapyroxad | Follow the label | FAO Plant Production & Protection (https://www.fao.org/); FAO Plant Production & Protection (https://www.fao.org/) |
| `wheat___septoria_leaf_blotch` | Prothioconazole, Difenoconazole | Follow the label | FAO Plant Production & Protection (https://www.fao.org/); FAO Plant Production & Protection (https://www.fao.org/) |
| `wheat___smut` | Difenoconazole (seed treatment), Tebuconazole (seed treatment) | Follow the label | FAO Plant Production & Protection (https://www.fao.org/); FAO Plant Production & Protection (https://www.fao.org/) |
| `wheat___stem_fly` | Thiamethoxam (seed treatment) | Follow the label | FAO Plant Production & Protection (https://www.fao.org/) |
| `wheat___tan_spot` | Propiconazole, Azoxystrobin | Follow the label | FAO Plant Production & Protection (https://www.fao.org/); FAO Plant Production & Protection (https://www.fao.org/) |
| `wheat___yellow_rust` | Tebuconazole, Propiconazole | Follow the label | FAO Plant Production & Protection (https://www.fao.org/); FAO Plant Production & Protection (https://www.fao.org/) |

### Classes Without Chemical Guidance (Cultural / Vector / Engineer Advice Only)
1. **Viral Diseases (`4` classes):**
- `apple___mosaic_virus`: viral disease; chemicals do not cure viruses (sanitation + vector control only).
- `squash___zucchini_yellow_mosaic_virus`: viral disease; chemicals do not cure viruses (sanitation + vector control only).
- `tomato___mosaic_virus`: viral disease; chemicals do not cure viruses (sanitation + vector control only).
- `tomato___yellow_leaf_curl_virus`: viral disease; chemicals do not cure viruses (sanitation + vector control only).
2. **Non-Curative / Generic / Trunk / Soil-Borne Diseases (`7` classes):**
- `banana___panama_disease`: No curative chemical spray; carbendazim is banned in Egypt APC. Use quarantine and clean suckers.
- `citrus___huanglongbing`: No chemical cure for HLB; focus on certified clean trees and Asian citrus psyllid vector control.
- `cotton___diseased_leaf`: Generic disease label without a specific pathogen; ask an engineer before applying any chemical.
- `cotton___diseased_plant`: Generic disease label without a specific pathogen; ask an engineer before applying any chemical.
- `cucumber___bacterial_wilt`: Xylem-blocking bacteria cannot be cured by foliar sprays; remove wilted vines and control cucumber beetles.
- `grape___esca_black_measles`: Woody trunk disease with no curative foliar spray; prune dead wood and protect pruning wounds.
- `maize___smut`: Fungicides are ineffective against smut galls; use resistant hybrids and remove galls before spores burst.
3. **Healthy & Unknown (`26` classes):** All `25` `___healthy` / `___healthy_plant` classes and `unknown`.

## 6. Limitations & Conclusion
Key limitations include: (1) `single_source` inflation risk on Cotton and Wheat (`85.58%` within-dataset test accuracy may drop on unseen farms); (2) domain shift on `test_external` (`71.00%` Top-1, `72.81%` pesticide precision, `86.64%` conformal coverage vs. `90%` target); (3) unverified local Egyptian APC product-brand registration for international extension active ingredients; and (4) a clean, origin-unclear soil dataset missing 9 staple Egyptian crops. Even with these honest bounds, Plant Doctor demonstrates that frozen foundation vision ensembles paired with wild-calibrated conformal gates and human-in-the-loop engineer review deliver reliable, transparent decision support.

## Post-v1.4 Production & Feature Updates

- **Cloud deployment & performance (`v1.5`):** Deployed on Hugging Face Spaces (Gradio SDK / ZeroGPU Free running FastAPI alongside a minimal `@spaces.GPU` hook) backed by Supabase PostgreSQL and Supabase Storage (`plant-doctor-uploads`), with local SQLite and `uploads/` fallback. Added `GZipMiddleware`, `Cache-Control` headers, iframe-safe `SameSite=None; Secure` cookies, a 25-minute GitHub Actions keep-alive ping, `sessionStorage` caching with a Vanilla JS soft navigation router, and diagnosis photo/result persistence across login redirects.
- **Claim requests, unassign limit & notifications (`SCHEMA_VERSION = 7`):** Added `claim_requests` and `notifications` tables via safe non-destructive auto-migration on both SQLite and PostgreSQL. Approved engineers submit claim requests (`POST /api/consults/{id}/request-claim`, `409` on duplicate), and farmers atomically accept one (`POST /api/consults/{id}/accept-request/{req_id}`). Farmers may change an assigned engineer up to **2 times** per case (`POST /api/consults/{id}/unassign`, `409 SWITCH_LIMIT_REACHED` thereafter), notifying **both sides** on farmer unassign or engineer unclaim. Added a navbar notification bell (8s polling, immediate mark-read on open/click, click-outside/Escape closing), fixed navbar alignment, a polished pending/rejected engineer status card, and a deduplicated icon-composer chat UI.
- **Engineer specialty, governorate & dynamic weather/irrigation advisor:** Added `specialty` (6 agricultural fields) and `governorate` (all 27 Egyptian governorates) on `users`, editable in `profile.html` and shown on farmer request cards and assigned engineer boxes. Added a dedicated `/weather.html` advisor page (plus compact widgets on `/diagnose.html` and `/soil.html`) backed by `GET /api/weather` (Open-Meteo proxy with 15-minute cache, GPS or governorate coordinates) and `GET /api/weather/crops` reading dynamic rule-based thresholds from `app/weather_rules.json` for all **38 unique supported crops** (plus `general` = 39 entries) and 3 soil types (`loamy`, `sandy`, `clay`). Outputs include live spraying status, best 24-hour spraying and irrigation windows, 12-hour and 5-day forecasts, tailored agronomy tips, and a collapsible rules panel displaying the exact thresholds applied (approximate, not site-calibrated).

| Group | Example crops | Ideal temp (°C) | Max spray temp (°C) | Max spray wind (km/h) | Fungal humidity alert | Water need |
|---|---|---:|---:|---:|---:|---|
| Leafy | Lettuce, cabbage, broccoli, cauliflower, celery, basil | 10–24 | 27 | 12 | ≥ 72% | High |
| Fruiting veg | Tomato, pepper, eggplant, cucumber, squash | 16–32 | 30 | 13 | ≥ 72% (Tomato 70%) | Medium |
| Tubers / roots | Potato, garlic, ginger | 12–28 | 29 | 13 | ≥ 70% (Potato 68%) | Medium |
| Cereals / field | Wheat, maize, cotton | 10–32 (Wheat from 8) | 32 | 14–15 | ≥ 78% | Medium |
| High water | Rice, banana | 18–36 | 32 | 14 | ≥ 78% | High |
| Legumes | Bean, chickpea, lentil, soybean | 14–30 | 30 | 14 | ≥ 74% | Low |
| Fruit trees | Apple, grape, mango, citrus, pomegranate, peach, plum, cherry | 12–34 | 31 | 14 | ≥ 75% | Medium (Pomegranate Low) |
| Berries | Strawberry, blueberry, raspberry | 12–26 | 28 | 12 | ≥ 70% | High |
| Melons | Watermelon, muskmelon | 20–36 | 32 | 14 | ≥ 72% | Medium |

Global defaults in `app/weather_rules.json`: avoid spraying when rain ≥ `0.5 mm`, rain probability ≥ `25%`, or temperature `< 12 °C`; delay irrigation when rain ≥ `1.0 mm` or rain probability ≥ `50%`; preferred irrigation hours `05:00–09:00` or `17:00–21:00`; frost alert when temperature ≤ `5 °C` on frost-sensitive crops.
