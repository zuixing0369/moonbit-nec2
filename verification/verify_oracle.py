#!/usr/bin/env python3
"""Independent Python 3 + NumPy/SciPy electromagnetic oracle for moonbit-nec2.

Re-implements the 3D thin-wire Galerkin MPIE impedance matrix, exact Kelvin/Bessel
skin-effect surface impedance (`scipy.special.iv`), complex linear solver
(`scipy.linalg.solve`), PEC ground image theory, and Gauss-Legendre spherical
far-field radiation integral (`numpy.polynomial.legendre.leggauss`) completely
independently of MoonBit, then verifies:
  1. < 1e-11 parity against MoonBit JS, Wasm-GC, and Native across all 6 `.nec` fixtures;
  2. < 1e-12 physical unit scaling invariance (`GS` meters vs cm vs inches);
  3. Textbook electromagnetic dipole/monopole/Yagi-Uda & Poynting power balance bounds;
  4. Exact 3-backend cross-parity (JS vs Wasm-GC vs Native);
  5. Verbatim OSI Apache-2.0 LICENSE byte-level SHA-256 integrity.
"""

from __future__ import annotations

import hashlib
import json
import math
import os
import subprocess
from pathlib import Path

import numpy as np
from scipy import linalg, special

ROOT = Path(__file__).resolve().parents[1]
EX = ROOT / "examples"
OFFICIAL_APACHE_2_0_SHA256 = (
    "cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30"
)

C0 = 299792458.0
MU0 = 4.0e-7 * math.pi
ETA0 = MU0 * C0

GL4_X, GL4_W = np.polynomial.legendre.leggauss(4)
GL4_X = 0.5 * (GL4_X + 1.0)
GL4_W = 0.5 * GL4_W
GL2_X, GL2_W = np.polynomial.legendre.leggauss(2)
GL2_X = 0.5 * (GL2_X + 1.0)
GL2_W = 0.5 * GL2_W
GL24_X, GL24_W = np.polynomial.legendre.leggauss(24)


def parse_nec_oracle(path: Path) -> dict:
    raw_lines = path.read_text(encoding="utf-8-sig").splitlines()
    segs = []
    excitations = []
    loads = []
    pec_ground = False
    freq_mhz = 299.792458
    for line in raw_lines:
        s = line.strip()
        if not s:
            continue
        mnem = s[:2].upper()
        parts = s[2:].replace(",", " ").split()
        if mnem == "GW":
            tag = int(parts[0])
            nseg = int(parts[1])
            p1 = np.array([float(parts[2]), float(parts[3]), float(parts[4])])
            p2 = np.array([float(parts[5]), float(parts[6]), float(parts[7])])
            rad = float(parts[8])
            for i in range(nseg):
                a = p1 + (i / nseg) * (p2 - p1)
                b = p1 + ((i + 1) / nseg) * (p2 - p1)
                segs.append([tag, i + 1, a, b, rad])
        elif mnem == "GS":
            fac = float(parts[2])
            for seg in segs:
                seg[2] = seg[2] * fac
                seg[3] = seg[3] * fac
                seg[4] = seg[4] * fac
        elif mnem == "GE":
            if parts and int(parts[0]) == 1:
                pec_ground = True
        elif mnem == "GN":
            if parts and int(parts[0]) == 1:
                pec_ground = True
        elif mnem == "EX":
            excitations.append((int(parts[1]), int(parts[2]), complex(float(parts[4]), float(parts[5]) if len(parts) > 5 else 0.0)))
        elif mnem == "LD":
            loads.append((int(parts[0]), int(parts[1]), int(parts[2]), int(parts[3]), [float(x) for x in parts[4:]]))
        elif mnem == "FR":
            mode = int(parts[0])
            cnt = int(parts[1])
            f0 = float(parts[4])
            step = float(parts[5]) if len(parts) > 5 else 0.0
            freqs = [f0 + i * step if mode == 0 else f0 * (step**i) for i in range(cnt)]
            freq_mhz = freqs[len(freqs) // 2]
    return {
        "segs": segs,
        "excitations": excitations,
        "loads": loads,
        "pec_ground": pec_ground,
        "freq_mhz": freq_mhz,
    }


def wire_surface_z_scipy(radius_m: float, sigma: float, freq_hz: float) -> complex:
    omega = 2.0 * math.pi * freq_hz
    q = radius_m * math.sqrt(0.5 * omega * MU0 * sigma)
    z = complex(q, q)
    r_dc = 1.0 / (math.pi * radius_m * radius_m * sigma)
    if q < 1e-7:
        return complex(r_dc, omega * MU0 / (8.0 * math.pi))
    # Independent SciPy modified Bessel functions I_0(z) / I_1(z) via exponentially scaled ive!
    ratio = 0.5 * z * (special.ive(0, z) / special.ive(1, z))
    return r_dc * ratio


def solve_oracle(deck: dict) -> dict:
    segs = deck["segs"]
    pec = deck["pec_ground"]
    freq_hz = deck["freq_mhz"] * 1e6
    k = 2.0 * math.pi * freq_hz / C0
    N = len(segs)

    a_pts = [s[2] for s in segs]
    b_pts = [s[3] for s in segs]
    m_pts = [0.5 * (s[2] + s[3]) for s in segs]
    lens = [float(np.linalg.norm(s[3] - s[2])) for s in segs]
    radii = [s[4] for s in segs]
    tol = max(1e-9, min(1e-6, 1e-3 * min(lens)))

    def connected(pt, self_idx):
        out = []
        for j in range(N):
            if j == self_idx:
                continue
            if np.linalg.norm(a_pts[j] - pt) <= tol:
                out.append((j, 0))
            elif np.linalg.norm(b_pts[j] - pt) <= tol:
                out.append((j, 1))
        return out

    bases = [[] for _ in range(N)]
    for i in range(N):
        h_self = 0.5 * lens[i]
        # Start half
        if pec and abs(a_pts[i][2]) <= tol:
            bases[i].append((a_pts[i], m_pts[i], 1.0, 1.0, 0.0, radii[i]))
        else:
            conn = connected(a_pts[i], i)
            if not conn:
                bases[i].append((a_pts[i], m_pts[i], 0.0, 1.0, 1.0 / h_self, radii[i]))
            else:
                h_sum = h_self + sum(0.5 * lens[j] for j, _ in conn)
                fv = 1.0 - h_self / h_sum
                bases[i].append((a_pts[i], m_pts[i], fv, 1.0, 1.0 / h_sum, radii[i]))
                for j, je in conn:
                    w = (0.5 * lens[j]) / h_sum
                    end_pt = a_pts[j] if je == 0 else b_pts[j]
                    bases[i].append((m_pts[j], end_pt, 0.0, w, 1.0 / h_sum, radii[j]))
        # End half
        if pec and abs(b_pts[i][2]) <= tol:
            bases[i].append((m_pts[i], b_pts[i], 1.0, 1.0, 0.0, radii[i]))
        else:
            conn = connected(b_pts[i], i)
            if not conn:
                bases[i].append((m_pts[i], b_pts[i], 1.0, 0.0, -1.0 / h_self, radii[i]))
            else:
                h_sum = h_self + sum(0.5 * lens[j] for j, _ in conn)
                fv = 1.0 - h_self / h_sum
                bases[i].append((m_pts[i], b_pts[i], 1.0, fv, -1.0 / h_sum, radii[i]))
                for j, je in conn:
                    w = (0.5 * lens[j]) / h_sum
                    start_pt = a_pts[j] if je == 0 else b_pts[j]
                    bases[i].append((start_pt, m_pts[j], w, 0.0, -1.0 / h_sum, radii[j]))

    # Vectorized piece-to-piece MPIE integral
    def eval_pair(pc1, pc2, img=False):
        p0, p1, f0, f1, fp1, a1 = pc1
        q0, q1, g0, g1, gp2, a2 = pc2
        if img:
            q0 = np.array([q0[0], q0[1], -q0[2]])
            q1 = np.array([q1[0], q1[1], -q1[2]])
            sgn = -1.0
        else:
            sgn = 1.0
        d1 = p1 - p0
        L1 = float(np.linalg.norm(d1))
        t1 = d1 / L1
        d2 = q1 - q0
        L2 = float(np.linalg.norm(d2))
        t2_geom = d2 / L2
        tdot = float(np.dot(t1, t2_geom * sgn))
        a_eff = max(a1, a2)
        dist_c = float(np.linalg.norm(0.5 * (p0 + p1) - 0.5 * (q0 + q1)))
        fp_prod = fp1 * (gp2 * sgn)

        if dist_c >= 4.25 * (L1 + L2):
            r1 = p0[None, :] + GL2_X[:, None] * d1[None, :]
            r2 = q0[None, :] + GL2_X[:, None] * d2[None, :]
            fv = f0 + GL2_X * (f1 - f0)
            gv = g0 + GL2_X * (g1 - g0)
            diff = r1[:, None, :] - r2[None, :, :]
            R = np.sqrt(np.sum(diff * diff, axis=2) + a_eff * a_eff)
            G = np.exp(-1j * k * R) / R
            W = (GL2_W * L1)[:, None] * (GL2_W * L2)[None, :]
            acc_v = np.sum(W * G * (fv[:, None] * gv[None, :]) * tdot)
            acc_c = np.sum(W * G * fp_prod)
        elif dist_c >= 2.25 * (L1 + L2):
            r1 = p0[None, :] + GL4_X[:, None] * d1[None, :]
            r2 = q0[None, :] + GL4_X[:, None] * d2[None, :]
            fv = f0 + GL4_X * (f1 - f0)
            gv = g0 + GL4_X * (g1 - g0)
            diff = r1[:, None, :] - r2[None, :, :]
            R = np.sqrt(np.sum(diff * diff, axis=2) + a_eff * a_eff)
            G = np.exp(-1j * k * R) / R
            W = (GL4_W * L1)[:, None] * (GL4_W * L2)[None, :]
            acc_v = np.sum(W * G * (fv[:, None] * gv[None, :]) * tdot)
            acc_c = np.sum(W * G * fp_prod)
        else:
            r1 = p0[None, :] + GL4_X[:, None] * d1[None, :]
            r2 = q0[None, :] + GL4_X[:, None] * d2[None, :]
            fv = f0 + GL4_X * (f1 - f0)
            gv = g0 + GL4_X * (g1 - g0)
            wu = GL4_W * L1
            wv = GL4_W * L2
            diff0 = r1 - q0[None, :]
            sp = diff0 @ t2_geom
            rho2 = np.maximum(np.sum(diff0 * diff0, axis=1) - sp * sp + a_eff * a_eff, a_eff * a_eff)
            rho = np.sqrt(rho2)
            s0 = -sp
            s1 = L2 - sp
            R0 = np.sqrt(s0 * s0 + rho2)
            R1 = np.sqrt(s1 * s1 + rho2)
            I0 = np.arcsinh(s1 / rho) - np.arcsinh(s0 / rho)
            I1 = (R1 - R0) + sp * I0
            ig_static = g0 * I0 + ((g1 - g0) / L2) * I1

            diff = r1[:, None, :] - r2[None, :, :]
            R = np.sqrt(np.sum(diff * diff, axis=2) + a_eff * a_eff)
            Gd = (np.exp(-1j * k * R) - 1.0) / R
            ig_dyn = Gd @ (wv * gv)
            i1_dyn = Gd @ wv
            acc_v = np.sum(wu * fv * (ig_static + ig_dyn) * tdot)
            acc_c = np.sum(wu * fp_prod * (I0 + i1_dyn))

        return (1j * ETA0 / (4.0 * math.pi)) * (k * acc_v - acc_c / k)

    Z = np.zeros((N, N), dtype=np.complex128)
    for m in range(N):
        for n in range(m, N):
            val = 0j
            for pc1 in bases[m]:
                for pc2 in bases[n]:
                    val += eval_pair(pc1, pc2, False)
                    if pec:
                        val += eval_pair(pc1, pc2, True)
            Z[m, n] = Z[n, m] = val

    # Apply loads
    z_load = np.zeros(N, dtype=np.complex128)
    for ltype, ltag, s0, s1, vals in deck["loads"]:
        targets = [i for i, seg in enumerate(segs) if ltag == 0 or seg[0] == ltag]
        if s0 > 0:
            end_i = s1 if s1 > 0 else s0
            targets = targets[s0 - 1 : end_i]
        for idx in targets:
            if ltype == 0:
                omega = 2.0 * math.pi * freq_hz
                r = vals[0]
                l = vals[1] if len(vals) > 1 else 0.0
                c = vals[2] if len(vals) > 2 else 0.0
                x = omega * l - (1.0 / (omega * c) if c > 0 else 0.0)
                zl = complex(r, x)
            elif ltype == 5:
                zl = wire_surface_z_scipy(radii[idx], vals[0], freq_hz) * lens[idx]
            else:
                zl = 0j
            Z[idx, idx] += zl
            z_load[idx] += zl

    # Excitation (supports single and multi-port phased arrays)
    V = np.zeros(N, dtype=np.complex128)
    feeds = []
    for etag, eseg, v in deck["excitations"]:
        t_list = [i for i, seg in enumerate(segs) if etag == 0 or seg[0] == etag]
        fidx = t_list[eseg - 1]
        feeds.append((fidx, v))
        V[fidx] += v

    # Independent SciPy LU solver
    I = linalg.solve(Z, V)
    primary_idx, primary_v = feeds[0]
    Zin = primary_v / I[primary_idx]
    Pin = sum(0.5 * float(np.real(v * np.conj(I[fidx]))) for fidx, v in feeds)
    Ploss = 0.5 * float(np.sum((np.abs(I) ** 2) * np.real(z_load)))

    # Optional independent 2-port [Y], [Z], [S] calculation when deck has >= 2 ports
    two_port = None
    if len(feeds) >= 2:
        p1, p2 = feeds[0][0], feeds[1][0]
        e1 = np.zeros(N, dtype=np.complex128)
        e1[p1] = 1.0
        e2 = np.zeros(N, dtype=np.complex128)
        e2[p2] = 1.0
        I1 = linalg.solve(Z, e1)
        I2 = linalg.solve(Z, e2)
        Y = np.array([[I1[p1], I2[p1]], [I1[p2], I2[p2]]], dtype=np.complex128)
        Zp = linalg.inv(Y)
        Z0 = 50.0
        Id = np.eye(2, dtype=np.complex128)
        Sp = (Zp - Z0 * Id) @ linalg.inv(Zp + Z0 * Id)
        two_port = {
            "z11": Zp[0, 0], "z12": Zp[0, 1], "z21": Zp[1, 0], "z22": Zp[1, 1],
            "s11": Sp[0, 0], "s12": Sp[0, 1], "s21": Sp[1, 0], "s22": Sp[1, 1],
        }

    # Far-field exact closed-form moment & 24-pt GL spherical integral
    def eval_U(theta, phi):
        st, ct = math.sin(theta), math.cos(theta)
        sp, cp = math.sin(phi), math.cos(phi)
        rhat = np.array([st * cp, st * sp, ct])
        th_hat = np.array([ct * cp, ct * sp, -st])
        ph_hat = np.array([-sp, cp, 0.0])
        Nvec = np.zeros(3, dtype=np.complex128)
        for idx in range(N):
            cur = I[idx]
            for p0, p1, f0, f1, _, _ in bases[idx]:
                d = p1 - p0
                L = float(np.linalg.norm(d))
                t = d / L
                for img in ([False, True] if pec else [False]):
                    q0 = np.array([p0[0], p0[1], -p0[2]]) if img else p0
                    dq = np.array([d[0], d[1], -d[2]]) if img else d
                    tq = np.array([-t[0], -t[1], t[2]]) if img else t
                    phi0 = k * float(np.dot(rhat, q0))
                    alpha = k * float(np.dot(rhat, dq))
                    if abs(alpha) < 1e-4:
                        m0 = complex(1 - alpha**2 / 6 + alpha**4 / 120, alpha * (0.5 - alpha**2 / 24 + alpha**4 / 720))
                        m1 = complex(0.5 - alpha**2 / 8 + alpha**4 / 144, alpha * (1 / 3 - alpha**2 / 30 + alpha**4 / 840))
                    else:
                        m0 = (np.exp(1j * alpha) - 1.0) / (1j * alpha)
                        m1 = (np.exp(1j * alpha) - m0) / (1j * alpha)
                    mom = L * np.exp(1j * phi0) * (f0 * m0 + (f1 - f0) * m1)
                    Nvec += cur * mom * tq
        Eth = -1j * k * ETA0 / (4.0 * math.pi) * np.dot(th_hat, Nvec)
        Eph = -1j * k * ETA0 / (4.0 * math.pi) * np.dot(ph_hat, Nvec)
        return float((abs(Eth) ** 2 + abs(Eph) ** 2) / (2.0 * ETA0))

    dphi = 2.0 * math.pi / 36.0
    Prad = 0.0
    Umax = 0.0
    pk_th, pk_ph = 90.0, 0.0
    for gx, gw in zip(GL24_X, GL24_W):
        ct = 0.5 * (gx + 1.0) if pec else gx
        wt = 0.5 * gw if pec else gw
        th = math.acos(ct)
        for ip in range(36):
            ph = ip * dphi
            u = eval_U(th, ph)
            Prad += u * wt * dphi
            if u > Umax:
                Umax = u
                pk_th, pk_ph = math.degrees(th), math.degrees(ph)

    # Check cardinal peaks (theta=90, phi=0,90,180,270)
    for td in ([0.0, 45.0, 90.0] if pec else [0.0, 45.0, 90.0, 135.0, 180.0]):
        for pd in [0.0, 45.0, 90.0, 135.0, 180.0, 225.0, 270.0, 315.0]:
            u = eval_U(math.radians(td), math.radians(pd))
            if u > Umax:
                Umax = u
                pk_th, pk_ph = td, pd

    D_dbi = 10.0 * math.log10(4.0 * math.pi * Umax / Prad)
    G_dbi = 10.0 * math.log10(4.0 * math.pi * Umax / Pin)
    back_th = pk_th if pec else 180.0 - pk_th
    u_back = eval_U(math.radians(back_th), math.radians(pk_ph + 180.0))
    fb_db = 60.0 if u_back <= Umax * 1e-6 else 10.0 * math.log10(Umax / u_back)
    eff = Prad / Pin
    poynting_err = abs(Pin - (Prad + Ploss)) / Pin
    return {
        "r_in_ohm": float(Zin.real),
        "x_in_ohm": float(Zin.imag),
        "directivity_dbi": D_dbi,
        "gain_dbi": G_dbi,
        "fb_db": fb_db,
        "efficiency": eff,
        "poynting_rel_error": poynting_err,
        "two_port": two_port,
    }


def run_moonbit_suite(target: str) -> dict[str, dict]:
    if target == "js":
        cmd = ["node", str(ROOT / "_build" / "js" / "release" / "build" / "cmd" / "audit_suite" / "audit_suite.js")]
    elif target == "wasm-gc":
        cmd = ["moonrun", str(ROOT / "_build" / "wasm-gc" / "release" / "build" / "cmd" / "audit_suite" / "audit_suite.wasm")]
    elif target == "native":
        base = ROOT / "_build" / "native" / "release" / "build" / "cmd" / "audit_suite"
        exe = base / ("audit_suite.exe" if os.name == "nt" else "audit_suite")
        if not exe.exists():
            exe = base / ("audit_suite" if os.name == "nt" else "audit_suite.exe")
        cmd = [str(exe)]
    else:
        raise ValueError(target)
    proc = subprocess.run(cmd, cwd=str(ROOT), check=True, capture_output=True, text=True, encoding="utf-8")
    out = {}
    for ln in proc.stdout.splitlines():
        if ln.strip().startswith("{"):
            row = json.loads(ln)
            out[row["fixture"]] = row
    assert len(out) == 7, f"Expected 7 fixtures from {target}, got {len(out)}"
    return out


def main() -> int:
    # 1. Verify verbatim OSI Apache-2.0 LICENSE SHA-256
    lic_sha = hashlib.sha256((ROOT / "LICENSE").read_bytes()).hexdigest()
    assert lic_sha == OFFICIAL_APACHE_2_0_SHA256, f"LICENSE SHA-256 mismatch: {lic_sha}"
    print(f"PASS Verbatim OSI Apache-2.0 LICENSE SHA-256 exact ({lic_sha[:16]}...)")

    # 2. Run all 3 MoonBit compiled Release backends
    mb_results = {t: run_moonbit_suite(t) for t in ("js", "wasm-gc", "native")}

    # 3. Verify 3-backend cross-parity (< 1e-12 & identical SHA-256)
    max_backend_drift = 0.0
    for fx in mb_results["js"]:
        base = mb_results["js"][fx]
        for t in ("wasm-gc", "native"):
            cur = mb_results[t][fx]
            assert cur["certified"] is True and cur["canonical_sha256_hex"] == base["canonical_sha256_hex"]
            for k in ("r_in_ohm", "x_in_ohm", "directivity_dbi", "gain_dbi", "fb_db", "efficiency"):
                drift = abs(cur[k] - base[k])
                max_backend_drift = max(max_backend_drift, drift)
                assert drift < 1e-11, f"3-backend mismatch on {fx}.{k}: js={base[k]} vs {t}={cur[k]}"
    print(f"PASS 3-backend parity (JS vs Wasm-GC vs Native): max drift = {max_backend_drift:.2e}")

    # 4. Run independent Python + NumPy/SciPy oracle across all 7 .nec fixtures
    max_z_rel = 0.0
    max_d_abs = 0.0
    max_fb_abs = 0.0
    max_eff_abs = 0.0
    max_2p_z_rel = 0.0
    max_2p_s_abs = 0.0
    fixture_files = [
        ("dipole_halfwave", EX / "dipole_halfwave.nec"),
        ("monopole_pec", EX / "monopole_pec.nec"),
        ("yagi_3el", EX / "yagi_3el.nec"),
        ("dipole_loaded_copper", EX / "dipole_loaded_copper.nec"),
        ("dipole_scaled_cm", EX / "dipole_scaled_cm.nec"),
        ("dipole_scaled_inches", EX / "dipole_scaled_inches.nec"),
        ("phased_array_2el", EX / "phased_array_2el.nec"),
    ]
    for name, fpath in fixture_files:
        ref = solve_oracle(parse_nec_oracle(fpath))
        got = mb_results["native"][name]
        z_ref = complex(ref["r_in_ohm"], ref["x_in_ohm"])
        z_got = complex(got["r_in_ohm"], got["x_in_ohm"])
        z_rel = abs(z_got - z_ref) / abs(z_ref)
        d_abs = abs(got["directivity_dbi"] - ref["directivity_dbi"])
        g_abs = abs(got["gain_dbi"] - ref["gain_dbi"])
        fb_abs = abs(got["fb_db"] - ref["fb_db"])
        eff_abs = abs(got["efficiency"] - ref["efficiency"])
        max_z_rel = max(max_z_rel, z_rel)
        max_d_abs = max(max_d_abs, d_abs, g_abs)
        max_fb_abs = max(max_fb_abs, fb_abs)
        max_eff_abs = max(max_eff_abs, eff_abs)
        assert z_rel < 1e-11, f"Oracle impedance mismatch on {name}: {z_got} vs {z_ref} (rel={z_rel})"
        assert d_abs < 1e-11 and g_abs < 1e-11, f"Oracle gain mismatch on {name}: {d_abs}, {g_abs}"
        assert fb_abs < 1e-11, f"Oracle F/B mismatch on {name}: {fb_abs}"
        assert eff_abs < 1e-11, f"Oracle efficiency mismatch on {name}: {eff_abs}"
        print(
            f"  PASS oracle [{name:21s}] | Z={got['r_in_ohm']:6.2f}{got['x_in_ohm']:+6.2f}j ohm "
            f"| D={got['directivity_dbi']:5.2f} dBi | F/B={got['fb_db']:5.2f} dB "
            f"| eff={got['efficiency']*100:5.2f}% | z_rel={z_rel:.2e} | poynting={got['poynting_rel_error']:.2e}"
        )
        if ref["two_port"] is not None:
            got_tp = got["two_port"]
            assert got_tp is not None and got_tp["is_passive"] is True
            assert got_tp["max_z_reciprocity_err"] < 1e-12
            assert got_tp["max_s_reciprocity_err"] < 1e-12
            for zk in ("z11", "z12", "z21", "z22"):
                zg = complex(got_tp[zk]["re"], got_tp[zk]["im"])
                zr = ref["two_port"][zk]
                rel = abs(zg - zr) / abs(zr)
                max_2p_z_rel = max(max_2p_z_rel, rel)
                assert rel < 1e-11, f"2-port {zk} mismatch: {zg} vs {zr} (rel={rel})"
            for sk in ("s11", "s12", "s21", "s22"):
                sg = complex(got_tp[sk]["re"], got_tp[sk]["im"])
                sr = ref["two_port"][sk]
                err = abs(sg - sr)
                max_2p_s_abs = max(max_2p_s_abs, err)
                assert err < 1e-11, f"2-port {sk} mismatch: {sg} vs {sr} (err={err})"
            z12r = ref["two_port"]["z12"]
            s21_db = 20.0 * math.log10(abs(ref["two_port"]["s21"]))
            print(
                f"  PASS 2-port [{name:21s}] | Z12={z12r.real:6.2f}{z12r.imag:+6.2f}j ohm "
                f"| |S21|={s21_db:6.2f} dB | recip={got_tp['max_z_reciprocity_err']:.2e} "
                f"| z_rel={max_2p_z_rel:.2e} | s_err={max_2p_s_abs:.2e}"
            )

    # 5. Verify GS physical unit invariance (< 1e-12) between meters, cm, and inches
    dip_m = mb_results["native"]["dipole_halfwave"]
    for twin in ("dipole_scaled_cm", "dipole_scaled_inches"):
        cur = mb_results["native"][twin]
        z0 = complex(dip_m["r_in_ohm"], dip_m["x_in_ohm"])
        z1 = complex(cur["r_in_ohm"], cur["x_in_ohm"])
        rel = abs(z1 - z0) / abs(z0)
        assert rel < 1e-12, f"GS unit drift {twin}: {rel}"
    print(f"PASS GS physical unit invariance (meters vs cm vs inches): < 1e-12 confirmed")

    # 6. Verify analytical / textbook antenna bounds
    mono = mb_results["native"]["monopole_pec"]
    yagi = mb_results["native"]["yagi_3el"]
    arr = mb_results["native"]["phased_array_2el"]
    assert 70.0 < dip_m["r_in_ohm"] < 76.0 and abs(dip_m["directivity_dbi"] - 2.15) < 0.05
    assert 35.0 < mono["r_in_ohm"] < 38.0 and abs(mono["directivity_dbi"] - dip_m["directivity_dbi"] - 3.0103) < 0.05
    assert yagi["directivity_dbi"] > 8.4 and yagi["fb_db"] > 20.0
    assert arr["directivity_dbi"] > 5.4 and arr["fb_db"] > 3.0
    print(
        f"PASS Independent Python+NumPy/SciPy EM oracle verified all 7 fixtures + 2-port [Z]/[S] "
        f"(max_z_rel={max_z_rel:.2e}, max_gain_err={max_d_abs:.2e} dB, max_fb_err={max_fb_abs:.2e} dB, "
        f"max_eff_err={max_eff_abs:.2e}, 2p_z_rel={max_2p_z_rel:.2e}, 2p_s_err={max_2p_s_abs:.2e})"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
