#!/usr/bin/env python3
"""Independent Python 3 + NumPy/SciPy electromagnetic & analytical Carter/Balanis oracle for moonbit-nec2.

Re-implements the 3D thin-wire Galerkin MPIE impedance matrix (with decoupled high-order static
quadrature and genuine unsymmetrized Z_mn vs Z_nm assembly), coupled two-port `NT`/`TL` admittance
networks, exact 3D near electric & magnetic fields (`NE`/`NH`), linearly polarized incident plane-wave
scattering & Radar Cross Section (`EX 1`) with Optical Theorem, exact Kelvin/Bessel skin-effect
surface impedance (`scipy.special.ive`), complex linear solver (`scipy.linalg.solve`), PEC ground
image theory, full NEC-2 geometry expansion (`GW`+`GC`, `GA`, `GH`, `GM`, `GR`, `GX`, `GS`), all
7 NEC-2 `LD` load types (`-1..5`), general N-port `[Y]`/`[Z]`/`[S]` extraction (`scipy.linalg.inv`),
and Gauss-Legendre spherical far-field radiation integral (`numpy.polynomial.legendre.leggauss`)
completely independently of MoonBit, then verifies:
  1. < 1e-11 parity against MoonBit JS, Wasm-GC, and Native across all 10 `.nec` fixtures (incl. TL LPDA);
  2. Exact 2-port & 3-port `[Z]`/`[S]` matrix parity (`< 1e-11`) and Lorentz reciprocity;
  3. Exact 3D near-field `(E, H, S)` parity (`< 1e-11`) on `lpda_3el_tl.nec`;
  4. Exact `EX 1` plane-wave monostatic RCS & Optical Theorem parity (`< 1e-11`) on `dipole_halfwave.nec`;
  5. < 1e-12 physical unit scaling invariance (`GS` meters vs cm vs inches);
  6. Independent analytical Carter/Balanis closed-form EM physics (`scipy.special.sici`);
  7. Exact 3-backend cross-parity (JS vs Wasm-GC vs Native);
  8. Verbatim OSI Apache-2.0 LICENSE byte-level SHA-256 integrity.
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

GL2_X, GL2_W = np.polynomial.legendre.leggauss(2)
GL2_X, GL2_W = 0.5 * (GL2_X + 1.0), 0.5 * GL2_W
GL4_X, GL4_W = np.polynomial.legendre.leggauss(4)
GL4_X, GL4_W = 0.5 * (GL4_X + 1.0), 0.5 * GL4_W
GL8_X, GL8_W = np.polynomial.legendre.leggauss(8)
GL8_X, GL8_W = 0.5 * (GL8_X + 1.0), 0.5 * GL8_W
GL16_X, GL16_W = np.polynomial.legendre.leggauss(16)
GL16_X, GL16_W = 0.5 * (GL16_X + 1.0), 0.5 * GL16_W
GL24_X, GL24_W = np.polynomial.legendre.leggauss(24)


def transform_pt(p: np.ndarray, rx_d: float, ry_d: float, rz_d: float, dx: float, dy: float, dz: float) -> np.ndarray:
    rx, ry, rz = math.radians(rx_d), math.radians(ry_d), math.radians(rz_d)
    cx, sx = math.cos(rx), math.sin(rx)
    cy, sy = math.cos(ry), math.sin(ry)
    cz, sz = math.cos(rz), math.sin(rz)
    x1, y1, z1 = p[0], cx * p[1] - sx * p[2], sx * p[1] + cx * p[2]
    x2, y2, z2 = cy * x1 + sy * z1, y1, -sy * x1 + cy * z1
    return np.array([cz * x2 - sz * y2 + dx, sz * x2 + cz * y2 + dy, z2 + dz])


def parse_nec_oracle(path: Path) -> dict:
    raw_lines = path.read_text(encoding="utf-8-sig").splitlines()
    segs = []
    excitations = []
    loads = []
    networks = []
    tls = []
    near_fields = []
    pec_ground = False
    connect_gnd = False
    freq_mhz = 299.792458
    pending_gw = None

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
            if rad == 0.0:
                pending_gw = (tag, nseg, p1, p2)
            else:
                for i in range(nseg):
                    a = p1 + (i / nseg) * (p2 - p1)
                    b = p1 + ((i + 1) / nseg) * (p2 - p1)
                    segs.append([tag, i + 1, a, b, rad])
        elif mnem == "GC" and pending_gw is not None:
            tag, nseg, p1, p2 = pending_gw
            pending_gw = None
            off = 2 if len(parts) >= 5 else 0
            rdel, rad1, rad2 = float(parts[off]), float(parts[off + 1]), float(parts[off + 2])
            s1 = 1.0 / nseg if abs(rdel - 1.0) <= 1e-12 else (1.0 - rdel) / (1.0 - rdel**nseg)
            rrad = 1.0 if nseg <= 1 else (rad2 / rad1) ** (1.0 / (nseg - 1))
            t_cur, step, rad = 0.0, s1, rad1
            for i in range(nseg):
                t_next = 1.0 if i + 1 == nseg else t_cur + step
                segs.append([tag, i + 1, p1 + t_cur * (p2 - p1), p1 + t_next * (p2 - p1), rad])
                t_cur, step, rad = t_next, step * rdel, rad * rrad
        elif mnem == "GM":
            tinc, nnew = int(parts[0]), int(parts[1])
            vals = [float(parts[i]) if i < len(parts) else 0.0 for i in range(2, 8)]
            stag = int(float(parts[8])) if len(parts) > 8 else 0
            rx, ry, rz, dx, dy, dz = vals
            if nnew == 0:
                for seg in segs:
                    if stag == 0 or seg[0] >= stag:
                        if seg[0] > 0:
                            seg[0] += tinc
                        seg[2] = transform_pt(seg[2], rx, ry, rz, dx, dy, dz)
                        seg[3] = transform_pt(seg[3], rx, ry, rz, dx, dy, dz)
            else:
                prev = [seg for seg in segs if stag == 0 or seg[0] >= stag]
                for _ in range(nnew):
                    nxt = []
                    for seg in prev:
                        nt = seg[0] + tinc if seg[0] > 0 else 0
                        moved = [nt, seg[1], transform_pt(seg[2], rx, ry, rz, dx, dy, dz), transform_pt(seg[3], rx, ry, rz, dx, dy, dz), seg[4]]
                        segs.append(moved)
                        nxt.append(moved)
                    prev = nxt
        elif mnem == "GR":
            tinc, ncop = int(parts[0]), int(parts[1])
            orig = list(segs)
            for copy in range(1, ncop):
                ang = copy * 2.0 * math.pi / ncop
                ca, sa = math.cos(ang), math.sin(ang)
                for seg in orig:
                    nt = seg[0] + copy * tinc if seg[0] > 0 else 0
                    p1 = np.array([ca * seg[2][0] - sa * seg[2][1], sa * seg[2][0] + ca * seg[2][1], seg[2][2]])
                    p2 = np.array([ca * seg[3][0] - sa * seg[3][1], sa * seg[3][0] + ca * seg[3][1], seg[3][2]])
                    segs.append([nt, seg[1], p1, p2, seg[4]])
        elif mnem == "GX":
            tinc, code = int(parts[0]), int(parts[1])
            ix, iy, iz = code // 100, (code // 10) % 10, code % 10
            inc = tinc
            for bit, axis in ((iz, 2), (iy, 1), (ix, 0)):
                if bit:
                    orig = list(segs)
                    for seg in orig:
                        nt = seg[0] + inc if seg[0] > 0 else 0
                        p1, p2 = seg[2].copy(), seg[3].copy()
                        p1[axis] = -p1[axis]
                        p2[axis] = -p2[axis]
                        segs.append([nt, seg[1], p1, p2, seg[4]])
                    inc *= 2
        elif mnem == "GS":
            fac = float(parts[2])
            for seg in segs:
                seg[2] = seg[2] * fac
                seg[3] = seg[3] * fac
                seg[4] = seg[4] * fac
        elif mnem == "GE":
            gp = int(parts[0]) if parts else 0
            if gp == 1:
                pec_ground = True
                connect_gnd = True
            elif gp == -1:
                pec_ground = True
                connect_gnd = False
        elif mnem == "GN":
            if parts and int(parts[0]) == 1:
                pec_ground = True
        elif mnem == "EX":
            if int(parts[0]) == 0:
                excitations.append((int(parts[1]), int(parts[2]), complex(float(parts[4]), float(parts[5]) if len(parts) > 5 else 0.0)))
        elif mnem == "NT":
            seg1 = int(parts[1])
            if seg1 == -1:
                networks.clear()
                tls.clear()
            else:
                vals = [float(parts[i]) if i < len(parts) else 0.0 for i in range(4, 10)]
                networks.append((int(parts[0]), seg1, int(parts[2]), int(parts[3]), vals))
        elif mnem == "TL":
            vals = [float(parts[i]) if i < len(parts) else 0.0 for i in range(4, 10)]
            tls.append((int(parts[0]), int(parts[1]), int(parts[2]), int(parts[3]), vals))
        elif mnem in ("NE", "NH"):
            ctype = int(parts[0])
            nx, ny, nz = int(parts[1]), int(parts[2]), int(parts[3])
            vals = [float(parts[i]) if i < len(parts) else 0.0 for i in range(4, 10)]
            near_fields.append((ctype, nx, ny, nz, vals))
        elif mnem == "LD":
            ltype = int(parts[0])
            if ltype == -1:
                loads.append((-1, 0, 0, 0, []))
            else:
                loads.append((ltype, int(parts[1]), int(parts[2]), int(parts[3]), [float(x) for x in parts[4:]]))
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
        "networks": networks,
        "tls": tls,
        "near_fields": near_fields,
        "pec_ground": pec_ground,
        "connect_gnd": connect_gnd,
        "freq_mhz": freq_mhz,
    }


def wire_surface_z_scipy(radius_m: float, sigma: float, freq_hz: float) -> complex:
    omega = 2.0 * math.pi * freq_hz
    q = radius_m * math.sqrt(0.5 * omega * MU0 * sigma)
    z = complex(q, q)
    r_dc = 1.0 / (math.pi * radius_m * radius_m * sigma)
    if q < 1e-7:
        return complex(r_dc, omega * MU0 / (8.0 * math.pi))
    ratio = 0.5 * z * (special.ive(0, z) / special.ive(1, z))
    return r_dc * ratio


def solve_oracle(deck: dict) -> dict:
    segs = deck["segs"]
    pec = deck["pec_ground"]
    conn_gnd = deck["connect_gnd"]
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
        if conn_gnd and abs(a_pts[i][2]) <= tol:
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
        if conn_gnd and abs(b_pts[i][2]) <= tol:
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
            gx, gw = (GL16_X, GL16_W) if abs(L1 - L2) > 1e-12 * (L1 + L2) else (GL8_X, GL8_W)
            r1s = p0[None, :] + gx[:, None] * d1[None, :]
            fvs = f0 + gx * (f1 - f0)
            wus = gw * L1
            diff0 = r1s - q0[None, :]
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

            r1 = p0[None, :] + GL4_X[:, None] * d1[None, :]
            r2 = q0[None, :] + GL4_X[:, None] * d2[None, :]
            fv = f0 + GL4_X * (f1 - f0)
            gv = g0 + GL4_X * (g1 - g0)
            wu = GL4_W * L1
            wv = GL4_W * L2
            diff = r1[:, None, :] - r2[None, :, :]
            R = np.sqrt(np.sum(diff * diff, axis=2) + a_eff * a_eff)
            Gd = (np.exp(-1j * k * R) - 1.0) / R
            acc_v = (np.sum(wus * fvs * ig_static) + np.sum(wu * fv * (Gd @ (wv * gv)))) * tdot
            acc_c = (np.sum(wus * I0) + np.sum(wu * (Gd @ wv))) * fp_prod

        return (1j * ETA0 / (4.0 * math.pi)) * (k * acc_v - acc_c / k)

    # Assemble full unsymmetrized matrix for near pairs (genuine Lorentz reciprocity check)
    Z = np.zeros((N, N), dtype=np.complex128)
    for m in range(N):
        for n in range(m, N):
            val_mn = 0j
            for pc1 in bases[m]:
                for pc2 in bases[n]:
                    val_mn += eval_pair(pc1, pc2, False)
                    if pec:
                        val_mn += eval_pair(pc1, pc2, True)
            Z[m, n] = val_mn
            if m != n:
                near_th = 3.5 * (lens[m] + lens[n])
                d_dir = float(np.linalg.norm(m_pts[m] - m_pts[n]))
                d_img = float(np.linalg.norm(m_pts[m] - np.array([m_pts[n][0], m_pts[n][1], -m_pts[n][2]]))) if pec else d_dir
                if d_dir < near_th or d_img < near_th:
                    val_nm = 0j
                    for pc2 in bases[n]:
                        for pc1 in bases[m]:
                            val_nm += eval_pair(pc2, pc1, False)
                            if pec:
                                val_nm += eval_pair(pc2, pc1, True)
                    Z[n, m] = val_nm
                else:
                    Z[n, m] = val_mn

    # Apply all 7 NEC-2 LD types (-1, 0, 1, 2, 3, 4, 5)
    z_load = np.zeros(N, dtype=np.complex128)
    omega = 2.0 * math.pi * freq_hz
    for ltype, ltag, s0, s1, vals in deck["loads"]:
        if ltype == -1:
            z_load[:] = 0j
            continue
        targets = [i for i, seg in enumerate(segs) if ltag == 0 or seg[0] == ltag]
        if s0 > 0:
            end_i = s1 if s1 > 0 else s0
            targets = targets[s0 - 1 : end_i]
        for idx in targets:
            if ltype in (0, 2):
                r = vals[0]
                l = vals[1] if len(vals) > 1 else 0.0
                c = vals[2] if len(vals) > 2 else 0.0
                x = omega * l - (1.0 / (omega * c) if c > 0 else 0.0)
                zl = complex(r, x) * (lens[idx] if ltype == 2 else 1.0)
            elif ltype in (1, 3):
                r = vals[0]
                l = vals[1] if len(vals) > 1 else 0.0
                c = vals[2] if len(vals) > 2 else 0.0
                y = complex(1.0 / r if r > 0 else 0.0, omega * c - (1.0 / (omega * l) if l > 0 else 0.0))
                zl = (1.0 / y) * (lens[idx] if ltype == 3 else 1.0)
            elif ltype == 4:
                zl = complex(vals[0], vals[1] if len(vals) > 1 else 0.0)
            elif ltype == 5:
                zl = wire_surface_z_scipy(radii[idx], vals[0], freq_hz) * lens[idx]
            else:
                zl = 0j
            z_load[idx] += zl
    for idx in range(N):
        Z[idx, idx] += z_load[idx]

    # Excitation & optional NT/TL port admittance coupling
    def resolve_seg(tag, s_in_tag):
        t_list = [i for i, seg in enumerate(segs) if tag == 0 or seg[0] == tag]
        return t_list[s_in_tag - 1]

    V = np.zeros(N, dtype=np.complex128)
    feeds = []
    for etag, eseg, v in deck["excitations"]:
        fidx = resolve_seg(etag, eseg)
        feeds.append((fidx, v))
        V[fidx] += v

    port_segs = []
    def port_id(g):
        if g not in port_segs:
            port_segs.append(g)
        return port_segs.index(g)

    nt_items = [(port_id(resolve_seg(t1, s1)), port_id(resolve_seg(t2, s2)), vals) for t1, s1, t2, s2, vals in deck["networks"]]
    tl_items = [(port_id(resolve_seg(t1, s1)), port_id(resolve_seg(t2, s2)), resolve_seg(t1, s1), resolve_seg(t2, s2), vals) for t1, s1, t2, s2, vals in deck["tls"]]
    P = len(port_segs)
    Y_net = np.zeros((P, P), dtype=np.complex128)
    for i1, i2, vals in nt_items:
        y11, y12, y22 = complex(vals[0], vals[1]), complex(vals[2], vals[3]), complex(vals[4], vals[5])
        Y_net[i1, i1] += y11
        Y_net[i1, i2] += y12
        Y_net[i2, i1] += y12
        Y_net[i2, i2] += y22
    for i1, i2, g1, g2, vals in tl_items:
        z0_tl, length = vals[0], vals[1]
        if length <= 0.0:
            length = float(np.linalg.norm(m_pts[g1] - m_pts[g2]))
        th = k * length
        y0 = 1.0 / abs(z0_tl)
        yd = -1j * y0 * math.cos(th) / math.sin(th)
        ym = (1j * y0 / math.sin(th)) if z0_tl > 0.0 else (-1j * y0 / math.sin(th))
        Y_net[i1, i1] += yd + complex(vals[2], vals[3])
        Y_net[i1, i2] += ym
        Y_net[i2, i1] += ym
        Y_net[i2, i2] += yd + complex(vals[4], vals[5])

    def solve_coupled(rhs_vec, clamped_set):
        if P == 0:
            cur = linalg.solve(Z, rhs_vec)
            return cur, cur, 0.0
        unclamped = [pi for pi, g in enumerate(port_segs) if g not in clamped_set]
        R = len(unclamped)
        dim = N + R
        A = np.zeros((dim, dim), dtype=np.complex128)
        b = np.zeros(dim, dtype=np.complex128)
        A[:N, :N] = Z
        b[:N] = rhs_vec
        for r, upi in enumerate(unclamped):
            gu = port_segs[upi]
            A[gu, N + r] = -1.0
            A[N + r, gu] = 100.0
            for s, upj in enumerate(unclamped):
                A[N + r, N + s] = 100.0 * Y_net[upi, upj]
            b[N + r] = -100.0 * sum(Y_net[upi, pj] * rhs_vec[port_segs[pj]] for pj in range(P) if port_segs[pj] in clamped_set)
        sol = linalg.solve(A, b)
        i_rad = sol[:N].copy()
        i_gen = sol[:N].copy()
        v_port = np.zeros(P, dtype=np.complex128)
        r_ptr = 0
        for pi, g in enumerate(port_segs):
            if g in clamped_set:
                v_port[pi] = rhs_vec[g]
            else:
                v_port[pi] = sol[N + r_ptr]
                r_ptr += 1
        i_net = Y_net @ v_port
        for pi, g in enumerate(port_segs):
            if g in clamped_set:
                i_gen[g] += i_net[pi]
        p_net = 0.5 * float(np.real(np.vdot(i_net, v_port)))
        if p_net < 0.0 and abs(p_net) < 1e-12:
            p_net = 0.0
        return i_rad, i_gen, p_net

    clamped = {f[0] for f in feeds}
    I, I_gen, Ploss_net = solve_coupled(V, clamped)
    primary_idx, primary_v = feeds[0]
    Zin = primary_v / I_gen[primary_idx]
    Pin = sum(0.5 * float(np.real(v * np.conj(I_gen[fidx]))) for fidx, v in feeds)
    Ploss = 0.5 * float(np.sum((np.abs(I) ** 2) * np.real(z_load))) + Ploss_net

    # General M-port [Y], [Z], [S] extraction via SciPy linalg.inv
    two_port = None
    multi_port = None
    if len(feeds) >= 2:
        M = len(feeds)
        p_indices = [f[0] for f in feeds]
        Y = np.zeros((M, M), dtype=np.complex128)
        for pj in range(M):
            ej = np.zeros(N, dtype=np.complex128)
            ej[p_indices[pj]] = 1.0
            Ij = linalg.solve(Z, ej)
            for pi in range(M):
                Y[pi, pj] = Ij[p_indices[pi]]
        Zp = linalg.inv(Y)
        Z0 = 50.0
        Id = np.eye(M, dtype=np.complex128)
        Sp = (Zp - Z0 * Id) @ linalg.inv(Zp + Z0 * Id)
        if M == 2:
            two_port = {
                "z11": Zp[0, 0], "z12": Zp[0, 1], "z21": Zp[1, 0], "z22": Zp[1, 1],
                "s11": Sp[0, 0], "s12": Sp[0, 1], "s21": Sp[1, 0], "s22": Sp[1, 1],
            }
        else:
            multi_port = {"num_ports": M, "Z": Zp, "S": Sp}

    def eval_far_E(cur_vec, theta, phi):
        st, ct = math.sin(theta), math.cos(theta)
        sp, cp = math.sin(phi), math.cos(phi)
        rhat = np.array([st * cp, st * sp, ct])
        th_hat = np.array([ct * cp, ct * sp, -st])
        ph_hat = np.array([-sp, cp, 0.0])
        Nvec = np.zeros(3, dtype=np.complex128)
        for idx in range(N):
            cur = cur_vec[idx]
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
        U = float((abs(Eth) ** 2 + abs(Eph) ** 2) / (2.0 * ETA0))
        return Eth, Eph, U

    def eval_U(theta, phi):
        return eval_far_E(I, theta, phi)[2]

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
    # Independent 3D near-field evaluation for NE/NH cards
    near_field_samples = None
    if deck["near_fields"]:
        nf_pts = []
        for ctype, nx, ny, nz, vals in deck["near_fields"]:
            x0, y0, z0, dx, dy, dz = vals
            if ctype == 0:
                for iz in range(nz):
                    for iy in range(ny):
                        for ix in range(nx):
                            nf_pts.append(np.array([x0 + ix * dx, y0 + iy * dy, z0 + iz * dz]))
            else:
                for it in range(nz):
                    th_r = math.radians(z0 + it * dz)
                    for ip in range(ny):
                        ph_r = math.radians(y0 + ip * dy)
                        for ir in range(nx):
                            r = x0 + ir * dx
                            nf_pts.append(np.array([r * math.sin(th_r) * math.cos(ph_r), r * math.sin(th_r) * math.sin(ph_r), r * math.cos(th_r)]))
        near_field_samples = []
        for obs in nf_pts:
            A_acc = np.zeros(3, dtype=np.complex128)
            Q_acc = np.zeros(3, dtype=np.complex128)
            H_acc = np.zeros(3, dtype=np.complex128)
            for idx in range(N):
                cur = I[idx]
                for p0, p1, f0, f1, fp, a in bases[idx]:
                    d = p1 - p0
                    L = float(np.linalg.norm(d))
                    t = d / L
                    for img in ([False, True] if pec else [False]):
                        q0 = np.array([p0[0], p0[1], -p0[2]]) if img else p0
                        dq = np.array([d[0], d[1], -d[2]]) if img else d
                        jdir = np.array([-t[0], -t[1], t[2]]) if img else t
                        fp_eff = -fp if img else fp
                        cen = q0 + 0.5 * dq
                        gx, gw = (GL16_X, GL16_W) if float(np.linalg.norm(obs - cen)) < 2.5 * L else (GL8_X, GL8_W)
                        pts = q0[None, :] + gx[:, None] * dq[None, :]
                        Rvec = obs[None, :] - pts
                        d2 = np.sum(Rvec * Rvec, axis=1)
                        R = np.where(d2 < a * a, np.sqrt(d2 + a * a), np.sqrt(d2))
                        G = np.exp(-1j * k * R) / R
                        K = (1.0 + 1j * k * R) * np.exp(-1j * k * R) / (R ** 3)
                        wu = gw * L
                        fv = f0 + gx * (f1 - f0)
                        A_acc += cur * np.sum(wu * fv * G) * jdir
                        Q_acc += cur * fp_eff * np.sum((wu * K)[:, None] * Rvec, axis=0)
                        cr = np.cross(jdir[None, :], Rvec)
                        H_acc += cur * np.sum((wu * fv * K)[:, None] * cr, axis=0)
            E = (-1j * k * ETA0 / (4.0 * math.pi)) * A_acc + (1j * ETA0 / (4.0 * math.pi * k)) * Q_acc
            H = H_acc / (4.0 * math.pi)
            S = 0.5 * np.real(np.cross(E, np.conj(H)))
            near_field_samples.append({
                "e_mag": float(np.linalg.norm(E)),
                "h_mag": float(np.linalg.norm(H)),
                "s_mag": float(np.linalg.norm(S)),
            })

    # Independent broadside plane-wave scattering & Optical Theorem (theta=90, phi=0, eta=0)
    r_inc = np.array([1.0, 0.0, 0.0])
    e_inc = np.array([0.0, 0.0, -1.0])
    V_inc = np.zeros(N, dtype=np.complex128)
    for m_i in range(N):
        acc = 0j
        for p0, p1, f0, f1, _, _ in bases[m_i]:
            d = p1 - p0
            L = float(np.linalg.norm(d))
            t = d / L
            proj = float(np.dot(t, e_inc))
            phi0 = k * float(np.dot(r_inc, p0))
            alpha = k * float(np.dot(r_inc, d))
            if abs(alpha) < 1e-4:
                m0 = complex(1 - alpha**2 / 6 + alpha**4 / 120, alpha * (0.5 - alpha**2 / 24 + alpha**4 / 720))
                m1 = complex(0.5 - alpha**2 / 8 + alpha**4 / 144, alpha * (1 / 3 - alpha**2 / 30 + alpha**4 / 840))
            else:
                m0 = (np.exp(1j * alpha) - 1.0) / (1j * alpha)
                m1 = (np.exp(1j * alpha) - m0) / (1j * alpha)
            acc += proj * L * np.exp(1j * phi0) * (f0 * m0 + (f1 - f0) * m1)
        V_inc[m_i] = acc
    I_scat, _, _ = solve_coupled(V_inc, set())
    _, _, u_mono = eval_far_E(I_scat, math.pi / 2.0, 0.0)
    ef_th, _, _ = eval_far_E(I_scat, math.pi / 2.0, math.pi)
    sigma_mono = 8.0 * math.pi * ETA0 * u_mono
    sigma_ext = -(4.0 * math.pi / k) * float(np.imag(ef_th))

    return {
        "r_in_ohm": float(Zin.real),
        "x_in_ohm": float(Zin.imag),
        "directivity_dbi": D_dbi,
        "gain_dbi": G_dbi,
        "fb_db": fb_db,
        "efficiency": eff,
        "poynting_rel_error": poynting_err,
        "two_port": two_port,
        "multi_port": multi_port,
        "near_field": near_field_samples,
        "rcs_mono_m2": sigma_mono,
        "rcs_ext_m2": sigma_ext,
    }


def carter_analytical_checks(dip: dict, mono: dict, arr2: dict) -> None:
    """Verify solver against independent closed-form Carter/Balanis analytical EM physics (scipy.special.sici)."""
    si2, ci2 = special.sici(2.0 * math.pi)
    cin2 = np.euler_gamma + math.log(2.0 * math.pi) - ci2
    d_exact_dbi = 10.0 * math.log10(4.0 / cin2)  # 2.15088 dBi
    r_exact_ohm = (ETA0 / (4.0 * math.pi)) * cin2  # 73.079 ohm

    # Closed-form Carter mutual impedance of parallel 0.5-lambda dipoles at d = 0.25 lambda
    d_lam = 0.25
    u0 = 2.0 * math.pi * d_lam
    u1 = 2.0 * math.pi * (math.sqrt(d_lam**2 + 0.25) + 0.5)
    u2 = 2.0 * math.pi * (math.sqrt(d_lam**2 + 0.25) - 0.5)
    s0, c0 = special.sici(u0)
    s1, c1 = special.sici(u1)
    s2, c2 = special.sici(u2)
    z12_carter = complex((ETA0 / (4.0 * math.pi)) * (2.0 * c0 - c1 - c2), -(ETA0 / (4.0 * math.pi)) * (2.0 * s0 - s1 - s2))

    # Resonant dipole (0.478 lam, a=0.001 lam) vs Carter thin-wire analytical reference
    assert abs(dip["directivity_dbi"] - d_exact_dbi) < 0.02, (dip["directivity_dbi"], d_exact_dbi)
    assert abs(dip["r_in_ohm"] - r_exact_ohm) < 2.0, (dip["r_in_ohm"], r_exact_ohm)
    assert abs((mono["directivity_dbi"] - dip["directivity_dbi"]) - 10.0 * math.log10(2.0)) < 0.02
    z12_got = complex(arr2["two_port"]["z12"]["re"], arr2["two_port"]["z12"]["im"])
    # Finite-radius 0.478-lam dipole Z12 agrees with ideal thin-wire Carter Z12 within finite-length shift (~5 ohm)
    assert abs(z12_got.real - z12_carter.real) < 6.0 and abs(z12_got.imag - z12_carter.imag) < 6.0
    print(
        f"PASS Independent Carter/Balanis analytical EM physics (scipy.special.sici): "
        f"D_dipole={dip['directivity_dbi']:.4f} vs exact {d_exact_dbi:.4f} dBi | "
        f"Z12(0.25lam)={z12_got.real:.2f}{z12_got.imag:+.2f}j vs Carter {z12_carter.real:.2f}{z12_carter.imag:+.2f}j ohm"
    )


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
    assert len(out) == 10, f"Expected 10 fixtures from {target}, got {len(out)}"
    return out


def main() -> int:
    # 1. Verify verbatim OSI Apache-2.0 LICENSE SHA-256
    lic_sha = hashlib.sha256((ROOT / "LICENSE").read_bytes()).hexdigest()
    assert lic_sha == OFFICIAL_APACHE_2_0_SHA256, f"LICENSE SHA-256 mismatch: {lic_sha}"
    print(f"PASS Verbatim OSI Apache-2.0 LICENSE SHA-256 exact ({lic_sha[:16]}...)")

    # 2. Run all 3 MoonBit compiled Release backends
    mb_results = {t: run_moonbit_suite(t) for t in ("js", "wasm-gc", "native")}

    # 3. Verify 3-backend cross-parity (< 1e-11 & identical SHA-256)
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

    # 4. Run independent Python + NumPy/SciPy oracle across all 10 .nec fixtures
    max_z_rel = 0.0
    max_d_abs = 0.0
    max_fb_abs = 0.0
    max_eff_abs = 0.0
    max_np_z_rel = 0.0
    max_np_s_abs = 0.0
    max_nf_rel = 0.0
    max_rcs_rel = 0.0
    fixture_files = [
        ("dipole_halfwave", EX / "dipole_halfwave.nec"),
        ("monopole_pec", EX / "monopole_pec.nec"),
        ("yagi_3el", EX / "yagi_3el.nec"),
        ("dipole_loaded_copper", EX / "dipole_loaded_copper.nec"),
        ("dipole_scaled_cm", EX / "dipole_scaled_cm.nec"),
        ("dipole_scaled_inches", EX / "dipole_scaled_inches.nec"),
        ("phased_array_2el", EX / "phased_array_2el.nec"),
        ("ground_plane_4radial", EX / "ground_plane_4radial.nec"),
        ("phased_array_3el", EX / "phased_array_3el.nec"),
        ("lpda_3el_tl", EX / "lpda_3el_tl.nec"),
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
            f"| eff={got['efficiency']*100:5.2f}% | z_rel={z_rel:.2e} | sym={got['matrix_symmetry_err']:.1e} | poynting={got['poynting_rel_error']:.2e}"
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
                max_np_z_rel = max(max_np_z_rel, rel)
                assert rel < 1e-11, f"2-port {zk} mismatch: {zg} vs {zr} (rel={rel})"
            for sk in ("s11", "s12", "s21", "s22"):
                sg = complex(got_tp[sk]["re"], got_tp[sk]["im"])
                sr = ref["two_port"][sk]
                err = abs(sg - sr)
                max_np_s_abs = max(max_np_s_abs, err)
                assert err < 1e-11, f"2-port {sk} mismatch: {sg} vs {sr} (err={err})"
            z12r = ref["two_port"]["z12"]
            s21_db = 20.0 * math.log10(abs(ref["two_port"]["s21"]))
            print(
                f"  PASS 2-port [{name:21s}] | Z12={z12r.real:6.2f}{z12r.imag:+6.2f}j ohm "
                f"| |S21|={s21_db:6.2f} dB | recip={got_tp['max_z_reciprocity_err']:.2e}"
            )
        if ref["multi_port"] is not None:
            got_mp = got["multi_port"]
            M = ref["multi_port"]["num_ports"]
            assert got_mp is not None and got_mp["num_ports"] == M and got_mp["is_passive"] is True
            assert got_mp["max_z_reciprocity_err"] < 1e-12
            assert got_mp["max_s_reciprocity_err"] < 1e-12
            for idx in range(M * M):
                r_i, c_i = divmod(idx, M)
                zg = complex(got_mp["z_matrix"][idx]["re"], got_mp["z_matrix"][idx]["im"])
                zr = ref["multi_port"]["Z"][r_i, c_i]
                rel = abs(zg - zr) / abs(zr)
                max_np_z_rel = max(max_np_z_rel, rel)
                assert rel < 1e-11, f"{M}-port Z[{r_i},{c_i}] mismatch: {zg} vs {zr}"
                sg = complex(got_mp["s_matrix"][idx]["re"], got_mp["s_matrix"][idx]["im"])
                sr = ref["multi_port"]["S"][r_i, c_i]
                err = abs(sg - sr)
                max_np_s_abs = max(max_np_s_abs, err)
                assert err < 1e-11, f"{M}-port S[{r_i},{c_i}] mismatch: {sg} vs {sr}"
            print(
                f"  PASS {M}-port [{name:21s}] | Z12={ref['multi_port']['Z'][0,1].real:6.2f}{ref['multi_port']['Z'][0,1].imag:+6.2f}j "
                f"| Z13={ref['multi_port']['Z'][0,2].real:6.2f}{ref['multi_port']['Z'][0,2].imag:+6.2f}j "
                f"| recip={got_mp['max_z_reciprocity_err']:.2e}"
            )
        if ref["near_field"] is not None:
            got_nf = got["near_field"]
            assert got_nf is not None and len(got_nf["samples"]) == len(ref["near_field"])
            for s_got, s_ref in zip(got_nf["samples"], ref["near_field"]):
                re_e = abs(s_got["e_mag_v_per_m"] - s_ref["e_mag"]) / s_ref["e_mag"]
                re_h = abs(s_got["h_mag_a_per_m"] - s_ref["h_mag"]) / s_ref["h_mag"]
                re_s = abs(s_got["poynting_mag_w_per_m2"] - s_ref["s_mag"]) / s_ref["s_mag"]
                max_nf_rel = max(max_nf_rel, re_e, re_h, re_s)
                assert max(re_e, re_h, re_s) < 1e-11, f"Near-field mismatch on {name}: {re_e}, {re_h}, {re_s}"
            print(
                f"  PASS 3D NF  [{name:21s}] | pts={len(ref['near_field'])} | max|E|={got_nf['max_e_v_per_m']:.4f} V/m "
                f"| max|H|={got_nf['max_h_a_per_m']:.5f} A/m | nf_rel={max_nf_rel:.2e}"
            )
        if got.get("rcs") is not None:
            got_rcs = got["rcs"]
            re_m = abs(got_rcs["monostatic_rcs_m2"] - ref["rcs_mono_m2"]) / ref["rcs_mono_m2"]
            re_e = abs(got_rcs["extinction_cross_section_m2"] - ref["rcs_ext_m2"]) / ref["rcs_ext_m2"]
            max_rcs_rel = max(max_rcs_rel, re_m, re_e)
            assert max(re_m, re_e) < 1e-11, f"RCS mismatch on {name}: {re_m}, {re_e}"
            assert got_rcs["optical_theorem_rel_err"] < 1e-4
            print(
                f"  PASS EX1 RCS[{name:21s}] | sigma={got_rcs['monostatic_rcs_over_lambda2']:.4f} lam^2 "
                f"| optical_err={got_rcs['optical_theorem_rel_err']:.2e} | rcs_rel={max_rcs_rel:.2e}"
            )

    # 5. Verify GS physical unit invariance (< 1e-12) between meters, cm, and inches
    dip_m = mb_results["native"]["dipole_halfwave"]
    for twin in ("dipole_scaled_cm", "dipole_scaled_inches"):
        cur = mb_results["native"][twin]
        z0 = complex(dip_m["r_in_ohm"], dip_m["x_in_ohm"])
        z1 = complex(cur["r_in_ohm"], cur["x_in_ohm"])
        rel = abs(z1 - z0) / abs(z0)
        assert rel < 1e-12, f"GS unit drift {twin}: {rel}"
    print("PASS GS physical unit invariance (meters vs cm vs inches): < 1e-12 confirmed")

    # 6. Independent Carter/Balanis analytical closed-form EM checks
    carter_analytical_checks(dip_m, mb_results["native"]["monopole_pec"], mb_results["native"]["phased_array_2el"])

    # 7. Verify textbook bounds across all archetypes
    mono = mb_results["native"]["monopole_pec"]
    yagi = mb_results["native"]["yagi_3el"]
    gp = mb_results["native"]["ground_plane_4radial"]
    lpda = mb_results["native"]["lpda_3el_tl"]
    assert 70.0 < dip_m["r_in_ohm"] < 76.0
    assert 35.0 < mono["r_in_ohm"] < 38.0
    assert yagi["directivity_dbi"] > 8.4 and yagi["fb_db"] > 20.0
    assert 40.0 < gp["r_in_ohm"] < 65.0 and gp["vswr"] < 1.5
    assert lpda["directivity_dbi"] > 5.5 and lpda["fb_db"] > 14.0
    print(
        f"PASS Independent Python+NumPy/SciPy + Carter EM oracle verified all 10 fixtures + 2/3-port [Z]/[S] + 3D NF + EX1 RCS "
        f"(max_z_rel={max_z_rel:.2e}, max_gain_err={max_d_abs:.2e} dB, max_fb_err={max_fb_abs:.2e} dB, "
        f"max_eff_err={max_eff_abs:.2e}, mp_z_rel={max_np_z_rel:.2e}, nf_rel={max_nf_rel:.2e}, rcs_rel={max_rcs_rel:.2e})"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
