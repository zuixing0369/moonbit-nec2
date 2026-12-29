///|
fn utf8_bytes_from_ascii(s : String) -> Bytes {
  let out : Array[Byte] = []
  let mut i = 0
  while i < s.length() {
    out.push((s[i].to_int() & 0xFF).to_byte())
    i = i + 1
  }
  Bytes::from_array(out)
}

///|
fn utf8_bom_bytes(s : String) -> Bytes {
  let out : Array[Byte] = [b'\xEF', b'\xBB', b'\xBF']
  let mut i = 0
  while i < s.length() {
    out.push((s[i].to_int() & 0xFF).to_byte())
    i = i + 1
  }
  Bytes::from_array(out)
}

///|
fn utf16_le_bom_bytes(s : String) -> Bytes {
  let out : Array[Byte] = [b'\xFF', b'\xFE']
  let mut i = 0
  while i < s.length() {
    let cu = s[i].to_int()
    out.push((cu & 0xFF).to_byte())
    out.push(((cu >> 8) & 0xFF).to_byte())
    i = i + 1
  }
  Bytes::from_array(out)
}

///|
fn utf16_be_bom_bytes(s : String) -> Bytes {
  let out : Array[Byte] = [b'\xFE', b'\xFF']
  let mut i = 0
  while i < s.length() {
    let cu = s[i].to_int()
    out.push(((cu >> 8) & 0xFF).to_byte())
    out.push((cu & 0xFF).to_byte())
    i = i + 1
  }
  Bytes::from_array(out)
}

///|
test "2-element coupled dipole mutual impedance Z12, Lorentz reciprocity, symmetry, and passivity" {
  let net = @nec2.solve_two_port_network(@nec2.fixture_phased_array_2el()).unwrap()
  assert_eq(net.points.length(), 5)
  assert_true(net.is_passive)
  assert_true(net.max_z_reciprocity_err < 1.0e-12)
  assert_true(net.max_s_reciprocity_err < 1.0e-12)
  let mid = net.points[2]
  // At 299.792458 MHz (d = 0.25 lambda): classic parallel dipole mutual impedance
  // R12 ~ 40 ohm, X12 ~ -28 ohm, |S21| ~ -10 to -12 dB
  assert_true(mid.z11.re > 68.0 && mid.z11.re < 78.0)
  assert_true(mid.z12.re > 35.0 && mid.z12.re < 48.0)
  assert_true(mid.z12.im < -20.0 && mid.z12.im > -36.0)
  // Geometric symmetry of identical parallel elements: Z11 == Z22 and S11 == S22
  assert_true(
    @nec2.c_abs(@nec2.c_sub(mid.z11, mid.z22)) / @nec2.c_abs(mid.z11) < 1.0e-12,
  )
  assert_true(@nec2.c_abs(@nec2.c_sub(mid.s11, mid.s22)) < 1.0e-12)
  // Radiating array must be strictly passive (|S11|^2 + |S21|^2 < 1)
  assert_true(mid.passivity_col1 > 0.0 && mid.passivity_col1 < 0.9)
  assert_true(mid.passivity_col2 > 0.0 && mid.passivity_col2 < 0.9)
  assert_true(mid.linear_residual_rel < 1.0e-12)
}

///|
test "2-element coupled dipoles at d=0.5 lambda match textbook negative mutual resistance Z12" {
  let deck = @nec2.parse_nec(
    "CM Half-wave spaced coupled dipoles (d=0.5 lambda)\nCE\n" +
    "GW 1 15 -0.25 0 -0.239 -0.25 0 0.239 0.001\n" +
    "GW 2 15 0.25 0 -0.239 0.25 0 0.239 0.001\n" +
    "GE 0\nGN -1\nEX 0 1 8 0 1 0\nEX 0 2 8 0 1 0\n" +
    "FR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  let net = @nec2.solve_two_port_network(deck).unwrap()
  let pt = net.points[0]
  // Textbook Carter mutual impedance at d=0.5 lambda: R12 ~ -12.5 ohm, X12 ~ -30 ohm
  assert_true(pt.z12.re < -8.0 && pt.z12.re > -18.0)
  assert_true(pt.z12.im < -24.0 && pt.z12.im > -36.0)
  assert_true(pt.z_reciprocity_err < 1.0e-12)
  assert_true(pt.s_reciprocity_err < 1.0e-12)
}

///|
test "export_touchstone_s2p emits standard Touchstone 1.0 2-port header and 9-column rows" {
  let net = @nec2.solve_two_port_network(
    @nec2.fixture_phased_array_2el(),
    z0_ohm=50.0,
  ).unwrap()
  let s2p = @nec2.export_touchstone_s2p(net)
  assert_true(s2p.contains("# MHZ S RI R 50"))
  assert_true(s2p.contains("! Port 1: tag 1 seg 8 | Port 2: tag 2 seg 8"))
  assert_true(
    s2p.contains("! Canonical Deck SHA-256: " + net.canonical_sha256_hex),
  )
  assert_true(s2p.contains("299.792458"))
}

///|
test "phased array beam steering: 0/0 broadside vs 0/-90 cardioid end-fire vs 0/180 anti-phase" {
  // 1. Quadrature (0 deg, -90 deg) at d = 0.25 lambda -> cardioid end-fire along +X (phi = 0 deg)
  let cardioid = @nec2.solve_nec_at_freq(
    @nec2.fixture_phased_array_2el(),
    299.792458,
  ).unwrap()
  assert_true((cardioid.pattern.peak_theta_deg - 90.0).abs() < 1.0)
  assert_true(
    cardioid.pattern.peak_phi_deg.abs() < 1.0 ||
    (cardioid.pattern.peak_phi_deg - 360.0).abs() < 1.0,
  )
  assert_true(cardioid.pattern.front_to_back_db > 3.0)
  assert_true(cardioid.pattern.max_directivity_dbi > 5.4)
  assert_true(cardioid.poynting_rel_error < 1.0e-4)

  // 1b. Using solved mutual impedance Z11, Z12 to synthesize equal quadrature currents
  // (I1 = 1, I2 = -j) cancels mutual-coupling distortion and yields > 30 dB cardioid F/B!
  let net = @nec2.solve_two_port_network(@nec2.fixture_phased_array_2el()).unwrap()
  let tp = net.points[2]
  let i1 = @nec2.c_new(1.0, 0.0)
  let i2 = @nec2.c_new(0.0, -1.0)
  let v1 = @nec2.c_add(@nec2.c_mul(tp.z11, i1), @nec2.c_mul(tp.z12, i2))
  let v2 = @nec2.c_add(@nec2.c_mul(tp.z21, i1), @nec2.c_mul(tp.z22, i2))
  let comp_deck : @nec2.NecDeck = {
    ..@nec2.fixture_phased_array_2el(),
    excitations: [
      { tag: 1, segment: 8, voltage_re: v1.re, voltage_im: v1.im, },
      { tag: 2, segment: 8, voltage_re: v2.re, voltage_im: v2.im, },
    ],
  }
  let comp = @nec2.solve_nec_at_freq(comp_deck, 299.792458).unwrap()
  assert_true(comp.pattern.front_to_back_db > 25.0)
  assert_true(comp.pattern.max_directivity_dbi > 5.0)
  assert_true(comp.poynting_rel_error < 1.0e-4)

  // 2. Broadside (0 deg, 0 deg) -> peak along +/-Y (phi = 90 or 270 deg), symmetric F/B ~ 0 dB
  let broadside_deck = @nec2.parse_nec(
    "CM Broadside 2-el array\nCE\n" +
    "GW 1 15 -0.125 0 -0.239 -0.125 0 0.239 0.001\n" +
    "GW 2 15 0.125 0 -0.239 0.125 0 0.239 0.001\n" +
    "GE 0\nGN -1\nEX 0 1 8 0 1 0\nEX 0 2 8 0 1 0\n" +
    "FR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  let broadside = @nec2.solve_nec_at_freq(broadside_deck, 299.792458).unwrap()
  assert_true(
    (broadside.pattern.peak_phi_deg - 90.0).abs() < 1.0 ||
    (broadside.pattern.peak_phi_deg - 270.0).abs() < 1.0,
  )
  assert_true(broadside.pattern.front_to_back_db.abs() < 1.0e-6)
  assert_true(broadside.poynting_rel_error < 1.0e-4)

  // 3. Anti-phase (0 deg, 180 deg) -> bidirectional end-fire along +/-X (phi = 0 or 180 deg), F/B ~ 0 dB
  let antiphase_deck = @nec2.parse_nec(
    "CM Anti-phase 2-el array\nCE\n" +
    "GW 1 15 -0.125 0 -0.239 -0.125 0 0.239 0.001\n" +
    "GW 2 15 0.125 0 -0.239 0.125 0 0.239 0.001\n" +
    "GE 0\nGN -1\nEX 0 1 8 0 1 0\nEX 0 2 8 0 -1 0\n" +
    "FR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  let antiphase = @nec2.solve_nec_at_freq(antiphase_deck, 299.792458).unwrap()
  assert_true(
    antiphase.pattern.peak_phi_deg.abs() < 1.0 ||
    (antiphase.pattern.peak_phi_deg - 180.0).abs() < 1.0,
  )
  assert_true(antiphase.pattern.front_to_back_db.abs() < 1.0e-6)
  assert_true(antiphase.poynting_rel_error < 1.0e-4)
}

///|
test "solve_two_port_network fails closed on single-port deck, duplicate ports, and invalid Z0" {
  match @nec2.solve_two_port_network(@nec2.fixture_halfwave_dipole()) {
    Err(@nec2.InvalidExcitation(_, _)) => ()
    _ => fail("Expected InvalidExcitation for 1-port deck")
  }
  let dup_deck = @nec2.parse_nec(
    "CM Duplicate port\nCE\nGW 1 11 0 0 -0.239 0 0 0.239 0.001\nGE 0\n" +
    "GN -1\nEX 0 1 6 0 1 0\nEX 0 1 6 0 0 1\nFR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  match @nec2.solve_two_port_network(dup_deck) {
    Err(@nec2.InvalidExcitation(_, _)) => ()
    _ => fail("Expected InvalidExcitation for duplicate port segment")
  }
  match
    @nec2.solve_two_port_network(@nec2.fixture_phased_array_2el(), z0_ohm=-50.0) {
    Err(@nec2.InvalidParameter(_)) => ()
    _ => fail("Expected InvalidParameter for negative z0_ohm")
  }
}

///|
test "fixture_phased_array_2el passes full 8/8 Poynting conservation audit_nec" {
  let cert = @nec2.audit_nec(@nec2.fixture_phased_array_2el()).unwrap()
  assert_true(cert.certified)
  assert_eq(cert.checks.length(), 8)
  assert_eq(cert.failed_checks.length(), 0)
  assert_true(cert.poynting_rel_error < 1.0e-4)
  assert_true(cert.linear_residual_rel < 1.0e-12)
}

///|
test "GA circular loop antenna passes full 8/8 Poynting audit_nec certification" {
  let loop_deck = @nec2.parse_nec(
    "CM Full-wave GA circular loop\nCE\nGA 1 20 0.15915 0 360 0.001\nGE 0\n" +
    "GN -1\nEX 0 1 1 0 1 0\nFR 0 3 0 0 290.0 10.0\nEN\n",
  ).unwrap()
  let cert = @nec2.audit_nec(loop_deck).unwrap()
  assert_true(cert.certified)
  assert_eq(cert.failed_checks.length(), 0)
  assert_true(cert.poynting_rel_error < 1.0e-4)
  assert_true(cert.linear_residual_rel < 1.0e-12)
}

///|
test "GH 3D helical wire antenna passes full 8/8 Poynting audit_nec certification" {
  let helix_deck = @nec2.parse_nec(
    "CM 2-turn GH helical antenna\nCE\nGH 1 24 0.1 0.2 0.06 0.06 0.06 0.06 0.001\nGE 0\n" +
    "GN -1\nEX 0 1 12 0 1 0\nFR 0 3 0 0 290.0 10.0\nEN\n",
  ).unwrap()
  let cert = @nec2.audit_nec(helix_deck).unwrap()
  assert_true(cert.certified)
  assert_eq(cert.failed_checks.length(), 0)
  assert_true(cert.poynting_rel_error < 1.0e-4)
  assert_true(cert.linear_residual_rel < 1.0e-12)
}

///|
test "parse_nec_bytes UTF-16 LE BOM + CRLF produces < 1e-14 impedance invariance vs UTF-8" {
  let text_lf = @nec2.serialize_nec(@nec2.fixture_halfwave_dipole())
  let text_crlf = text_lf.replace(old="\n", new="\r\n")
  let deck_utf8 = @nec2.parse_nec_bytes(utf8_bytes_from_ascii(text_lf)).unwrap()
  let deck_u16le = @nec2.parse_nec_bytes(utf16_le_bom_bytes(text_crlf)).unwrap()
  let sol_u8 = @nec2.solve_nec_at_freq(deck_utf8, 299.792458).unwrap()
  let sol_16 = @nec2.solve_nec_at_freq(deck_u16le, 299.792458).unwrap()
  assert_true(
    @nec2.c_abs(@nec2.c_sub(sol_u8.primary_feed.z_in, sol_16.primary_feed.z_in)) <
    1.0e-14,
  )
}

///|
test "parse_nec_bytes UTF-16 BE BOM + LF produces < 1e-14 impedance invariance vs UTF-8" {
  let text = @nec2.serialize_nec(@nec2.fixture_quarterwave_monopole())
  let deck_utf8 = @nec2.parse_nec_bytes(utf8_bytes_from_ascii(text)).unwrap()
  let deck_u16be = @nec2.parse_nec_bytes(utf16_be_bom_bytes(text)).unwrap()
  let sol_u8 = @nec2.solve_nec_at_freq(deck_utf8, 299.792458).unwrap()
  let sol_16 = @nec2.solve_nec_at_freq(deck_u16be, 299.792458).unwrap()
  assert_true(
    @nec2.c_abs(@nec2.c_sub(sol_u8.primary_feed.z_in, sol_16.primary_feed.z_in)) <
    1.0e-14,
  )
}

///|
test "parse_nec_bytes UTF-8 BOM + Fortran D-exponent bytes match canonical deck" {
  let raw = "CM BOM + Fortran D\r\nCE\r\nGW 1 11 0 0 -2.39D-1 0 0 2.39D-1 1.0D-3\r\nGE 0\r\nGN -1\r\nEX 0 1 6 0 1.0D0 0\r\nFR 0 1 0 0 2.99792458D2 0\r\nEN\r\n"
  let deck = @nec2.parse_nec_bytes(utf8_bom_bytes(raw)).unwrap()
  let sol = @nec2.solve_nec_at_freq(deck, 299.792458).unwrap()
  assert_true(
    sol.primary_feed.r_in_ohm > 68.0 && sol.primary_feed.r_in_ohm < 78.0,
  )
  assert_true(sol.poynting_rel_error < 1.0e-4)
}

///|
test "parse_nec_bytes fails closed on empty, invalid UTF-8, overlong UTF-8, UTF-8 surrogate, and odd UTF-16" {
  assert_eq(@nec2.parse_nec_bytes(Bytes::from_array([])), Err(@nec2.EmptyInput))
  // Invalid lead byte 0x80
  match @nec2.parse_nec_bytes(Bytes::from_array([b'\x80', b'\x81'])) {
    Err(@nec2.InvalidEncoding(_)) => ()
    _ => fail("Expected InvalidEncoding for invalid UTF-8 lead byte")
  }
  // Overlong 3-byte UTF-8 sequence (0xE0 0x80 0xAF)
  match @nec2.parse_nec_bytes(Bytes::from_array([b'\xE0', b'\x80', b'\xAF'])) {
    Err(@nec2.InvalidEncoding(_)) => ()
    _ => fail("Expected InvalidEncoding for overlong UTF-8")
  }
  // UTF-8 encoded surrogate U+D800 (0xED 0xA0 0x80)
  match @nec2.parse_nec_bytes(Bytes::from_array([b'\xED', b'\xA0', b'\x80'])) {
    Err(@nec2.InvalidEncoding(_)) => ()
    _ => fail("Expected InvalidEncoding for UTF-8 surrogate")
  }
  // Odd-length UTF-16 LE BOM payload
  match
    @nec2.parse_nec_bytes(
      Bytes::from_array([b'\xFF', b'\xFE', b'C', b'\x00', b'M']),
    ) {
    Err(@nec2.InvalidEncoding(_)) => ()
    _ => fail("Expected InvalidEncoding for odd-length UTF-16 LE")
  }
  // Odd-length UTF-16 BE BOM payload
  match
    @nec2.parse_nec_bytes(
      Bytes::from_array([b'\xFE', b'\xFF', b'\x00', b'C', b'\x00']),
    ) {
    Err(@nec2.InvalidEncoding(_)) => ()
    _ => fail("Expected InvalidEncoding for odd-length UTF-16 BE")
  }
}

///|
test "anti-illusion tamper detection: corrupted P_rad fails poynting_power_conservation even if cached error is 0" {
  let sim = @nec2.simulate_nec(@nec2.fixture_halfwave_dipole()).unwrap()
  let s0 = sim.solutions[0]
  // Tamper ONLY p_rad_w (+15%) while forging poynting_rel_error = 0.0 -> audit must still catch it!
  let tampered_sol : @nec2.FrequencySolution = {
    ..s0,
    p_rad_w: s0.p_rad_w * 1.15,
    poynting_rel_error: 0.0,
  }
  let tampered_sim : @nec2.NecSimulationResult = {
    ..sim,
    solutions: [tampered_sol],
  }
  let cert = @nec2.audit_simulation(tampered_sim).unwrap()
  assert_eq(cert.certified, false)
  assert_true(cert.failed_checks.contains("poynting_power_conservation"))
  assert_true(cert.failed_checks.contains("efficiency_physical_bounds"))
}

///|
test "anti-illusion tamper detection: corrupted linear residual and matrix asymmetry fail audit" {
  let sim = @nec2.simulate_nec(@nec2.fixture_halfwave_dipole()).unwrap()
  let s0 = sim.solutions[0]
  let tampered_sol : @nec2.FrequencySolution = {
    ..s0,
    linear_residual_rel: 1.0e-5,
    matrix_symmetry_err: 1.0e-6,
  }
  let tampered_sim : @nec2.NecSimulationResult = {
    ..sim,
    solutions: [tampered_sol],
  }
  let cert = @nec2.audit_simulation(tampered_sim).unwrap()
  assert_eq(cert.certified, false)
  assert_true(cert.failed_checks.contains("linear_system_residual"))
  assert_true(cert.failed_checks.contains("matrix_reciprocity_symmetry"))
}

///|
test "anti-illusion tamper detection: negative R_in and negative P_loss fail passivity checks" {
  let sim = @nec2.simulate_nec(@nec2.fixture_halfwave_dipole()).unwrap()
  let s0 = sim.solutions[0]
  let bad_feed : @nec2.FeedpointMetrics = { ..s0.primary_feed, r_in_ohm: -5.0, }
  let tampered_sol : @nec2.FrequencySolution = {
    ..s0,
    primary_feed: bad_feed,
    p_loss_w: -0.001,
  }
  let tampered_sim : @nec2.NecSimulationResult = {
    ..sim,
    solutions: [tampered_sol],
  }
  let cert = @nec2.audit_simulation(tampered_sim).unwrap()
  assert_eq(cert.certified, false)
  assert_true(cert.failed_checks.contains("positive_input_resistance"))
  assert_true(cert.failed_checks.contains("non_negative_ohmic_loss"))
}

///|
test "anti-illusion tamper detection: NaN contamination rejects every audit check" {
  let sim = @nec2.simulate_nec(@nec2.fixture_halfwave_dipole()).unwrap()
  let s0 = sim.solutions[0]
  let nan_val = 0.0 / 0.0
  let tampered_sol : @nec2.FrequencySolution = { ..s0, p_rad_w: nan_val, }
  let tampered_sim : @nec2.NecSimulationResult = {
    ..sim,
    solutions: [tampered_sol],
  }
  let cert = @nec2.audit_simulation(tampered_sim).unwrap()
  assert_eq(cert.certified, false)
  assert_eq(cert.failed_checks.length(), 8)
}

///|
test "anti-illusion coarse under-discretized mesh (delta_l > lambda/6) fails audit_nec" {
  // 2 segments on a 0.5 m wire at 299.79 MHz -> delta_l = 0.25 lambda > lambda/6 (0.167)
  let deck = @nec2.parse_nec(
    "CM Under-discretized dipole\nCE\nGW 1 2 0 0 -0.25 0 0 0.25 0.001\nGE 0\n" +
    "GN -1\nEX 0 1 1 0 1 0\nFR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  let cert = @nec2.audit_nec(deck).unwrap()
  assert_eq(cert.certified, false)
  assert_true(cert.failed_checks.contains("thin_wire_segment_lambda"))
  assert_true(cert.max_seg_over_lambda > 0.2)
}

///|
test "anti-illusion tamper detection: forged feedpoint p_in_w or current loss mismatch fails audit" {
  let sim = @nec2.simulate_nec(@nec2.fixture_halfwave_dipole()).unwrap()
  let s0 = sim.solutions[0]
  // Tamper feedpoint p_in_w while leaving sol.p_in_w / p_rad_w untouched -> must be caught!
  let bad_fp : @nec2.FeedpointMetrics = {
    ..s0.feedpoints[0],
    p_in_w: s0.feedpoints[0].p_in_w * 0.5,
  }
  let tampered_sol : @nec2.FrequencySolution = { ..s0, feedpoints: [bad_fp], }
  let tampered_sim : @nec2.NecSimulationResult = {
    ..sim,
    solutions: [tampered_sol],
  }
  let cert = @nec2.audit_simulation(tampered_sim).unwrap()
  assert_eq(cert.certified, false)
  assert_true(cert.failed_checks.contains("poynting_power_conservation"))
}

///|
test "general 3-port solve_multi_port_network, synthesize_array_voltages, and Touchstone .s3p export" {
  let arr3 = @nec2.fixture_phased_array_3el()
  let net3 = @nec2.solve_multi_port_network(arr3, z0_ohm=50.0).unwrap()
  assert_eq(net3.ports.length(), 3)
  assert_eq(net3.points.length(), 3)
  assert_true(net3.is_passive)
  assert_true(net3.max_z_reciprocity_err < 1.0e-12)
  assert_true(net3.max_s_reciprocity_err < 1.0e-12)

  let mid = net3.points[1]
  // Symmetric linear array: Z11 == Z33 and Z12 == Z23 and Z13 == Z31
  assert_true(
    @nec2.c_abs(@nec2.c_sub(mid.z_matrix[0], mid.z_matrix[8])) < 1.0e-11,
  )
  assert_true(
    @nec2.c_abs(@nec2.c_sub(mid.z_matrix[1], mid.z_matrix[5])) < 1.0e-11,
  )
  assert_true(
    @nec2.c_abs(@nec2.c_sub(mid.z_matrix[2], mid.z_matrix[6])) < 1.0e-11,
  )
  // Synthesize mutual-coupling-compensated progressive quadrature currents I = [1, -j, -1]
  let target_i = [
    @nec2.c_new(1.0, 0.0),
    @nec2.c_new(0.0, -1.0),
    @nec2.c_new(-1.0, 0.0),
  ]
  let volts = @nec2.synthesize_array_voltages(mid, target_i).unwrap()
  assert_eq(volts.length(), 3)
  let comp_deck : @nec2.NecDeck = {
    ..arr3,
    excitations: [
      { tag: 1, segment: 7, voltage_re: volts[0].re, voltage_im: volts[0].im, },
      { tag: 2, segment: 7, voltage_re: volts[1].re, voltage_im: volts[1].im, },
      { tag: 3, segment: 7, voltage_re: volts[2].re, voltage_im: volts[2].im, },
    ],
  }
  let comp_sol = @nec2.solve_nec_at_freq(comp_deck, 299.792458).unwrap()
  // Solved port currents must match target_i = [1, -j, -1] to machine precision (< 1e-12)!
  assert_true(
    @nec2.c_abs(@nec2.c_sub(comp_sol.feedpoints[0].current, target_i[0])) <
    1.0e-12,
  )
  assert_true(
    @nec2.c_abs(@nec2.c_sub(comp_sol.feedpoints[1].current, target_i[1])) <
    1.0e-12,
  )
  assert_true(
    @nec2.c_abs(@nec2.c_sub(comp_sol.feedpoints[2].current, target_i[2])) <
    1.0e-12,
  )
  assert_true(comp_sol.pattern.max_directivity_dbi > 6.5)
  assert_true(comp_sol.poynting_rel_error < 1.0e-4)

  // Verify Touchstone 1.0 .s3p format
  let s3p = @nec2.export_touchstone_snp(net3)
  assert_true(s3p.contains("! Touchstone 1.0 S3P"))
  assert_true(s3p.contains("# MHZ S RI R 50"))
  assert_true(s3p.contains("299.792458"))

  // Verify 2-port parity between solve_two_port_network and solve_multi_port_network (< 1e-13 rel)
  let arr2 = @nec2.fixture_phased_array_2el()
  let tp2 = @nec2.solve_two_port_network(arr2, z0_ohm=50.0).unwrap()
  let mp2 = @nec2.solve_multi_port_network(arr2, z0_ohm=50.0).unwrap()
  let p2a = tp2.points[2]
  let p2b = mp2.points[2]
  assert_true(
    @nec2.c_abs(@nec2.c_sub(p2a.z12, p2b.z_matrix[1])) / @nec2.c_abs(p2a.z12) <
    1.0e-13,
  )
  assert_true(@nec2.c_abs(@nec2.c_sub(p2a.s21, p2b.s_matrix[2])) < 1.0e-13)
}

///|
test "anti-illusion passivity: active negative-conductance NT network fails audit_nec" {
  let active_nt = @nec2.parse_nec(
    "CM Active negative-G NT\nCE\n" +
    "GW 1 11 0 0 -0.239 0 0 0.239 0.001\n" +
    "GW 2 11 0.25 0 -0.239 0.25 0 0.239 0.001\n" +
    "GE 0\nGN -1\n" +
    "NT 1 6 2 6 -0.05 0 0 0 -0.05 0\n" +
    "EX 0 1 6 0 1 0\nFR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  let cert = @nec2.audit_nec(active_nt).unwrap()
  assert_eq(cert.certified, false)
  assert_true(cert.failed_checks.contains("non_negative_ohmic_loss"))
}

///|
test "anti-illusion tamper detection: mismatched network_loss_w fails audit_simulation" {
  let sim = @nec2.simulate_nec(@nec2.fixture_lpda_3el_tl()).unwrap()
  let s0 = sim.solutions[0]
  // Forge network_loss_w without matching p_loss_w -> audit must catch inconsistency!
  let tampered_sol : @nec2.FrequencySolution = { ..s0, network_loss_w: 0.002, }
  let tampered_sim : @nec2.NecSimulationResult = {
    ..sim,
    solutions: [tampered_sol],
  }
  let cert = @nec2.audit_simulation(tampered_sim).unwrap()
  assert_eq(cert.certified, false)
  assert_true(cert.failed_checks.contains("poynting_power_conservation"))
}
