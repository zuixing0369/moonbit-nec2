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
fn inspect_deck(deck : @nec2.NecDeck) -> Json {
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
        "connect_ground_images": ToJson::to_json(mesh.connect_ground_images),
        "ge_flag": ToJson::to_json(deck.ge_flag),
        "ground": ToJson::to_json(deck.ground),
        "num_geometry_cards": ToJson::to_json(deck.geometry_cards.length()),
        "num_segments": ToJson::to_json(mesh.segments.length()),
        "total_wire_length_m": ToJson::to_json(mesh.total_wire_length_m),
        "bbox_min": ToJson::to_json(mesh.bbox_min),
        "bbox_max": ToJson::to_json(mesh.bbox_max),
        "num_excitations": ToJson::to_json(deck.excitations.length()),
        "has_plane_wave": ToJson::to_json(
          match deck.plane_wave {
            Some(_) => true
            None => false
          },
        ),
        "num_loads": ToJson::to_json(deck.loads.length()),
        "num_networks": ToJson::to_json(deck.networks.length()),
        "num_transmission_lines": ToJson::to_json(
          deck.transmission_lines.length(),
        ),
        "num_near_fields": ToJson::to_json(deck.near_fields.length()),
        "frequency": ToJson::to_json(deck.frequency),
        "frequencies_mhz": ToJson::to_json(deck.frequency.frequencies_mhz()),
        "canonical_sha256_hex": ToJson::to_json(
          @nec2.sha256_string_hex(canonical),
        ),
      }
    }
  }
}

///|
fn solve_deck(deck : @nec2.NecDeck, freq_mhz : Double, z0_ohm : Double) -> Json {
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
        "network_loss_w": ToJson::to_json(sol.network_loss_w),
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

///|
fn sweep_deck(deck : @nec2.NecDeck, z0_ohm : Double) -> Json {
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

///|
fn pattern_deck(deck : @nec2.NecDeck, freq_mhz : Double) -> Json {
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

///|
fn export_s1p_deck(deck : @nec2.NecDeck, z0_ohm : Double) -> Json {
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

///|
fn two_port_deck(deck : @nec2.NecDeck, z0_ohm : Double) -> Json {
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

///|
fn export_s2p_deck(deck : @nec2.NecDeck, z0_ohm : Double) -> Json {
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

///|
fn multi_port_deck(deck : @nec2.NecDeck, z0_ohm : Double) -> Json {
  let z0 = if z0_ohm > 0.0 { z0_ohm } else { @nec2.DEFAULT_Z0_OHM }
  match @nec2.solve_multi_port_network(deck, z0_ohm=z0) {
    Err(e) => error_envelope(e)
    Ok(net) =>
      {
        "ok": ToJson::to_json(true),
        "schema": ToJson::to_json(SCHEMA_V1),
        "network": ToJson::to_json(net),
      }
  }
}

///|
fn export_snp_deck(deck : @nec2.NecDeck, z0_ohm : Double) -> Json {
  let z0 = if z0_ohm > 0.0 { z0_ohm } else { @nec2.DEFAULT_Z0_OHM }
  match @nec2.solve_multi_port_network(deck, z0_ohm=z0) {
    Err(e) => error_envelope(e)
    Ok(net) => {
      let snp = @nec2.export_touchstone_snp(net)
      {
        "ok": ToJson::to_json(true),
        "schema": ToJson::to_json(SCHEMA_V1),
        "title": ToJson::to_json(net.deck_title),
        "z0_ohm": ToJson::to_json(z0),
        "num_ports": ToJson::to_json(net.ports.length()),
        "freq_count": ToJson::to_json(net.points.length()),
        "max_z_reciprocity_err": ToJson::to_json(net.max_z_reciprocity_err),
        "max_s_reciprocity_err": ToJson::to_json(net.max_s_reciprocity_err),
        "is_passive": ToJson::to_json(net.is_passive),
        "canonical_sha256_hex": ToJson::to_json(net.canonical_sha256_hex),
        "snp": ToJson::to_json(snp),
      }
    }
  }
}

///|
fn audit_deck(
  deck : @nec2.NecDeck,
  z0_ohm : Double,
  max_poynting_err : Double,
  max_residual : Double,
  max_seg_lambda : Double,
  max_radius_over_seg : Double,
  min_efficiency : Double,
) -> Json {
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

///|
fn diff_decks(
  deck_a : @nec2.NecDeck,
  deck_b : @nec2.NecDeck,
  z0_ohm : Double,
  max_z_rel_tol : Double,
  max_vswr_tol : Double,
  max_gain_tol_db : Double,
) -> Json {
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

///|
fn render_svg_deck(
  deck : @nec2.NecDeck,
  mode : String,
  title : String,
  z0_ohm : Double,
) -> Json {
  let z0 = if z0_ohm > 0.0 { z0_ohm } else { @nec2.DEFAULT_Z0_OHM }
  match @nec2.simulate_nec(deck, z0_ohm=z0) {
    Err(e) => error_envelope(e)
    Ok(sim) =>
      if mode == "polar" {
        {
          "ok": ToJson::to_json(true),
          "schema": ToJson::to_json(SCHEMA_V1),
          "mode": ToJson::to_json("polar"),
          "svg": ToJson::to_json(@nec2.render_polar_pattern_svg(sim, title~)),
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

///|
fn render_html_deck(
  deck : @nec2.NecDeck,
  title : String,
  z0_ohm : Double,
) -> Json {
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
            "canonical_sha256_hex": ToJson::to_json(cert.canonical_sha256_hex),
            "html": ToJson::to_json(
              @nec2.render_report_html(deck, sim, cert, title~),
            ),
          }
      }
  }
}

///|
fn near_field_deck(
  deck : @nec2.NecDeck,
  freq_mhz : Double,
  x : Double,
  y : Double,
  z : Double,
  use_point : Bool,
) -> Json {
  let freqs = deck.frequency.frequencies_mhz()
  let target_f = if freq_mhz > 0.0 {
    freq_mhz
  } else {
    freqs[freqs.length() / 2]
  }
  let pts : Array[@nec2.Vec3] = if use_point {
    [@nec2.vec3(x, y, z)]
  } else {
    []
  }
  match @nec2.compute_near_field(deck, target_f, points=pts) {
    Err(e) => error_envelope(e)
    Ok(nf) =>
      {
        "ok": ToJson::to_json(true),
        "schema": ToJson::to_json(SCHEMA_V1),
        "near_field": ToJson::to_json(nf),
      }
  }
}

///|
fn rcs_deck(
  deck : @nec2.NecDeck,
  freq_mhz : Double,
  theta_deg : Double,
  phi_deg : Double,
  eta_deg : Double,
  override_angles : Bool,
) -> Json {
  let freqs = deck.frequency.frequencies_mhz()
  let target_f = if freq_mhz > 0.0 {
    freq_mhz
  } else {
    freqs[freqs.length() / 2]
  }
  let res = if override_angles {
    @nec2.solve_plane_wave_rcs(
      deck,
      target_f,
      theta_inc_deg=theta_deg,
      phi_inc_deg=phi_deg,
      eta_deg~,
    )
  } else {
    @nec2.solve_plane_wave_rcs(deck, target_f)
  }
  match res {
    Err(e) => error_envelope(e)
    Ok(rcs) =>
      {
        "ok": ToJson::to_json(true),
        "schema": ToJson::to_json(SCHEMA_V1),
        "rcs": ToJson::to_json(rcs),
      }
  }
}

///|
/// Inspect a `.nec` text deck.
#export_name("inspect_json")
pub fn inspect_json(text : String) -> String {
  match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => inspect_deck(deck).stringify()
  }
}

///|
/// Inspect a raw `.nec` byte buffer (UTF-8 / UTF-8 BOM / UTF-16 LE BOM / UTF-16 BE BOM) via pure MoonBit.
#export_name("inspect_bytes_json")
pub fn inspect_bytes_json(data : Bytes) -> String {
  match @nec2.parse_nec_bytes(data) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => inspect_deck(deck).stringify()
  }
}

///|
/// Solve a `.nec` deck at a single frequency.
#export_name("solve_json")
pub fn solve_json(text : String, freq_mhz : Double, z0_ohm : Double) -> String {
  match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => solve_deck(deck, freq_mhz, z0_ohm).stringify()
  }
}

///|
/// Solve a raw `.nec` byte buffer (UTF-8 / UTF-16 LE/BE BOM) at a single frequency.
#export_name("solve_bytes_json")
pub fn solve_bytes_json(
  data : Bytes,
  freq_mhz : Double,
  z0_ohm : Double,
) -> String {
  match @nec2.parse_nec_bytes(data) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => solve_deck(deck, freq_mhz, z0_ohm).stringify()
  }
}

///|
/// Execute the full multi-frequency sweep declared in `FR`.
#export_name("sweep_json")
pub fn sweep_json(text : String, z0_ohm : Double) -> String {
  match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => sweep_deck(deck, z0_ohm).stringify()
  }
}

///|
/// Execute the full multi-frequency sweep from raw `.nec` bytes.
#export_name("sweep_bytes_json")
pub fn sweep_bytes_json(data : Bytes, z0_ohm : Double) -> String {
  match @nec2.parse_nec_bytes(data) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => sweep_deck(deck, z0_ohm).stringify()
  }
}

///|
/// Solve and return the 3D far-field radiation pattern grid and E/H-plane polar cuts.
#export_name("pattern_json")
pub fn pattern_json(text : String, freq_mhz : Double) -> String {
  match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => pattern_deck(deck, freq_mhz).stringify()
  }
}

///|
/// Solve and return the 3D far-field radiation pattern grid from raw `.nec` bytes.
#export_name("pattern_bytes_json")
pub fn pattern_bytes_json(data : Bytes, freq_mhz : Double) -> String {
  match @nec2.parse_nec_bytes(data) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => pattern_deck(deck, freq_mhz).stringify()
  }
}

///|
/// Export a Touchstone 1.0 `.s1p` reflection coefficient file.
#export_name("export_s1p_json")
pub fn export_s1p_json(text : String, z0_ohm : Double) -> String {
  match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => export_s1p_deck(deck, z0_ohm).stringify()
  }
}

///|
/// Export a Touchstone 1.0 `.s1p` file from raw `.nec` bytes.
#export_name("export_s1p_bytes_json")
pub fn export_s1p_bytes_json(data : Bytes, z0_ohm : Double) -> String {
  match @nec2.parse_nec_bytes(data) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => export_s1p_deck(deck, z0_ohm).stringify()
  }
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
  match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) =>
      audit_deck(
        deck, z0_ohm, max_poynting_err, max_residual, max_seg_lambda, max_radius_over_seg,
        min_efficiency,
      ).stringify()
  }
}

///|
/// Run the 8-check Poynting power conservation audit from raw `.nec` bytes.
#export_name("audit_bytes_json")
pub fn audit_bytes_json(
  data : Bytes,
  z0_ohm : Double,
  max_poynting_err : Double,
  max_residual : Double,
  max_seg_lambda : Double,
  max_radius_over_seg : Double,
  min_efficiency : Double,
) -> String {
  match @nec2.parse_nec_bytes(data) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) =>
      audit_deck(
        deck, z0_ohm, max_poynting_err, max_residual, max_seg_lambda, max_radius_over_seg,
        min_efficiency,
      ).stringify()
  }
}

///|
/// Compare two `.nec` antenna designs across their sweeps.
#export_name("diff_json")
pub fn diff_json(
  text_a : String,
  text_b : String,
  z0_ohm : Double,
  max_z_rel_tol : Double,
  max_vswr_tol : Double,
  max_gain_tol_db : Double,
) -> String {
  match @nec2.parse_nec(text_a) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck_a) =>
      match @nec2.parse_nec(text_b) {
        Err(e) => error_envelope(e).stringify()
        Ok(deck_b) =>
          diff_decks(
            deck_a, deck_b, z0_ohm, max_z_rel_tol, max_vswr_tol, max_gain_tol_db,
          ).stringify()
      }
  }
}

///|
/// Compare two raw `.nec` byte buffers (UTF-8 / UTF-16 LE/BE BOM) across their sweeps.
#export_name("diff_bytes_json")
pub fn diff_bytes_json(
  data_a : Bytes,
  data_b : Bytes,
  z0_ohm : Double,
  max_z_rel_tol : Double,
  max_vswr_tol : Double,
  max_gain_tol_db : Double,
) -> String {
  match @nec2.parse_nec_bytes(data_a) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck_a) =>
      match @nec2.parse_nec_bytes(data_b) {
        Err(e) => error_envelope(e).stringify()
        Ok(deck_b) =>
          diff_decks(
            deck_a, deck_b, z0_ohm, max_z_rel_tol, max_vswr_tol, max_gain_tol_db,
          ).stringify()
      }
  }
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
  match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => render_svg_deck(deck, mode, title, z0_ohm).stringify()
  }
}

///|
/// Render an offline SVG chart from raw `.nec` bytes.
#export_name("render_svg_bytes_json")
pub fn render_svg_bytes_json(
  data : Bytes,
  mode : String,
  title : String,
  z0_ohm : Double,
) -> String {
  match @nec2.parse_nec_bytes(data) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => render_svg_deck(deck, mode, title, z0_ohm).stringify()
  }
}

///|
/// Render a self-contained offline HTML5 Antenna Engineering Datasheet.
#export_name("render_html_json")
pub fn render_html_json(
  text : String,
  title : String,
  z0_ohm : Double,
) -> String {
  match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => render_html_deck(deck, title, z0_ohm).stringify()
  }
}

///|
/// Render a self-contained offline HTML5 Datasheet from raw `.nec` bytes.
#export_name("render_html_bytes_json")
pub fn render_html_bytes_json(
  data : Bytes,
  title : String,
  z0_ohm : Double,
) -> String {
  match @nec2.parse_nec_bytes(data) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => render_html_deck(deck, title, z0_ohm).stringify()
  }
}

///|
/// Solve 2-port mutual admittance `[Y]`, mutual impedance `[Z]`, and scattering `[S]`.
#export_name("two_port_json")
pub fn two_port_json(text : String, z0_ohm : Double) -> String {
  match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => two_port_deck(deck, z0_ohm).stringify()
  }
}

///|
/// Solve 2-port mutual network parameters from raw `.nec` bytes.
#export_name("two_port_bytes_json")
pub fn two_port_bytes_json(data : Bytes, z0_ohm : Double) -> String {
  match @nec2.parse_nec_bytes(data) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => two_port_deck(deck, z0_ohm).stringify()
  }
}

///|
/// Export a Touchstone 1.0 `.s2p` 2-port file.
#export_name("export_s2p_json")
pub fn export_s2p_json(text : String, z0_ohm : Double) -> String {
  match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => export_s2p_deck(deck, z0_ohm).stringify()
  }
}

///|
/// Export a Touchstone 1.0 `.s2p` file from raw `.nec` bytes.
#export_name("export_s2p_bytes_json")
pub fn export_s2p_bytes_json(data : Bytes, z0_ohm : Double) -> String {
  match @nec2.parse_nec_bytes(data) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => export_s2p_deck(deck, z0_ohm).stringify()
  }
}

///|
/// Solve general N-port mutual `[Y]`/`[Z]`/`[S]` network matrices across the sweep.
#export_name("multi_port_json")
pub fn multi_port_json(text : String, z0_ohm : Double) -> String {
  match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => multi_port_deck(deck, z0_ohm).stringify()
  }
}

///|
/// Solve general N-port mutual `[Y]`/`[Z]`/`[S]` matrices from raw `.nec` bytes.
#export_name("multi_port_bytes_json")
pub fn multi_port_bytes_json(data : Bytes, z0_ohm : Double) -> String {
  match @nec2.parse_nec_bytes(data) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => multi_port_deck(deck, z0_ohm).stringify()
  }
}

///|
/// Export a Touchstone 1.0 `.sNp` multi-port scattering file.
#export_name("export_snp_json")
pub fn export_snp_json(text : String, z0_ohm : Double) -> String {
  match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => export_snp_deck(deck, z0_ohm).stringify()
  }
}

///|
/// Export a Touchstone 1.0 `.sNp` multi-port file from raw `.nec` bytes.
#export_name("export_snp_bytes_json")
pub fn export_snp_bytes_json(data : Bytes, z0_ohm : Double) -> String {
  match @nec2.parse_nec_bytes(data) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => export_snp_deck(deck, z0_ohm).stringify()
  }
}

///|
/// Compute 3D near electric (`E`), magnetic (`H`), and Poynting (`S`) fields.
#export_name("near_field_json")
pub fn near_field_json(
  text : String,
  freq_mhz : Double,
  x : Double,
  y : Double,
  z : Double,
  use_point : Bool,
) -> String {
  match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => near_field_deck(deck, freq_mhz, x, y, z, use_point).stringify()
  }
}

///|
/// Compute 3D near fields from raw `.nec` bytes.
#export_name("near_field_bytes_json")
pub fn near_field_bytes_json(
  data : Bytes,
  freq_mhz : Double,
  x : Double,
  y : Double,
  z : Double,
  use_point : Bool,
) -> String {
  match @nec2.parse_nec_bytes(data) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) => near_field_deck(deck, freq_mhz, x, y, z, use_point).stringify()
  }
}

///|
/// Compute linearly polarized incident plane-wave scattering & Radar Cross Section (RCS).
#export_name("rcs_json")
pub fn rcs_json(
  text : String,
  freq_mhz : Double,
  theta_deg : Double,
  phi_deg : Double,
  eta_deg : Double,
  override_angles : Bool,
) -> String {
  match @nec2.parse_nec(text) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) =>
      rcs_deck(deck, freq_mhz, theta_deg, phi_deg, eta_deg, override_angles).stringify()
  }
}

///|
/// Compute plane-wave scattering & RCS from raw `.nec` bytes.
#export_name("rcs_bytes_json")
pub fn rcs_bytes_json(
  data : Bytes,
  freq_mhz : Double,
  theta_deg : Double,
  phi_deg : Double,
  eta_deg : Double,
  override_angles : Bool,
) -> String {
  match @nec2.parse_nec_bytes(data) {
    Err(e) => error_envelope(e).stringify()
    Ok(deck) =>
      rcs_deck(deck, freq_mhz, theta_deg, phi_deg, eta_deg, override_angles).stringify()
  }
}
