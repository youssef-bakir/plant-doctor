# What it does: Soil crop recommendation inference and per-input range check.
# Input: Soil inputs (N, P, K, temperature, humidity, ph, rainfall) and models/soil_model.joblib.
# Output: Top-3 recommended crops with probabilities and inside/outside range flags.
# How to run: Imported by app/main.py for POST /api/soil/recommend.

from pathlib import Path
import joblib
import numpy as np
import config

SOIL_STATE = {"loaded": False, "bundle": None}


def ensure_soil_loaded():
    if SOIL_STATE["loaded"]:
        return SOIL_STATE["bundle"]
    path = Path(config.MODELS_DIR) / "soil_model.joblib"
    SOIL_STATE["bundle"] = joblib.load(path)
    SOIL_STATE["loaded"] = True
    return SOIL_STATE["bundle"]


def recommend_crops(inputs):
    bundle = ensure_soil_loaded()
    features = bundle["features"]
    row = np.array([[float(inputs[f]) for f in features]], dtype=np.float32)
    probs = bundle["model"].predict_proba(row)[0]
    crops = bundle["crops"]
    top_idx = np.argsort(-probs)[:3]
    top3 = []
    for idx in top_idx:
        crop = str(crops[int(idx)])
        ranges = bundle["ranges"][crop]
        checks = []
        for f in features:
            val = float(inputs[f])
            lo, hi = float(ranges[f]["p05"]), float(ranges[f]["p95"])
            checks.append({
                "feature": f,
                "value": val,
                "p05": lo,
                "p95": hi,
                "status": "inside" if lo <= val <= hi else "outside",
            })
        top3.append({"crop": crop, "probability": round(float(probs[int(idx)]), 4), "checks": checks})
    return {
        "winner_model": bundle["winner_name"],
        "top3": top3,
        "missing_egyptian_crops": bundle.get("missing_egyptian_crops", []),
    }
