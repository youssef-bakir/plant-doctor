# What it does: Frozen-backbone vision inference, conformal prediction, safety gates, and kNN neighbors.
# Input: PIL image or raw image bytes, plus artifacts in models/ (loaded once at startup).
# Output: Structured diagnosis dict with codes, probabilities, conformal set, and neighbor thumbnails.
# How to run: Imported by app/main.py or tested via pytest tests/test_app.py.

import io
import json
import os
import time
from pathlib import Path

import joblib
import numpy as np
import timm
import torch
from PIL import Image, ImageOps

import config

# Global runtime state loaded once by load_ai_models() to obey Section 9 (no classes).
STATE = {
    "loaded": False,
    "backbones": {},
    "transforms": {},
    "head": None,
    "class_names": [],
    "conformal": {},
    "unknown": {},
    "neighbors": None,
    "active_backbones": [],
    "ask_engineer_external_flag": False,
    "warmup_seconds": 0.0,
    "knowledge": {},
}


def get_system_summary():
    cpu_count = os.cpu_count() or 1
    ram_gb = None
    try:
        import ctypes
        if os.name == "nt":
            kb = ctypes.c_ulonglong()
            if ctypes.windll.kernel32.GetPhysicallyInstalledSystemMemory(ctypes.byref(kb)):
                ram_gb = round(kb.value / (1024 ** 2), 2)
    except Exception:
        pass
    return {"cpu_threads": cpu_count, "ram_gb": ram_gb}


def load_ai_models(force_backbones=None):
    sys_info = get_system_summary()
    print(f"[AI] System info: CPU threads={sys_info['cpu_threads']}, RAM={sys_info['ram_gb']} GB")

    models_dir = Path(config.MODELS_DIR)
    cls_path = models_dir / "class_names.json"
    # Always read class names dynamically so model swaps never break the app.
    class_names = json.loads(cls_path.read_text(encoding="utf-8"))
    head_bundle = joblib.load(models_dir / "head.joblib")
    conformal = json.loads((models_dir / "conformal.json").read_text(encoding="utf-8"))
    unknown = json.loads((models_dir / "unknown_threshold.json").read_text(encoding="utf-8"))
    mcfg = json.loads((models_dir / "model_config.json").read_text(encoding="utf-8"))
    neigh_npz = np.load(models_dir / "neighbors.npz", allow_pickle=True)

    active = list(force_backbones or mcfg.get("active_backbones") or config.ACTIVE_BACKBONES)
    neigh_dict = {k: neigh_npz[k] for k in neigh_npz.files}
    neighbor_feat_slices = None
    if force_backbones is None and getattr(config, "USE_FAST_CPU_BACKBONES", False) and head_bundle.get("fast_bundle"):
        fb = head_bundle["fast_bundle"]
        active = list(fb["active_backbones"])
        head_bundle = dict(head_bundle)
        head_bundle["artifact"] = fb["artifact"]
        conformal = fb["conformal"]
        # Slice & re-normalize neighbor matrix columns using shared backbones.
        full_bks = list(neigh_npz["active_backbones"]) if "active_backbones" in neigh_npz.files else list(config.ACTIVE_BACKBONES)
        offsets = {}
        cur = 0
        for b in full_bks:
            d = int(config.BACKBONES[b]["dim"])
            offsets[b] = (cur, cur + d)
            cur += d
        common_bks = [b for b in active if b in offsets]
        if not common_bks:
            common_bks = full_bks
        x_full = neigh_dict["X"].astype(np.float32)
        x_sliced = np.hstack([x_full[:, offsets[b][0]:offsets[b][1]] for b in common_bks])
        neigh_dict["X"] = _l2_normalize(x_sliced).astype(np.float16)
        if common_bks != active:
            act_off = {}
            acur = 0
            for b in active:
                d = int(config.BACKBONES[b]["dim"])
                act_off[b] = (acur, acur + d)
                acur += d
            neighbor_feat_slices = [act_off[b] for b in common_bks]

    loaded_models = {}
    loaded_tfms = {}

    for bk in active:
        spec = config.BACKBONES[bk]
        timm_name = spec["timm_name"]
        img_size = int(spec["img_size"])
        m = timm.create_model(timm_name, pretrained=True, num_classes=0, img_size=img_size)
        m.eval()
        dcfg = timm.data.resolve_model_data_config(m)
        dcfg["input_size"] = (3, img_size, img_size)
        loaded_models[bk] = m
        loaded_tfms[bk] = timm.data.create_transform(**dcfg, is_training=False)

    kpath = Path(config.KNOWLEDGE_PATH)
    knowledge = json.loads(kpath.read_text(encoding="utf-8")) if kpath.exists() else {}

    STATE.update({
        "loaded": True,
        "backbones": loaded_models,
        "transforms": loaded_tfms,
        "head": head_bundle,
        "class_names": class_names,
        "conformal": conformal,
        "unknown": unknown,
        "neighbors": neigh_dict,
        "neighbor_feat_slices": neighbor_feat_slices,
        "active_backbones": active,
        "ask_engineer_external_flag": bool(mcfg.get("ask_engineer_external_flag", False)),
        "knowledge": knowledge,
    })

    # Warm up once for MKL/torch JIT, then time a 2nd pass for true per-photo CPU latency.
    dummy = Image.new("RGB", (448, 448), (80, 140, 70))
    extract_backbone_vectors(dummy, active)
    t0 = time.perf_counter()
    extract_backbone_vectors(dummy, active)
    dt = round(time.perf_counter() - t0, 3)
    STATE["warmup_seconds"] = dt
    print(f"[AI] Loaded backbones={active} | classes={len(class_names)} | warmup={dt:.3f}s")
    if dt > config.MAX_INFERENCE_SECONDS:
        print(f"[AI] WARNING: per-photo time {dt:.2f}s > {config.MAX_INFERENCE_SECONDS}s limit; consider FAST_BACKBONES.")
    return STATE


def ensure_loaded():
    if not STATE["loaded"]:
        load_ai_models()


def check_image_quality(pil_img):
    w, h = pil_img.size
    if min(w, h) < config.MIN_IMAGE_SIDE:
        return "too_small", 0.0
    rgb = pil_img.convert("RGB")
    # Measure blur at <= 512px using 3x3 Laplacian variance in pure NumPy.
    probe = rgb.copy()
    probe.thumbnail((512, 512), Image.Resampling.BILINEAR)
    g = np.asarray(probe.convert("L"), dtype=np.float32)
    lap = -4.0 * g[1:-1, 1:-1] + g[:-2, 1:-1] + g[2:, 1:-1] + g[1:-1, :-2] + g[1:-1, 2:]
    lap_var = float(lap.var())
    if float(g.std()) < 3.0 or lap_var < config.BLUR_LAPLACIAN_THRESHOLD:
        return "blurry", lap_var
    return "ok", lap_var


def _l2_normalize(vec):
    n = np.linalg.norm(vec, axis=-1, keepdims=True)
    return vec / np.maximum(n, 1e-8)


def extract_backbone_vectors(pil_img, backbone_keys=None):
    # Ensure keys are loaded if caller asks for a custom list (e.g. test checking all 4 backbones).
    keys = list(backbone_keys or STATE["active_backbones"])
    for bk in keys:
        if bk not in STATE["backbones"]:
            spec = config.BACKBONES[bk]
            m = timm.create_model(spec["timm_name"], pretrained=True, num_classes=0, img_size=int(spec["img_size"])).eval()
            dcfg = timm.data.resolve_model_data_config(m)
            dcfg["input_size"] = (3, int(spec["img_size"]), int(spec["img_size"]))
            STATE["backbones"][bk] = m
            STATE["transforms"][bk] = timm.data.create_transform(**dcfg, is_training=False)

    rgb = pil_img.convert("RGB")
    out = {}
    with torch.inference_mode():
        for bk in keys:
            x = STATE["transforms"][bk](rgb).unsqueeze(0)
            # Same horizontal flip averaging as Notebook 1 feature extraction.
            x_cat = torch.cat([x, torch.flip(x, dims=[-1])], dim=0)
            feats = STATE["backbones"][bk](x_cat).float().numpy()
            out[bk] = (0.5 * (feats[0] + feats[1])).astype(np.float32)
    return out


def _softmax(logits, temp=1.0):
    z = (logits / float(temp)) - np.max(logits / float(temp), axis=1, keepdims=True)
    e = np.exp(z)
    return e / np.sum(e, axis=1, keepdims=True)


def _predict_artifact(artifact, feat_row):
    kind = artifact["kind"]
    if kind == "logreg":
        w = artifact["weights"]
        logits = feat_row @ w["W"].T + w["b"]
        return _softmax(logits, temp=w.get("T", 1.0))
    if kind == "mlp":
        w = artifact["weights"]
        h = feat_row @ w["net.0.weight"].T + w["net.0.bias"]
        mean = h.mean(axis=1, keepdims=True)
        var = h.var(axis=1, keepdims=True)
        h = (h - mean) / np.sqrt(var + 1e-5)
        h = h * w["net.1.weight"] + w["net.1.bias"]
        h = 0.5 * h * (1.0 + np.tanh(np.sqrt(2.0 / np.pi) * (h + 0.044715 * (h ** 3))))
        logits = h @ w["net.4.weight"].T + w["net.4.bias"]
        temp = float(w["T"][0]) if isinstance(w.get("T"), np.ndarray) else float(w.get("T", 1.0))
        return _softmax(logits, temp=temp)
    if kind == "knn":
        x_ref = artifact["X_ref_f16"].astype(np.float32)
        y_ref = artifact["y_ref"]
        k = int(artifact["k"])
        tau = float(artifact["tau"])
        sims = (feat_row @ x_ref.T)[0]
        top_idx = np.argpartition(-sims, kth=min(k, len(sims) - 1))[:k]
        top_sims = sims[top_idx]
        weights = np.exp((top_sims - np.max(top_sims)) / tau)
        weights /= np.sum(weights)
        probs = np.zeros((1, len(STATE["class_names"])), dtype=np.float32)
        np.add.at(probs[0], y_ref[top_idx], weights)
        return np.clip(probs, 1e-7, 1.0)
    if kind == "blend":
        w1 = float(artifact["w1"])
        p1 = _predict_artifact(artifact["members"][0], feat_row)
        p2 = _predict_artifact(artifact["members"][1], feat_row)
        return w1 * p1 + (1.0 - w1) * p2
    raise ValueError(f"Unsupported head artifact kind: {kind}")


def get_similar_neighbors(fused_vec, top_k=3):
    nb = STATE["neighbors"]
    x_bank = nb["X"].astype(np.float32)
    slices = STATE.get("neighbor_feat_slices")
    if slices and fused_vec.shape[1] >= max(e for _, e in slices):
        q_vec = _l2_normalize(np.hstack([fused_vec[:, s:e] for s, e in slices]))
    else:
        q_vec = fused_vec
    sims = (q_vec @ x_bank.T)[0]
    top_idx = np.argsort(-sims)[:top_k]
    results = []
    for idx in top_idx:
        results.append({
            "image_id": str(nb["image_id"][idx]),
            "label": str(nb["label"][idx]),
            "thumb_url": f"/thumbnails/{nb['thumb_file'][idx]}",
            "similarity": round(float(sims[idx]), 3),
        })
    return results


def diagnose_image_bytes(image_bytes):
    t0 = time.perf_counter()

    try:
        with Image.open(io.BytesIO(image_bytes)) as im:
            im.load()
            # Normalize EXIF orientation before resizing/inference.
            pil_img = ImageOps.exif_transpose(im).convert("RGB")
    except Exception:
        return {"status": "invalid_image", "error_code": "INVALID_IMAGE"}

    qual_status, lap_var = check_image_quality(pil_img)
    if qual_status != "ok":
        return {"status": qual_status, "error_code": qual_status.upper(), "laplacian_var": round(lap_var, 2)}

    ensure_loaded()

    raw_vecs = extract_backbone_vectors(pil_img, STATE["active_backbones"])
    blocks = [_l2_normalize(raw_vecs[bk].reshape(1, -1)) for bk in STATE["active_backbones"]]
    fused = _l2_normalize(np.hstack(blocks)) if len(blocks) > 1 else blocks[0]

    probs = _predict_artifact(STATE["head"]["artifact"], fused)[0]
    class_names = STATE["class_names"]
    unk_idx = int(STATE["unknown"]["unknown_class_idx"])
    known_indices = [i for i in range(len(class_names)) if i != unk_idx]

    top_idx = int(np.argmax(probs))
    top_label = class_names[top_idx]
    top_conf = float(probs[top_idx])
    max_known_prob = float(np.max(probs[known_indices]))

    sorted_idx = np.argsort(-probs)
    top3 = [{"label": class_names[int(i)], "confidence": round(float(probs[i]), 4)} for i in sorted_idx[:3]]

    cutoff = float(STATE["conformal"]["prob_cutoff"])
    conf_indices = [int(i) for i in sorted_idx if float(probs[i]) >= cutoff]
    if not conf_indices:
        conf_indices = [top_idx]
    conformal_set = [{"label": class_names[i], "confidence": round(float(probs[i]), 4)} for i in conf_indices[:5]]

    # Apply safety gates in order: unknown -> uncertain_healthy -> ok.
    is_unknown = (top_idx == unk_idx) or (max_known_prob < float(STATE["unknown"]["max_known_prob_threshold"]))
    if is_unknown:
        status = "unknown"
        shown_label = "unknown"
    elif top_label.endswith("___healthy") and top_conf < float(config.HEALTHY_CONFIDENCE_THRESHOLD):
        status = "uncertain_healthy"
        shown_label = top_label
    else:
        status = "ok"
        shown_label = top_label

    pest_th = float(STATE["head"]["pesticide_threshold"])
    is_disease = (status == "ok") and (not shown_label.endswith("___healthy"))
    # Strict pesticide rule: status ok + single-class conformal set + conf >= val threshold.
    show_pesticide = is_disease and (len(conformal_set) == 1) and (top_conf >= pest_th)
    ask_engineer = (status != "ok") or (not show_pesticide) or STATE["ask_engineer_external_flag"]

    neighbors = get_similar_neighbors(fused, top_k=3) if status != "unknown" else []
    latency_ms = round((time.perf_counter() - t0) * 1000.0, 1)

    return {
        "status": status,
        "predicted_label": shown_label,
        "confidence": round(top_conf, 4),
        "top3": top3,
        "conformal_set": conformal_set,
        "conformal_alpha": float(STATE["conformal"]["alpha"]),
        "show_pesticide": bool(show_pesticide),
        "ask_engineer": bool(ask_engineer),
        "neighbors": neighbors,
        "model_version": config.MODEL_VERSION,
        "latency_ms": latency_ms,
        "laplacian_var": round(lap_var, 2),
    }
