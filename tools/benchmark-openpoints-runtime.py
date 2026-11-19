"""Benchmark the frozen ScanSect OpenPoints checkpoint in a fresh process.

This deliberately measures model-only inference on resident CUDA tensors.  It
does not include LAS I/O, feature preparation, or crop construction.  Use the
matching R runner for an apples-to-apples shape/workload comparison with the
native cloudweaverR checkpoint.
"""

from __future__ import annotations

import argparse
import ctypes
import importlib.util
import json
import os
import sys
import time
from pathlib import Path

import torch


def rss_bytes() -> int | None:
    """Return the current Windows working set without requiring psutil."""
    if os.name != "nt":
        return None

    class PROCESS_MEMORY_COUNTERS_EX(ctypes.Structure):
        _fields_ = [
            ("cb", ctypes.c_ulong),
            ("PageFaultCount", ctypes.c_ulong),
            ("PeakWorkingSetSize", ctypes.c_size_t),
            ("WorkingSetSize", ctypes.c_size_t),
            ("QuotaPeakPagedPoolUsage", ctypes.c_size_t),
            ("QuotaPagedPoolUsage", ctypes.c_size_t),
            ("QuotaPeakNonPagedPoolUsage", ctypes.c_size_t),
            ("QuotaNonPagedPoolUsage", ctypes.c_size_t),
            ("PagefileUsage", ctypes.c_size_t),
            ("PeakPagefileUsage", ctypes.c_size_t),
            ("PrivateUsage", ctypes.c_size_t),
        ]
    counters = PROCESS_MEMORY_COUNTERS_EX()
    counters.cb = ctypes.sizeof(counters)
    kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
    psapi = ctypes.WinDLL("psapi", use_last_error=True)
    kernel32.GetCurrentProcess.restype = ctypes.c_void_p
    psapi.GetProcessMemoryInfo.argtypes = (
        ctypes.c_void_p,
        ctypes.POINTER(PROCESS_MEMORY_COUNTERS_EX),
        ctypes.c_ulong,
    )
    psapi.GetProcessMemoryInfo.restype = ctypes.c_int
    ok = psapi.GetProcessMemoryInfo(
        kernel32.GetCurrentProcess(),
        ctypes.byref(counters),
        counters.cb,
    )
    return int(counters.WorkingSetSize) if ok else None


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
    parser.add_argument("--pointnext-root", type=Path, required=True)
    parser.add_argument("--checkpoint", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--batch-size", type=int, default=8)
    parser.add_argument("--points", type=int, default=16384)
    parser.add_argument("--warmup", type=int, default=3)
    parser.add_argument("--iterations", type=int, default=10)
    args = parser.parse_args()
    if min(args.batch_size, args.points, args.iterations) < 1 or args.warmup < 0:
        raise ValueError("Invalid benchmark dimensions")

    pipeline = load_pipeline(args.pipeline.resolve())
    pipeline.configure_taxonomy("unified_wood_foliage")
    pipeline.load_pointnext(args.pointnext_root.resolve())
    feature_names = pipeline.feature_schema("eigenfeatures")

    load_started = time.perf_counter()
    model = pipeline.build_pointnext_s("cuda", feature_names)
    checkpoint = torch.load(args.checkpoint, map_location="cuda", weights_only=False)
    model.load_state_dict(checkpoint["model_state_dict"])
    model.eval()
    torch.cuda.synchronize()
    load_seconds = time.perf_counter() - load_started

    generator = torch.Generator(device="cuda").manual_seed(43)
    pos = torch.randn(
        args.batch_size, args.points, 3, generator=generator, device="cuda"
    )
    features = torch.randn(
        args.batch_size,
        len(feature_names),
        args.points,
        generator=generator,
        device="cuda",
    )
    features[:, :3, :] = pos.transpose(1, 2)

    def forward() -> None:
        with torch.no_grad(), torch.amp.autocast("cuda", dtype=torch.float16):
            pipeline.mask_unused_class(model({"pos": pos, "x": features}))

    for _ in range(args.warmup):
        forward()
    torch.cuda.synchronize()
    host_peak = rss_bytes()
    started = time.perf_counter()
    for _ in range(args.iterations):
        forward()
        current = rss_bytes()
        if current is not None:
            host_peak = current if host_peak is None else max(host_peak, current)
    torch.cuda.synchronize()
    seconds = time.perf_counter() - started
    points = args.batch_size * args.points * args.iterations
    result = {
        "runtime": "Python PyTorch + official OpenPoints",
        "precision": "CUDA autocast float16 (legacy evaluation path)",
        "checkpoint": str(args.checkpoint.resolve()),
        "batch_size": args.batch_size,
        "points_per_crop": args.points,
        "iterations": args.iterations,
        "load_seconds": load_seconds,
        "inference_seconds": seconds,
        "points": points,
        "points_per_second": points / seconds,
        "host_peak_mb": None if host_peak is None else host_peak / 1024**2,
        "gpu_peak_mb": torch.cuda.max_memory_allocated() / 1024**2,
        "checkpoint_mb": args.checkpoint.stat().st_size / 1024**2,
        "torch": torch.__version__,
        "cuda": torch.version.cuda,
        "device": torch.cuda.get_device_name(),
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    temporary = args.output.with_suffix(args.output.suffix + ".tmp")
    temporary.write_text(json.dumps(result, indent=2), encoding="utf-8")
    temporary.replace(args.output)
    print(json.dumps(result, indent=2), flush=True)


if __name__ == "__main__":
    main()
