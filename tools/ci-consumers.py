#!/usr/bin/env python3
"""Production CLI contract & boundary test suite for tools/nec2.cjs (33 real subprocess checks)."""

from __future__ import annotations

import json
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CLI = ROOT / "tools" / "nec2.cjs"
EX = ROOT / "examples"


def run_cli(args, cwd: Path = ROOT, stdin_bytes: bytes | None = None):
    proc = subprocess.run(
        ["node", str(CLI), *args],
        cwd=str(cwd),
        input=stdin_bytes,
        capture_output=True,
    )
    return (
        proc.returncode,
        proc.stdout.decode("utf-8", errors="replace"),
        proc.stderr.decode("utf-8", errors="replace"),
    )


def main() -> int:
    checks = 0

    # 1. --help exits 0 with schema and all 11 subcommands
    rc, out, _ = run_cli(["--help"])
    assert rc == 0 and "moonbit.nec2.v1" in out and "--exclusive" in out and "render-html" in out
    for sub in ("inspect", "solve", "sweep", "pattern", "s1p", "two-port", "s2p", "audit", "diff", "render-svg", "render-html"):
        assert sub in out
    checks += 1

    with tempfile.TemporaryDirectory(prefix="nec2-cli-") as td:
        tdp = Path(td)

        # 2. inspect dipole_halfwave.nec
        rc, out, _ = run_cli(["inspect", str(EX / "dipole_halfwave.nec")])
        assert rc == 0
        insp = json.loads(out)
        assert insp["ok"] is True and insp["schema"] == "moonbit.nec2.v1"
        assert insp["num_segments"] == 21 and insp["pec_ground"] is False
        assert len(insp["canonical_sha256_hex"]) == 64
        checks += 1

        # 3. inspect monopole_pec.nec reports PEC ground active
        rc, out, _ = run_cli(["inspect", str(EX / "monopole_pec.nec")])
        assert rc == 0
        insp_m = json.loads(out)
        assert insp_m["pec_ground"] is True and insp_m["num_segments"] == 11
        checks += 1

        # 4. inspect with --out --exclusive writes identical JSON
        insp_json = tdp / "inspect.json"
        rc, out, _ = run_cli(["inspect", "--out", str(insp_json), "--exclusive", str(EX / "dipole_halfwave.nec")])
        assert rc == 0 and json.loads(insp_json.read_text(encoding="utf-8")) == json.loads(out)
        checks += 1

        # 5. --exclusive refuses overwrite on second run (exit 2)
        rc, _, err = run_cli(["inspect", "--out", str(insp_json), "--exclusive", str(EX / "dipole_halfwave.nec")])
        assert rc == 2 and "exclusive publish" in err
        checks += 1

        # 6. solve half-wave dipole at center frequency
        rc, out, _ = run_cli(["solve", "--freq", "299.792458", str(EX / "dipole_halfwave.nec")])
        assert rc == 0
        sol = json.loads(out)
        assert sol["ok"] is True
        assert 70.0 < sol["primary_feed"]["r_in_ohm"] < 76.0
        assert abs(sol["pattern_summary"]["max_directivity_dbi"] - 2.15) < 0.05
        assert sol["poynting_rel_error"] < 1e-4
        checks += 1

        # 7. solve monopole over PEC ground
        rc, out, _ = run_cli(["solve", "--freq", "299.792458", str(EX / "monopole_pec.nec")])
        assert rc == 0
        sol_m = json.loads(out)
        assert 35.0 < sol_m["primary_feed"]["r_in_ohm"] < 38.0
        assert abs(sol_m["pattern_summary"]["max_directivity_dbi"] - 5.15) < 0.05
        checks += 1

        # 8. solve 3-element Yagi-Uda directional beam
        rc, out, _ = run_cli(["solve", str(EX / "yagi_3el.nec")])
        assert rc == 0
        sol_y = json.loads(out)
        assert sol_y["pattern_summary"]["max_directivity_dbi"] > 8.2
        assert sol_y["pattern_summary"]["front_to_back_db"] > 19.0
        checks += 1

        # 9. sweep returns 9-point impedance & VSWR table for dipole
        rc, out, _ = run_cli(["sweep", "--z0", "50", str(EX / "dipole_halfwave.nec")])
        assert rc == 0
        sw = json.loads(out)
        assert len(sw["sweep"]) == 9 and sw["min_vswr"] < 1.6
        checks += 1

        # 10. pattern returns full 3D pattern grid + E/H cuts
        rc, out, _ = run_cli(["pattern", "--freq", "299.792458", str(EX / "yagi_3el.nec")])
        assert rc == 0
        pat = json.loads(out)["pattern"]
        assert len(pat["e_plane_cut"]) == 72 and len(pat["h_plane_cut"]) == 72
        assert len(pat["points"]) == 37 * 37
        checks += 1

        # 11. s1p exports standard Touchstone 1.0 file with --out --exclusive
        s1p_file = tdp / "dipole.s1p"
        rc, out, _ = run_cli(["s1p", "--z0", "50", "--out", str(s1p_file), "--exclusive", str(EX / "dipole_halfwave.nec")])
        assert rc == 0 and s1p_file.is_file()
        s1p_txt = s1p_file.read_text(encoding="utf-8")
        assert "# MHZ S RI R 50" in s1p_txt and "299.792458" in s1p_txt
        assert json.loads(out)["freq_count"] == 9
        checks += 1

        # 12. s1p to stdout without --out
        rc, out, _ = run_cli(["s1p", str(EX / "yagi_3el.nec")])
        assert rc == 0 and "# MHZ S RI R 50" in out
        checks += 1

        # 13. audit passes (exit 0) on loaded copper dipole with default gates
        rc, out, _ = run_cli(["audit", str(EX / "dipole_loaded_copper.nec")])
        assert rc == 0
        cert = json.loads(out)["certificate"]
        assert cert["certified"] is True and len(cert["checks"]) == 8
        assert 0.72 < cert["radiation_efficiency"] < 0.76
        checks += 1

        # 14. audit fails with exit 3 when strict min-efficiency exceeds loaded dipole efficiency
        rc, out, _ = run_cli(["audit", "--min-efficiency", "0.90", str(EX / "dipole_loaded_copper.nec")])
        assert rc == 3
        cert_fail = json.loads(out)["certificate"]
        assert cert_fail["certified"] is False
        assert "efficiency_physical_bounds" in cert_fail["failed_checks"]
        checks += 1

        # 15. audit fails with exit 3 on coarse-mesh antenna deck
        coarse = b"CM Coarse\nCE\nGW 1 3 0 0 -0.3 0 0 0.3 0.001\nGE 0\nGN -1\nEX 0 1 2 0 1 0\nFR 0 1 0 0 299.792458 0\nEN\n"
        rc, out, _ = run_cli(["audit", "--stdin"], stdin_bytes=coarse)
        assert rc == 3 and "thin_wire_segment_lambda" in json.loads(out)["certificate"]["failed_checks"]
        checks += 1

        # 16. diff meters vs GS-scaled centimeters passes < 1e-12 (exit 0)
        rc, out, _ = run_cli([
            "diff", "--max-z-rel", "1e-12", "--max-vswr", "1e-12", "--max-gain-db", "1e-12",
            str(EX / "dipole_halfwave.nec"), str(EX / "dipole_scaled_cm.nec"),
        ])
        assert rc == 0 and json.loads(out)["diff"]["within_tolerance"] is True
        checks += 1

        # 17. diff meters vs GS-scaled inches passes < 1e-12 (exit 0)
        rc, out, _ = run_cli([
            "diff", "--max-z-rel", "1e-12", "--max-vswr", "1e-12", "--max-gain-db", "1e-12",
            str(EX / "dipole_halfwave.nec"), str(EX / "dipole_scaled_inches.nec"),
        ])
        assert rc == 0 and json.loads(out)["diff"]["within_tolerance"] is True
        checks += 1

        # 18. diff distinct antennas fails tolerance gate with exit 3
        rc, out, _ = run_cli(["diff", "--max-z-rel", "0.01", str(EX / "dipole_halfwave.nec"), str(EX / "monopole_pec.nec")])
        assert rc == 3 and json.loads(out)["diff"]["within_tolerance"] is False
        checks += 1

        # 19. render-svg --mode polar to file with --exclusive
        polar_svg = tdp / "polar.svg"
        rc, out, _ = run_cli(["render-svg", "--mode", "polar", "--out", str(polar_svg), "--exclusive", str(EX / "yagi_3el.nec")])
        assert rc == 0 and polar_svg.read_text(encoding="utf-8").startswith("<svg ")
        assert json.loads(out)["mode"] == "polar"
        checks += 1

        # 20. render-svg --mode smith to stdout
        rc, out, _ = run_cli(["render-svg", "--mode", "smith", str(EX / "dipole_halfwave.nec")])
        assert rc == 0 and out.startswith("<svg ") and "smith-clip" in out
        checks += 1

        # 21. render-svg --mode vswr to stdout
        rc, out, _ = run_cli(["render-svg", "--mode", "vswr", str(EX / "dipole_halfwave.nec")])
        assert rc == 0 and out.startswith("<svg ") and "VSWR 2:1" in out
        checks += 1

        # 22. render-html writes self-contained offline HTML5 datasheet
        html_file = tdp / "yagi.html"
        rc, out, _ = run_cli(["render-html", "--out", str(html_file), "--exclusive", str(EX / "yagi_3el.nec")])
        assert rc == 0 and json.loads(out)["certified"] is True
        html_txt = html_file.read_text(encoding="utf-8")
        assert html_txt.startswith("<!DOCTYPE html>") and "AUDIT CERTIFIED" in html_txt and "# MHZ S RI R 50" in html_txt
        checks += 1

        # 23. --stdin with UTF-8 BOM and CRLF line endings works seamlessly
        bom_crlf = b"\xef\xbb\xbf" + (EX / "dipole_halfwave.nec").read_bytes().replace(b"\n", b"\r\n")
        rc, out, _ = run_cli(["inspect", "--stdin"], stdin_bytes=bom_crlf)
        assert rc == 0 and json.loads(out)["num_segments"] == 21
        checks += 1

        # 24. '-' positional stdin alias works identically
        rc, out, _ = run_cli(["solve", "-"], stdin_bytes=(EX / "dipole_halfwave.nec").read_bytes())
        assert rc == 0 and json.loads(out)["ok"] is True
        checks += 1

        # 25. Fail-closed exit 2 on unsupported card (SP)
        bad_card = b"CM bad\nCE\nSP 0 0 0 0 0 0\nGE 0\nEN\n"
        rc, out, _ = run_cli(["inspect", "--stdin"], stdin_bytes=bad_card)
        assert rc == 2 and json.loads(out)["ok"] is False
        checks += 1

        # 26. Fail-closed exit 2 on unsupported Sommerfeld ground (GN 2)
        bad_gn = b"CM bad gn\nCE\nGW 1 5 0 0 0 0 0 0.5 0.001\nGE 0\nGN 2 0 0 0 13 0.005\nEX 0 1 1 0 1 0\nEN\n"
        rc, out, _ = run_cli(["solve", "--stdin"], stdin_bytes=bad_gn)
        assert rc == 2 and json.loads(out)["ok"] is False
        checks += 1

        # 27. Fail-closed exit 2 on invalid UTF-8 bytes
        rc, _, err = run_cli(["inspect", "--stdin"], stdin_bytes=b"\xff\xfe\x80\x81")
        assert rc == 2 and ("UTF-16" in err or "UTF-8" in err)
        checks += 1

        # 28. Fail-closed exit 2 on raw UTF-16 LE BOM
        rc, _, err = run_cli(["inspect", "--stdin"], stdin_bytes=b"\xff\xfeC\x00M\x00")
        assert rc == 2 and "UTF-16" in err
        checks += 1

        # 29. Fail-closed exit 2 on missing input file / --exclusive without --out
        rc1, _, _ = run_cli(["inspect", str(tdp / "nonexistent.nec")])
        rc2, _, _ = run_cli(["inspect", "--exclusive", str(EX / "dipole_halfwave.nec")])
        assert rc1 == 2 and rc2 == 2
        checks += 1

        # 30. two-port mutual impedance & Lorentz reciprocity on 2-element phased array
        rc, out, _ = run_cli(["two-port", "--z0", "50", str(EX / "phased_array_2el.nec")])
        assert rc == 0
        tp_net = json.loads(out)["network"]
        assert tp_net["is_passive"] is True
        assert tp_net["max_z_reciprocity_err"] < 1e-12
        assert tp_net["max_s_reciprocity_err"] < 1e-12
        assert len(tp_net["points"]) == 5
        checks += 1

        # 31. s2p Touchstone 1.0 export with --out --exclusive
        s2p_file = tdp / "phased_array.s2p"
        rc, out, _ = run_cli(["s2p", "--z0", "50", "--out", str(s2p_file), "--exclusive", str(EX / "phased_array_2el.nec")])
        assert rc == 0 and s2p_file.is_file()
        s2p_txt = s2p_file.read_text(encoding="utf-8")
        assert "# MHZ S RI R 50" in s2p_txt and "299.792458" in s2p_txt
        data_rows = [ln.split() for ln in s2p_txt.splitlines() if ln.strip() and not ln.startswith(("!", "#"))]
        assert len(data_rows) == 5 and all(len(r) == 9 for r in data_rows)
        assert json.loads(out)["max_z_reciprocity_err"] < 1e-12
        checks += 1

        # 32. s2p to stdout on 2-element phased array
        rc, out, _ = run_cli(["s2p", str(EX / "phased_array_2el.nec")])
        assert rc == 0 and "# MHZ S RI R 50" in out
        checks += 1

        # 33. two-port fails closed with exit 2 on single-port dipole deck
        rc, out, _ = run_cli(["two-port", str(EX / "dipole_halfwave.nec")])
        assert rc == 2 and json.loads(out)["ok"] is False
        checks += 1

    print(f"PASS All {checks}/{checks} CLI consumer contract tests verified via tools/nec2.cjs")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
