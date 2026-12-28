///|
priv struct RawSegment {
  tag : Int32
  seg_in_tag : Int32
  p1 : Vec3
  p2 : Vec3
  radius : Double
}

///|
fn v_add(a : Vec3, b : Vec3) -> Vec3 {
  { x: a.x + b.x, y: a.y + b.y, z: a.z + b.z, }
}

///|
fn v_sub(a : Vec3, b : Vec3) -> Vec3 {
  { x: a.x - b.x, y: a.y - b.y, z: a.z - b.z, }
}

///|
fn v_scale(s : Double, a : Vec3) -> Vec3 {
  { x: s * a.x, y: s * a.y, z: s * a.z, }
}

///|
fn v_dot(a : Vec3, b : Vec3) -> Double {
  a.x * b.x + a.y * b.y + a.z * b.z
}

///|
fn v_norm(a : Vec3) -> Double {
  v_dot(a, a).sqrt()
}

///|
fn v_dist(a : Vec3, b : Vec3) -> Double {
  v_norm(v_sub(a, b))
}

///|
fn v_mid(a : Vec3, b : Vec3) -> Vec3 {
  { x: 0.5 * (a.x + b.x), y: 0.5 * (a.y + b.y), z: 0.5 * (a.z + b.z), }
}

///|
/// Apply NEC-2 right-handed Euler rotation (X, then Y, then Z) followed by translation `(dx, dy, dz)`.
fn transform_point(
  p : Vec3,
  rx_rad : Double,
  ry_rad : Double,
  rz_rad : Double,
  dx : Double,
  dy : Double,
  dz : Double,
) -> Vec3 {
  let cx = @math.cos(rx_rad)
  let sx = @math.sin(rx_rad)
  let cy = @math.cos(ry_rad)
  let sy = @math.sin(ry_rad)
  let cz = @math.cos(rz_rad)
  let sz = @math.sin(rz_rad)
  // Rotate around X
  let x1 = p.x
  let y1 = cx * p.y - sx * p.z
  let z1 = sx * p.y + cx * p.z
  // Rotate around Y
  let x2 = cy * x1 + sy * z1
  let y2 = y1
  let z2 = -sy * x1 + cy * z1
  // Rotate around Z, then translate
  let x3 = cz * x2 - sz * y2 + dx
  let y3 = sz * x2 + cz * y2 + dy
  let z3 = z2 + dz
  { x: x3, y: y3, z: z3, }
}

///|
fn expand_gw(w : WireCard, out : Array[RawSegment]) -> Unit {
  let p_start = vec3(w.x1, w.y1, w.z1)
  let p_end = vec3(w.x2, w.y2, w.z2)
  let delta = v_sub(p_end, p_start)
  let n_f = w.segments.to_double()
  match w.taper {
    None => {
      let mut i = 0
      while i < w.segments {
        let t0 = i.to_double() / n_f
        let t1 = (i + 1).to_double() / n_f
        out.push({
          tag: w.tag,
          seg_in_tag: i + 1,
          p1: v_add(p_start, v_scale(t0, delta)),
          p2: v_add(p_start, v_scale(t1, delta)),
          radius: w.radius,
        })
        i = i + 1
      }
    }
    Some(tc) => {
      let rdel = tc.length_ratio
      let s1_frac = if (rdel - 1.0).abs() <= 1.0e-12 {
        1.0 / n_f
      } else {
        (1.0 - rdel) / (1.0 - @math.pow(rdel, n_f))
      }
      let rad_ratio = if w.segments <= 1 {
        1.0
      } else {
        @math.pow(tc.radius_end / tc.radius_start, 1.0 / (n_f - 1.0))
      }
      let mut t_cur = 0.0
      let mut step = s1_frac
      let mut rad = tc.radius_start
      let mut i = 0
      while i < w.segments {
        let t_next = if i + 1 == w.segments { 1.0 } else { t_cur + step }
        out.push({
          tag: w.tag,
          seg_in_tag: i + 1,
          p1: v_add(p_start, v_scale(t_cur, delta)),
          p2: v_add(p_start, v_scale(t_next, delta)),
          radius: rad,
        })
        t_cur = t_next
        step = step * rdel
        rad = rad * rad_ratio
        i = i + 1
      }
    }
  }
}

///|
fn expand_ga(a : ArcCard, out : Array[RawSegment]) -> Unit {
  // NEC-2 GA specification: circular arc in the X-Z plane centered at the origin:
  // x(ang) = R * cos(ang), y = 0, z(ang) = R * sin(ang)
  let a1 = a.angle1_deg * DEG_TO_RAD
  let a2 = a.angle2_deg * DEG_TO_RAD
  let da = (a2 - a1) / a.segments.to_double()
  let mut i = 0
  while i < a.segments {
    let th0 = a1 + i.to_double() * da
    let th1 = a1 + (i + 1).to_double() * da
    let p1 = vec3(
      a.arc_radius * @math.cos(th0),
      0.0,
      a.arc_radius * @math.sin(th0),
    )
    let p2 = vec3(
      a.arc_radius * @math.cos(th1),
      0.0,
      a.arc_radius * @math.sin(th1),
    )
    out.push({ tag: a.tag, seg_in_tag: i + 1, p1, p2, radius: a.wire_radius, })
    i = i + 1
  }
}

///|
fn expand_gh(h : HelixCard, out : Array[RawSegment]) -> Unit {
  // NEC-2 GH specification: right-handed (spacing > 0) or left-handed (spacing < 0)
  // helix/spiral along the +Z axis with linear interpolation of elliptical radii.
  let turns = h.total_length / h.turn_spacing
  let total_angle = 2.0 * PI * turns
  let n_f = h.segments.to_double()
  let mut i = 0
  while i < h.segments {
    let u0 = i.to_double() / n_f
    let u1 = (i + 1).to_double() / n_f
    let rx0 = h.rx_start + u0 * (h.rx_end - h.rx_start)
    let ry0 = h.ry_start + u0 * (h.ry_end - h.ry_start)
    let ang0 = u0 * total_angle
    let p1 = vec3(
      rx0 * @math.cos(ang0),
      ry0 * @math.sin(ang0),
      u0 * h.total_length,
    )

    let rx1 = h.rx_start + u1 * (h.rx_end - h.rx_start)
    let ry1 = h.ry_start + u1 * (h.ry_end - h.ry_start)
    let ang1 = u1 * total_angle
    let p2 = vec3(
      rx1 * @math.cos(ang1),
      ry1 * @math.sin(ang1),
      u1 * h.total_length,
    )

    out.push({ tag: h.tag, seg_in_tag: i + 1, p1, p2, radius: h.wire_radius, })
    i = i + 1
  }
}

///|
fn apply_gm(m : TransformCard, segs : Array[RawSegment]) -> Unit {
  let rx = m.rot_x_deg * DEG_TO_RAD
  let ry = m.rot_y_deg * DEG_TO_RAD
  let rz = m.rot_z_deg * DEG_TO_RAD
  let orig_len = segs.length()
  if m.num_new == 0 {
    // Move existing segments with tag >= start_tag in place
    let mut i = 0
    while i < orig_len {
      let s = segs[i]
      if m.start_tag == 0 || s.tag >= m.start_tag {
        let new_tag = if s.tag > 0 { s.tag + m.tag_increment } else { 0 }
        segs[i] = {
          tag: new_tag,
          seg_in_tag: s.seg_in_tag,
          p1: transform_point(s.p1, rx, ry, rz, m.dx, m.dy, m.dz),
          p2: transform_point(s.p2, rx, ry, rz, m.dx, m.dy, m.dz),
          radius: s.radius,
        }
      }
      i = i + 1
    }
  } else {
    // Replicate segments with tag >= start_tag `num_new` times iteratively
    let mut prev_batch : Array[RawSegment] = []
    let mut i = 0
    while i < orig_len {
      let s = segs[i]
      if m.start_tag == 0 || s.tag >= m.start_tag {
        prev_batch.push(s)
      }
      i = i + 1
    }
    let mut rep = 0
    while rep < m.num_new {
      let next_batch : Array[RawSegment] = []
      for s in prev_batch {
        let new_tag = if s.tag > 0 { s.tag + m.tag_increment } else { 0 }
        let moved : RawSegment = {
          tag: new_tag,
          seg_in_tag: s.seg_in_tag,
          p1: transform_point(s.p1, rx, ry, rz, m.dx, m.dy, m.dz),
          p2: transform_point(s.p2, rx, ry, rz, m.dx, m.dy, m.dz),
          radius: s.radius,
        }
        segs.push(moved)
        next_batch.push(moved)
      }
      prev_batch = next_batch
      rep = rep + 1
    }
  }
}

///|
fn apply_gr(g : CylindricalSymmetryCard, segs : Array[RawSegment]) -> Unit {
  let orig_len = segs.length()
  let d_ang = 2.0 * PI / g.num_copies.to_double()
  let mut copy = 1
  while copy < g.num_copies {
    let ang = copy.to_double() * d_ang
    let ca = @math.cos(ang)
    let sa = @math.sin(ang)
    let tag_off = copy * g.tag_increment
    let mut i = 0
    while i < orig_len {
      let s = segs[i]
      let new_tag = if s.tag > 0 { s.tag + tag_off } else { 0 }
      let np1 = vec3(
        ca * s.p1.x - sa * s.p1.y,
        sa * s.p1.x + ca * s.p1.y,
        s.p1.z,
      )
      let np2 = vec3(
        ca * s.p2.x - sa * s.p2.y,
        sa * s.p2.x + ca * s.p2.y,
        s.p2.z,
      )
      segs.push({
        tag: new_tag,
        seg_in_tag: s.seg_in_tag,
        p1: np1,
        p2: np2,
        radius: s.radius,
      })
      i = i + 1
    }
    copy = copy + 1
  }
}

///|
fn apply_gx(g : ReflectionCard, segs : Array[RawSegment]) -> Unit {
  // NEC-2 UCID-18834 reflection order: Z plane (XY), then Y plane (XZ), then X plane (YZ),
  // doubling tag_increment after each reflection pass to keep reflected tags unique.
  let mut inc = g.tag_increment
  if g.reflect_z {
    let n0 = segs.length()
    let mut i = 0
    while i < n0 {
      let s = segs[i]
      let new_tag = if s.tag > 0 { s.tag + inc } else { 0 }
      segs.push({
        tag: new_tag,
        seg_in_tag: s.seg_in_tag,
        p1: vec3(s.p1.x, s.p1.y, -s.p1.z),
        p2: vec3(s.p2.x, s.p2.y, -s.p2.z),
        radius: s.radius,
      })
      i = i + 1
    }
    inc = inc * 2
  }
  if g.reflect_y {
    let n0 = segs.length()
    let mut i = 0
    while i < n0 {
      let s = segs[i]
      let new_tag = if s.tag > 0 { s.tag + inc } else { 0 }
      segs.push({
        tag: new_tag,
        seg_in_tag: s.seg_in_tag,
        p1: vec3(s.p1.x, -s.p1.y, s.p1.z),
        p2: vec3(s.p2.x, -s.p2.y, s.p2.z),
        radius: s.radius,
      })
      i = i + 1
    }
    inc = inc * 2
  }
  if g.reflect_x {
    let n0 = segs.length()
    let mut i = 0
    while i < n0 {
      let s = segs[i]
      let new_tag = if s.tag > 0 { s.tag + inc } else { 0 }
      segs.push({
        tag: new_tag,
        seg_in_tag: s.seg_in_tag,
        p1: vec3(-s.p1.x, s.p1.y, s.p1.z),
        p2: vec3(-s.p2.x, s.p2.y, s.p2.z),
        radius: s.radius,
      })
      i = i + 1
    }
  }
}

///|
fn apply_gs(factor : Double, segs : Array[RawSegment]) -> Unit {
  let mut i = 0
  while i < segs.length() {
    let s = segs[i]
    segs[i] = {
      tag: s.tag,
      seg_in_tag: s.seg_in_tag,
      p1: v_scale(factor, s.p1),
      p2: v_scale(factor, s.p2),
      radius: s.radius * factor,
    }
    i = i + 1
  }
}

///|
/// Expand all NEC-2 geometry cards (`GW`+`GC`, `GA`, `GH`, `GM`, `GR`, `GX`, `GS`) into a validated 3D `WireMesh`.
/// Enforces positive segment lengths, thin-wire radius validity (`0 < a < length`),
/// and `z >= 0` clearance when a PEC ground plane (`GE 1` / `GE -1` / `GN 1`) is active.
pub fn build_wire_mesh(deck : NecDeck) -> Result[WireMesh, NecError] {
  let raw : Array[RawSegment] = []
  for card in deck.geometry_cards {
    match card {
      Gw(w) => expand_gw(w, raw)
      Ga(a) => expand_ga(a, raw)
      Gh(h) => expand_gh(h, raw)
      Gm(m) => apply_gm(m, raw)
      Gr(g) => apply_gr(g, raw)
      Gx(x) => apply_gx(x, raw)
      Gs(s) => apply_gs(s.factor, raw)
    }
  }
  if raw.length() == 0 {
    return Err(NoWireSegments)
  }

  let pec_ground = deck.has_pec_ground()
  let connect_ground_images = deck.connects_ground_images()
  let segments : Array[WireSegment] = []
  let mut min_x = raw[0].p1.x
  let mut min_y = raw[0].p1.y
  let mut min_z = raw[0].p1.z
  let mut max_x = raw[0].p1.x
  let mut max_y = raw[0].p1.y
  let mut max_z = raw[0].p1.z
  let mut total_len = 0.0

  let mut i = 0
  while i < raw.length() {
    let r = raw[i]
    let d = v_sub(r.p2, r.p1)
    let len = v_norm(d)
    if len <= 1.0e-12 || len.is_nan() || len.is_inf() {
      return Err(
        InvalidGeometry(
          0,
          "expanded segment #" + (i + 1).to_string() + " has zero length",
        ),
      )
    }
    if r.radius <= 0.0 || r.radius >= len {
      return Err(
        InvalidGeometry(
          0,
          "thin-wire condition violated on segment #" +
          (i + 1).to_string() +
          ": radius " +
          r.radius.to_string() +
          " m must satisfy 0 < a < segment_length (" +
          len.to_string() +
          " m)",
        ),
      )
    }
    if pec_ground && (r.p1.z < -1.0e-9 || r.p2.z < -1.0e-9) {
      return Err(
        InvalidGeometry(
          0,
          "segment #" +
          (i + 1).to_string() +
          " extends below PEC ground plane (z < 0)",
        ),
      )
    }
    let tangent = v_scale(1.0 / len, d)
    let midpoint = v_mid(r.p1, r.p2)
    segments.push({
      index: i,
      tag: r.tag,
      seg_in_tag: r.seg_in_tag,
      p1: r.p1,
      p2: r.p2,
      midpoint,
      tangent,
      length_m: len,
      radius_m: r.radius,
    })
    total_len = total_len + len

    for pt in [r.p1, r.p2] {
      if pt.x < min_x {
        min_x = pt.x
      }
      if pt.y < min_y {
        min_y = pt.y
      }
      if pt.z < min_z {
        min_z = pt.z
      }
      if pt.x > max_x {
        max_x = pt.x
      }
      if pt.y > max_y {
        max_y = pt.y
      }
      if pt.z > max_z {
        max_z = pt.z
      }
    }
    i = i + 1
  }

  Ok({
    segments,
    pec_ground,
    connect_ground_images,
    bbox_min: vec3(min_x, min_y, min_z),
    bbox_max: vec3(max_x, max_y, max_z),
    total_wire_length_m: total_len,
  })
}

///|
/// Resolve a NEC-2 `(tag, seg_in_tag)` reference to a 0-based global segment index.
/// When `tag == 0`, `seg_in_tag` addresses the 1-based global segment directly per NEC-2 spec.
pub fn resolve_segment_index(
  mesh : WireMesh,
  tag : Int32,
  seg_in_tag : Int32,
) -> Result[Int32, NecError] {
  if seg_in_tag <= 0 {
    return Err(
      InvalidExcitation(
        0,
        "1-based segment index must be >= 1, got " + seg_in_tag.to_string(),
      ),
    )
  }
  if tag == 0 {
    if seg_in_tag > mesh.segments.length() {
      return Err(
        InvalidExcitation(
          0,
          "absolute segment #" +
          seg_in_tag.to_string() +
          " out of range (mesh has " +
          mesh.segments.length().to_string() +
          " segments)",
        ),
      )
    }
    return Ok(seg_in_tag - 1)
  }
  let mut count = 0
  for s in mesh.segments {
    if s.tag == tag {
      count = count + 1
      if count == seg_in_tag {
        return Ok(s.index)
      }
    }
  }
  Err(
    InvalidExcitation(
      0,
      "tag " +
      tag.to_string() +
      " segment " +
      seg_in_tag.to_string() +
      " not found in wire mesh",
    ),
  )
}

///|
/// Resolve a NEC-2 `LD` target `(tag, seg_start, seg_end)` to a list of 0-based global segment indices.
/// Follows NEC-2 convention: `tag == 0 && seg_start == 0 && seg_end == 0` applies to all segments;
/// `tag > 0 && seg_start == 0 && seg_end == 0` applies to all segments with that tag.
pub fn resolve_load_segments(
  mesh : WireMesh,
  tag : Int32,
  seg_start : Int32,
  seg_end : Int32,
) -> Result[Array[Int32], NecError] {
  let out : Array[Int32] = []
  if tag == 0 {
    if seg_start == 0 && seg_end == 0 {
      for s in mesh.segments {
        out.push(s.index)
      }
      return Ok(out)
    }
    let start_i = if seg_start <= 0 { 1 } else { seg_start }
    let end_i = if seg_end <= 0 { start_i } else { seg_end }
    if start_i > mesh.segments.length() || end_i > mesh.segments.length() {
      return Err(
        InvalidLoad(
          0,
          "LD absolute segment range " +
          start_i.to_string() +
          ".." +
          end_i.to_string() +
          " exceeds mesh size " +
          mesh.segments.length().to_string(),
        ),
      )
    }
    let mut k = start_i
    while k <= end_i {
      out.push(k - 1)
      k = k + 1
    }
    return Ok(out)
  }
  let tag_indices : Array[Int32] = []
  for s in mesh.segments {
    if s.tag == tag {
      tag_indices.push(s.index)
    }
  }
  if tag_indices.length() == 0 {
    return Err(
      InvalidLoad(0, "LD tag " + tag.to_string() + " not found in wire mesh"),
    )
  }
  if seg_start == 0 && seg_end == 0 {
    return Ok(tag_indices)
  }
  let start_i = if seg_start <= 0 { 1 } else { seg_start }
  let end_i = if seg_end <= 0 { start_i } else { seg_end }
  if start_i > tag_indices.length() || end_i > tag_indices.length() {
    return Err(
      InvalidLoad(
        0,
        "LD tag " +
        tag.to_string() +
        " segment range " +
        start_i.to_string() +
        ".." +
        end_i.to_string() +
        " out of bounds (tag has " +
        tag_indices.length().to_string() +
        " segments)",
      ),
    )
  }
  let mut k = start_i
  while k <= end_i {
    out.push(tag_indices[k - 1])
    k = k + 1
  }
  Ok(out)
}
