///|
fn main {
  let deck = @nec2.fixture_yagi_3el()
  match @nec2.simulate_nec(deck) {
    Err(e) => println("<!-- error: " + e.message() + " -->")
    Ok(sim) =>
      match @nec2.audit_simulation(sim) {
        Err(e) => println("<!-- audit error: " + e.message() + " -->")
        Ok(cert) => println(@nec2.render_report_html(deck, sim, cert))
      }
  }
}
