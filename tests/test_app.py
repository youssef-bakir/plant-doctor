# What it does: Automated pytest suite for config, notebook structure, and app endpoints.
# Input: Project files (config.py, notebooks/, and later app/ and web/).
# Output: Pass/fail test assertions for quality gates at every checkpoint.
# How to run: pytest

import json
from pathlib import Path

import config


def test_config_basics():
    assert len(config.EGYPTIAN_CROPS) == 15
    assert "tomato" in config.EGYPTIAN_CROPS
    assert "wheat" in config.EGYPTIAN_CROPS
    assert config.LAB_CAP_PER_CLASS == 300
    assert config.MIN_TRAIN_IMAGES_PER_CLASS == 100
    assert config.OTHER_PLANT_CAP_PER_CLASS == 12
    assert config.HEALTHY_CONFIDENCE_THRESHOLD == 0.85
    assert config.MAX_UPLOAD_BYTES == 8 * 1024 * 1024
    assert "dinov2_l_448" in config.BACKBONES
    assert "clip_l_224" in config.BACKBONES


def test_runtime_dirs_and_secret_key(tmp_path, monkeypatch):
    monkeypatch.delenv("PLANT_DOCTOR_SECRET", raising=False)
    monkeypatch.setattr(config, "DATA_DIR", tmp_path / "data")
    monkeypatch.setattr(config, "MODELS_DIR", tmp_path / "models")
    monkeypatch.setattr(config, "UPLOADS_DIR", tmp_path / "uploads")
    monkeypatch.setattr(config, "THUMBNAILS_DIR", tmp_path / "models" / "thumbnails")

    config.ensure_runtime_dirs()
    assert (tmp_path / "data").is_dir()
    assert (tmp_path / "models" / "thumbnails").is_dir()
    assert (tmp_path / "uploads").is_dir()

    key1 = config.get_secret_key()
    key2 = config.get_secret_key()
    assert len(key1) == 64
    assert key1 == key2


def test_notebook1_structure():
    nb_path = Path(config.BASE_DIR) / "notebooks" / "1_data_and_features.ipynb"
    assert nb_path.exists()
    nb = json.loads(nb_path.read_text(encoding="utf-8"))
    cells = nb["cells"]
    assert len(cells) >= 16

    # Verify SMOKE = True is present in the first code cell
    first_code = next(c for c in cells if c["cell_type"] == "code")
    first_src = "".join(first_code["source"])
    assert "SMOKE = True" in first_src

    # Verify every code cell is immediately preceded by a markdown cell (Section 0.1 item 3)
    for idx, cell in enumerate(cells):
        if cell["cell_type"] == "code":
            assert idx > 0, "Code cell found at index 0 without Arabic markdown before it"
            prev = cells[idx - 1]
            assert prev["cell_type"] == "markdown", f"Cell {idx} is code without preceding markdown"
            prev_text = "".join(prev["source"]).strip()
            assert len(prev_text) > 10


def test_how_it_works_doc():
    doc_path = Path(config.DOCS_DIR) / "HOW_IT_WORKS.md"
    assert doc_path.exists()
    txt = doc_path.read_text(encoding="utf-8")
    assert "How I ran Kaggle" in txt
    assert "kernels push" in txt


def test_notebook2_structure():
    nb_path = Path(config.BASE_DIR) / "notebooks" / "2_train_and_evaluate.ipynb"
    assert nb_path.exists()
    nb = json.loads(nb_path.read_text(encoding="utf-8"))
    cells = nb["cells"]
    assert len(cells) >= 16

    # Verify SMOKE switch is present in the first code cell
    first_code = next(c for c in cells if c["cell_type"] == "code")
    first_src = "".join(first_code["source"])
    assert "SMOKE =" in first_src

    # Verify every code cell is immediately preceded by a markdown cell
    for idx, cell in enumerate(cells):
        if cell["cell_type"] == "code":
            assert idx > 0
            prev = cells[idx - 1]
            assert prev["cell_type"] == "markdown", f"Cell {idx} missing markdown before code"
            assert len("".join(prev["source"]).strip()) > 10


def test_notebook1b_structure():
    nb_path = Path(config.BASE_DIR) / "notebooks" / "1b_add_cotton_wheat.ipynb"
    assert nb_path.exists()
    nb = json.loads(nb_path.read_text(encoding="utf-8"))
    cells = nb["cells"]
    assert len(cells) >= 6
    first_code = next(c for c in cells if c["cell_type"] == "code")
    assert "SMOKE =" in "".join(first_code["source"])
    for idx, cell in enumerate(cells):
        if cell["cell_type"] == "code":
            assert idx > 0 and cells[idx - 1]["cell_type"] == "markdown"


def test_day2_artifacts():
    import joblib
    import numpy as np
    import pandas as pd

    models_dir = Path(config.MODELS_DIR)
    required = [
        "head.joblib",
        "model_config.json",
        "conformal.json",
        "unknown_threshold.json",
        "neighbors.npz",
        "eval_tables.csv",
        "eval_report.md",
    ]
    for fn in required:
        assert (models_dir / fn).exists(), f"Missing Day 2 artifact: {fn}"

    bundle = joblib.load(models_dir / "head.joblib")
    cls_names = json.loads((models_dir / "class_names.json").read_text(encoding="utf-8"))
    assert bundle["active_backbones"] == config.ACTIVE_BACKBONES
    assert bundle["class_names"] == cls_names
    assert len(bundle["class_names"]) >= 72
    assert bundle["pesticide_threshold"] > 0.0

    conf = json.loads((models_dir / "conformal.json").read_text(encoding="utf-8"))
    assert abs(conf["alpha"] - 0.10) < 1e-6
    assert 0.0 < conf["q_hat"] < 1.0

    unk = json.loads((models_dir / "unknown_threshold.json").read_text(encoding="utf-8"))
    assert 0.0 < unk["max_known_prob_threshold"] < 1.0
    assert unk["val_select_unknown_auc"] > 0.90

    neigh = np.load(models_dir / "neighbors.npz", allow_pickle=True)
    assert neigh["X"].shape[0] >= 5760
    assert neigh["X"].shape[1] == bundle["feature_dim"]
    for tf in neigh["thumb_file"][:20]:
        assert (config.THUMBNAILS_DIR / str(tf)).exists()

    tbl = pd.read_csv(models_dir / "eval_tables.csv")
    assert any("plantwild_89" in str(s) for s in tbl["split"])
    assert "test_external" in set(tbl["split"])


def test_i18n_keys_match():
    import re
    ar = json.loads((Path(config.WEB_DIR) / "ar.json").read_text(encoding="utf-8"))
    en = json.loads((Path(config.WEB_DIR) / "en.json").read_text(encoding="utf-8"))
    assert set(ar.keys()) == set(en.keys())
    assert len(ar) >= 20
    assert "single_source_note" in ar
    assert "conformal_note" in ar
    html = (Path(config.WEB_DIR) / "index.html").read_text(encoding="utf-8")
    assert not (Path(config.WEB_DIR) / "about.html").exists()
    for page in ("index.html", "diagnose.html", "login.html", "register.html", "profile.html", "cases.html", "expert.html", "admin.html", "soil.html", "404.html"):
        html = (Path(config.WEB_DIR) / page).read_text(encoding="utf-8")
        assert "https://" not in html and "http://" not in html, f"External CDN URL forbidden in {page}"
        for k in re.findall(r'data-i18n="([^"]+)"', html):
            assert k in ar, f"Missing HTML i18n key {k} in {page}"
    for js_name in ("common.js", "landing.js", "diagnose.js", "auth.js", "profile.js", "cases.js", "expert.js", "admin.js", "soil.js"):
        js_txt = (Path(config.WEB_DIR) / "js" / js_name).read_text(encoding="utf-8")
        assert "innerHTML" not in js_txt, f"innerHTML forbidden in {js_name}"
    assert len(list((Path(config.WEB_DIR) / "fonts").glob("*.woff2"))) >= 8
    crops_meta = json.loads((Path(config.WEB_DIR) / "crops_meta.json").read_text(encoding="utf-8"))
    assert crops_meta.get("reviewed") is False and len(crops_meta.get("crops", {})) == 32


def test_knowledge_covers_active_classes():
    cls_names = json.loads((Path(config.MODELS_DIR) / "class_names.json").read_text(encoding="utf-8"))
    know = json.loads(Path(config.KNOWLEDGE_PATH).read_text(encoding="utf-8"))
    for c in cls_names:
        assert c in know, f"Missing knowledge entry for {c}"
        assert know[c]["ar"] and know[c]["en"]


def test_api_labels_and_validation_no_weights(monkeypatch):
    from fastapi.testclient import TestClient
    from app import ai, main

    # Avoid reloading heavy ViT weights when testing static/validation endpoints fast.
    cls_names = json.loads((Path(config.MODELS_DIR) / "class_names.json").read_text(encoding="utf-8"))
    monkeypatch.setattr(ai, "load_ai_models", lambda: ai.STATE)
    monkeypatch.setitem(ai.STATE, "loaded", True)
    monkeypatch.setitem(ai.STATE, "class_names", cls_names)
    monkeypatch.setitem(ai.STATE, "knowledge", json.loads(Path(config.KNOWLEDGE_PATH).read_text(encoding="utf-8")))

    with TestClient(main.app) as client:
        r_home = client.get("/")
        assert r_home.status_code == 200
        r_ar = client.get("/static/ar.json")
        assert r_ar.status_code == 200
        r_lbl = client.get("/api/labels")
        assert r_lbl.status_code == 200
        assert len(r_lbl.json()["labels"]) == len(cls_names)
        # Reject invalid image bytes cleanly without stack trace
        csrf = {"X-Requested-With": "fetch"}
        r_bad = client.post("/api/diagnose", headers=csrf, files={"file": ("bad.jpg", b"not-an-image", "image/jpeg")})
        assert r_bad.status_code == 200
        assert r_bad.json()["status"] == "invalid_image"

        # Reject too-small (<64px) and blurry uniform images cleanly
        import io
        from PIL import Image
        buf_small = io.BytesIO()
        Image.new("RGB", (32, 32), (80, 140, 70)).save(buf_small, format="JPEG")
        r_sm = client.post("/api/diagnose", headers=csrf, files={"file": ("small.jpg", buf_small.getvalue(), "image/jpeg")})
        assert r_sm.status_code == 200
        assert r_sm.json()["status"] == "too_small"

        buf_blur = io.BytesIO()
        Image.new("RGB", (256, 256), (90, 130, 80)).save(buf_blur, format="JPEG")
        r_bl = client.post("/api/diagnose", headers=csrf, files={"file": ("blur.jpg", buf_blur.getvalue(), "image/jpeg")})
        assert r_bl.status_code == 200
        assert r_bl.json()["status"] == "blurry"


def test_check_features_cosine_parity():
    import io
    import numpy as np
    from PIL import Image
    from app import ai

    chk_path = Path(config.MODELS_DIR) / "check_features.npz"
    assert chk_path.exists()
    chk = np.load(chk_path, allow_pickle=True)
    ai.ensure_loaded()
    for i in range(len(chk["sample_names"])):
        raw = bytes.fromhex(str(chk["sample_bytes_hex"][i]))
        with Image.open(io.BytesIO(raw)) as im:
            vecs = ai.extract_backbone_vectors(im.convert("RGB"), ai.STATE["active_backbones"])
        for bk in ai.STATE["active_backbones"]:
            a = vecs[bk]
            b = chk[f"X_{bk}"][i]
            cos = float(np.dot(a, b) / (np.linalg.norm(a) * np.linalg.norm(b)))
            assert cos > 0.99, f"Sample {i} {bk} cosine={cos:.4f} <= 0.99"


def test_api_diagnose_end_to_end_demo():
    import numpy as np
    from fastapi.testclient import TestClient
    from app import main

    chk = np.load(Path(config.MODELS_DIR) / "check_features.npz", allow_pickle=True)
    good_leaf = bytes.fromhex(str(chk["sample_bytes_hex"][0]))
    non_plant = bytes.fromhex(str(chk["sample_bytes_hex"][3]))

    with TestClient(main.app) as client:
        r_h = client.get("/api/health")
        assert r_h.status_code == 200
        assert r_h.json()["model_loaded"] is True

        r_ok = client.post("/api/diagnose", headers={"X-Requested-With": "fetch"}, files={"file": ("leaf.jpg", good_leaf, "image/jpeg")})
        assert r_ok.status_code == 200
        d_ok = r_ok.json()
        assert d_ok["status"] == "ok"
        assert d_ok["predicted_label"] != "unknown"
        assert len(d_ok["conformal_set"]) >= 1
        assert len(d_ok["neighbors"]) == 3
        thumb_res = client.get(d_ok["neighbors"][0]["thumb_url"])
        assert thumb_res.status_code == 200

        r_unk = client.post("/api/diagnose", headers={"X-Requested-With": "fetch"}, files={"file": ("nat.jpg", non_plant, "image/jpeg")})
        assert r_unk.status_code == 200
        d_unk = r_unk.json()
        assert d_unk["status"] == "unknown"
        assert d_unk["predicted_label"] == "unknown"
        assert d_unk["neighbors"] == []


def test_safety_gates_conformal_pesticide_healthy(monkeypatch):
    import io
    import numpy as np
    from PIL import Image
    from app import ai

    # Create a sharp synthetic texture so blur filter passes in 1ms.
    rng = np.random.default_rng(7)
    arr = rng.integers(30, 220, (128, 128, 3), dtype=np.uint8)
    buf = io.BytesIO()
    Image.fromarray(arr).save(buf, format="JPEG")
    sharp_bytes = buf.getvalue()

    cls = ["apple___healthy", "apple___apple_scab", "unknown"]
    monkeypatch.setitem(ai.STATE, "loaded", True)
    monkeypatch.setitem(ai.STATE, "class_names", cls)
    monkeypatch.setitem(ai.STATE, "active_backbones", ["dinov2_l_224"])
    monkeypatch.setitem(ai.STATE, "conformal", {"alpha": 0.10, "prob_cutoff": 0.15})
    monkeypatch.setitem(ai.STATE, "unknown", {"unknown_class_idx": 2, "max_known_prob_threshold": 0.30})
    monkeypatch.setitem(ai.STATE, "head", {"pesticide_threshold": 0.85, "artifact": {"kind": "mock"}})
    monkeypatch.setitem(ai.STATE, "neighbors", {"X": np.ones((1, 8), dtype=np.float16), "image_id": np.array(["id1"]), "label": np.array(["apple___apple_scab"]), "thumb_file": np.array(["x.jpg"])})
    monkeypatch.setitem(ai.STATE, "neighbor_feat_slices", None)
    monkeypatch.setattr(ai, "extract_backbone_vectors", lambda im, bks: {"dinov2_l_224": np.ones(8, dtype=np.float32)})

    # 1) Healthy below 0.85 -> uncertain_healthy
    monkeypatch.setitem(ai.STATE, "ask_engineer_external_flag", False)
    monkeypatch.setattr(ai, "_predict_artifact", lambda art, feat: np.array([[0.72, 0.20, 0.08]], dtype=np.float32))
    r1 = ai.diagnose_image_bytes(sharp_bytes)
    assert r1["status"] == "uncertain_healthy"
    assert r1["ask_engineer"] is True

    # 2) Disease with 2 classes in conformal set -> show_pesticide blocked even if external flag False
    monkeypatch.setattr(ai, "_predict_artifact", lambda art, feat: np.array([[0.16, 0.83, 0.01]], dtype=np.float32))
    r2 = ai.diagnose_image_bytes(sharp_bytes)
    assert r2["status"] == "ok" and len(r2["conformal_set"]) == 2
    assert r2["show_pesticide"] is False

    # 3) Single-class conformal + high conf, BUT ask_engineer_external_flag=True -> still asks engineer
    monkeypatch.setitem(ai.STATE, "ask_engineer_external_flag", True)
    monkeypatch.setattr(ai, "_predict_artifact", lambda art, feat: np.array([[0.05, 0.93, 0.02]], dtype=np.float32))
    r3 = ai.diagnose_image_bytes(sharp_bytes)
    assert r3["show_pesticide"] is True
    assert r3["ask_engineer"] is True


def test_day4_accounts_consultations_chat_and_security(tmp_path, monkeypatch):
    import io
    from PIL import Image
    from fastapi.testclient import TestClient
    from app import ai, db, main

    monkeypatch.setattr(config, "DB_PATH", tmp_path / "test_pd.db")
    monkeypatch.setattr(config, "UPLOADS_DIR", tmp_path / "uploads")
    cls_names = json.loads((Path(config.MODELS_DIR) / "class_names.json").read_text(encoding="utf-8"))
    monkeypatch.setattr(ai, "load_ai_models", lambda: ai.STATE)
    monkeypatch.setitem(ai.STATE, "loaded", True)
    monkeypatch.setitem(ai.STATE, "class_names", cls_names)

    # Create JPEG with synthetic EXIF so we verify Pillow strips metadata on save.
    exif = Image.Exif()
    exif[0x010F] = "FakeCameraGPS"
    buf = io.BytesIO()
    Image.new("RGB", (128, 128), (60, 140, 60)).save(buf, format="JPEG", exif=exif)
    leaf_bytes = buf.getvalue()
    csrf = {"X-Requested-With": "fetch"}

    with TestClient(main.app) as farmer, TestClient(main.app) as engineer, TestClient(main.app) as admin_cli, TestClient(main.app) as other:
        assert farmer.post("/api/auth/register", json={"username": "f1", "password": "secret123"}).status_code == 403
        # Admin role cannot be created via web registration
        assert farmer.post("/api/auth/register", headers=csrf, json={"username": "bad_adm", "password": "secret123", "role": "admin"}).status_code == 400

        # Register farmer + pending engineer (requires full_name & credential_note)
        r_reg = farmer.post("/api/auth/register", headers=csrf, json={"username": "farmer_ali", "password": "secret123", "full_name": "Ali"})
        assert r_reg.status_code == 201 and r_reg.json()["user"]["role"] == "farmer"
        assert farmer.get("/api/admin/dashboard").status_code == 403

        assert engineer.post("/api/auth/register", headers=csrf, json={"username": "eng_sara", "password": "secret123", "role": "engineer"}).status_code == 400
        r_eng = engineer.post("/api/auth/register", headers=csrf, json={
            "username": "eng_sara", "password": "secret123", "role": "engineer",
            "full_name": "Eng Sara", "credential_note": "Syndicate #4412, Cairo", "phone": "0100000000"
        })
        assert r_eng.status_code == 201 and r_eng.json()["user"]["engineer_status"] == "pending"
        eng_id = r_eng.json()["user"]["id"]
        # Pending engineer can check /me, but cannot access engineer routes
        assert engineer.get("/api/auth/me").status_code == 200
        assert engineer.get("/api/consults").status_code == 403
        assert engineer.get("/api/expert/stats").status_code == 403

        # Promote first admin via CLI helper and approve engineer in-site
        assert admin_cli.post("/api/auth/register", headers=csrf, json={"username": "site_admin", "password": "secret123"}).status_code == 201
        assert db.make_admin("site_admin") is True
        assert admin_cli.post("/api/auth/login", headers=csrf, json={"username": "site_admin", "password": "secret123"}).status_code == 200
        dash = admin_cli.get("/api/admin/dashboard").json()
        assert len(dash["pending_engineers"]) == 1
        assert admin_cli.post(f"/api/admin/engineers/{eng_id}/approve", headers=csrf, json={"reason": "Verified ID"}).status_code == 200
        assert engineer.post("/api/auth/login", headers=csrf, json={"username": "eng_sara", "password": "secret123"}).status_code == 200

        # Login throttling after 5 failed attempts
        assert other.post("/api/auth/register", headers=csrf, json={"username": "farmer_omar", "password": "secret123"}).status_code == 201
        for _ in range(5):
            assert other.post("/api/auth/login", headers=csrf, json={"username": "farmer_omar", "password": "wrong"}).status_code == 401
        assert other.post("/api/auth/login", headers=csrf, json={"username": "farmer_omar", "password": "secret123"}).status_code == 429

        # Submit consultation (consent required)
        ai_payload = json.dumps({"predicted_label": cls_names[0], "confidence": 0.91, "top3": [{"label": cls_names[0], "confidence": 0.91}]})
        assert farmer.post("/api/consults", headers=csrf, data={"consent": "false", "ai_result_json": ai_payload}, files={"file": ("leaf.jpg", leaf_bytes, "image/jpeg")}).status_code == 400
        r_case = farmer.post("/api/consults", headers=csrf, data={"consent": "true", "farmer_note": "yellow spots", "ai_result_json": ai_payload}, files={"file": ("leaf.jpg", leaf_bytes, "image/jpeg")})
        assert r_case.status_code == 201
        cid = r_case.json()["id"]

        # Verify EXIF stripped on saved upload & route-level access control
        saved_files = list((tmp_path / "uploads").glob("*.jpg"))
        assert len(saved_files) == 1
        with Image.open(saved_files[0]) as saved_im:
            assert len(saved_im.getexif()) == 0
        assert other.get(f"/api/consults/{cid}").status_code == 403
        assert other.get(f"/api/consults/{cid}/image").status_code == 403
        assert farmer.get("/api/expert/stats").status_code == 403

        # 2-browser flow: approved engineer claims, chats, closes with verdict; farmer polls messages
        assert engineer.post(f"/api/consults/{cid}/claim", headers=csrf).status_code == 200
        assert engineer.post(f"/api/consults/{cid}/messages", headers=csrf, json={"text": "Please check underside"}).status_code == 201
        msgs = farmer.get(f"/api/consults/{cid}/messages?after=0").json()["messages"]
        assert len(msgs) == 1 and msgs[0]["sender_role"] == "engineer"
        assert farmer.post(f"/api/consults/{cid}/messages", headers=csrf, json={"text": "Done, uploaded"}).status_code == 201
        msgs2 = engineer.get(f"/api/consults/{cid}/messages?after={msgs[0]['id']}").json()["messages"]
        assert len(msgs2) == 1 and msgs2[0]["sender_role"] == "farmer"

        assert engineer.post(f"/api/consults/{cid}/verdict", headers=csrf, json={"verdict_label": cls_names[0], "verdict_note": "Confirmed"}).status_code == 200
        stats = engineer.get("/api/expert/stats").json()
        assert stats["cases_answered"] == 1 and stats["top1_agreement_rate"] == 1.0
        csv_res = engineer.get("/api/expert/export.csv")
        assert csv_res.status_code == 200 and cls_names[0] in csv_res.text

        # Rejection / deactivation ends existing sessions and writes audit rows
        assert admin_cli.post(f"/api/admin/engineers/{eng_id}/reject", headers=csrf, json={"reason": "Expired"}).status_code == 200
        assert engineer.get("/api/auth/me").status_code == 401
        assert admin_cli.post(f"/api/admin/users/{eng_id}/deactivate", headers=csrf, json={"reason": "Suspended"}).status_code == 200
        assert engineer.post("/api/auth/login", headers=csrf, json={"username": "eng_sara", "password": "secret123"}).status_code == 403
        logs = admin_cli.get("/api/admin/dashboard").json()["audit_logs"]
        assert [x["action"] for x in logs[:3]] == ["deactivate_user", "reject_engineer", "approve_engineer"]

        # Account deletion removes user and uploaded image
        assert farmer.delete("/api/auth/me", headers=csrf).status_code == 200
        assert not saved_files[0].exists()


def test_day5_soil_advisor_and_pesticide_rules(tmp_path, monkeypatch):
    from fastapi.testclient import TestClient
    from app import ai, main

    monkeypatch.setattr(config, "DB_PATH", tmp_path / "soil_test.db")
    monkeypatch.setattr(ai, "load_ai_models", lambda: ai.STATE)
    monkeypatch.setitem(ai.STATE, "loaded", True)
    monkeypatch.setitem(ai.STATE, "class_names", json.loads((Path(config.MODELS_DIR) / "class_names.json").read_text(encoding="utf-8")))

    assert (Path(config.MODELS_DIR) / "soil_model.joblib").exists()
    with TestClient(main.app) as client:
        assert client.get("/soil.html").status_code == 200
        r = client.post(
            "/api/soil/recommend",
            headers={"X-Requested-With": "fetch"},
            json={"N": 90, "P": 42, "K": 43, "temperature": 25, "humidity": 75, "ph": 6.5, "rainfall": 180},
        )
        assert r.status_code == 200
        data = r.json()
        assert len(data["top3"]) == 3
        assert len(data["top3"][0]["checks"]) == 7

    know = json.loads(Path(config.KNOWLEDGE_PATH).read_text(encoding="utf-8"))
    banned = ("chlorpyrifos", "carbendazim", "paraquat")
    for cls, entry in know.items():
        assert entry["reviewed"] is False
        for ing in entry.get("active_ingredients", []):
            assert ing["source_name"] and ing["source_url"]
            assert not any(b in ing["name_en"].lower() for b in banned)
        if entry.get("is_viral") or cls.startswith("cotton___diseased") or cls == "citrus___huanglongbing":
            assert entry["active_ingredients"] == []


def test_old_schema_migration_and_guest_diagnose(tmp_path, monkeypatch):
    import io
    import sqlite3
    import numpy as np
    from PIL import Image
    from fastapi.testclient import TestClient
    from app import ai, db, main

    old_db = tmp_path / "legacy_cp4.db"
    with sqlite3.connect(str(old_db)) as conn:
        conn.executescript(
            """
            CREATE TABLE users (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                username TEXT NOT NULL UNIQUE,
                password_hash TEXT NOT NULL,
                role TEXT NOT NULL CHECK(role IN ('farmer', 'engineer')),
                full_name TEXT NOT NULL DEFAULT '',
                language TEXT NOT NULL DEFAULT 'ar',
                created_at TEXT NOT NULL
            );
            CREATE TABLE scans (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                user_id INTEGER NULL,
                created_at TEXT NOT NULL,
                predicted_label TEXT NOT NULL,
                confidence REAL NOT NULL,
                status TEXT NOT NULL,
                model_version TEXT NOT NULL
            );
            """
        )
        conn.execute(
            "INSERT INTO users (username, password_hash, role, full_name, language, created_at) VALUES (?, ?, 'farmer', 'Old Farmer', 'ar', '2026-12-01T00:00:00Z')",
            ("legacy_farmer", db.PH.hash("secret123")),
        )

    monkeypatch.setattr(config, "DB_PATH", old_db)
    monkeypatch.setattr(config, "UPLOADS_DIR", tmp_path / "uploads")
    cls_names = json.loads((Path(config.MODELS_DIR) / "class_names.json").read_text(encoding="utf-8"))
    monkeypatch.setattr(ai, "load_ai_models", lambda: ai.STATE)
    monkeypatch.setitem(ai.STATE, "loaded", True)
    monkeypatch.setitem(ai.STATE, "class_names", cls_names)
    monkeypatch.setitem(ai.STATE, "active_backbones", ["dinov2_l_224"])
    monkeypatch.setitem(ai.STATE, "conformal", {"alpha": 0.10, "prob_cutoff": 0.15})
    monkeypatch.setitem(ai.STATE, "unknown", {"unknown_class_idx": len(cls_names) - 1, "max_known_prob_threshold": 0.05})
    monkeypatch.setitem(ai.STATE, "head", {"pesticide_threshold": 0.72, "artifact": {"kind": "mock"}})
    monkeypatch.setitem(ai.STATE, "neighbors", {"X": np.ones((1, 8), dtype=np.float16), "image_id": np.array(["id1"]), "label": np.array([cls_names[0]]), "thumb_file": np.array(["x.jpg"])})
    monkeypatch.setitem(ai.STATE, "neighbor_feat_slices", None)
    monkeypatch.setattr(ai, "extract_backbone_vectors", lambda im, bks: {"dinov2_l_224": np.ones(8, dtype=np.float32)})
    monkeypatch.setattr(ai, "_predict_artifact", lambda art, feat: np.array([[0.95] + [0.0] * (len(cls_names) - 1)], dtype=np.float32))

    rng = np.random.default_rng(11)
    arr = rng.integers(30, 220, (128, 128, 3), dtype=np.uint8)
    buf = io.BytesIO()
    Image.fromarray(arr).save(buf, format="JPEG")
    sharp_bytes = buf.getvalue()
    csrf = {"X-Requested-With": "fetch"}

    with TestClient(main.app) as client, TestClient(main.app) as eng_cli, TestClient(main.app) as adm_cli:
        # Legacy farmer login + schema_version check
        assert client.post("/api/auth/login", headers=csrf, json={"username": "legacy_farmer", "password": "secret123"}).status_code == 200
        with sqlite3.connect(str(old_db)) as conn:
            ver = conn.execute("SELECT value FROM schema_meta WHERE key='schema_version'").fetchone()[0]
            assert ver == str(db.SCHEMA_VERSION)

        # Register new pending engineer + admin promotion + approval on migrated DB
        r_eng = eng_cli.post("/api/auth/register", headers=csrf, json={
            "username": "new_eng", "password": "secret123", "role": "engineer",
            "full_name": "Eng Test", "credential_note": "Syn #99",
        })
        assert r_eng.status_code == 201
        eng_id = r_eng.json()["user"]["id"]
        assert adm_cli.post("/api/auth/register", headers=csrf, json={"username": "migrated_adm", "password": "secret123"}).status_code == 201
        assert db.make_admin("migrated_adm") is True
        assert adm_cli.post("/api/auth/login", headers=csrf, json={"username": "migrated_adm", "password": "secret123"}).status_code == 200
        assert adm_cli.post(f"/api/admin/engineers/{eng_id}/approve", headers=csrf, json={"reason": "OK"}).status_code == 200

        # Guest diagnose still succeeds even if user/scan DB logging fails
        monkeypatch.setattr(db, "log_scan", lambda *a, **kw: (_ for _ in ()).throw(RuntimeError("db down")))
        r_diag = client.post("/api/diagnose", headers=csrf, files={"file": ("leaf.jpg", sharp_bytes, "image/jpeg")})
        assert r_diag.status_code == 200 and r_diag.json()["status"] == "ok"


def test_day6_docs_and_ui_warnings():
    ar = json.loads((Path(config.WEB_DIR) / "ar.json").read_text(encoding="utf-8"))
    en = json.loads((Path(config.WEB_DIR) / "en.json").read_text(encoding="utf-8"))
    assert "pesticide_safety_compact" in ar and "pesticide_safety_compact" in en
    assert "origin is unclear" in en["soil_honest_note"]
    assert ar["footer_credits"] == "طبيب النبات الذكي" and en["footer_credits"] == "Plant Doctor AI"
    assert "match" in ar and "match_percentage" in ar
    crops_json = json.loads((Path(config.WEB_DIR) / "soil_crops.json").read_text(encoding="utf-8"))
    assert len(crops_json) == 13 and all(v.get("ar") and v.get("en") for v in crops_json.values())
    assert len(list((Path(config.DOCS_DIR) / "screens").glob("*.png"))) >= 6
    for doc_name in ("HOW_IT_WORKS.md", "VIVA_QA.md", "REPORT.md", "DECISIONS.md", "DEMO_SCRIPT.md"):
        p = Path(config.DOCS_DIR) / doc_name
        assert p.exists() and p.stat().st_size > 200, f"Missing or empty doc: {doc_name}"


def test_phase_bc_profile_idcard_and_chat_images(tmp_path, monkeypatch):
    import io
    from PIL import Image
    from fastapi.testclient import TestClient
    from app import ai, db, main

    monkeypatch.setattr(config, "DB_PATH", tmp_path / "bc_test.db")
    monkeypatch.setattr(config, "UPLOADS_DIR", tmp_path / "uploads")
    cls_names = json.loads((Path(config.MODELS_DIR) / "class_names.json").read_text(encoding="utf-8"))
    monkeypatch.setattr(ai, "load_ai_models", lambda: ai.STATE)
    monkeypatch.setitem(ai.STATE, "loaded", True)
    monkeypatch.setitem(ai.STATE, "class_names", cls_names)

    exif = Image.Exif()
    exif[0x010F] = "GPSLeak"
    buf = io.BytesIO()
    Image.new("RGB", (180, 120), (50, 130, 70)).save(buf, format="JPEG", exif=exif)
    img_bytes = buf.getvalue()
    csrf = {"X-Requested-With": "fetch"}

    with TestClient(main.app) as farmer, TestClient(main.app) as eng, TestClient(main.app) as adm, TestClient(main.app) as other:
        assert farmer.get("/no-such-page").status_code == 404
        assert farmer.post("/api/auth/register", headers=csrf, json={"username": "f_bc", "password": "secret123"}).status_code == 201
        assert other.post("/api/auth/register", headers=csrf, json={"username": "o_bc", "password": "secret123"}).status_code == 201
        assert adm.post("/api/auth/register", headers=csrf, json={"username": "a_bc", "password": "secret123"}).status_code == 201
        assert db.make_admin("a_bc") is True
        assert adm.post("/api/auth/login", headers=csrf, json={"username": "a_bc", "password": "secret123"}).status_code == 200

        # Engineer registers with ID card -> only admin can view ID card
        r_eng = eng.post(
            "/api/auth/register",
            headers=csrf,
            data={"role": "engineer", "username": "e_bc", "password": "secret123", "full_name": "Eng BC", "credential_note": "Syn #7"},
            files={"id_card": ("id.jpg", img_bytes, "image/jpeg")},
        )
        assert r_eng.status_code == 201
        eid = r_eng.json()["user"]["id"]
        assert farmer.get(f"/api/admin/engineers/{eid}/id-card").status_code == 403
        assert eng.get(f"/api/admin/engineers/{eid}/id-card").status_code == 403
        assert adm.get(f"/api/admin/engineers/{eid}/id-card").status_code == 200
        assert adm.post(f"/api/admin/engineers/{eid}/approve", headers=csrf, json={"reason": "OK"}).status_code == 200

        # Profile: square avatar upload, profile edit, password change
        r_av = farmer.post("/api/auth/avatar", headers=csrf, files={"file": ("av.jpg", img_bytes, "image/jpeg")})
        assert r_av.status_code == 200
        av_file = r_av.json()["user"]["avatar_file"]
        with Image.open(tmp_path / "uploads" / av_file) as av_im:
            assert av_im.size == (256, 256) and len(av_im.getexif()) == 0
        assert farmer.post("/api/auth/profile", headers=csrf, json={"full_name": "Ali B", "phone": "0123"}).status_code == 200
        assert farmer.post("/api/auth/password", headers=csrf, json={"old_password": "wrong", "new_password": "newpass12"}).status_code == 400
        assert farmer.post("/api/auth/password", headers=csrf, json={"old_password": "secret123", "new_password": "newpass12"}).status_code == 200

        # Chat images: max 3, EXIF stripped, auth-only, deleted on account delete
        r_c = farmer.post("/api/consults", headers=csrf, data={"consent": "true", "ai_result_json": "{}"}, files={"file": ("l.jpg", img_bytes, "image/jpeg")})
        cid = r_c.json()["id"]
        assert farmer.post(
            f"/api/consults/{cid}/messages", headers=csrf, data={"text": "4 imgs"},
            files=[("files", ("1.jpg", img_bytes, "image/jpeg"))] * 4,
        ).status_code == 400
        r_m = farmer.post(
            f"/api/consults/{cid}/messages", headers=csrf, data={"text": "2 imgs"},
            files=[("files", ("1.jpg", img_bytes, "image/jpeg")), ("files", ("2.jpg", img_bytes, "image/jpeg"))],
        )
        assert r_m.status_code == 201 and len(r_m.json()["images"]) == 2
        c_img = r_m.json()["images"][0]
        assert other.get(f"/api/consults/{cid}/chat-image/{c_img}").status_code == 403
        assert eng.get(f"/api/consults/{cid}/chat-image/{c_img}").status_code == 200

        # Rejection deletes ID card; farmer delete deletes chat images
        assert adm.post(f"/api/admin/engineers/{eid}/reject", headers=csrf, json={"reason": "No"}).status_code == 200
        assert adm.get(f"/api/admin/engineers/{eid}/id-card").status_code == 404
        assert farmer.delete("/api/auth/me", headers=csrf).status_code == 200
        assert not (tmp_path / "uploads" / c_img).exists()
