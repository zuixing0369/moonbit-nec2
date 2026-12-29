# MoonBit NEC-2 Executable Public API Guide (`README.mbt.md`)

All code examples below are executable MoonBit documentation tests (`mbt check`) compiled and verified automatically by `moon test` across JavaScript (`js`), WebAssembly GC (`wasm-gc`), and Native (`native`).

## 1. Parse, Serialize, and Solve a Resonant Half-Wave Dipole

```mbt check
///|
test "readme half-wave dipole parse, MoM solve, directivity, and Poynting balance" {
  let text = @nec2.serialize_nec(@nec2.fixture_halfwave_dipole())
  let deck = @nec2.parse_nec(text).unwrap()
  let sol = @nec2.solve_nec_at_freq(deck, 299.792458).unwrap()

  assert_true(
    sol.primary_feed.r_in_ohm > 70.0 && sol.primary_feed.r_in_ohm < 76.0,
  )
  assert_true((sol.pattern.max_directivity_dbi - 2.15).abs() < 0.05)
  assert_true((sol.pattern.hpbw_e_deg - 78.0).abs() < 2.0)
  assert_true(sol.poynting_rel_error < 1.0e-4)
  assert_true(sol.linear_residual_rel < 1.0e-12)
}
```

## 2. Quarter-Wave Vertical Monopole over PEC Ground (`GE 1` / `GN 1`)

```mbt check
///|
test "readme monopole over PEC ground exact image theory (Z/2 and +3.01 dB)" {
  let dip = @nec2.solve_nec_at_freq(@nec2.fixture_halfwave_dipole(), 299.792458).unwrap()
  let mono = @nec2.solve_nec_at_freq(
    @nec2.fixture_quarterwave_monopole(),
    299.792458,
  ).unwrap()

  assert_true(
    mono.primary_feed.r_in_ohm > 35.0 && mono.primary_feed.r_in_ohm < 38.0,
  )
  assert_true(
    (mono.pattern.max_directivity_dbi - dip.pattern.max_directivity_dbi - 3.0103).abs() <
    0.05,
  )
  assert_true(mono.poynting_rel_error < 1.0e-4)
}
```

## 3. 3-Element Yagi-Uda Directional Beam & Touchstone `.s1p` Export

```mbt check
///|
test "readme 3-element Yagi-Uda gain, F/B ratio, and Touchstone s1p export" {
  let sim = @nec2.simulate_nec(@nec2.fixture_yagi_3el()).unwrap()
  let center = sim.solutions[sim.solutions.length() / 2]

  assert_true(center.pattern.max_directivity_dbi > 8.2)
  assert_true(center.pattern.front_to_back_db > 19.0)
  let s1p = @nec2.export_touchstone_s1p(sim, z0_ohm=50.0)
  assert_true(s1p.contains("# MHZ S RI R 50"))
  assert_true(s1p.contains(sim.canonical_sha256_hex))
}
```

## 4. Physical Unit Invariance via `GS` Scaling (`< 1e-12`) & Snapshot `diff_nec`

```mbt check
///|
test "readme GS unit scaling invariance (meters vs centimeters and inches)" {
  let diff_cm = @nec2.diff_nec(
    @nec2.fixture_halfwave_dipole(),
    @nec2.fixture_dipole_scaled_cm(),
    max_z_rel_tol=1.0e-12,
    max_vswr_tol=1.0e-12,
    max_gain_tol_db=1.0e-12,
  ).unwrap()
  assert_true(diff_cm.within_tolerance)
  assert_true(diff_cm.z_in_max_rel_diff < 1.0e-12)
}
```

## 5. Poynting Conservation Audit Certificate, Polar/Smith SVG & Offline HTML Datasheet

```mbt check
///|
test "readme audit certificate, Polar/Smith/VSWR SVGs, and offline HTML datasheet" {
  let deck = @nec2.fixture_loaded_copper_dipole()
  let sim = @nec2.simulate_nec(deck).unwrap()
  let cert = @nec2.audit_nec(deck).unwrap()

  assert_true(cert.certified)
  assert_eq(cert.canonical_sha256_hex.length(), 64)
  assert_true(
    cert.radiation_efficiency > 0.72 && cert.radiation_efficiency < 0.76,
  )

  let polar = @nec2.render_polar_pattern_svg(sim)
  let smith = @nec2.render_smith_chart_svg(sim)
  let vswr = @nec2.render_vswr_sweep_svg(sim)
  let html = @nec2.render_report_html(deck, sim, cert)
  assert_true(polar.has_prefix("<svg "))
  assert_true(smith.has_prefix("<svg "))
  assert_true(vswr.has_prefix("<svg "))
  assert_true(html.has_prefix("<!DOCTYPE html>"))
  assert_true(html.contains("AUDIT CERTIFIED"))
}
```

## 6. Coupled 2-Element Phased Array: Mutual Impedance $Z_{12}$, Lorentz Reciprocity & Touchstone `.s2p` Export

```mbt check
///|
test "readme two-port mutual impedance, Lorentz reciprocity, and Touchstone s2p export" {
  let arr = @nec2.fixture_phased_array_2el()
  let net = @nec2.solve_two_port_network(arr, z0_ohm=50.0).unwrap()
  assert_true(net.is_passive)
  assert_true(net.max_z_reciprocity_err < 1.0e-12)
  assert_true(net.max_s_reciprocity_err < 1.0e-12)

  let mid = net.points[net.points.length() / 2]
  assert_true(mid.z12.re > 35.0 && mid.z12.im < -20.0)
  let s2p = @nec2.export_touchstone_s2p(net)
  assert_true(s2p.contains("# MHZ S RI R 50"))
  assert_true(s2p.contains(net.canonical_sha256_hex))
}
```

## 7. `GR` 4-Radial Ground-Plane & General 3-Port `[Z]`/`[S]` Array Beamforming (`.s3p`)

```mbt check
///|
test "readme 4-radial ground-plane (GR) and 3-port N-port beamforming (.s3p)" {
  let gp = @nec2.solve_nec_at_freq(
    @nec2.fixture_ground_plane_4radial(),
    299.792458,
  ).unwrap()
  assert_true(gp.primary_feed.vswr < 1.5)
  assert_true(gp.poynting_rel_error < 1.0e-4)

  let net3 = @nec2.solve_multi_port_network(
    @nec2.fixture_phased_array_3el(),
    z0_ohm=50.0,
  ).unwrap()
  assert_eq(net3.ports.length(), 3)
  assert_true(net3.is_passive)
  assert_true(net3.max_z_reciprocity_err < 1.0e-12)
  let s3p = @nec2.export_touchstone_snp(net3)
  assert_true(s3p.contains("! Touchstone 1.0 S3P"))
  assert_true(s3p.contains("# MHZ S RI R 50"))
}
```

## 8. Crossed-`TL` 3-Element LPDA, 3D Near-Field (`NE`), & Plane-Wave RCS (`EX 1`)

```mbt check
///|
test "readme crossed-TL LPDA, 3D near-field (NE), and plane-wave RCS Optical Theorem (EX 1)" {
  let lpda = @nec2.fixture_lpda_3el_tl()
  let sol = @nec2.solve_nec_at_freq(lpda, 299.792458).unwrap()
  assert_true(sol.pattern.max_directivity_dbi > 5.5)
  assert_true(sol.pattern.front_to_back_db > 14.0)
  assert_true(sol.poynting_rel_error < 1.0e-4)

  let nf = @nec2.compute_near_field(lpda, 299.792458).unwrap()
  assert_eq(nf.samples.length(), 3)
  assert_true(nf.max_e_v_per_m > 1.0 && nf.max_h_a_per_m > 0.001)

  let rcs = @nec2.solve_plane_wave_rcs(@nec2.fixture_halfwave_dipole(), 298.34).unwrap()
  assert_true(
    rcs.monostatic_rcs_over_lambda2 > 0.82 &&
    rcs.monostatic_rcs_over_lambda2 < 0.89,
  )
  assert_true(rcs.optical_theorem_rel_err < 1.0e-4)
}
```
