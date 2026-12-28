///|
fn main {
  match @nec2.simulate_nec(@nec2.fixture_yagi_3el()) {
    Err(e) => println("<!-- error: " + e.message() + " -->")
    Ok(sim) => println(@nec2.render_polar_pattern_svg(sim))
  }
}
