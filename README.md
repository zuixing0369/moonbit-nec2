# `moonbit-nec2` (`zuixing0369/nec2@0.1.0`)

Clean-room pure MoonBit 1.0 **NEC-2 Wire Antenna Method-of-Moments (MoM) Electromagnetic Solver, `.nec` Card Deck Codec, Multi-Port Mutual Impedance / Touchstone `.s1p`/`.s2p` Engine, Poynting Power Conservation Auditor, and Polar Pattern / Smith Chart / VSWR SVG & HTML5 Visualizer**.

- **100% Pure MoonBit 1.0**: verified on **`moonc v1.0.0-rc3+59b6157b9`** (`moon 0.1.20261218`), modern `moon.mod` + `moon.pkg` DSL, zero C FFI, zero Fortran/C code reuse, and zero third-party runtime dependencies (only `moonbitlang/core`).
- **Fail-Closed & Zero Panics**: zero `.unwrap()`, `panic()`, `abort()`, `todo()`, bare `Err(_) => ()`, or wildcard `_ => ()` ignore arms across all non-test `.mbt` files.
- **3-Backend Parity**: verified identical (`max drift = 4.22e-13`) across JavaScript (`js`), WebAssembly GC (`wasm-gc`), and Native (`native`) with **60/60** passing tests (54 unit/white-box/adversarial + 6 executable `README.mbt.md` doc-tests) and **33/33** CLI subprocess contracts.
- **Independent SciPy EM Oracle Verified**: all 7 antenna benchmarks + 2-port mutual impedance $[Z]$ / scattering $[S]$ matrices verified to **`4.76e-14`** max impedance error and **`2.08e-15`** max $S$-parameter error against an independent Python 3 + NumPy/SciPy (`scipy.linalg.solve`, `scipy.special.ive`, `leggauss(24)`) reference solver.

> **Live Publication & CI Status**: Published live on `mooncakes.io` as **`zuixing0369/nec2@0.1.0`** ([https://mooncakes.io/docs/zuixing0369/nec2](https://mooncakes.io/docs/zuixing0369/nec2), `HTTP 200` verified `2026-12-28`, installable via `moon add zuixing0369/nec2@0.1.0`) from [https://github.com/zuixing0369/moonbit-nec2](https://github.com/zuixing0369/moonbit-nec2), with full-matrix green GitHub Actions CI ([Run `52321484718`](https://github.com/zuixing0369/moonbit-nec2/actions/runs/52321484718) on `moonc v1.0.0-rc3`).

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
| `types.mbt` | Core NEC-2 AST, 3D mesh, EM observables, 2-port `[Y]`/`[Z]`/`[S]` types, audit & diff reports (`NecDeck`, `WireMesh`, `FrequencySolution`, `TwoPortNetworkResult`, `NecAuditCertificate`, `NecDiffReport`, `NecError`) | Full `#derive(Debug, Eq, ToJson)`, zero warnings |
| `sha256.mbt` | Pure MoonBit FIPS 180-4 SHA-256 (`sha256_bytes_hex`, `sha256_string_hex`) | Verified against NIST test vectors |
| `complex.mbt` | Overflow-safe complex arithmetic (`c_add`..`c_div`, `asinh_d`), Kelvin/Bessel wire skin-effect impedance (`wire_surface_impedance_per_m`), partial-pivoting complex LU solver (`solve_complex_linear`, `complex_residual_rel`) | Matches `scipy.special.ive` & `scipy.linalg.solve` to `~1e-14` |
| `parser.mbt` | Fail-closed `.nec` text & byte parsers (`parse_nec`, `parse_nec_bytes`) | UTF-8 (with/without BOM), UTF-16 LE/BE BOM, CRLF/LF, commas/spaces, Fortran `D` exponents, 1-based line diagnostics |
| `writer.mbt` | Canonical lossless NEC-2 serializer (`serialize_nec`) & Touchstone 1.0 exporters (`export_touchstone_s1p`, `export_touchstone_s2p`) | Direct ecosystem bridge into MoonBit RF `.s1p`/`.s2p` Touchstone parsers |
| `geometry.mbt` | 3D wire mesh expansion & thin-wire validation (`build_wire_mesh`, `resolve_segment_index`, `resolve_load_segments`) | Expands `GW`, `GA`, `GH`, `GM`, `GS`; enforces `0 < a < dl` and `z >= 0` above PEC ground |
| `mom.mbt` | 3D thin-wire Galerkin MPIE solver (`solve_nec_at_freq`, `simulate_nec`) & 2-port network extractor (`solve_two_port_network`) | Analytical `1/R` singularity extraction, PEC images, exact KCL $K$-way junctions, Lorentz reciprocity |
| `pattern.mbt` | Exact closed-form linear-piece far-field integral (`linear_piece_far_moment`), 24×36 Gauss-Legendre $P_{\text{rad}}$, E/H principal cuts (`sample_principal_plane_cut`), F/B & HPBW | Unboxed stack `Double` inner loop for high Native/Wasm-GC/JS throughput |
| `audit.mbt` | Independent 8-check Poynting conservation & solver integrity auditor (`audit_nec`, `audit_simulation`) and snapshot comparator (`diff_nec`) | Anti-illusion: independently recomputes Poynting balance & efficiency from raw powers; rejects `NaN`/`Inf` & tampering |
| `viz.mbt` | Pure MoonBit offline visualizers (`render_polar_pattern_svg`, `render_smith_chart_svg`, `render_vswr_sweep_svg`, `render_report_html`) | Zero external dependencies, XML-escaped, embeds SHA-256 & Touchstone `.s1p` |
| `fixtures.mbt` & `examples/*.nec` | 7 original classic `.nec` benchmarks (`dipole_halfwave`, `monopole_pec`, `yagi_3el`, `dipole_loaded_copper`, `dipole_scaled_cm`, `dipole_scaled_inches`, `phased_array_2el`) | Covers textbook dipole, PEC monopole, 45-seg Yagi, lossy copper, `GS` unit twins, and coupled 2-port array |
| `cmd/*` | 4 runnable MoonBit executables (`cmd/main`, `cmd/audit_suite`, `cmd/render_charts`, `cmd/render_report`) | Executable across `js`, `wasm-gc`, and `native` |
| `js/` & `tools/nec2.cjs` | Foreign-library CJS exports (`js/api.mbt`) + 11-subcommand production Node.js CLI (`tools/nec2.cjs`, schema `moonbit.nec2.v1`) | `--stdin`/`-`, `--out --exclusive` atomic hard-link publish, strict UTF-8, exit codes `0/2/3` |
| `examples/public_consumer/` | Standalone external MoonBit module importing `zuixing0369/nec2@0.1.0` | Verified identical on `js`, `wasm-gc`, and `native` via `tools/ci-public-consumer.py` |

---

## Core Electromagnetic & Codec Capabilities

1. **Fail-Closed Standard NEC-2 `.nec` Card Deck Codec & Byte Decoding**:
   - Supports `CM`/`CE` comments, `GW` straight wires, `GA` X-Z circular arcs, `GH` 3D helices/spirals, `GM` right-handed X-Y-Z Euler rotations + translations + tag-incremented replication, **`GS` global scaling** (meters↔cm↔inches verified to **`4.45e-14`** relative impedance drift, `< 1e-12`), `GE 0`/`1`, `EX 0` voltage sources, `LD 0` series RLC, `LD 1` parallel RLC, `LD 4` fixed complex impedance, `LD 5` finite wire conductivity $\sigma$ (exact modified-Bessel skin-effect impedance), `GN -1`/`1`, `FR 0`/`1` linear & multiplicative sweeps, `RP 0` far-field grids, `XQ 0`, and `EN`.
   - `parse_nec_bytes(Bytes)` transparently handles UTF-8 (with or without BOM), UTF-16 LE BOM (`0xFF 0xFE`), and UTF-16 BE BOM (`0xFE 0xFF`) with strict RFC 3629 UTF-8 and surrogate validation (verified to `< 1e-14` impedance parity across encodings).
2. **3D Thin-Wire Galerkin Mixed-Potential EFIE (MPIE) + Exact PEC Image Theory**:
   - Dual-segment piecewise-linear Galerkin basis functions enforce $I = 0$ at free wire tips, exact Kirchhoff's Current Law (KCL) across arbitrary $K$-way multi-wire junctions, and seamless mirror-image current continuation ($z \to -z$, $(-I_x, -I_y, +I_z)$, $-q$) across the infinite PEC ground plane (`GE 1` / `GN 1`).
   - Exact Galerkin symmetry ($Z_{mn} = Z_{nm}$) guarantees Lorentz reciprocity and sharp Poynting energy conservation ($|P_{\text{in}} - (P_{\text{rad}} + P_{\text{loss}})| / P_{\text{in}} \sim 10^{-5}\text{ to }10^{-8}$).
3. **Multi-Port Mutual Impedance $[Z]$ / Scattering $[S]$ & MoonBit RF Touchstone Bridge**:
   - `solve_two_port_network` computes the full 2-port short-circuit admittance $[Y]$, open-circuit mutual impedance $[Z] = [Y]^{-1}$, and Kurokawa scattering matrix $[S] = ([Z] - Z_0[I])([Z] + Z_0[I])^{-1}$ across frequency sweeps, verifying Lorentz reciprocity ($|Z_{12} - Z_{21}| / |Z_{11}| < 10^{-15}$, $|S_{12} - S_{21}| < 10^{-15}$) and strict passivity ($|S_{11}|^2 + |S_{21}|^2 < 1$).
   - `export_touchstone_s1p` and `export_touchstone_s2p` export standard Touchstone 1.0 `# MHZ S RI R <z0>` reflection and 2-port coupling files directly consumable by MoonBit Touchstone libraries (`guolei-dev/touchstone`, `2160763843a-cpu/moonbit-touchstone`).
4. **Anti-Illusion Poynting Conservation Audit & Offline Engineering Visuals**:
   - `audit_nec` / `audit_simulation` independently recompute Poynting balance and radiation efficiency from raw powers across every swept frequency and reject any `NaN`/`Inf`, under-discretized mesh ($\Delta l / \lambda$), aspect-ratio violation ($a / \Delta l$), negative passivity, or tampered power fields.
   - Offline pure-MoonBit SVG generators produce Polar E/H-Plane Radiation Patterns, Normalized Impedance Smith Charts, VSWR/$|S_{11}|$ frequency plots, and self-contained HTML5 Antenna Engineering Datasheets.

---

## Quick Start & Public API Guide

### Install from `mooncakes.io`

```bash
moon add zuixing0369/nec2@0.1.0
```

### Build, Test, and Run Built-In Executables

```bash
moon fmt --check
moon check --target all --deny-warn

# 60 tests (54 unit/white-box/adversarial + 6 README.mbt.md mbt check doc-tests) on all 3 targets
moon test --target js --deny-warn
moon test --target wasm-gc --deny-warn
moon test --target native --deny-warn

# Runnable demos across backends
moon run cmd/main --target wasm-gc
moon run cmd/audit_suite --target js
moon run cmd/render_charts --target wasm-gc > yagi_polar.svg
moon run cmd/render_report --target js > yagi_datasheet.html
```

All 6 executable MoonBit code examples are maintained in [README.mbt.md](README.mbt.md) and automatically compiled and executed by `moon test`.

### Key MoonBit API Usage Patterns

#### 1. Parse (UTF-8 / UTF-16 Bytes or String), Solve, and Audit a Dipole or PEC Monopole

```moonbit
let text = @nec2.serialize_nec(@nec2.fixture_halfwave_dipole())
match @nec2.parse_nec(text) {
  Err(e) => println(e.message())
  Ok(deck) => {
    // Single-frequency MoM solve (or full sweep via @nec2.simulate_nec)
    match @nec2.solve_nec_at_freq(deck, 299.792458, z0_ohm=50.0) {
      Err(e) => println(e.message())
      Ok(sol) => {
        // Z_in = 72.95 + j4.32 ohm, D = 2.14 dBi, HPBW_E = 78.37 deg
        println(sol.primary_feed.r_in_ohm.to_string())
        println(sol.pattern.max_directivity_dbi.to_string())
      }
    }
    // 8-check Poynting power conservation & numerical integrity certificate
    match @nec2.audit_nec(deck) {
      Ok(cert) => println(cert.certified.to_string()) // true
      Err(e) => println(e.message())
    }
  }
}
```

#### 2. Coupled 2-Element Phased Array: Mutual Impedance $Z_{12}$, Compensation & `.s2p` Export

```moonbit
let arr = @nec2.fixture_phased_array_2el()
match @nec2.solve_two_port_network(arr, z0_ohm=50.0) {
  Err(e) => println(e.message())
  Ok(net) => {
    // At 299.79 MHz (d=0.25 lambda): Z11 = 70.32 + j3.13, Z12 = 36.47 - j33.32 ohm
    // Lorentz reciprocity |Z12 - Z21| / |Z11| = 6.2e-16, |S21| = -9.41 dB
    let s2p_text = @nec2.export_touchstone_s2p(net)
    println(s2p_text)
  }
}
```

#### 3. Offline SVG Charts & HTML5 Antenna Datasheet

```moonbit
let deck = @nec2.fixture_yagi_3el()
match @nec2.simulate_nec(deck) {
  Ok(sim) =>
    match @nec2.audit_simulation(sim) {
      Ok(cert) => {
        let _polar = @nec2.render_polar_pattern_svg(sim)
        let _smith = @nec2.render_smith_chart_svg(sim)
        let _vswr = @nec2.render_vswr_sweep_svg(sim)
        let _html = @nec2.render_report_html(deck, sim, cert)
      }
      Err(_) => ()
    }
  Err(_) => ()
}
```

---

## Node.js CLI Reference (`tools/nec2.cjs`)

First build the JS release bundle (`moon build --target js --release --deny-warn`). All JSON outputs carry `"schema": "moonbit.nec2.v1"`. Exit codes are deterministic: `0` pass / valid / certified, `2` usage / I/O / invalid UTF-8 / exclusive overwrite collision / malformed `.nec`, `3` audit certification failed or diff tolerance exceeded.

| Subcommand | Description | Example Command |
|---|---|---|
| `inspect` | Parse `.nec` deck, expand 3D mesh, output segment count, bounding box, frequencies & SHA-256 | `node tools/nec2.cjs inspect examples/yagi_3el.nec` |
| `solve` | Solve 3D thin-wire MoM at `--freq <MHz>` (default: sweep center) & `--z0 <ohm>` | `node tools/nec2.cjs solve --freq 299.792458 examples/dipole_halfwave.nec` |
| `sweep` | Run full `FR` multi-frequency sweep with resonant $f_0$, min VSWR, gain & Poynting error | `node tools/nec2.cjs sweep --z0 50 examples/monopole_pec.nec` |
| `pattern` | Export full 3D `(theta, phi)` far-field grid plus 72-sample E-plane & H-plane cuts | `node tools/nec2.cjs pattern --freq 299.792458 examples/yagi_3el.nec` |
| `s1p` | Export 1-port Touchstone 1.0 `.s1p` reflection sweep (`# MHZ S RI R <z0>`) | `node tools/nec2.cjs s1p --z0 50 --out dipole.s1p --exclusive examples/dipole_halfwave.nec` |
| `two-port` | Solve 2-port mutual `[Y]`/`[Z]`/`[S]` matrices, Lorentz reciprocity & passivity | `node tools/nec2.cjs two-port --z0 50 examples/phased_array_2el.nec` |
| `s2p` | Export 2-port Touchstone 1.0 `.s2p` coupling file (`f S11 S21 S12 S22`) | `node tools/nec2.cjs s2p --z0 50 --out array.s2p --exclusive examples/phased_array_2el.nec` |
| `audit` | Run 8-check Poynting conservation & numerical integrity gate (exit `3` on fail) | `node tools/nec2.cjs audit --min-efficiency 0.90 examples/dipole_loaded_copper.nec` |
| `diff` | Compare two `.nec` designs for impedance, VSWR, gain, F/B & resonance shift (exit `3` on fail) | `node tools/nec2.cjs diff --max-z-rel 1e-12 examples/dipole_halfwave.nec examples/dipole_scaled_cm.nec` |
| `render-svg` | Render offline SVG (`--mode polar`, `--mode smith`, or `--mode vswr`) | `node tools/nec2.cjs render-svg --mode smith --out dipole_smith.svg examples/dipole_halfwave.nec` |
| `render-html` | Render self-contained offline HTML5 Antenna Engineering Datasheet | `node tools/nec2.cjs render-html --out yagi_report.html --exclusive examples/yagi_3el.nec` |

All single-input commands accept `--stdin` or `-` for strict UTF-8 streaming and `--out <path> --exclusive` for atomic temp-file + `fsync` + hard-link publishing.

---

## Independent Python + NumPy/SciPy EM Oracle Accuracy

`verification/verify_oracle.py` independently re-implements the NEC-2 parser, 3D thin-wire Galerkin MPIE assembly, Kelvin/Bessel skin impedance (`scipy.special.ive`), dense LU solve (`scipy.linalg.solve`), PEC ground image theory, 2-port `[Y]`/`[Z]`/`[S]` extraction, and 24-point Gauss-Legendre spherical integration (`numpy.polynomial.legendre.leggauss`), then cross-checks all 3 compiled MoonBit Release targets (`js`, `wasm-gc`, `native`):

| Benchmark Fixture (`examples/*.nec`) | $Z_{\text{in}}$ ($\Omega$) @ 299.79 MHz | Directivity / Gain (dBi) | F/B (dB) | Eff (%) | Worst Poynting Err | SciPy Oracle $Z$ Rel Err |
|---|---:|---:|---:|---:|---:|---:|
| `examples/dipole_halfwave.nec` | `72.95 + j4.32` | `2.14 / 2.14` | `0.00` | `100.00` | `1.05e-05` | `3.48e-14` |
| `examples/monopole_pec.nec` (`GE 1`, `GN 1`) | `36.58 + j2.80` | `5.15 / 5.15` | `0.00` | `100.00` | `1.05e-05` | `4.76e-14` |
| `examples/yagi_3el.nec` (45 segs) | `22.59 + j7.03` | `8.44 / 8.44` | `20.48` | `100.00` | `4.75e-05` | `1.86e-14` |
| `examples/dipole_loaded_copper.nec` (`LD 5`+`LD 0`) | `98.15 + j4.48` | `2.14 / 0.85` | `0.00` | `74.34` | `7.24e-06` | `3.22e-14` |
| `examples/dipole_scaled_cm.nec` (`GS 0 0 0.01`) | `72.95 + j4.32` | `2.14 / 2.14` | `0.00` | `100.00` | `1.05e-05` | `7.11e-15` |
| `examples/dipole_scaled_inches.nec` (`GS 0 0 0.0254`) | `72.95 + j4.32` | `2.14 / 2.14` | `0.00` | `100.00` | `1.05e-05` | `1.27e-14` |
| `examples/phased_array_2el.nec` (2-port, 30 segs) | `48.93 + j9.00` | `5.65 / 5.65` | `3.40` | `100.00` | `8.86e-06` | `4.79e-15` |

- **2-Port Mutual Impedance & Scattering Parity (`phased_array_2el.nec`, 299.79 MHz)**:
  - $Z_{11} = Z_{22} = 70.32 + j3.13\ \Omega$, $Z_{12} = Z_{21} = 36.47 - j33.32\ \Omega$, $|S_{21}| = -9.41\text{ dB}$, Lorentz reciprocity $|Z_{12}-Z_{21}|/|Z_{11}| = \mathbf{1.18\times 10^{-15}}$ (`6.23e-16` on JS/Wasm-GC), SciPy parity **`2p_z_rel = 4.97e-15`**, **`2p_s_err = 2.08e-15`**.
  - Mutual-coupling-compensated quadrature feed ($V = [Z][1, -j]^T$) raises end-fire cardioid F/B from `3.40 dB` to **`26.71 dB`**.
- **Global Oracle & Cross-Backend Summary**: `max_z_rel = 4.76e-14`, `max_gain_err = 4.00e-14 dB`, `max_fb_err = 2.42e-13 dB`, `max_eff_err = 7.77e-15`, 3-backend cross-parity max drift **`4.22e-13`**.

---

## Cross-Backend Release Performance (`tools/bench_perf.py`)

Measured end-to-end wall-clock runtime of `cmd/audit_suite` across all **7 multi-frequency antenna fixtures** (**51 full complex 3D thin-wire MoM solves + 2-port `[Z]`/`[S]` sweep + 3D far-field patterns + 8-check Poynting audits + SHA-256 digests**, 1 warmup + 5-run median, Release builds under `moonc v1.0.0-rc3+59b6157b9`):

| Target Backend | Runtime Engine | 5-Run Median (ms) | Best / Min (ms) | Avg per Full MoM Freq Solve |
|---|---|---:|---:|---:|
| `native` | Compiled native executable | **337.85 ms** | 332.06 ms | ~6.6 ms |
| `js` | Node.js `v24.18.0` | **569.82 ms** | 552.72 ms | ~11.2 ms |
| `wasm-gc` | `moonrun` Wasm-GC runtime | **603.51 ms** | 593.27 ms | ~11.8 ms |

---

## Specification Scope: In-Spec Core vs Out-of-Spec Non-Goals

- **In-Spec Core Scope (100% Implemented & Verified)**:
  - Standard NEC-2 thin-wire `.nec` card codec (`CM`, `CE`, `GW`, `GA`, `GH`, `GM`, `GS`, `GE 0/1`, `EX 0`, `LD 0/1/4/5`, `GN -1/1`, `FR 0/1`, `RP 0`, `XQ 0`, `EN`) + UTF-8/UTF-16 LE/BE BOM byte decoding.
  - 3D thin-wire Galerkin MPIE MoM solver, PEC infinite ground plane image theory, multi-wire $K$-way KCL junctions, exact Bessel skin-effect surface impedance, single- & multi-port mutual `[Y]`/`[Z]`/`[S]` extraction, Touchstone 1.0 `.s1p`/`.s2p` export, 8-check Poynting conservation audit, snapshot diff gate, and offline Polar/Smith/VSWR SVG & HTML5 datasheet rendering.
- **Out-of-Spec Non-Goals (Fail-Closed Rejected — Never Silently Ignored)**:
  - Lossy half-space Sommerfeld-Norton ground integrals (`GN 0` / `GN 2`) and finite radial ground screens (`InvalidGround`).
  - Surface patch modeling (`SP`/`SM`), transmission-line / 2-port network cards (`TL`/`NT`), and incident plane-wave scattering (`EX 1..5`) (`UnsupportedCard` / `InvalidExcitation`).
  - Near-field volumetric grids (`NE`/`NH`) and interactive desktop OpenGL GUI editors.

---

## Verification, Packaging & Provenance

- **Live Registry & Remote CI Evidence**:
  - Mooncakes.io package page (`HTTP 200` verified `2026-12-28`): [https://mooncakes.io/docs/zuixing0369/nec2](https://mooncakes.io/docs/zuixing0369/nec2) (`moon add zuixing0369/nec2@0.1.0`)
  - GitHub repository: [https://github.com/zuixing0369/moonbit-nec2](https://github.com/zuixing0369/moonbit-nec2)
  - Green GitHub Actions CI (`moonc v1.0.0-rc3`, all 3 backends + 9-mutant package gate + 33 CLI contracts + SciPy oracle): [Run `52321484718`](https://github.com/zuixing0369/moonbit-nec2/actions/runs/52321484718)
- **CI & Verification Scripts**:
  - `python tools/check-moonc-version.py` — enforces `moonc >= 1.0.0-rc1`
  - `python tools/ci-package.py` — validates real `moon package --list` archive (`zuixing0369-nec2-0.1.0.zip`), OSI Apache-2.0 `LICENSE` SHA-256, `PROPOSAL.md`, `tools/bench_perf.py`, all 7 `.nec` fixtures, and rejects **9/9** adversarial mutants
  - `python tools/ci-consumers.py` — **33/33** real subprocess contract tests against `tools/nec2.cjs`
  - `python tools/ci-public-consumer.py` — standalone external consumer verified identical on `js`, `wasm-gc`, and `native`
  - `python verification/verify_oracle.py` — independent Python 3 + NumPy/SciPy EM oracle & 3-backend parity
- **Documentation & Legal Provenance**:
  - [README.mbt.md](README.mbt.md) — 6 executable MoonBit `mbt check` doc-tests
  - [VALIDATION.md](VALIDATION.md) — complete numerical verification & benchmark report
  - [PROPOSAL.md](PROPOSAL.md) — full 8-section MoonBit Hackathon 2026 proposal & dated ecosystem overlap receipt
  - [SOURCES.md](SOURCES.md) — 3-tier provenance audit
  - [LICENSE](LICENSE) & [NOTICE](NOTICE) — verbatim OSI Apache-2.0 (`11,358 B` LF, SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`) & clean-room attribution notice
