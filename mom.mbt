///|
/// 4-point Gauss-Legendre quadrature nodes on `[0, 1]`.
let gl4_x : FixedArray[Double] = [
  0.06943184420297371, 0.33000947820757187, 0.6699905217924281, 0.9305681557970262,
]

///|
/// 4-point Gauss-Legendre quadrature weights on `[0, 1]`.
let gl4_w : FixedArray[Double] = [
  0.1739274225687269, 0.3260725774312731, 0.3260725774312731, 0.1739274225687269,
]

///|
/// 2-point Gauss-Legendre quadrature nodes on `[0, 1]` for well-separated far pairs.
let gl2_x : FixedArray[Double] = [0.21132486540518713, 0.7886751345948129]

///|
/// 2-point Gauss-Legendre quadrature weights on `[0, 1]`.
let gl2_w : FixedArray[Double] = [0.5, 0.5]

///|
/// 8-point Gauss-Legendre quadrature nodes on `[0, 1]` for near-field static singular integrals.
let gl8_x : FixedArray[Double] = [
  0.019855071751231912, 0.10166676129318664, 0.2372337950418355, 0.40828267875217511,
  0.59171732124782483, 0.7627662049581645, 0.89833323870681336, 0.98014492824876809,
]

///|
/// 8-point Gauss-Legendre quadrature weights on `[0, 1]`.
let gl8_w : FixedArray[Double] = [
  0.050614268145188532, 0.11119051722668721, 0.15685332293894344, 0.18134189168918083,
  0.18134189168918083, 0.15685332293894344, 0.11119051722668721, 0.050614268145188532,
]

///|
/// 16-point Gauss-Legendre quadrature nodes on `[0, 1]` for unequal-length tapered/junction near-field static integrals.
let gl16_x : FixedArray[Double] = [
  0.0052995325041750307, 0.0277124884633837, 0.067184398806084122, 0.1222977958224985,
  0.19106187779867811, 0.27099161117138632, 0.35919822461037054, 0.45249374508118129,
  0.54750625491881877, 0.64080177538962946, 0.72900838882861363, 0.80893812220132189,
  0.87770220417750155, 0.93281560119391593, 0.9722875115366163, 0.99470046749582497,
]

///|
/// 16-point Gauss-Legendre quadrature weights on `[0, 1]`.
let gl16_w : FixedArray[Double] = [
  0.013576229705877088, 0.031126761969323728, 0.047579255841246303, 0.062314485627767036,
  0.074797994408288354, 0.084578259697501323, 0.09130170752246182, 0.09472530522753432,
  0.09472530522753432, 0.09130170752246182, 0.084578259697501323, 0.074797994408288354,
  0.062314485627767036, 0.047579255841246303, 0.031126761969323728, 0.013576229705877088,
]

///|
/// Single linear half-segment piece of a dual-mesh triangle basis function.
priv struct BasisPiece {
  p0 : Vec3
  d : Vec3
  center : Vec3
  tangent : Vec3
  length : Double
  f0 : Double
  f1 : Double
  fp : Double
  radius : Double
}

///|
fn make_piece(
  p0 : Vec3,
  p1 : Vec3,
  f0 : Double,
  f1 : Double,
  fp : Double,
  radius : Double,
) -> BasisPiece {
  let d = v_sub(p1, p0)
  let length = v_norm(d)
  let tangent = if length > 0.0 {
    v_scale(1.0 / length, d)
  } else {
    vec3(0.0, 0.0, 1.0)
  }
  { p0, d, center: v_mid(p0, p1), tangent, length, f0, f1, fp, radius, }
}

///|
/// Build midpoint-centered piecewise-linear Galerkin basis functions for all wire segments.
/// Supports free ends (`I=0`), 2-segment series bends, general K-way multi-wire junctions
/// satisfying exact Kirchhoff's Current Law, and PEC ground contacts (`z=0`) with mirror continuity.
fn build_basis_functions(mesh : WireMesh) -> Array[Array[BasisPiece]] {
  let n = mesh.segments.length()
  let mut min_len = mesh.segments[0].length_m
  for s in mesh.segments {
    if s.length_m < min_len {
      min_len = s.length_m
    }
  }
  let conn_tol = if min_len * 1.0e-3 < 1.0e-6 {
    min_len * 1.0e-3
  } else {
    1.0e-6
  }
  let tol = if conn_tol < 1.0e-9 { 1.0e-9 } else { conn_tol }

  let bases : Array[Array[BasisPiece]] = []
  let mut i = 0
  while i < n {
    let seg = mesh.segments[i]
    let pieces : Array[BasisPiece] = []
    let h_self = 0.5 * seg.length_m

    // 1. Start half-segment: p1 -> midpoint
    let on_gnd_start = mesh.connect_ground_images && seg.p1.z.abs() <= tol
    if on_gnd_start {
      // Seamless continuation into mirror image across PEC plane z = 0:
      // combined real+image current is constant (f=1) with zero charge density (f'=0).
      pieces.push(make_piece(seg.p1, seg.midpoint, 1.0, 1.0, 0.0, seg.radius_m))
    } else {
      let conn : Array[(Int32, Int32)] = []
      let mut j = 0
      while j < n {
        if j != i {
          let other = mesh.segments[j]
          if v_dist(other.p1, seg.p1) <= tol {
            conn.push((j, 0))
          } else if v_dist(other.p2, seg.p1) <= tol {
            conn.push((j, 1))
          }
        }
        j = j + 1
      }
      if conn.length() == 0 {
        // Free wire end: I(p1) = 0 -> linear ramp 0..1 on p1 -> midpoint
        pieces.push(
          make_piece(seg.p1, seg.midpoint, 0.0, 1.0, 1.0 / h_self, seg.radius_m),
        )
      } else {
        // General K-way junction (K >= 2) with exact KCL and uniform charge density 1/h_sum
        let mut h_sum = h_self
        for pair in conn {
          h_sum = h_sum + 0.5 * mesh.segments[pair.0].length_m
        }
        let f_v = 1.0 - h_self / h_sum
        pieces.push(
          make_piece(seg.p1, seg.midpoint, f_v, 1.0, 1.0 / h_sum, seg.radius_m),
        )
        for pair in conn {
          let other = mesh.segments[pair.0]
          let w = 0.5 * other.length_m / h_sum
          let end_pt = if pair.1 == 0 { other.p1 } else { other.p2 }
          pieces.push(
            make_piece(
              other.midpoint,
              end_pt,
              0.0,
              w,
              1.0 / h_sum,
              other.radius_m,
            ),
          )
        }
      }
    }

    // 2. End half-segment: midpoint -> p2
    let on_gnd_end = mesh.connect_ground_images && seg.p2.z.abs() <= tol
    if on_gnd_end {
      pieces.push(make_piece(seg.midpoint, seg.p2, 1.0, 1.0, 0.0, seg.radius_m))
    } else {
      let conn : Array[(Int32, Int32)] = []
      let mut j = 0
      while j < n {
        if j != i {
          let other = mesh.segments[j]
          if v_dist(other.p1, seg.p2) <= tol {
            conn.push((j, 0))
          } else if v_dist(other.p2, seg.p2) <= tol {
            conn.push((j, 1))
          }
        }
        j = j + 1
      }
      if conn.length() == 0 {
        // Free wire end: I(p2) = 0 -> linear fall 1..0 on midpoint -> p2
        pieces.push(
          make_piece(
            seg.midpoint,
            seg.p2,
            1.0,
            0.0,
            -1.0 / h_self,
            seg.radius_m,
          ),
        )
      } else {
        let mut h_sum = h_self
        for pair in conn {
          h_sum = h_sum + 0.5 * mesh.segments[pair.0].length_m
        }
        let f_v = 1.0 - h_self / h_sum
        pieces.push(
          make_piece(seg.midpoint, seg.p2, 1.0, f_v, -1.0 / h_sum, seg.radius_m),
        )
        for pair in conn {
          let other = mesh.segments[pair.0]
          let w = 0.5 * other.length_m / h_sum
          let start_pt = if pair.1 == 0 { other.p1 } else { other.p2 }
          pieces.push(
            make_piece(
              start_pt,
              other.midpoint,
              w,
              0.0,
              -1.0 / h_sum,
              other.radius_m,
            ),
          )
        }
      }
    }

    bases.push(pieces)
    i = i + 1
  }
  bases
}

///|
/// Evaluate the Galerkin Mixed-Potential EFIE impedance integral between two linear basis pieces.
/// When `image_source == true`, reflects piece 2 across the `z = 0` PEC ground plane
/// with mirrored current vector `(-Ix, -Iy, +Iz)` and inverted image charge `-q`.
fn eval_piece_pair(
  pc1 : BasisPiece,
  pc2 : BasisPiece,
  k : Double,
  image_source : Bool,
) -> Complex {
  let q0x = pc2.p0.x
  let q0y = pc2.p0.y
  let q0z = if image_source { -pc2.p0.z } else { pc2.p0.z }
  let d2x = pc2.d.x
  let d2y = pc2.d.y
  let d2z = if image_source { -pc2.d.z } else { pc2.d.z }
  let c2x = pc2.center.x
  let c2y = pc2.center.y
  let c2z = if image_source { -pc2.center.z } else { pc2.center.z }
  let t2gx = pc2.tangent.x
  let t2gy = pc2.tangent.y
  let t2gz = if image_source { -pc2.tangent.z } else { pc2.tangent.z }
  let sgn = if image_source { -1.0 } else { 1.0 }
  let tdot = (
      pc1.tangent.x * t2gx + pc1.tangent.y * t2gy + pc1.tangent.z * t2gz
    ) *
    sgn
  let a_eff = if pc1.radius >= pc2.radius { pc1.radius } else { pc2.radius }
  let a2 = a_eff * a_eff
  let l1 = pc1.length
  let l2 = pc2.length
  let dcx = pc1.center.x - c2x
  let dcy = pc1.center.y - c2y
  let dcz = pc1.center.z - c2z
  let dist_c = (dcx * dcx + dcy * dcy + dcz * dcz).sqrt()
  let df1 = pc1.f1 - pc1.f0
  let dg2 = pc2.f1 - pc2.f0
  let fp_prod = pc1.fp * (pc2.fp * sgn)

  let mut vec_re = 0.0
  let mut vec_im = 0.0
  let mut chg_re = 0.0
  let mut chg_im = 0.0

  if dist_c >= 4.25 * (l1 + l2) {
    let mut i = 0
    while i < 2 {
      let u = gl2_x[i]
      let wu = gl2_w[i] * l1
      let r1x = pc1.p0.x + u * pc1.d.x
      let r1y = pc1.p0.y + u * pc1.d.y
      let r1z = pc1.p0.z + u * pc1.d.z
      let fv = pc1.f0 + u * df1
      let mut j = 0
      while j < 2 {
        let v = gl2_x[j]
        let wv = gl2_w[j] * l2
        let dx = r1x - (q0x + v * d2x)
        let dy = r1y - (q0y + v * d2y)
        let dz = r1z - (q0z + v * d2z)
        let r = (dx * dx + dy * dy + dz * dz + a2).sqrt()
        let kr = k * r
        let inv_r = 1.0 / r
        let g_re = @math.cos(kr) * inv_r
        let g_im = -@math.sin(kr) * inv_r
        let w = wu * wv
        let gv = pc2.f0 + v * dg2
        let cv = w * fv * gv * tdot
        let cc = w * fp_prod
        vec_re = vec_re + cv * g_re
        vec_im = vec_im + cv * g_im
        chg_re = chg_re + cc * g_re
        chg_im = chg_im + cc * g_im
        j = j + 1
      }
      i = i + 1
    }
  } else if dist_c >= 2.25 * (l1 + l2) {
    let mut i = 0
    while i < 4 {
      let u = gl4_x[i]
      let wu = gl4_w[i] * l1
      let r1x = pc1.p0.x + u * pc1.d.x
      let r1y = pc1.p0.y + u * pc1.d.y
      let r1z = pc1.p0.z + u * pc1.d.z
      let fv = pc1.f0 + u * df1
      let mut j = 0
      while j < 4 {
        let v = gl4_x[j]
        let wv = gl4_w[j] * l2
        let dx = r1x - (q0x + v * d2x)
        let dy = r1y - (q0y + v * d2y)
        let dz = r1z - (q0z + v * d2z)
        let r = (dx * dx + dy * dy + dz * dz + a2).sqrt()
        let kr = k * r
        let inv_r = 1.0 / r
        let g_re = @math.cos(kr) * inv_r
        let g_im = -@math.sin(kr) * inv_r
        let w = wu * wv
        let gv = pc2.f0 + v * dg2
        let cv = w * fv * gv * tdot
        let cc = w * fp_prod
        vec_re = vec_re + cv * g_re
        vec_im = vec_im + cv * g_im
        chg_re = chg_re + cc * g_re
        chg_im = chg_im + cc * g_im
        j = j + 1
      }
      i = i + 1
    }
  } else {
    // Decoupled static analytical 1/R singularity integral (GL8 for equal lengths,
    // GL16 for unequal tapered/junction pieces) + symmetric GL4 x GL4 smooth dynamic kernel.
    let use_gl16 = (l1 - l2).abs() > 1.0e-12 * (l1 + l2)
    let static_n = if use_gl16 { 16 } else { 8 }
    let mut i = 0
    while i < static_n {
      let u = if use_gl16 { gl16_x[i] } else { gl8_x[i] }
      let wu = (if use_gl16 { gl16_w[i] } else { gl8_w[i] }) * l1
      let r1x = pc1.p0.x + u * pc1.d.x
      let r1y = pc1.p0.y + u * pc1.d.y
      let r1z = pc1.p0.z + u * pc1.d.z
      let fv = pc1.f0 + u * df1

      let diffx = r1x - q0x
      let diffy = r1y - q0y
      let diffz = r1z - q0z
      let s_proj = diffx * t2gx + diffy * t2gy + diffz * t2gz
      let diff2 = diffx * diffx + diffy * diffy + diffz * diffz
      let rho2_raw = diff2 - s_proj * s_proj + a2
      let rho2 = if rho2_raw > a2 { rho2_raw } else { a2 }
      let rho = rho2.sqrt()
      let s0 = -s_proj
      let s1 = l2 - s_proj
      let r0 = (s0 * s0 + rho2).sqrt()
      let r1 = (s1 * s1 + rho2).sqrt()
      let i0 = asinh_d(s1 / rho) - asinh_d(s0 / rho)
      let i1 = r1 - r0 + s_proj * i0
      let inner_g_static = pc2.f0 * i0 + dg2 / l2 * i1

      vec_re = vec_re + wu * fv * tdot * inner_g_static
      chg_re = chg_re + wu * fp_prod * i0
      i = i + 1
    }

    let mut di = 0
    while di < 4 {
      let u = gl4_x[di]
      let wu = gl4_w[di] * l1
      let r1x = pc1.p0.x + u * pc1.d.x
      let r1y = pc1.p0.y + u * pc1.d.y
      let r1z = pc1.p0.z + u * pc1.d.z
      let fv = pc1.f0 + u * df1
      let mut dj = 0
      while dj < 4 {
        let v = gl4_x[dj]
        let wv = gl4_w[dj] * l2
        let dx = r1x - (q0x + v * d2x)
        let dy = r1y - (q0y + v * d2y)
        let dz = r1z - (q0z + v * d2z)
        let r = (dx * dx + dy * dy + dz * dz + a2).sqrt()
        let kr = k * r
        let inv_r = 1.0 / r
        let gd_re = (@math.cos(kr) - 1.0) * inv_r
        let gd_im = -@math.sin(kr) * inv_r
        let w = wu * wv
        let gv = pc2.f0 + v * dg2
        let cv = w * fv * gv * tdot
        let cc = w * fp_prod
        vec_re = vec_re + cv * gd_re
        vec_im = vec_im + cv * gd_im
        chg_re = chg_re + cc * gd_re
        chg_im = chg_im + cc * gd_im
        dj = dj + 1
      }
      di = di + 1
    }
  }

  let scale = ETA0_OHM / (4.0 * PI)
  let comb_re = k * vec_re - chg_re / k
  let comb_im = k * vec_im - chg_im / k
  c_new(-scale * comb_im, scale * comb_re)
}

///|
/// Evaluate a single `LoadKind` impedance (ohm) for a segment of given length & radius at `freq_hz`.
fn eval_load_impedance(
  kind : LoadKind,
  seg : WireSegment,
  freq_hz : Double,
) -> Result[Complex, NecError] {
  let omega = 2.0 * PI * freq_hz
  match kind {
    ClearLoads => Ok(c_zero())
    SeriesRlc(r, l, c) => {
      let mut x = omega * l
      if c > 0.0 {
        x = x - 1.0 / (omega * c)
      }
      Ok(c_new(r, x))
    }
    ParallelRlc(r, l, c) => {
      let g = if r > 0.0 { 1.0 / r } else { 0.0 }
      let mut b = omega * c
      if l > 0.0 {
        b = b - 1.0 / (omega * l)
      }
      let y = c_new(g, b)
      if c_abs(y) <= 1.0e-30 {
        return Err(
          InvalidLoad(0, "LD 1 parallel RLC admittance is identically zero"),
        )
      }
      Ok(c_div(c_one(), y))
    }
    SeriesRlcPerMeter(r_pm, l_pm, c_pm) => {
      let mut x_pm = omega * l_pm
      if c_pm > 0.0 {
        x_pm = x_pm - 1.0 / (omega * c_pm)
      }
      Ok(c_scale(seg.length_m, c_new(r_pm, x_pm)))
    }
    ParallelRlcPerMeter(r_pm, l_pm, c_pm) => {
      let g = if r_pm > 0.0 { 1.0 / r_pm } else { 0.0 }
      let mut b = omega * c_pm
      if l_pm > 0.0 {
        b = b - 1.0 / (omega * l_pm)
      }
      let y_pm = c_new(g, b)
      if c_abs(y_pm) <= 1.0e-30 {
        return Err(
          InvalidLoad(
            0, "LD 3 distributed parallel RLC admittance is identically zero",
          ),
        )
      }
      Ok(c_scale(seg.length_m, c_div(c_one(), y_pm)))
    }
    ComplexImpedance(r, x) => Ok(c_new(r, x))
    WireConductivity(sigma) => {
      let z_per_m = wire_surface_impedance_per_m(seg.radius_m, sigma, freq_hz)
      Ok(c_scale(seg.length_m, z_per_m))
    }
  }
}

///|
/// Solve the NEC-2 antenna at a single frequency `freq_mhz` with reference impedance `z0_ohm`.
pub fn solve_nec_at_freq(
  deck : NecDeck,
  freq_mhz : Double,
  z0_ohm~ : Double = DEFAULT_Z0_OHM,
) -> Result[FrequencySolution, NecError] {
  if freq_mhz <= 0.0 || freq_mhz.is_nan() || freq_mhz.is_inf() {
    return Err(
      InvalidParameter("freq_mhz must be strictly positive and finite"),
    )
  }
  if z0_ohm <= 0.0 || z0_ohm.is_nan() || z0_ohm.is_inf() {
    return Err(InvalidParameter("z0_ohm must be strictly positive and finite"))
  }
  if deck.excitations.length() == 0 {
    return Err(NoExcitation)
  }
  let mesh = match build_wire_mesh(deck) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let bases = build_basis_functions(mesh)
  solve_mesh_at_freq(deck, mesh, bases, freq_mhz, z0_ohm)
}

///|

///|
fn assemble_mom_matrix(
  deck : NecDeck,
  mesh : WireMesh,
  bases : Array[Array[BasisPiece]],
  freq_hz : Double,
) -> Result[(Array[Complex], Array[Complex], Double), NecError] {
  let n = mesh.segments.length()
  let k = 2.0 * PI * freq_hz / C0_M_PER_S

  let z_load : Array[Complex] = Array::make(n, c_zero())
  for ld in deck.loads {
    match ld.kind {
      ClearLoads => {
        let mut ci = 0
        while ci < n {
          z_load[ci] = c_zero()
          ci = ci + 1
        }
      }
      _ => {
        let target_indices = match
          resolve_load_segments(mesh, ld.tag, ld.seg_start, ld.seg_end) {
          Ok(arr) => arr
          Err(e) => return Err(e)
        }
        for idx in target_indices {
          let zl = match
            eval_load_impedance(ld.kind, mesh.segments[idx], freq_hz) {
            Ok(z) => z
            Err(e) => return Err(e)
          }
          z_load[idx] = c_add(z_load[idx], zl)
        }
      }
    }
  }

  let z_mat : Array[Complex] = Array::make(n * n, c_zero())
  let mut max_z_abs = 0.0
  let mut m = 0
  while m < n {
    let bm = bases[m]
    let sm = mesh.segments[m]
    let mut col = m
    while col < n {
      let bn = bases[col]
      let sc = mesh.segments[col]
      let mut sum_mn = c_zero()
      for pc1 in bm {
        for pc2 in bn {
          sum_mn = c_add(sum_mn, eval_piece_pair(pc1, pc2, k, false))
          if mesh.pec_ground {
            sum_mn = c_add(sum_mn, eval_piece_pair(pc1, pc2, k, true))
          }
        }
      }
      if m == col {
        sum_mn = c_add(sum_mn, z_load[m])
        z_mat[m * n + col] = sum_mn
      } else {
        z_mat[m * n + col] = sum_mn
        // Genuinely evaluate reverse entry Z[col, m] without copying whenever pieces may
        // interact in the near-field singular zone (direct or PEC mirror), eliminating
        // any self-consistent copy illusion in the Lorentz reciprocity symmetry check.
        let near_thresh = 3.5 * (sm.length_m + sc.length_m)
        let d_dir = v_dist(sm.midpoint, sc.midpoint)
        let d_img = if mesh.pec_ground {
          let img_mid = vec3(sc.midpoint.x, sc.midpoint.y, -sc.midpoint.z)
          v_dist(sm.midpoint, img_mid)
        } else {
          d_dir
        }
        if d_dir < near_thresh || d_img < near_thresh {
          let mut sum_nm = c_zero()
          for pc2 in bn {
            for pc1 in bm {
              sum_nm = c_add(sum_nm, eval_piece_pair(pc2, pc1, k, false))
              if mesh.pec_ground {
                sum_nm = c_add(sum_nm, eval_piece_pair(pc2, pc1, k, true))
              }
            }
          }
          z_mat[col * n + m] = sum_nm
        } else {
          z_mat[col * n + m] = sum_mn
        }
      }
      let mag = c_abs(sum_mn)
      if mag > max_z_abs {
        max_z_abs = mag
      }
      col = col + 1
    }
    m = m + 1
  }

  let mut max_sym_diff = 0.0
  let mut r = 0
  while r < n {
    let mut c = r + 1
    while c < n {
      let d = c_abs(c_sub(z_mat[r * n + c], z_mat[c * n + r]))
      if d > max_sym_diff {
        max_sym_diff = d
      }
      c = c + 1
    }
    r = r + 1
  }
  let matrix_symmetry_err = if max_z_abs > 0.0 {
    max_sym_diff / max_z_abs
  } else {
    0.0
  }
  Ok((z_mat, z_load, matrix_symmetry_err))
}

///|
fn find_or_add_port(ports : Array[Int32], seg_idx : Int32) -> Int32 {
  let mut i = 0
  while i < ports.length() {
    if ports[i] == seg_idx {
      return i
    }
    i = i + 1
  }
  ports.push(seg_idx)
  ports.length() - 1
}

///|
/// Build global two-port admittance network `(port_segments, y_net)` from all `NT` and `TL` cards
/// at wavenumber `k` (rad/m). Returns empty arrays when no `NT`/`TL` cards are present.
fn build_port_network(
  deck : NecDeck,
  mesh : WireMesh,
  k : Double,
) -> Result[(Array[Int32], Array[Complex]), NecError] {
  if deck.networks.length() == 0 && deck.transmission_lines.length() == 0 {
    return Ok(([], []))
  }
  let ports : Array[Int32] = []
  let nt_resolved : Array[(Int32, Int32, NetworkCard)] = []
  for nt in deck.networks {
    let g1 = match resolve_segment_index(mesh, nt.tag1, nt.seg1) {
      Ok(idx) => idx
      Err(e) => return Err(e)
    }
    let g2 = match resolve_segment_index(mesh, nt.tag2, nt.seg2) {
      Ok(idx) => idx
      Err(e) => return Err(e)
    }
    if g1 == g2 {
      return Err(
        InvalidNetwork(0, "NT card cannot connect a wire segment to itself"),
      )
    }
    let i1 = find_or_add_port(ports, g1)
    let i2 = find_or_add_port(ports, g2)
    nt_resolved.push((i1, i2, nt))
  }
  let tl_resolved : Array[(Int32, Int32, Int32, Int32, TransmissionLineCard)] = []
  for tl in deck.transmission_lines {
    let g1 = match resolve_segment_index(mesh, tl.tag1, tl.seg1) {
      Ok(idx) => idx
      Err(e) => return Err(e)
    }
    let g2 = match resolve_segment_index(mesh, tl.tag2, tl.seg2) {
      Ok(idx) => idx
      Err(e) => return Err(e)
    }
    if g1 == g2 {
      return Err(
        InvalidNetwork(0, "TL card cannot connect a wire segment to itself"),
      )
    }
    let i1 = find_or_add_port(ports, g1)
    let i2 = find_or_add_port(ports, g2)
    tl_resolved.push((i1, i2, g1, g2, tl))
  }

  let p_cnt = ports.length()
  let y_net : Array[Complex] = Array::make(p_cnt * p_cnt, c_zero())

  for item in nt_resolved {
    let i1 = item.0
    let i2 = item.1
    let nt = item.2
    let y11 = c_new(nt.y11_re, nt.y11_im)
    let y12 = c_new(nt.y12_re, nt.y12_im)
    let y22 = c_new(nt.y22_re, nt.y22_im)
    y_net[i1 * p_cnt + i1] = c_add(y_net[i1 * p_cnt + i1], y11)
    y_net[i1 * p_cnt + i2] = c_add(y_net[i1 * p_cnt + i2], y12)
    y_net[i2 * p_cnt + i1] = c_add(y_net[i2 * p_cnt + i1], y12)
    y_net[i2 * p_cnt + i2] = c_add(y_net[i2 * p_cnt + i2], y22)
  }

  for item in tl_resolved {
    let i1 = item.0
    let i2 = item.1
    let g1 = item.2
    let g2 = item.3
    let tl = item.4
    let len = if tl.length_m > 0.0 {
      tl.length_m
    } else {
      v_dist(mesh.segments[g1].midpoint, mesh.segments[g2].midpoint)
    }
    if len <= 1.0e-15 {
      return Err(
        InvalidNetwork(0, "TL physical length must be strictly positive (> 0)"),
      )
    }
    let theta = k * len
    let sin_t = @math.sin(theta)
    let cos_t = @math.cos(theta)
    if sin_t.abs() <= 1.0e-12 {
      return Err(
        InvalidNetwork(
          0, "TL electrical length is an integer multiple of half-wavelength (singular admittance)",
        ),
      )
    }
    let y0 = 1.0 / tl.z0_ohm.abs()
    let y_diag = c_new(0.0, -y0 * cos_t / sin_t)
    let y_mut = if tl.z0_ohm > 0.0 {
      c_new(0.0, y0 / sin_t)
    } else {
      c_new(0.0, -y0 / sin_t)
    }
    let y1 = c_new(tl.y1_re, tl.y1_im)
    let y2 = c_new(tl.y2_re, tl.y2_im)
    y_net[i1 * p_cnt + i1] = c_add(y_net[i1 * p_cnt + i1], c_add(y_diag, y1))
    y_net[i1 * p_cnt + i2] = c_add(y_net[i1 * p_cnt + i2], y_mut)
    y_net[i2 * p_cnt + i1] = c_add(y_net[i2 * p_cnt + i1], y_mut)
    y_net[i2 * p_cnt + i2] = c_add(y_net[i2 * p_cnt + i2], c_add(y_diag, y2))
  }

  Ok((ports, y_net))
}

///|
/// Solve the MoM linear system coupled with optional `NT`/`TL` admittance networks.
/// Returns `(i_rad, i_gen, network_loss_w, linear_residual_rel)`.
fn solve_coupled_system(
  n : Int32,
  z_mat : Array[Complex],
  rhs_wire : Array[Complex],
  ports : Array[Int32],
  y_net : Array[Complex],
  clamped_segs : Array[Int32],
) -> Result[(Array[Complex], Array[Complex], Double, Double), NecError] {
  let p_cnt = ports.length()
  if p_cnt == 0 {
    let i_rad = match solve_complex_linear(n, z_mat, rhs_wire) {
      Ok(sol) => sol
      Err(e) => return Err(e)
    }
    let res = complex_residual_rel(n, z_mat, i_rad, rhs_wire)
    return Ok((i_rad, i_rad, 0.0, res))
  }

  let is_clamped : Array[Bool] = Array::make(p_cnt, false)
  let unclamped_p_idx : Array[Int32] = []
  let mut pi = 0
  while pi < p_cnt {
    let seg_p = ports[pi]
    let mut found = false
    for cs in clamped_segs {
      if cs == seg_p {
        found = true
        break
      }
    }
    is_clamped[pi] = found
    if !found {
      unclamped_p_idx.push(pi)
    }
    pi = pi + 1
  }

  let r_cnt = unclamped_p_idx.length()
  let dim = n + r_cnt
  let z_scale = 100.0
  let a_mat : Array[Complex] = Array::make(dim * dim, c_zero())
  let b_vec : Array[Complex] = Array::make(dim, c_zero())

  let mut row = 0
  while row < n {
    let mut col = 0
    while col < n {
      a_mat[row * dim + col] = z_mat[row * n + col]
      col = col + 1
    }
    b_vec[row] = rhs_wire[row]
    row = row + 1
  }

  let mut r = 0
  while r < r_cnt {
    let u_pi = unclamped_p_idx[r]
    let seg_u = ports[u_pi]
    a_mat[seg_u * dim + (n + r)] = c_new(-1.0, 0.0)
    a_mat[(n + r) * dim + seg_u] = c_new(z_scale, 0.0)
    let mut s = 0
    while s < r_cnt {
      let u_pj = unclamped_p_idx[s]
      a_mat[(n + r) * dim + (n + s)] = c_scale(
        z_scale,
        y_net[u_pi * p_cnt + u_pj],
      )
      s = s + 1
    }
    let mut sum_clamped = c_zero()
    let mut pj = 0
    while pj < p_cnt {
      if is_clamped[pj] {
        sum_clamped = c_add(
          sum_clamped,
          c_mul(y_net[u_pi * p_cnt + pj], rhs_wire[ports[pj]]),
        )
      }
      pj = pj + 1
    }
    b_vec[n + r] = c_scale(-z_scale, sum_clamped)
    r = r + 1
  }

  let sol_aug = match solve_complex_linear(dim, a_mat, b_vec) {
    Ok(sol) => sol
    Err(e) => return Err(e)
  }
  let res = complex_residual_rel(dim, a_mat, sol_aug, b_vec)

  let i_rad : Array[Complex] = Array::make(n, c_zero())
  let i_gen : Array[Complex] = Array::make(n, c_zero())
  let mut idx = 0
  while idx < n {
    i_rad[idx] = sol_aug[idx]
    i_gen[idx] = sol_aug[idx]
    idx = idx + 1
  }

  let v_port : Array[Complex] = Array::make(p_cnt, c_zero())
  let mut r_idx = 0
  pi = 0
  while pi < p_cnt {
    if is_clamped[pi] {
      v_port[pi] = rhs_wire[ports[pi]]
    } else {
      v_port[pi] = sol_aug[n + r_idx]
      r_idx = r_idx + 1
    }
    pi = pi + 1
  }

  let mut p_loss_net = 0.0
  let mut sum_abs_vi = 0.0
  pi = 0
  while pi < p_cnt {
    let mut i_net_p = c_zero()
    let mut pj = 0
    while pj < p_cnt {
      i_net_p = c_add(i_net_p, c_mul(y_net[pi * p_cnt + pj], v_port[pj]))
      pj = pj + 1
    }
    if is_clamped[pi] {
      let seg_p = ports[pi]
      i_gen[seg_p] = c_add(i_rad[seg_p], i_net_p)
    }
    p_loss_net = p_loss_net +
      0.5 * (v_port[pi].re * i_net_p.re + v_port[pi].im * i_net_p.im)
    sum_abs_vi = sum_abs_vi + 0.5 * c_abs(v_port[pi]) * c_abs(i_net_p)
    pi = pi + 1
  }
  if p_loss_net < 0.0 && p_loss_net.abs() <= 1.0e-12 * (1.0 + sum_abs_vi) {
    p_loss_net = 0.0
  }

  Ok((i_rad, i_gen, p_loss_net, res))
}

///|
fn solve_mesh_at_freq(
  deck : NecDeck,
  mesh : WireMesh,
  bases : Array[Array[BasisPiece]],
  freq_mhz : Double,
  z0_ohm : Double,
) -> Result[FrequencySolution, NecError] {
  let n = mesh.segments.length()
  let freq_hz = freq_mhz * 1.0e6
  let wavelength_m = C0_M_PER_S / freq_hz
  let k = 2.0 * PI / wavelength_m

  // Resolve excitations into RHS vector V
  let rhs : Array[Complex] = Array::make(n, c_zero())
  let feed_indices : Array[(ExcitationCard, Int32)] = []
  let clamped_segs : Array[Int32] = []
  for ex in deck.excitations {
    let seg_idx = match resolve_segment_index(mesh, ex.tag, ex.segment) {
      Ok(idx) => idx
      Err(e) => return Err(e)
    }
    let v = c_new(ex.voltage_re, ex.voltage_im)
    rhs[seg_idx] = c_add(rhs[seg_idx], v)
    feed_indices.push((ex, seg_idx))
    clamped_segs.push(seg_idx)
  }

  let (z_mat, z_load, matrix_symmetry_err) = match
    assemble_mom_matrix(deck, mesh, bases, freq_hz) {
    Ok(tup) => tup
    Err(e) => return Err(e)
  }

  let (ports, y_net) = match build_port_network(deck, mesh, k) {
    Ok(tup) => tup
    Err(e) => return Err(e)
  }

  // Solve coupled MoM + NT/TL system via pivoted complex LU
  let (currents_vec, gen_currents_vec, network_loss_w, linear_residual_rel) = match
    solve_coupled_system(n, z_mat, rhs, ports, y_net, clamped_segs) {
    Ok(tup) => tup
    Err(e) => return Err(e)
  }

  // Segment currents and ohmic loss P_loss = 0.5 * sum |I_n|^2 * Re(Z_load_n) + P_loss_net
  let currents : Array[SegmentCurrent] = []
  let mut p_loss_wire = 0.0
  let mut idx = 0
  while idx < n {
    let seg = mesh.segments[idx]
    let cur = currents_vec[idx]
    let zl = z_load[idx]
    let loss = 0.5 * c_abs2(cur) * zl.re
    p_loss_wire = p_loss_wire + loss
    currents.push({
      segment_index: idx,
      tag: seg.tag,
      seg_in_tag: seg.seg_in_tag,
      current: cur,
      magnitude_a: c_abs(cur),
      phase_deg: c_arg_deg(cur),
      load_impedance: zl,
      ohmic_loss_w: loss,
    })
    idx = idx + 1
  }
  let p_loss_w = p_loss_wire + network_loss_w

  // Feedpoint port metrics (Z_in, Gamma, S11 dB, VSWR, P_in) using generator current I_gen = I_rad + I_net
  let z0c = c_new(z0_ohm, 0.0)
  let feedpoints : Array[FeedpointMetrics] = []
  let mut p_in_total = 0.0
  for pair in feed_indices {
    let ex = pair.0
    let g_idx = pair.1
    let v = c_new(ex.voltage_re, ex.voltage_im)
    let cur = gen_currents_vec[g_idx]
    let z_in = if c_abs(cur) > 1.0e-30 {
      c_div(v, cur)
    } else {
      c_new(1.0e12, 0.0)
    }
    let gamma = c_div(c_sub(z_in, z0c), c_add(z_in, z0c))
    let gmag = c_abs(gamma)
    let rl_db = if gmag > 1.0e-15 { -20.0 * @math.log10(gmag) } else { 300.0 }
    let vswr = if gmag >= 0.999999 {
      1.0e6
    } else {
      (1.0 + gmag) / (1.0 - gmag)
    }
    let p_in = 0.5 * (v.re * cur.re + v.im * cur.im)
    p_in_total = p_in_total + p_in
    feedpoints.push({
      tag: ex.tag,
      segment_in_tag: ex.segment,
      global_segment: g_idx,
      voltage: v,
      current: cur,
      z_in,
      r_in_ohm: z_in.re,
      x_in_ohm: z_in.im,
      gamma,
      gamma_mag: gmag,
      return_loss_db: rl_db,
      vswr,
      p_in_w: p_in,
    })
  }

  let primary_feed = feedpoints[0]

  // Compute exact 3D far-field radiation pattern, radiated power P_rad, directivity, gain, F/B, HPBW
  let pattern = compute_radiation_pattern(
    deck, mesh, bases, currents_vec, k, p_in_total,
  )
  let p_rad_w = pattern.p_rad_w
  let radiation_efficiency = if p_in_total > 0.0 {
    p_rad_w / p_in_total
  } else {
    0.0
  }
  let poynting_rel_error = if p_in_total.abs() > 1.0e-30 {
    (p_in_total - (p_rad_w + p_loss_w)).abs() / p_in_total.abs()
  } else {
    (p_in_total - (p_rad_w + p_loss_w)).abs()
  }

  Ok({
    freq_mhz,
    wavelength_m,
    z0_ohm,
    currents,
    feedpoints,
    primary_feed,
    p_in_w: p_in_total,
    p_rad_w,
    p_loss_w,
    network_loss_w,
    radiation_efficiency,
    poynting_rel_error,
    linear_residual_rel,
    matrix_symmetry_err,
    pattern,
  })
}

///|
/// Run a complete multi-frequency NEC-2 simulation across the deck's `FR` sweep.
pub fn simulate_nec(
  deck : NecDeck,
  z0_ohm~ : Double = DEFAULT_Z0_OHM,
) -> Result[NecSimulationResult, NecError] {
  if z0_ohm <= 0.0 || z0_ohm.is_nan() || z0_ohm.is_inf() {
    return Err(InvalidParameter("z0_ohm must be strictly positive and finite"))
  }
  if deck.excitations.length() == 0 {
    return Err(NoExcitation)
  }
  let mesh = match build_wire_mesh(deck) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let bases = build_basis_functions(mesh)
  let freqs = deck.frequency.frequencies_mhz()
  let solutions : Array[FrequencySolution] = []
  for f_mhz in freqs {
    match solve_mesh_at_freq(deck, mesh, bases, f_mhz, z0_ohm) {
      Ok(sol) => solutions.push(sol)
      Err(e) => return Err(e)
    }
  }
  if solutions.length() == 0 {
    return Err(InvalidFrequency(0, "empty frequency sweep"))
  }

  // Find resonant frequency (zero-crossing of X_in or minimum |X_in|), min VSWR, max gain
  let mut min_vswr = solutions[0].primary_feed.vswr
  let mut min_vswr_freq = solutions[0].freq_mhz
  let mut max_gain = solutions[0].pattern.max_gain_dbi
  let mut best_res_freq = solutions[0].freq_mhz
  let mut best_abs_x = solutions[0].primary_feed.x_in_ohm.abs()
  let mut found_zero_cross = false

  let mut i = 0
  while i < solutions.length() {
    let s = solutions[i]
    if s.primary_feed.vswr < min_vswr {
      min_vswr = s.primary_feed.vswr
      min_vswr_freq = s.freq_mhz
    }
    if s.pattern.max_gain_dbi > max_gain {
      max_gain = s.pattern.max_gain_dbi
    }
    if !found_zero_cross && s.primary_feed.x_in_ohm.abs() < best_abs_x {
      best_abs_x = s.primary_feed.x_in_ohm.abs()
      best_res_freq = s.freq_mhz
    }
    if !found_zero_cross && i + 1 < solutions.length() {
      let x0 = s.primary_feed.x_in_ohm
      let x1 = solutions[i + 1].primary_feed.x_in_ohm
      if (x0 <= 0.0 && x1 >= 0.0) || (x0 >= 0.0 && x1 <= 0.0) {
        let denom = x1 - x0
        if denom.abs() > 1.0e-15 {
          let frac = -x0 / denom
          best_res_freq = s.freq_mhz +
            frac * (solutions[i + 1].freq_mhz - s.freq_mhz)
          found_zero_cross = true
        }
      }
    }
    i = i + 1
  }

  let canonical = serialize_nec(deck)
  Ok({
    deck_title: deck.title(),
    canonical_sha256_hex: sha256_string_hex(canonical),
    mesh,
    solutions,
    resonant_freq_mhz: best_res_freq,
    min_vswr,
    min_vswr_freq_mhz: min_vswr_freq,
    max_gain_dbi: max_gain,
  })
}

///|
fn mag_to_db20(v : Complex) -> Double {
  let m = c_abs(v)
  if m <= 1.0e-15 {
    -300.0
  } else {
    20.0 * @math.log10(m)
  }
}

///|
/// Solve the full 2-port mutual admittance `[Y]`, open-circuit mutual impedance `[Z]`,
/// and scattering `[S]` parameter matrices across the deck's `FR` sweep for any NEC-2
/// antenna deck defining two distinct `EX 0` ports (e.g., coupled 2-element arrays).
/// Independently computes Lorentz reciprocity (`|Z12 - Z21| / max(|Z11|, |Z22|)`) and passivity.
pub fn solve_two_port_network(
  deck : NecDeck,
  z0_ohm~ : Double = DEFAULT_Z0_OHM,
) -> Result[TwoPortNetworkResult, NecError] {
  if z0_ohm <= 0.0 || z0_ohm.is_nan() || z0_ohm.is_inf() {
    return Err(InvalidParameter("z0_ohm must be strictly positive and finite"))
  }
  if deck.excitations.length() < 2 {
    return Err(
      InvalidExcitation(
        0,
        "solve_two_port_network requires at least 2 EX ports; found " +
        deck.excitations.length().to_string(),
      ),
    )
  }
  let mesh = match build_wire_mesh(deck) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let ex1 = deck.excitations[0]
  let ex2 = deck.excitations[1]
  let p1 = match resolve_segment_index(mesh, ex1.tag, ex1.segment) {
    Ok(idx) => idx
    Err(e) => return Err(e)
  }
  let p2 = match resolve_segment_index(mesh, ex2.tag, ex2.segment) {
    Ok(idx) => idx
    Err(e) => return Err(e)
  }
  if p1 == p2 {
    return Err(
      InvalidExcitation(
        0, "two-port network requires two distinct excitation segments",
      ),
    )
  }

  let n = mesh.segments.length()
  let bases = build_basis_functions(mesh)
  let freqs = deck.frequency.frequencies_mhz()
  let z0c = c_new(z0_ohm, 0.0)
  let points : Array[TwoPortPoint] = []
  let mut max_z_recip = 0.0
  let mut max_s_recip = 0.0
  let mut is_passive = true

  let rhs1 : Array[Complex] = Array::make(n, c_zero())
  rhs1[p1] = c_one()
  let rhs2 : Array[Complex] = Array::make(n, c_zero())
  rhs2[p2] = c_one()

  for freq_mhz in freqs {
    let freq_hz = freq_mhz * 1.0e6
    let k = 2.0 * PI * freq_hz / C0_M_PER_S
    let (z_mat, _, _) = match assemble_mom_matrix(deck, mesh, bases, freq_hz) {
      Ok(tup) => tup
      Err(e) => return Err(e)
    }
    let (net_ports, y_net) = match build_port_network(deck, mesh, k) {
      Ok(tup) => tup
      Err(e) => return Err(e)
    }
    let clamped_2p : Array[Int32] = [p1, p2]
    let (_, i1, _, res1) = match
      solve_coupled_system(n, z_mat, rhs1, net_ports, y_net, clamped_2p) {
      Ok(sol) => sol
      Err(e) => return Err(e)
    }
    let (_, i2, _, res2) = match
      solve_coupled_system(n, z_mat, rhs2, net_ports, y_net, clamped_2p) {
      Ok(sol) => sol
      Err(e) => return Err(e)
    }
    let linear_residual_rel = if res1 >= res2 { res1 } else { res2 }

    // Short-circuit admittance matrix [Y]
    let y11 = i1[p1]
    let y21 = i1[p2]
    let y12 = i2[p1]
    let y22 = i2[p2]

    // Open-circuit mutual impedance matrix [Z] = [Y]^{-1}
    let det_y = c_sub(c_mul(y11, y22), c_mul(y12, y21))
    if c_abs(det_y) <= 1.0e-30 {
      return Err(SingularMatrix(p1))
    }
    let z11 = c_div(y22, det_y)
    let z12 = c_div(c_neg(y12), det_y)
    let z21 = c_div(c_neg(y21), det_y)
    let z22 = c_div(y11, det_y)

    // 2-port scattering matrix [S] referenced to Z0
    let z11p = c_add(z11, z0c)
    let z22p = c_add(z22, z0c)
    let z11m = c_sub(z11, z0c)
    let z22m = c_sub(z22, z0c)
    let z12z21 = c_mul(z12, z21)
    let delta_s = c_sub(c_mul(z11p, z22p), z12z21)
    if c_abs(delta_s) <= 1.0e-30 {
      return Err(SingularMatrix(p2))
    }
    let s11 = c_div(c_sub(c_mul(z11m, z22p), z12z21), delta_s)
    let s22 = c_div(c_sub(c_mul(z11p, z22m), z12z21), delta_s)
    let s12 = c_div(c_scale(2.0 * z0_ohm, z12), delta_s)
    let s21 = c_div(c_scale(2.0 * z0_ohm, z21), delta_s)

    let z_ref = if c_abs(z11) >= c_abs(z22) { c_abs(z11) } else { c_abs(z22) }
    let z_reciprocity_err = if z_ref > 1.0e-30 {
      c_abs(c_sub(z12, z21)) / z_ref
    } else {
      c_abs(c_sub(z12, z21))
    }
    let s_reciprocity_err = c_abs(c_sub(s12, s21))
    let passivity_col1 = c_abs2(s11) + c_abs2(s21)
    let passivity_col2 = c_abs2(s12) + c_abs2(s22)

    if z_reciprocity_err > max_z_recip {
      max_z_recip = z_reciprocity_err
    }
    if s_reciprocity_err > max_s_recip {
      max_s_recip = s_reciprocity_err
    }
    if passivity_col1 > 1.0001 || passivity_col2 > 1.0001 {
      is_passive = false
    }

    points.push({
      freq_mhz,
      z0_ohm,
      y11,
      y12,
      y21,
      y22,
      z11,
      z12,
      z21,
      z22,
      s11,
      s12,
      s21,
      s22,
      s11_db: mag_to_db20(s11),
      s21_db: mag_to_db20(s21),
      s12_db: mag_to_db20(s12),
      s22_db: mag_to_db20(s22),
      z_reciprocity_err,
      s_reciprocity_err,
      passivity_col1,
      passivity_col2,
      linear_residual_rel,
    })
  }

  let canonical = serialize_nec(deck)
  Ok({
    deck_title: deck.title(),
    canonical_sha256_hex: sha256_string_hex(canonical),
    z0_ohm,
    port1_tag: ex1.tag,
    port1_segment: ex1.segment,
    port1_global: p1,
    port2_tag: ex2.tag,
    port2_segment: ex2.segment,
    port2_global: p2,
    points,
    max_z_reciprocity_err: max_z_recip,
    max_s_reciprocity_err: max_s_recip,
    is_passive,
  })
}

///|
/// Solve the general N-port mutual admittance `[Y]`, open-circuit mutual impedance `[Z] = [Y]^{-1}`,
/// and Kurokawa scattering `[S] = ([Z] - Z0*I)([Z] + Z0*I)^{-1}` matrices across the deck's `FR` sweep
/// for any NEC-2 antenna deck defining `M >= 1` distinct `EX 0` ports.
pub fn solve_multi_port_network(
  deck : NecDeck,
  z0_ohm~ : Double = DEFAULT_Z0_OHM,
) -> Result[MultiPortNetworkResult, NecError] {
  if z0_ohm <= 0.0 || z0_ohm.is_nan() || z0_ohm.is_inf() {
    return Err(InvalidParameter("z0_ohm must be strictly positive and finite"))
  }
  let m = deck.excitations.length()
  if m == 0 {
    return Err(NoExcitation)
  }
  let mesh = match build_wire_mesh(deck) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let ports : Array[NetworkPort] = []
  let mut pi = 0
  while pi < m {
    let ex = deck.excitations[pi]
    let g_idx = match resolve_segment_index(mesh, ex.tag, ex.segment) {
      Ok(idx) => idx
      Err(e) => return Err(e)
    }
    for prev in ports {
      if prev.global_segment == g_idx {
        return Err(
          InvalidExcitation(
            0, "multi-port network requires distinct excitation segments for all ports",
          ),
        )
      }
    }
    ports.push({
      tag: ex.tag,
      segment_in_tag: ex.segment,
      global_segment: g_idx,
    })
    pi = pi + 1
  }

  let n = mesh.segments.length()
  let bases = build_basis_functions(mesh)
  let freqs = deck.frequency.frequencies_mhz()
  let z0c = c_new(z0_ohm, 0.0)
  let points : Array[MultiPortPoint] = []
  let mut max_z_recip = 0.0
  let mut max_s_recip = 0.0
  let mut is_passive = true

  let clamped_mp : Array[Int32] = []
  for p in ports {
    clamped_mp.push(p.global_segment)
  }

  for freq_mhz in freqs {
    let freq_hz = freq_mhz * 1.0e6
    let k = 2.0 * PI * freq_hz / C0_M_PER_S
    let (z_mat, _, _) = match assemble_mom_matrix(deck, mesh, bases, freq_hz) {
      Ok(tup) => tup
      Err(e) => return Err(e)
    }
    let (net_ports, y_net) = match build_port_network(deck, mesh, k) {
      Ok(tup) => tup
      Err(e) => return Err(e)
    }
    // 1. Assemble M x M short-circuit admittance matrix [Y]: column j is currents under V_j = 1
    let y_mat : Array[Complex] = Array::make(m * m, c_zero())
    let mut worst_res = 0.0
    let mut pj = 0
    while pj < m {
      let rhs : Array[Complex] = Array::make(n, c_zero())
      rhs[ports[pj].global_segment] = c_one()
      let (_, cur_j, _, res_j) = match
        solve_coupled_system(n, z_mat, rhs, net_ports, y_net, clamped_mp) {
        Ok(sol) => sol
        Err(e) => return Err(e)
      }
      if res_j > worst_res {
        worst_res = res_j
      }
      let mut ri = 0
      while ri < m {
        y_mat[ri * m + pj] = cur_j[ports[ri].global_segment]
        ri = ri + 1
      }
      pj = pj + 1
    }

    // 2. Invert [Y] -> open-circuit mutual impedance matrix [Z] = [Y]^{-1}
    let z_port : Array[Complex] = Array::make(m * m, c_zero())
    let mut cj = 0
    while cj < m {
      let ej : Array[Complex] = Array::make(m, c_zero())
      ej[cj] = c_one()
      let z_col = match solve_complex_linear(m, y_mat, ej) {
        Ok(col_v) => col_v
        Err(e) => return Err(e)
      }
      let mut ri = 0
      while ri < m {
        z_port[ri * m + cj] = z_col[ri]
        ri = ri + 1
      }
      cj = cj + 1
    }

    // 3. Scattering matrix [S] = ([Z] + Z0*I)^{-1} ([Z] - Z0*I) = ([Z] - Z0*I)([Z] + Z0*I)^{-1}
    let zp_plus : Array[Complex] = Array::make(m * m, c_zero())
    let zp_minus : Array[Complex] = Array::make(m * m, c_zero())
    let mut ri = 0
    while ri < m {
      let mut ci = 0
      while ci < m {
        let zval = z_port[ri * m + ci]
        if ri == ci {
          zp_plus[ri * m + ci] = c_add(zval, z0c)
          zp_minus[ri * m + ci] = c_sub(zval, z0c)
        } else {
          zp_plus[ri * m + ci] = zval
          zp_minus[ri * m + ci] = zval
        }
        ci = ci + 1
      }
      ri = ri + 1
    }
    let s_port : Array[Complex] = Array::make(m * m, c_zero())
    let mut sj = 0
    while sj < m {
      let rhs_s : Array[Complex] = Array::make(m, c_zero())
      let mut r = 0
      while r < m {
        rhs_s[r] = zp_minus[r * m + sj]
        r = r + 1
      }
      let s_col = match solve_complex_linear(m, zp_plus, rhs_s) {
        Ok(col_v) => col_v
        Err(e) => return Err(e)
      }
      let mut r2 = 0
      while r2 < m {
        s_port[r2 * m + sj] = s_col[r2]
        r2 = r2 + 1
      }
      sj = sj + 1
    }

    // 4. Exact M x M Lorentz reciprocity and column passivity checks
    let mut max_diag = 0.0
    let mut d = 0
    while d < m {
      let mag = c_abs(z_port[d * m + d])
      if mag > max_diag {
        max_diag = mag
      }
      d = d + 1
    }
    let mut z_recip = 0.0
    let mut s_recip = 0.0
    let mut a = 0
    while a < m {
      let mut b = a + 1
      while b < m {
        let dz = c_abs(c_sub(z_port[a * m + b], z_port[b * m + a]))
        let rel_z = if max_diag > 1.0e-30 { dz / max_diag } else { dz }
        if rel_z > z_recip {
          z_recip = rel_z
        }
        let ds = c_abs(c_sub(s_port[a * m + b], s_port[b * m + a]))
        if ds > s_recip {
          s_recip = ds
        }
        b = b + 1
      }
      a = a + 1
    }
    let mut max_col_power = 0.0
    let mut col = 0
    while col < m {
      let mut col_sum = 0.0
      let mut row = 0
      while row < m {
        col_sum = col_sum + c_abs2(s_port[row * m + col])
        row = row + 1
      }
      if col_sum > max_col_power {
        max_col_power = col_sum
      }
      col = col + 1
    }

    if z_recip > max_z_recip {
      max_z_recip = z_recip
    }
    if s_recip > max_s_recip {
      max_s_recip = s_recip
    }
    if max_col_power > 1.0001 {
      is_passive = false
    }

    points.push({
      freq_mhz,
      z0_ohm,
      num_ports: m,
      y_matrix: y_mat,
      z_matrix: z_port,
      s_matrix: s_port,
      z_reciprocity_err: z_recip,
      s_reciprocity_err: s_recip,
      max_passivity_col: max_col_power,
      linear_residual_rel: worst_res,
    })
  }

  let canonical = serialize_nec(deck)
  Ok({
    deck_title: deck.title(),
    canonical_sha256_hex: sha256_string_hex(canonical),
    z0_ohm,
    ports,
    points,
    max_z_reciprocity_err: max_z_recip,
    max_s_reciprocity_err: max_s_recip,
    is_passive,
  })
}

///|
/// Synthesize mutual-coupling-compensated feed voltages `[V] = [Z] * [I_target]`
/// for phased-array beamforming from a solved `MultiPortPoint`.
pub fn synthesize_array_voltages(
  point : MultiPortPoint,
  target_currents : Array[Complex],
) -> Result[Array[Complex], NecError] {
  let m = point.num_ports
  if m <= 0 || target_currents.length() != m || point.z_matrix.length() != m * m {
    return Err(
      InvalidParameter(
        "target_currents length must match MultiPortPoint.num_ports (" +
        m.to_string() +
        ")",
      ),
    )
  }
  let voltages : Array[Complex] = []
  let mut r = 0
  while r < m {
    let mut acc = c_zero()
    let mut c = 0
    while c < m {
      acc = c_add(acc, c_mul(point.z_matrix[r * m + c], target_currents[c]))
      c = c + 1
    }
    voltages.push(acc)
    r = r + 1
  }
  Ok(voltages)
}

///|
/// Assemble Galerkin RHS excitation vector for a unit-amplitude (`|E0| = 1 V/m`)
/// linearly polarized incident plane wave arriving from `(theta_rad, phi_rad)`
/// with polarization tilt `eta_rad` (`e_hat = cos(eta)*theta_hat + sin(eta)*phi_hat`).
fn build_plane_wave_rhs(
  bases : Array[Array[BasisPiece]],
  k : Double,
  pec_ground : Bool,
  theta_rad : Double,
  phi_rad : Double,
  eta_rad : Double,
) -> Array[Complex] {
  let st = @math.sin(theta_rad)
  let ct = @math.cos(theta_rad)
  let sp = @math.sin(phi_rad)
  let cp = @math.cos(phi_rad)
  let ce = @math.cos(eta_rad)
  let se = @math.sin(eta_rad)

  let r_inc = vec3(st * cp, st * sp, ct)
  let e_inc = vec3(ce * ct * cp - se * sp, ce * ct * sp + se * cp, -ce * st)
  let r_refl = vec3(r_inc.x, r_inc.y, -r_inc.z)
  let e_refl = vec3(-e_inc.x, -e_inc.y, e_inc.z)

  let n = bases.length()
  let rhs : Array[Complex] = Array::make(n, c_zero())
  let mut m = 0
  while m < n {
    let mut vm = c_zero()
    for pc in bases[m] {
      let proj = v_dot(pc.tangent, e_inc)
      let phi0 = k * v_dot(r_inc, pc.p0)
      let alpha = k * v_dot(r_inc, pc.d)
      let mom = linear_piece_far_moment(pc.length, pc.f0, pc.f1, phi0, alpha)
      vm = c_add(vm, c_scale(proj, mom))
      if pec_ground {
        let proj_r = v_dot(pc.tangent, e_refl)
        let phi0_r = k * v_dot(r_refl, pc.p0)
        let alpha_r = k * v_dot(r_refl, pc.d)
        let mom_r = linear_piece_far_moment(
          pc.length,
          pc.f0,
          pc.f1,
          phi0_r,
          alpha_r,
        )
        vm = c_add(vm, c_scale(proj_r, mom_r))
      }
    }
    rhs[m] = vm
    m = m + 1
  }
  rhs
}

///|
/// Solve linearly polarized incident plane-wave scattering (`EX 1`) and Radar Cross Section (RCS)
/// at `freq_mhz` with Optical Theorem verification (`sigma_ext = sigma_scat + sigma_abs`).
/// Uses `deck.plane_wave` angles when present (defaulting to broadside `theta=90, phi=0, eta=0`),
/// overridable via optional `theta_inc_deg`, `phi_inc_deg`, and `eta_deg`.
pub fn solve_plane_wave_rcs(
  deck : NecDeck,
  freq_mhz : Double,
  theta_inc_deg? : Double,
  phi_inc_deg? : Double,
  eta_deg? : Double,
) -> Result[PlaneWaveRcsResult, NecError] {
  if freq_mhz <= 0.0 || freq_mhz.is_nan() || freq_mhz.is_inf() {
    return Err(
      InvalidParameter("freq_mhz must be strictly positive and finite"),
    )
  }
  let (th_deg, ph_deg, et_deg) = match deck.plane_wave {
    Some(pw) =>
      (
        theta_inc_deg.unwrap_or(pw.theta_deg),
        phi_inc_deg.unwrap_or(pw.phi_deg),
        eta_deg.unwrap_or(pw.eta_deg),
      )
    None =>
      (
        theta_inc_deg.unwrap_or(90.0),
        phi_inc_deg.unwrap_or(0.0),
        eta_deg.unwrap_or(0.0),
      )
  }
  if th_deg.is_nan() ||
    th_deg.is_inf() ||
    ph_deg.is_nan() ||
    ph_deg.is_inf() ||
    et_deg.is_nan() ||
    et_deg.is_inf() {
    return Err(
      InvalidParameter("plane-wave angles theta, phi, eta must be finite"),
    )
  }
  let mesh = match build_wire_mesh(deck) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  if mesh.pec_ground && (th_deg < -1.0e-9 || th_deg > 90.0 + 1.0e-9) {
    return Err(
      InvalidExcitation(
        0, "EX 1 incident wave over PEC ground must arrive from upper hemisphere (0 <= theta <= 90 deg)",
      ),
    )
  }
  let n = mesh.segments.length()
  let bases = build_basis_functions(mesh)
  let freq_hz = freq_mhz * 1.0e6
  let wavelength_m = C0_M_PER_S / freq_hz
  let k = 2.0 * PI / wavelength_m
  let th_rad = th_deg * DEG_TO_RAD
  let ph_rad = ph_deg * DEG_TO_RAD
  let et_rad = et_deg * DEG_TO_RAD

  let (z_mat, z_load, _) = match
    assemble_mom_matrix(deck, mesh, bases, freq_hz) {
    Ok(tup) => tup
    Err(e) => return Err(e)
  }
  let (net_ports, y_net) = match build_port_network(deck, mesh, k) {
    Ok(tup) => tup
    Err(e) => return Err(e)
  }
  let rhs_inc = build_plane_wave_rhs(
    bases,
    k,
    mesh.pec_ground,
    th_rad,
    ph_rad,
    et_rad,
  )
  let (i_rad, _, network_loss_w, linear_residual_rel) = match
    solve_coupled_system(n, z_mat, rhs_inc, net_ports, y_net, []) {
    Ok(tup) => tup
    Err(e) => return Err(e)
  }

  let mut max_i = 0.0
  let mut p_loss_wire = 0.0
  let mut idx = 0
  while idx < n {
    let cur = i_rad[idx]
    let mag = c_abs(cur)
    if mag > max_i {
      max_i = mag
    }
    p_loss_wire = p_loss_wire + 0.5 * c_abs2(cur) * z_load[idx].re
    idx = idx + 1
  }
  let p_loss_total = p_loss_wire + network_loss_w

  // Monostatic (backscatter) RCS toward (th_rad, ph_rad)
  let (_, _, u_mono) = eval_far_field_dir(
    bases,
    i_rad,
    k,
    mesh.pec_ground,
    th_rad,
    ph_rad,
  )
  let monostatic_rcs_m2 = 8.0 * PI * ETA0_OHM * u_mono
  let monostatic_rcs_dbsm = safe_db(monostatic_rcs_m2)
  let monostatic_rcs_over_lambda2 = monostatic_rcs_m2 /
    (wavelength_m * wavelength_m)

  // Forward (free space) or specular (PEC ground) scattering & Optical Theorem
  let (u_fwd, f_fwd) = if !mesh.pec_ground {
    let (ef_th, ef_ph, uf) = eval_far_field_dir(
      bases,
      i_rad,
      k,
      false,
      PI - th_rad,
      ph_rad + PI,
    )
    let proj = c_sub(
      c_scale(@math.cos(et_rad), ef_th),
      c_scale(@math.sin(et_rad), ef_ph),
    )
    (uf, proj)
  } else {
    let (ef_th, ef_ph, uf) = eval_far_field_dir(
      bases,
      i_rad,
      k,
      true,
      th_rad,
      ph_rad + PI,
    )
    let proj = c_add(
      c_scale(@math.cos(et_rad), ef_th),
      c_scale(@math.sin(et_rad), ef_ph),
    )
    (uf, proj)
  }
  let forward_rcs_m2 = 8.0 * PI * ETA0_OHM * u_fwd
  let extinction_cross_section_m2 = -(4.0 * PI / k) * f_fwd.im
  let p_rad_w = integrate_radiated_power(bases, i_rad, k, mesh.pec_ground)
  let total_scattering_cross_section_m2 = 2.0 * ETA0_OHM * p_rad_w
  let sigma_abs = 2.0 * ETA0_OHM * p_loss_total
  let sigma_total = total_scattering_cross_section_m2 + sigma_abs
  let optical_theorem_rel_err = if extinction_cross_section_m2.abs() > 1.0e-30 {
    (sigma_total - extinction_cross_section_m2).abs() /
    extinction_cross_section_m2.abs()
  } else {
    (sigma_total - extinction_cross_section_m2).abs()
  }

  let canonical = serialize_nec(deck)
  Ok({
    deck_title: deck.title(),
    canonical_sha256_hex: sha256_string_hex(canonical),
    freq_mhz,
    wavelength_m,
    theta_inc_deg: th_deg,
    phi_inc_deg: ph_deg,
    eta_deg: et_deg,
    monostatic_rcs_m2,
    monostatic_rcs_dbsm,
    monostatic_rcs_over_lambda2,
    forward_rcs_m2,
    total_scattering_cross_section_m2,
    extinction_cross_section_m2,
    optical_theorem_rel_err,
    linear_residual_rel,
    max_induced_current_a: max_i,
  })
}
