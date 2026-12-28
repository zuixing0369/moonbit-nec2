# `moonbit-nec2` (`moonport/nec2@0.1.0`)

Clean-room pure MoonBit 1.0 **NEC-2 Wire Antenna Method-of-Moments (MoM) Electromagnetic Solver & `.nec` Card Deck Codec** with zero C FFI and zero third-party runtime dependencies (only `moonbitlang/core`).

> **Pre-Submission Namespace Note**: `moonport/nec2@0.1.0` is a local pre-submission placeholder namespace. Before final publication to `mooncakes.io`, bind your own GitHub/`mooncakes.io` account namespace in `moon.mod` and run `moon publish`.

---

## Core Capabilities

1. **Fail-Closed Standard NEC-2 `.nec` Card Deck Codec (`parser.mbt`, `writer.mbt`, `geometry.mbt`)**:
   - Line-numbered parser & canonical round-trip serializer handling UTF-8 BOM, CRLF/LF, case-insensitive mnemonics, whitespace/comma fields, inline comments, and Fortran `D` exponents.
   - Supported geometry cards: `GW` (straight wire), `GA` (circular arc in X-Z plane), `GH` (helix/spiral along Z), `GM` (right-handed X-Y-Z rotation, translation & tag-incremented replication), **`GS` (global scale factor — verified to `< 1e-12` physical unit invariance across meters, cm, and inches)**, and `GE` (`0` free space / `1` PEC ground image).
   - Supported control & loading cards: `CM`/`CE`, `EX 0` (applied E-field voltage source), `LD 0` (series RLC), `LD 1` (parallel RLC), `LD 4` (complex impedance), `LD 5` (finite wire conductivity $\sigma$ in S/m with exact modified-Bessel skin-effect surface impedance), `GN -1` / `GN 1` (free space / infinite PEC ground via exact image theory), `FR 0` / `FR 1` (linear & multiplicative frequency sweeps), `RP 0` (far-field radiation pattern grid), `XQ 0`, and `EN`.
   - Fail-closed diagnostics with 1-based line numbers for unsupported cards (`SP`, `SM`, `GN 2`, `EX 1..5`, `LD 2/3`), missing `GE`/`EN`, conflicting `GE 1` vs `GN -1`, zero-length wires, thin-wire radius violations ($a \le 0$ or $a \ge \Delta l$), wires below PEC ground ($z < 0$), and out-of-range excitations.
2. **3D Thin-Wire Galerkin Mixed-Potential EFIE (MPIE) Solver (`complex.mbt`, `mom.mbt`, `pattern.mbt`)**:
   - Pure MoonBit complex arithmetic (overflow-safe Smith division), exact Kelvin/Bessel skin-effect wire surface impedance $Z'_w(\sigma, a, f)$, and partial-pivoting complex dense LU linear solver ($[Z][I] = [V]$).
   - Dual-segment piecewise-linear Galerkin basis supporting free ends ($I=0$), series bends, general $K$-way multi-wire junctions (exact Kirchhoff's Current Law), and exact PEC ground mirror continuation ($z \to -z$, $(-I_x, -I_y, +I_z)$, $-q$).
   - Exact analytical $1/R$ singularity extraction + Gauss-Legendre quadrature for $[Z]$, closed-form linear-piece far-field radiation integral, and 24-pt Gauss-Legendre ($\cos\theta$) $\times$ 36-pt uniform ($\phi$) spherical radiated power integration $P_{\text{rad}}$.
   - Outputs per frequency: complex segment currents $I_n$, feedpoint impedance $Z_{\text{in}}$, $\Gamma$, return loss $|S_{11}|$ (dB), VSWR, $P_{\text{in}}$, $P_{\text{loss}}$, radiation efficiency $\eta$, 3D $(E_\theta, E_\phi)$ grid, directivity $D_{\max}$ (dBi), IEEE gain $G_{\max}$ (dBi), Front-to-Back ratio (dB), E/H-plane HPBW ($^\circ$), and standard **Touchstone 1.0 `.s1p`** export (`export_touchstone_s1p`).
3. **Poynting Power Conservation Audit Certificate, Diff Gate & Offline SVG/HTML (`audit.mbt`, `viz.mbt`)**:
   - `audit_nec` / `audit_simulation` independently verify 8 engineering checks (linear residual $\le 10^{-11}$, Galerkin reciprocity symmetry $\le 10^{-12}$, passive $R_{\text{in}} > 0$, Poynting balance $|P_{\text{in}} - (P_{\text{rad}} + P_{\text{loss}})| / P_{\text{in}}$, efficiency bounds, non-negative $P_{\text{loss}}$, $\Delta l / \lambda$, and $a / \Delta l$) bound to a pure-MoonBit FIPS 180-4 SHA-256 canonical deck digest.
   - `diff_nec` compares two `.nec` designs (impedance drift, VSWR delta, gain delta, F/B delta, resonant frequency shift).
   - Pure MoonBit offline SVG charts (`render_polar_pattern_svg`, `render_smith_chart_svg`, `render_vswr_sweep_svg`) and self-contained offline HTML5 Antenna Engineering Datasheet (`render_report_html`).

---

## Verified Benchmark & Oracle Summary (`moonc v1.0.0-rc3+59b6157b9`)

| Benchmark Fixture (`examples/*.nec`) | $Z_{\text{in}}$ ($\Omega$) @ 299.79 MHz | Directivity / Gain (dBi) | F/B (dB) | Eff (%) | Poynting Rel Err | SciPy Oracle $Z$ Rel Err |
|---|---:|---:|---:|---:|---:|---:|
| `examples/dipole_halfwave.nec` | `72.95 + j4.32` | `2.14 / 2.14` | `0.00` | `100.00` | `1.05e-05` | `3.48e-14` |
| `examples/monopole_pec.nec` (`GE 1`, `GN 1`) | `36.58 + j2.80` | `5.15 / 5.15` | `0.00` | `100.00` | `1.05e-05` | `4.76e-14` |
| `examples/yagi_3el.nec` (45 segs) | `22.59 + j7.03` | `8.44 / 8.44` | `20.48` | `100.00` | `4.75e-05` | `1.86e-14` |
| `examples/dipole_loaded_copper.nec` (`LD 5`+`LD 0`) | `98.15 + j4.48` | `2.14 / 0.85` | `0.00` | `74.34` | `7.24e-06` | `3.22e-14` |
| `examples/dipole_scaled_cm.nec` (`GS 0 0 0.01`) | `72.95 + j4.32` | `2.14 / 2.14` | `0.00` | `100.00` | `1.05e-05` | `7.11e-15` |
| `examples/dipole_scaled_inches.nec` (`GS 0 0 0.0254`) | `72.95 + j4.32` | `2.14 / 2.14` | `0.00` | `100.00` | `1.05e-05` | `1.27e-14` |

Release 5-run median execution time for `cmd/audit_suite` (all 6 multi-frequency fixtures = 46 full 3D MoM solves + 3D patterns + Poynting audits + SHA-256 via `python tools/bench_perf.py`):
- **Native**: **`329.58 ms`** (min `306.04 ms`)
- **JS (Node 24)**: **`552.74 ms`** (min `548.74 ms`)
- **Wasm-GC (`moonrun`)**: **`587.60 ms`** (min `578.93 ms`)

---

## Quick Start

### Run Tests & Runnable Examples

```bash
moon fmt --check
moon check --target all --deny-warn
moon test --target js --deny-warn
moon test --target wasm-gc --deny-warn
moon test --target native --deny-warn

moon run cmd/main --target wasm-gc
moon run cmd/audit_suite --target js
moon run cmd/render_charts --target wasm-gc > yagi_polar.svg
moon run cmd/render_report --target js > yagi_datasheet.html
```

Executable API usage examples are maintained in [README.mbt.md](README.mbt.md) and automatically executed by `moon test`.

### Node.js CLI (`tools/nec2.cjs`)

Build the JS release bundle first (`moon build --target js --release --deny-warn`), then run any of the 9 subcommands (`schema: "moonbit.nec2.v1"`, exit codes `0` pass / `2` input or I/O error / `3` audit or diff gate failure):

```bash
node tools/nec2.cjs inspect examples/yagi_3el.nec
node tools/nec2.cjs solve --freq 299.792458 examples/dipole_halfwave.nec
node tools/nec2.cjs sweep --z0 50 examples/monopole_pec.nec
node tools/nec2.cjs s1p --out dipole.s1p --exclusive examples/dipole_halfwave.nec
node tools/nec2.cjs audit examples/dipole_loaded_copper.nec
node tools/nec2.cjs diff --max-z-rel 1e-12 examples/dipole_halfwave.nec examples/dipole_scaled_cm.nec
node tools/nec2.cjs render-svg --mode smith --out dipole_smith.svg examples/dipole_halfwave.nec
node tools/nec2.cjs render-html --out yagi_report.html examples/yagi_3el.nec
```

---

## Documentation & Verification

- [README.mbt.md](README.mbt.md) — 5 executable MoonBit `mbt check` public API doc-tests
- [VALIDATION.md](VALIDATION.md) — full numerical verification matrix, Python+NumPy/SciPy oracle results, 3-backend parity & Release benchmarks
- [PROPOSAL.md](PROPOSAL.md) — complete MoonBit Hackathon 2026 project proposal & conformance specification
- [SOURCES.md](SOURCES.md) — 3-tier provenance & licensing audit
- [LICENSE](LICENSE) & [NOTICE](NOTICE) — verbatim OSI Apache-2.0 (`sha256: cfc7749b...`) & clean-room attribution notice
