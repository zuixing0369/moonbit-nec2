# `moonbit-nec2` (`zuixing0369/nec2@0.3.2`)

Clean-room pure MoonBit 1.0 **NEC-2 Wire Antenna Method-of-Moments (MoM) Electromagnetic Solver, Complete Thin-Wire `.nec` Card Deck Codec (`GW`+`GC`/`GA`/`GH`/`GM`/`GR`/`GX`/`GS`/`GE`/`LD`/`NT`/`TL`/`NE`/`NH`/`EX 0/1`/`GN`/`FR`/`RP`), General $N$-Port Mutual Impedance / Touchstone `.s1p`/`.s2p`/`.sNp` Engine, 3D Near-Field & Plane-Wave RCS Solver, Poynting Auditor, and Polar/Smith/VSWR SVG & HTML5 Visualizer**.

- **100% Pure MoonBit 1.0**: verified on **`moonc v1.0.0-rc3+59b6157b9`** (`moon 0.1.20261218`), modern `moon.mod` + `moon.pkg` DSL, zero C FFI, zero Fortran/C code reuse, and zero third-party runtime dependencies (only `moonbitlang/core`).
- **Fail-Closed & Zero Panics**: zero `.unwrap()`, `panic()`, `abort()`, `todo()`, bare `Err(_) => ()`, or wildcard `_ => ()` ignore arms across all non-test `.mbt` files; pure MoonBit `parse_nec_bytes` powers the CLI directly (UTF-8 / UTF-8 BOM / UTF-16 LE/BE BOM + 16 MiB safety guard).
- **3-Backend Parity**: verified identical (`max drift = 4.25e-13`) across JavaScript (`js`), WebAssembly GC (`wasm-gc`), and Native (`native`) with **79/79** passing tests (71 unit/white-box/adversarial + 8 executable `README.mbt.md` doc-tests) and **50/50** CLI subprocess contracts.
- **Independent SciPy & Carter/Balanis Analytical EM Oracle Verified**: all 10 antenna benchmarks (incl. crossed-`TL` 3-element LPDA) + 2/3-port `[Z]`/`[S]` + 3D near-field `(E, H, S)` + `EX 1` plane-wave RCS & Optical Theorem verified to **`3.12e-14`** max impedance error, **`5.40e-15`** near-field error, and **`2.91e-15`** RCS error against an independent Python 3 + NumPy/SciPy reference solver.

> **Live Publication & CI Status**: Published live on `mooncakes.io` as **`zuixing0369/nec2@0.3.2`** ([https://mooncakes.io/docs/zuixing0369/nec2](https://mooncakes.io/docs/zuixing0369/nec2), `HTTP 200` verified, installable via `moon add zuixing0369/nec2@0.3.2`) from [https://github.com/zuixing0369/moonbit-nec2](https://github.com/zuixing0369/moonbit-nec2), with full-matrix green GitHub Actions CI ([Run `52773545823`](https://github.com/zuixing0369/moonbit-nec2/actions/runs/52773545823) on `moonc >= 1.0.0-rc3`, 3-backend debug + `--release` tests).

---

## Table of Contents

1. [Module Architecture](#module-architecture)
2. [Core Electromagnetic & Codec Capabilities](#core-electromagnetic--codec-capabilities)
3. [Quick Start & Public API Guide](#quick-start--public-api-guide)
4. [Node.js CLI Reference (`tools/nec2.cjs`)](#nodejs-cli-reference-toolsnec2cjs)
5. [Independent Python + NumPy/SciPy EM Oracle Accuracy](#independent-python--numpyscipy-em-oracle-accuracy)
6. [Cross-Backend Release Performance (`tools/bench_perf.py`)](#cross-backend-release-performance-toolsbench_perfpy)
7. [Specification Scope: In-Spec Core vs Out-of-Spec Non-Goals](#specification-scope-in-spec-core-vs-out-of-spec-non-goals)
8. [Verification, Packaging & Provenance](#verification-packaging--provenance)

---

## Module Architecture

| Module / Directory | Role & Key Public APIs | Highlights |
|---|---|---|
| `types.mbt` | Core NEC-2 AST, 3D mesh, `NT`/`TL`/`NE`/`NH`/`EX 1` cards, EM observables, 2-port & general $N$-port `[Y]`/`[Z]`/`[S]`, near-field, RCS, audit & diff types | Full `#derive(Debug, Eq, ToJson)`, zero warnings |
| `sha256.mbt` | Pure MoonBit FIPS 180-4 SHA-256 (`sha256_bytes_hex`, `sha256_string_hex`) | Verified against NIST test vectors |
| `complex.mbt` | Overflow-safe complex arithmetic (`c_add`..`c_div`, `asinh_d`), Kelvin/Bessel wire skin-effect impedance (`wire_surface_impedance_per_m`), partial-pivoting complex LU solver (`solve_complex_linear`, `complex_residual_rel`) | Matches `scipy.special.ive` & `scipy.linalg.solve` to `~1e-14` |
| `parser.mbt` | Fail-closed `.nec` text & byte parsers (`parse_nec`, `parse_nec_bytes`) | UTF-8 (with/without BOM), UTF-16 LE/BE BOM, CRLF/LF, commas/spaces, Fortran `D` exponents, `NT`/`TL`/`NE`/`NH`/`EX 1`, lossless `RP.xnda`, fail-closed `GN` radial check |
| `writer.mbt` | Canonical lossless NEC-2 serializer (`serialize_nec`) & Touchstone 1.0 exporters (`export_touchstone_s1p`, `export_touchstone_s2p`, `export_touchstone_snp`) | Direct ecosystem bridge into MoonBit RF `.s1p`/`.s2p`/`.sNp` Touchstone parsers |
| `geometry.mbt` | 3D wire mesh expansion & thin-wire validation (`build_wire_mesh`, `resolve_segment_index`, `resolve_load_segments`) | Expands `GW`+`GC`, `GA`, `GH`, `GM`, `GR`, `GX`, `GS`, `GE -1/0/1`; enforces `0 < a < dl` and `z >= 0` above PEC ground |
| `mom.mbt` | 3D thin-wire Galerkin MPIE solver (`solve_nec_at_freq`, `simulate_nec`), coupled `NT`/`TL` `(N+R)x(N+R)` solver, `EX 1` plane-wave RCS (`solve_plane_wave_rcs`), 2-port & general $N$-port extractor (`solve_two_port_network`, `solve_multi_port_network`), beamforming (`synthesize_array_voltages`) | Decoupled `GL-8`/`GL-16` analytical `1/R` + symmetric `GL4x4` dynamic kernel, genuine unsymmetrized reciprocity, all 7 `LD -1..5`, `NT`/`TL`, PEC images, exact KCL junctions |
| `pattern.mbt` | Closed-form linear-piece far-field (`linear_piece_far_moment`), 24×36 Gauss-Legendre $P_{\text{rad}}$, E/H cuts (`sample_principal_plane_cut`), and 3D near electric & magnetic fields (`expand_near_field_points`, `compute_near_field`) | Exact 3D `(E, H, S)` with PEC ground boundary conditions ($E_x=E_y=H_z=0$ at $z=0$) and far-field $\eta_0$ convergence |
| `audit.mbt` | Independent 8-check Poynting conservation & solver integrity auditor (`audit_nec`, `audit_simulation`) and snapshot comparator (`diff_nec`) | Anti-illusion: independently sums `feedpoints`, `currents`, and `network_loss_w`, recomputes Poynting balance & efficiency; rejects `NaN`/`Inf`, active networks & tampering |
| `viz.mbt` | Pure MoonBit offline visualizers (`render_polar_pattern_svg`, `render_smith_chart_svg`, `render_vswr_sweep_svg`, `render_report_html`) | Zero external dependencies, XML-escaped, embeds SHA-256 & Touchstone `.s1p` |
| `fixtures.mbt` & `examples/*.nec` | 10 original classic `.nec` benchmarks (`dipole_halfwave`, `monopole_pec`, `yagi_3el`, `dipole_loaded_copper`, `dipole_scaled_cm`, `dipole_scaled_inches`, `phased_array_2el`, `ground_plane_4radial`, `phased_array_3el`, `lpda_3el_tl`) | Covers dipole, PEC monopole, 45-seg Yagi, lossy copper, `GS` unit twins, `GR` 4-radial ground-plane, 2/3-port arrays, and crossed-`TL` LPDA with `NE` probes |
| `cmd/*` | 4 runnable MoonBit executables (`cmd/main`, `cmd/audit_suite`, `cmd/render_charts`, `cmd/render_report`) | Executable across `js`, `wasm-gc`, and `native` |
| `js/` & `tools/nec2.cjs` | Foreign-library CJS exports (`js/api.mbt`, text + raw `Bytes`) + 15-subcommand production Node.js CLI (`tools/nec2.cjs`, schema `moonbit.nec2.v1`) | Native pure-MoonBit UTF-8/UTF-16 LE/BE BOM decoding, 16 MiB guard, `--stdin`/`-`, `--out --exclusive` atomic hard-link publish, exit codes `0/2/3` |
| `examples/public_consumer/` | Standalone external MoonBit module importing `zuixing0369/nec2@0.3.2` | Verified identical on `js`, `wasm-gc`, and `native` via `tools/ci-public-consumer.py` |

---

## Core Electromagnetic & Codec Capabilities

1. **Fail-Closed Standard NEC-2 `.nec` Card Deck Codec & Pure-MoonBit Byte Decoding**:
   - Supports `CM`/`CE`, `GW`+`GC` taper, `GA` arcs, `GH` helices, `GM` Euler transforms/replication, `GR` cylindrical symmetry, `GX` plane reflections, `GS` global scaling (meters↔cm↔inches verified to **`3.64e-14`**), `GE -1/0/1`, `EX 0` voltage sources & **`EX 1` linearly polarized incident plane waves**, **all 7 NEC-2 `LD` types** (`-1..5`), **`NT` two-port reciprocal admittance networks** (incl. `NT 0 -1` clear), **`TL` straight & crossed (`Z0 < 0`) lossless transmission lines with shunt terminations**, **`NE`/`NH` rectangular & NEC-2 spherical near-field grids**, `GN -1/1` (fail-closed rejection of `NRADL != 0`), `FR 0/1`, lossless `RP 0` (`XNDA`), `XQ 0`, and `EN`.
   - `parse_nec_bytes(Bytes)` natively decodes UTF-8, UTF-8 BOM, UTF-16 LE BOM, and UTF-16 BE BOM with strict RFC 3629 UTF-8 and surrogate validation (`< 1e-14` parity in both library and CLI).
2. **3D Thin-Wire Galerkin MPIE + Coupled `NT`/`TL` Networks + Genuine Reciprocity**:
   - Dual-segment piecewise-linear Galerkin basis functions enforce free ends ($I=0$), exact $K$-way multi-wire KCL junctions, and PEC ground image continuation ($z \to -z$).
   - Near-field singular `1/R` integrals use decoupled `GL-8`/`GL-16` static + symmetric `GL4×4` dynamic kernels with genuine unsymmetrized $Z_{mn}$ vs $Z_{nm}$ evaluation.
   - `NT`/`TL` cards couple seamlessly into an augmented `(N + R) x (N + R)` port-admittance system, tracking generator current $I_{\text{gen}} = I_{\text{rad}} + I_{\text{net}}$ and exact network ohmic dissipation `network_loss_w` so Poynting energy conservation $P_{\text{in}} = P_{\text{rad}} + P_{\text{loss,wire}} + P_{\text{loss,net}}$ holds to `~1e-5`.
3. **3D Near Electric & Magnetic Fields (`NE`/`NH`) & Plane-Wave Scattering / RCS (`EX 1`)**:
   - `compute_near_field` evaluates exact 3D complex $(\mathbf{E}, \mathbf{H})$ and Poynting vector $\mathbf{S} = \frac{1}{2}\operatorname{Re}(\mathbf{E}\times\mathbf{H}^*)$ (exact PEC boundary $E_x = E_y = H_z = 0$ at $z = 0$, far-field $|\mathbf{E}|/|\mathbf{H}| \to \eta_0$, Fresnel closed-sphere flux $= P_{\text{rad}}$).
   - `solve_plane_wave_rcs` solves `EX 1` plane-wave scattering for monostatic/forward RCS ($\sigma$, dBsm, $\sigma/\lambda^2$) and verifies the generalized Optical Theorem $\sigma_{\text{ext}} = \sigma_{\text{scat}} + \sigma_{\text{abs}}$ to `~1e-5`.
4. **General $N$-Port Mutual Impedance `[Z]` / `[S]`, Touchstone Bridge, Anti-Illusion Audit & Offline Visuals**:
   - `solve_two_port_network`, `solve_multi_port_network`, `synthesize_array_voltages`, and `export_touchstone_s1p` / `s2p` / `snp` bridge directly into MoonBit Touchstone parsers (`guolei-dev/touchstone`).
   - `audit_nec` / `audit_simulation` enforce 8 independent conservation & passivity checks; `viz.mbt` generates zero-dependency Polar/Smith/VSWR SVGs and offline HTML5 engineering datasheets.

---

## Quick Start & Public API Guide

### Install from `mooncakes.io`

```bash
moon add zuixing0369/nec2@0.3.2
```

### Build, Test, and Run Built-In Executables

```bash
moon fmt --check
moon check --target all --deny-warn

# 79 tests (71 unit/white-box/adversarial + 8 README.mbt.md mbt check doc-tests) on all 3 targets (debug + --release)
moon test --target js --deny-warn
moon test --target wasm-gc --deny-warn
moon test --target native --deny-warn
moon test --target js --release --deny-warn
moon test --target wasm-gc --release --deny-warn
moon test --target native --release --deny-warn

# Runnable demos across backends
moon run cmd/main --target wasm-gc
moon run cmd/audit_suite --target js
moon run cmd/render_charts --target wasm-gc > yagi_polar.svg
moon run cmd/render_report --target js > yagi_datasheet.html
```

All 8 executable MoonBit code examples are maintained in [README.mbt.md](README.mbt.md) and automatically compiled and executed by `moon test`.

---

## Node.js CLI Reference (`tools/nec2.cjs`)

First build the JS release bundle (`moon build --target js --release --deny-warn`). All JSON outputs carry `"schema": "moonbit.nec2.v1"`. Exit codes: `0` pass / valid / certified, `2` usage / I/O / invalid UTF-8 or UTF-16 / `>16 MiB` / exclusive collision / malformed `.nec`, `3` audit failed or diff exceeded tolerance.

| Subcommand | Description | Example Command |
|---|---|---|
| `inspect` | Parse `.nec` deck, expand 3D mesh, report segments, `TL`/`NT`/`NE`/`NH`, bbox & SHA-256 | `node tools/nec2.cjs inspect examples/lpda_3el_tl.nec` |
| `solve` | Solve 3D thin-wire MoM (+ `NT`/`TL`) at `--freq <MHz>` & `--z0 <ohm>` | `node tools/nec2.cjs solve --freq 299.792458 examples/dipole_halfwave.nec` |
| `sweep` | Run full `FR` multi-frequency sweep with resonant $f_0$, min VSWR & gain | `node tools/nec2.cjs sweep --z0 50 examples/monopole_pec.nec` |
| `pattern` | Export 3D `(theta, phi)` far-field grid plus 72-sample E/H cuts | `node tools/nec2.cjs pattern --freq 299.792458 examples/yagi_3el.nec` |
| `near-field` | Evaluate 3D complex `(E, H, S)` from deck `NE`/`NH` cards or `--point x,y,z` | `node tools/nec2.cjs near-field examples/lpda_3el_tl.nec` |
| `rcs` | Solve `EX 1` plane-wave monostatic/forward RCS & Optical Theorem (`--theta/--phi/--eta`) | `node tools/nec2.cjs rcs --freq 298.34 examples/dipole_halfwave.nec` |
| `s1p` | Export 1-port Touchstone 1.0 `.s1p` sweep (`# MHZ S RI R <z0>`) | `node tools/nec2.cjs s1p --z0 50 --out dipole.s1p --exclusive examples/dipole_halfwave.nec` |
| `two-port` | Solve 2-port mutual `[Y]`/`[Z]`/`[S]`, Lorentz reciprocity & passivity | `node tools/nec2.cjs two-port --z0 50 examples/phased_array_2el.nec` |
| `s2p` | Export 2-port Touchstone 1.0 `.s2p` coupling file (`f S11 S21 S12 S22`) | `node tools/nec2.cjs s2p --z0 50 --out array.s2p --exclusive examples/phased_array_2el.nec` |
| `multi-port` | Solve general $N$-port mutual `[Y]`/`[Z]`/`[S]` for arbitrary $M \ge 1$ ports | `node tools/nec2.cjs multi-port --z0 50 examples/phased_array_3el.nec` |
| `snp` | Export general $N$-port Touchstone 1.0 `.sNp` file (`.s1p`/`.s2p`/`.s3p`/`.sNp`) | `node tools/nec2.cjs snp --z0 50 --out array3.s3p --exclusive examples/phased_array_3el.nec` |
| `audit` | Run 8-check Poynting conservation & integrity gate (exit `3` on fail) | `node tools/nec2.cjs audit examples/lpda_3el_tl.nec` |
| `diff` | Compare two `.nec` designs for impedance, VSWR, gain & F/B drift (exit `3` on fail) | `node tools/nec2.cjs diff --max-z-rel 1e-12 examples/dipole_halfwave.nec examples/dipole_scaled_cm.nec` |
| `render-svg` | Render offline SVG (`--mode polar`, `--mode smith`, or `--mode vswr`) | `node tools/nec2.cjs render-svg --mode smith --out dipole_smith.svg examples/dipole_halfwave.nec` |
| `render-html` | Render self-contained offline HTML5 Antenna Engineering Datasheet | `node tools/nec2.cjs render-html --out yagi_report.html --exclusive examples/yagi_3el.nec` |

---

## Independent Python + NumPy/SciPy & Carter Analytical EM Oracle Accuracy

`verification/verify_oracle.py` independently re-implements the complete NEC-2 solver (`GW`+`GC`/`GM`/`GR`/`GX`/`GS`, `LD -1..5`, `NT`/`TL`, `NE`/`NH`, `EX 1`, PEC images, $N$-port `[Y]`/`[Z]`/`[S]`, 24-pt Gauss-Legendre $P_{\text{rad}}$, and closed-form Carter/Balanis `scipy.special.sici`), cross-checking all 3 compiled MoonBit Release targets (`js`, `wasm-gc`, `native`):

| Benchmark Fixture (`examples/*.nec`) | $Z_{\text{in}}$ ($\Omega$) @ 299.79 MHz | Directivity / Gain (dBi) | F/B (dB) | Eff (%) | True Sym Err | Worst Poynting Err | SciPy Oracle $Z$ Rel Err |
|---|---:|---:|---:|---:|---:|---:|---:|
| `examples/dipole_halfwave.nec` | `72.94 + j4.32` | `2.14 / 2.14` | `0.00` | `100.00` | `2.0e-16` | `1.05e-05` | `5.17e-15` |
| `examples/monopole_pec.nec` (`GE 1`, `GN 1`) | `36.58 + j2.79` | `5.15 / 5.15` | `0.00` | `100.00` | `2.3e-16` | `1.05e-05` | `1.84e-14` |
| `examples/yagi_3el.nec` (45 segs) | `22.60 + j7.02` | `8.44 / 8.44` | `20.49` | `100.00` | `3.1e-16` | `4.75e-05` | `1.93e-14` |
| `examples/dipole_loaded_copper.nec` (`LD 5`+`LD 0`) | `98.15 + j4.47` | `2.14 / 0.85` | `0.00` | `74.34` | `2.0e-16` | `7.24e-06` | `5.87e-15` |
| `examples/dipole_scaled_cm.nec` (`GS 0 0 0.01`) | `72.94 + j4.32` | `2.14 / 2.14` | `0.00` | `100.00` | `2.2e-16` | `1.05e-05` | `5.02e-15` |
| `examples/dipole_scaled_inches.nec` (`GS 0 0 0.0254`) | `72.94 + j4.32` | `2.14 / 2.14` | `0.00` | `100.00` | `2.6e-16` | `1.05e-05` | `3.12e-14` |
| `examples/phased_array_2el.nec` (2-port, 30 segs) | `48.94 + j9.02` | `5.65 / 5.65` | `3.40` | `100.00` | `2.3e-16` | `8.86e-06` | `2.68e-15` |
| `examples/ground_plane_4radial.nec` (`GR 1 4`, 37 segs) | `59.08 + j19.58` | `1.89 / 1.89` | `0.00` | `100.00` | `2.5e-09` | `9.19e-06` | `1.00e-14` |
| `examples/phased_array_3el.nec` (3-port `GM`, 39 segs) | `46.68 + j5.81` | `7.23 / 7.23` | `6.49` | `100.00` | `2.0e-16` | `6.33e-06` | `2.03e-14` |
| `examples/lpda_3el_tl.nec` (crossed `TL` + `NE`, 45 segs) | `66.23 - j25.47` | `5.83 / 5.83` | `15.08` | `100.00` | `2.5e-16` | `3.33e-05` | `2.71e-15` |

- **Global Oracle & Cross-Backend Summary**: `max_z_rel = 3.12e-14`, `max_gain_err = 5.42e-14 dB`, `max_fb_err = 1.24e-13 dB`, `max_eff_err = 6.00e-15`, `mp_z_rel = 1.82e-14`, **3D near-field `nf_rel = 5.40e-15`**, **`EX 1` RCS `rcs_rel = 2.91e-15`** (Optical Theorem `8.08e-06`), 3-backend max drift **`4.25e-13`**.

---

## Cross-Backend Release Performance (`tools/bench_perf.py`)

Measured end-to-end wall-clock runtime of `cmd/audit_suite` across all **10 multi-frequency antenna fixtures** (**64 full complex 3D MoM solves + crossed-`TL` LPDA + 2/3-port `[Z]`/`[S]` sweeps + 3D near-fields + `EX 1` RCS + 3D patterns + Poynting audits + SHA-256**, 1 warmup + 5-run median, Release builds under `moonc v1.0.0-rc3+59b6157b9`):

| Target Backend | Runtime Engine | 5-Run Median (ms) | Best / Min (ms) | Avg per Full MoM Freq Solve |
|---|---|---:|---:|---:|
| `native` | Compiled native executable | **1016.66 ms** | 1000.63 ms | ~15.9 ms |
| `wasm-gc` | `moonrun` Wasm-GC runtime | **1414.05 ms** | 1340.22 ms | ~22.1 ms |
| `js` | Node.js `v24.18.0` | **1766.25 ms** | 1446.84 ms | ~27.6 ms |

---

## Specification Scope: In-Spec Core vs Out-of-Spec Non-Goals

- **In-Spec Core Scope (100% Implemented & Verified)**:
  - Complete standard NEC-2 thin-wire `.nec` card codec (`CM`, `CE`, `GW`+`GC`, `GA`, `GH`, `GM`, `GR`, `GX`, `GS`, `GE -1/0/1`, `EX 0/1`, `LD -1..5`, `NT`, `TL`, `NE`, `NH`, `GN -1/1`, `FR 0/1`, lossless `RP 0`, `XQ 0`, `EN`) + pure-MoonBit UTF-8/UTF-16 LE/BE BOM byte decoding.
  - 3D thin-wire Galerkin MPIE MoM solver, coupled `NT`/`TL` networks, 3D near electric & magnetic fields, `EX 1` plane-wave RCS & Optical Theorem, PEC ground image theory, multi-wire $K$-way KCL junctions, Bessel skin-effect surface impedance, general $N$-port `[Y]`/`[Z]`/`[S]` & beamforming synthesis, Touchstone 1.0 `.s1p`/`.s2p`/`.sNp` export, 8-check anti-illusion Poynting audit, snapshot diff gate, and offline Polar/Smith/VSWR SVG & HTML5 rendering.
- **Out-of-Spec Non-Goals (Fail-Closed Rejected — Never Silently Ignored)**:
  - Lossy half-space Sommerfeld-Norton ground integrals (`GN 0` / `GN 2`) and finite radial ground screens (`GN 1 <NRADL != 0>`) (`InvalidGround`).
  - Surface patch modeling (`SP`/`SM`) and elliptically polarized / swept-angle plane waves (`EX 2..5`) (`UnsupportedCard` / `InvalidExcitation`).
  - Interactive desktop OpenGL 3D CAD editors.

---

## Verification, Packaging & Provenance

- **Live Registry & Remote CI Evidence**:
  - Mooncakes.io package page (`HTTP 200` verified): [https://mooncakes.io/docs/zuixing0369/nec2](https://mooncakes.io/docs/zuixing0369/nec2) (`moon add zuixing0369/nec2@0.3.2`)
  - GitHub repository: [https://github.com/zuixing0369/moonbit-nec2](https://github.com/zuixing0369/moonbit-nec2)
  - Green GitHub Actions CI (`moonc >= 1.0.0-rc3`, 3-backend debug + `--release` 79 tests + 50 CLI contracts + 10-mutant package gate + 10-fixture SciPy & Carter EM oracle): [Run `52773545823`](https://github.com/zuixing0369/moonbit-nec2/actions/runs/52773545823)
- **CI & Verification Scripts**:
  - `python tools/check-moonc-version.py` — enforces `moonc >= 1.0.0-rc3`
  - `python tools/ci-package.py` — validates real `moon package --list` archive (`zuixing0369-nec2-0.3.2.zip`, excluding `verification/` via `.moonignore`), OSI Apache-2.0 `LICENSE` SHA-256, all 10 `.nec` fixtures, and rejects **10/10** adversarial mutants
  - `python tools/ci-consumers.py` — **50/50** real subprocess contract tests against `tools/nec2.cjs`
  - `python tools/ci-public-consumer.py` — standalone external consumer verified identical on `js`, `wasm-gc`, and `native`
  - `python verification/verify_oracle.py` — independent Python 3 + NumPy/SciPy + Carter/Balanis analytical EM oracle & 3-backend parity across all 10 fixtures + 3D near-field + `EX 1` RCS
- **Documentation & Legal Provenance**:
  - [README.mbt.md](README.mbt.md) — 8 executable MoonBit `mbt check` doc-tests
  - [VALIDATION.md](VALIDATION.md) — complete numerical verification & benchmark report
  - [PROPOSAL.md](PROPOSAL.md) — concise 1-page MoonBit Hackathon 2026 proposal
  - [SOURCES.md](SOURCES.md) — 3-tier provenance audit
  - [LICENSE](LICENSE) & [NOTICE](NOTICE) — verbatim OSI Apache-2.0 (`11,358 B` LF, SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`) & clean-room attribution notice
