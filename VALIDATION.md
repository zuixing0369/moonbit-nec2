# Validation & Numerical Verification Report (`VALIDATION.md`)

All checks below were executed on **`moonc v1.0.0-rc3+59b6157b9`** (`moon 0.1.20261218`), Node.js `v24.18.0`, and Python `3.13.9` with NumPy & SciPy.

---

## 1. Automated Gate Matrix

| Gate / Script | Scope | Result |
|---|---|---|
| `python tools/check-moonc-version.py` | Compiler floor `>= 1.0.0-rc1` | **PASS** (`moonc 1.0.0-rc3 >= 1.0.0-rc1`) |
| `moon fmt --check` | Code formatting hygiene | **PASS** (0 diffs) |
| `moon info --target wasm-gc` | Frozen `.mbti` public interface snapshots (`// Generated file, DON'T EDIT IT`) | **PASS** (5 `.mbti` files verified) |
| `moon check --target all --deny-warn` | Typecheck across `js`, `wasm-gc`, `native` | **PASS** (0 warnings, 0 errors) |
| `moon test --target {js,wasm-gc,native} --deny-warn` | 54 unit/white-box/adversarial tests + 6 `README.mbt.md` `mbt check` doc-tests | **60/60 PASS** on all 3 backends |
| `moon build --target {js,wasm-gc,native} --release --deny-warn` | Release build for library, 4 `cmd/*` binaries, and `js/` CJS export | **PASS** (0 warnings) |
| `python tools/ci-consumers.py` | Real subprocess contract tests for `tools/nec2.cjs` (all 11 subcommands incl. `two-port` & `s2p`, BOM/CRLF, `--stdin`/`-`, `--out --exclusive`, exit codes `0/2/3`) | **33/33 PASS** |
| `python tools/ci-public-consumer.py` | Standalone `examples/public_consumer` importing `zuixing0369/nec2@0.1.0` inside isolated `moon work` workspace on `js`, `wasm-gc`, `native` (incl. UTF-16 LE BOM `parse_nec_bytes`, 2-port `[Z]`/`[S]`, `.s1p`/`.s2p`, SVGs & HTML) | **PASS** (identical across all 3 backends) |
| `moon package --list && python tools/ci-package.py` | Real Mooncakes archive integrity (incl. `PROPOSAL.md`, `tools/bench_perf.py`, all 7 `.nec` fixtures) + verbatim OSI Apache-2.0 SHA-256 + 9 adversarial mutant rejections | **PASS (9/9 mutants rejected)** |
| `python verification/verify_oracle.py` | Independent Python 3 + NumPy/SciPy (`scipy.linalg.solve`, `scipy.special.ive`, `leggauss(24)`) EM oracle across all 7 fixtures + 2-port `[Z]`/`[S]` + 3-backend parity + LICENSE SHA-256 | **PASS (`max_z_rel = 4.76e-14`, `2p_s_err = 2.08e-15`)** |

---

## 2. Independent Python 3 + NumPy/SciPy Electromagnetic Oracle Results

`verification/verify_oracle.py` re-implements the NEC-2 parser, 3D thin-wire Galerkin MPIE matrix assembly, Kelvin/Bessel wire surface impedance via `scipy.special.ive(0, z) / scipy.special.ive(1, z)`, dense complex linear solve via `scipy.linalg.solve`, PEC image reflections, 2-port mutual `[Y]`/`[Z]`/`[S]` extraction, and 24-point Gauss-Legendre spherical radiation integration independently of MoonBit.

| Fixture (`examples/*.nec`) | Freq (MHz) | $R_{\text{in}}$ ($\Omega$) | $X_{\text{in}}$ ($\Omega$) | $D_{\max}$ (dBi) | $G_{\max}$ (dBi) | F/B (dB) | Eff (%) | Worst Poynting Err | Oracle $Z$ Rel Err |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `dipole_halfwave.nec` | 299.792 | 72.9456 | +4.3234 | 2.1406 | 2.1406 | 0.00 | 100.00 | `1.05e-05` | `3.48e-14` |
| `monopole_pec.nec` | 299.792 | 36.5844 | +2.7985 | 5.1510 | 5.1510 | 0.00 | 100.00 | `1.05e-05` | `4.76e-14` |
| `yagi_3el.nec` | 299.792 | 22.5931 | +7.0322 | 8.4368 | 8.4368 | 20.48 | 100.00 | `4.75e-05` | `1.86e-14` |
| `dipole_loaded_copper.nec` | 299.792 | 98.1494 | +4.4811 | 2.1406 | 0.8530 | 0.00 | 74.34 | `7.24e-06` | `3.22e-14` |
| `dipole_scaled_cm.nec` | 299.792 | 72.9456 | +4.3234 | 2.1406 | 2.1406 | 0.00 | 100.00 | `1.05e-05` | `7.11e-15` |
| `dipole_scaled_inches.nec` | 299.792 | 72.9456 | +4.3234 | 2.1406 | 2.1406 | 0.00 | 100.00 | `1.05e-05` | `1.27e-14` |
| `phased_array_2el.nec` | 299.792 | 48.9294 | +9.0016 | 5.6503 | 5.6503 | 3.40 | 100.00 | `8.86e-06` | `4.79e-15` |

### 2-Port Coupled Array Mutual Impedance & Scattering Parity (`examples/phased_array_2el.nec`, 299.792458 MHz)

| Metric | Pure MoonBit (`solve_two_port_network`) | Independent SciPy Oracle | Parity / Error |
|---|---:|---:|---:|
| Self Impedance $Z_{11} = Z_{22}$ | `70.3152 + j3.1263 ohm` | `70.3152 + j3.1263 ohm` | `< 5.0e-15` rel |
| Mutual Impedance $Z_{12} = Z_{21}$ | `36.4746 - j33.3233 ohm` | `36.4746 - j33.3233 ohm` | `4.97e-15` rel |
| Mutual Coupling $|S_{21}|$ ($Z_0 = 50\ \Omega$) | `-9.409 dB` | `-9.409 dB` | `2.08e-15` abs |
| Lorentz Reciprocity $|Z_{12} - Z_{21}| / |Z_{11}|$ | `6.23e-16` (JS/Wasm-GC), `1.18e-15` (Native) | `< 1e-15` | `< 1e-12` gate |
| Passivity $|S_{11}|^2 + |S_{21}|^2$ | `0.176 < 1.0` (`is_passive = true`) | `0.176 < 1.0` | Strictly passive |

Summary oracle bounds across all 7 fixtures + 2-port `[Z]`/`[S]`:
- **Max Impedance Relative Error vs SciPy**: **`4.76e-14`** (`< 1e-11` gate)
- **Max Directivity / Gain Error vs SciPy**: **`4.00e-14 dB`** (`< 1e-11` gate)
- **Max Front-to-Back Error vs SciPy**: **`2.42e-13 dB`** (`< 1e-11` gate)
- **Max Radiation Efficiency Error vs SciPy**: **`7.77e-15`** (`< 1e-11` gate)
- **Max 2-Port $[Z]$ / $[S]$ Error vs SciPy**: **`4.97e-15`** / **`2.08e-15`** (`< 1e-11` gate)
- **3-Backend Cross-Parity (`js` vs `wasm-gc` vs `native`)**: max drift **`4.22e-13`**, identical 64-hex SHA-256 canonical deck digests.

---

## 3. Physical Invariance, Encoding Invariance & Anti-Illusion Checks

1. **Half-Wave Dipole**: Center-fed $0.478\lambda$ wire ($a = 0.001\lambda$) yields $Z_{\text{in}} = 72.95 + j4.32\ \Omega$, $D = 2.141\text{ dBi}$ (textbook $2.15\text{ dBi}$), E-plane HPBW $= 78.37^\circ$ (textbook $78^\circ$), H-plane HPBW $= 360.0^\circ$, resonant $f_0 = 298.34\text{ MHz}$. Ultra-thin $0.5\lambda$ wire ($a = 10^{-5}\lambda$) approaches $77.59 + j42.78\ \Omega$ with Poynting error `1.32e-08`.
2. **PEC Ground Image Theory (`GE 1` / `GN 1`)**: Quarter-wave vertical monopole ($0.239\lambda$) yields $Z_{\text{in}} = 36.58 + j2.80\ \Omega$ ($\approx Z_{\text{dipole}}/2$), $D = 5.151\text{ dBi}$ ($+3.0104\text{ dB}$ over free-space dipole), and upper-hemisphere E-plane HPBW $= 39.18^\circ$ (exact half of $78.37^\circ$).
3. **`GS` Physical Unit Scaling Invariance**: Full 9-frequency sweeps of `dipole_halfwave.nec` (meters), `dipole_scaled_cm.nec` (`GS 0 0 0.01`), and `dipole_scaled_inches.nec` (`GS 0 0 0.0254`) agree to relative impedance drift **`4.88e-14`** (cm) and **`4.45e-14`** (inches), well below `< 1e-12`.
4. **Byte Encoding Invariance (`parse_nec_bytes`)**: Identical `.nec` decks encoded as UTF-8, UTF-8 BOM, UTF-16 LE BOM + CRLF, and UTF-16 BE BOM + LF produce `< 1e-14` impedance difference; invalid UTF-8 lead/continuation bytes, overlong encodings, UTF-8 surrogates, and odd-length UTF-16 streams fail closed with `InvalidEncoding`.
5. **Phased-Array Beam Steering & Mutual-Coupling Compensation**: `0°/0°` broadside steers to $\pm Y$ (`F/B = 0.00 dB`); `0°/-90°` quadrature voltage drive steers end-fire along $+X$ (`D = 5.65 dBi`, `F/B = 3.40 dB`); mutual-coupling-compensated feed ($V = [Z][1, -j]^T$) raises cardioid F/B to **`26.71 dB`**; `0°/180°` anti-phase steers bidirectional end-fire along $\pm X$.
6. **Anti-Illusion Tamper Detection (`network_adversarial_test.mbt`)**: Artificially perturbing `p_rad_w` while forging `poynting_rel_error = 0.0`, injecting `linear_residual_rel = 1e-5` / `matrix_symmetry_err = 1e-6`, injecting negative `r_in_ohm` / `p_loss_w`, injecting `NaN`, or supplying coarse under-discretized meshes ($\Delta l > \lambda/6$) all cause `audit_simulation`/`audit_nec` to return `certified = false` and CLI `tools/nec2.cjs audit` to exit `3`.

---

## 4. Cross-Backend Release Performance (`tools/bench_perf.py`)

Measured end-to-end wall-clock runtime of `cmd/audit_suite` (7 multi-frequency antenna fixtures = **51 full complex 3D thin-wire MoM solves + 2-port `[Z]`/`[S]` sweep + 3D far-field patterns + 8-check Poynting audits + SHA-256 digests**, 1 warmup + 5-run median, Release build under `moonc v1.0.0-rc3+59b6157b9`):

| Target Backend | Runtime Engine | 5-Run Median (ms) | Best / Min (ms) | Avg per Full MoM Freq Solve |
|---|---|---:|---:|---:|
| `native` | Compiled native executable | **337.85 ms** | 332.06 ms | ~6.6 ms |
| `js` | Node.js `v24.18.0` | **569.82 ms** | 552.72 ms | ~11.2 ms |
| `wasm-gc` | `moonrun` Wasm-GC runtime | **603.51 ms** | 593.27 ms | ~11.8 ms |

---

## 5. License & Hygiene Verification

- `LICENSE` SHA-256: `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30` (exact OSI Apache-2.0, 11,358 bytes, LF pinned in `.gitattributes`).
- Zero `.unwrap()`, `panic()`, `abort()`, `todo()`, bare `Err(_) => ()`, wildcard `_ => ()`, or `pub struct { priv ... }` across all non-test `.mbt` files.
