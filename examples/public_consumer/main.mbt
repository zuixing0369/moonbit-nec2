///|
fn main {
  let dip_deck = @nec2.fixture_halfwave_dipole()
  let dip_text = @nec2.serialize_nec(dip_deck)
  let dip_parsed = match @nec2.parse_nec(dip_text) {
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
  let yagi_cert = match @nec2.audit_nec(@nec2.fixture_yagi_3el()) {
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

  let yagi_center = yagi_sim.solutions[yagi_sim.solutions.length() / 2]
  let s1p = @nec2.export_touchstone_s1p(yagi_sim)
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
    "s1p_len": ToJson::to_json(s1p.length()),
    "polar_svg_len": ToJson::to_json(polar_svg.length()),
    "smith_svg_len": ToJson::to_json(smith_svg.length()),
    "vswr_svg_len": ToJson::to_json(vswr_svg.length()),
    "html_len": ToJson::to_json(html.length()),
  }
  println(out.stringify())
}
