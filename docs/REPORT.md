# Plant Doctor — Technical Report (Working Draft, CP5)

## Pesticide Guidance Coverage & Classes Without Chemical Advice (Spec 8.2)

- **Covered with cited active ingredients (`47` disease/pest classes):** All supported Egyptian and general disease/pest classes with verified UC IPM or FAO active-ingredient references. Every entry has `reviewed: false`, `"Informational only"` notice, `"Follow the label"` unless source-specific, and safety lines (PPE, PHI, label rate, away from children/water).
- **Egypt APC Bans Respected:** `chlorpyrifos` (cancelled Dec 2023), `carbendazim` (banned Jul 2011), and `paraquat` (not registered/banned) are strictly excluded.

### Classes Without Chemical Guidance (Cultural / Vector / Engineer Advice Only)

1. **Viral Diseases (`4` classes — chemicals do not cure viruses; vector/hygiene control only):**
   - `apple___mosaic_virus`
   - `squash___zucchini_yellow_mosaic_virus`
   - `tomato___mosaic_virus`
   - `tomato___yellow_leaf_curl_virus`
2. **Non-Curative / Generic / Trunk / Soil-Borne Diseases (`7` classes):**
   - `banana___panama_disease` (soil-borne Fusarium wilt; carbendazim banned in Egypt APC; quarantine & clean suckers only)
   - `citrus___huanglongbing` (no chemical cure; clean trees & Asian citrus psyllid vector control)
   - `cotton___diseased_leaf` (generic label without specific pathogen; ask an engineer)
   - `cotton___diseased_plant` (generic label without specific pathogen; ask an engineer)
   - `cucumber___bacterial_wilt` (xylem bacteria; rogueing & cucumber beetle vector control)
   - `grape___esca_black_measles` (woody trunk disease; sanitation/pruning only)
   - `maize___smut` (fungicides ineffective on galls; resistant hybrids & sanitation)
3. **Healthy & Unknown (`26` classes):** All `25` `___healthy` / `___healthy_plant` classes and `unknown`.

## Soil Crop Advisor (`notebooks/3_soil_model.ipynb`, Spec 8.1)

- **Dataset:** `atharvaingle/crop-recommendation-dataset` (Apache-2.0), filtered to **13 Egypt-relevant crops**: `apple`, `banana`, `chickpea`, `cotton`, `grapes`, `lentil`, `maize`, `mango`, `muskmelon`, `orange`, `pomegranate`, `rice`, `watermelon`.
- **Missing Priority Egyptian Crops:** `wheat`, `tomato`, `potato`, `cucumber`, `pepper`, `eggplant`, `onion`, `squash`, `strawberry`.
- **5-Fold Stratified CV Results (Selection Rule: highest CV Macro-F1):**
  - `RandomForest`: **CV Accuracy = 0.9992**, **CV Macro-F1 = 0.9992** (Winner)
  - `LogisticRegression`: CV Accuracy = 0.9985, CV Macro-F1 = 0.9985
  - `GradientBoosting`: CV Accuracy = 0.9985, CV Macro-F1 = 0.9985
- **Honest Limitation:** ~99.9% CV accuracy reflects clean synthetic/curated feature clusters, NOT real-world Egyptian field accuracy. Inputs are N/P/K (`mg/kg` / `ppm`), temperature (`°C`), humidity (`%`), `pH`, and annual water supply incl. irrigation (`mm`). Results are estimates requiring a lab soil test.
