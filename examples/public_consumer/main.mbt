///|
fn encode_utf16_le_with_bom(s : String) -> Bytes {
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
fn main {
  let dip_deck = @nec2.fixture_halfwave_dipole()
  let dip_text = @nec2.serialize_nec(dip_deck)
  let dip_utf16_bytes = encode_utf16_le_with_bom(dip_text)
  let dip_parsed = match @nec2.parse_nec_bytes(dip_utf16_bytes) {
    Ok(d) => d
    Err(e) => {
      println("{\"ok\":false,\"error\":\"" + e.message() + "\"}")
      return
    }
  }
  let dip_sol = match @nec2.solve_nec_at_freq(dip_parsed, 299.792458) {
    Ok(s) => s
    Err(e) => {
      println("{\"ok\":false,\"error\":\"" + e.message() + "\"}")
      return
    }
  }
  let mono_sol = match
    @nec2.solve_nec_at_freq(@nec2.fixture_quarterwave_monopole(), 299.792458) {
    Ok(s) => s
    Err(e) => {
      println("{\"ok\":false,\"error\":\"" + e.message() + "\"}")
      return
    }
  }
  let yagi_sim = match @nec2.simulate_nec(@nec2.fixture_yagi_3el()) {
    Ok(s) => s
    Err(e) => {
      println("{\"ok\":false,\"error\":\"" + e.message() + "\"}")
      return
    }
  }
  let yagi_cert = match @nec2.audit_simulation(yagi_sim) {
    Ok(c) => c
    Err(e) => {
      println("{\"ok\":false,\"error\":\"" + e.message() + "\"}")
      return
    }
  }
  let gs_diff = match
    @nec2.diff_nec(
      dip_deck,
      @nec2.fixture_dipole_scaled_cm(),
      max_z_rel_tol=1.0e-12,
      max_vswr_tol=1.0e-12,
      max_gain_tol_db=1.0e-12,
    ) {
    Ok(d) => d
    Err(e) => {
      println("{\"ok\":false,\"error\":\"" + e.message() + "\"}")
      return
    }
  }
  let two_port = match
    @nec2.solve_two_port_network(@nec2.fixture_phased_array_2el()) {
    Ok(n) => n
    Err(e) => {
      println("{\"ok\":false,\"error\":\"" + e.message() + "\"}")
      return
    }
  }
  let gp_sol = match
    @nec2.solve_nec_at_freq(@nec2.fixture_ground_plane_4radial(), 299.792458) {
    Ok(s) => s
    Err(e) => {
      println("{\"ok\":false,\"error\":\"" + e.message() + "\"}")
      return
    }
  }
  let multi_port = match
    @nec2.solve_multi_port_network(@nec2.fixture_phased_array_3el()) {
    Ok(n) => n
    Err(e) => {
      println("{\"ok\":false,\"error\":\"" + e.message() + "\"}")
      return
    }
  }
  let mp_mid = multi_port.points[multi_port.points.length() / 2]
  let synth_v = match
    @nec2.synthesize_array_voltages(mp_mid, [
      @nec2.c_new(1.0, 0.0),
      @nec2.c_new(0.0, -1.0),
      @nec2.c_new(-1.0, 0.0),
    ]) {
    Ok(v) => v
    Err(e) => {
      println("{\"ok\":false,\"error\":\"" + e.message() + "\"}")
      return
    }
  }
  let lpda_deck = @nec2.fixture_lpda_3el_tl()
  let lpda_sol = match @nec2.solve_nec_at_freq(lpda_deck, 299.792458) {
    Ok(s) => s
    Err(e) => {
      println("{\"ok\":false,\"error\":\"" + e.message() + "\"}")
      return
    }
  }
  let lpda_nf = match @nec2.compute_near_field(lpda_deck, 299.792458) {
    Ok(nf) => nf
    Err(e) => {
      println("{\"ok\":false,\"error\":\"" + e.message() + "\"}")
      return
    }
  }
  let dip_rcs = match @nec2.solve_plane_wave_rcs(dip_deck, 299.792458) {
    Ok(r) => r
    Err(e) => {
      println("{\"ok\":false,\"error\":\"" + e.message() + "\"}")
      return
    }
  }

  let yagi_center = yagi_sim.solutions[yagi_sim.solutions.length() / 2]
  let tp_mid = two_port.points[two_port.points.length() / 2]
  let s1p = @nec2.export_touchstone_s1p(yagi_sim)
  let s2p = @nec2.export_touchstone_s2p(two_port)
  let s3p = @nec2.export_touchstone_snp(multi_port)
  let polar_svg = @nec2.render_polar_pattern_svg(yagi_sim)
  let smith_svg = @nec2.render_smith_chart_svg(yagi_sim)
  let vswr_svg = @nec2.render_vswr_sweep_svg(yagi_sim)
  let html = @nec2.render_report_html(
    @nec2.fixture_yagi_3el(),
    yagi_sim,
    yagi_cert,
  )

  let out : Json = {
    "ok": ToJson::to_json(true),
    "dipole_r_in_ohm": ToJson::to_json(dip_sol.primary_feed.r_in_ohm),
    "dipole_directivity_dbi": ToJson::to_json(
      dip_sol.pattern.max_directivity_dbi,
    ),
    "monopole_r_in_ohm": ToJson::to_json(mono_sol.primary_feed.r_in_ohm),
    "monopole_directivity_dbi": ToJson::to_json(
      mono_sol.pattern.max_directivity_dbi,
    ),
    "yagi_directivity_dbi": ToJson::to_json(
      yagi_center.pattern.max_directivity_dbi,
    ),
    "yagi_fb_db": ToJson::to_json(yagi_center.pattern.front_to_back_db),
    "yagi_certified": ToJson::to_json(yagi_cert.certified),
    "yagi_sha256": ToJson::to_json(yagi_cert.canonical_sha256_hex),
    "gs_unit_rel_diff": ToJson::to_json(gs_diff.z_in_max_rel_diff),
    "gs_within_1e12": ToJson::to_json(gs_diff.within_tolerance),
    "two_port_z12_re": ToJson::to_json(tp_mid.z12.re),
    "two_port_z12_im": ToJson::to_json(tp_mid.z12.im),
    "two_port_s21_db": ToJson::to_json(tp_mid.s21_db),
    "two_port_recip_err": ToJson::to_json(two_port.max_z_reciprocity_err),
    "two_port_passive": ToJson::to_json(two_port.is_passive),
    "gp_r_in_ohm": ToJson::to_json(gp_sol.primary_feed.r_in_ohm),
    "gp_vswr": ToJson::to_json(gp_sol.primary_feed.vswr),
    "three_port_ports": ToJson::to_json(mp_mid.num_ports),
    "three_port_recip_err": ToJson::to_json(multi_port.max_z_reciprocity_err),
    "three_port_passive": ToJson::to_json(multi_port.is_passive),
    "synth_v_count": ToJson::to_json(synth_v.length()),
    "lpda_directivity_dbi": ToJson::to_json(
      lpda_sol.pattern.max_directivity_dbi,
    ),
    "lpda_poynting_err": ToJson::to_json(lpda_sol.poynting_rel_error),
    "lpda_nf_count": ToJson::to_json(lpda_nf.samples.length()),
    "lpda_nf_max_e": ToJson::to_json(lpda_nf.max_e_v_per_m),
    "dipole_rcs_lambda2": ToJson::to_json(dip_rcs.monostatic_rcs_over_lambda2),
    "dipole_optical_err": ToJson::to_json(dip_rcs.optical_theorem_rel_err),
    "s1p_len": ToJson::to_json(s1p.length()),
    "s2p_len": ToJson::to_json(s2p.length()),
    "s3p_len": ToJson::to_json(s3p.length()),
    "polar_svg_len": ToJson::to_json(polar_svg.length()),
    "smith_svg_len": ToJson::to_json(smith_svg.length()),
    "vswr_svg_len": ToJson::to_json(vswr_svg.length()),
    "html_len": ToJson::to_json(html.length()),
  }
  println(out.stringify())
}
