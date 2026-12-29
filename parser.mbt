///|
fn is_ascii_space(c : Int32) -> Bool {
  c == 32 || c == 9 || c == 13 || c == 11 || c == 12
}

///|
fn is_delimiter(c : Int32) -> Bool {
  is_ascii_space(c) || c == 44 // comma ','
}

///|
fn to_upper_ascii(s : String) -> String {
  let sb = StringBuilder(capacity=s.length())
  let mut i = 0
  while i < s.length() {
    let c = s[i].to_int()
    if c >= 97 && c <= 122 {
      sb.write_char((c - 32).unsafe_to_char())
    } else {
      sb.write_char(c.unsafe_to_char())
    }
    i = i + 1
  }
  sb.to_string()
}

///|
fn slice_str(s : String, start : Int32, end_excl : Int32) -> String {
  let sb = StringBuilder(
    capacity=if end_excl > start { end_excl - start } else { 0 },
  )
  let mut i = start
  while i < end_excl && i < s.length() {
    sb.write_char(s[i].to_int().unsafe_to_char())
    i = i + 1
  }
  sb.to_string()
}

///|
fn split_lines_strip_bom(text : String) -> Array[String] {
  let start = if text.length() > 0 && text[0].to_int() == 0xFEFF {
    1
  } else {
    0
  }
  let lines : Array[String] = []
  let mut line_start = start
  let mut i = start
  while i < text.length() {
    let c = text[i].to_int()
    if c == 10 {
      let mut line_end = i
      if line_end > line_start && text[line_end - 1].to_int() == 13 {
        line_end = line_end - 1
      }
      lines.push(slice_str(text, line_start, line_end))
      line_start = i + 1
    }
    i = i + 1
  }
  if line_start <= text.length() {
    let mut line_end = text.length()
    if line_end > line_start && text[line_end - 1].to_int() == 13 {
      line_end = line_end - 1
    }
    lines.push(slice_str(text, line_start, line_end))
  }
  lines
}

///|
/// Tokenize a NEC-2 card line after the 2-character mnemonic into fields split by whitespace or commas.
/// Inline comments beginning with `!`, `'`, or `#` terminate data fields cleanly.
fn tokenize_fields(rest : String) -> Array[String] {
  let tokens : Array[String] = []
  let len = rest.length()
  let mut i = 0
  while i < len {
    while i < len && is_delimiter(rest[i].to_int()) {
      i = i + 1
    }
    if i >= len {
      break
    }
    let c0 = rest[i].to_int()
    if c0 == 33 || c0 == 39 || c0 == 35 {
      // '!', '\'', '#' inline comment marker
      break
    }
    let start = i
    while i < len && !is_delimiter(rest[i].to_int()) {
      let ch = rest[i].to_int()
      if ch == 33 || ch == 39 || ch == 35 {
        break
      }
      i = i + 1
    }
    if i > start {
      tokens.push(slice_str(rest, start, i))
    }
  }
  tokens
}

///|
/// Normalize Fortran `D`/`d` exponent notation (e.g. `1.0D-3`) into standard IEEE `e` notation.
fn normalize_fortran_float(tok : String) -> String {
  let sb = StringBuilder(capacity=tok.length())
  let mut i = 0
  while i < tok.length() {
    let c = tok[i].to_int()
    if c == 68 || c == 100 {
      sb.write_char('e')
    } else {
      sb.write_char(c.unsafe_to_char())
    }
    i = i + 1
  }
  sb.to_string()
}

///|
fn parse_double_field(
  line : Int32,
  field_name : String,
  tok : String,
) -> Result[Double, NecError] {
  let norm = normalize_fortran_float(tok)
  let parsed : Double? = Some(@string.parse_double(norm)) catch { _ => None }
  match parsed {
    Some(v) =>
      if v.is_nan() || v.is_inf() {
        Err(InvalidNumber(line, field_name, tok))
      } else {
        Ok(v)
      }
    None => Err(InvalidNumber(line, field_name, tok))
  }
}

///|
fn parse_int_field(
  line : Int32,
  field_name : String,
  tok : String,
) -> Result[Int32, NecError] {
  let parsed : Int32? = Some(@string.parse_int(tok)) catch { _ => None }
  match parsed {
    Some(v) => Ok(v)
    None =>
      // NEC-2 decks occasionally encode integer-valued fields such as GM start_tag as `0.0`
      match parse_double_field(line, field_name, tok) {
        Ok(dv) => {
          let rounded = dv.round()
          if (dv - rounded).abs() <= 1.0e-9 &&
            rounded >= -2147483648.0 &&
            rounded <= 2147483647.0 {
            Ok(rounded.to_int())
          } else {
            Err(InvalidNumber(line, field_name, tok))
          }
        }
        Err(_) => Err(InvalidNumber(line, field_name, tok))
      }
  }
}

///|
fn parse_opt_double(
  line : Int32,
  field_name : String,
  fields : Array[String],
  idx : Int32,
  default_val : Double,
) -> Result[Double, NecError] {
  if idx >= fields.length() {
    Ok(default_val)
  } else {
    parse_double_field(line, field_name, fields[idx])
  }
}

///|
fn parse_opt_int(
  line : Int32,
  field_name : String,
  fields : Array[String],
  idx : Int32,
  default_val : Int32,
) -> Result[Int32, NecError] {
  if idx >= fields.length() {
    Ok(default_val)
  } else {
    parse_int_field(line, field_name, fields[idx])
  }
}

///|
fn parse_gw(line : Int32, fields : Array[String]) -> Result[WireCard, NecError] {
  if fields.length() < 9 {
    return Err(InvalidFieldCount(line, "GW", 9, fields.length()))
  }
  let tag = match parse_int_field(line, "GW.tag", fields[0]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let segments = match parse_int_field(line, "GW.segments", fields[1]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let x1 = match parse_double_field(line, "GW.x1", fields[2]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let y1 = match parse_double_field(line, "GW.y1", fields[3]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let z1 = match parse_double_field(line, "GW.z1", fields[4]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let x2 = match parse_double_field(line, "GW.x2", fields[5]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let y2 = match parse_double_field(line, "GW.y2", fields[6]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let z2 = match parse_double_field(line, "GW.z2", fields[7]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let radius = match parse_double_field(line, "GW.radius", fields[8]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if tag < 0 {
    return Err(InvalidGeometry(line, "GW tag must be >= 0"))
  }
  if segments <= 0 {
    return Err(InvalidGeometry(line, "GW segments must be > 0"))
  }
  if radius < 0.0 {
    return Err(
      InvalidGeometry(
        line, "GW wire radius must be > 0 (or 0 when immediately followed by a GC taper card)",
      ),
    )
  }
  let dx = x2 - x1
  let dy = y2 - y1
  let dz = z2 - z1
  if dx * dx + dy * dy + dz * dz <= 0.0 {
    return Err(InvalidGeometry(line, "GW zero-length wire is invalid"))
  }
  Ok({ tag, segments, x1, y1, z1, x2, y2, z2, radius, taper: None, })
}

///|
fn parse_gc(
  line : Int32,
  fields : Array[String],
) -> Result[WireTaperCard, NecError] {
  let (rdel_idx, rad1_idx, rad2_idx) = if fields.length() >= 5 {
    let i1 = match parse_int_field(line, "GC.i1", fields[0]) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let i2 = match parse_int_field(line, "GC.i2", fields[1]) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if i1 != 0 || i2 != 0 {
      return Err(
        InvalidGeometry(line, "GC reserved fields I1 and I2 must be 0"),
      )
    }
    (2, 3, 4)
  } else if fields.length() >= 3 {
    (0, 1, 2)
  } else {
    return Err(InvalidFieldCount(line, "GC", 3, fields.length()))
  }
  let length_ratio = match
    parse_double_field(line, "GC.rdel", fields[rdel_idx]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let radius_start = match
    parse_double_field(line, "GC.rad1", fields[rad1_idx]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let radius_end = match parse_double_field(line, "GC.rad2", fields[rad2_idx]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if length_ratio <= 0.0 {
    return Err(
      InvalidGeometry(
        line, "GC segment length ratio RDEL must be strictly positive",
      ),
    )
  }
  if radius_start <= 0.0 || radius_end <= 0.0 {
    return Err(InvalidGeometry(line, "GC wire radii RAD1 and RAD2 must be > 0"))
  }
  Ok({ length_ratio, radius_start, radius_end, })
}

///|
fn parse_ga(line : Int32, fields : Array[String]) -> Result[ArcCard, NecError] {
  if fields.length() < 6 {
    return Err(InvalidFieldCount(line, "GA", 6, fields.length()))
  }
  let tag = match parse_int_field(line, "GA.tag", fields[0]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let segments = match parse_int_field(line, "GA.segments", fields[1]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let arc_radius = match parse_double_field(line, "GA.arc_radius", fields[2]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let angle1_deg = match parse_double_field(line, "GA.angle1", fields[3]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let angle2_deg = match parse_double_field(line, "GA.angle2", fields[4]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let wire_radius = match
    parse_double_field(line, "GA.wire_radius", fields[5]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if tag < 0 {
    return Err(InvalidGeometry(line, "GA tag must be >= 0"))
  }
  if segments <= 0 {
    return Err(InvalidGeometry(line, "GA segments must be > 0"))
  }
  if arc_radius <= 0.0 {
    return Err(InvalidGeometry(line, "GA arc_radius must be > 0"))
  }
  if (angle2_deg - angle1_deg).abs() <= 1.0e-9 {
    return Err(InvalidGeometry(line, "GA arc angular span must be non-zero"))
  }
  if wire_radius <= 0.0 {
    return Err(InvalidGeometry(line, "GA wire_radius must be > 0"))
  }
  Ok({ tag, segments, arc_radius, angle1_deg, angle2_deg, wire_radius, })
}

///|
fn parse_gh(
  line : Int32,
  fields : Array[String],
) -> Result[HelixCard, NecError] {
  if fields.length() < 9 {
    return Err(InvalidFieldCount(line, "GH", 9, fields.length()))
  }
  let tag = match parse_int_field(line, "GH.tag", fields[0]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let segments = match parse_int_field(line, "GH.segments", fields[1]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let turn_spacing = match parse_double_field(line, "GH.spacing", fields[2]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let total_length = match parse_double_field(line, "GH.length", fields[3]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rx_start = match parse_double_field(line, "GH.rx_start", fields[4]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let ry_start = match parse_double_field(line, "GH.ry_start", fields[5]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rx_end = match parse_double_field(line, "GH.rx_end", fields[6]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let ry_end = match parse_double_field(line, "GH.ry_end", fields[7]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let wire_radius = match
    parse_double_field(line, "GH.wire_radius", fields[8]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if tag < 0 || segments <= 0 {
    return Err(InvalidGeometry(line, "GH requires tag >= 0 and segments > 0"))
  }
  if turn_spacing.abs() <= 1.0e-12 || total_length.abs() <= 1.0e-12 {
    return Err(
      InvalidGeometry(line, "GH turn_spacing and total_length must be non-zero"),
    )
  }
  if wire_radius <= 0.0 {
    return Err(InvalidGeometry(line, "GH wire_radius must be > 0"))
  }
  if rx_start <= 0.0 || ry_start <= 0.0 || rx_end <= 0.0 || ry_end <= 0.0 {
    return Err(InvalidGeometry(line, "GH helix radii must be > 0"))
  }
  Ok({
    tag,
    segments,
    turn_spacing,
    total_length,
    rx_start,
    ry_start,
    rx_end,
    ry_end,
    wire_radius,
  })
}

///|
fn parse_gm(
  line : Int32,
  fields : Array[String],
) -> Result[TransformCard, NecError] {
  if fields.length() < 2 {
    return Err(InvalidFieldCount(line, "GM", 2, fields.length()))
  }
  let tag_increment = match
    parse_int_field(line, "GM.tag_increment", fields[0]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let num_new = match parse_int_field(line, "GM.num_new", fields[1]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rot_x_deg = match parse_opt_double(line, "GM.rot_x", fields, 2, 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rot_y_deg = match parse_opt_double(line, "GM.rot_y", fields, 3, 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rot_z_deg = match parse_opt_double(line, "GM.rot_z", fields, 4, 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let dx = match parse_opt_double(line, "GM.dx", fields, 5, 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let dy = match parse_opt_double(line, "GM.dy", fields, 6, 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let dz = match parse_opt_double(line, "GM.dz", fields, 7, 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let start_tag = match parse_opt_int(line, "GM.start_tag", fields, 8, 0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if num_new < 0 {
    return Err(InvalidGeometry(line, "GM num_new must be >= 0"))
  }
  if tag_increment < 0 {
    return Err(InvalidGeometry(line, "GM tag_increment must be >= 0"))
  }
  if start_tag < 0 {
    return Err(InvalidGeometry(line, "GM start_tag must be >= 0"))
  }
  Ok({
    tag_increment,
    num_new,
    rot_x_deg,
    rot_y_deg,
    rot_z_deg,
    dx,
    dy,
    dz,
    start_tag,
  })
}

///|
fn parse_gr(
  line : Int32,
  fields : Array[String],
) -> Result[CylindricalSymmetryCard, NecError] {
  if fields.length() < 2 {
    return Err(InvalidFieldCount(line, "GR", 2, fields.length()))
  }
  let tag_increment = match
    parse_int_field(line, "GR.tag_increment", fields[0]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let num_copies = match parse_int_field(line, "GR.num_copies", fields[1]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if tag_increment < 0 {
    return Err(InvalidGeometry(line, "GR tag_increment must be >= 0"))
  }
  if num_copies < 2 {
    return Err(InvalidGeometry(line, "GR num_copies must be >= 2"))
  }
  Ok({ tag_increment, num_copies, })
}

///|
fn parse_gx(
  line : Int32,
  fields : Array[String],
) -> Result[ReflectionCard, NecError] {
  if fields.length() < 2 {
    return Err(InvalidFieldCount(line, "GX", 2, fields.length()))
  }
  let tag_increment = match
    parse_int_field(line, "GX.tag_increment", fields[0]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let code = match parse_int_field(line, "GX.code", fields[1]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if tag_increment < 0 {
    return Err(InvalidGeometry(line, "GX tag_increment must be >= 0"))
  }
  if code < 0 || code > 111 {
    return Err(
      InvalidGeometry(
        line, "GX reflection code must be a 3-digit 0/1 mask (e.g. 100, 010, 001, 110, 111)",
      ),
    )
  }
  let ix = code / 100
  let iy = code / 10 % 10
  let iz = code % 10
  if (ix != 0 && ix != 1) || (iy != 0 && iy != 1) || (iz != 0 && iz != 1) {
    return Err(
      InvalidGeometry(
        line,
        "GX reflection digits must each be 0 or 1; got " + code.to_string(),
      ),
    )
  }
  if ix == 0 && iy == 0 && iz == 0 {
    return Err(
      InvalidGeometry(line, "GX requires at least one reflection plane enabled"),
    )
  }
  Ok({
    tag_increment,
    reflect_x: ix == 1,
    reflect_y: iy == 1,
    reflect_z: iz == 1,
  })
}

///|
fn parse_gs(
  line : Int32,
  fields : Array[String],
) -> Result[ScaleCard, NecError] {
  if fields.length() < 3 {
    return Err(InvalidFieldCount(line, "GS", 3, fields.length()))
  }
  let i1 = match parse_int_field(line, "GS.i1", fields[0]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let i2 = match parse_int_field(line, "GS.i2", fields[1]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let factor = match parse_double_field(line, "GS.factor", fields[2]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if i1 != 0 || i2 != 0 {
    return Err(
      InvalidGeometry(
        line, "GS integer fields I1 and I2 must be 0 per NEC-2 specification",
      ),
    )
  }
  if factor <= 0.0 {
    return Err(
      InvalidGeometry(line, "GS scale factor must be strictly positive (> 0)"),
    )
  }
  Ok({ factor, })
}

///|
priv enum ParsedExCard {
  Voltage(ExcitationCard)
  PlaneWave(PlaneWaveCard)
}

///|
fn parse_ex(
  line : Int32,
  fields : Array[String],
) -> Result[ParsedExCard, NecError] {
  if fields.length() < 5 {
    return Err(InvalidFieldCount(line, "EX", 5, fields.length()))
  }
  let ex_type = match parse_int_field(line, "EX.type", fields[0]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if ex_type == 0 {
    let tag = match parse_int_field(line, "EX.tag", fields[1]) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let segment = match parse_int_field(line, "EX.segment", fields[2]) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let opt = match parse_int_field(line, "EX.opt", fields[3]) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if opt != 0 {
      return Err(
        InvalidExcitation(
          line,
          "unsupported EX option flag " + opt.to_string() + " (expected 0)",
        ),
      )
    }
    let voltage_re = match parse_double_field(line, "EX.v_re", fields[4]) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let voltage_im = match parse_opt_double(line, "EX.v_im", fields, 5, 0.0) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if tag < 0 || segment <= 0 {
      return Err(
        InvalidExcitation(line, "EX requires tag >= 0 and 1-based segment >= 1"),
      )
    }
    if voltage_re == 0.0 && voltage_im == 0.0 {
      return Err(
        InvalidExcitation(line, "EX voltage source magnitude must be non-zero"),
      )
    }
    return Ok(Voltage({ tag, segment, voltage_re, voltage_im, }))
  }
  if ex_type == 1 {
    let n_th = match parse_int_field(line, "EX.n_theta", fields[1]) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let n_ph = match parse_int_field(line, "EX.n_phi", fields[2]) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let i4 = match parse_int_field(line, "EX.i4", fields[3]) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if n_th != 1 || n_ph != 1 {
      return Err(
        InvalidExcitation(
          line, "EX 1 plane-wave excitation currently supports single incident angle (n_theta=1, n_phi=1)",
        ),
      )
    }
    if i4 != 0 {
      return Err(
        InvalidExcitation(
          line,
          "unsupported EX 1 option flag I4=" + i4.to_string() + " (expected 0)",
        ),
      )
    }
    let theta_deg = match parse_double_field(line, "EX.theta", fields[4]) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let phi_deg = match parse_opt_double(line, "EX.phi", fields, 5, 0.0) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let eta_deg = match parse_opt_double(line, "EX.eta", fields, 6, 0.0) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    return Ok(PlaneWave({ theta_deg, phi_deg, eta_deg, }))
  }
  Err(
    InvalidExcitation(
      line,
      "only EX type 0 (applied E-field voltage source) and EX type 1 (linearly polarized plane wave) are supported; got " +
      ex_type.to_string(),
    ),
  )
}

///|
priv enum ParsedNtCard {
  ClearNetworks
  Network(NetworkCard)
}

///|
fn parse_nt(
  line : Int32,
  fields : Array[String],
) -> Result[ParsedNtCard, NecError] {
  if fields.length() < 2 {
    return Err(InvalidFieldCount(line, "NT", 2, fields.length()))
  }
  let tag1 = match parse_int_field(line, "NT.tag1", fields[0]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let seg1 = match parse_int_field(line, "NT.seg1", fields[1]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if seg1 < 0 {
    if seg1 == -1 {
      return Ok(ClearNetworks)
    }
    return Err(
      InvalidNetwork(
        line, "NT seg1 must be >= 1 (or -1 to clear previously entered NT/TL networks)",
      ),
    )
  }
  if fields.length() < 5 {
    return Err(InvalidFieldCount(line, "NT", 5, fields.length()))
  }
  let tag2 = match parse_int_field(line, "NT.tag2", fields[2]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let seg2 = match parse_int_field(line, "NT.seg2", fields[3]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if tag1 < 0 || seg1 <= 0 || tag2 < 0 || seg2 <= 0 {
    return Err(
      InvalidNetwork(
        line, "NT requires tag1 >= 0, seg1 >= 1, tag2 >= 0, seg2 >= 1",
      ),
    )
  }
  let y11_re = match parse_double_field(line, "NT.y11_re", fields[4]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let y11_im = match parse_opt_double(line, "NT.y11_im", fields, 5, 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let y12_re = match parse_opt_double(line, "NT.y12_re", fields, 6, 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let y12_im = match parse_opt_double(line, "NT.y12_im", fields, 7, 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let y22_re = match parse_opt_double(line, "NT.y22_re", fields, 8, 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let y22_im = match parse_opt_double(line, "NT.y22_im", fields, 9, 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok(
    Network({
      tag1,
      seg1,
      tag2,
      seg2,
      y11_re,
      y11_im,
      y12_re,
      y12_im,
      y22_re,
      y22_im,
    }),
  )
}

///|
fn parse_tl(
  line : Int32,
  fields : Array[String],
) -> Result[TransmissionLineCard, NecError] {
  if fields.length() < 5 {
    return Err(InvalidFieldCount(line, "TL", 5, fields.length()))
  }
  let tag1 = match parse_int_field(line, "TL.tag1", fields[0]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let seg1 = match parse_int_field(line, "TL.seg1", fields[1]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let tag2 = match parse_int_field(line, "TL.tag2", fields[2]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let seg2 = match parse_int_field(line, "TL.seg2", fields[3]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if tag1 < 0 || seg1 <= 0 || tag2 < 0 || seg2 <= 0 {
    return Err(
      InvalidNetwork(
        line, "TL requires tag1 >= 0, seg1 >= 1, tag2 >= 0, seg2 >= 1",
      ),
    )
  }
  let z0_ohm = match parse_double_field(line, "TL.z0", fields[4]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if z0_ohm == 0.0 {
    return Err(
      InvalidNetwork(
        line, "TL characteristic impedance Z0 must be non-zero (negative Z0 indicates crossed 180-deg line)",
      ),
    )
  }
  let length_m = match parse_opt_double(line, "TL.length", fields, 5, 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if length_m < 0.0 {
    return Err(
      InvalidNetwork(
        line, "TL length_m must be >= 0 (0 uses straight-line distance between ports)",
      ),
    )
  }
  let y1_re = match parse_opt_double(line, "TL.y1_re", fields, 6, 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let y1_im = match parse_opt_double(line, "TL.y1_im", fields, 7, 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let y2_re = match parse_opt_double(line, "TL.y2_re", fields, 8, 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let y2_im = match parse_opt_double(line, "TL.y2_im", fields, 9, 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if y1_re < 0.0 || y2_re < 0.0 {
    return Err(
      InvalidNetwork(
        line, "TL passive shunt termination conductances y1_re and y2_re must be >= 0",
      ),
    )
  }
  Ok({ tag1, seg1, tag2, seg2, z0_ohm, length_m, y1_re, y1_im, y2_re, y2_im, })
}

///|
fn parse_near_field(
  line : Int32,
  mnem : String,
  is_magnetic : Bool,
  fields : Array[String],
) -> Result[NearFieldCard, NecError] {
  if fields.length() < 7 {
    return Err(InvalidFieldCount(line, mnem, 7, fields.length()))
  }
  let coord_type = match parse_int_field(line, mnem + ".coord", fields[0]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if coord_type != 0 && coord_type != 1 {
    return Err(
      InvalidNearField(
        line,
        mnem +
        " coordinate type must be 0 (rectangular) or 1 (spherical); got " +
        coord_type.to_string(),
      ),
    )
  }
  let nx = match parse_int_field(line, mnem + ".nx", fields[1]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let ny = match parse_int_field(line, mnem + ".ny", fields[2]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let nz = match parse_int_field(line, mnem + ".nz", fields[3]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if nx <= 0 || ny <= 0 || nz <= 0 {
    return Err(
      InvalidNearField(line, mnem + " grid counts nx, ny, nz must be >= 1"),
    )
  }
  let x0 = match parse_double_field(line, mnem + ".x0", fields[4]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let y0 = match parse_double_field(line, mnem + ".y0", fields[5]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let z0 = match parse_double_field(line, mnem + ".z0", fields[6]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let dx = match parse_opt_double(line, mnem + ".dx", fields, 7, 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let dy = match parse_opt_double(line, mnem + ".dy", fields, 8, 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let dz = match parse_opt_double(line, mnem + ".dz", fields, 9, 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if coord_type == 1 && x0 < 0.0 {
    return Err(
      InvalidNearField(line, mnem + " spherical radius r0 must be >= 0"),
    )
  }
  Ok({ is_magnetic, coord_type, nx, ny, nz, x0, y0, z0, dx, dy, dz, })
}

///|
fn parse_ld(line : Int32, fields : Array[String]) -> Result[LoadCard, NecError] {
  if fields.length() < 1 {
    return Err(InvalidFieldCount(line, "LD", 1, fields.length()))
  }
  let ld_type = match parse_int_field(line, "LD.type", fields[0]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if ld_type == -1 {
    return Ok({ kind: ClearLoads, tag: 0, seg_start: 0, seg_end: 0, })
  }
  if fields.length() < 5 {
    return Err(InvalidFieldCount(line, "LD", 5, fields.length()))
  }
  let tag = match parse_int_field(line, "LD.tag", fields[1]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let seg_start = match parse_int_field(line, "LD.seg_start", fields[2]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let seg_end = match parse_int_field(line, "LD.seg_end", fields[3]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if tag < 0 || seg_start < 0 || seg_end < 0 {
    return Err(InvalidLoad(line, "LD tag, seg_start, and seg_end must be >= 0"))
  }
  if seg_start > 0 && seg_end > 0 && seg_end < seg_start {
    return Err(InvalidLoad(line, "LD seg_end must be >= seg_start"))
  }
  match ld_type {
    0 | 2 => {
      let r = match parse_double_field(line, "LD.R", fields[4]) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let l = match parse_opt_double(line, "LD.L", fields, 5, 0.0) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let c = match parse_opt_double(line, "LD.C", fields, 6, 0.0) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      if r < 0.0 || l < 0.0 || c < 0.0 {
        return Err(
          InvalidLoad(line, "LD series RLC parameters R, L, C must be >= 0"),
        )
      }
      let kind : LoadKind = if ld_type == 0 {
        SeriesRlc(r, l, c)
      } else {
        SeriesRlcPerMeter(r, l, c)
      }
      Ok({ kind, tag, seg_start, seg_end, })
    }
    1 | 3 => {
      let r = match parse_double_field(line, "LD.R", fields[4]) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let l = match parse_opt_double(line, "LD.L", fields, 5, 0.0) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let c = match parse_opt_double(line, "LD.C", fields, 6, 0.0) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      if r < 0.0 || l < 0.0 || c < 0.0 {
        return Err(
          InvalidLoad(line, "LD parallel RLC parameters R, L, C must be >= 0"),
        )
      }
      if r == 0.0 && l == 0.0 && c == 0.0 {
        return Err(
          InvalidLoad(
            line, "LD parallel RLC requires at least one non-zero component",
          ),
        )
      }
      let kind : LoadKind = if ld_type == 1 {
        ParallelRlc(r, l, c)
      } else {
        ParallelRlcPerMeter(r, l, c)
      }
      Ok({ kind, tag, seg_start, seg_end, })
    }
    4 => {
      let r = match parse_double_field(line, "LD.R", fields[4]) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let x = match parse_opt_double(line, "LD.X", fields, 5, 0.0) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      if r < 0.0 {
        return Err(InvalidLoad(line, "LD 4 passive resistance R must be >= 0"))
      }
      Ok({ kind: ComplexImpedance(r, x), tag, seg_start, seg_end, })
    }
    5 => {
      let sigma = match parse_double_field(line, "LD.sigma", fields[4]) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      if sigma <= 0.0 {
        return Err(
          InvalidLoad(
            line, "LD 5 wire conductivity sigma (S/m) must be strictly positive",
          ),
        )
      }
      Ok({ kind: WireConductivity(sigma), tag, seg_start, seg_end, })
    }
    _ =>
      Err(
        InvalidLoad(
          line,
          "unsupported LD type " +
          ld_type.to_string() +
          " (supported: -1 clear, 0/2 series RLC, 1/3 parallel RLC, 4 complex Z, 5 wire conductivity)",
        ),
      )
  }
}

///|
fn parse_gn(
  line : Int32,
  fields : Array[String],
) -> Result[GroundKind, NecError] {
  if fields.length() < 1 {
    return Err(InvalidFieldCount(line, "GN", 1, fields.length()))
  }
  let gtype = match parse_int_field(line, "GN.type", fields[0]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let nradl = match parse_opt_int(line, "GN.nradl", fields, 1, 0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if nradl != 0 {
    return Err(
      InvalidGround(
        line,
        "finite radial wire ground screen (GN NRADL=" +
        nradl.to_string() +
        ") is unsupported (fail-closed)",
      ),
    )
  }
  if gtype == -1 {
    Ok(FreeSpace)
  } else if gtype == 1 {
    Ok(PerfectGround)
  } else {
    Err(
      InvalidGround(
        line,
        "unsupported GN type " +
        gtype.to_string() +
        " (supported: -1 free space, 1 perfect PEC ground plane)",
      ),
    )
  }
}

///|
fn parse_fr(
  line : Int32,
  fields : Array[String],
) -> Result[FrequencyCard, NecError] {
  if fields.length() < 5 {
    return Err(InvalidFieldCount(line, "FR", 5, fields.length()))
  }
  let mode_code = match parse_int_field(line, "FR.mode", fields[0]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let count = match parse_int_field(line, "FR.count", fields[1]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let i3 = match parse_int_field(line, "FR.i3", fields[2]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let i4 = match parse_int_field(line, "FR.i4", fields[3]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if i3 != 0 || i4 != 0 {
    return Err(InvalidFrequency(line, "FR reserved fields I3 and I4 must be 0"))
  }
  let start_mhz = match parse_double_field(line, "FR.start_mhz", fields[4]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let step = match parse_opt_double(line, "FR.step", fields, 5, 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if count <= 0 {
    return Err(InvalidFrequency(line, "FR frequency count must be >= 1"))
  }
  if start_mhz <= 0.0 {
    return Err(InvalidFrequency(line, "FR start frequency (MHz) must be > 0"))
  }
  let mode : FrequencySweepMode = match mode_code {
    0 => {
      if count > 1 && start_mhz + (count - 1).to_double() * step <= 0.0 {
        return Err(
          InvalidFrequency(
            line, "FR linear sweep reaches non-positive frequency",
          ),
        )
      }
      Linear
    }
    1 => {
      if count > 1 && step <= 0.0 {
        return Err(
          InvalidFrequency(line, "FR multiplicative sweep factor must be > 0"),
        )
      }
      Multiplicative
    }
    _ =>
      return Err(
        InvalidFrequency(
          line,
          "unsupported FR mode " +
          mode_code.to_string() +
          " (expected 0 linear or 1 multiplicative)",
        ),
      )
  }
  Ok({ mode, count, start_mhz, step, })
}

///|
fn parse_rp(
  line : Int32,
  fields : Array[String],
) -> Result[PatternCard, NecError] {
  if fields.length() < 8 {
    return Err(InvalidFieldCount(line, "RP", 8, fields.length()))
  }
  let mode = match parse_int_field(line, "RP.mode", fields[0]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if mode != 0 {
    return Err(
      InvalidPattern(
        line,
        "only RP mode 0 (normal far-field pattern) is supported; got " +
        mode.to_string(),
      ),
    )
  }
  let n_theta = match parse_int_field(line, "RP.n_theta", fields[1]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let n_phi = match parse_int_field(line, "RP.n_phi", fields[2]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let xnda = match parse_int_field(line, "RP.xnda", fields[3]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if xnda < 0 || xnda > 9999 {
    return Err(
      InvalidPattern(
        line,
        "RP XNDA code must be a 4-digit NEC-2 code (0000..1212); got " +
        xnda.to_string(),
      ),
    )
  }
  let dx = xnda / 1000
  let dn = xnda / 100 % 10
  let dd = xnda / 10 % 10
  let da = xnda % 10
  if dx > 1 || dn > 5 || dd > 1 || da > 2 {
    return Err(
      InvalidPattern(
        line,
        "RP XNDA digits out of NEC-2 range (X<=1, N<=5, D<=1, A<=2); got " +
        xnda.to_string(),
      ),
    )
  }
  let theta_start_deg = match
    parse_double_field(line, "RP.theta_start", fields[4]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let phi_start_deg = match
    parse_double_field(line, "RP.phi_start", fields[5]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let theta_step_deg = match
    parse_double_field(line, "RP.theta_step", fields[6]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let phi_step_deg = match parse_double_field(line, "RP.phi_step", fields[7]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if n_theta <= 0 || n_phi <= 0 {
    return Err(InvalidPattern(line, "RP n_theta and n_phi must be >= 1"))
  }
  Ok({
    n_theta,
    n_phi,
    xnda,
    theta_start_deg,
    phi_start_deg,
    theta_step_deg,
    phi_step_deg,
  })
}

///|
/// Fail-closed parser for standard NEC-2 `.nec` ASCII card decks.
/// Handles UTF-8 BOM, CRLF/LF line endings, case-insensitive 2-letter mnemonics,
/// whitespace/comma delimiters, and Fortran `D` exponents with 1-based line diagnostics.
pub fn parse_nec(text : String) -> Result[NecDeck, NecError] {
  if text.trim().length() == 0 {
    return Err(EmptyInput)
  }
  let lines = split_lines_strip_bom(text)
  let comments : Array[String] = []
  let geometry_cards : Array[GeometryCard] = []
  let excitations : Array[ExcitationCard] = []
  let mut plane_wave : PlaneWaveCard? = None
  let loads : Array[LoadCard] = []
  let networks : Array[NetworkCard] = []
  let transmission_lines : Array[TransmissionLineCard] = []
  let near_fields : Array[NearFieldCard] = []
  let mut ge_flag : GroundEndFlag = FreeSpace
  let mut saw_ge = false
  let mut saw_en = false
  let mut saw_comments_end = false
  let mut ground : GroundKind = FreeSpace
  let mut saw_gn = false
  let mut frequency : FrequencyCard? = None
  let mut pattern : PatternCard? = None
  let mut pending_gc_line : Int32 = 0

  let mut idx = 0
  while idx < lines.length() {
    let line_no = idx + 1
    let raw = lines[idx]
    let trimmed = raw.trim().to_owned()
    if trimmed.length() == 0 {
      idx = idx + 1
      continue
    }
    if trimmed.length() < 2 {
      return Err(
        InvalidCard(
          line_no,
          "card mnemonic must be 2 characters: '" + trimmed + "'",
        ),
      )
    }
    let mnem = to_upper_ascii(slice_str(trimmed, 0, 2))
    let rest = if trimmed.length() > 2 {
      slice_str(trimmed, 2, trimmed.length())
    } else {
      ""
    }
    // Check mnemonic boundary: 3rd character (if present) must be space, tab, or comma (except CM/CE free text)
    if mnem != "CM" && mnem != "CE" && rest.length() > 0 {
      let c2 = rest[0].to_int()
      if !is_delimiter(c2) && c2 != 33 && c2 != 39 && c2 != 35 {
        return Err(
          InvalidCard(
            line_no,
            "invalid card token '" +
            trimmed +
            "' (expected 2-letter NEC-2 mnemonic)",
          ),
        )
      }
    }

    if saw_en {
      return Err(
        InvalidCard(
          line_no,
          "unexpected card '" + mnem + "' after EN (End of Run)",
        ),
      )
    }

    if pending_gc_line > 0 && mnem != "GC" {
      return Err(
        InvalidGeometry(
          pending_gc_line, "GW card with radius 0 must be immediately followed by a GC taper card",
        ),
      )
    }

    if mnem == "CM" {
      if saw_comments_end || geometry_cards.length() > 0 || saw_ge {
        return Err(
          InvalidCard(
            line_no, "CM comment card is only valid in the deck header before CE/geometry",
          ),
        )
      }
      comments.push(rest.trim().to_owned())
    } else if mnem == "CE" {
      if saw_comments_end || geometry_cards.length() > 0 || saw_ge {
        return Err(
          InvalidCard(
            line_no, "CE comment-end card is only valid once before geometry cards",
          ),
        )
      }
      saw_comments_end = true
      let ce_txt = rest.trim().to_owned()
      if ce_txt.length() > 0 {
        comments.push(ce_txt)
      }
    } else if !saw_ge {
      let fields = tokenize_fields(rest)
      if mnem == "GW" {
        match parse_gw(line_no, fields) {
          Ok(card) => {
            if card.radius == 0.0 {
              pending_gc_line = line_no
            }
            geometry_cards.push(Gw(card))
          }
          Err(e) => return Err(e)
        }
      } else if mnem == "GC" {
        if pending_gc_line == 0 || geometry_cards.length() == 0 {
          return Err(
            InvalidCard(
              line_no, "GC taper continuation card must immediately follow a GW card with radius 0",
            ),
          )
        }
        let gc = match parse_gc(line_no, fields) {
          Ok(c) => c
          Err(e) => return Err(e)
        }
        let last_idx = geometry_cards.length() - 1
        match geometry_cards[last_idx] {
          Gw(w) => geometry_cards[last_idx] = Gw({ ..w, taper: Some(gc), })
          _ =>
            return Err(
              InvalidCard(line_no, "GC card must immediately follow GW"),
            )
        }
        pending_gc_line = 0
      } else if mnem == "GA" {
        match parse_ga(line_no, fields) {
          Ok(card) => geometry_cards.push(Ga(card))
          Err(e) => return Err(e)
        }
      } else if mnem == "GH" {
        match parse_gh(line_no, fields) {
          Ok(card) => geometry_cards.push(Gh(card))
          Err(e) => return Err(e)
        }
      } else if mnem == "GM" {
        match parse_gm(line_no, fields) {
          Ok(card) => geometry_cards.push(Gm(card))
          Err(e) => return Err(e)
        }
      } else if mnem == "GR" {
        match parse_gr(line_no, fields) {
          Ok(card) => geometry_cards.push(Gr(card))
          Err(e) => return Err(e)
        }
      } else if mnem == "GX" {
        match parse_gx(line_no, fields) {
          Ok(card) => geometry_cards.push(Gx(card))
          Err(e) => return Err(e)
        }
      } else if mnem == "GS" {
        match parse_gs(line_no, fields) {
          Ok(card) => geometry_cards.push(Gs(card))
          Err(e) => return Err(e)
        }
      } else if mnem == "GE" {
        let gp = match parse_opt_int(line_no, "GE.gp_flag", fields, 0, 0) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if gp == 0 {
          ge_flag = FreeSpace
        } else if gp == 1 {
          ge_flag = PecGroundImage
        } else if gp == -1 {
          ge_flag = PecGroundUnconnected
        } else {
          return Err(
            InvalidGround(
              line_no,
              "unsupported GE ground flag " +
              gp.to_string() +
              " (supported: 0 free space, 1 PEC ground image, -1 PEC ground unconnected)",
            ),
          )
        }
        saw_ge = true
      } else if mnem == "EX" ||
        mnem == "LD" ||
        mnem == "NT" ||
        mnem == "TL" ||
        mnem == "GN" ||
        mnem == "FR" ||
        mnem == "RP" ||
        mnem == "NE" ||
        mnem == "NH" ||
        mnem == "EN" ||
        mnem == "XQ" {
        return Err(
          InvalidCard(
            line_no,
            "control card '" + mnem + "' encountered before GE (Geometry End)",
          ),
        )
      } else {
        return Err(UnsupportedCard(line_no, mnem))
      }
    } else {
      let fields = tokenize_fields(rest)
      if mnem == "EX" {
        match parse_ex(line_no, fields) {
          Ok(Voltage(card)) =>
            match plane_wave {
              Some(_) =>
                return Err(
                  InvalidExcitation(
                    line_no, "cannot mix EX 0 voltage sources with EX 1 incident plane wave in the same deck",
                  ),
                )
              None => excitations.push(card)
            }
          Ok(PlaneWave(pw)) => {
            if excitations.length() > 0 {
              return Err(
                InvalidExcitation(
                  line_no, "cannot mix EX 1 incident plane wave with EX 0 voltage sources in the same deck",
                ),
              )
            }
            plane_wave = Some(pw)
          }
          Err(e) => return Err(e)
        }
      } else if mnem == "LD" {
        match parse_ld(line_no, fields) {
          Ok(card) => loads.push(card)
          Err(e) => return Err(e)
        }
      } else if mnem == "NT" {
        match parse_nt(line_no, fields) {
          Ok(ClearNetworks) => {
            networks.clear()
            transmission_lines.clear()
          }
          Ok(Network(card)) => networks.push(card)
          Err(e) => return Err(e)
        }
      } else if mnem == "TL" {
        match parse_tl(line_no, fields) {
          Ok(card) => transmission_lines.push(card)
          Err(e) => return Err(e)
        }
      } else if mnem == "GN" {
        match parse_gn(line_no, fields) {
          Ok(gk) => {
            ground = gk
            saw_gn = true
          }
          Err(e) => return Err(e)
        }
      } else if mnem == "FR" {
        match parse_fr(line_no, fields) {
          Ok(fc) => frequency = Some(fc)
          Err(e) => return Err(e)
        }
      } else if mnem == "RP" {
        match parse_rp(line_no, fields) {
          Ok(pc) => pattern = Some(pc)
          Err(e) => return Err(e)
        }
      } else if mnem == "NE" {
        match parse_near_field(line_no, "NE", false, fields) {
          Ok(nf) => near_fields.push(nf)
          Err(e) => return Err(e)
        }
      } else if mnem == "NH" {
        match parse_near_field(line_no, "NH", true, fields) {
          Ok(nf) => near_fields.push(nf)
          Err(e) => return Err(e)
        }
      } else if mnem == "XQ" {
        let opt = match parse_opt_int(line_no, "XQ.opt", fields, 0, 0) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if opt != 0 {
          return Err(
            InvalidCard(
              line_no,
              "unsupported XQ option " + opt.to_string() + " (expected 0)",
            ),
          )
        }
      } else if mnem == "EN" {
        saw_en = true
      } else if mnem == "GW" ||
        mnem == "GC" ||
        mnem == "GA" ||
        mnem == "GH" ||
        mnem == "GM" ||
        mnem == "GR" ||
        mnem == "GX" ||
        mnem == "GS" ||
        mnem == "GE" {
        return Err(
          InvalidCard(
            line_no,
            "geometry card '" + mnem + "' encountered after GE",
          ),
        )
      } else {
        return Err(UnsupportedCard(line_no, mnem))
      }
    }
    idx = idx + 1
  }

  if pending_gc_line > 0 {
    return Err(
      InvalidGeometry(
        pending_gc_line, "GW card with radius 0 requires an immediately following GC taper card",
      ),
    )
  }
  if !saw_ge {
    return Err(MissingGeometryEnd)
  }
  if !saw_en {
    return Err(MissingDeckEnd)
  }

  // Reconcile GE and GN consistency: fail closed if GE 1 / GE -1 contradicts explicit GN -1
  if saw_gn {
    match (ge_flag, ground) {
      (PecGroundImage | PecGroundUnconnected, FreeSpace) =>
        return Err(
          InvalidGround(
            lines.length(),
            "conflicting ground specification: GE 1/-1 (PEC ground) with GN -1 (free space)",
          ),
        )
      (PecGroundImage | PecGroundUnconnected, PerfectGround) => ()
      (FreeSpace, FreeSpace) => ()
      (FreeSpace, PerfectGround) => ()
    }
  } else {
    match ge_flag {
      PecGroundImage | PecGroundUnconnected => ground = PerfectGround
      FreeSpace => ground = FreeSpace
    }
  }

  let freq_card : FrequencyCard = match frequency {
    Some(fc) => fc
    None => { mode: Linear, count: 1, start_mhz: 299.792458, step: 0.0, }
  }

  Ok({
    comments,
    geometry_cards,
    ge_flag,
    excitations,
    plane_wave,
    loads,
    networks,
    transmission_lines,
    ground,
    frequency: freq_card,
    pattern,
    near_fields,
  })
}

///|
fn decode_utf16_bytes(
  data : Bytes,
  big_endian : Bool,
) -> Result[String, NecError] {
  let len = data.length()
  if (len - 2) % 2 != 0 {
    return Err(
      InvalidEncoding(
        "UTF-16 byte stream has odd payload length (" +
        (len - 2).to_string() +
        " bytes)",
      ),
    )
  }
  let sb = StringBuilder(capacity=(len - 2) / 2)
  let mut i = 2
  while i < len {
    let b0 = data[i].to_int()
    let b1 = data[i + 1].to_int()
    let cu = if big_endian { (b0 << 8) | b1 } else { b0 | (b1 << 8) }
    if cu >= 0xD800 && cu <= 0xDBFF {
      if i + 3 >= len {
        return Err(InvalidEncoding("truncated UTF-16 high surrogate at EOF"))
      }
      let nb0 = data[i + 2].to_int()
      let nb1 = data[i + 3].to_int()
      let lo = if big_endian { (nb0 << 8) | nb1 } else { nb0 | (nb1 << 8) }
      if lo < 0xDC00 || lo > 0xDFFF {
        return Err(
          InvalidEncoding("unpaired UTF-16 high surrogate in NEC-2 input"),
        )
      }
      let cp = 0x10000 + (((cu - 0xD800) << 10) | (lo - 0xDC00))
      sb.write_char(cp.unsafe_to_char())
      i = i + 4
    } else if cu >= 0xDC00 && cu <= 0xDFFF {
      return Err(
        InvalidEncoding("unexpected UTF-16 low surrogate in NEC-2 input"),
      )
    } else {
      sb.write_char(cu.unsafe_to_char())
      i = i + 2
    }
  }
  Ok(sb.to_string())
}

///|
fn decode_strict_utf8_bytes(
  data : Bytes,
  start : Int32,
) -> Result[String, NecError] {
  let len = data.length()
  let sb = StringBuilder(capacity=len - start)
  let mut i = start
  while i < len {
    let b0 = data[i].to_int()
    if b0 < 0x80 {
      sb.write_char(b0.unsafe_to_char())
      i = i + 1
    } else if b0 >= 0xC2 && b0 <= 0xDF {
      if i + 1 >= len {
        return Err(InvalidEncoding("truncated 2-byte UTF-8 sequence"))
      }
      let b1 = data[i + 1].to_int()
      if (b1 & 0xC0) != 0x80 {
        return Err(
          InvalidEncoding(
            "invalid UTF-8 continuation byte at offset " + (i + 1).to_string(),
          ),
        )
      }
      let cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F)
      sb.write_char(cp.unsafe_to_char())
      i = i + 2
    } else if b0 >= 0xE0 && b0 <= 0xEF {
      if i + 2 >= len {
        return Err(InvalidEncoding("truncated 3-byte UTF-8 sequence"))
      }
      let b1 = data[i + 1].to_int()
      let b2 = data[i + 2].to_int()
      if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 {
        return Err(
          InvalidEncoding(
            "invalid 3-byte UTF-8 continuation at offset " + i.to_string(),
          ),
        )
      }
      if b0 == 0xE0 && b1 < 0xA0 {
        return Err(
          InvalidEncoding(
            "overlong 3-byte UTF-8 sequence at offset " + i.to_string(),
          ),
        )
      }
      if b0 == 0xED && b1 >= 0xA0 {
        return Err(
          InvalidEncoding(
            "UTF-8 encoded surrogate codepoint at offset " + i.to_string(),
          ),
        )
      }
      let cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
      sb.write_char(cp.unsafe_to_char())
      i = i + 3
    } else if b0 >= 0xF0 && b0 <= 0xF4 {
      if i + 3 >= len {
        return Err(InvalidEncoding("truncated 4-byte UTF-8 sequence"))
      }
      let b1 = data[i + 1].to_int()
      let b2 = data[i + 2].to_int()
      let b3 = data[i + 3].to_int()
      if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 || (b3 & 0xC0) != 0x80 {
        return Err(
          InvalidEncoding(
            "invalid 4-byte UTF-8 continuation at offset " + i.to_string(),
          ),
        )
      }
      if (b0 == 0xF0 && b1 < 0x90) || (b0 == 0xF4 && b1 > 0x8F) {
        return Err(
          InvalidEncoding(
            "out-of-range 4-byte UTF-8 sequence at offset " + i.to_string(),
          ),
        )
      }
      let cp = ((b0 & 0x07) << 18) |
        ((b1 & 0x3F) << 12) |
        ((b2 & 0x3F) << 6) |
        (b3 & 0x3F)
      sb.write_char(cp.unsafe_to_char())
      i = i + 4
    } else {
      return Err(
        InvalidEncoding("invalid UTF-8 lead byte at offset " + i.to_string()),
      )
    }
  }
  Ok(sb.to_string())
}

///|
/// Pure-MoonBit fail-closed NEC-2 byte parser supporting UTF-8 (with or without BOM),
/// UTF-16 LE BOM (`0xFF 0xFE`), UTF-16 BE BOM (`0xFE 0xFF`), CRLF/LF, and Fortran `D` exponents.
/// Rejects invalid UTF-8 sequences, overlong encodings, UTF-8 surrogates, and odd-length UTF-16 streams.
pub fn parse_nec_bytes(data : Bytes) -> Result[NecDeck, NecError] {
  let len = data.length()
  if len == 0 {
    return Err(EmptyInput)
  }
  let text_res : Result[String, NecError] = if len >= 3 &&
    data[0].to_int() == 0xEF &&
    data[1].to_int() == 0xBB &&
    data[2].to_int() == 0xBF {
    decode_strict_utf8_bytes(data, 3)
  } else if len >= 2 && data[0].to_int() == 0xFF && data[1].to_int() == 0xFE {
    decode_utf16_bytes(data, false)
  } else if len >= 2 && data[0].to_int() == 0xFE && data[1].to_int() == 0xFF {
    decode_utf16_bytes(data, true)
  } else {
    decode_strict_utf8_bytes(data, 0)
  }
  match text_res {
    Ok(text) => parse_nec(text)
    Err(e) => Err(e)
  }
}
