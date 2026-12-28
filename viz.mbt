///|
fn xml_escape(s : String) -> String {
  let sb = StringBuilder(capacity=s.length() + 16)
  let mut i = 0
  while i < s.length() {
    let c = s[i].to_int()
    if c == 38 {
      sb.write_string("&amp;")
    } else if c == 60 {
      sb.write_string("&lt;")
    } else if c == 62 {
      sb.write_string("&gt;")
    } else if c == 34 {
      sb.write_string("&quot;")
    } else if c == 39 {
      sb.write_string("&#39;")
    } else {
      sb.write_char(c.unsafe_to_char())
    }
    i = i + 1
  }
  sb.to_string()
}

///|
fn fmt_fixed(v : Double, decimals : Int32) -> String {
  if v.is_nan() {
    return "NaN"
  }
  if v.is_inf() {
    return if v < 0.0 { "-Inf" } else { "Inf" }
  }
  let mut factor = 1.0
  let mut d = 0
  while d < decimals {
    factor = factor * 10.0
    d = d + 1
  }
  let scaled = (v * factor).round()
  let neg = scaled < 0.0
  let abs_scaled = scaled.abs()
  let int_part = (abs_scaled / factor).floor().to_int64()
  let frac_part = (abs_scaled - int_part.to_double() * factor)
    .round()
    .to_int64()
  let sb = StringBuilder(capacity=20)
  if neg && (int_part != 0L || frac_part != 0L) {
    sb.write_char('-')
  }
  sb.write_string(int_part.to_string())
  if decimals > 0 {
    sb.write_char('.')
    let frac_str = frac_part.to_string()
    let mut pad = decimals - frac_str.length()
    while pad > 0 {
      sb.write_char('0')
      pad = pad - 1
    }
    sb.write_string(frac_str)
  }
  sb.to_string()
}

///|
fn pick_center_solution(sim : NecSimulationResult) -> FrequencySolution {
  sim.solutions[sim.solutions.length() / 2]
}

///|
fn write_polar_panel(
  sb : StringBuilder,
  cx : Double,
  cy : Double,
  radius : Double,
  panel_title : String,
  stroke_color : String,
  fill_color : String,
  cut : Array[(Double, Double)],
  max_gain_dbi : Double,
  hpbw_deg : Double,
) -> Unit {
  sb.write_string("<text x=\"")
  sb.write_string(fmt_fixed(cx, 1))
  sb.write_string(
    "\" y=\"62\" text-anchor=\"middle\" font-size=\"14\" font-weight=\"700\" fill=\"#e2e8f0\">",
  )
  sb.write_string(xml_escape(panel_title))
  sb.write_string("</text>\n")

  // Concentric dB rings: 0, -5, -10, -15, -20, -30 dB (dynamic range 30 dB)
  let db_floor = 30.0
  let rings : Array[Double] = [0.0, 5.0, 10.0, 15.0, 20.0, 25.0]
  for drop in rings {
    let r = radius * (1.0 - drop / db_floor)
    sb.write_string("<circle cx=\"")
    sb.write_string(fmt_fixed(cx, 1))
    sb.write_string("\" cy=\"")
    sb.write_string(fmt_fixed(cy, 1))
    sb.write_string("\" r=\"")
    sb.write_string(fmt_fixed(r, 1))
    sb.write_string(
      "\" fill=\"none\" stroke=\"#334155\" stroke-width=\"1\" stroke-dasharray=\"",
    )
    sb.write_string(if drop == 0.0 { "none" } else { "3,3" })
    sb.write_string("\"/>\n")
    if drop == 0.0 || drop == 10.0 || drop == 20.0 {
      sb.write_string("<text x=\"")
      sb.write_string(fmt_fixed(cx + 4.0, 1))
      sb.write_string("\" y=\"")
      sb.write_string(fmt_fixed(cy - r + 12.0, 1))
      sb.write_string("\" font-size=\"10\" fill=\"#94a3b8\">")
      if drop == 0.0 {
        sb.write_string("0 dB")
      } else {
        sb.write_string("-")
        sb.write_string(fmt_fixed(drop, 0))
        sb.write_string(" dB")
      }
      sb.write_string("</text>\n")
    }
  }

  // Radial spokes every 30 deg
  let mut deg = 0
  while deg < 360 {
    let rad = deg.to_double() * DEG_TO_RAD
    // 0 deg at top (peak direction = +12 o'clock)
    let x2 = cx + radius * @math.sin(rad)
    let y2 = cy - radius * @math.cos(rad)
    sb.write_string("<line x1=\"")
    sb.write_string(fmt_fixed(cx, 1))
    sb.write_string("\" y1=\"")
    sb.write_string(fmt_fixed(cy, 1))
    sb.write_string("\" x2=\"")
    sb.write_string(fmt_fixed(x2, 1))
    sb.write_string("\" y2=\"")
    sb.write_string(fmt_fixed(y2, 1))
    sb.write_string("\" stroke=\"#1e293b\" stroke-width=\"1\"/>\n")
    if deg % 90 == 0 {
      let lx = cx + (radius + 18.0) * @math.sin(rad)
      let ly = cy - (radius + 18.0) * @math.cos(rad) + 4.0
      sb.write_string("<text x=\"")
      sb.write_string(fmt_fixed(lx, 1))
      sb.write_string("\" y=\"")
      sb.write_string(fmt_fixed(ly, 1))
      sb.write_string(
        "\" text-anchor=\"middle\" font-size=\"11\" fill=\"#cbd5e1\">",
      )
      sb.write_string(deg.to_string())
      sb.write_string("&#176;</text>\n")
    }
    deg = deg + 30
  }

  // Pattern polygon
  if cut.length() > 0 {
    sb.write_string("<polygon points=\"")
    for pt in cut {
      let ang = pt.0 * DEG_TO_RAD
      let rel_db = pt.1 - max_gain_dbi
      let clamped = if rel_db < -db_floor {
        -db_floor
      } else if rel_db > 0.0 {
        0.0
      } else {
        rel_db
      }
      let r = radius * (1.0 + clamped / db_floor)
      let px = cx + r * @math.sin(ang)
      let py = cy - r * @math.cos(ang)
      sb.write_string(fmt_fixed(px, 2))
      sb.write_char(',')
      sb.write_string(fmt_fixed(py, 2))
      sb.write_char(' ')
    }
    sb.write_string("\" fill=\"")
    sb.write_string(fill_color)
    sb.write_string("\" fill-opacity=\"0.24\" stroke=\"")
    sb.write_string(stroke_color)
    sb.write_string("\" stroke-width=\"2.4\"/>\n")
  }

  // Footer callout
  sb.write_string("<text x=\"")
  sb.write_string(fmt_fixed(cx, 1))
  sb.write_string(
    "\" y=\"456\" text-anchor=\"middle\" font-size=\"12\" fill=\"#cbd5e1\">HPBW: ",
  )
  sb.write_string(fmt_fixed(hpbw_deg, 1))
  sb.write_string("&#176; | Peak: ")
  sb.write_string(fmt_fixed(max_gain_dbi, 2))
  sb.write_string(" dBi</text>\n")
}

///|
/// Render an offline dual-panel Polar E-Plane & H-Plane Radiation Pattern SVG.
pub fn render_polar_pattern_svg(
  sim : NecSimulationResult,
  title~ : String = "",
) -> String {
  let sol = pick_center_solution(sim)
  let pat = sol.pattern
  let heading = if title.length() > 0 {
    title
  } else {
    sim.deck_title +
    " — Far-Field Polar Pattern (" +
    fmt_fixed(sol.freq_mhz, 2) +
    " MHz)"
  }

  let sb = StringBuilder(capacity=4096)
  sb.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 960 490\" width=\"960\" height=\"490\" font-family=\"ui-sans-serif,system-ui,Segoe UI,sans-serif\">\n",
  )
  sb.write_string(
    "<rect width=\"960\" height=\"490\" rx=\"12\" fill=\"#0f172a\"/>\n",
  )
  sb.write_string(
    "<text x=\"480\" y=\"32\" text-anchor=\"middle\" font-size=\"17\" font-weight=\"700\" fill=\"#f8fafc\">",
  )
  sb.write_string(xml_escape(heading))
  sb.write_string("</text>\n")

  write_polar_panel(
    sb,
    245.0,
    252.0,
    162.0,
    "E-Plane Principal Cut (0 deg = Peak)",
    "#38bdf8",
    "#0284c7",
    pat.e_plane_cut,
    pat.max_gain_dbi,
    pat.hpbw_e_deg,
  )
  write_polar_panel(
    sb,
    715.0,
    252.0,
    162.0,
    "H-Plane Orthogonal Cut (0 deg = Peak)",
    "#34d399",
    "#059669",
    pat.h_plane_cut,
    pat.max_gain_dbi,
    pat.hpbw_h_deg,
  )

  sb.write_string(
    "<text x=\"480\" y=\"478\" text-anchor=\"middle\" font-size=\"11\" fill=\"#94a3b8\">Directivity: ",
  )
  sb.write_string(fmt_fixed(pat.max_directivity_dbi, 2))
  sb.write_string(" dBi | Gain: ")
  sb.write_string(fmt_fixed(pat.max_gain_dbi, 2))
  sb.write_string(" dBi | F/B: ")
  sb.write_string(fmt_fixed(pat.front_to_back_db, 2))
  sb.write_string(" dB | Efficiency: ")
  sb.write_string(fmt_fixed(sol.radiation_efficiency * 100.0, 2))
  sb.write_string("% | Poynting Err: ")
  sb.write_string(sol.poynting_rel_error.to_string())
  sb.write_string("</text>\n</svg>\n")
  sb.to_string()
}

///|
/// Render an offline normalized Impedance Smith Chart SVG tracing `Z_in(f) / Z0`
/// across the antenna frequency sweep with constant-R circles, constant-X arcs, and VSWR 2:1 ring.
pub fn render_smith_chart_svg(
  sim : NecSimulationResult,
  title~ : String = "",
) -> String {
  let sol0 = sim.solutions[0]
  let z0 = sol0.z0_ohm
  let heading = if title.length() > 0 {
    title
  } else {
    sim.deck_title +
    " — Normalized Smith Chart (Z0 = " +
    fmt_fixed(z0, 1) +
    " ohm)"
  }

  let cx = 310.0
  let cy = 275.0
  let r_unit = 200.0
  let sb = StringBuilder(capacity=4096)
  sb.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 760 520\" width=\"760\" height=\"520\" font-family=\"ui-sans-serif,system-ui,Segoe UI,sans-serif\">\n",
  )
  sb.write_string(
    "<defs><clipPath id=\"smith-clip\"><circle cx=\"310\" cy=\"275\" r=\"200\"/></clipPath></defs>\n",
  )
  sb.write_string(
    "<rect width=\"760\" height=\"520\" rx=\"12\" fill=\"#0f172a\"/>\n",
  )
  sb.write_string(
    "<text x=\"380\" y=\"34\" text-anchor=\"middle\" font-size=\"17\" font-weight=\"700\" fill=\"#f8fafc\">",
  )
  sb.write_string(xml_escape(heading))
  sb.write_string("</text>\n")

  // Unit reflection disk |Gamma| <= 1
  sb.write_string(
    "<circle cx=\"310\" cy=\"275\" r=\"200\" fill=\"#111827\" stroke=\"#64748b\" stroke-width=\"2\"/>\n",
  )
  // Real axis (X = 0)
  sb.write_string(
    "<line x1=\"110\" y1=\"275\" x2=\"510\" y2=\"275\" stroke=\"#475569\" stroke-width=\"1.2\"/>\n",
  )

  // Constant resistance circles: center = (r/(1+r), 0), radius = 1/(1+r)
  let r_vals : Array[Double] = [0.2, 0.5, 1.0, 2.0, 5.0]
  sb.write_string("<g clip-path=\"url(#smith-clip)\">\n")
  for rv in r_vals {
    let gcx = cx + r_unit * (rv / (1.0 + rv))
    let gr = r_unit / (1.0 + rv)
    sb.write_string("<circle cx=\"")
    sb.write_string(fmt_fixed(gcx, 2))
    sb.write_string("\" cy=\"")
    sb.write_string(fmt_fixed(cy, 2))
    sb.write_string("\" r=\"")
    sb.write_string(fmt_fixed(gr, 2))
    sb.write_string("\" fill=\"none\" stroke=\"")
    sb.write_string(if rv == 1.0 { "#475569" } else { "#334155" })
    sb.write_string("\" stroke-width=\"")
    sb.write_string(if rv == 1.0 { "1.5" } else { "1" })
    sb.write_string("\"/>\n")
  }
  // Constant reactance circles: center = (1, 1/x), radius = 1/|x|
  let x_vals : Array[Double] = [
    0.2, 0.5, 1.0, 2.0, 5.0, -0.2, -0.5, -1.0, -2.0, -5.0,
  ]
  for xv in x_vals {
    let gcx = cx + r_unit
    let gcy = cy - r_unit / xv
    let gr = r_unit / xv.abs()
    sb.write_string("<circle cx=\"")
    sb.write_string(fmt_fixed(gcx, 2))
    sb.write_string("\" cy=\"")
    sb.write_string(fmt_fixed(gcy, 2))
    sb.write_string("\" r=\"")
    sb.write_string(fmt_fixed(gr, 2))
    sb.write_string(
      "\" fill=\"none\" stroke=\"#1e293b\" stroke-width=\"1\"/>\n",
    )
  }
  // VSWR = 2:1 reference circle (|Gamma| = 1/3)
  sb.write_string("<circle cx=\"310\" cy=\"275\" r=\"")
  sb.write_string(fmt_fixed(r_unit / 3.0, 2))
  sb.write_string(
    "\" fill=\"none\" stroke=\"#f59e0b\" stroke-width=\"1.4\" stroke-dasharray=\"5,4\"/>\n",
  )

  // Swept Gamma(f) trajectory
  if sim.solutions.length() > 1 {
    sb.write_string("<polyline points=\"")
    for s in sim.solutions {
      let gx = cx + r_unit * s.primary_feed.gamma.re
      let gy = cy - r_unit * s.primary_feed.gamma.im
      sb.write_string(fmt_fixed(gx, 2))
      sb.write_char(',')
      sb.write_string(fmt_fixed(gy, 2))
      sb.write_char(' ')
    }
    sb.write_string(
      "\" fill=\"none\" stroke=\"#38bdf8\" stroke-width=\"2.8\"/>\n",
    )
  }
  for idx, s in sim.solutions {
    let gx = cx + r_unit * s.primary_feed.gamma.re
    let gy = cy - r_unit * s.primary_feed.gamma.im
    let is_end = idx == 0 || idx == sim.solutions.length() - 1
    let is_best = (s.freq_mhz - sim.min_vswr_freq_mhz).abs() < 1.0e-6
    let fill = if is_best {
      "#22c55e"
    } else if is_end {
      "#f43f5e"
    } else {
      "#38bdf8"
    }
    let rad = if is_best { "5.5" } else if is_end { "4.5" } else { "3.2" }
    sb.write_string("<circle cx=\"")
    sb.write_string(fmt_fixed(gx, 2))
    sb.write_string("\" cy=\"")
    sb.write_string(fmt_fixed(gy, 2))
    sb.write_string("\" r=\"")
    sb.write_string(rad)
    sb.write_string("\" fill=\"")
    sb.write_string(fill)
    sb.write_string("\" stroke=\"#0f172a\" stroke-width=\"1\"/>\n")
  }
  sb.write_string("</g>\n")

  // Axis labels
  sb.write_string(
    "<text x=\"102\" y=\"279\" text-anchor=\"end\" font-size=\"11\" fill=\"#94a3b8\">0</text>\n",
  )
  sb.write_string(
    "<text x=\"310\" y=\"291\" text-anchor=\"middle\" font-size=\"11\" fill=\"#94a3b8\">1.0</text>\n",
  )
  sb.write_string(
    "<text x=\"518\" y=\"279\" font-size=\"11\" fill=\"#94a3b8\">&#8734;</text>\n",
  )
  sb.write_string(
    "<text x=\"310\" y=\"65\" text-anchor=\"middle\" font-size=\"11\" fill=\"#94a3b8\">+j1.0 (Inductive)</text>\n",
  )
  sb.write_string(
    "<text x=\"310\" y=\"492\" text-anchor=\"middle\" font-size=\"11\" fill=\"#94a3b8\">-j1.0 (Capacitive)</text>\n",
  )

  // Right legend panel
  let rep = pick_center_solution(sim)
  let first = sim.solutions[0]
  let last = sim.solutions[sim.solutions.length() - 1]
  sb.write_string(
    "<rect x=\"542\" y=\"85\" width=\"198\" height=\"310\" rx=\"8\" fill=\"#1e293b\" stroke=\"#334155\"/>\n",
  )
  sb.write_string(
    "<text x=\"558\" y=\"112\" font-size=\"13\" font-weight=\"700\" fill=\"#f8fafc\">Sweep Summary</text>\n",
  )
  sb.write_string(
    "<text x=\"558\" y=\"138\" font-size=\"11.5\" fill=\"#cbd5e1\">Start: ",
  )
  sb.write_string(fmt_fixed(first.freq_mhz, 2))
  sb.write_string(" MHz</text>\n")
  sb.write_string(
    "<text x=\"558\" y=\"158\" font-size=\"11.5\" fill=\"#cbd5e1\">Stop: ",
  )
  sb.write_string(fmt_fixed(last.freq_mhz, 2))
  sb.write_string(" MHz</text>\n")
  sb.write_string(
    "<text x=\"558\" y=\"184\" font-size=\"11.5\" fill=\"#38bdf8\">Center Z_in (",
  )
  sb.write_string(fmt_fixed(rep.freq_mhz, 1))
  sb.write_string(" MHz):</text>\n")
  sb.write_string(
    "<text x=\"558\" y=\"202\" font-size=\"12\" font-weight=\"700\" fill=\"#f8fafc\">",
  )
  sb.write_string(fmt_fixed(rep.primary_feed.r_in_ohm, 2))
  sb.write_string(
    if rep.primary_feed.x_in_ohm >= 0.0 {
      " + j"
    } else {
      " - j"
    },
  )
  sb.write_string(fmt_fixed(rep.primary_feed.x_in_ohm.abs(), 2))
  sb.write_string(" &#937;</text>\n")
  sb.write_string(
    "<text x=\"558\" y=\"232\" font-size=\"11.5\" fill=\"#22c55e\">Min VSWR: ",
  )
  sb.write_string(fmt_fixed(sim.min_vswr, 2))
  sb.write_string(":1</text>\n")
  sb.write_string(
    "<text x=\"558\" y=\"250\" font-size=\"11\" fill=\"#94a3b8\">@ ",
  )
  sb.write_string(fmt_fixed(sim.min_vswr_freq_mhz, 2))
  sb.write_string(" MHz</text>\n")
  sb.write_string(
    "<text x=\"558\" y=\"278\" font-size=\"11.5\" fill=\"#cbd5e1\">Resonant f0: ",
  )
  sb.write_string(fmt_fixed(sim.resonant_freq_mhz, 2))
  sb.write_string(" MHz</text>\n")
  sb.write_string(
    "<text x=\"558\" y=\"304\" font-size=\"11.5\" fill=\"#cbd5e1\">Return Loss: ",
  )
  sb.write_string(fmt_fixed(rep.primary_feed.return_loss_db, 2))
  sb.write_string(" dB</text>\n")
  sb.write_string(
    "<text x=\"558\" y=\"334\" font-size=\"11\" fill=\"#f59e0b\">--- Dashed: VSWR 2:1</text>\n",
  )
  sb.write_string(
    "<text x=\"558\" y=\"356\" font-size=\"11\" fill=\"#22c55e\">&#9679; Green: Min VSWR</text>\n",
  )
  sb.write_string(
    "<text x=\"558\" y=\"376\" font-size=\"11\" fill=\"#f43f5e\">&#9679; Red: Sweep Ends</text>\n",
  )
  sb.write_string("</svg>\n")
  sb.to_string()
}

///|
/// Render an offline dual-curve VSWR and Return Loss `|S11|` (dB) vs Frequency SVG.
pub fn render_vswr_sweep_svg(
  sim : NecSimulationResult,
  title~ : String = "",
) -> String {
  let heading = if title.length() > 0 {
    title
  } else {
    sim.deck_title + " — VSWR & |S11| Return Loss vs Frequency"
  }

  let x0 = 76.0
  let y0 = 58.0
  let plot_w = 720.0
  let plot_h = 260.0
  let n = sim.solutions.length()
  let f_min = sim.solutions[0].freq_mhz
  let f_max = if n > 1 { sim.solutions[n - 1].freq_mhz } else { f_min + 10.0 }
  let f_span = if (f_max - f_min).abs() > 1.0e-9 { f_max - f_min } else { 1.0 }

  let vswr_cap = 6.0
  let sb = StringBuilder(capacity=3072)
  sb.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 880 390\" width=\"880\" height=\"390\" font-family=\"ui-sans-serif,system-ui,Segoe UI,sans-serif\">\n",
  )
  sb.write_string(
    "<rect width=\"880\" height=\"390\" rx=\"12\" fill=\"#0f172a\"/>\n",
  )
  sb.write_string(
    "<text x=\"440\" y=\"32\" text-anchor=\"middle\" font-size=\"16\" font-weight=\"700\" fill=\"#f8fafc\">",
  )
  sb.write_string(xml_escape(heading))
  sb.write_string("</text>\n")
  sb.write_string(
    "<rect x=\"76\" y=\"58\" width=\"720\" height=\"260\" fill=\"#111827\" stroke=\"#334155\"/>\n",
  )

  // Horizontal grid lines for VSWR 1..6 (left) and S11 0..-30 dB (right)
  let mut g = 0
  while g <= 5 {
    let frac = g.to_double() / 5.0
    let y = y0 + plot_h - frac * plot_h
    let vswr_lbl = 1.0 + frac * (vswr_cap - 1.0)
    let s11_lbl = -30.0 + frac * 30.0
    sb.write_string("<line x1=\"76\" y1=\"")
    sb.write_string(fmt_fixed(y, 1))
    sb.write_string("\" x2=\"796\" y2=\"")
    sb.write_string(fmt_fixed(y, 1))
    sb.write_string("\" stroke=\"#1e293b\" stroke-width=\"1\"/>\n")
    sb.write_string("<text x=\"68\" y=\"")
    sb.write_string(fmt_fixed(y + 4.0, 1))
    sb.write_string("\" text-anchor=\"end\" font-size=\"11\" fill=\"#38bdf8\">")
    sb.write_string(fmt_fixed(vswr_lbl, 1))
    sb.write_string("</text>\n")
    sb.write_string("<text x=\"804\" y=\"")
    sb.write_string(fmt_fixed(y + 4.0, 1))
    sb.write_string("\" font-size=\"11\" fill=\"#a78bfa\">")
    sb.write_string(fmt_fixed(s11_lbl, 0))
    sb.write_string(" dB</text>\n")
    g = g + 1
  }

  // VSWR = 2:1 threshold line
  let y_vswr2 = y0 + plot_h - (2.0 - 1.0) / (vswr_cap - 1.0) * plot_h
  sb.write_string("<line x1=\"76\" y1=\"")
  sb.write_string(fmt_fixed(y_vswr2, 1))
  sb.write_string("\" x2=\"796\" y2=\"")
  sb.write_string(fmt_fixed(y_vswr2, 1))
  sb.write_string(
    "\" stroke=\"#f59e0b\" stroke-width=\"1.2\" stroke-dasharray=\"5,4\"/>\n",
  )

  // Plot VSWR curve (blue) and S11 dB curve (purple)
  if n > 1 {
    sb.write_string("<polyline points=\"")
    for s in sim.solutions {
      let px = x0 + (s.freq_mhz - f_min) / f_span * plot_w
      let vc = if s.primary_feed.vswr > vswr_cap {
        vswr_cap
      } else if s.primary_feed.vswr < 1.0 {
        1.0
      } else {
        s.primary_feed.vswr
      }
      let py = y0 + plot_h - (vc - 1.0) / (vswr_cap - 1.0) * plot_h
      sb.write_string(fmt_fixed(px, 2))
      sb.write_char(',')
      sb.write_string(fmt_fixed(py, 2))
      sb.write_char(' ')
    }
    sb.write_string(
      "\" fill=\"none\" stroke=\"#38bdf8\" stroke-width=\"2.5\"/>\n",
    )

    sb.write_string("<polyline points=\"")
    for s in sim.solutions {
      let px = x0 + (s.freq_mhz - f_min) / f_span * plot_w
      let s11_db = -s.primary_feed.return_loss_db
      let sc = if s11_db < -30.0 {
        -30.0
      } else if s11_db > 0.0 {
        0.0
      } else {
        s11_db
      }
      let py = y0 + plot_h - (sc + 30.0) / 30.0 * plot_h
      sb.write_string(fmt_fixed(px, 2))
      sb.write_char(',')
      sb.write_string(fmt_fixed(py, 2))
      sb.write_char(' ')
    }
    sb.write_string(
      "\" fill=\"none\" stroke=\"#a78bfa\" stroke-width=\"2.2\" stroke-dasharray=\"4,2\"/>\n",
    )
  } else {
    let s = sim.solutions[0]
    let px = x0 + 0.5 * plot_w
    let vc = if s.primary_feed.vswr > vswr_cap {
      vswr_cap
    } else {
      s.primary_feed.vswr
    }
    let py = y0 + plot_h - (vc - 1.0) / (vswr_cap - 1.0) * plot_h
    sb.write_string("<circle cx=\"")
    sb.write_string(fmt_fixed(px, 1))
    sb.write_string("\" cy=\"")
    sb.write_string(fmt_fixed(py, 1))
    sb.write_string("\" r=\"5\" fill=\"#38bdf8\"/>\n")
  }

  // X-axis frequency ticks
  let mut xt = 0
  while xt <= 4 {
    let frac = xt.to_double() / 4.0
    let px = x0 + frac * plot_w
    let fv = f_min + frac * f_span
    sb.write_string("<text x=\"")
    sb.write_string(fmt_fixed(px, 1))
    sb.write_string(
      "\" y=\"338\" text-anchor=\"middle\" font-size=\"11\" fill=\"#94a3b8\">",
    )
    sb.write_string(fmt_fixed(fv, 1))
    sb.write_string(" MHz</text>\n")
    xt = xt + 1
  }

  sb.write_string(
    "<text x=\"24\" y=\"190\" text-anchor=\"middle\" font-size=\"12\" fill=\"#38bdf8\" transform=\"rotate(-90 24 190)\">VSWR</text>\n",
  )
  sb.write_string(
    "<text x=\"862\" y=\"190\" text-anchor=\"middle\" font-size=\"12\" fill=\"#a78bfa\" transform=\"rotate(90 862 190)\">|S11| (dB)</text>\n",
  )
  sb.write_string(
    "<text x=\"440\" y=\"368\" text-anchor=\"middle\" font-size=\"11.5\" fill=\"#cbd5e1\">Blue Solid: VSWR | Purple Dashed: |S11| (dB) | Amber Dashed: VSWR 2:1 | Min VSWR: ",
  )
  sb.write_string(fmt_fixed(sim.min_vswr, 2))
  sb.write_string(":1 @ ")
  sb.write_string(fmt_fixed(sim.min_vswr_freq_mhz, 2))
  sb.write_string(" MHz</text>\n</svg>\n")
  sb.to_string()
}

///|
/// Render a self-contained offline HTML5 Antenna Engineering Datasheet embedding
/// Polar E/H-Plane SVG, Smith Chart SVG, VSWR/S11 SVG, frequency sweep table,
/// Poynting Power Conservation Audit Certificate, and Touchstone `.s1p` preview.
pub fn render_report_html(
  deck : NecDeck,
  sim : NecSimulationResult,
  cert : NecAuditCertificate,
  title~ : String = "",
) -> String {
  let heading = if title.length() > 0 { title } else { sim.deck_title }
  let rep = pick_center_solution(sim)
  let polar_svg = render_polar_pattern_svg(sim)
  let smith_svg = render_smith_chart_svg(sim)
  let vswr_svg = render_vswr_sweep_svg(sim)
  let s1p_text = export_touchstone_s1p(sim, z0_ohm=rep.z0_ohm)

  let sb = StringBuilder(capacity=16384)
  sb.write_string(
    "<!DOCTYPE html>\n<html lang=\"en\">\n<head>\n<meta charset=\"utf-8\"/>\n",
  )
  sb.write_string(
    "<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"/>\n",
  )
  sb.write_string("<title>")
  sb.write_string(xml_escape(heading))
  sb.write_string(" — moonbit-nec2 Antenna Datasheet</title>\n<style>\n")
  sb.write_string(
    "body{margin:0;padding:24px;background:#020617;color:#e2e8f0;font-family:ui-sans-serif,system-ui,Segoe UI,sans-serif;line-height:1.5}\n",
  )
  sb.write_string(".wrap{max-width:1040px;margin:0 auto}\n")
  sb.write_string(
    ".card{background:#0f172a;border:1px solid #1e293b;border-radius:12px;padding:20px;margin-bottom:20px}\n",
  )
  sb.write_string(
    ".grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(175px,1fr));gap:12px;margin-top:12px}\n",
  )
  sb.write_string(".kpi{background:#1e293b;border-radius:8px;padding:12px}\n")
  sb.write_string(
    ".kpi .lbl{font-size:11px;text-transform:uppercase;color:#94a3b8}\n",
  )
  sb.write_string(
    ".kpi .val{font-size:20px;font-weight:700;color:#f8fafc;margin-top:4px}\n",
  )
  sb.write_string(
    ".badge{display:inline-block;padding:4px 10px;border-radius:999px;font-size:12px;font-weight:700}\n",
  )
  sb.write_string(
    ".ok{background:#064e3b;color:#34d399;border:1px solid #10b981}\n",
  )
  sb.write_string(
    ".fail{background:#4c0519;color:#fb7185;border:1px solid #f43f5e}\n",
  )
  sb.write_string(
    "table{width:100%;border-collapse:collapse;font-size:13px;margin-top:10px}\n",
  )
  sb.write_string(
    "th,td{padding:8px 10px;border-bottom:1px solid #1e293b;text-align:right}\n",
  )
  sb.write_string("th:first-child,td:first-child{text-align:left}\n")
  sb.write_string("th{color:#94a3b8;font-weight:600}\n")
  sb.write_string(
    "svg{max-width:100%;height:auto;display:block;margin:0 auto}\n",
  )
  sb.write_string(
    "pre{background:#020617;border:1px solid #1e293b;border-radius:8px;padding:12px;overflow-x:auto;font-size:12px;color:#93c5fd}\n",
  )
  sb.write_string("</style>\n</head>\n<body>\n<div class=\"wrap\">\n")

  // Header & KPI summary
  sb.write_string(
    "<div class=\"card\">\n<div style=\"display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:12px\">\n",
  )
  sb.write_string("<div><h1 style=\"margin:0;font-size:22px\">")
  sb.write_string(xml_escape(heading))
  sb.write_string(
    "</h1><div style=\"font-size:12px;color:#94a3b8;margin-top:4px\">Pure MoonBit NEC-2 Method-of-Moments Antenna Engineering Datasheet &bull; SHA-256: <code>",
  )
  sb.write_string(sim.canonical_sha256_hex)
  sb.write_string("</code></div></div>\n<span class=\"badge ")
  sb.write_string(
    if cert.certified {
      "ok\">AUDIT CERTIFIED"
    } else {
      "fail\">AUDIT FAILED"
    },
  )
  sb.write_string("</span>\n</div>\n<div class=\"grid\">\n")

  fn write_kpi(label : String, value : String) -> Unit {
    sb.write_string("<div class=\"kpi\"><div class=\"lbl\">")
    sb.write_string(xml_escape(label))
    sb.write_string("</div><div class=\"val\">")
    sb.write_string(xml_escape(value))
    sb.write_string("</div></div>\n")
  }

  write_kpi("Center Freq", fmt_fixed(rep.freq_mhz, 2) + " MHz")
  write_kpi(
    "Feedpoint Z_in",
    fmt_fixed(rep.primary_feed.r_in_ohm, 2) +
    (if rep.primary_feed.x_in_ohm >= 0.0 { " + j" } else { " - j" }) +
    fmt_fixed(rep.primary_feed.x_in_ohm.abs(), 2) +
    " ohm",
  )
  write_kpi("Min VSWR", fmt_fixed(sim.min_vswr, 2) + ":1")
  write_kpi(
    "Peak Directivity",
    fmt_fixed(rep.pattern.max_directivity_dbi, 2) + " dBi",
  )
  write_kpi("IEEE Gain", fmt_fixed(rep.pattern.max_gain_dbi, 2) + " dBi")
  write_kpi("Front-to-Back", fmt_fixed(rep.pattern.front_to_back_db, 2) + " dB")
  write_kpi("Efficiency", fmt_fixed(rep.radiation_efficiency * 100.0, 2) + "%")
  write_kpi(
    "Wire Mesh",
    sim.mesh.segments.length().to_string() +
    " segs (" +
    (if deck.has_pec_ground() { "PEC Ground" } else { "Free Space" }) +
    ")",
  )
  sb.write_string("</div>\n</div>\n")

  // Embedded SVGs
  sb.write_string(
    "<div class=\"card\"><h2 style=\"margin-top:0;font-size:16px\">1. 3D Far-Field Polar Patterns (E-Plane &amp; H-Plane)</h2>\n",
  )
  sb.write_string(polar_svg)
  sb.write_string("</div>\n")

  sb.write_string(
    "<div class=\"card\"><h2 style=\"margin-top:0;font-size:16px\">2. Normalized Impedance Smith Chart</h2>\n",
  )
  sb.write_string(smith_svg)
  sb.write_string("</div>\n")

  sb.write_string(
    "<div class=\"card\"><h2 style=\"margin-top:0;font-size:16px\">3. Frequency Sweep: VSWR &amp; Return Loss |S11|</h2>\n",
  )
  sb.write_string(vswr_svg)
  sb.write_string("</div>\n")

  // Frequency sweep table
  sb.write_string(
    "<div class=\"card\"><h2 style=\"margin-top:0;font-size:16px\">4. Multi-Frequency Electromagnetic Table</h2>\n",
  )
  sb.write_string(
    "<table><thead><tr><th>Freq (MHz)</th><th>R_in (&#937;)</th><th>X_in (&#937;)</th><th>|S11| (dB)</th><th>VSWR</th><th>Gain (dBi)</th><th>F/B (dB)</th><th>Eff (%)</th><th>Poynting Err</th></tr></thead><tbody>\n",
  )
  for s in sim.solutions {
    sb.write_string("<tr><td>")
    sb.write_string(fmt_fixed(s.freq_mhz, 3))
    sb.write_string("</td><td>")
    sb.write_string(fmt_fixed(s.primary_feed.r_in_ohm, 3))
    sb.write_string("</td><td>")
    sb.write_string(fmt_fixed(s.primary_feed.x_in_ohm, 3))
    sb.write_string("</td><td>")
    sb.write_string(fmt_fixed(-s.primary_feed.return_loss_db, 2))
    sb.write_string("</td><td>")
    sb.write_string(fmt_fixed(s.primary_feed.vswr, 3))
    sb.write_string("</td><td>")
    sb.write_string(fmt_fixed(s.pattern.max_gain_dbi, 3))
    sb.write_string("</td><td>")
    sb.write_string(fmt_fixed(s.pattern.front_to_back_db, 2))
    sb.write_string("</td><td>")
    sb.write_string(fmt_fixed(s.radiation_efficiency * 100.0, 2))
    sb.write_string("</td><td>")
    sb.write_string(s.poynting_rel_error.to_string())
    sb.write_string("</td></tr>\n")
  }
  sb.write_string("</tbody></table>\n</div>\n")

  // Audit Certificate table
  sb.write_string(
    "<div class=\"card\"><h2 style=\"margin-top:0;font-size:16px\">5. Poynting Power Conservation &amp; Solver Audit Certificate</h2>\n",
  )
  sb.write_string(
    "<table><thead><tr><th>Check</th><th>Status</th><th>Measured</th><th>Threshold</th><th>Description</th></tr></thead><tbody>\n",
  )
  for item in cert.checks {
    sb.write_string("<tr><td><code>")
    sb.write_string(xml_escape(item.name))
    sb.write_string("</code></td><td>")
    sb.write_string(
      if item.passed {
        "<span style=\"color:#34d399;font-weight:700\">PASS</span>"
      } else {
        "<span style=\"color:#fb7185;font-weight:700\">FAIL</span>"
      },
    )
    sb.write_string("</td><td>")
    sb.write_string(item.measured.to_string())
    sb.write_string("</td><td>")
    sb.write_string(item.threshold.to_string())
    sb.write_string("</td><td style=\"text-align:left\">")
    sb.write_string(xml_escape(item.detail))
    sb.write_string("</td></tr>\n")
  }
  sb.write_string("</tbody></table>\n</div>\n")

  // Touchstone .s1p export snippet
  sb.write_string(
    "<div class=\"card\"><h2 style=\"margin-top:0;font-size:16px\">6. Touchstone 1.0 (.s1p) Reflection Export</h2>\n<pre>",
  )
  sb.write_string(xml_escape(s1p_text))
  sb.write_string("</pre>\n</div>\n</div>\n</body>\n</html>\n")
  sb.to_string()
}
