# Provenance & Licensing Audit (`SOURCES.md`)

Every file, normative electromagnetic formula, and test fixture in `moonbit-nec2` (`zuixing0369/nec2@0.2.0`) is classified under a strict 3-tier legal provenance model. No GPL/LGPL source code (such as `nec2c` or `4nec2`), no Fortran NEC-2 source lines, and no third-party proprietary `.nec` decks are copied or bundled.

## 3-Tier Provenance Table

| Asset / Component | Tier | Provenance & Basis | License / Status |
|---|---|---|---|
| Core MoonBit library (`*.mbt`, `js/*.mbt`, `cmd/*/*.mbt`, `examples/public_consumer/*.mbt`) | **Tier 1: Original Clean-Room Work** | Written from scratch in MoonBit 1.0 using only `moonbitlang/core`; zero C FFI and zero third-party runtime dependencies | Apache-2.0 (`LICENSE` verbatim OSI SHA-256 `cfc7749b...`) |
| `examples/dipole_halfwave.nec` | **Tier 1: Original Analytical Benchmark Fixture** | Clean-room center-fed resonant $\lambda/2$ dipole ($L = 0.478\text{ m}$, $a = 1\text{ mm}$, $N = 21$, $f = 260\text{–}340\text{ MHz}$, center $299.792458\text{ MHz}$ where $\lambda = 1.0\text{ m}$) authored from elementary textbook dipole geometry | Apache-2.0 |
| `examples/monopole_pec.nec` | **Tier 1: Original Analytical Benchmark Fixture** | Clean-room $\lambda/4$ vertical monopole ($L = 0.239\text{ m}$, $a = 1\text{ mm}$, $N = 11$) mounted on infinite PEC ground (`GE 1`, `GN 1`), verifying exact image-theory impedance halving ($Z_{\text{mono}} \approx Z_{\text{dipole}}/2$) and $+3.01\text{ dB}$ hemispherical directivity | Apache-2.0 |
| `examples/yagi_3el.nec` | **Tier 1: Original Synthetic Engineering Fixture** | Clean-room 3-element Yagi-Uda parasitic beam (reflector $0.495\lambda$, driven $0.473\lambda$, director $0.440\lambda$, $3 \times 15 = 45$ segments) authored from standard parametric Yagi-Uda proportions | Apache-2.0 |
| `examples/dipole_loaded_copper.nec` | **Tier 1: Original Lossy-Wire Fixture** | Clean-room resonant copper dipole (`LD 5` $\sigma = 5.8\times 10^7\text{ S/m}$) plus lumped $25\ \Omega$ series resistor (`LD 0`) verifying Poynting energy conservation $P_{\text{in}} = P_{\text{rad}} + P_{\text{loss}}$ and radiation efficiency $\eta$ | Apache-2.0 |
| `examples/dipole_scaled_cm.nec` & `examples/dipole_scaled_inches.nec` | **Tier 1: Original Unit-Invariance Twin Fixtures** | Exact physical twin of `examples/dipole_halfwave.nec` authored in centimeters (`GS 0 0 0.01`) and exact international inches (`GS 0 0 0.0254`), verifying `< 1e-12` physical unit invariance across all solved EM observables | Apache-2.0 |
| `examples/phased_array_2el.nec` | **Tier 1: Original 2-Port Coupled Phased-Array Fixture** | Clean-room 2-element $\lambda/2$ dipole array ($d = 0.25\lambda$, $0^\circ / -90^\circ$ quadrature end-fire excitation, $30$ segments) verifying 2-port mutual impedance $Z_{12}$, Lorentz reciprocity $|Z_{12}-Z_{21}| < 10^{-12}$, passivity, and Touchstone 1.0 `.s2p` export | Apache-2.0 |
| `examples/ground_plane_4radial.nec` | **Tier 1: Original `GR` Cylindrical-Symmetry Fixture** | Clean-room VHF $\lambda/4$ radiator with 4 drooping $45^\circ$ radials generated via `GR 1 4` ($37$ segments, 5-way KCL wire junction at feed origin, natural $\sim 50\ \Omega$ coax match) | Apache-2.0 |
| `examples/phased_array_3el.nec` | **Tier 1: Original 3-Port Coupled Array Fixture** | Clean-room 3-element $\lambda/2$ linear dipole array generated via `GM` replication ($d = 0.25\lambda$, $39$ segments, 3 `EX 0` ports) verifying 3×3 mutual `[Y]`/`[Z]`/`[S]`, beamforming voltage synthesis, and Touchstone 1.0 `.s3p` export | Apache-2.0 |
| `sha256.mbt` constants & NIST test vectors | **Tier 2: Public Domain Specification** | NIST FIPS PUB 180-4 SHA-256 initial hash values, round constants, and test vectors (U.S. federal government work, 17 U.S.C. § 105) | Public Domain |
| NEC-2 card syntax (`CM/CE/GW/GC/GA/GH/GM/GR/GX/GS/GE/EX/LD/GN/FR/RP/EN`), EFIE/MPIE physics, Kelvin skin impedance, & Touchstone `.s1p`/`.s2p`/`.sNp` format | **Tier 3: Factual Interoperability Re-Encoding** | Uncopyrightable ASCII card record syntax (LLNL UCID-18834), Maxwell/Pocklington/MPIE electromagnetic integral equations, PEC image relations, Bessel skin-depth formulas, and Touchstone 1.0 `.s1p`/`.s2p`/`.sNp` syntax re-implemented independently | Clean-Room Specification Implementation |
| `verification/verify_oracle.py` | **Offline Verification Only (Not Bundled)** | Independent Python 3 + NumPy/SciPy numerical verification script executed offline in local and CI checks; never compiled into or distributed with the MoonBit package | Apache-2.0 script invoking external Python/NumPy/SciPy |

## License Integrity Pinning

- `LICENSE` is installed verbatim from the official OSI Apache-2.0 text (`11358` bytes, LF line endings).
- Exact SHA-256 digest: `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`.
- `.gitattributes` pins `LICENSE text eol=lf` so cross-platform git checkouts never alter line endings or SHA-256.
- Both `tools/verify-package.py` and `verification/verify_oracle.py` assert byte-exact `LICENSE` SHA-256 matching on every CI run.
