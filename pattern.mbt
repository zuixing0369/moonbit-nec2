///|
/// 24-point Gauss-Legendre quadrature nodes on `[-1, 1]` for exact spherical integration in `cos(theta)`.
let gl24_x : FixedArray[Double] = [
  -0.9951872199970213, -0.9747285559713095, -0.9382745520027328, -0.8864155270044010,
  -0.8200019859739029, -0.7401241915785544, -0.6480936519369755, -0.5454214713888396,
  -0.4337935076260451, -0.3150426796961634, -0.1911188674736163, -0.06405689286260563,
  0.06405689286260563, 0.1911188674736163, 0.3150426796961634, 0.4337935076260451,
  0.5454214713888396, 0.6480936519369755, 0.7401241915785544, 0.8200019859739029,
  0.8864155270044010, 0.9382745520027328, 0.9747285559713095, 0.9951872199970213,
]

///|
/// 24-point Gauss-Legendre quadrature weights on `[-1, 1]`.
let gl24_w : FixedArray[Double] = [
  0.0123412297999872, 0.028531388628933663, 0.04427743881741981, 0.05929858491543678,
  0.0733464814110803, 0.08619016153195327, 0.09761865210411388, 0.10744427011596563,
  0.1155056680537256, 0.12167047292780339, 0.1258374563468283, 0.12793819534675216,
  0.12793819534675216, 0.1258374563468283, 0.12167047292780339, 0.1155056680537256,
  0.10744427011596563, 0.09761865210411388, 0.08619016153195327, 0.0733464814110803,
  0.05929858491543678, 0.04427743881741981, 0.028531388628933663, 0.0123412297999872,
]

///|
/// Exact closed-form linear moment integral:
/// `I(alpha) = L * exp(j * phi0) * integral_0^1 (f0 + (f1 - f0) * u) * exp(j * alpha * u) du`.
pub fn linear_piece_far_moment(
  length : Double,
  f0 : Double,
  f1 : Double,
  phi0 : Double,
  alpha : Double,
) -> Complex {
  let df = f1 - f0
  let m0 : Complex = if alpha.abs() < 1.0e-4 {
    let a2 = alpha * alpha
    let a4 = a2 * a2
    c_new(1.0 - a2 / 6.0 + a4 / 120.0, alpha * (0.5 - a2 / 24.0 + a4 / 720.0))
  } else {
    c_new(@math.sin(alpha) / alpha, (1.0 - @math.cos(alpha)) / alpha)
  }
  let m1 : Complex = if alpha.abs() < 1.0e-4 {
    let a2 = alpha * alpha
    let a4 = a2 * a2
    c_new(
      0.5 - a2 / 8.0 + a4 / 144.0,
      alpha * (1.0 / 3.0 - a2 / 30.0 + a4 / 840.0),
    )
  } else {
    // M1 = (exp(j*alpha) - M0) / (j*alpha) = -j * (exp(j*alpha) - M0) / alpha
    let ea = c_exp_j(alpha)
    let diff = c_sub(ea, m0)
    c_new(diff.im / alpha, -diff.re / alpha)
  }
  let comb = c_add(c_scale(f0, m0), c_scale(df, m1))
  c_scale(length, c_mul(c_exp_j(phi0), comb))
}

///|
/// Evaluate exact far-field `(E_theta, E_phi, U)` along spherical direction `(theta_rad, phi_rad)`.
fn eval_far_field_dir(
  bases : Array[Array[BasisPiece]],
  currents : Array[Complex],
  k : Double,
  pec_ground : Bool,
  theta_rad : Double,
  phi_rad : Double,
) -> (Complex, Complex, Double) {
  let st = @math.sin(theta_rad)
  let ct = @math.cos(theta_rad)
  let sp = @math.sin(phi_rad)
  let cp = @math.cos(phi_rad)
  let rx = st * cp
  let ry = st * sp
  let rz = ct
  let thx = ct * cp
  let thy = ct * sp
  let thz = -st
  let phx = -sp
  let phy = cp

  let mut nx_re = 0.0
  let mut nx_im = 0.0
  let mut ny_re = 0.0
  let mut ny_im = 0.0
  let mut nz_re = 0.0
  let mut nz_im = 0.0

  let n = currents.length()
  let mut i = 0
  while i < n {
    let cur = currents[i]
    let cur_re = cur.re
    let cur_im = cur.im
    let pcs = bases[i]
    let mut p_idx = 0
    while p_idx < pcs.length() {
      let pc = pcs[p_idx]
      let df = pc.f1 - pc.f0
      let len = pc.length

      let phi0 = k * (rx * pc.p0.x + ry * pc.p0.y + rz * pc.p0.z)
      let alpha = k * (rx * pc.d.x + ry * pc.d.y + rz * pc.d.z)
      let (m0_re, m0_im, m1_re, m1_im) = if alpha.abs() < 1.0e-4 {
        let a2 = alpha * alpha
        let a4 = a2 * a2
        (
          1.0 - a2 / 6.0 + a4 / 120.0,
          alpha * (0.5 - a2 / 24.0 + a4 / 720.0),
          0.5 - a2 / 8.0 + a4 / 144.0,
          alpha * (1.0 / 3.0 - a2 / 30.0 + a4 / 840.0),
        )
      } else {
        let sa = @math.sin(alpha)
        let ca = @math.cos(alpha)
        let inv_a = 1.0 / alpha
        let r0 = sa * inv_a
        let i0 = (1.0 - ca) * inv_a
        (r0, i0, (sa - i0) * inv_a, -(ca - r0) * inv_a)
      }
      let cb_re = pc.f0 * m0_re + df * m1_re
      let cb_im = pc.f0 * m0_im + df * m1_im
      let cph = @math.cos(phi0)
      let sph = @math.sin(phi0)
      let t_re = len * (cph * cb_re - sph * cb_im)
      let t_im = len * (cph * cb_im + sph * cb_re)
      let mom_re = cur_re * t_re - cur_im * t_im
      let mom_im = cur_re * t_im + cur_im * t_re
      nx_re = nx_re + pc.tangent.x * mom_re
      nx_im = nx_im + pc.tangent.x * mom_im
      ny_re = ny_re + pc.tangent.y * mom_re
      ny_im = ny_im + pc.tangent.y * mom_im
      nz_re = nz_re + pc.tangent.z * mom_re
      nz_im = nz_im + pc.tangent.z * mom_im

      if pec_ground {
        let phi0_i = k * (rx * pc.p0.x + ry * pc.p0.y - rz * pc.p0.z)
        let alpha_i = k * (rx * pc.d.x + ry * pc.d.y - rz * pc.d.z)
        let (mi0_re, mi0_im, mi1_re, mi1_im) = if alpha_i.abs() < 1.0e-4 {
          let a2 = alpha_i * alpha_i
          let a4 = a2 * a2
          (
            1.0 - a2 / 6.0 + a4 / 120.0,
            alpha_i * (0.5 - a2 / 24.0 + a4 / 720.0),
            0.5 - a2 / 8.0 + a4 / 144.0,
            alpha_i * (1.0 / 3.0 - a2 / 30.0 + a4 / 840.0),
          )
        } else {
          let sa = @math.sin(alpha_i)
          let ca = @math.cos(alpha_i)
          let inv_a = 1.0 / alpha_i
          let r0 = sa * inv_a
          let i0 = (1.0 - ca) * inv_a
          (r0, i0, (sa - i0) * inv_a, -(ca - r0) * inv_a)
        }
        let cbi_re = pc.f0 * mi0_re + df * mi1_re
        let cbi_im = pc.f0 * mi0_im + df * mi1_im
        let cphi = @math.cos(phi0_i)
        let sphi = @math.sin(phi0_i)
        let ti_re = len * (cphi * cbi_re - sphi * cbi_im)
        let ti_im = len * (cphi * cbi_im + sphi * cbi_re)
        let mi_re = cur_re * ti_re - cur_im * ti_im
        let mi_im = cur_re * ti_im + cur_im * ti_re
        nx_re = nx_re - pc.tangent.x * mi_re
        nx_im = nx_im - pc.tangent.x * mi_im
        ny_re = ny_re - pc.tangent.y * mi_re
        ny_im = ny_im - pc.tangent.y * mi_im
        nz_re = nz_re + pc.tangent.z * mi_re
        nz_im = nz_im + pc.tangent.z * mi_im
      }
      p_idx = p_idx + 1
    }
    i = i + 1
  }

  let pref = -k * ETA0_OHM / (4.0 * PI)
  let nth_re = thx * nx_re + thy * ny_re + thz * nz_re
  let nth_im = thx * nx_im + thy * ny_im + thz * nz_im
  let nph_re = phx * nx_re + phy * ny_re
  let nph_im = phx * nx_im + phy * ny_im
  let eth_re = -pref * nth_im
  let eth_im = pref * nth_re
  let eph_re = -pref * nph_im
  let eph_im = pref * nph_re
  let intensity = (
      eth_re * eth_re + eth_im * eth_im + eph_re * eph_re + eph_im * eph_im
    ) /
    (2.0 * ETA0_OHM)
  (c_new(eth_re, eth_im), c_new(eph_re, eph_im), intensity)
}

///|
/// Evaluate far-field radiation intensity `U(rhat)` along an arbitrary unit direction vector `rhat`.
fn eval_far_intensity_vec(
  bases : Array[Array[BasisPiece]],
  currents : Array[Complex],
  k : Double,
  pec_ground : Bool,
  rhat : Vec3,
) -> Double {
  if pec_ground && rhat.z < -1.0e-9 {
    return 0.0
  }
  let cz = if rhat.z > 1.0 {
    1.0
  } else if rhat.z < -1.0 {
    -1.0
  } else {
    rhat.z
  }
  let theta = @math.acos(cz)
  let phi = @math.atan2(rhat.y, rhat.x)
  let (_, _, u) = eval_far_field_dir(bases, currents, k, pec_ground, theta, phi)
  u
}

///|
fn v_cross(a : Vec3, b : Vec3) -> Vec3 {
  {
    x: a.y * b.z - a.z * b.y,
    y: a.z * b.x - a.x * b.z,
    z: a.x * b.y - a.y * b.x,
  }
}

///|
/// Compute Half-Power Beamwidth (HPBW in degrees) in the great-circle plane
/// spanned by peak direction `r_peak` and orthogonal unit vector `u_plane`.
fn compute_plane_hpbw(
  bases : Array[Array[BasisPiece]],
  currents : Array[Complex],
  k : Double,
  pec_ground : Bool,
  r_peak : Vec3,
  u_plane : Vec3,
  u_max : Double,
) -> Double {
  if u_max <= 1.0e-30 {
    return 0.0
  }
  let half_u = 0.5 * u_max
  let mut pos_deg = 180.0
  let mut found_pos = false
  let mut prev_u = u_max
  let mut deg = 1
  while deg <= 180 {
    let rad = deg.to_double() * DEG_TO_RAD
    let dir = v_add(
      v_scale(@math.cos(rad), r_peak),
      v_scale(@math.sin(rad), u_plane),
    )
    if pec_ground && dir.z < -1.0e-9 {
      pos_deg = (deg - 1).to_double()
      found_pos = true
      break
    }
    let u = eval_far_intensity_vec(bases, currents, k, pec_ground, dir)
    if u <= half_u {
      let span = prev_u - u
      let frac = if span > 1.0e-30 { (prev_u - half_u) / span } else { 0.0 }
      pos_deg = (deg - 1).to_double() + frac
      found_pos = true
      break
    }
    prev_u = u
    deg = deg + 1
  }

  let mut neg_deg = 180.0
  let mut found_neg = false
  prev_u = u_max
  deg = 1
  while deg <= 180 {
    let rad = -deg.to_double() * DEG_TO_RAD
    let dir = v_add(
      v_scale(@math.cos(rad), r_peak),
      v_scale(@math.sin(rad), u_plane),
    )
    if pec_ground && dir.z < -1.0e-9 {
      neg_deg = (deg - 1).to_double()
      found_neg = true
      break
    }
    let u = eval_far_intensity_vec(bases, currents, k, pec_ground, dir)
    if u <= half_u {
      let span = prev_u - u
      let frac = if span > 1.0e-30 { (prev_u - half_u) / span } else { 0.0 }
      neg_deg = (deg - 1).to_double() + frac
      found_neg = true
      break
    }
    prev_u = u
    deg = deg + 1
  }

  if !found_pos && !found_neg {
    360.0
  } else {
    pos_deg + neg_deg
  }
}

///|
fn safe_db(ratio : Double) -> Double {
  if ratio <= 1.0e-30 {
    -300.0
  } else {
    10.0 * @math.log10(ratio)
  }
}

///|
/// Integrate total far-field radiated power `P_rad` (W) via 24-pt Gauss-Legendre in `cos(theta)`
/// x 36-pt uniform azimuth `phi` (upper hemisphere when `pec_ground == true`).
fn integrate_radiated_power(
  bases : Array[Array[BasisPiece]],
  currents : Array[Complex],
  k : Double,
  pec : Bool,
) -> Double {
  let n_phi_quad = 36
  let dphi_quad = 2.0 * PI / n_phi_quad.to_double()
  let mut p_rad_w = 0.0
  let mut it = 0
  while it < 24 {
    let cos_th = if pec { 0.5 * (gl24_x[it] + 1.0) } else { gl24_x[it] }
    let wt_th = if pec { 0.5 * gl24_w[it] } else { gl24_w[it] }
    let th = @math.acos(cos_th)
    let mut ip = 0
    while ip < n_phi_quad {
      let ph = ip.to_double() * dphi_quad
      let (_, _, u) = eval_far_field_dir(bases, currents, k, pec, th, ph)
      p_rad_w = p_rad_w + u * wt_th * dphi_quad
      ip = ip + 1
    }
    it = it + 1
  }
  p_rad_w
}

///|
/// Compute the 3D far-field radiation pattern, exact Gauss-Legendre spherical radiated
/// power `P_rad`, directivity, gain, front-to-back ratio, and E/H-plane HPBWs.
fn compute_radiation_pattern(
  deck : NecDeck,
  mesh : WireMesh,
  bases : Array[Array[BasisPiece]],
  currents : Array[Complex],
  k : Double,
  p_in_w : Double,
) -> RadiationPattern {
  let pec = mesh.pec_ground

  // 1. Exact spherical radiated power P_rad via 24-pt Gauss-Legendre in cos(theta) x 36-pt uniform phi
  let n_phi_quad = 36
  let dphi_quad = 2.0 * PI / n_phi_quad.to_double()
  let mut p_rad_w = 0.0
  let mut u_max = 0.0
  let mut peak_theta_deg = 90.0
  let mut peak_phi_deg = 0.0

  let mut it = 0
  while it < 24 {
    // Map [-1, 1] -> [0, 1] for PEC upper hemisphere, or keep [-1, 1] for full sphere
    let cos_th = if pec { 0.5 * (gl24_x[it] + 1.0) } else { gl24_x[it] }
    let wt_th = if pec { 0.5 * gl24_w[it] } else { gl24_w[it] }
    let th = @math.acos(cos_th)
    let mut ip = 0
    while ip < n_phi_quad {
      let ph = ip.to_double() * dphi_quad
      let (_, _, u) = eval_far_field_dir(bases, currents, k, pec, th, ph)
      p_rad_w = p_rad_w + u * wt_th * dphi_quad
      if u > u_max {
        u_max = u
        peak_theta_deg = th * RAD_TO_DEG
        peak_phi_deg = ph * RAD_TO_DEG
      }
      ip = ip + 1
    }
    it = it + 1
  }

  // 2. Evaluate requested RP grid (or default 5-deg grid if RP omitted)
  let rp : PatternCard = match deck.pattern {
    Some(p) => p
    None =>
      if pec {
        {
          n_theta: 19,
          n_phi: 37,
          xnda: 1000,
          theta_start_deg: 0.0,
          phi_start_deg: 0.0,
          theta_step_deg: 5.0,
          phi_step_deg: 10.0,
        }
      } else {
        {
          n_theta: 37,
          n_phi: 37,
          xnda: 1000,
          theta_start_deg: 0.0,
          phi_start_deg: 0.0,
          theta_step_deg: 5.0,
          phi_step_deg: 10.0,
        }
      }
  }

  let theta_angles_deg : Array[Double] = []
  let phi_angles_deg : Array[Double] = []
  let mut ti = 0
  while ti < rp.n_theta {
    theta_angles_deg.push(
      rp.theta_start_deg + ti.to_double() * rp.theta_step_deg,
    )
    ti = ti + 1
  }
  let mut pi = 0
  while pi < rp.n_phi {
    phi_angles_deg.push(rp.phi_start_deg + pi.to_double() * rp.phi_step_deg)
    pi = pi + 1
  }

  let raw_pts : Array[(Double, Double, Complex, Complex, Double)] = []
  for th_deg in theta_angles_deg {
    let th_rad = th_deg * DEG_TO_RAD
    for ph_deg in phi_angles_deg {
      let ph_rad = ph_deg * DEG_TO_RAD
      let (eth, eph, u) = if pec && th_deg > 90.0 + 1.0e-6 {
        (c_zero(), c_zero(), 0.0)
      } else {
        eval_far_field_dir(bases, currents, k, pec, th_rad, ph_rad)
      }
      if u > u_max {
        u_max = u
        peak_theta_deg = th_deg
        peak_phi_deg = ph_deg
      }
      raw_pts.push((th_deg, ph_deg, eth, eph, u))
    }
  }

  // Refine peak on principal horizon / zenith cuts (catches exact theta = 90 deg for dipole/monopole/Yagi)
  let test_thetas : Array[Double] = if pec {
    [0.0, 30.0, 45.0, 60.0, 75.0, 90.0]
  } else {
    [0.0, 45.0, 90.0, 135.0, 180.0]
  }
  let test_phis : Array[Double] = [
    0.0, 45.0, 90.0, 135.0, 180.0, 225.0, 270.0, 315.0,
  ]
  for th_deg in test_thetas {
    for ph_deg in test_phis {
      let (_, _, u) = eval_far_field_dir(
        bases,
        currents,
        k,
        pec,
        th_deg * DEG_TO_RAD,
        ph_deg * DEG_TO_RAD,
      )
      if u > u_max {
        u_max = u
        peak_theta_deg = th_deg
        peak_phi_deg = ph_deg
      }
    }
  }

  let inv_prad = if p_rad_w > 1.0e-30 { 4.0 * PI / p_rad_w } else { 0.0 }
  let inv_pin = if p_in_w > 1.0e-30 { 4.0 * PI / p_in_w } else { 0.0 }

  let points : Array[PatternPoint] = []
  for item in raw_pts {
    let u = item.4
    points.push({
      theta_deg: item.0,
      phi_deg: item.1,
      e_theta: item.2,
      e_phi: item.3,
      intensity_w_sr: u,
      directivity_dbi: safe_db(u * inv_prad),
      gain_dbi: safe_db(u * inv_pin),
    })
  }

  let max_directivity_dbi = safe_db(u_max * inv_prad)
  let max_gain_dbi = safe_db(u_max * inv_pin)

  // 3. Front-to-Back ratio (antipodal in free space; opposite azimuth at peak elevation over PEC)
  let back_theta_deg = if pec { peak_theta_deg } else { 180.0 - peak_theta_deg }
  let back_phi_deg = peak_phi_deg + 180.0
  let (_, _, u_back) = eval_far_field_dir(
    bases,
    currents,
    k,
    pec,
    back_theta_deg * DEG_TO_RAD,
    back_phi_deg * DEG_TO_RAD,
  )
  let front_to_back_db = if u_max <= 1.0e-30 {
    0.0
  } else if u_back <= u_max * 1.0e-6 {
    60.0
  } else {
    10.0 * @math.log10(u_max / u_back)
  }

  // 4. Coordinate-invariant E-plane and H-plane HPBWs from dominant polarization at peak
  let pk_th = peak_theta_deg * DEG_TO_RAD
  let pk_ph = peak_phi_deg * DEG_TO_RAD
  let (e_th_pk, e_ph_pk, _) = eval_far_field_dir(
    bases, currents, k, pec, pk_th, pk_ph,
  )
  let st = @math.sin(pk_th)
  let ct = @math.cos(pk_th)
  let sp = @math.sin(pk_ph)
  let cp = @math.cos(pk_ph)
  let r_peak = vec3(st * cp, st * sp, ct)
  let th_hat = vec3(ct * cp, ct * sp, -st)
  let ph_hat = vec3(-sp, cp, 0.0)
  let e_unit = if c_abs2(e_th_pk) >= c_abs2(e_ph_pk) { th_hat } else { ph_hat }
  let h_unit = v_cross(r_peak, e_unit)

  let hpbw_e_deg = compute_plane_hpbw(
    bases, currents, k, pec, r_peak, e_unit, u_max,
  )
  let hpbw_h_deg = compute_plane_hpbw(
    bases, currents, k, pec, r_peak, h_unit, u_max,
  )

  // 5. Principal E-plane and H-plane 5-degree polar gain cuts (72 samples each)
  let e_plane_cut : Array[(Double, Double)] = []
  let h_plane_cut : Array[(Double, Double)] = []
  let mut ci = 0
  while ci < 72 {
    let ang_deg = ci.to_double() * 5.0
    let rad = ang_deg * DEG_TO_RAD
    let ca = @math.cos(rad)
    let sa = @math.sin(rad)
    let dir_e = v_add(v_scale(ca, r_peak), v_scale(sa, e_unit))
    let dir_h = v_add(v_scale(ca, r_peak), v_scale(sa, h_unit))
    let ue = eval_far_intensity_vec(bases, currents, k, pec, dir_e)
    let uh = eval_far_intensity_vec(bases, currents, k, pec, dir_h)
    e_plane_cut.push((ang_deg, safe_db(ue * inv_pin)))
    h_plane_cut.push((ang_deg, safe_db(uh * inv_pin)))
    ci = ci + 1
  }

  {
    pec_ground: pec,
    theta_angles_deg,
    phi_angles_deg,
    points,
    e_plane_cut,
    h_plane_cut,
    p_rad_w,
    u_max_w_sr: u_max,
    max_directivity_dbi,
    max_gain_dbi,
    peak_theta_deg,
    peak_phi_deg,
    front_to_back_db,
    hpbw_e_deg,
    hpbw_h_deg,
  }
}

///|
/// Sample the 2D polar gain cut (in dBi) in either the E-plane (`is_e_plane = true`)
/// or H-plane (`is_e_plane = false`) at `num_samples` evenly spaced angles over `[0, 360)`.
pub fn sample_principal_plane_cut(
  deck : NecDeck,
  freq_mhz : Double,
  is_e_plane : Bool,
  num_samples~ : Int32 = 180,
) -> Result[Array[(Double, Double)], NecError] {
  if num_samples < 12 {
    return Err(InvalidParameter("num_samples must be >= 12"))
  }
  let mesh = match build_wire_mesh(deck) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let bases = build_basis_functions(mesh)
  let sol = match
    solve_mesh_at_freq(deck, mesh, bases, freq_mhz, DEFAULT_Z0_OHM) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let currents_vec : Array[Complex] = []
  for sc in sol.currents {
    currents_vec.push(sc.current)
  }
  let k = 2.0 * PI / sol.wavelength_m
  let pk_th = sol.pattern.peak_theta_deg * DEG_TO_RAD
  let pk_ph = sol.pattern.peak_phi_deg * DEG_TO_RAD
  let (e_th_pk, e_ph_pk, _) = eval_far_field_dir(
    bases,
    currents_vec,
    k,
    mesh.pec_ground,
    pk_th,
    pk_ph,
  )
  let st = @math.sin(pk_th)
  let ct = @math.cos(pk_th)
  let sp = @math.sin(pk_ph)
  let cp = @math.cos(pk_ph)
  let r_peak = vec3(st * cp, st * sp, ct)
  let th_hat = vec3(ct * cp, ct * sp, -st)
  let ph_hat = vec3(-sp, cp, 0.0)
  let e_unit = if c_abs2(e_th_pk) >= c_abs2(e_ph_pk) { th_hat } else { ph_hat }
  let h_unit = v_cross(r_peak, e_unit)
  let u_axis = if is_e_plane { e_unit } else { h_unit }

  let inv_pin = if sol.p_in_w > 1.0e-30 { 4.0 * PI / sol.p_in_w } else { 0.0 }
  let out : Array[(Double, Double)] = []
  let step = 360.0 / num_samples.to_double()
  let mut i = 0
  while i < num_samples {
    let ang_deg = i.to_double() * step
    let rad = ang_deg * DEG_TO_RAD
    let dir = v_add(
      v_scale(@math.cos(rad), r_peak),
      v_scale(@math.sin(rad), u_axis),
    )
    let u = eval_far_intensity_vec(bases, currents_vec, k, mesh.pec_ground, dir)
    let gain_dbi = safe_db(u * inv_pin)
    out.push((ang_deg, gain_dbi))
    i = i + 1
  }
  Ok(out)
}

///|
/// Expand all `NE`/`NH` cards in a `NecDeck` into ordered 3D Cartesian observation points (meters).
/// - Rectangular (`coord_type == 0`): `z` outer, `y` middle, `x` inner (`x` varies fastest).
/// - NEC-2 spherical (`coord_type == 1`: `r, phi_deg, theta_deg`): `theta` outer, `phi` middle, `r` inner (`r` varies fastest).
pub fn expand_near_field_points(deck : NecDeck) -> Array[Vec3] {
  let pts : Array[Vec3] = []
  for nf in deck.near_fields {
    if nf.coord_type == 0 {
      let mut iz = 0
      while iz < nf.nz {
        let z = nf.z0 + iz.to_double() * nf.dz
        let mut iy = 0
        while iy < nf.ny {
          let y = nf.y0 + iy.to_double() * nf.dy
          let mut ix = 0
          while ix < nf.nx {
            let x = nf.x0 + ix.to_double() * nf.dx
            pts.push(vec3(x, y, z))
            ix = ix + 1
          }
          iy = iy + 1
        }
        iz = iz + 1
      }
    } else {
      let mut it = 0
      while it < nf.nz {
        let th_rad = (nf.z0 + it.to_double() * nf.dz) * DEG_TO_RAD
        let st = @math.sin(th_rad)
        let ct = @math.cos(th_rad)
        let mut ip = 0
        while ip < nf.ny {
          let ph_rad = (nf.y0 + ip.to_double() * nf.dy) * DEG_TO_RAD
          let sp = @math.sin(ph_rad)
          let cp = @math.cos(ph_rad)
          let mut ir = 0
          while ir < nf.nx {
            let r = nf.x0 + ir.to_double() * nf.dx
            pts.push(vec3(r * st * cp, r * st * sp, r * ct))
            ir = ir + 1
          }
          ip = ip + 1
        }
        it = it + 1
      }
    }
  }
  pts
}

///|
/// Evaluate exact 3D complex electric (`E`) and magnetic (`H`) fields at one observation point `obs`.
fn eval_near_field_point(
  bases : Array[Array[BasisPiece]],
  currents : Array[Complex],
  k : Double,
  pec_ground : Bool,
  obs : Vec3,
) -> NearFieldSample {
  if pec_ground && obs.z < -1.0e-9 {
    return {
      position: obs,
      ex: c_zero(),
      ey: c_zero(),
      ez: c_zero(),
      hx: c_zero(),
      hy: c_zero(),
      hz: c_zero(),
      e_mag_v_per_m: 0.0,
      h_mag_a_per_m: 0.0,
      poynting_vec: vec3(0.0, 0.0, 0.0),
      poynting_mag_w_per_m2: 0.0,
    }
  }

  let mut ax_re = 0.0
  let mut ax_im = 0.0
  let mut ay_re = 0.0
  let mut ay_im = 0.0
  let mut az_re = 0.0
  let mut az_im = 0.0

  let mut qx_re = 0.0
  let mut qx_im = 0.0
  let mut qy_re = 0.0
  let mut qy_im = 0.0
  let mut qz_re = 0.0
  let mut qz_im = 0.0

  let mut hx_re = 0.0
  let mut hx_im = 0.0
  let mut hy_re = 0.0
  let mut hy_im = 0.0
  let mut hz_re = 0.0
  let mut hz_im = 0.0

  let n = currents.length()
  let mut i = 0
  while i < n {
    let cur = currents[i]
    let cur_re = cur.re
    let cur_im = cur.im
    let pcs = bases[i]
    let mut p_idx = 0
    while p_idx < pcs.length() {
      let pc = pcs[p_idx]
      let df = pc.f1 - pc.f0
      let len = pc.length
      let a2 = pc.radius * pc.radius
      let passes = if pec_ground { 2 } else { 1 }
      let mut pass = 0
      while pass < passes {
        let is_img = pass == 1
        let q0x = pc.p0.x
        let q0y = pc.p0.y
        let q0z = if is_img { -pc.p0.z } else { pc.p0.z }
        let dx_p = pc.d.x
        let dy_p = pc.d.y
        let dz_p = if is_img { -pc.d.z } else { pc.d.z }
        let cx_p = pc.center.x
        let cy_p = pc.center.y
        let cz_p = if is_img { -pc.center.z } else { pc.center.z }
        let jx = if is_img { -pc.tangent.x } else { pc.tangent.x }
        let jy = if is_img { -pc.tangent.y } else { pc.tangent.y }
        let jz = pc.tangent.z
        let fp_eff = if is_img { -pc.fp } else { pc.fp }

        let dcx = obs.x - cx_p
        let dcy = obs.y - cy_p
        let dcz = obs.z - cz_p
        let dist_c = (dcx * dcx + dcy * dcy + dcz * dcz).sqrt()
        let use_gl16 = dist_c < 2.5 * len
        let nq = if use_gl16 { 16 } else { 8 }

        let mut qi = 0
        while qi < nq {
          let u = if use_gl16 { gl16_x[qi] } else { gl8_x[qi] }
          let wu = (if use_gl16 { gl16_w[qi] } else { gl8_w[qi] }) * len
          let rx = obs.x - (q0x + u * dx_p)
          let ry = obs.y - (q0y + u * dy_p)
          let rz = obs.z - (q0z + u * dz_p)
          let dist2 = rx * rx + ry * ry + rz * rz
          let r = if dist2 < a2 { (dist2 + a2).sqrt() } else { dist2.sqrt() }
          let inv_r = 1.0 / r
          let inv_r3 = inv_r * inv_r * inv_r
          let kr = k * r
          let ckr = @math.cos(kr)
          let skr = @math.sin(kr)

          let g_re = ckr * inv_r
          let g_im = -skr * inv_r
          let k_re = (ckr + kr * skr) * inv_r3
          let k_im = (kr * ckr - skr) * inv_r3

          let fv = pc.f0 + u * df
          let w_vec = wu * fv
          let cv_re = w_vec * (cur_re * g_re - cur_im * g_im)
          let cv_im = w_vec * (cur_re * g_im + cur_im * g_re)
          ax_re = ax_re + jx * cv_re
          ax_im = ax_im + jx * cv_im
          ay_re = ay_re + jy * cv_re
          ay_im = ay_im + jy * cv_im
          az_re = az_re + jz * cv_re
          az_im = az_im + jz * cv_im

          let w_chg = wu * fp_eff
          let cq_re = w_chg * (cur_re * k_re - cur_im * k_im)
          let cq_im = w_chg * (cur_re * k_im + cur_im * k_re)
          qx_re = qx_re + rx * cq_re
          qx_im = qx_im + rx * cq_im
          qy_re = qy_re + ry * cq_re
          qy_im = qy_im + ry * cq_im
          qz_re = qz_re + rz * cq_re
          qz_im = qz_im + rz * cq_im

          let ch_re = w_vec * (cur_re * k_re - cur_im * k_im)
          let ch_im = w_vec * (cur_re * k_im + cur_im * k_re)
          let crx = jy * rz - jz * ry
          let cry = jz * rx - jx * rz
          let crz = jx * ry - jy * rx
          hx_re = hx_re + crx * ch_re
          hx_im = hx_im + crx * ch_im
          hy_re = hy_re + cry * ch_re
          hy_im = hy_im + cry * ch_im
          hz_re = hz_re + crz * ch_re
          hz_im = hz_im + crz * ch_im

          qi = qi + 1
        }
        pass = pass + 1
      }
      p_idx = p_idx + 1
    }
    i = i + 1
  }

  let inv_4pi = 1.0 / (4.0 * PI)
  let e_vec_scale = -k * ETA0_OHM * inv_4pi
  let e_chg_scale = ETA0_OHM / k * inv_4pi
  let ex = c_new(
    -e_vec_scale * ax_im - e_chg_scale * qx_im,
    e_vec_scale * ax_re + e_chg_scale * qx_re,
  )
  let ey = c_new(
    -e_vec_scale * ay_im - e_chg_scale * qy_im,
    e_vec_scale * ay_re + e_chg_scale * qy_re,
  )
  let ez = c_new(
    -e_vec_scale * az_im - e_chg_scale * qz_im,
    e_vec_scale * az_re + e_chg_scale * qz_re,
  )
  let hx = c_new(hx_re * inv_4pi, hx_im * inv_4pi)
  let hy = c_new(hy_re * inv_4pi, hy_im * inv_4pi)
  let hz = c_new(hz_re * inv_4pi, hz_im * inv_4pi)

  let sx = 0.5 *
    (ey.re * hz.re + ey.im * hz.im - (ez.re * hy.re + ez.im * hy.im))
  let sy = 0.5 *
    (ez.re * hx.re + ez.im * hx.im - (ex.re * hz.re + ex.im * hz.im))
  let sz = 0.5 *
    (ex.re * hy.re + ex.im * hy.im - (ey.re * hx.re + ey.im * hx.im))
  let e_mag = (c_abs2(ex) + c_abs2(ey) + c_abs2(ez)).sqrt()
  let h_mag = (c_abs2(hx) + c_abs2(hy) + c_abs2(hz)).sqrt()
  let s_mag = (sx * sx + sy * sy + sz * sz).sqrt()

  {
    position: obs,
    ex,
    ey,
    ez,
    hx,
    hy,
    hz,
    e_mag_v_per_m: e_mag,
    h_mag_a_per_m: h_mag,
    poynting_vec: vec3(sx, sy, sz),
    poynting_mag_w_per_m2: s_mag,
  }
}

///|
/// Evaluate exact 3D near electric (`E`, V/m), magnetic (`H`, A/m), and Poynting (`S`, W/m^2) fields
/// of a `NecDeck` at `freq_mhz`. If `points` is empty, automatically expands observation points
/// from the deck's `NE`/`NH` cards. Supports both `EX 0` voltage-driven and `EX 1` scattered currents.
pub fn compute_near_field(
  deck : NecDeck,
  freq_mhz : Double,
  points~ : Array[Vec3] = [],
) -> Result[NearFieldResult, NecError] {
  if freq_mhz <= 0.0 || freq_mhz.is_nan() || freq_mhz.is_inf() {
    return Err(
      InvalidParameter("freq_mhz must be strictly positive and finite"),
    )
  }
  let obs_pts = if points.length() > 0 {
    points
  } else {
    expand_near_field_points(deck)
  }
  if obs_pts.length() == 0 {
    return Err(
      InvalidNearField(
        0, "no near-field observation points provided and deck defines no NE/NH cards",
      ),
    )
  }
  let mesh = match build_wire_mesh(deck) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let n = mesh.segments.length()
  let bases = build_basis_functions(mesh)
  let freq_hz = freq_mhz * 1.0e6
  let wavelength_m = C0_M_PER_S / freq_hz
  let k = 2.0 * PI / wavelength_m

  let (z_mat, _, _) = match assemble_mom_matrix(deck, mesh, bases, freq_hz) {
    Ok(tup) => tup
    Err(e) => return Err(e)
  }
  let (net_ports, y_net) = match build_port_network(deck, mesh, k) {
    Ok(tup) => tup
    Err(e) => return Err(e)
  }

  let currents_vec : Array[Complex] = if deck.excitations.length() > 0 {
    let rhs : Array[Complex] = Array::make(n, c_zero())
    let clamped : Array[Int32] = []
    for ex in deck.excitations {
      let seg_idx = match resolve_segment_index(mesh, ex.tag, ex.segment) {
        Ok(idx) => idx
        Err(e) => return Err(e)
      }
      rhs[seg_idx] = c_add(rhs[seg_idx], c_new(ex.voltage_re, ex.voltage_im))
      clamped.push(seg_idx)
    }
    match solve_coupled_system(n, z_mat, rhs, net_ports, y_net, clamped) {
      Ok(tup) => tup.0
      Err(e) => return Err(e)
    }
  } else {
    match deck.plane_wave {
      Some(pw) => {
        let rhs_inc = build_plane_wave_rhs(
          bases,
          k,
          mesh.pec_ground,
          pw.theta_deg * DEG_TO_RAD,
          pw.phi_deg * DEG_TO_RAD,
          pw.eta_deg * DEG_TO_RAD,
        )
        match solve_coupled_system(n, z_mat, rhs_inc, net_ports, y_net, []) {
          Ok(tup) => tup.0
          Err(e) => return Err(e)
        }
      }
      None => return Err(NoExcitation)
    }
  }

  let samples : Array[NearFieldSample] = []
  let mut max_e = 0.0
  let mut max_h = 0.0
  let mut max_s = 0.0
  for pt in obs_pts {
    let s = eval_near_field_point(bases, currents_vec, k, mesh.pec_ground, pt)
    if s.e_mag_v_per_m > max_e {
      max_e = s.e_mag_v_per_m
    }
    if s.h_mag_a_per_m > max_h {
      max_h = s.h_mag_a_per_m
    }
    if s.poynting_mag_w_per_m2 > max_s {
      max_s = s.poynting_mag_w_per_m2
    }
    samples.push(s)
  }

  Ok({
    deck_title: deck.title(),
    freq_mhz,
    wavelength_m,
    pec_ground: mesh.pec_ground,
    samples,
    max_e_v_per_m: max_e,
    max_h_a_per_m: max_h,
    max_power_density_w_per_m2: max_s,
  })
}
