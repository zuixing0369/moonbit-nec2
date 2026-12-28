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
| `moon test --target {js,wasm-gc,native} --deny-warn` | 37 unit/white-box tests + 5 `README.mbt.md` `mbt check` doc-tests | **42/42 PASS** on all 3 backends |
| `moon build --target {js,wasm-gc,native} --release --deny-warn` | Release build for library, 4 `cmd/*` binaries, and `js/` CJS export | **PASS** (0 warnings) |
| `python tools/ci-consumers.py` | Real subprocess contract tests for `tools/nec2.cjs` (all 9 subcommands, BOM/CRLF, `--stdin`/`-`, `--out --exclusive`, exit codes `0/2/3`) | **29/29 PASS** |
| `python tools/ci-public-consumer.py` | Standalone `examples/public_consumer` importing `moonport/nec2@0.1.0` inside isolated `moon work` workspace on `js`, `wasm-gc`, `native` | **PASS** (identical across all 3 backends) |
| `moon package --list && python tools/ci-package.py` | Real Mooncakes archive integrity + verbatim OSI Apache-2.0 SHA-256 + 9 adversarial mutant rejections | **PASS (9/9 mutants rejected)** |
| `python verification/verify_oracle.py` | Independent Python 3 + NumPy/SciPy (`scipy.linalg.solve`, `scipy.special.ive`, `leggauss(24)`) EM oracle + 3-backend parity + LICENSE SHA-256 | **PASS (`max_z_rel = 4.76e-14`)** |

---

## 2. Independent Python 3 + NumPy/SciPy Electromagnetic Oracle Results

`verification/verify_oracle.py` re-implements the NEC-2 parser, 3D thin-wire Galerkin MPIE matrix assembly, Kelvin/Bessel wire surface impedance via `scipy.special.ive(0, z) / scipy.special.ive(1, z)`, dense complex linear solve via `scipy.linalg.solve`, PEC image reflections, and 24-point Gauss-Legendre spherical radiation integration independently of MoonBit.

| Fixture (`examples/*.nec`) | Freq (MHz) | $R_{\text{in}}$ ($\Omega$) | $X_{\text{in}}$ ($\Omega$) | $D_{\max}$ (dBi) | $G_{\max}$ (dBi) | F/B (dB) | Eff (%) | Worst Poynting Err | Oracle $Z$ Rel Err |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `dipole_halfwave.nec` | 299.792 | 72.9456 | +4.3234 | 2.1406 | 2.1406 | 0.00 | 100.00 | `1.05e-05` | `3.48e-14` |
| `monopole_pec.nec` | 299.792 | 36.5844 | +2.7985 | 5.1510 | 5.1510 | 0.00 | 100.00 | `1.05e-05` | `4.76e-14` |
| `yagi_3el.nec` | 299.792 | 22.5931 | +7.0322 | 8.4368 | 8.4368 | 20.48 | 100.00 | `4.75e-05` | `1.86e-14` |
| `dipole_loaded_copper.nec` | 299.792 | 98.1494 | +4.4811 | 2.1406 | 0.8530 | 0.00 | 74.34 | `7.24e-06` | `3.22e-14` |
| `dipole_scaled_cm.nec` | 299.792 | 72.9456 | +4.3234 | 2.1406 | 2.1406 | 0.00 | 100.00 | `1.05e-05` | `7.11e-15` |
| `dipole_scaled_inches.nec` | 299.792 | 72.9456 | +4.3234 | 2.1406 | 2.1406 | 0.00 | 100.00 | `1.05e-05` | `1.27e-14` |

Summary oracle bounds across all 6 fixtures:
- **Max Impedance Relative Error vs SciPy**: **`4.76e-14`** (`< 1e-11` gate)
- **Max Directivity / Gain Error vs SciPy**: **`4.00e-14 dB`** (`< 1e-11` gate)
- **Max Front-to-Back Error vs SciPy**: **`2.42e-13 dB`** (`< 1e-11` gate)
- **Max Radiation Efficiency Error vs SciPy**: **`7.77e-15`** (`< 1e-11` gate)
- **3-Backend Cross-Parity (`js` vs `wasm-gc` vs `native`)**: max drift **`4.22e-13`**, identical 64-hex SHA-256 canonical deck digests.

---

## 3. Physical Invariance & Textbook Benchmark Checks

1. **Half-Wave Dipole**: Center-fed $0.478\lambda$ wire ($a = 0.001\lambda$) yields $Z_{\text{in}} = 72.95 + j4.32\ \Omega$, $D = 2.141\text{ dBi}$ (textbook $2.15\text{ dBi}$), E-plane HPBW $= 78.37^\circ$ (textbook $78^\circ$), H-plane HPBW $= 360.0^\circ$, resonant $f_0 = 298.34\text{ MHz}$. Ultra-thin $0.5\lambda$ wire ($a = 10^{-5}\lambda$) approaches $77.59 + j42.78\ \Omega$ with Poynting error `1.32e-08`.
2. **PEC Ground Image Theory (`GE 1` / `GN 1`)**: Quarter-wave vertical monopole ($0.239\lambda$) yields $Z_{\text{in}} = 36.58 + j2.80\ \Omega$ ($\approx Z_{\text{dipole}}/2$), $D = 5.151\text{ dBi}$ ($+3.0104\text{ dB}$ over free-space dipole), and upper-hemisphere E-plane HPBW $= 39.18^\circ$ (exact half of $78.37^\circ$).
3. **`GS` Physical Unit Scaling Invariance**: Full 9-frequency sweeps of `dipole_halfwave.nec` (meters), `dipole_scaled_cm.nec` (`GS 0 0 0.01`), and `dipole_scaled_inches.nec` (`GS 0 0 0.0254`) agree to relative impedance drift **`4.88e-14`** (cm) and **`4.45e-14`** (inches), well below `< 1e-12`.
4. **3D Rotation Invariance (`GM`)**: Rotating the dipole by Euler angles $(35^\circ, 42^\circ, 17^\circ)$ and translating by $(0.5, -0.3, 0.8)\text{ m}$ preserves $Z_{\text{in}}$ to `< 1e-10` and directivity to `< 0.02 dB`.
5. **Poynting Conservation on Lossy Antennas (`LD 5` + `LD 0`)**: Copper conductivity $\sigma = 5.8\times 10^7\text{ S/m}$ (exact Kelvin/Bessel skin impedance) plus lumped $25\ \Omega$ feed resistor satisfies $|P_{\text{in}} - (P_{\text{rad}} + P_{\text{loss}})| / P_{\text{in}} = \mathbf{7.24\times 10^{-6}}$ with radiation efficiency $\eta = 74.34\%$.

---

## 4. Cross-Backend Release Performance (`tools/bench_perf.py`)

Measured end-to-end wall-clock runtime of `cmd/audit_suite` (6 multi-frequency antenna fixtures = **46 full complex 3D thin-wire MoM solves + 3D far-field patterns + 8-check Poynting audits + SHA-256 digests**, 1 warmup + 5-run median, Release build under `moonc v1.0.0-rc3+59b6157b9`):

| Target Backend | Runtime Engine | 5-Run Median (ms) | Best / Min (ms) | Avg per Full MoM Freq Solve |
|---|---|---:|---:|---:|
| `native` | Compiled native executable | **329.58 ms** | 306.04 ms | ~7.2 ms |
| `js` | Node.js `v24.18.0` | **552.74 ms** | 548.74 ms | ~12.0 ms |
| `wasm-gc` | `moonrun` Wasm-GC runtime | **587.60 ms** | 578.93 ms | ~12.8 ms |

---

## 5. License & Hygiene Verification

- `LICENSE` SHA-256: `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30` (exact OSI Apache-2.0, 11,358 bytes, LF pinned in `.gitattributes`).
- Zero `.unwrap()`, `panic()`, `abort()`, `todo()`, bare `Err(_) => ()`, or `pub struct { priv ... }` across all non-test `.mbt` files.
