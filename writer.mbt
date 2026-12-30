///|
fn fmt_num(v : Double) -> String {
  if v == 0.0 {
    "0"
  } else {
    v.to_string()
  }
}

///|
/// Losslessly serialize a `NecDeck` back into canonical NEC-2 ASCII card deck format.
pub fn serialize_nec(deck : NecDeck) -> String {
  let sb = StringBuilder(capacity=512)
  if deck.comments.length() == 0 {
    sb.write_string("CM moonbit-nec2 canonical deck\n")
  } else {
    for c in deck.comments {
      sb.write_string("CM ")
      sb.write_string(c)
      sb.write_char('\n')
    }
  }
  sb.write_string("CE\n")

  for card in deck.geometry_cards {
    match card {
      Gw(w) => {
        sb.write_string("GW ")
        sb.write_string(w.tag.to_string())
        sb.write_char(' ')
        sb.write_string(w.segments.to_string())
        sb.write_char(' ')
        sb.write_string(fmt_num(w.x1))
        sb.write_char(' ')
        sb.write_string(fmt_num(w.y1))
        sb.write_char(' ')
        sb.write_string(fmt_num(w.z1))
        sb.write_char(' ')
        sb.write_string(fmt_num(w.x2))
        sb.write_char(' ')
        sb.write_string(fmt_num(w.y2))
        sb.write_char(' ')
        sb.write_string(fmt_num(w.z2))
        sb.write_char(' ')
        match w.taper {
          None => {
            sb.write_string(fmt_num(w.radius))
            sb.write_char('\n')
          }
          Some(tc) => {
            sb.write_string("0\nGC 0 0 ")
            sb.write_string(fmt_num(tc.length_ratio))
            sb.write_char(' ')
            sb.write_string(fmt_num(tc.radius_start))
            sb.write_char(' ')
            sb.write_string(fmt_num(tc.radius_end))
            sb.write_char('\n')
          }
        }
      }
      Ga(a) => {
        sb.write_string("GA ")
        sb.write_string(a.tag.to_string())
        sb.write_char(' ')
        sb.write_string(a.segments.to_string())
        sb.write_char(' ')
        sb.write_string(fmt_num(a.arc_radius))
        sb.write_char(' ')
        sb.write_string(fmt_num(a.angle1_deg))
        sb.write_char(' ')
        sb.write_string(fmt_num(a.angle2_deg))
        sb.write_char(' ')
        sb.write_string(fmt_num(a.wire_radius))
        sb.write_char('\n')
      }
      Gh(h) => {
        sb.write_string("GH ")
        sb.write_string(h.tag.to_string())
        sb.write_char(' ')
        sb.write_string(h.segments.to_string())
        sb.write_char(' ')
        sb.write_string(fmt_num(h.turn_spacing))
        sb.write_char(' ')
        sb.write_string(fmt_num(h.total_length))
        sb.write_char(' ')
        sb.write_string(fmt_num(h.rx_start))
        sb.write_char(' ')
        sb.write_string(fmt_num(h.ry_start))
        sb.write_char(' ')
        sb.write_string(fmt_num(h.rx_end))
        sb.write_char(' ')
        sb.write_string(fmt_num(h.ry_end))
        sb.write_char(' ')
        sb.write_string(fmt_num(h.wire_radius))
        sb.write_char('\n')
      }
      Gm(m) => {
        sb.write_string("GM ")
        sb.write_string(m.tag_increment.to_string())
        sb.write_char(' ')
        sb.write_string(m.num_new.to_string())
        sb.write_char(' ')
        sb.write_string(fmt_num(m.rot_x_deg))
        sb.write_char(' ')
        sb.write_string(fmt_num(m.rot_y_deg))
        sb.write_char(' ')
        sb.write_string(fmt_num(m.rot_z_deg))
        sb.write_char(' ')
        sb.write_string(fmt_num(m.dx))
        sb.write_char(' ')
        sb.write_string(fmt_num(m.dy))
        sb.write_char(' ')
        sb.write_string(fmt_num(m.dz))
        sb.write_char(' ')
        sb.write_string(m.start_tag.to_string())
        sb.write_char('\n')
      }
      Gr(g) => {
        sb.write_string("GR ")
        sb.write_string(g.tag_increment.to_string())
        sb.write_char(' ')
        sb.write_string(g.num_copies.to_string())
        sb.write_char('\n')
      }
      Gx(x) => {
        let code = (if x.reflect_x { 100 } else { 0 }) +
          (if x.reflect_y { 10 } else { 0 }) +
          (if x.reflect_z { 1 } else { 0 })
        sb.write_string("GX ")
        sb.write_string(x.tag_increment.to_string())
        sb.write_char(' ')
        if code < 10 {
          sb.write_string("00")
        } else if code < 100 {
          sb.write_char('0')
        }
        sb.write_string(code.to_string())
        sb.write_char('\n')
      }
      Gs(s) => {
        sb.write_string("GS 0 0 ")
        sb.write_string(fmt_num(s.factor))
        sb.write_char('\n')
      }
    }
  }

  sb.write_string("GE ")
  sb.write_string(deck.ge_flag.code().to_string())
  sb.write_char('\n')

  for ld in deck.loads {
    match ld.kind {
      ClearLoads => sb.write_string("LD -1\n")
      SeriesRlc(r, l, c) => {
        sb.write_string("LD 0 ")
        sb.write_string(ld.tag.to_string())
        sb.write_char(' ')
        sb.write_string(ld.seg_start.to_string())
        sb.write_char(' ')
        sb.write_string(ld.seg_end.to_string())
        sb.write_char(' ')
        sb.write_string(fmt_num(r))
        sb.write_char(' ')
        sb.write_string(fmt_num(l))
        sb.write_char(' ')
        sb.write_string(fmt_num(c))
        sb.write_char('\n')
      }
      ParallelRlc(r, l, c) => {
        sb.write_string("LD 1 ")
        sb.write_string(ld.tag.to_string())
        sb.write_char(' ')
        sb.write_string(ld.seg_start.to_string())
        sb.write_char(' ')
        sb.write_string(ld.seg_end.to_string())
        sb.write_char(' ')
        sb.write_string(fmt_num(r))
        sb.write_char(' ')
        sb.write_string(fmt_num(l))
        sb.write_char(' ')
        sb.write_string(fmt_num(c))
        sb.write_char('\n')
      }
      SeriesRlcPerMeter(r, l, c) => {
        sb.write_string("LD 2 ")
        sb.write_string(ld.tag.to_string())
        sb.write_char(' ')
        sb.write_string(ld.seg_start.to_string())
        sb.write_char(' ')
        sb.write_string(ld.seg_end.to_string())
        sb.write_char(' ')
        sb.write_string(fmt_num(r))
        sb.write_char(' ')
        sb.write_string(fmt_num(l))
        sb.write_char(' ')
        sb.write_string(fmt_num(c))
        sb.write_char('\n')
      }
      ParallelRlcPerMeter(r, l, c) => {
        sb.write_string("LD 3 ")
        sb.write_string(ld.tag.to_string())
        sb.write_char(' ')
        sb.write_string(ld.seg_start.to_string())
        sb.write_char(' ')
        sb.write_string(ld.seg_end.to_string())
        sb.write_char(' ')
        sb.write_string(fmt_num(r))
        sb.write_char(' ')
        sb.write_string(fmt_num(l))
        sb.write_char(' ')
        sb.write_string(fmt_num(c))
        sb.write_char('\n')
      }
      ComplexImpedance(r, x) => {
        sb.write_string("LD 4 ")
        sb.write_string(ld.tag.to_string())
        sb.write_char(' ')
        sb.write_string(ld.seg_start.to_string())
        sb.write_char(' ')
        sb.write_string(ld.seg_end.to_string())
        sb.write_char(' ')
        sb.write_string(fmt_num(r))
        sb.write_char(' ')
        sb.write_string(fmt_num(x))
        sb.write_char('\n')
      }
      WireConductivity(sigma) => {
        sb.write_string("LD 5 ")
        sb.write_string(ld.tag.to_string())
        sb.write_char(' ')
        sb.write_string(ld.seg_start.to_string())
        sb.write_char(' ')
        sb.write_string(ld.seg_end.to_string())
        sb.write_char(' ')
        sb.write_string(fmt_num(sigma))
        sb.write_char('\n')
      }
    }
  }

  match deck.ground {
    FreeSpace => sb.write_string("GN -1\n")
    PerfectGround => sb.write_string("GN 1\n")
  }

  for nt in deck.networks {
    sb.write_string("NT ")
    sb.write_string(nt.tag1.to_string())
    sb.write_char(' ')
    sb.write_string(nt.seg1.to_string())
    sb.write_char(' ')
    sb.write_string(nt.tag2.to_string())
    sb.write_char(' ')
    sb.write_string(nt.seg2.to_string())
    sb.write_char(' ')
    sb.write_string(fmt_num(nt.y11_re))
    sb.write_char(' ')
    sb.write_string(fmt_num(nt.y11_im))
    sb.write_char(' ')
    sb.write_string(fmt_num(nt.y12_re))
    sb.write_char(' ')
    sb.write_string(fmt_num(nt.y12_im))
    sb.write_char(' ')
    sb.write_string(fmt_num(nt.y22_re))
    sb.write_char(' ')
    sb.write_string(fmt_num(nt.y22_im))
    sb.write_char('\n')
  }

  for tl in deck.transmission_lines {
    sb.write_string("TL ")
    sb.write_string(tl.tag1.to_string())
    sb.write_char(' ')
    sb.write_string(tl.seg1.to_string())
    sb.write_char(' ')
    sb.write_string(tl.tag2.to_string())
    sb.write_char(' ')
    sb.write_string(tl.seg2.to_string())
    sb.write_char(' ')
    sb.write_string(fmt_num(tl.z0_ohm))
    sb.write_char(' ')
    sb.write_string(fmt_num(tl.length_m))
    sb.write_char(' ')
    sb.write_string(fmt_num(tl.y1_re))
    sb.write_char(' ')
    sb.write_string(fmt_num(tl.y1_im))
    sb.write_char(' ')
    sb.write_string(fmt_num(tl.y2_re))
    sb.write_char(' ')
    sb.write_string(fmt_num(tl.y2_im))
    sb.write_char('\n')
  }

  for ex in deck.excitations {
    sb.write_string("EX 0 ")
    sb.write_string(ex.tag.to_string())
    sb.write_char(' ')
    sb.write_string(ex.segment.to_string())
    sb.write_string(" 0 ")
    sb.write_string(fmt_num(ex.voltage_re))
    sb.write_char(' ')
    sb.write_string(fmt_num(ex.voltage_im))
    sb.write_char('\n')
  }

  match deck.plane_wave {
    Some(pw) => {
      sb.write_string("EX 1 1 1 0 ")
      sb.write_string(fmt_num(pw.theta_deg))
      sb.write_char(' ')
      sb.write_string(fmt_num(pw.phi_deg))
      sb.write_char(' ')
      sb.write_string(fmt_num(pw.eta_deg))
      sb.write_char('\n')
    }
    None => ()
  }

  let fr_mode = match deck.frequency.mode {
    Linear => "0"
    Multiplicative => "1"
  }
  sb.write_string("FR ")
  sb.write_string(fr_mode)
  sb.write_char(' ')
  sb.write_string(deck.frequency.count.to_string())
  sb.write_string(" 0 0 ")
  sb.write_string(fmt_num(deck.frequency.start_mhz))
  sb.write_char(' ')
  sb.write_string(fmt_num(deck.frequency.step))
  sb.write_char('\n')

  for nf in deck.near_fields {
    sb.write_string(if nf.is_magnetic { "NH " } else { "NE " })
    sb.write_string(nf.coord_type.to_string())
    sb.write_char(' ')
    sb.write_string(nf.nx.to_string())
    sb.write_char(' ')
    sb.write_string(nf.ny.to_string())
    sb.write_char(' ')
    sb.write_string(nf.nz.to_string())
    sb.write_char(' ')
    sb.write_string(fmt_num(nf.x0))
    sb.write_char(' ')
    sb.write_string(fmt_num(nf.y0))
    sb.write_char(' ')
    sb.write_string(fmt_num(nf.z0))
    sb.write_char(' ')
    sb.write_string(fmt_num(nf.dx))
    sb.write_char(' ')
    sb.write_string(fmt_num(nf.dy))
    sb.write_char(' ')
    sb.write_string(fmt_num(nf.dz))
    sb.write_char('\n')
  }

  match deck.pattern {
    Some(rp) => {
      sb.write_string("RP 0 ")
      sb.write_string(rp.n_theta.to_string())
      sb.write_char(' ')
      sb.write_string(rp.n_phi.to_string())
      sb.write_char(' ')
      sb.write_string(rp.xnda.to_string())
      sb.write_char(' ')
      sb.write_string(fmt_num(rp.theta_start_deg))
      sb.write_char(' ')
      sb.write_string(fmt_num(rp.phi_start_deg))
      sb.write_char(' ')
      sb.write_string(fmt_num(rp.theta_step_deg))
      sb.write_char(' ')
      sb.write_string(fmt_num(rp.phi_step_deg))
      sb.write_char('\n')
    }
    None => ()
  }

  sb.write_string("EN\n")
  sb.to_string()
}

///|
/// Export a solved antenna frequency sweep as an industry-standard Touchstone 1.0 `.s1p`
/// file (`# MHZ S RI R <z0>`), directly interoperable with RF S-parameter parsers.
pub fn export_touchstone_s1p(
  sim : NecSimulationResult,
  z0_ohm~ : Double = DEFAULT_Z0_OHM,
) -> String {
  let z0 = if z0_ohm > 0.0 { z0_ohm } else { DEFAULT_Z0_OHM }
  let z0c = c_new(z0, 0.0)
  let sb = StringBuilder(capacity=512)
  sb.write_string(
    "! Touchstone 1.0 S1P exported by moonbit-nec2 (zuixing0369/nec2@0.3.2)\n",
  )
  sb.write_string("! Antenna: ")
  sb.write_string(sim.deck_title)
  sb.write_char('\n')
  sb.write_string("! Canonical Deck SHA-256: ")
  sb.write_string(sim.canonical_sha256_hex)
  sb.write_char('\n')
  sb.write_string("# MHZ S RI R ")
  sb.write_string(fmt_num(z0))
  sb.write_char('\n')
  for sol in sim.solutions {
    let zin = sol.primary_feed.z_in
    let gamma = c_div(c_sub(zin, z0c), c_add(zin, z0c))
    sb.write_string(fmt_num(sol.freq_mhz))
    sb.write_char(' ')
    sb.write_string(fmt_num(gamma.re))
    sb.write_char(' ')
    sb.write_string(fmt_num(gamma.im))
    sb.write_char('\n')
  }
  sb.to_string()
}

///|
/// Export a solved 2-port coupled antenna network sweep as an industry-standard
/// Touchstone 1.0 `.s2p` file (`# MHZ S RI R <z0>`, columns `f S11 S21 S12 S22`),
/// directly interoperable with MoonBit RF Touchstone parsers.
pub fn export_touchstone_s2p(net : TwoPortNetworkResult) -> String {
  let sb = StringBuilder(capacity=768)
  sb.write_string(
    "! Touchstone 1.0 S2P exported by moonbit-nec2 (zuixing0369/nec2@0.3.2)\n",
  )
  sb.write_string("! Antenna: ")
  sb.write_string(net.deck_title)
  sb.write_char('\n')
  sb.write_string("! Port 1: tag ")
  sb.write_string(net.port1_tag.to_string())
  sb.write_string(" seg ")
  sb.write_string(net.port1_segment.to_string())
  sb.write_string(" | Port 2: tag ")
  sb.write_string(net.port2_tag.to_string())
  sb.write_string(" seg ")
  sb.write_string(net.port2_segment.to_string())
  sb.write_char('\n')
  sb.write_string("! Canonical Deck SHA-256: ")
  sb.write_string(net.canonical_sha256_hex)
  sb.write_char('\n')
  sb.write_string("# MHZ S RI R ")
  sb.write_string(fmt_num(net.z0_ohm))
  sb.write_char('\n')
  for pt in net.points {
    sb.write_string(fmt_num(pt.freq_mhz))
    sb.write_char(' ')
    sb.write_string(fmt_num(pt.s11.re))
    sb.write_char(' ')
    sb.write_string(fmt_num(pt.s11.im))
    sb.write_char(' ')
    sb.write_string(fmt_num(pt.s21.re))
    sb.write_char(' ')
    sb.write_string(fmt_num(pt.s21.im))
    sb.write_char(' ')
    sb.write_string(fmt_num(pt.s12.re))
    sb.write_char(' ')
    sb.write_string(fmt_num(pt.s12.im))
    sb.write_char(' ')
    sb.write_string(fmt_num(pt.s22.re))
    sb.write_char(' ')
    sb.write_string(fmt_num(pt.s22.im))
    sb.write_char('\n')
  }
  sb.to_string()
}

///|
/// Export a general N-port coupled antenna network sweep as an industry-standard
/// Touchstone 1.0 `.sNp` file (`# MHZ S RI R <z0>`).
/// - For `N = 1`: `f S11.re S11.im`
/// - For `N = 2`: standard 9-column `f S11 S21 S12 S22` ordering
/// - For `N >= 3`: standard row-major Touchstone 1.0 matrix rows (up to 4 complex pairs per line)
pub fn export_touchstone_snp(net : MultiPortNetworkResult) -> String {
  let m = net.ports.length()
  let sb = StringBuilder(capacity=1024)
  sb.write_string("! Touchstone 1.0 S")
  sb.write_string(m.to_string())
  sb.write_string("P exported by moonbit-nec2 (zuixing0369/nec2@0.3.2)\n")
  sb.write_string("! Antenna: ")
  sb.write_string(net.deck_title)
  sb.write_char('\n')
  sb.write_string("! Ports (")
  sb.write_string(m.to_string())
  sb.write_string("):")
  for idx, p in net.ports {
    sb.write_string(" P")
    sb.write_string((idx + 1).to_string())
    sb.write_string("=tag ")
    sb.write_string(p.tag.to_string())
    sb.write_string("/seg ")
    sb.write_string(p.segment_in_tag.to_string())
  }
  sb.write_char('\n')
  sb.write_string("! Canonical Deck SHA-256: ")
  sb.write_string(net.canonical_sha256_hex)
  sb.write_char('\n')
  sb.write_string("# MHZ S RI R ")
  sb.write_string(fmt_num(net.z0_ohm))
  sb.write_char('\n')
  for pt in net.points {
    let n = pt.num_ports
    if n == 2 {
      let s11 = pt.s_matrix[0]
      let s12 = pt.s_matrix[1]
      let s21 = pt.s_matrix[2]
      let s22 = pt.s_matrix[3]
      sb.write_string(fmt_num(pt.freq_mhz))
      sb.write_char(' ')
      sb.write_string(fmt_num(s11.re))
      sb.write_char(' ')
      sb.write_string(fmt_num(s11.im))
      sb.write_char(' ')
      sb.write_string(fmt_num(s21.re))
      sb.write_char(' ')
      sb.write_string(fmt_num(s21.im))
      sb.write_char(' ')
      sb.write_string(fmt_num(s12.re))
      sb.write_char(' ')
      sb.write_string(fmt_num(s12.im))
      sb.write_char(' ')
      sb.write_string(fmt_num(s22.re))
      sb.write_char(' ')
      sb.write_string(fmt_num(s22.im))
      sb.write_char('\n')
    } else {
      let mut row = 0
      while row < n {
        if row == 0 {
          sb.write_string(fmt_num(pt.freq_mhz))
        } else {
          sb.write_string("  ")
        }
        let mut col = 0
        while col < n {
          if col > 0 && col % 4 == 0 {
            sb.write_string("\n  ")
          }
          let s = pt.s_matrix[row * n + col]
          sb.write_char(' ')
          sb.write_string(fmt_num(s.re))
          sb.write_char(' ')
          sb.write_string(fmt_num(s.im))
          col = col + 1
        }
        sb.write_char('\n')
        row = row + 1
      }
    }
  }
  sb.to_string()
}
