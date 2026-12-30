///|
fn main {
  println(
    "=== moonbit-nec2 (zuixing0369/nec2@0.3.2) Pure MoonBit Electromagnetic Solver Demo ===",
  )

  // 1. Half-wave resonant dipole sweep + Touchstone .s1p
  let dip_deck = @nec2.fixture_halfwave_dipole()
  match @nec2.simulate_nec(dip_deck) {
    Err(e) => println("Dipole error: " + e.message())
    Ok(sim) => {
      let c = sim.solutions[sim.solutions.length() / 2]
      println(
        "[1] Half-Wave Dipole (" +
        c.freq_mhz.to_string() +
        " MHz): Z_in = " +
        c.primary_feed.r_in_ohm.to_string() +
        " + j" +
        c.primary_feed.x_in_ohm.to_string() +
        " ohm | D = " +
        c.pattern.max_directivity_dbi.to_string() +
        " dBi | HPBW_E = " +
        c.pattern.hpbw_e_deg.to_string() +
        " deg | HPBW_H = " +
        c.pattern.hpbw_h_deg.to_string() +
        " deg | Poynting err = " +
        c.poynting_rel_error.to_string(),
      )
      println(
        "    Resonant f0 = " +
        sim.resonant_freq_mhz.to_string() +
        " MHz | Min VSWR = " +
        sim.min_vswr.to_string() +
        ":1 @ " +
        sim.min_vswr_freq_mhz.to_string() +
        " MHz",
      )
    }
  }

  // 2. Quarter-wave vertical monopole over PEC ground
  match
    @nec2.solve_nec_at_freq(@nec2.fixture_quarterwave_monopole(), 299.792458) {
    Err(e) => println("Monopole error: " + e.message())
    Ok(m) =>
      println(
        "[2] Monopole over PEC Ground (299.79 MHz): Z_in = " +
        m.primary_feed.r_in_ohm.to_string() +
        " + j" +
        m.primary_feed.x_in_ohm.to_string() +
        " ohm | D = " +
        m.pattern.max_directivity_dbi.to_string() +
        " dBi | HPBW_E = " +
        m.pattern.hpbw_e_deg.to_string() +
        " deg | Poynting err = " +
        m.poynting_rel_error.to_string(),
      )
  }

  // 3. 3-Element Yagi-Uda directional beam
  match @nec2.solve_nec_at_freq(@nec2.fixture_yagi_3el(), 299.792458) {
    Err(e) => println("Yagi error: " + e.message())
    Ok(y) =>
      println(
        "[3] 3-Element Yagi-Uda (299.79 MHz): Z_in = " +
        y.primary_feed.r_in_ohm.to_string() +
        " + j" +
        y.primary_feed.x_in_ohm.to_string() +
        " ohm | D = " +
        y.pattern.max_directivity_dbi.to_string() +
        " dBi | F/B = " +
        y.pattern.front_to_back_db.to_string() +
        " dB | HPBW_E = " +
        y.pattern.hpbw_e_deg.to_string() +
        " deg | HPBW_H = " +
        y.pattern.hpbw_h_deg.to_string() +
        " deg | Poynting err = " +
        y.poynting_rel_error.to_string(),
      )
  }

  // 4. Resistively loaded copper dipole
  match
    @nec2.solve_nec_at_freq(@nec2.fixture_loaded_copper_dipole(), 299.792458) {
    Err(e) => println("Loaded dipole error: " + e.message())
    Ok(ld) =>
      println(
        "[4] Loaded Copper Dipole: Z_in = " +
        ld.primary_feed.r_in_ohm.to_string() +
        " + j" +
        ld.primary_feed.x_in_ohm.to_string() +
        " ohm | D = " +
        ld.pattern.max_directivity_dbi.to_string() +
        " dBi | G = " +
        ld.pattern.max_gain_dbi.to_string() +
        " dBi | eff = " +
        (ld.radiation_efficiency * 100.0).to_string() +
        "% | Poynting err = " +
        ld.poynting_rel_error.to_string(),
      )
  }

  // 5. GS scaling invariance (meters vs cm & inches)
  match
    @nec2.diff_nec(
      @nec2.fixture_halfwave_dipole(),
      @nec2.fixture_dipole_scaled_cm(),
      max_z_rel_tol=1.0e-12,
      max_vswr_tol=1.0e-12,
      max_gain_tol_db=1.0e-12,
    ) {
    Err(e) => println("GS cm diff error: " + e.message())
    Ok(d) =>
      println(
        "[5a] GS Meters vs CM: z_abs_diff = " +
        d.z_in_max_abs_diff_ohm.to_string() +
        " ohm | z_rel_diff = " +
        d.z_in_max_rel_diff.to_string() +
        " | within_1e-12 = " +
        d.within_tolerance.to_string(),
      )
  }
  match
    @nec2.diff_nec(
      @nec2.fixture_halfwave_dipole(),
      @nec2.fixture_dipole_scaled_inches(),
      max_z_rel_tol=1.0e-12,
      max_vswr_tol=1.0e-12,
      max_gain_tol_db=1.0e-12,
    ) {
    Err(e) => println("GS inch diff error: " + e.message())
    Ok(d) =>
      println(
        "[5b] GS Meters vs Inches: z_abs_diff = " +
        d.z_in_max_abs_diff_ohm.to_string() +
        " ohm | z_rel_diff = " +
        d.z_in_max_rel_diff.to_string() +
        " | within_1e-12 = " +
        d.within_tolerance.to_string(),
      )
  }

  // 6. Coupled 2-element phased array: mutual impedance Z12, Lorentz reciprocity & .s2p
  let arr = @nec2.fixture_phased_array_2el()
  match @nec2.solve_two_port_network(arr) {
    Err(e) => println("Two-port error: " + e.message())
    Ok(net) => {
      let mid = net.points[net.points.length() / 2]
      println(
        "[6] 2-El Phased Array Two-Port (" +
        mid.freq_mhz.to_string() +
        " MHz): Z11 = " +
        mid.z11.re.to_string() +
        " + j" +
        mid.z11.im.to_string() +
        " | Z12 = " +
        mid.z12.re.to_string() +
        " + j" +
        mid.z12.im.to_string() +
        " | |S21| = " +
        mid.s21_db.to_string() +
        " dB | recip_err = " +
        net.max_z_reciprocity_err.to_string(),
      )
    }
  }

  // 7. 4-Radial 45-deg drooping VHF ground-plane antenna (GR 1 4 cylindrical symmetry)
  match
    @nec2.solve_nec_at_freq(@nec2.fixture_ground_plane_4radial(), 299.792458) {
    Err(e) => println("Ground-plane error: " + e.message())
    Ok(gp) =>
      println(
        "[7] 4-Radial Ground-Plane (GR 1 4, 299.79 MHz): Z_in = " +
        gp.primary_feed.r_in_ohm.to_string() +
        " + j" +
        gp.primary_feed.x_in_ohm.to_string() +
        " ohm | VSWR(50) = " +
        gp.primary_feed.vswr.to_string() +
        ":1 | D = " +
        gp.pattern.max_directivity_dbi.to_string() +
        " dBi | Poynting err = " +
        gp.poynting_rel_error.to_string(),
      )
  }

  // 8. 3-Element coupled linear phased array: 3x3 [Z]/[S] & .s3p export
  let arr3 = @nec2.fixture_phased_array_3el()
  match @nec2.solve_multi_port_network(arr3) {
    Err(e) => println("3-port error: " + e.message())
    Ok(net3) => {
      let mid = net3.points[net3.points.length() / 2]
      let z12 = mid.z_matrix[1]
      let z13 = mid.z_matrix[2]
      println(
        "[8] 3-El Linear Array Multi-Port (" +
        mid.freq_mhz.to_string() +
        " MHz): Z12 = " +
        z12.re.to_string() +
        " + j" +
        z12.im.to_string() +
        " | Z13 = " +
        z13.re.to_string() +
        " + j" +
        z13.im.to_string() +
        " | recip_err = " +
        net3.max_z_reciprocity_err.to_string() +
        " | passive = " +
        net3.is_passive.to_string(),
      )
    }
  }

  // 9. 3-Element Log-Periodic Dipole Array with crossed TL phasing lines (Z0 = -200 ohm)
  let lpda = @nec2.fixture_lpda_3el_tl()
  match @nec2.solve_nec_at_freq(lpda, 299.792458) {
    Err(e) => println("LPDA error: " + e.message())
    Ok(lsol) =>
      println(
        "[9] 3-El Crossed-TL LPDA (299.79 MHz): Z_in = " +
        lsol.primary_feed.r_in_ohm.to_string() +
        " + j" +
        lsol.primary_feed.x_in_ohm.to_string() +
        " ohm | D = " +
        lsol.pattern.max_directivity_dbi.to_string() +
        " dBi | F/B = " +
        lsol.pattern.front_to_back_db.to_string() +
        " dB | Poynting err = " +
        lsol.poynting_rel_error.to_string(),
      )
  }

  // 10. 3D Near-field E/H/Poynting along LPDA forward axis (NE card)
  match @nec2.compute_near_field(lpda, 299.792458) {
    Err(e) => println("Near-field error: " + e.message())
    Ok(nf) =>
      println(
        "[10] LPDA 3D Near-Field (NE card, " +
        nf.samples.length().to_string() +
        " pts): max |E| = " +
        nf.max_e_v_per_m.to_string() +
        " V/m | max |H| = " +
        nf.max_h_a_per_m.to_string() +
        " A/m | max |S| = " +
        nf.max_power_density_w_per_m2.to_string() +
        " W/m^2",
      )
  }

  // 11. Plane-wave scattering & Monostatic RCS + Optical Theorem (EX 1)
  match @nec2.solve_plane_wave_rcs(dip_deck, 299.792458) {
    Err(e) => println("RCS error: " + e.message())
    Ok(rcs) =>
      println(
        "[11] Half-Wave Dipole Plane-Wave RCS (EX 1, broadside): sigma = " +
        rcs.monostatic_rcs_over_lambda2.to_string() +
        " lambda^2 (" +
        rcs.monostatic_rcs_dbsm.to_string() +
        " dBsm) | Optical Theorem err = " +
        rcs.optical_theorem_rel_err.to_string(),
      )
  }
}
