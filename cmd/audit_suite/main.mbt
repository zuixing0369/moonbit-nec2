///|
fn main {
  let fixtures : Array[(String, @nec2.NecDeck)] = [
    ("dipole_halfwave", @nec2.fixture_halfwave_dipole()),
    ("monopole_pec", @nec2.fixture_quarterwave_monopole()),
    ("yagi_3el", @nec2.fixture_yagi_3el()),
    ("dipole_loaded_copper", @nec2.fixture_loaded_copper_dipole()),
    ("dipole_scaled_cm", @nec2.fixture_dipole_scaled_cm()),
    ("dipole_scaled_inches", @nec2.fixture_dipole_scaled_inches()),
    ("phased_array_2el", @nec2.fixture_phased_array_2el()),
    ("ground_plane_4radial", @nec2.fixture_ground_plane_4radial()),
    ("phased_array_3el", @nec2.fixture_phased_array_3el()),
    ("lpda_3el_tl", @nec2.fixture_lpda_3el_tl()),
  ]
  for pair in fixtures {
    let name = pair.0
    let deck = pair.1
    match @nec2.simulate_nec(deck) {
      Err(e) =>
        println(
          "{\"fixture\":\"" + name + "\",\"error\":\"" + e.message() + "\"}",
        )
      Ok(sim) =>
        match @nec2.audit_simulation(sim) {
          Err(e) =>
            println(
              "{\"fixture\":\"" + name + "\",\"error\":\"" + e.message() + "\"}",
            )
          Ok(cert) => {
            let rep = sim.solutions[sim.solutions.length() / 2]
            let two_port_json : Json = if deck.excitations.length() == 2 {
              match @nec2.solve_two_port_network(deck) {
                Ok(net) => {
                  let tp = net.points[net.points.length() / 2]
                  {
                    "z11": ToJson::to_json(tp.z11),
                    "z12": ToJson::to_json(tp.z12),
                    "z21": ToJson::to_json(tp.z21),
                    "z22": ToJson::to_json(tp.z22),
                    "s11": ToJson::to_json(tp.s11),
                    "s12": ToJson::to_json(tp.s12),
                    "s21": ToJson::to_json(tp.s21),
                    "s22": ToJson::to_json(tp.s22),
                    "max_z_reciprocity_err": ToJson::to_json(
                      net.max_z_reciprocity_err,
                    ),
                    "max_s_reciprocity_err": ToJson::to_json(
                      net.max_s_reciprocity_err,
                    ),
                    "is_passive": ToJson::to_json(net.is_passive),
                  }
                }
                Err(e) => { "error": ToJson::to_json(e.message()) }
              }
            } else {
              Json::null()
            }
            let multi_port_json : Json = if deck.excitations.length() >= 3 {
              match @nec2.solve_multi_port_network(deck) {
                Ok(net) => {
                  let mp = net.points[net.points.length() / 2]
                  {
                    "num_ports": ToJson::to_json(mp.num_ports),
                    "z_matrix": ToJson::to_json(mp.z_matrix),
                    "s_matrix": ToJson::to_json(mp.s_matrix),
                    "max_z_reciprocity_err": ToJson::to_json(
                      net.max_z_reciprocity_err,
                    ),
                    "max_s_reciprocity_err": ToJson::to_json(
                      net.max_s_reciprocity_err,
                    ),
                    "is_passive": ToJson::to_json(net.is_passive),
                  }
                }
                Err(e) => { "error": ToJson::to_json(e.message()) }
              }
            } else {
              Json::null()
            }
            let near_field_json : Json = if deck.near_fields.length() > 0 {
              match @nec2.compute_near_field(deck, rep.freq_mhz) {
                Ok(nf) => ToJson::to_json(nf)
                Err(e) => { "error": ToJson::to_json(e.message()) }
              }
            } else {
              Json::null()
            }
            let rcs_json : Json = if name == "dipole_halfwave" {
              match @nec2.solve_plane_wave_rcs(deck, rep.freq_mhz) {
                Ok(r) => ToJson::to_json(r)
                Err(e) => { "error": ToJson::to_json(e.message()) }
              }
            } else {
              Json::null()
            }
            let row : Json = {
              "fixture": ToJson::to_json(name),
              "certified": ToJson::to_json(cert.certified),
              "freq_mhz": ToJson::to_json(rep.freq_mhz),
              "r_in_ohm": ToJson::to_json(rep.primary_feed.r_in_ohm),
              "x_in_ohm": ToJson::to_json(rep.primary_feed.x_in_ohm),
              "vswr": ToJson::to_json(rep.primary_feed.vswr),
              "directivity_dbi": ToJson::to_json(
                rep.pattern.max_directivity_dbi,
              ),
              "gain_dbi": ToJson::to_json(rep.pattern.max_gain_dbi),
              "fb_db": ToJson::to_json(rep.pattern.front_to_back_db),
              "hpbw_e_deg": ToJson::to_json(rep.pattern.hpbw_e_deg),
              "hpbw_h_deg": ToJson::to_json(rep.pattern.hpbw_h_deg),
              "efficiency": ToJson::to_json(rep.radiation_efficiency),
              "poynting_rel_error": ToJson::to_json(cert.poynting_rel_error),
              "linear_residual_rel": ToJson::to_json(cert.linear_residual_rel),
              "matrix_symmetry_err": ToJson::to_json(cert.matrix_symmetry_err),
              "canonical_sha256_hex": ToJson::to_json(cert.canonical_sha256_hex),
              "two_port": two_port_json,
              "multi_port": multi_port_json,
              "near_field": near_field_json,
              "rcs": rcs_json,
            }
            println(row.stringify())
          }
        }
    }
  }
}
