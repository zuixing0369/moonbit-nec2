///|
test "round-trip serialize and parse all 9 built-in fixtures losslessly" {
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
    let text = @nec2.serialize_nec(deck)
    let parsed = @nec2.parse_nec(text).unwrap()
    assert_eq(parsed.comments.length(), deck.comments.length())
    assert_eq(parsed.geometry_cards.length(), deck.geometry_cards.length())
    assert_eq(parsed.ge_flag, deck.ge_flag)
    assert_eq(parsed.ground, deck.ground)
    assert_eq(parsed.excitations.length(), deck.excitations.length())
    assert_eq(parsed.loads.length(), deck.loads.length())
    assert_eq(parsed.frequency.count, deck.frequency.count)
    assert_eq(@nec2.serialize_nec(parsed), text)
  }
}

///|
test "parse UTF-8 BOM, CRLF, lowercase mnemonics, commas, inline comments, and Fortran D exponents" {
  let deck_text = "\u{FEFF}cm Comma & Fortran D-exponent test\r\n" +
    "ce\r\n" +
    "gw 1, 11, 0, 0, -2.39D-1, 0, 0, 2.39d-1, 1.0D-3 ! half-wave wire\r\n" +
    "ge 0\r\n" +
    "gn -1\r\n" +
    "ex 0, 1, 6, 0, 1.0D0, 0.0\r\n" +
    "fr 0, 1, 0, 0, 2.99792458D2, 0.0\r\n" +
    "xq 0\r\n" +
    "en\r\n"
  let deck = @nec2.parse_nec(deck_text).unwrap()
  assert_eq(deck.title(), "Comma & Fortran D-exponent test")
  let mesh = @nec2.build_wire_mesh(deck).unwrap()
  assert_eq(mesh.segments.length(), 11)
  assert_true((mesh.total_wire_length_m - 0.478).abs() < 1.0e-12)
  assert_true((mesh.segments[0].radius_m - 0.001).abs() < 1.0e-15)
}

///|
test "GA circular arc expansion produces closed loop in X-Z plane" {
  let text = "CM Circular loop via GA\nCE\n" +
    "GA 1 16 0.16 0.0 360.0 0.001\n" +
    "GE 0\nEX 0 1 1 0 1 0\nFR 0 1 0 0 300 0\nEN\n"
  let deck = @nec2.parse_nec(text).unwrap()
  let mesh = @nec2.build_wire_mesh(deck).unwrap()
  assert_eq(mesh.segments.length(), 16)
  // First segment starts at (R, 0, 0), last segment ends at (R, 0, 0)
  let p_first = mesh.segments[0].p1
  let p_last = mesh.segments[15].p2
  assert_true((p_first.x - 0.16).abs() < 1.0e-12)
  assert_true(p_first.y.abs() < 1.0e-12)
  assert_true(p_first.z.abs() < 1.0e-12)
  assert_true((p_last.x - p_first.x).abs() < 1.0e-12)
  assert_true((p_last.z - p_first.z).abs() < 1.0e-12)
}

///|
test "GH helix expansion produces right-handed 3D helical wire along Z" {
  let text = "CM 2-turn helix via GH\nCE\n" +
    "GH 1 24 0.1 0.2 0.08 0.08 0.08 0.08 0.001\n" +
    "GE 0\nEX 0 1 1 0 1 0\nFR 0 1 0 0 300 0\nEN\n"
  let deck = @nec2.parse_nec(text).unwrap()
  let mesh = @nec2.build_wire_mesh(deck).unwrap()
  assert_eq(mesh.segments.length(), 24)
  assert_true(mesh.segments[0].p1.z.abs() < 1.0e-12)
  assert_true((mesh.segments[23].p2.z - 0.2).abs() < 1.0e-12)
  assert_true((mesh.segments[0].p1.x - 0.08).abs() < 1.0e-12)
}

///|
test "GM coordinate rotation, translation, and tag-incremented duplication" {
  let text = "CM Two-element array via GM duplication\nCE\n" +
    "GW 1 11 0 -0.239 0 0 0.239 0 0.001\n" +
    "GM 1 1 0 0 0 0.25 0 0 1\n" +
    "GE 0\nEX 0 1 6 0 1 0\nFR 0 1 0 0 300 0\nEN\n"
  let deck = @nec2.parse_nec(text).unwrap()
  let mesh = @nec2.build_wire_mesh(deck).unwrap()
  assert_eq(mesh.segments.length(), 22)
  assert_eq(mesh.segments[0].tag, 1)
  assert_eq(mesh.segments[11].tag, 2)
  assert_true((mesh.segments[11].p1.x - 0.25).abs() < 1.0e-12)
}

///|
test "GS physical scale factor normalizes centimeters and inches to SI meters (< 1e-12)" {
  let m_mesh = @nec2.build_wire_mesh(@nec2.fixture_halfwave_dipole()).unwrap()
  let cm_mesh = @nec2.build_wire_mesh(@nec2.fixture_dipole_scaled_cm()).unwrap()
  let in_mesh = @nec2.build_wire_mesh(@nec2.fixture_dipole_scaled_inches()).unwrap()
  assert_eq(m_mesh.segments.length(), cm_mesh.segments.length())
  assert_eq(m_mesh.segments.length(), in_mesh.segments.length())
  assert_true(
    (m_mesh.total_wire_length_m - cm_mesh.total_wire_length_m).abs() < 1.0e-14,
  )
  assert_true(
    (m_mesh.total_wire_length_m - in_mesh.total_wire_length_m).abs() < 1.0e-14,
  )
  assert_true(
    (m_mesh.segments[0].radius_m - in_mesh.segments[0].radius_m).abs() < 1.0e-15,
  )
}

///|
test "fail-closed parser rejects empty input, missing GE, missing EN, and unknown cards" {
  assert_eq(@nec2.parse_nec("   \r\n\t "), Err(@nec2.EmptyInput))
  assert_eq(
    @nec2.parse_nec("CM no GE\nCE\nGW 1 5 0 0 0 0 0 1 0.001\nEN\n"),
    Err(
      @nec2.InvalidCard(
        4, "control card 'EN' encountered before GE (Geometry End)",
      ),
    ),
  )
  assert_eq(
    @nec2.parse_nec("CM no EN\nCE\nGW 1 5 0 0 0 0 0 1 0.001\nGE 0\n"),
    Err(@nec2.MissingDeckEnd),
  )
  match @nec2.parse_nec("CM bad card\nCE\nSP 0 0 0 0 0 0\nGE 0\nEN\n") {
    Err(@nec2.UnsupportedCard(3, "SP")) => ()
    _ => fail("Expected UnsupportedCard(3, SP)")
  }
}

///|
test "fail-closed parser rejects unsupported GN 2, GN 1 radial screen, EX 2, LD 6, orphan GC, and GE 1 vs GN -1 conflict" {
  match
    @nec2.parse_nec(
      "CM lossy ground\nCE\nGW 1 5 0 0 0 0 0 0.5 0.001\nGE 0\nGN 2 0 0 0 13 0.005\nEX 0 1 1 0 1 0\nEN\n",
    ) {
    Err(@nec2.InvalidGround(5, _)) => ()
    _ => fail("Expected InvalidGround(5)")
  }
  match
    @nec2.parse_nec(
      "CM finite radial screen\nCE\nGW 1 5 0 0 0 0 0 0.5 0.001\nGE 1\nGN 1 16 0 0 0 0 0.5 0.001\nEX 0 1 1 0 1 0\nEN\n",
    ) {
    Err(@nec2.InvalidGround(5, _)) => ()
    _ => fail("Expected InvalidGround(5) for finite radial screen")
  }
  match
    @nec2.parse_nec(
      "CM elliptical plane wave\nCE\nGW 1 5 0 0 0 0 0 0.5 0.001\nGE 0\nEX 2 1 1 0 0 0\nEN\n",
    ) {
    Err(@nec2.InvalidExcitation(5, _)) => ()
    _ => fail("Expected InvalidExcitation(5)")
  }
  match
    @nec2.parse_nec(
      "CM invalid LD type 6\nCE\nGW 1 5 0 0 0 0 0 0.5 0.001\nGE 0\nLD 6 1 1 5 10 0 0\nEX 0 1 1 0 1 0\nEN\n",
    ) {
    Err(@nec2.InvalidLoad(5, _)) => ()
    _ => fail("Expected InvalidLoad(5)")
  }
  match
    @nec2.parse_nec(
      "CM GW radius 0 missing GC\nCE\nGW 1 5 0 0 0 0 0 0.5 0\nGE 0\nEX 0 1 1 0 1 0\nEN\n",
    ) {
    Err(@nec2.InvalidGeometry(3, _)) => ()
    _ => fail("Expected InvalidGeometry(3) for GW radius 0 without GC")
  }
  match
    @nec2.parse_nec(
      "CM orphan GC\nCE\nGW 1 5 0 0 0 0 0 0.5 0.001\nGC 0 0 1.2 0.001 0.002\nGE 0\nEX 0 1 1 0 1 0\nEN\n",
    ) {
    Err(@nec2.InvalidCard(4, _)) => ()
    _ => fail("Expected InvalidCard(4) for orphan GC")
  }
  match
    @nec2.parse_nec(
      "CM conflict\nCE\nGW 1 5 0 0 0 0 0 0.5 0.001\nGE 1\nGN -1\nEX 0 1 1 0 1 0\nEN\n",
    ) {
    Err(@nec2.InvalidGround(_, _)) => ()
    _ => fail("Expected InvalidGround conflict")
  }
  match
    @nec2.parse_nec(
      "CM bad GX code\nCE\nGW 1 5 0 0 0.1 0 0 0.5 0.001\nGX 10 200\nGE 0\nEX 0 1 1 0 1 0\nEN\n",
    ) {
    Err(@nec2.InvalidGeometry(4, _)) => ()
    _ => fail("Expected InvalidGeometry(4) for invalid GX code")
  }
  match
    @nec2.parse_nec(
      "CM bad RP XNDA\nCE\nGW 1 5 0 0 0 0 0 0.5 0.001\nGE 0\nEX 0 1 1 0 1 0\nRP 0 19 37 9999 0 0 5 10\nEN\n",
    ) {
    Err(@nec2.InvalidPattern(6, _)) => ()
    _ => fail("Expected InvalidPattern(6) for invalid XNDA")
  }
}

///|
test "GC tapered wire, GR cylindrical symmetry, GX plane reflections, GM trailing zeros, GE -1, and RP XNDA round-trip" {
  let gc_text = "CM Tapered wire + RP XNDA 1001\nCE\n" +
    "GW 1 7 0 0 -0.239 0 0 0.239 0\n" +
    "GC 0 0 1.2 0.0008 0.0016\n" +
    "GE -1\nGN 1\n" +
    "LD 2 1 1 7 10 0 0\n" +
    "LD -1\n" +
    "LD 3 1 1 7 500 0 0\n" +
    "EX 0 1 4 0 1 0\n" +
    "FR 0 1 0 0 299.792458 0\n" +
    "RP 0 19 37 1001 0 0 5 10\nEN\n"
  let gc_deck = @nec2.parse_nec(gc_text).unwrap()
  assert_eq(gc_deck.ge_flag, @nec2.PecGroundUnconnected)
  assert_eq(gc_deck.pattern.unwrap().xnda, 1001)
  assert_eq(gc_deck.loads.length(), 3)
  let gc_ser = @nec2.serialize_nec(gc_deck)
  assert_true(gc_ser.contains("GC 0 0 1.2 0.0008 0.0016"))
  assert_true(gc_ser.contains("GE -1"))
  assert_true(gc_ser.contains("LD -1"))
  assert_true(gc_ser.contains("LD 2 "))
  assert_true(gc_ser.contains("LD 3 "))
  assert_true(gc_ser.contains("RP 0 19 37 1001 "))
  assert_eq(@nec2.serialize_nec(@nec2.parse_nec(gc_ser).unwrap()), gc_ser)

  // Check geometric length ratio and radius taper in free space
  let gc_fs = @nec2.parse_nec(
    "CM Tapered free space\nCE\nGW 1 7 0 0 -0.239 0 0 0.239 0\nGC 0 0 1.2 0.0008 0.0016\nGE 0\nEX 0 1 4 0 1 0\nEN\n",
  ).unwrap()
  let gc_mesh = @nec2.build_wire_mesh(gc_fs).unwrap()
  assert_eq(gc_mesh.segments.length(), 7)
  assert_true((gc_mesh.total_wire_length_m - 0.478).abs() < 1.0e-12)
  assert_true(
    (gc_mesh.segments[1].length_m / gc_mesh.segments[0].length_m - 1.2).abs() <
    1.0e-12,
  )
  assert_true((gc_mesh.segments[0].radius_m - 0.0008).abs() < 1.0e-15)
  assert_true((gc_mesh.segments[6].radius_m - 0.0016).abs() < 1.0e-15)

  // GX 2-plane reflection (110 -> 4 copies) + GM with omitted trailing zeros
  let gx_text = "CM GX 110 + GM short\nCE\n" +
    "GW 1 3 0.1 0.1 0 0.1 0.1 0.2 0.001\n" +
    "GX 10 110\n" +
    "GM 0 0 0 0 45\n" +
    "GE 0\nEX 0 1 2 0 1 0\nEN\n"
  let gx_deck = @nec2.parse_nec(gx_text).unwrap()
  let gx_mesh = @nec2.build_wire_mesh(gx_deck).unwrap()
  assert_eq(gx_mesh.segments.length(), 12)
  assert_eq(
    @nec2.serialize_nec(@nec2.parse_nec(@nec2.serialize_nec(gx_deck)).unwrap()),
    @nec2.serialize_nec(gx_deck),
  )
}

///|
test "fail-closed geometry rejects zero-length wires, radius >= seg_len, and wires below PEC ground" {
  match
    @nec2.parse_nec(
      "CM zero length\nCE\nGW 1 5 0 0 0 0 0 0 0.001\nGE 0\nEX 0 1 1 0 1 0\nEN\n",
    ) {
    Err(@nec2.InvalidGeometry(3, _)) => ()
    _ => fail("Expected InvalidGeometry(3)")
  }
  let thick_deck = @nec2.parse_nec(
    "CM fat wire\nCE\nGW 1 10 0 0 0 0 0 0.1 0.02\nGE 0\nEX 0 1 5 0 1 0\nEN\n",
  ).unwrap()
  match @nec2.build_wire_mesh(thick_deck) {
    Err(@nec2.InvalidGeometry(_, _)) => ()
    _ => fail("Expected InvalidGeometry for a >= dl")
  }
  let sub_gnd = @nec2.parse_nec(
    "CM below ground\nCE\nGW 1 5 0 0 -0.1 0 0 0.2 0.001\nGE 1\nGN 1\nEX 0 1 1 0 1 0\nEN\n",
  ).unwrap()
  match @nec2.build_wire_mesh(sub_gnd) {
    Err(@nec2.InvalidGeometry(_, _)) => ()
    _ => fail("Expected InvalidGeometry below PEC ground")
  }
}

///|
test "fail-closed solver rejects missing excitation and out-of-range excitation segment" {
  let no_ex = @nec2.parse_nec(
    "CM no ex\nCE\nGW 1 5 0 0 -0.25 0 0 0.25 0.001\nGE 0\nEN\n",
  ).unwrap()
  assert_eq(@nec2.simulate_nec(no_ex), Err(@nec2.NoExcitation))

  let bad_seg = @nec2.parse_nec(
    "CM bad seg\nCE\nGW 1 5 0 0 -0.25 0 0 0.25 0.001\nGE 0\nEX 0 1 9 0 1 0\nEN\n",
  ).unwrap()
  match @nec2.simulate_nec(bad_seg) {
    Err(@nec2.InvalidExcitation(_, _)) => ()
    _ => fail("Expected InvalidExcitation for seg 9")
  }
}

///|
test "parse and serialize lossless round-trip for NT, TL, NE, NH, and EX 1 cards" {
  let tl_nt_nf = "CM NT/TL/NE/NH round-trip\nCE\n" +
    "GW 1 9 0 0 -0.24 0 0 0.24 0.001\n" +
    "GW 2 9 0.2 0 -0.24 0.2 0 0.24 0.001\n" +
    "GE 0\nGN -1\n" +
    "NT 1 5 2 5 0.02 -0.01 -0.01 0.005 0.02 -0.01\n" +
    "TL 1 5 2 5 -200 0.25 0.001 0 0.002 -0.003\n" +
    "EX 0 1 5 0 1 0\n" +
    "FR 0 1 0 0 299.792458 0\n" +
    "NE 0 2 2 1 0.5 0 0 0.25 0.1 0\n" +
    "NH 1 2 2 1 1.0 0 90 0.5 90 0\n" +
    "EN\n"
  let d1 = @nec2.parse_nec(tl_nt_nf).unwrap()
  assert_eq(d1.networks.length(), 1)
  assert_eq(d1.transmission_lines.length(), 1)
  assert_eq(d1.near_fields.length(), 2)
  assert_eq(d1.transmission_lines[0].z0_ohm, -200.0)
  let s1 = @nec2.serialize_nec(d1)
  let d2 = @nec2.parse_nec(s1).unwrap()
  assert_eq(d1, d2)

  // Verify near-field grid point expansion ordering (rectangular x fastest; spherical r fastest)
  let pts = @nec2.expand_near_field_points(d1)
  assert_eq(pts.length(), 8)
  assert_true((pts[0].x - 0.5).abs() < 1.0e-12 && pts[0].y.abs() < 1.0e-12)
  assert_true((pts[1].x - 0.75).abs() < 1.0e-12 && pts[1].y.abs() < 1.0e-12)
  assert_true(
    (pts[2].x - 0.5).abs() < 1.0e-12 && (pts[2].y - 0.1).abs() < 1.0e-12,
  )
  // Spherical point 4: r=1.0, phi=0, theta=90 -> (1, 0, 0); point 5: r=1.5 -> (1.5, 0, 0); point 6: phi=90 -> (0, 1, 0)
  assert_true(
    (pts[4].x - 1.0).abs() < 1.0e-12 &&
    pts[4].y.abs() < 1.0e-12 &&
    pts[4].z.abs() < 1.0e-12,
  )
  assert_true((pts[5].x - 1.5).abs() < 1.0e-12)
  assert_true(pts[6].x.abs() < 1.0e-12 && (pts[6].y - 1.0).abs() < 1.0e-12)

  // NT 0 -1 clears previously entered NT and TL cards
  let cleared = @nec2.parse_nec(
    "CM Clear NT/TL\nCE\nGW 1 5 0 0 -0.2 0 0 0.2 0.001\nGW 2 5 0.2 0 -0.2 0.2 0 0.2 0.001\n" +
    "GE 0\nTL 1 3 2 3 100 0.25\nNT 0 -1\nEX 0 1 3 0 1 0\nEN\n",
  ).unwrap()
  assert_eq(cleared.networks.length(), 0)
  assert_eq(cleared.transmission_lines.length(), 0)

  // EX 1 linearly polarized plane wave round-trip
  let pw_deck = @nec2.parse_nec(
    "CM Plane wave\nCE\nGW 1 11 0 0 -0.239 0 0 0.239 0.001\nGE 0\nGN -1\n" +
    "EX 1 1 1 0 90 30 45\nFR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  assert_eq(pw_deck.excitations.length(), 0)
  match pw_deck.plane_wave {
    Some(pw) => {
      assert_eq(pw.theta_deg, 90.0)
      assert_eq(pw.phi_deg, 30.0)
      assert_eq(pw.eta_deg, 45.0)
    }
    None => fail("Expected Some(PlaneWaveCard)")
  }
  assert_eq(@nec2.parse_nec(@nec2.serialize_nec(pw_deck)).unwrap(), pw_deck)
}

///|
test "fail-closed parser and solver checks for invalid NT, TL, NE/NH, and EX 1 cards" {
  // TL Z0 = 0 rejected
  match
    @nec2.parse_nec(
      "CM bad tl\nCE\nGW 1 5 0 0 -0.2 0 0 0.2 0.001\nGW 2 5 0.2 0 -0.2 0.2 0 0.2 0.001\n" +
      "GE 0\nTL 1 3 2 3 0 0.25\nEX 0 1 3 0 1 0\nEN\n",
    ) {
    Err(@nec2.InvalidNetwork(_, _)) => ()
    _ => fail("Expected InvalidNetwork for TL Z0=0")
  }
  // Mixed EX 0 and EX 1 rejected
  match
    @nec2.parse_nec(
      "CM mixed ex\nCE\nGW 1 5 0 0 -0.2 0 0 0.2 0.001\nGE 0\nEX 0 1 3 0 1 0\nEX 1 1 1 0 90 0 0\nEN\n",
    ) {
    Err(@nec2.InvalidExcitation(_, _)) => ()
    _ => fail("Expected InvalidExcitation for mixed EX 0 and EX 1")
  }
  // Invalid NE coord type 2 rejected
  match
    @nec2.parse_nec(
      "CM bad ne\nCE\nGW 1 5 0 0 -0.2 0 0 0.2 0.001\nGE 0\nEX 0 1 3 0 1 0\nNE 2 1 1 1 0 0 0\nEN\n",
    ) {
    Err(@nec2.InvalidNearField(_, _)) => ()
    _ => fail("Expected InvalidNearField for NE coord_type=2")
  }
  // Singular half-wave TL (L = 0.5 lambda -> sin(pi) = 0) fails closed
  let halfwave_tl = @nec2.parse_nec(
    "CM singular half-wave TL\nCE\nGW 1 5 0 0 -0.2 0 0 0.2 0.001\nGW 2 5 0.5 0 -0.2 0.5 0 0.2 0.001\n" +
    "GE 0\nTL 1 3 2 3 100 0.5\nEX 0 1 3 0 1 0\nFR 0 1 0 0 299.792458 0\nEN\n",
  ).unwrap()
  match @nec2.solve_nec_at_freq(halfwave_tl, 299.792458) {
    Err(@nec2.InvalidNetwork(_, _)) => ()
    _ => fail("Expected InvalidNetwork for singular half-wave TL")
  }
  // Self-loop TL rejected at solve time
  let self_tl = @nec2.parse_nec(
    "CM self TL\nCE\nGW 1 5 0 0 -0.2 0 0 0.2 0.001\nGE 0\nTL 1 3 1 3 100 0.25\nEX 0 1 3 0 1 0\nEN\n",
  ).unwrap()
  match @nec2.solve_nec_at_freq(self_tl, 299.792458) {
    Err(@nec2.InvalidNetwork(_, _)) => ()
    _ => fail("Expected InvalidNetwork for self-loop TL")
  }
}
