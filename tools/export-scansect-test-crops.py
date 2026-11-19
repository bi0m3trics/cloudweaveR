"""Export the frozen ScanSect held-out sampling policy for paired evaluation."""

from __future__ import annotations

import argparse
import importlib.util
import json
import sys
from pathlib import Path

import numpy as np


def load_pipeline(path: Path):
    sys.path.insert(0, str(path.parent))
    spec = importlib.util.spec_from_file_location("scansect_pointnext_pipeline", path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Cannot import {path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--pipeline", type=Path, required=True)
    parser.add_argument("--run-dir", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    run_dir = args.run_dir.resolve()
    config = json.loads((run_dir / "run_config.json").read_text(encoding="utf-8"))
    if config["split_mode"] != "train_test":
        raise RuntimeError("The source run is not a frozen train/test experiment")
    pipeline = load_pipeline(args.pipeline.resolve())
    pipeline.configure_taxonomy(config["taxonomy"])
    folder = run_dir / "spatial_cells" / "test"
    cells = len(list(folder.glob("*.npz")))
    length = max(cells * int(config["test_crops_per_cell"]), int(config["batch_size"]))
    dataset = pipeline.SpatialCropDataset(
        folder,
        int(config["points_per_crop"]),
        length,
        int(config["seed"]) + 200_000,
        0.5,
        False,
        1.0,
        config["feature_mode"],
        not bool(config["disable_coordinate_jitter"]),
    )
    contract = {
        "version": 1,
        "source_run": str(run_dir),
        "sampling": {
            "implementation": "ScanSect SpatialCropDataset",
            "points_per_crop": int(config["points_per_crop"]),
            "crops": length,
            "seed": int(config["seed"]) + 200_000,
            "branch_center_probability": 0.5,
            "augment": False,
            "minority_cell_multiplier": 1.0,
            "feature_mode": config["feature_mode"],
        },
    }
    args.output.mkdir(parents=True, exist_ok=True)
    contract_path = args.output / "contract.json"
    if contract_path.exists():
        if json.loads(contract_path.read_text(encoding="utf-8")) != contract:
            raise RuntimeError("Output contains a different export contract")
    else:
        temporary = contract_path.with_suffix(".json.tmp")
        temporary.write_text(json.dumps(contract, indent=2), encoding="utf-8")
        temporary.replace(contract_path)
    for index in range(length):
        path = args.output / f"crop-{index + 1:04d}.npz"
        if path.exists():
            continue
        pos, features, labels = dataset[index]
        temporary = path.with_suffix(".npz.tmp")
        with temporary.open("wb") as handle:
            np.savez_compressed(
                handle,
                xyz=pos.numpy().astype(np.float32),
                features=features.numpy().T.astype(np.float32),
                labels=labels.numpy().astype(np.int32),
            )
        temporary.replace(path)
        if (index + 1) % 20 == 0 or index + 1 == length:
            print(f"exported {index + 1}/{length}", flush=True)


if __name__ == "__main__":
    main()
