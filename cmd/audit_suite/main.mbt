///|
fn main {
  let fixtures : Array[(String, @nec2.NecDeck)] = [
    ("dipole_halfwave", @nec2.fixture_halfwave_dipole()),
    ("monopole_pec", @nec2.fixture_quarterwave_monopole()),
    ("yagi_3el", @nec2.fixture_yagi_3el()),
    ("dipole_loaded_copper", @nec2.fixture_loaded_copper_dipole()),
    ("dipole_scaled_cm", @nec2.fixture_dipole_scaled_cm()),
    ("dipole_scaled_inches", @nec2.fixture_dipole_scaled_inches()),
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
              "canonical_sha256_hex": ToJson::to_json(cert.canonical_sha256_hex),
            }
            println(row.stringify())
          }
        }
    }
  }
}
