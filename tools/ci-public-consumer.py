#!/usr/bin/env python3
"""Build and run the standalone external public-package consumer (`examples/public_consumer`)
inside an isolated `moon work` workspace across JS, Wasm-GC, and Native backends."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SKIP = {"_build", ".git", ".mooncakes", "__pycache__", "node_modules"}


def copy_tree(src: Path, dst: Path) -> None:
    def ignore(directory, names):
        return [n for n in names if n in SKIP]

    shutil.copytree(src, dst, ignore=ignore)


def run_cmd(cmd, cwd: Path, env: dict) -> str:
    proc = subprocess.run(
        cmd,
        cwd=str(cwd),
        env=env,
        capture_output=True,
        text=True,
        encoding="utf-8",
    )
    if proc.returncode != 0:
        raise RuntimeError(
            f"Command {cmd} failed ({proc.returncode}):\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
        )
    return proc.stdout


def main() -> int:
    with tempfile.TemporaryDirectory(prefix="nec2-pub-consumer-") as td:
        ws = Path(td)
        product = ws / "product"
        receiver = ws / "receiver"
        copy_tree(ROOT, product)
        shutil.copytree(ROOT / "examples" / "public_consumer", receiver)
        nested = product / "examples" / "public_consumer"
        if nested.exists():
            shutil.rmtree(nested)

        env = os.environ.copy()
        run_cmd(["moon", "work", "init", "./product", "./receiver"], ws, env)
        env["MOON_WORK"] = str((ws / "moon.work").resolve())

        results = {}
        for target in ("js", "wasm-gc", "native"):
            run_cmd(
                ["moon", "-C", str(receiver), "check", "--target", target, "--deny-warn"],
                ws,
                env,
            )
            out = run_cmd(
                ["moon", "-C", str(receiver), "run", ".", "--target", target],
                ws,
                env,
            )
            lines = [ln.strip() for ln in out.splitlines() if ln.strip().startswith("{")]
            assert lines, f"No JSON output from public_consumer on {target}:\n{out}"
            payload = json.loads(lines[-1])
            assert payload["ok"] is True
            assert 70.0 < payload["dipole_r_in_ohm"] < 76.0
            assert 35.0 < payload["monopole_r_in_ohm"] < 38.0
            assert payload["yagi_directivity_dbi"] > 8.2
            assert payload["yagi_fb_db"] > 19.0
            assert payload["yagi_certified"] is True
            assert payload["gs_within_1e12"] is True
            assert payload["gs_unit_rel_diff"] < 1e-12
            assert payload["two_port_passive"] is True
            assert payload["two_port_recip_err"] < 1e-12
            assert 40.0 < payload["gp_r_in_ohm"] < 65.0
            assert payload["gp_vswr"] < 1.5
            assert payload["three_port_ports"] == 3
            assert payload["three_port_passive"] is True
            assert payload["three_port_recip_err"] < 1e-12
            assert payload["synth_v_count"] == 3
            assert payload["lpda_directivity_dbi"] > 5.0
            assert payload["lpda_poynting_err"] < 1e-3
            assert payload["lpda_nf_count"] == 3
            assert payload["lpda_nf_max_e"] > 0.1
            assert 0.80 < payload["dipole_rcs_lambda2"] < 0.92
            assert payload["dipole_optical_err"] < 1e-3
            assert payload["s1p_len"] > 200
            assert payload["s2p_len"] > 300
            assert payload["s3p_len"] > 400
            assert payload["polar_svg_len"] > 2000
            assert payload["smith_svg_len"] > 2000
            assert payload["vswr_svg_len"] > 1500
            assert payload["html_len"] > 10000
            results[target] = payload
            print(
                f"  PASS public_consumer [{target:7s}] | dip={payload['dipole_r_in_ohm']:.2f}ohm "
                f"| yagi={payload['yagi_directivity_dbi']:.2f}dBi (F/B {payload['yagi_fb_db']:.2f}dB) "
                f"| S21={payload['two_port_s21_db']:.2f}dB | recip={payload['two_port_recip_err']:.1e} "
                f"| sha256={payload['yagi_sha256'][:16]} | html={payload['html_len']}B"
            )

        base = results["js"]
        for t in ("wasm-gc", "native"):
            cur = results[t]
            for k in (
                "yagi_certified",
                "yagi_sha256",
                "gs_within_1e12",
                "two_port_passive",
                "three_port_ports",
                "three_port_passive",
                "synth_v_count",
                "lpda_nf_count",
            ):
                assert cur[k] == base[k], f"Cross-backend mismatch on {k}: js={base[k]} vs {t}={cur[k]}"
            for fk in (
                "dipole_r_in_ohm",
                "dipole_directivity_dbi",
                "monopole_r_in_ohm",
                "monopole_directivity_dbi",
                "yagi_directivity_dbi",
                "yagi_fb_db",
                "gs_unit_rel_diff",
                "two_port_z12_re",
                "two_port_z12_im",
                "two_port_s21_db",
                "two_port_recip_err",
                "gp_r_in_ohm",
                "gp_vswr",
                "three_port_recip_err",
                "lpda_directivity_dbi",
                "lpda_poynting_err",
                "lpda_nf_max_e",
                "dipole_rcs_lambda2",
                "dipole_optical_err",
            ):
                assert abs(cur[fk] - base[fk]) < 1e-11, (
                    f"Float mismatch on {fk}: js={base[fk]} vs {t}={cur[fk]}"
                )

    print("PASS Standalone public-package consumer verified identical on JS, Wasm-GC, and Native!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
