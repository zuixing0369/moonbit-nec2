///|
test "audit_nec certifies all 9 built-in antenna fixtures with 8/8 passing checks" {
  let decks = [
    @nec2.fixture_halfwave_dipole(),
    @nec2.fixture_quarterwave_monopole(),
    @nec2.fixture_yagi_3el(),
    @nec2.fixture_loaded_copper_dipole(),
    @nec2.fixture_dipole_scaled_cm(),
    @nec2.fixture_dipole_scaled_inches(),
    @nec2.fixture_phased_array_2el(),
    @nec2.fixture_ground_plane_4radial(),
    @nec2.fixture_phased_array_3el(),
  ]
  for deck in decks {
    let cert = @nec2.audit_nec(deck).unwrap()
    assert_true(cert.certified)
    assert_eq(cert.checks.length(), 8)
    assert_eq(cert.failed_checks.length(), 0)
    assert_eq(cert.canonical_sha256_hex.length(), 64)
    assert_true(cert.poynting_rel_error < 1.0e-3)
    assert_true(cert.linear_residual_rel < 1.0e-11)
  }
}

///|
test "audit_nec fails closed on coarse spatial discretization (delta_l / lambda > 0.15)" {
  // Only 3 segments on a 0.6 m wire at 300 MHz -> dl = 0.20 lambda > 0.15
  let coarse = @nec2.parse_nec(
    "CM Coarse dipole\nCE\nGW 1 3 0 0 -0.3 0 0 0.3 0.001\nGE 0\n" +
    "GN -1\nEX 0 1 2 0 1 0\nFR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  let cert = @nec2.audit_nec(coarse, max_seg_lambda=0.15).unwrap()
  assert_eq(cert.certified, false)
  assert_true(cert.failed_checks.contains("thin_wire_segment_lambda"))
}

///|
test "audit_nec fails closed when radiation efficiency falls below min_efficiency gate" {
  // Loaded copper dipole has ~74.4% efficiency -> fails min_efficiency = 0.90
  let cert = @nec2.audit_nec(
    @nec2.fixture_loaded_copper_dipole(),
    min_efficiency=0.90,
  ).unwrap()
  assert_eq(cert.certified, false)
  assert_true(cert.failed_checks.contains("efficiency_physical_bounds"))
}

///|
test "audit_nec fails closed on overly tight thin-wire radius ratio gate" {
  // Yagi uses radius 3mm, dl ~ 30mm (a/dl ~ 0.10) -> fails max_radius_over_seg = 0.05
  let cert = @nec2.audit_nec(@nec2.fixture_yagi_3el(), max_radius_over_seg=0.05).unwrap()
  assert_eq(cert.certified, false)
  assert_true(cert.failed_checks.contains("thin_wire_radius_ratio"))
}

///|
test "diff_nec confirms < 1e-12 drift between meters and GS-scaled cm/inch dipoles" {
  let d_cm = @nec2.diff_nec(
    @nec2.fixture_halfwave_dipole(),
    @nec2.fixture_dipole_scaled_cm(),
    max_z_rel_tol=1.0e-12,
    max_vswr_tol=1.0e-12,
    max_gain_tol_db=1.0e-12,
  ).unwrap()
  assert_true(d_cm.within_tolerance)
  assert_true(d_cm.z_in_max_rel_diff < 1.0e-12)

  let d_in = @nec2.diff_nec(
    @nec2.fixture_halfwave_dipole(),
    @nec2.fixture_dipole_scaled_inches(),
    max_z_rel_tol=1.0e-12,
    max_vswr_tol=1.0e-12,
    max_gain_tol_db=1.0e-12,
  ).unwrap()
  assert_true(d_in.within_tolerance)
  assert_true(d_in.z_in_max_rel_diff < 1.0e-12)
}

///|
test "diff_nec detects resonant frequency shift and impedance change when detuning dipole" {
  let shorter = @nec2.parse_nec(
    "CM Shorter dipole\nCE\nGW 1 21 0 0 -0.22 0 0 0.22 0.001\nGE 0\n" +
    "GN -1\nEX 0 1 11 0 1 0\nFR 0 9 0 0 259.792458 10\nEN\n",
  ).unwrap()
  let d = @nec2.diff_nec(
    @nec2.fixture_halfwave_dipole(),
    shorter,
    max_z_rel_tol=0.01,
  ).unwrap()
  assert_eq(d.within_tolerance, false)
  assert_true(d.resonant_freq_shift_mhz > 10.0)
  assert_true(d.z_in_max_abs_diff_ohm > 10.0)
}

///|
test "render_polar_pattern_svg generates valid E/H-plane polar SVG" {
  let sim = @nec2.simulate_nec(@nec2.fixture_yagi_3el()).unwrap()
  let svg = @nec2.render_polar_pattern_svg(sim)
  assert_true(svg.has_prefix("<svg "))
  assert_true(svg.contains("E-Plane Principal Cut"))
  assert_true(svg.contains("H-Plane Orthogonal Cut"))
  assert_true(svg.contains("</svg>"))
}

///|
test "render_smith_chart_svg generates normalized Smith Chart SVG with trajectory" {
  let sim = @nec2.simulate_nec(@nec2.fixture_halfwave_dipole()).unwrap()
  let svg = @nec2.render_smith_chart_svg(sim)
  assert_true(svg.has_prefix("<svg "))
  assert_true(svg.contains("smith-clip"))
  assert_true(svg.contains("<polyline"))
  assert_true(svg.contains("VSWR 2:1"))
  assert_true(svg.contains("</svg>"))
}

///|
test "render_vswr_sweep_svg and render_report_html escape XML safely and embed all charts" {
  let deck = @nec2.fixture_halfwave_dipole()
  let sim = @nec2.simulate_nec(deck).unwrap()
  let cert = @nec2.audit_nec(deck).unwrap()

  let vswr_svg = @nec2.render_vswr_sweep_svg(sim, title="Dipole <A&B>")
  assert_true(vswr_svg.has_prefix("<svg "))
  assert_true(vswr_svg.contains("Dipole &lt;A&amp;B&gt;"))

  let html = @nec2.render_report_html(deck, sim, cert, title="Report <Tag&1>")
  assert_true(html.has_prefix("<!DOCTYPE html>"))
  assert_true(html.contains("Report &lt;Tag&amp;1&gt;"))
  assert_true(html.contains("AUDIT CERTIFIED"))
  assert_true(html.contains(cert.canonical_sha256_hex))
  assert_true(html.contains("# MHZ S RI R 50"))
}

///|
test "sample_principal_plane_cut returns requested angular samples" {
  let cut_e = @nec2.sample_principal_plane_cut(
    @nec2.fixture_halfwave_dipole(),
    299.792458,
    true,
    num_samples=36,
  ).unwrap()
  assert_eq(cut_e.length(), 36)
  // Peak at 0 deg, deep null at 90 deg for dipole E-plane
  assert_true(cut_e[0].1 > 2.0)
  assert_true(cut_e[9].1 < -40.0)
}
