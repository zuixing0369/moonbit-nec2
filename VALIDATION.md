# Validation & Numerical Verification Report (`VALIDATION.md`)

All checks below were executed on **`moonc v1.0.0-rc3+59b6157b9`** (`moon 0.1.20261218`), Node.js `v24.18.0`, and Python `3.13.9` with NumPy & SciPy for **`zuixing0369/nec2@0.3.2`**.

---

## 1. Automated Gate Matrix

| Gate / Script | Scope | Result |
|---|---|---|
| `python tools/check-moonc-version.py` | Compiler floor `>= 1.0.0-rc3` | **PASS** (`moonc 1.0.0-rc3 >= 1.0.0-rc3`) |
| `moon fmt --check` | Code formatting hygiene | **PASS** (0 diffs) |
| `moon info --target wasm-gc` | Frozen `.mbti` public interface snapshots (`// Generated file, DON'T EDIT IT`) | **PASS** (5 `.mbti` files verified) |
| `moon check --target all --deny-warn` | Typecheck across `js`, `wasm-gc`, `native` | **PASS** (0 warnings, 0 errors) |
| `moon test --target {js,wasm-gc,native} --deny-warn` (debug & `--release`) | 71 unit/white-box/adversarial tests + 8 `README.mbt.md` `mbt check` doc-tests | **79/79 PASS** on all 3 backends (debug & release) |
| `moon build --target {js,wasm-gc,native} --release --deny-warn` | Release build for library, 4 `cmd/*` binaries, and `js/` CJS export | **PASS** (0 warnings) |
| `python tools/ci-consumers.py` | Real subprocess contract tests for `tools/nec2.cjs` (all 15 subcommands incl. `near-field`, `rcs`, `two-port`, `s2p`, `multi-port`, `snp`, pure-MoonBit UTF-16 LE/BE BOM parity, 16 MiB guard, `--stdin`/`-`, `--out --exclusive`, exit codes `0/2/3`) | **50/50 PASS** |
| `python tools/ci-public-consumer.py` | Standalone `examples/public_consumer` importing `zuixing0369/nec2@0.3.2` inside isolated `moon work` workspace on `js`, `wasm-gc`, `native` (incl. UTF-16 LE BOM `parse_nec_bytes`, `GR` 4-radial ground-plane, 2-port & 3-port `[Z]`/`[S]`, `synthesize_array_voltages`, `TL` LPDA, `NE` near-field, `EX 1` RCS, `.s1p`/`.s2p`/`.s3p`, SVGs & HTML) | **PASS** (identical across all 3 backends) |
| `moon package --list && python tools/ci-package.py` | Real Mooncakes archive integrity (`zuixing0369-nec2-0.3.2.zip`, incl. `PROPOSAL.md`, `tools/bench_perf.py`, all 10 `.nec` fixtures; excludes `verification/` via `.moonignore`) + verbatim OSI Apache-2.0 SHA-256 + 10 adversarial mutant rejections | **PASS (10/10 mutants rejected)** |
| `python verification/verify_oracle.py` | Independent Python 3 + NumPy/SciPy (`scipy.linalg.solve`, `scipy.linalg.inv`, `scipy.special.ive`, `scipy.special.sici`, `leggauss(24)`) + Carter/Balanis analytical EM oracle across all 10 fixtures + 2/3-port `[Z]`/`[S]` + 3D near-field `(E, H, S)` + `EX 1` RCS & Optical Theorem + 3-backend parity + LICENSE SHA-256 | **PASS (`max_z_rel = 3.12e-14`, `nf_rel = 5.40e-15`, `rcs_rel = 2.91e-15`)** |

---

## 2. Independent Python 3 + NumPy/SciPy & Carter Analytical EM Oracle Results

`verification/verify_oracle.py` independently re-implements the complete NEC-2 parser (`GW`+`GC`, `GM`, `GR`, `GX`, `GS`, all 7 `LD -1..5` types, `NT`, `TL`, `NE`/`NH`), 3D thin-wire Galerkin MPIE matrix assembly (with decoupled high-order static quadrature and genuine unsymmetrized near-field $Z_{mn}$ vs $Z_{nm}$ measurement), coupled `(N+R) x (N+R)` `NT`/`TL` admittance networks, 3D near electric & magnetic field integrals, `EX 1` incident plane-wave scattering & Optical Theorem, Kelvin/Bessel wire surface impedance via `scipy.special.ive`, dense complex linear solve via `scipy.linalg.solve`, PEC image reflections, general $N$-port `[Y]`/`[Z]`/`[S]` extraction via `scipy.linalg.inv`, 24-point Gauss-Legendre spherical radiation integration, and **closed-form Carter/Balanis analytical dipole & mutual-impedance physics via `scipy.special.sici`**.

| Fixture (`examples/*.nec`) | Freq (MHz) | $R_{\text{in}}$ ($\Omega$) | $X_{\text{in}}$ ($\Omega$) | $D_{\max}$ (dBi) | $G_{\max}$ (dBi) | F/B (dB) | Eff (%) | True Sym Err | Worst Poynting Err | Oracle $Z$ Rel Err |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `dipole_halfwave.nec` | 299.792 | 72.9437 | +4.3167 | 2.1406 | 2.1406 | 0.00 | 100.00 | `2.0e-16` | `1.05e-05` | `5.17e-15` |
| `monopole_pec.nec` | 299.792 | 36.5833 | +2.7942 | 5.1510 | 5.1510 | 0.00 | 100.00 | `2.3e-16` | `1.05e-05` | `1.84e-14` |
| `yagi_3el.nec` | 299.792 | 22.5959 | +7.0198 | 8.4366 | 8.4368 | 20.49 | 100.00 | `3.1e-16` | `4.75e-05` | `1.93e-14` |
| `dipole_loaded_copper.nec` | 299.792 | 98.1474 | +4.4744 | 2.1406 | 0.8530 | 0.00 | 74.34 | `2.0e-16` | `7.24e-06` | `5.87e-15` |
| `dipole_scaled_cm.nec` | 299.792 | 72.9437 | +4.3167 | 2.1406 | 2.1406 | 0.00 | 100.00 | `2.2e-16` | `1.05e-05` | `5.02e-15` |
| `dipole_scaled_inches.nec` | 299.792 | 72.9437 | +4.3167 | 2.1406 | 2.1406 | 0.00 | 100.00 | `2.6e-16` | `1.05e-05` | `3.12e-14` |
| `phased_array_2el.nec` | 299.792 | 48.9402 | +9.0180 | 5.6497 | 5.6497 | 3.40 | 100.00 | `2.3e-16` | `8.86e-06` | `2.68e-15` |
| `ground_plane_4radial.nec` | 299.792 | 59.0836 | +19.5773 | 1.8909 | 1.8909 | 0.00 | 100.00 | `2.5e-09` | `9.19e-06` | `1.00e-14` |
| `phased_array_3el.nec` | 299.792 | 46.6777 | +5.8117 | 7.2323 | 7.2323 | 6.49 | 100.00 | `2.0e-16` | `6.33e-06` | `2.03e-14` |
| `lpda_3el_tl.nec` (`TL` `-200 ohm` + `NE`) | 299.792 | 66.2304 | -25.4653 | 5.8274 | 5.8275 | 15.08 | 100.00 | `2.5e-16` | `3.33e-05` | `2.71e-15` |

### Multi-Port, 3D Near-Field & Plane-Wave RCS Parity (299.792458 MHz)

| Metric | Pure MoonBit | Independent SciPy Oracle | Parity / Error |
|---|---:|---:|---:|
| 2-Port Self $Z_{11} = Z_{22}$ (`phased_array_2el.nec`) | `70.3203 + j3.1468 ohm` | `70.3203 + j3.1468 ohm` | `< 1.8e-14` rel |
| 2-Port Mutual $Z_{12} = Z_{21}$ (`phased_array_2el.nec`) | `36.4765 - j33.3269 ohm` | `36.4765 - j33.3269 ohm` | `< 1.8e-14` rel |
| 2-Port $|S_{21}|$ ($Z_0 = 50\ \Omega$) & Reciprocity | `-9.411 dB` (`7.35e-16`) | `-9.411 dB` (`< 1e-15`) | `< 1.2e-14` abs |
| 3-Port Mutual $Z_{12}$ / $Z_{13}$ (`phased_array_3el.nec`) | `35.90 - j31.77` / `-18.15 - j28.08 ohm` | identical (`3.94e-15` recip) | `1.82e-14` max rel |
| 3D Near-Field `NE` (`lpda_3el_tl.nec`, 3 axial pts) | `max|E| = 2.8234 V/m`, `max|H| = 0.00984 A/m` | identical (`E`, `H`, `S`) | **`5.40e-15`** max rel |
| `EX 1` Plane-Wave RCS (`dipole_halfwave.nec`, broadside) | `0.8384 lambda^2` (`Optical err = 8.08e-06`) | identical ($\sigma_{\text{mono}}, \sigma_{\text{ext}}$) | **`2.91e-15`** max rel |

Summary oracle bounds across all 10 fixtures + 2/3-port `[Z]`/`[S]` + 3D near-field + `EX 1` RCS:
- **Max Impedance Relative Error vs SciPy**: **`3.12e-14`** (`< 1e-11` gate)
- **Max Directivity / Gain Error vs SciPy**: **`5.42e-14 dB`** (`< 1e-11` gate)
- **Max Front-to-Back Error vs SciPy**: **`1.24e-13 dB`** (`< 1e-11` gate)
- **Max Radiation Efficiency Error vs SciPy**: **`6.00e-15`** (`< 1e-11` gate)
- **Max Multi-Port $[Z]$ / 3D Near-Field / `EX 1` RCS Error vs SciPy**: **`1.82e-14`** / **`5.40e-15`** / **`2.91e-15`** (`< 1e-11` gate)
- **3-Backend Cross-Parity (`js` vs `wasm-gc` vs `native`)**: max drift **`4.25e-13`**, identical 64-hex SHA-256 canonical deck digests.

---

## 3. Physical Invariance, Encoding Invariance & Anti-Illusion Checks

1. **Analytical Carter/Balanis EM Verification (`scipy.special.sici`)**: Resonant dipole directivity `2.1406 dBi` matches exact analytical $4/\text{Cin}(2\pi) = 2.1509\text{ dBi}$; PEC monopole adds exact `+3.0104 dB` ($10\log_{10} 2 = 3.0103\text{ dB}$); parallel dipole mutual impedance $Z_{12}(0.25\lambda) = 36.48 - j33.33\ \Omega$ tracks closed-form thin-wire Carter $40.76 - j28.33\ \Omega$.
2. **`NT`/`TL` Coupled Networks, 3D Near-Fields & `EX 1` Optical Theorem**:
   - Quarter-wave `TL` satisfies exact analytical impedance inversion $Y_{\text{in}} - Y_{\text{ant1}} = Z_{\text{ant2}} / Z_0^2$, and crossed `-Z0` flips driven-port current phase by $180^\circ$.
   - 3-element crossed-`TL` LPDA (`lpda_3el_tl.nec`) achieves `D = 5.83 dBi`, `F/B = 15.08 dB` end-fire toward `+X`, `Poynting err = 3.33e-05`, and 8/8 certification; lossy `NT` conserves `P_in = P_rad + P_loss_wire + network_loss_w`, while non-passive negative-conductance `NT` fails `non_negative_ohmic_loss`.
   - 3D near fields (`NE`/`NH`) satisfy exact PEC boundary conditions ($|E_x|, |E_y|, |H_z| < 10^{-13}$ at $z = 0$, identically `0` for $z < 0$), far-field wave impedance $|E|/|H| \to \eta_0$ at $50\lambda$, and closed-sphere Fresnel-zone Poynting flux $\oint \mathbf{S}\cdot d\mathbf{A} = P_{\text{rad}}$ at $r = 0.6\lambda$.
   - `EX 1` broadside resonant dipole monostatic RCS reaches `~0.85 lambda^2` (textbook `0.86 lambda^2`), cross-pol produces `< 1e-12 A` zero scattering, and lossless, lossy-copper, and PEC-ground scatterers all obey the generalized Optical Theorem $\sigma_{\text{ext}} = \sigma_{\text{scat}} + \sigma_{\text{abs}}$ to `< 1e-4`.
3. **Complete NEC-2 Geometry, Load, `GS` Unit & Encoding Invariance**: `GC` tapered wire, `GR 1 4`, `GX`, `GE -1`, all 7 `LD -1..5`, `GS` cm/inch scaling (`1.06e-14` / `3.64e-14`), and UTF-8 / UTF-8 BOM / UTF-16 LE/BE BOM (`< 1e-14` parity + 16 MiB guard) are verified across library tests and real CLI subprocesses.
4. **Anti-Illusion Genuine Reciprocity & Tamper Detection**: Near-field $Z_{mn}$ and $Z_{nm}$ are evaluated genuinely in both directions without copying; `audit_simulation` independently sums `feedpoints.p_in_w`, `currents.ohmic_loss_w`, and `network_loss_w` and recomputes Poynting balance and efficiency from raw powers, rejecting forged totals, forged network losses, residual/symmetry tampering, negative passivity, `NaN`, and coarse meshes.

---

## 4. Cross-Backend Release Performance (`tools/bench_perf.py`)

Measured end-to-end wall-clock runtime of `cmd/audit_suite` (10 multi-frequency antenna fixtures = **64 full complex 3D thin-wire MoM solves + crossed-`TL` LPDA + 2-port & 3-port `[Z]`/`[S]` sweeps + 3D near-fields + `EX 1` RCS + 3D far-field patterns + 8-check Poynting audits + SHA-256 digests**, 1 warmup + 5-run median, Release build under `moonc v1.0.0-rc3+59b6157b9`):

| Target Backend | Runtime Engine | 5-Run Median (ms) | Best / Min (ms) | Avg per Full MoM Freq Solve |
|---|---|---:|---:|---:|
| `native` | Compiled native executable | **1016.66 ms** | 1000.63 ms | ~15.9 ms |
| `wasm-gc` | `moonrun` Wasm-GC runtime | **1414.05 ms** | 1340.22 ms | ~22.1 ms |
| `js` | Node.js `v24.18.0` | **1766.25 ms** | 1446.84 ms | ~27.6 ms |

---

## 5. License & Hygiene Verification

- `LICENSE` SHA-256: `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30` (exact OSI Apache-2.0, 11,358 bytes, LF pinned in `.gitattributes`).
- Zero `.unwrap()`, `panic()`, `abort()`, `todo()`, bare `Err(_) => ()`, wildcard `_ => ()`, or `pub struct { priv ... }` across all non-test `.mbt` files.
