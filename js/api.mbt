///|
const SCHEMA_V1 : String = "moonbit.nec2.v1"

///|
fn error_envelope(e : @nec2.NecError) -> Json {
  {
    "ok": ToJson::to_json(false),
    "schema": ToJson::to_json(SCHEMA_V1),
    "error": ToJson::to_json(e),
    "message": ToJson::to_json(e.message()),
  }
}

///|
/// Inspect a `.nec` card deck and return parsed metadata, expanded wire mesh statistics, and SHA-256.
#export_name("inspect_json")
pub fn inspect_json(text : String) -> String {
  let out : Json = match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e)
    Ok(deck) =>
      match @nec2.build_wire_mesh(deck) {
        Err(e) => error_envelope(e)
        Ok(mesh) => {
          let canonical = @nec2.serialize_nec(deck)
          {
            "ok": ToJson::to_json(true),
            "schema": ToJson::to_json(SCHEMA_V1),
            "title": ToJson::to_json(deck.title()),
            "comments": ToJson::to_json(deck.comments),
            "pec_ground": ToJson::to_json(mesh.pec_ground),
            "ge_flag": ToJson::to_json(deck.ge_flag),
            "ground": ToJson::to_json(deck.ground),
            "num_geometry_cards": ToJson::to_json(deck.geometry_cards.length()),
            "num_segments": ToJson::to_json(mesh.segments.length()),
            "total_wire_length_m": ToJson::to_json(mesh.total_wire_length_m),
            "bbox_min": ToJson::to_json(mesh.bbox_min),
            "bbox_max": ToJson::to_json(mesh.bbox_max),
            "num_excitations": ToJson::to_json(deck.excitations.length()),
            "num_loads": ToJson::to_json(deck.loads.length()),
            "frequency": ToJson::to_json(deck.frequency),
            "frequencies_mhz": ToJson::to_json(deck.frequency.frequencies_mhz()),
            "canonical_sha256_hex": ToJson::to_json(
              @nec2.sha256_string_hex(canonical),
            ),
          }
        }
      }
  }
  out.stringify()
}

///|
/// Solve a `.nec` deck at a single frequency (`freq_mhz <= 0` uses the deck's center sweep frequency).
#export_name("solve_json")
pub fn solve_json(text : String, freq_mhz : Double, z0_ohm : Double) -> String {
  let out : Json = match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e)
    Ok(deck) => {
      let freqs = deck.frequency.frequencies_mhz()
      let target_f = if freq_mhz > 0.0 {
        freq_mhz
      } else {
        freqs[freqs.length() / 2]
      }
      let z0 = if z0_ohm > 0.0 { z0_ohm } else { @nec2.DEFAULT_Z0_OHM }
      match @nec2.solve_nec_at_freq(deck, target_f, z0_ohm=z0) {
        Err(e) => error_envelope(e)
        Ok(sol) => {
          let canonical = @nec2.serialize_nec(deck)
          {
            "ok": ToJson::to_json(true),
            "schema": ToJson::to_json(SCHEMA_V1),
            "title": ToJson::to_json(deck.title()),
            "canonical_sha256_hex": ToJson::to_json(
              @nec2.sha256_string_hex(canonical),
            ),
            "freq_mhz": ToJson::to_json(sol.freq_mhz),
            "wavelength_m": ToJson::to_json(sol.wavelength_m),
            "z0_ohm": ToJson::to_json(sol.z0_ohm),
            "primary_feed": ToJson::to_json(sol.primary_feed),
            "feedpoints": ToJson::to_json(sol.feedpoints),
            "p_in_w": ToJson::to_json(sol.p_in_w),
            "p_rad_w": ToJson::to_json(sol.p_rad_w),
            "p_loss_w": ToJson::to_json(sol.p_loss_w),
            "radiation_efficiency": ToJson::to_json(sol.radiation_efficiency),
            "poynting_rel_error": ToJson::to_json(sol.poynting_rel_error),
            "linear_residual_rel": ToJson::to_json(sol.linear_residual_rel),
            "matrix_symmetry_err": ToJson::to_json(sol.matrix_symmetry_err),
            "pattern_summary": {
              "pec_ground": ToJson::to_json(sol.pattern.pec_ground),
              "max_directivity_dbi": ToJson::to_json(
                sol.pattern.max_directivity_dbi,
              ),
              "max_gain_dbi": ToJson::to_json(sol.pattern.max_gain_dbi),
              "peak_theta_deg": ToJson::to_json(sol.pattern.peak_theta_deg),
              "peak_phi_deg": ToJson::to_json(sol.pattern.peak_phi_deg),
              "front_to_back_db": ToJson::to_json(sol.pattern.front_to_back_db),
              "hpbw_e_deg": ToJson::to_json(sol.pattern.hpbw_e_deg),
              "hpbw_h_deg": ToJson::to_json(sol.pattern.hpbw_h_deg),
            },
            "num_segments": ToJson::to_json(sol.currents.length()),
          }
        }
      }
    }
  }
  out.stringify()
}

///|
/// Execute the full multi-frequency sweep declared in `FR` and return compact sweep summary JSON.
#export_name("sweep_json")
pub fn sweep_json(text : String, z0_ohm : Double) -> String {
  let out : Json = match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e)
    Ok(deck) => {
      let z0 = if z0_ohm > 0.0 { z0_ohm } else { @nec2.DEFAULT_Z0_OHM }
      match @nec2.simulate_nec(deck, z0_ohm=z0) {
        Err(e) => error_envelope(e)
        Ok(sim) => {
          let rows : Array[Json] = []
          for s in sim.solutions {
            rows.push({
              "freq_mhz": ToJson::to_json(s.freq_mhz),
              "r_in_ohm": ToJson::to_json(s.primary_feed.r_in_ohm),
              "x_in_ohm": ToJson::to_json(s.primary_feed.x_in_ohm),
              "gamma_re": ToJson::to_json(s.primary_feed.gamma.re),
              "gamma_im": ToJson::to_json(s.primary_feed.gamma.im),
              "return_loss_db": ToJson::to_json(s.primary_feed.return_loss_db),
              "vswr": ToJson::to_json(s.primary_feed.vswr),
              "directivity_dbi": ToJson::to_json(s.pattern.max_directivity_dbi),
              "gain_dbi": ToJson::to_json(s.pattern.max_gain_dbi),
              "front_to_back_db": ToJson::to_json(s.pattern.front_to_back_db),
              "radiation_efficiency": ToJson::to_json(s.radiation_efficiency),
              "poynting_rel_error": ToJson::to_json(s.poynting_rel_error),
            })
          }
          {
            "ok": ToJson::to_json(true),
            "schema": ToJson::to_json(SCHEMA_V1),
            "title": ToJson::to_json(sim.deck_title),
            "canonical_sha256_hex": ToJson::to_json(sim.canonical_sha256_hex),
            "z0_ohm": ToJson::to_json(z0),
            "num_segments": ToJson::to_json(sim.mesh.segments.length()),
            "resonant_freq_mhz": ToJson::to_json(sim.resonant_freq_mhz),
            "min_vswr": ToJson::to_json(sim.min_vswr),
            "min_vswr_freq_mhz": ToJson::to_json(sim.min_vswr_freq_mhz),
            "max_gain_dbi": ToJson::to_json(sim.max_gain_dbi),
            "sweep": ToJson::to_json(rows),
          }
        }
      }
    }
  }
  out.stringify()
}

///|
/// Solve and return the 3D far-field radiation pattern grid and E/H-plane polar cuts.
#export_name("pattern_json")
pub fn pattern_json(text : String, freq_mhz : Double) -> String {
  let out : Json = match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e)
    Ok(deck) => {
      let freqs = deck.frequency.frequencies_mhz()
      let target_f = if freq_mhz > 0.0 {
        freq_mhz
      } else {
        freqs[freqs.length() / 2]
      }
      match @nec2.solve_nec_at_freq(deck, target_f) {
        Err(e) => error_envelope(e)
        Ok(sol) =>
          {
            "ok": ToJson::to_json(true),
            "schema": ToJson::to_json(SCHEMA_V1),
            "title": ToJson::to_json(deck.title()),
            "freq_mhz": ToJson::to_json(sol.freq_mhz),
            "pattern": ToJson::to_json(sol.pattern),
          }
      }
    }
  }
  out.stringify()
}

///|
/// Export a Touchstone 1.0 `.s1p` reflection coefficient file from the frequency sweep.
#export_name("export_s1p_json")
pub fn export_s1p_json(text : String, z0_ohm : Double) -> String {
  let out : Json = match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e)
    Ok(deck) => {
      let z0 = if z0_ohm > 0.0 { z0_ohm } else { @nec2.DEFAULT_Z0_OHM }
      match @nec2.simulate_nec(deck, z0_ohm=z0) {
        Err(e) => error_envelope(e)
        Ok(sim) => {
          let s1p = @nec2.export_touchstone_s1p(sim, z0_ohm=z0)
          {
            "ok": ToJson::to_json(true),
            "schema": ToJson::to_json(SCHEMA_V1),
            "title": ToJson::to_json(sim.deck_title),
            "z0_ohm": ToJson::to_json(z0),
            "freq_count": ToJson::to_json(sim.solutions.length()),
            "canonical_sha256_hex": ToJson::to_json(sim.canonical_sha256_hex),
            "s1p": ToJson::to_json(s1p),
          }
        }
      }
    }
  }
  out.stringify()
}

///|
/// Run the 8-check Poynting power conservation & numerical integrity audit.
#export_name("audit_json")
pub fn audit_json(
  text : String,
  z0_ohm : Double,
  max_poynting_err : Double,
  max_residual : Double,
  max_seg_lambda : Double,
  max_radius_over_seg : Double,
  min_efficiency : Double,
) -> String {
  let out : Json = match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e)
    Ok(deck) => {
      let z0 = if z0_ohm > 0.0 { z0_ohm } else { @nec2.DEFAULT_Z0_OHM }
      match
        @nec2.audit_nec(
          deck,
          z0_ohm=z0,
          max_poynting_err~,
          max_residual~,
          max_seg_lambda~,
          max_radius_over_seg~,
          min_efficiency~,
        ) {
        Err(e) => error_envelope(e)
        Ok(cert) =>
          {
            "ok": ToJson::to_json(true),
            "schema": ToJson::to_json(SCHEMA_V1),
            "certificate": ToJson::to_json(cert),
          }
      }
    }
  }
  out.stringify()
}

///|
/// Compare two `.nec` antenna designs across their sweeps and return a `NecDiffReport`.
#export_name("diff_json")
pub fn diff_json(
  text_a : String,
  text_b : String,
  z0_ohm : Double,
  max_z_rel_tol : Double,
  max_vswr_tol : Double,
  max_gain_tol_db : Double,
) -> String {
  let out : Json = match @nec2.parse_nec(text_a) {
    Err(e) => error_envelope(e)
    Ok(deck_a) =>
      match @nec2.parse_nec(text_b) {
        Err(e) => error_envelope(e)
        Ok(deck_b) => {
          let z0 = if z0_ohm > 0.0 { z0_ohm } else { @nec2.DEFAULT_Z0_OHM }
          match
            @nec2.diff_nec(
              deck_a,
              deck_b,
              z0_ohm=z0,
              max_z_rel_tol~,
              max_vswr_tol~,
              max_gain_tol_db~,
            ) {
            Err(e) => error_envelope(e)
            Ok(diff) =>
              {
                "ok": ToJson::to_json(true),
                "schema": ToJson::to_json(SCHEMA_V1),
                "diff": ToJson::to_json(diff),
              }
          }
        }
      }
  }
  out.stringify()
}

///|
/// Render an offline SVG chart (`mode`: `"polar"`, `"smith"`, or `"vswr"`).
#export_name("render_svg_json")
pub fn render_svg_json(
  text : String,
  mode : String,
  title : String,
  z0_ohm : Double,
) -> String {
  let out : Json = match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e)
    Ok(deck) => {
      let z0 = if z0_ohm > 0.0 { z0_ohm } else { @nec2.DEFAULT_Z0_OHM }
      match @nec2.simulate_nec(deck, z0_ohm=z0) {
        Err(e) => error_envelope(e)
        Ok(sim) =>
          if mode == "polar" {
            {
              "ok": ToJson::to_json(true),
              "schema": ToJson::to_json(SCHEMA_V1),
              "mode": ToJson::to_json("polar"),
              "svg": ToJson::to_json(
                @nec2.render_polar_pattern_svg(sim, title~),
              ),
            }
          } else if mode == "smith" {
            {
              "ok": ToJson::to_json(true),
              "schema": ToJson::to_json(SCHEMA_V1),
              "mode": ToJson::to_json("smith"),
              "svg": ToJson::to_json(@nec2.render_smith_chart_svg(sim, title~)),
            }
          } else if mode == "vswr" {
            {
              "ok": ToJson::to_json(true),
              "schema": ToJson::to_json(SCHEMA_V1),
              "mode": ToJson::to_json("vswr"),
              "svg": ToJson::to_json(@nec2.render_vswr_sweep_svg(sim, title~)),
            }
          } else {
            error_envelope(
              @nec2.InvalidParameter(
                "unsupported SVG mode '" +
                mode +
                "' (expected polar, smith, or vswr)",
              ),
            )
          }
      }
    }
  }
  out.stringify()
}

///|
/// Render a self-contained offline HTML5 Antenna Engineering Datasheet.
#export_name("render_html_json")
pub fn render_html_json(
  text : String,
  title : String,
  z0_ohm : Double,
) -> String {
  let out : Json = match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e)
    Ok(deck) => {
      let z0 = if z0_ohm > 0.0 { z0_ohm } else { @nec2.DEFAULT_Z0_OHM }
      match @nec2.simulate_nec(deck, z0_ohm=z0) {
        Err(e) => error_envelope(e)
        Ok(sim) =>
          match @nec2.audit_simulation(sim) {
            Err(e) => error_envelope(e)
            Ok(cert) =>
              {
                "ok": ToJson::to_json(true),
                "schema": ToJson::to_json(SCHEMA_V1),
                "certified": ToJson::to_json(cert.certified),
                "canonical_sha256_hex": ToJson::to_json(
                  cert.canonical_sha256_hex,
                ),
                "html": ToJson::to_json(
                  @nec2.render_report_html(deck, sim, cert, title~),
                ),
              }
          }
      }
    }
  }
  out.stringify()
}

///|
/// Solve 2-port mutual admittance `[Y]`, mutual impedance `[Z]`, and scattering `[S]`
/// parameter matrices across the frequency sweep for a 2-port coupled antenna deck.
#export_name("two_port_json")
pub fn two_port_json(text : String, z0_ohm : Double) -> String {
  let out : Json = match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e)
    Ok(deck) => {
      let z0 = if z0_ohm > 0.0 { z0_ohm } else { @nec2.DEFAULT_Z0_OHM }
      match @nec2.solve_two_port_network(deck, z0_ohm=z0) {
        Err(e) => error_envelope(e)
        Ok(net) =>
          {
            "ok": ToJson::to_json(true),
            "schema": ToJson::to_json(SCHEMA_V1),
            "network": ToJson::to_json(net),
          }
      }
    }
  }
  out.stringify()
}

///|
/// Export a Touchstone 1.0 `.s2p` 2-port reflection & mutual-coupling file (`# MHZ S RI R <z0>`).
#export_name("export_s2p_json")
pub fn export_s2p_json(text : String, z0_ohm : Double) -> String {
  let out : Json = match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e)
    Ok(deck) => {
      let z0 = if z0_ohm > 0.0 { z0_ohm } else { @nec2.DEFAULT_Z0_OHM }
      match @nec2.solve_two_port_network(deck, z0_ohm=z0) {
        Err(e) => error_envelope(e)
        Ok(net) => {
          let s2p = @nec2.export_touchstone_s2p(net)
          {
            "ok": ToJson::to_json(true),
            "schema": ToJson::to_json(SCHEMA_V1),
            "title": ToJson::to_json(net.deck_title),
            "z0_ohm": ToJson::to_json(z0),
            "freq_count": ToJson::to_json(net.points.length()),
            "max_z_reciprocity_err": ToJson::to_json(net.max_z_reciprocity_err),
            "max_s_reciprocity_err": ToJson::to_json(net.max_s_reciprocity_err),
            "is_passive": ToJson::to_json(net.is_passive),
            "canonical_sha256_hex": ToJson::to_json(net.canonical_sha256_hex),
            "s2p": ToJson::to_json(s2p),
          }
        }
      }
    }
  }
  out.stringify()
}
