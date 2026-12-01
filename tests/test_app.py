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
