///|
/// Run an independent 8-check Poynting power conservation, numerical solver integrity,
/// reciprocity symmetry, and thin-wire discretization audit on an already-computed `NecSimulationResult`.
pub fn audit_simulation(
  sim : NecSimulationResult,
  max_poynting_err~ : Double = 0.01,
  max_residual~ : Double = 1.0e-11,
  max_symmetry~ : Double = 1.0e-8,
  max_seg_lambda~ : Double = 0.15,
  max_radius_over_seg~ : Double = 0.25,
  min_efficiency~ : Double = 0.01,
) -> Result[NecAuditCertificate, NecError] {
  if max_poynting_err <= 0.0 ||
    max_residual <= 0.0 ||
    max_symmetry <= 0.0 ||
    max_seg_lambda <= 0.0 ||
    max_radius_over_seg <= 0.0 ||
    min_efficiency < 0.0 {
    return Err(InvalidParameter("audit tolerances must be finite and positive"))
  }
  if sim.solutions.length() == 0 {
    return Err(InvalidFrequency(0, "empty simulation solutions"))
  }

  let mut worst_poynting = 0.0
  let mut worst_residual = 0.0
  let mut worst_symmetry = 0.0
  let mut worst_seg_lam = 0.0
  let mut min_r_in = sim.solutions[0].primary_feed.r_in_ohm
  let mut min_p_in = sim.solutions[0].p_in_w
  let mut min_p_loss = sim.solutions[0].p_loss_w
  let mut min_eff = sim.solutions[0].radiation_efficiency
  let mut max_eff = sim.solutions[0].radiation_efficiency
  let mut all_finite = true
  let mut powers_consistent = true

  let mut max_seg_len = 0.0
  let mut max_rad_ratio = 0.0
  for seg in sim.mesh.segments {
    if seg.length_m > max_seg_len {
      max_seg_len = seg.length_m
    }
    let ratio = seg.radius_m / seg.length_m
    if ratio > max_rad_ratio {
      max_rad_ratio = ratio
    }
  }

  for sol in sim.solutions {
    // Independently sum feedpoint active input powers and segment ohmic losses so
    // tampering with feedpoints, currents, or cached power totals is always detected.
    if sol.feedpoints.length() > 0 {
      let mut sum_pin = 0.0
      for fp in sol.feedpoints {
        sum_pin = sum_pin + fp.p_in_w
        if fp.p_in_w.is_nan() ||
          fp.p_in_w.is_inf() ||
          fp.r_in_ohm.is_nan() ||
          fp.r_in_ohm.is_inf() ||
          fp.x_in_ohm.is_nan() ||
          fp.x_in_ohm.is_inf() {
          all_finite = false
        }
      }
      let p_scale = if sol.p_in_w.abs() > 1.0e-12 {
        sol.p_in_w.abs()
      } else {
        1.0e-12
      }
      if (sum_pin - sol.p_in_w).abs() > 1.0e-9 * p_scale {
        powers_consistent = false
      }
    }
    if sol.network_loss_w.is_nan() || sol.network_loss_w.is_inf() {
      all_finite = false
    }
    if sol.network_loss_w < min_p_loss {
      min_p_loss = sol.network_loss_w
    }
    if sol.currents.length() > 0 {
      let mut sum_loss = 0.0
      for sc in sol.currents {
        if sc.ohmic_loss_w < 0.0 {
          min_p_loss = sc.ohmic_loss_w
        }
        if sc.ohmic_loss_w.is_nan() || sc.ohmic_loss_w.is_inf() {
          all_finite = false
        }
        sum_loss = sum_loss + sc.ohmic_loss_w
      }
      let l_scale = if sol.p_in_w.abs() > 1.0e-12 {
        sol.p_in_w.abs()
      } else {
        1.0e-12
      }
      if (sum_loss + sol.network_loss_w - sol.p_loss_w).abs() > 1.0e-9 * l_scale {
        powers_consistent = false
      }
    }

    // Independently recompute Poynting balance and radiation efficiency from raw powers
    // so tampering with p_in_w, p_rad_w, or p_loss_w is always detected (anti-illusion).
    let recomputed_poynting = if sol.p_in_w.abs() > 1.0e-30 {
      (sol.p_in_w - (sol.p_rad_w + sol.p_loss_w)).abs() / sol.p_in_w.abs()
    } else {
      (sol.p_in_w - (sol.p_rad_w + sol.p_loss_w)).abs()
    }
    let eff_poynting = if recomputed_poynting >= sol.poynting_rel_error {
      recomputed_poynting
    } else {
      sol.poynting_rel_error
    }
    if eff_poynting > worst_poynting {
      worst_poynting = eff_poynting
    }
    if sol.linear_residual_rel > worst_residual {
      worst_residual = sol.linear_residual_rel
    }
    if sol.matrix_symmetry_err > worst_symmetry {
      worst_symmetry = sol.matrix_symmetry_err
    }
    let seg_lam = max_seg_len / sol.wavelength_m
    if seg_lam > worst_seg_lam {
      worst_seg_lam = seg_lam
    }
    if sol.primary_feed.r_in_ohm < min_r_in {
      min_r_in = sol.primary_feed.r_in_ohm
    }
    if sol.p_in_w < min_p_in {
      min_p_in = sol.p_in_w
    }
    if sol.p_loss_w < min_p_loss {
      min_p_loss = sol.p_loss_w
    }
    let recomputed_eff = if sol.p_in_w > 0.0 {
      sol.p_rad_w / sol.p_in_w
    } else {
      0.0
    }
    if recomputed_eff < min_eff {
      min_eff = recomputed_eff
    }
    if recomputed_eff > max_eff {
      max_eff = recomputed_eff
    }
    if sol.radiation_efficiency < min_eff {
      min_eff = sol.radiation_efficiency
    }
    if sol.radiation_efficiency > max_eff {
      max_eff = sol.radiation_efficiency
    }
    if sol.p_in_w.is_nan() ||
      sol.p_in_w.is_inf() ||
      sol.p_rad_w.is_nan() ||
      sol.p_rad_w.is_inf() ||
      sol.p_loss_w.is_nan() ||
      sol.p_loss_w.is_inf() ||
      sol.poynting_rel_error.is_nan() ||
      sol.poynting_rel_error.is_inf() ||
      sol.linear_residual_rel.is_nan() ||
      sol.linear_residual_rel.is_inf() ||
      sol.matrix_symmetry_err.is_nan() ||
      sol.matrix_symmetry_err.is_inf() ||
      sol.radiation_efficiency.is_nan() ||
      sol.radiation_efficiency.is_inf() ||
      sol.primary_feed.r_in_ohm.is_nan() ||
      sol.primary_feed.r_in_ohm.is_inf() ||
      sol.primary_feed.x_in_ohm.is_nan() ||
      sol.primary_feed.x_in_ohm.is_inf() {
      all_finite = false
    }
  }

  // Pick center frequency sample as the summary snapshot
  let rep_idx = sim.solutions.length() / 2
  let rep = sim.solutions[rep_idx]

  let checks : Array[AuditCheckItem] = []
  let failed_checks : Array[String] = []

  fn record(
    name : String,
    passed : Bool,
    measured : Double,
    threshold : Double,
    detail : String,
  ) -> Unit {
    checks.push({ name, passed, measured, threshold, detail, })
    if !passed {
      failed_checks.push(name)
    }
  }

  record(
    "linear_system_residual",
    all_finite && worst_residual <= max_residual,
    worst_residual,
    max_residual,
    "Relative L2 MoM residual ||Z*I - V||_2 / ||V||_2 across all swept frequencies",
  )
  record(
    "matrix_reciprocity_symmetry",
    all_finite && worst_symmetry <= max_symmetry,
    worst_symmetry,
    max_symmetry,
    "True unsymmetrized Galerkin Lorentz reciprocity max|Z_mn - Z_nm| / max|Z|",
  )
  record(
    "positive_input_resistance",
    all_finite && min_r_in > 0.0 && min_p_in > 0.0,
    min_r_in,
    0.0,
    "Passivity check: feedpoint resistance R_in > 0 ohm and input power P_in > 0 W",
  )
  record(
    "poynting_power_conservation",
    all_finite && powers_consistent && worst_poynting <= max_poynting_err,
    worst_poynting,
    max_poynting_err,
    "Poynting theorem balance |P_in - (P_rad + P_loss)| / P_in and feed/loss consistency",
  )
  record(
    "efficiency_physical_bounds",
    all_finite && min_eff >= min_efficiency && max_eff <= 1.005,
    min_eff,
    min_efficiency,
    "Radiation efficiency eta = P_rad / P_in within [min_efficiency, 1.005]",
  )
  record(
    "non_negative_ohmic_loss",
    all_finite && min_p_loss >= 0.0,
    min_p_loss,
    0.0,
    "Passive ohmic wire/load dissipation P_loss >= 0 W",
  )
  record(
    "thin_wire_segment_lambda",
    all_finite && worst_seg_lam <= max_seg_lambda,
    worst_seg_lam,
    max_seg_lambda,
    "Spatial discretization check max(delta_l / lambda) <= threshold",
  )
  record(
    "thin_wire_radius_ratio",
    all_finite && max_rad_ratio <= max_radius_over_seg,
    max_rad_ratio,
    max_radius_over_seg,
    "Thin-wire kernel aspect ratio check max(a / delta_l) <= threshold",
  )

  Ok({
    certified: failed_checks.length() == 0,
    deck_title: sim.deck_title,
    canonical_sha256_hex: sim.canonical_sha256_hex,
    freq_mhz: rep.freq_mhz,
    p_in_w: rep.p_in_w,
    p_rad_w: rep.p_rad_w,
    p_loss_w: rep.p_loss_w,
    radiation_efficiency: rep.radiation_efficiency,
    poynting_rel_error: worst_poynting,
    linear_residual_rel: worst_residual,
    matrix_symmetry_err: worst_symmetry,
    max_seg_over_lambda: worst_seg_lam,
    max_radius_over_seg: max_rad_ratio,
    checks,
    failed_checks,
  })
}

///|
/// Run an independent 8-check Poynting power conservation, numerical solver integrity,
/// reciprocity symmetry, and thin-wire discretization audit across all frequencies of a `NecDeck`.
pub fn audit_nec(
  deck : NecDeck,
  z0_ohm~ : Double = DEFAULT_Z0_OHM,
  max_poynting_err~ : Double = 0.01,
  max_residual~ : Double = 1.0e-11,
  max_symmetry~ : Double = 1.0e-8,
  max_seg_lambda~ : Double = 0.15,
  max_radius_over_seg~ : Double = 0.25,
  min_efficiency~ : Double = 0.01,
) -> Result[NecAuditCertificate, NecError] {
  let sim = match simulate_nec(deck, z0_ohm~) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  audit_simulation(
    sim,
    max_poynting_err~,
    max_residual~,
    max_symmetry~,
    max_seg_lambda~,
    max_radius_over_seg~,
    min_efficiency~,
  )
}

///|
/// Compare two NEC-2 antenna designs across their frequency sweeps for regression
/// testing, tuning verification, or unit-scaling invariance (`GS`) gates.
pub fn diff_nec(
  deck_a : NecDeck,
  deck_b : NecDeck,
  z0_ohm~ : Double = DEFAULT_Z0_OHM,
  max_z_rel_tol~ : Double = 1.0e-6,
  max_vswr_tol~ : Double = 0.05,
  max_gain_tol_db~ : Double = 0.05,
) -> Result[NecDiffReport, NecError] {
  let sim_a = match simulate_nec(deck_a, z0_ohm~) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let sim_b = match simulate_nec(deck_b, z0_ohm~) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let na = sim_a.solutions.length()
  let nb = sim_b.solutions.length()
  let n_common = if na < nb { na } else { nb }

  let mut max_z_abs = 0.0
  let mut max_z_rel = 0.0
  let mut max_vswr_diff = 0.0
  let mut max_gain_diff = 0.0

  let mut i = 0
  while i < n_common {
    let sa = sim_a.solutions[i]
    let sb = sim_b.solutions[i]
    let dz = c_abs(c_sub(sa.primary_feed.z_in, sb.primary_feed.z_in))
    let zmag = c_abs(sa.primary_feed.z_in)
    let zrel = if zmag > 1.0e-12 { dz / zmag } else { dz }
    if dz > max_z_abs {
      max_z_abs = dz
    }
    if zrel > max_z_rel {
      max_z_rel = zrel
    }
    let dv = (sa.primary_feed.vswr - sb.primary_feed.vswr).abs()
    if dv > max_vswr_diff {
      max_vswr_diff = dv
    }
    let dg = (sa.pattern.max_gain_dbi - sb.pattern.max_gain_dbi).abs()
    if dg > max_gain_diff {
      max_gain_diff = dg
    }
    i = i + 1
  }

  let rep_a = sim_a.solutions[na / 2]
  let rep_b = sim_b.solutions[nb / 2]
  let fb_delta_db = rep_b.pattern.front_to_back_db -
    rep_a.pattern.front_to_back_db
  let resonant_freq_shift_mhz = sim_b.resonant_freq_mhz -
    sim_a.resonant_freq_mhz

  let within_tolerance = na == nb &&
    max_z_rel <= max_z_rel_tol &&
    max_vswr_diff <= max_vswr_tol &&
    max_gain_diff <= max_gain_tol_db

  Ok({
    freq_count_a: na,
    freq_count_b: nb,
    z_in_max_abs_diff_ohm: max_z_abs,
    z_in_max_rel_diff: max_z_rel,
    vswr_max_abs_diff: max_vswr_diff,
    gain_max_abs_diff_db: max_gain_diff,
    fb_delta_db,
    resonant_freq_shift_mhz,
    within_tolerance,
  })
}
