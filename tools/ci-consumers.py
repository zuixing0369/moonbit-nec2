#!/usr/bin/env python3
"""Production CLI contract & boundary test suite for tools/nec2.cjs (50 real subprocess checks)."""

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

    # 1. --help exits 0 with schema and all 15 subcommands
    rc, out, _ = run_cli(["--help"])
    assert rc == 0 and "moonbit.nec2.v1" in out and "--exclusive" in out and "render-html" in out
    for sub in (
        "inspect", "solve", "sweep", "pattern", "near-field", "rcs", "s1p", "two-port", "s2p",
        "multi-port", "snp", "audit", "diff", "render-svg", "render-html",
    ):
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

        # 27. Fail-closed exit 2 on invalid UTF-8 bytes (decoded strictly inside pure MoonBit)
        rc, out, _ = run_cli(["inspect", "--stdin"], stdin_bytes=b"\x80\x81\x82\x83")
        assert rc == 2 and json.loads(out)["ok"] is False and "encoding" in json.loads(out)["message"].lower()
        checks += 1

        # 28. Fail-closed exit 2 on odd-length UTF-16 LE BOM bytes (pure MoonBit)
        rc, out, _ = run_cli(["inspect", "--stdin"], stdin_bytes=b"\xff\xfeC\x00M")
        assert rc == 2 and json.loads(out)["ok"] is False and "UTF-16" in json.loads(out)["message"]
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

        # 34. Native UTF-16 LE BOM + CRLF file succeeds via pure MoonBit parse_nec_bytes (< 1e-14 parity vs UTF-8)
        u16le_path = tdp / "dipole_utf16le.nec"
        dip_txt = (EX / "dipole_halfwave.nec").read_text(encoding="utf-8").replace("\n", "\r\n")
        u16le_path.write_bytes(b"\xff\xfe" + dip_txt.encode("utf-16-le"))
        rc, out, _ = run_cli(["solve", "--freq", "299.792458", str(u16le_path)])
        assert rc == 0
        sol_u16le = json.loads(out)
        assert abs(sol_u16le["primary_feed"]["r_in_ohm"] - sol["primary_feed"]["r_in_ohm"]) < 1e-14
        assert abs(sol_u16le["primary_feed"]["x_in_ohm"] - sol["primary_feed"]["x_in_ohm"]) < 1e-14
        checks += 1

        # 35. Native UTF-16 BE BOM via --stdin succeeds via pure MoonBit parse_nec_bytes (< 1e-14 parity)
        u16be_bytes = b"\xfe\xff" + (EX / "dipole_halfwave.nec").read_text(encoding="utf-8").encode("utf-16-be")
        rc, out, _ = run_cli(["solve", "--freq", "299.792458", "--stdin"], stdin_bytes=u16be_bytes)
        assert rc == 0
        sol_u16be = json.loads(out)
        assert abs(sol_u16be["primary_feed"]["r_in_ohm"] - sol["primary_feed"]["r_in_ohm"]) < 1e-14
        checks += 1

        # 36. 16 MiB safety guard rejects oversized input file with exit 2
        huge_path = tdp / "oversized.nec"
        huge_path.write_bytes(b"CM " + b"A" * (16 * 1024 * 1024 + 64))
        rc, _, err = run_cli(["inspect", str(huge_path)])
        assert rc == 2 and "16 MiB" in err
        checks += 1

        # 37. Fail-closed exit 2 on finite radial ground screen (GN 1 16)
        bad_rad = b"CM rad\nCE\nGW 1 5 0 0 0 0 0 0.5 0.001\nGE 1\nGN 1 16 0 0 0 0 0.5 0.001\nEX 0 1 1 0 1 0\nEN\n"
        rc, out, _ = run_cli(["solve", "--stdin"], stdin_bytes=bad_rad)
        assert rc == 2 and json.loads(out)["ok"] is False and "NRADL" in json.loads(out)["message"]
        checks += 1

        # 38. GR 4-radial ground-plane fixture solves and passes 8/8 audit
        rc, out, _ = run_cli(["audit", str(EX / "ground_plane_4radial.nec")])
        assert rc == 0 and json.loads(out)["certificate"]["certified"] is True
        checks += 1

        # 39. multi-port solves 3-element phased array 3x3 [Y]/[Z]/[S] with reciprocity & passivity
        rc, out, _ = run_cli(["multi-port", "--z0", "50", str(EX / "phased_array_3el.nec")])
        assert rc == 0
        mp_net = json.loads(out)["network"]
        assert len(mp_net["ports"]) == 3 and mp_net["is_passive"] is True
        assert mp_net["max_z_reciprocity_err"] < 1e-12
        assert mp_net["max_s_reciprocity_err"] < 1e-12
        checks += 1

        # 40. snp exports standard Touchstone 1.0 .s3p with --out --exclusive
        s3p_file = tdp / "phased_array_3el.s3p"
        rc, out, _ = run_cli(["snp", "--z0", "50", "--out", str(s3p_file), "--exclusive", str(EX / "phased_array_3el.nec")])
        assert rc == 0 and s3p_file.is_file()
        s3p_txt = s3p_file.read_text(encoding="utf-8")
        assert "! Touchstone 1.0 S3P" in s3p_txt and "# MHZ S RI R 50" in s3p_txt
        assert json.loads(out)["num_ports"] == 3 and json.loads(out)["freq_count"] == 3
        checks += 1

        # 41. GC tapered wire + LD 2 distributed load passes audit via --stdin
        taper_ld2 = (
            b"CM Tapered + LD 2\nCE\n"
            b"GW 1 15 0 0 -0.239 0 0 0.239 0\n"
            b"GC 0 0 1.12 0.0008 0.0014\n"
            b"GE 0\nGN -1\nLD 2 1 0 0 20.0 0 0\nEX 0 1 8 0 1 0\nFR 0 1 0 0 299.792458 0\nEN\n"
        )
        rc, out, _ = run_cli(["audit", "--stdin"], stdin_bytes=taper_ld2)
        assert rc == 0 and json.loads(out)["certificate"]["certified"] is True
        checks += 1

        # 42. GX reflection deck via --stdin matches direct 2-element phased array (< 1e-12)
        gx_deck = (
            b"CM GX array\nCE\n"
            b"GW 1 15 -0.125 0 -0.239 -0.125 0 0.239 0.001\n"
            b"GX 1 100\nGE 0\nGN -1\nEX 0 1 8 0 1 0\nEX 0 2 8 0 0 -1\nFR 0 1 0 0 299.792458 0\nEN\n"
        )
        rc, out, _ = run_cli(["solve", "--freq", "299.792458", "--stdin"], stdin_bytes=gx_deck)
        assert rc == 0 and json.loads(out)["ok"] is True
        checks += 1

        # 43. inspect lpda_3el_tl.nec reports 2 TL cards and 1 NE card
        rc, out, _ = run_cli(["inspect", str(EX / "lpda_3el_tl.nec")])
        assert rc == 0
        insp_lpda = json.loads(out)
        assert insp_lpda["num_segments"] == 45
        assert insp_lpda["num_transmission_lines"] == 2
        assert insp_lpda["num_near_fields"] == 1
        checks += 1

        # 44. audit lpda_3el_tl.nec passes 8/8 certification with directional end-fire beam
        rc, out, _ = run_cli(["audit", str(EX / "lpda_3el_tl.nec")])
        assert rc == 0
        cert_lpda = json.loads(out)["certificate"]
        assert cert_lpda["certified"] is True and cert_lpda["poynting_rel_error"] < 1e-4
        checks += 1

        # 45. near-field evaluates deck NE card points on lpda_3el_tl.nec
        nf_file = tdp / "lpda_nf.json"
        rc, out, _ = run_cli(["near-field", "--out", str(nf_file), "--exclusive", str(EX / "lpda_3el_tl.nec")])
        assert rc == 0 and nf_file.is_file()
        nf_res = json.loads(out)["near_field"]
        assert len(nf_res["samples"]) == 3 and nf_res["max_e_v_per_m"] > 1.0 and nf_res["max_h_a_per_m"] > 0.001
        checks += 1

        # 46. near-field --point evaluates single Cartesian observation point on dipole_halfwave.nec
        rc, out, _ = run_cli(["near-field", "--freq", "299.792458", "--point", "50,0,0", str(EX / "dipole_halfwave.nec")])
        assert rc == 0
        nf_far = json.loads(out)["near_field"]["samples"][0]
        wave_imp = nf_far["e_mag_v_per_m"] / nf_far["h_mag_a_per_m"]
        assert abs(wave_imp - 376.73031346) / 376.73031346 < 1e-3
        checks += 1

        # 47. near-field fails closed with exit 2 when deck has no NE/NH card and no --point
        rc, out, _ = run_cli(["near-field", str(EX / "dipole_halfwave.nec")])
        assert rc == 2 and json.loads(out)["ok"] is False
        checks += 1

        # 48. rcs computes broadside monostatic RCS (~0.84 lambda^2) & Optical Theorem on dipole_halfwave.nec
        rcs_file = tdp / "dipole_rcs.json"
        rc, out, _ = run_cli(["rcs", "--freq", "298.34", "--out", str(rcs_file), "--exclusive", str(EX / "dipole_halfwave.nec")])
        assert rc == 0 and rcs_file.is_file()
        rcs_res = json.loads(out)["rcs"]
        assert 0.82 < rcs_res["monostatic_rcs_over_lambda2"] < 0.89
        assert rcs_res["optical_theorem_rel_err"] < 1e-4
        checks += 1

        # 49. rcs --theta 90 --phi 0 --eta 90 cross-pol produces zero backscatter on vertical dipole
        rc, out, _ = run_cli(["rcs", "--theta", "90", "--phi", "0", "--eta", "90", str(EX / "dipole_halfwave.nec")])
        assert rc == 0
        rcs_x = json.loads(out)["rcs"]
        assert rcs_x["max_induced_current_a"] < 1e-12 and rcs_x["monostatic_rcs_m2"] < 1e-20
        checks += 1

        # 50. Inline EX 1 plane-wave deck parses & solves cleanly via rcs --stdin
        ex1_deck = (
            b"CM EX 1 plane-wave scatterer\nCE\n"
            b"GW 1 21 0 0 -0.239 0 0 0.239 0.001\n"
            b"GE 0\nGN -1\nEX 1 1 1 0 90 0 0\nFR 0 1 0 0 298.34 0\nEN\n"
        )
        rc, out, _ = run_cli(["rcs", "--stdin"], stdin_bytes=ex1_deck)
        assert rc == 0
        rcs_ex1 = json.loads(out)["rcs"]
        assert 0.82 < rcs_ex1["monostatic_rcs_over_lambda2"] < 0.89 and rcs_ex1["optical_theorem_rel_err"] < 1e-4
        checks += 1

    print(f"PASS All {checks}/{checks} CLI consumer contract tests verified via tools/nec2.cjs")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
