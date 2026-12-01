# What it does: Idempotently merge Kaggle Cotton & Wheat extra outputs into local data/ and models/.
# Input: data/features.npz, data/meta.csv, data/features_extra.npz, data/meta_extra.csv, data/thumbnails_extra.zip.
# Output: Updated data/features.npz, data/meta.csv, data/class_table.csv, models/class_names.json, models/thumbnails/.
# How to run: python notebooks/merge_cotton_wheat.py

import json
import sys
import zipfile
from pathlib import Path

import numpy as np
import pandas as pd

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

import config


def merge_extra():
    data_dir = Path(config.DATA_DIR)
    models_dir = Path(config.MODELS_DIR)
    thumb_dir = Path(config.THUMBNAILS_DIR)

    orig_meta = pd.read_csv(data_dir / "meta.csv", low_memory=False)
    extra_meta = pd.read_csv(data_dir / "meta_extra.csv", low_memory=False)

    if "single_source" not in orig_meta.columns:
        orig_meta["single_source"] = False

    # Prevent accidental double-merge if already merged.
    existing_ids = set(orig_meta["image_id"].astype(str))
    keep_extra_mask = (~extra_meta["image_id"].astype(str).isin(existing_ids)).to_numpy(dtype=bool)
    if int(keep_extra_mask.sum()) == 0:
        print("All extra image_ids are already present in data/meta.csv; skipping duplicate merge.")
        return

    # Remove any cotton/wheat images currently stored inside unknown.
    cw_in_unknown = (
        orig_meta["raw_label"].astype(str).str.lower().str.contains("cotton|wheat", na=False)
        & (orig_meta["label"].astype(str) == "unknown")
    )
    keep_orig_mask = (~cw_in_unknown).to_numpy(dtype=bool)
    print(f"Removing {int((~keep_orig_mask).sum())} existing cotton/wheat rows from unknown.")

    orig_npz = np.load(data_dir / "features.npz", allow_pickle=True)
    extra_npz = np.load(data_dir / "features_extra.npz", allow_pickle=True)
    assert len(orig_meta) == len(orig_npz["image_id"])
    assert len(extra_meta) == len(extra_npz["image_id"])

    orig_meta = orig_meta.loc[keep_orig_mask].reset_index(drop=True)
    extra_meta = extra_meta.loc[keep_extra_mask].reset_index(drop=True)
    for col in orig_meta.columns:
        if col not in extra_meta.columns:
            extra_meta[col] = ""
    extra_meta = extra_meta[orig_meta.columns]
    extra_meta["single_source"] = True

    merged_meta = pd.concat([orig_meta, extra_meta], ignore_index=True)
    merged_arrays = {}
    for k in orig_npz.files:
        merged_arrays[k] = np.concatenate([orig_npz[k][keep_orig_mask], extra_npz[k][keep_extra_mask]], axis=0)

    extra_zip = data_dir / "thumbnails_extra.zip"
    if extra_zip.exists():
        with zipfile.ZipFile(extra_zip, "r") as zf:
            zf.extractall(thumb_dir)

    prod_df = merged_meta[merged_meta["keep_for_product"].to_numpy(dtype=bool)].copy()
    supported = sorted([c for c in prod_df["label"].unique() if c != "unknown"])
    class_names = supported + ["unknown"]

    class_table = pd.pivot_table(
        prod_df,
        index=["label", "is_egyptian_crop", "domain"],
        columns="split",
        values="image_id",
        aggfunc="count",
        fill_value=0,
    ).reset_index()
    for col in ("train", "val", "test_lab", "test_wild", "test_external"):
        if col not in class_table.columns:
            class_table[col] = 0
    class_table["total"] = class_table[["train", "val", "test_lab", "test_wild", "test_external"]].sum(axis=1)
    class_table = class_table.sort_values(["is_egyptian_crop", "label"], ascending=[False, True])

    split_groups = merged_meta[merged_meta["split"] != "excluded_overlap"].groupby("group_id")["split"].nunique()
    assert int((split_groups > 1).sum()) == 0, "Cross-split group leakage detected after merge!"

    merged_meta.to_csv(data_dir / "meta.csv", index=False)
    class_table.to_csv(data_dir / "class_table.csv", index=False)
    (models_dir / "class_names.json").write_text(json.dumps(class_names, indent=2), encoding="utf-8")
    np.savez(data_dir / "features.npz", **merged_arrays)
    print(f"Merged cleanly: total={len(merged_meta)}, product={len(prod_df)}, classes={len(class_names)}")


if __name__ == "__main__":
    merge_extra()
