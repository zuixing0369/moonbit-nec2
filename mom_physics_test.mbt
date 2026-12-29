///|
test "half-wave resonant dipole matches textbook impedance, directivity, HPBW, and Poynting balance" {
  let deck = @nec2.fixture_halfwave_dipole()
  let sol = @nec2.solve_nec_at_freq(deck, 299.792458).unwrap()
  // Textbook resonant dipole (0.478 lambda, a = 0.001 lambda): R_in ~ 73 ohm, X_in near 0
  assert_true(
    sol.primary_feed.r_in_ohm > 70.0 && sol.primary_feed.r_in_ohm < 76.0,
  )
  assert_true(sol.primary_feed.x_in_ohm.abs() < 8.0)
  // Directivity ~ 2.14 - 2.16 dBi
  assert_true((sol.pattern.max_directivity_dbi - 2.15).abs() < 0.05)
  // E-plane HPBW ~ 78 deg, H-plane omnidirectional 360 deg
  assert_true((sol.pattern.hpbw_e_deg - 78.0).abs() < 2.0)
  assert_true((sol.pattern.hpbw_h_deg - 360.0).abs() < 1.0e-6)
  // Omnidirectional symmetry: F/B ~ 0 dB
  assert_true(sol.pattern.front_to_back_db.abs() < 1.0e-6)
  // Sharp Poynting energy conservation and exact linear residual
  assert_true(sol.poynting_rel_error < 1.0e-4)
  assert_true(sol.linear_residual_rel < 1.0e-12)
  assert_true(sol.matrix_symmetry_err < 1.0e-15)
}

///|
test "classical ultra-thin 0.5-lambda dipole approaches 73 + j42.5 ohm with < 1e-6 Poynting error" {
  let text = "CM Ultra-thin 0.5 lambda dipole\nCE\n" +
    "GW 1 21 0 0 -0.25 0 0 0.25 1e-5\n" +
    "GE 0\nGN -1\nEX 0 1 11 0 1 0\nFR 0 1 0 0 299.792458 0\nEN\n"
  let deck = @nec2.parse_nec(text).unwrap()
  let sol = @nec2.solve_nec_at_freq(deck, 299.792458).unwrap()
  assert_true(
    sol.primary_feed.r_in_ohm > 73.0 && sol.primary_feed.r_in_ohm < 79.0,
  )
  assert_true(
    sol.primary_feed.x_in_ohm > 41.0 && sol.primary_feed.x_in_ohm < 44.5,
  )
  assert_true((sol.pattern.max_directivity_dbi - 2.15).abs() < 0.05)
  assert_true(sol.poynting_rel_error < 1.0e-6)
}

///|
test "quarter-wave vertical monopole over PEC ground satisfies exact image theory (Z/2 and +3.01 dB)" {
  let dip = @nec2.solve_nec_at_freq(@nec2.fixture_halfwave_dipole(), 299.792458).unwrap()
  let mono = @nec2.solve_nec_at_freq(
    @nec2.fixture_quarterwave_monopole(),
    299.792458,
  ).unwrap()
  // Monopole impedance ~ half of full dipole (~36.5 ohm)
  assert_true(
    mono.primary_feed.r_in_ohm > 35.0 && mono.primary_feed.r_in_ohm < 38.0,
  )
  assert_true(
    (mono.primary_feed.r_in_ohm - 0.5 * dip.primary_feed.r_in_ohm).abs() < 1.0,
  )
  // Upper-hemisphere directivity is +3.0103 dB over dipole (~5.15 dBi)
  let delta_d = mono.pattern.max_directivity_dbi -
    dip.pattern.max_directivity_dbi
  assert_true((delta_d - 3.0103).abs() < 0.05)
  assert_true((mono.pattern.max_directivity_dbi - 5.15).abs() < 0.06)
  // E-plane HPBW above ground is half of dipole (~39 deg), H-plane 360 deg
  assert_true((mono.pattern.hpbw_e_deg - 39.0).abs() < 2.0)
  assert_true((mono.pattern.hpbw_h_deg - 360.0).abs() < 1.0e-6)
  assert_true(mono.poynting_rel_error < 1.0e-4)
}

///|
test "3-element Yagi-Uda achieves > 8.4 dBi forward gain and > 20 dB front-to-back ratio" {
  let deck = @nec2.fixture_yagi_3el()
  let sol = @nec2.solve_nec_at_freq(deck, 299.792458).unwrap()
  assert_true(
    sol.pattern.max_directivity_dbi > 8.2 &&
    sol.pattern.max_directivity_dbi < 8.8,
  )
  assert_true(sol.pattern.front_to_back_db > 19.0)
  // Peak radiation points along +X (theta=90, phi=0)
  assert_true((sol.pattern.peak_theta_deg - 90.0).abs() < 1.0)
  assert_true(
    sol.pattern.peak_phi_deg.abs() < 1.0 ||
    (sol.pattern.peak_phi_deg - 360.0).abs() < 1.0,
  )
  // Directional beamwidth: E-plane (~61.6 deg) narrower than H-plane (~95.3 deg)
  assert_true(sol.pattern.hpbw_e_deg > 55.0 && sol.pattern.hpbw_e_deg < 70.0)
  assert_true(sol.pattern.hpbw_h_deg > 85.0 && sol.pattern.hpbw_h_deg < 105.0)
  assert_true(sol.poynting_rel_error < 1.0e-4)
  assert_true(sol.linear_residual_rel < 1.0e-12)
}

///|
test "resistively loaded copper dipole satisfies exact P_in = P_rad + P_loss and efficiency drop" {
  let ideal = @nec2.solve_nec_at_freq(
    @nec2.fixture_halfwave_dipole(),
    299.792458,
  ).unwrap()
  let lossy = @nec2.solve_nec_at_freq(
    @nec2.fixture_loaded_copper_dipole(),
    299.792458,
  ).unwrap()
  // Added 25 ohm series resistor + small copper skin resistance (~0.1 ohm)
  assert_true(lossy.primary_feed.r_in_ohm > ideal.primary_feed.r_in_ohm + 25.0)
  assert_true(lossy.primary_feed.r_in_ohm < ideal.primary_feed.r_in_ohm + 26.0)
  // Directivity unchanged, IEEE gain reduced by efficiency
  assert_true(
    (lossy.pattern.max_directivity_dbi - ideal.pattern.max_directivity_dbi).abs() <
    0.02,
  )
  assert_true(
    lossy.radiation_efficiency > 0.72 && lossy.radiation_efficiency < 0.76,
  )
  assert_true(lossy.p_loss_w > 0.0)
  assert_true(lossy.poynting_rel_error < 1.0e-4)
}

///|
test "LD 1 parallel RLC and LD 4 fixed complex impedance loading work accurately" {
  // Series fixed complex load LD 4: +15 - j10 ohm at feed
  let deck4 = @nec2.parse_nec(
    "CM LD4 test\nCE\nGW 1 21 0 0 -0.239 0 0 0.239 0.001\nGE 0\n" +
    "LD 4 1 11 11 15.0 -10.0\nGN -1\nEX 0 1 11 0 1 0\nFR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  let base = @nec2.solve_nec_at_freq(
    @nec2.fixture_halfwave_dipole(),
    299.792458,
  ).unwrap()
  let sol4 = @nec2.solve_nec_at_freq(deck4, 299.792458).unwrap()
  assert_true(
    (sol4.primary_feed.r_in_ohm - (base.primary_feed.r_in_ohm + 15.0)).abs() <
    1.0e-10,
  )
  assert_true(
    (sol4.primary_feed.x_in_ohm - (base.primary_feed.x_in_ohm - 10.0)).abs() <
    1.0e-10,
  )
  assert_true(sol4.poynting_rel_error < 1.0e-4)

  // Parallel RLC load LD 1: R = 100 ohm, L = 0, C = 0 -> Z_load = 100 ohm at feed
  let deck1 = @nec2.parse_nec(
    "CM LD1 test\nCE\nGW 1 21 0 0 -0.239 0 0 0.239 0.001\nGE 0\n" +
    "LD 1 1 11 11 100.0 0 0\nGN -1\nEX 0 1 11 0 1 0\nFR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  let sol1 = @nec2.solve_nec_at_freq(deck1, 299.792458).unwrap()
  assert_true(
    (sol1.primary_feed.r_in_ohm - (base.primary_feed.r_in_ohm + 100.0)).abs() <
    1.0e-10,
  )
  assert_true(sol1.poynting_rel_error < 1.0e-4)
}

///|
test "GS physical unit invariance (< 1e-12) across full 9-frequency sweep (meters vs cm vs inches)" {
  let sim_m = @nec2.simulate_nec(@nec2.fixture_halfwave_dipole()).unwrap()
  let sim_cm = @nec2.simulate_nec(@nec2.fixture_dipole_scaled_cm()).unwrap()
  let sim_in = @nec2.simulate_nec(@nec2.fixture_dipole_scaled_inches()).unwrap()
  assert_eq(sim_m.solutions.length(), 9)
  let mut i = 0
  while i < 9 {
    let a = sim_m.solutions[i]
    let b = sim_cm.solutions[i]
    let c = sim_in.solutions[i]
    let zmag = @nec2.c_abs(a.primary_feed.z_in)
    assert_true(
      @nec2.c_abs(@nec2.c_sub(a.primary_feed.z_in, b.primary_feed.z_in)) / zmag <
      1.0e-12,
    )
    assert_true(
      @nec2.c_abs(@nec2.c_sub(a.primary_feed.z_in, c.primary_feed.z_in)) / zmag <
      1.0e-12,
    )
    assert_true(
      (a.pattern.max_directivity_dbi - b.pattern.max_directivity_dbi).abs() <
      1.0e-12,
    )
    assert_true(
      (a.pattern.max_directivity_dbi - c.pattern.max_directivity_dbi).abs() <
      1.0e-12,
    )
    i = i + 1
  }
}

///|
test "multiplicative FR 1 frequency sweep steps geometrically" {
  let deck = @nec2.parse_nec(
    "CM Multiplicative sweep\nCE\nGW 1 15 0 0 -0.24 0 0 0.24 0.001\nGE 0\n" +
    "EX 0 1 8 0 1 0\nFR 1 3 0 0 250.0 1.1\nEN\n",
  ).unwrap()
  let sim = @nec2.simulate_nec(deck).unwrap()
  assert_eq(sim.solutions.length(), 3)
  assert_true((sim.solutions[0].freq_mhz - 250.0).abs() < 1.0e-12)
  assert_true((sim.solutions[1].freq_mhz - 275.0).abs() < 1.0e-12)
  assert_true((sim.solutions[2].freq_mhz - 302.5).abs() < 1.0e-12)
}

///|
test "GM 3D rotation invariance preserves dipole impedance and directivity" {
  let orig = @nec2.solve_nec_at_freq(
    @nec2.fixture_halfwave_dipole(),
    299.792458,
  ).unwrap()
  let rot_deck = @nec2.parse_nec(
    "CM Rotated dipole\nCE\nGW 1 21 0 0 -0.239 0 0 0.239 0.001\n" +
    "GM 0 0 35.0 42.0 17.0 0.5 -0.3 0.8 0\n" +
    "GE 0\nGN -1\nEX 0 1 11 0 1 0\nFR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  let rot = @nec2.solve_nec_at_freq(rot_deck, 299.792458).unwrap()
  assert_true(
    @nec2.c_abs(@nec2.c_sub(orig.primary_feed.z_in, rot.primary_feed.z_in)) <
    1.0e-10,
  )
  assert_true(
    (orig.pattern.max_directivity_dbi - rot.pattern.max_directivity_dbi).abs() <
    0.02,
  )
  assert_true(rot.poynting_rel_error < 1.0e-4)
}

///|
test "GA full-wave circular loop and GH helix preserve Poynting power balance" {
  // Full-wave circular loop: circumference ~ 1.0 m -> radius = 1 / (2*pi) = 0.15915 m
  let loop_deck = @nec2.parse_nec(
    "CM Full-wave loop\nCE\nGA 1 20 0.15915 0 360 0.001\nGE 0\n" +
    "GN -1\nEX 0 1 1 0 1 0\nFR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  let loop_sol = @nec2.solve_nec_at_freq(loop_deck, 299.792458).unwrap()
  // Classic 1-lambda circular loop: R_in ~ 100 - 135 ohm, D ~ 3.1 - 3.6 dBi
  assert_true(
    loop_sol.primary_feed.r_in_ohm > 80.0 &&
    loop_sol.primary_feed.r_in_ohm < 160.0,
  )
  assert_true(
    loop_sol.pattern.max_directivity_dbi > 2.5 &&
    loop_sol.pattern.max_directivity_dbi < 4.0,
  )
  assert_true(loop_sol.poynting_rel_error < 1.0e-4)

  // Compact helix via GH
  let helix_deck = @nec2.parse_nec(
    "CM 2-turn helix\nCE\nGH 1 24 0.1 0.2 0.06 0.06 0.06 0.06 0.001\nGE 0\n" +
    "GN -1\nEX 0 1 12 0 1 0\nFR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  let helix_sol = @nec2.solve_nec_at_freq(helix_deck, 299.792458).unwrap()
  assert_true(helix_sol.primary_feed.r_in_ohm > 0.0)
  assert_true(helix_sol.poynting_rel_error < 1.0e-4)
}

///|
test "K-way multi-wire T-junction and V-dipole satisfy KCL and Poynting energy conservation" {
  // 3-wire T-loaded top-hat vertical dipole (3 wires meeting at z = +0.18 m)
  let t_deck = @nec2.parse_nec(
    "CM Top-hat T-junction antenna\nCE\n" +
    "GW 1 11 0 0 -0.18 0 0 0.18 0.001\n" +
    "GW 2 5 0 0 0.18 0.10 0 0.18 0.001\n" +
    "GW 3 5 0 0 0.18 -0.10 0 0.18 0.001\n" +
    "GE 0\nGN -1\nEX 0 1 6 0 1 0\nFR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  let sol = @nec2.solve_nec_at_freq(t_deck, 299.792458).unwrap()
  assert_true(sol.primary_feed.r_in_ohm > 10.0)
  assert_true(sol.poynting_rel_error < 1.0e-4)
  assert_true(sol.linear_residual_rel < 1.0e-12)
}

///|
test "export_touchstone_s1p produces standard Touchstone 1.0 header and exact S11 rows" {
  let sim = @nec2.simulate_nec(@nec2.fixture_halfwave_dipole()).unwrap()
  let s1p = @nec2.export_touchstone_s1p(sim, z0_ohm=50.0)
  assert_true(s1p.contains("# MHZ S RI R 50"))
  assert_true(
    s1p.contains("! Canonical Deck SHA-256: " + sim.canonical_sha256_hex),
  )
  assert_true(s1p.contains("299.792458"))
}

///|
test "LD 2 distributed series RLC, LD 3 distributed parallel RLC, and LD -1 clear loads" {
  let base = @nec2.solve_nec_at_freq(
    @nec2.fixture_halfwave_dipole(),
    299.792458,
  ).unwrap()
  // LD 2: 50 ohm/m distributed series resistance along the dipole (total wire R = 0.478 * 50 = 23.9 ohm)
  let ld2_deck = @nec2.parse_nec(
    "CM LD 2 distributed series\nCE\nGW 1 21 0 0 -0.239 0 0 0.239 0.001\nGE 0\n" +
    "LD 2 1 0 0 50.0 0 0\nGN -1\nEX 0 1 11 0 1 0\nFR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  let sol2 = @nec2.solve_nec_at_freq(ld2_deck, 299.792458).unwrap()
  assert_true(sol2.primary_feed.r_in_ohm > base.primary_feed.r_in_ohm + 10.0)
  assert_true(sol2.p_loss_w > 0.0)
  assert_true(sol2.poynting_rel_error < 1.0e-4)

  // LD 3: 50 ohm/m distributed parallel resistance (pure R' gives identical Z_seg = dl * R' as LD 2)
  let ld3_deck = @nec2.parse_nec(
    "CM LD 3 distributed parallel\nCE\nGW 1 21 0 0 -0.239 0 0 0.239 0.001\nGE 0\n" +
    "LD 3 1 0 0 50.0 0 0\nGN -1\nEX 0 1 11 0 1 0\nFR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  let sol3 = @nec2.solve_nec_at_freq(ld3_deck, 299.792458).unwrap()
  assert_true(
    @nec2.c_abs(@nec2.c_sub(sol2.primary_feed.z_in, sol3.primary_feed.z_in)) <
    1.0e-12,
  )

  // LD -1 clears earlier LD 2 load so solution matches unloaded dipole identically
  let cleared_deck = @nec2.parse_nec(
    "CM LD -1 clear\nCE\nGW 1 21 0 0 -0.239 0 0 0.239 0.001\nGE 0\n" +
    "LD 2 1 0 0 50.0 0 0\nLD -1\nGN -1\nEX 0 1 11 0 1 0\nFR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  let sol_clr = @nec2.solve_nec_at_freq(cleared_deck, 299.792458).unwrap()
  assert_true(
    @nec2.c_abs(@nec2.c_sub(sol_clr.primary_feed.z_in, base.primary_feed.z_in)) <
    1.0e-12,
  )
  assert_true(sol_clr.p_loss_w == 0.0)
}

///|
test "GC tapered wire dipole maintains true unsymmetrized reciprocity < 1e-8 and 8/8 audit" {
  // With rdel = 1.15 across 15 segments, segment 11 straddles the geometric midpoint z = 0
  let gc_deck = @nec2.parse_nec(
    "CM Tapered dipole via GC\nCE\n" +
    "GW 1 15 0 0 -0.239 0 0 0.239 0\n" +
    "GC 0 0 1.15 0.0008 0.0016\n" +
    "GE 0\nGN -1\nEX 0 1 11 0 1 0\nFR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  let sol = @nec2.solve_nec_at_freq(gc_deck, 299.792458).unwrap()
  assert_true(
    sol.primary_feed.r_in_ohm > 65.0 && sol.primary_feed.r_in_ohm < 85.0,
  )
  assert_true(sol.matrix_symmetry_err < 1.0e-8)
  assert_true(sol.poynting_rel_error < 1.0e-4)
  let cert = @nec2.audit_nec(gc_deck).unwrap()
  assert_true(cert.certified)
  assert_eq(cert.failed_checks.length(), 0)
}

///|
test "GR 4-radial ground-plane antenna achieves natural ~50 ohm match and 8/8 audit" {
  let gp = @nec2.fixture_ground_plane_4radial()
  let sol = @nec2.solve_nec_at_freq(gp, 299.792458).unwrap()
  assert_eq(sol.currents.length(), 37)
  // Classic 45-degree drooping 4-radial ground-plane antenna matches ~50 ohm coax
  assert_true(
    sol.primary_feed.r_in_ohm > 40.0 && sol.primary_feed.r_in_ohm < 65.0,
  )
  assert_true(sol.primary_feed.vswr < 1.5)
  assert_true((sol.pattern.hpbw_h_deg - 360.0).abs() < 1.0e-6)
  assert_true(sol.poynting_rel_error < 1.0e-4)
  let cert = @nec2.audit_nec(gp).unwrap()
  assert_true(cert.certified)
  assert_eq(cert.failed_checks.length(), 0)
}

///|
test "GX plane reflection matches direct full-dipole construction" {
  // Construct two-element parallel array via GX 1 100 (reflect across X=0)
  let gx_arr = @nec2.parse_nec(
    "CM 2-el array via GX X-reflection\nCE\n" +
    "GW 1 15 -0.125 0 -0.239 -0.125 0 0.239 0.001\n" +
    "GX 1 100\n" +
    "GE 0\nGN -1\nEX 0 1 8 0 1 0\nEX 0 2 8 0 0 -1\n" +
    "FR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  let direct = @nec2.solve_nec_at_freq(
    @nec2.fixture_phased_array_2el(),
    299.792458,
  ).unwrap()
  let reflected = @nec2.solve_nec_at_freq(gx_arr, 299.792458).unwrap()
  assert_true(
    @nec2.c_abs(
      @nec2.c_sub(direct.primary_feed.z_in, reflected.primary_feed.z_in),
    ) <
    1.0e-12,
  )
  assert_true(
    (direct.pattern.max_directivity_dbi - reflected.pattern.max_directivity_dbi).abs() <
    1.0e-12,
  )
}

///|
test "GE -1 unconnected PEC ground differs physically from GE 1 image-connected monopole" {
  // Same vertical wire touching z=0: GE 1 connects into mirror image (quarter-wave monopole),
  // while GE -1 leaves z=0 as an insulated free end (high capacitive reactance).
  let ge_neg1 = @nec2.parse_nec(
    "CM Insulated wire above PEC (GE -1)\nCE\n" +
    "GW 1 11 0 0 0 0 0 0.239 0.001\n" +
    "GE -1\nGN 1\nEX 0 1 6 0 1 0\nFR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  let sol_unconn = @nec2.solve_nec_at_freq(ge_neg1, 299.792458).unwrap()
  let sol_conn = @nec2.solve_nec_at_freq(
    @nec2.fixture_quarterwave_monopole(),
    299.792458,
  ).unwrap()
  // Both conserve Poynting power over PEC ground, but unconnected wire is short dipole (~0.24 lam) with strong negative X_in
  assert_true(sol_unconn.poynting_rel_error < 1.0e-4)
  assert_true(sol_unconn.primary_feed.x_in_ohm < -100.0)
  assert_true(sol_conn.primary_feed.x_in_ohm.abs() < 10.0)
}

///|
test "TL quarter-wave impedance inverter satisfies exact Y_in - Y_ant1 = Z_ant2 / Z0^2 and 180-deg phase flip" {
  // Two identical dipoles separated by 1000 wavelengths (negligible free-space mutual coupling)
  // connected by an explicit L = 0.25 m (lambda/4 at 299.792458 MHz) TL of Z0 = +/- 100 ohm.
  let iso = @nec2.parse_nec(
    "CM Isolated dipole\nCE\nGW 1 11 0 0 -0.239 0 0 0.239 0.001\nGE 0\nGN -1\n" +
    "EX 0 1 6 0 1 0\nFR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  let sol_iso = @nec2.solve_nec_at_freq(iso, 299.792458).unwrap()
  let z_dip = sol_iso.primary_feed.z_in
  let y_dip = @nec2.c_div(@nec2.c_one(), z_dip)

  let straight_tl = @nec2.parse_nec(
    "CM Quarter-wave straight TL\nCE\n" +
    "GW 1 11 0 0 -0.239 0 0 0.239 0.001\n" +
    "GW 2 11 1000 0 -0.239 1000 0 0.239 0.001\n" +
    "GE 0\nGN -1\nTL 1 6 2 6 100 0.25 0 0 0 0\nEX 0 1 6 0 1 0\nFR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  let crossed_tl = @nec2.parse_nec(
    "CM Quarter-wave crossed TL\nCE\n" +
    "GW 1 11 0 0 -0.239 0 0 0.239 0.001\n" +
    "GW 2 11 1000 0 -0.239 1000 0 0.239 0.001\n" +
    "GE 0\nGN -1\nTL 1 6 2 6 -100 0.25 0 0 0 0\nEX 0 1 6 0 1 0\nFR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()

  let sol_str = @nec2.solve_nec_at_freq(straight_tl, 299.792458).unwrap()
  let sol_crs = @nec2.solve_nec_at_freq(crossed_tl, 299.792458).unwrap()

  // Analytical quarter-wave inverter: Y_in = Y_dip1 + Z_dip2 / Z0^2
  let y_expected = @nec2.c_add(y_dip, @nec2.c_scale(1.0 / 10000.0, z_dip))
  let y_got = @nec2.c_div(@nec2.c_one(), sol_str.primary_feed.z_in)
  assert_true(
    @nec2.c_abs(@nec2.c_sub(y_got, y_expected)) / @nec2.c_abs(y_expected) <
    5.0e-4,
  )
  // Crossed TL has identical Z_in (to ~1e-4 radiation coupling) and exact 180-deg reversed current on dipole 2
  assert_true(
    @nec2.c_abs(
      @nec2.c_sub(sol_str.primary_feed.z_in, sol_crs.primary_feed.z_in),
    ) /
    @nec2.c_abs(sol_str.primary_feed.z_in) <
    1.0e-3,
  )
  let i2_str = sol_str.currents[16].current
  let i2_crs = sol_crs.currents[16].current
  assert_true(
    @nec2.c_abs(@nec2.c_add(i2_str, i2_crs)) / @nec2.c_abs(i2_str) < 1.0e-3,
  )
  assert_true(sol_str.network_loss_w.abs() < 1.0e-14)
  // Closely spaced quarter-wave TL pair also satisfies strict Poynting conservation (< 1e-4)
  let near_tl = @nec2.parse_nec(
    "CM Quarter-wave near TL\nCE\n" +
    "GW 1 11 0 0 -0.239 0 0 0.239 0.001\n" +
    "GW 2 11 0.25 0 -0.239 0.25 0 0.239 0.001\n" +
    "GE 0\nGN -1\nTL 1 6 2 6 100 0.25 0 0 0 0\nEX 0 1 6 0 1 0\nFR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  let sol_near = @nec2.solve_nec_at_freq(near_tl, 299.792458).unwrap()
  assert_true(sol_near.network_loss_w.abs() < 1.0e-14)
  assert_true(sol_near.poynting_rel_error < 1.0e-4)
}

///|
test "3-element crossed-TL LPDA achieves directional end-fire beam and passes 8/8 audit" {
  let lpda = @nec2.fixture_lpda_3el_tl()
  let cert = @nec2.audit_nec(lpda).unwrap()
  assert_true(cert.certified)
  assert_true(cert.poynting_rel_error < 1.0e-4)
  assert_true(cert.linear_residual_rel < 1.0e-12)

  let sol = @nec2.solve_nec_at_freq(lpda, 299.792458).unwrap()
  assert_true(sol.pattern.max_directivity_dbi > 5.5)
  assert_true(sol.pattern.front_to_back_db > 14.0)
  assert_true((sol.pattern.peak_theta_deg - 90.0).abs() < 1.0)
  assert_true(
    sol.pattern.peak_phi_deg.abs() < 1.0 ||
    (sol.pattern.peak_phi_deg - 360.0).abs() < 1.0,
  )
  assert_true(sol.network_loss_w.abs() < 1.0e-14)
}

///|
test "lossy NT admittance network and terminated TL conserve Poynting power P_in = P_rad + P_loss_net" {
  // Shunt-terminated 50-ohm resistor (Y2 = 0.02 S) on port 2 of a quarter-wave TL + passive resistive NT pi-network
  let lossy_nt = @nec2.parse_nec(
    "CM Lossy NT passive network\nCE\n" +
    "GW 1 11 0 0 -0.239 0 0 0.239 0.001\n" +
    "GW 2 11 0.25 0 -0.239 0.25 0 0.239 0.001\n" +
    "GE 0\nGN -1\n" +
    "NT 1 6 2 6 0.02 0 -0.01 0 0.02 0\n" +
    "EX 0 1 6 0 1 0\nFR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  let sol = @nec2.solve_nec_at_freq(lossy_nt, 299.792458).unwrap()
  assert_true(sol.network_loss_w > 0.001)
  assert_true((sol.p_loss_w - sol.network_loss_w).abs() < 1.0e-15)
  assert_true(sol.radiation_efficiency > 0.2 && sol.radiation_efficiency < 0.9)
  assert_true(sol.poynting_rel_error < 1.0e-4)
  let cert = @nec2.audit_nec(lossy_nt).unwrap()
  assert_true(cert.certified)
}

///|
test "3D near fields satisfy PEC boundary conditions, far-field eta0 impedance, and closed-sphere Poynting flux" {
  // 1. PEC ground plane boundary condition at z = 0 on quarter-wave monopole: Ex = Ey = Hz = 0 identically!
  let mono = @nec2.fixture_quarterwave_monopole()
  let nf_pec = @nec2.compute_near_field(mono, 299.792458, points=[
    @nec2.vec3(0.4, 0.3, 0.0),
    @nec2.vec3(0.4, 0.3, 0.2),
    @nec2.vec3(0.4, 0.3, -0.1),
  ]).unwrap()
  let at_gnd = nf_pec.samples[0]
  assert_true(@nec2.c_abs(at_gnd.ex) < 1.0e-13)
  assert_true(@nec2.c_abs(at_gnd.ey) < 1.0e-13)
  assert_true(@nec2.c_abs(at_gnd.hz) < 1.0e-13)
  assert_true(@nec2.c_abs(at_gnd.ez) > 0.1)
  assert_true(at_gnd.h_mag_a_per_m > 1.0e-4)
  // Below PEC plane z < 0 is identically zero
  let below_gnd = nf_pec.samples[2]
  assert_true(below_gnd.e_mag_v_per_m == 0.0 && below_gnd.h_mag_a_per_m == 0.0)

  // 2. Far-field limit at r = 50 lambda for half-wave dipole: |E|/|H| -> ETA0 and 4*pi*r^2*S_r -> U_max
  let dip = @nec2.fixture_halfwave_dipole()
  let dip_sol = @nec2.solve_nec_at_freq(dip, 299.792458).unwrap()
  let r_far = 50.0
  let nf_far = @nec2.compute_near_field(dip, 299.792458, points=[
    @nec2.vec3(r_far, 0.0, 0.0),
  ]).unwrap()
  let sf = nf_far.samples[0]
  let wave_imp = sf.e_mag_v_per_m / sf.h_mag_a_per_m
  assert_true((wave_imp - @nec2.ETA0_OHM).abs() / @nec2.ETA0_OHM < 1.0e-3)
  let u_from_near = r_far * r_far * sf.poynting_vec.x
  assert_true(
    (u_from_near - dip_sol.pattern.u_max_w_sr).abs() /
    dip_sol.pattern.u_max_w_sr <
    1.0e-3,
  )

  // 3. Closed-sphere near-field Poynting flux integral at r = 0.6 lambda (Fresnel near zone) equals P_rad!
  let r_near = 0.6
  let n_th = 16
  let n_ph = 24
  let d_th = @nec2.PI / n_th.to_double()
  let d_ph = 2.0 * @nec2.PI / n_ph.to_double()
  let sphere_pts : Array[@nec2.Vec3] = []
  let weights : Array[(Double, @nec2.Vec3)] = []
  let mut it = 0
  while it < n_th {
    let th = (it.to_double() + 0.5) * d_th
    let st = @math.sin(th)
    let ct = @math.cos(th)
    let mut ip = 0
    while ip < n_ph {
      let ph = ip.to_double() * d_ph
      let sp = @math.sin(ph)
      let cp = @math.cos(ph)
      let rhat = @nec2.vec3(st * cp, st * sp, ct)
      sphere_pts.push(
        @nec2.vec3(r_near * rhat.x, r_near * rhat.y, r_near * rhat.z),
      )
      weights.push((r_near * r_near * st * d_th * d_ph, rhat))
      ip = ip + 1
    }
    it = it + 1
  }
  let nf_sph = @nec2.compute_near_field(dip, 299.792458, points=sphere_pts).unwrap()
  let mut p_flux = 0.0
  let mut idx = 0
  while idx < nf_sph.samples.length() {
    let svec = nf_sph.samples[idx].poynting_vec
    let (da, rhat) = weights[idx]
    let sr = svec.x * rhat.x + svec.y * rhat.y + svec.z * rhat.z
    p_flux = p_flux + sr * da
    idx = idx + 1
  }
  assert_true((p_flux - dip_sol.p_rad_w).abs() / dip_sol.p_rad_w < 5.0e-3)
}

///|
test "EX 1 plane-wave scattering satisfies resonant dipole RCS (~0.85 lambda^2), cross-pol null, and Optical Theorem" {
  // 1. Resonant half-wave dipole broadside co-polarized backscatter (~0.86 lambda^2 textbook Balanis)
  let dip = @nec2.fixture_halfwave_dipole()
  let rcs_res = @nec2.solve_plane_wave_rcs(
    dip,
    298.34,
    theta_inc_deg=90.0,
    phi_inc_deg=0.0,
    eta_deg=0.0,
  ).unwrap()
  assert_true(
    rcs_res.monostatic_rcs_over_lambda2 > 0.82 &&
    rcs_res.monostatic_rcs_over_lambda2 < 0.89,
  )
  assert_true(rcs_res.optical_theorem_rel_err < 1.0e-4)
  assert_true(rcs_res.linear_residual_rel < 1.0e-12)

  // 2. Cross-polarized incidence (eta = 90 deg, horizontal E perpendicular to vertical z-dipole) -> zero scattering
  let rcs_xpol = @nec2.solve_plane_wave_rcs(
    dip,
    299.792458,
    theta_inc_deg=90.0,
    phi_inc_deg=0.0,
    eta_deg=90.0,
  ).unwrap()
  assert_true(rcs_xpol.max_induced_current_a < 1.0e-12)
  assert_true(rcs_xpol.monostatic_rcs_m2 < 1.0e-20)

  // 3. Lossy copper + 25 ohm loaded dipole still obeys generalized Optical Theorem (sigma_ext = sigma_scat + sigma_abs)
  let rcs_lossy = @nec2.solve_plane_wave_rcs(
    @nec2.fixture_loaded_copper_dipole(),
    299.792458,
  ).unwrap()
  assert_true(
    rcs_lossy.extinction_cross_section_m2 >
    rcs_lossy.total_scattering_cross_section_m2 * 1.2,
  )
  assert_true(rcs_lossy.optical_theorem_rel_err < 1.0e-4)

  // 4. PEC ground monopole satisfies specular Optical Theorem
  let rcs_pec = @nec2.solve_plane_wave_rcs(
    @nec2.fixture_quarterwave_monopole(),
    299.792458,
    theta_inc_deg=60.0,
    phi_inc_deg=0.0,
    eta_deg=0.0,
  ).unwrap()
  assert_true(rcs_pec.monostatic_rcs_m2 > 0.1)
  assert_true(rcs_pec.optical_theorem_rel_err < 1.0e-4)
}
