#!/usr/bin/env python3
"""Measure 5-run median Release wall-clock execution times of cmd/audit_suite across JS, Wasm-GC, and Native."""

from __future__ import annotations

import json
import os
import statistics
import subprocess
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def artifact_cmd(target: str) -> list[str]:
    if target == "js":
        path = ROOT / "_build" / "js" / "release" / "build" / "cmd" / "audit_suite" / "audit_suite.js"
        return ["node", str(path)]
    if target == "wasm-gc":
        path = ROOT / "_build" / "wasm-gc" / "release" / "build" / "cmd" / "audit_suite" / "audit_suite.wasm"
        return ["moonrun", str(path)]
    if target == "native":
        base = ROOT / "_build" / "native" / "release" / "build" / "cmd" / "audit_suite"
        exe = base / ("audit_suite.exe" if os.name == "nt" else "audit_suite")
        if not exe.exists():
            alt = base / ("audit_suite" if os.name == "nt" else "audit_suite.exe")
            if alt.exists():
                exe = alt
        return [str(exe)]
    raise ValueError(f"Unsupported target: {target}")


def main() -> int:
    print(
        "Release end-to-end benchmark: cmd/audit_suite "
        "(10 multi-frequency antenna fixtures: 64 full MoM solves + TL coupled LPDA + 2-port & 3-port [Z]/[S] sweeps + 3D patterns + Poynting audits + SHA-256, median of 5 runs)"
    )
    for target in ("js", "wasm-gc", "native"):
        cmd = artifact_cmd(target)
        warm = subprocess.run(cmd, cwd=str(ROOT), check=True, capture_output=True, text=True, encoding="utf-8")
        rows = [json.loads(ln) for ln in warm.stdout.splitlines() if ln.strip().startswith("{")]
        assert len(rows) == 10 and all(r["certified"] is True for r in rows), (
            f"Unexpected audit_suite output on {target}: {len(rows)} rows"
        )
        times_ms = []
        for _ in range(5):
            t0 = time.perf_counter()
            subprocess.run(cmd, cwd=str(ROOT), check=True, capture_output=True)
            times_ms.append((time.perf_counter() - t0) * 1000.0)
        med = statistics.median(times_ms)
        mn = min(times_ms)
        print(f"  {target:7s}: median = {med:7.2f} ms (min = {mn:7.2f} ms)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
