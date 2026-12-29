///|
/// Built-in Fixture 1: Center-fed resonant half-wave dipole in free space
/// (`L = 0.478 m`, `a = 1 mm`, `N = 21`, swept 260–340 MHz around `f0 = 299.792458 MHz` where `lambda = 1.0 m`).
pub fn fixture_halfwave_dipole() -> NecDeck {
  {
    comments: [
      "Half-Wave Resonant Dipole (L=0.478m, a=1mm, 21 segs, Free Space)", "Clean-room moonbit-nec2 textbook benchmark around lambda = 1.0 m (299.792458 MHz)",
    ],
    geometry_cards: [
      Gw({
        tag: 1,
        segments: 21,
        x1: 0.0,
        y1: 0.0,
        z1: -0.239,
        x2: 0.0,
        y2: 0.0,
        z2: 0.239,
        radius: 0.001,
        taper: None,
      }),
    ],
    ge_flag: FreeSpace,
    excitations: [{ tag: 1, segment: 11, voltage_re: 1.0, voltage_im: 0.0, }],
    plane_wave: None,
    loads: [],
    networks: [],
    transmission_lines: [],
    ground: FreeSpace,
    frequency: { mode: Linear, count: 9, start_mhz: 259.792458, step: 10.0, },
    pattern: Some({
      n_theta: 37,
      n_phi: 37,
      xnda: 1000,
      theta_start_deg: 0.0,
      phi_start_deg: 0.0,
      theta_step_deg: 5.0,
      phi_step_deg: 10.0,
    }),
    near_fields: [],
  }
}

///|
/// Built-in Fixture 2: Quarter-wave vertical monopole over infinite PEC ground (`GE 1`, `GN 1`).
/// Exact physical half of `fixture_halfwave_dipole` (`L = 0.239 m`, `N = 11`, base-fed at segment 1).
pub fn fixture_quarterwave_monopole() -> NecDeck {
  {
    comments: [
      "Quarter-Wave Vertical Monopole over PEC Ground (L=0.239m, a=1mm, 11 segs)",
      "Verifies exact PEC image theory: Z_in ~ 36.5 ohm, D ~ 5.15 dBi (+3.01 dB over dipole)",
    ],
    geometry_cards: [
      Gw({
        tag: 1,
        segments: 11,
        x1: 0.0,
        y1: 0.0,
        z1: 0.0,
        x2: 0.0,
        y2: 0.0,
        z2: 0.239,
        radius: 0.001,
        taper: None,
      }),
    ],
    ge_flag: PecGroundImage,
    excitations: [{ tag: 1, segment: 1, voltage_re: 1.0, voltage_im: 0.0, }],
    plane_wave: None,
    loads: [],
    networks: [],
    transmission_lines: [],
    ground: PerfectGround,
    frequency: { mode: Linear, count: 9, start_mhz: 259.792458, step: 10.0, },
    pattern: Some({
      n_theta: 19,
      n_phi: 37,
      xnda: 1000,
      theta_start_deg: 0.0,
      phi_start_deg: 0.0,
      theta_step_deg: 5.0,
      phi_step_deg: 10.0,
    }),
    near_fields: [],
  }
}

///|
/// Built-in Fixture 3: 3-element parasitic Yagi-Uda directional beam along `+X`
/// (reflector `0.495 m`, driven `0.473 m`, director `0.440 m`, `45` total segments).
pub fn fixture_yagi_3el() -> NecDeck {
  {
    comments: [
      "3-Element Yagi-Uda Directional Beam along +X (299.792458 MHz, 45 segs)", "Reflector x=-0.20m (L=0.495m), Driven x=0 (L=0.473m), Director x=+0.15m (L=0.440m)",
    ],
    geometry_cards: [
      Gw({
        tag: 1,
        segments: 15,
        x1: -0.2,
        y1: -0.2475,
        z1: 0.0,
        x2: -0.2,
        y2: 0.2475,
        z2: 0.0,
        radius: 0.003,
        taper: None,
      }),
      Gw({
        tag: 2,
        segments: 15,
        x1: 0.0,
        y1: -0.2365,
        z1: 0.0,
        x2: 0.0,
        y2: 0.2365,
        z2: 0.0,
        radius: 0.003,
        taper: None,
      }),
      Gw({
        tag: 3,
        segments: 15,
        x1: 0.15,
        y1: -0.22,
        z1: 0.0,
        x2: 0.15,
        y2: 0.22,
        z2: 0.0,
        radius: 0.003,
        taper: None,
      }),
    ],
    ge_flag: FreeSpace,
    excitations: [{ tag: 2, segment: 8, voltage_re: 1.0, voltage_im: 0.0, }],
    plane_wave: None,
    loads: [],
    networks: [],
    transmission_lines: [],
    ground: FreeSpace,
    frequency: { mode: Linear, count: 5, start_mhz: 289.792458, step: 5.0, },
    pattern: Some({
      n_theta: 37,
      n_phi: 37,
      xnda: 1000,
      theta_start_deg: 0.0,
      phi_start_deg: 0.0,
      theta_step_deg: 5.0,
      phi_step_deg: 10.0,
    }),
    near_fields: [],
  }
}

///|
/// Built-in Fixture 4: Resistively loaded finite-conductivity copper dipole
/// (`LD 5` copper `sigma = 5.8e7 S/m` on all segments + `LD 0` `25 ohm` series resistor at feed).
pub fn fixture_loaded_copper_dipole() -> NecDeck {
  {
    comments: [
      "Resistively Loaded Copper Half-Wave Dipole (LD 5 sigma=5.8e7 S/m + LD 0 R=25 ohm)",
      "Verifies Poynting power balance P_in = P_rad + P_loss and radiation efficiency eta",
    ],
    geometry_cards: [
      Gw({
        tag: 1,
        segments: 21,
        x1: 0.0,
        y1: 0.0,
        z1: -0.239,
        x2: 0.0,
        y2: 0.0,
        z2: 0.239,
        radius: 0.001,
        taper: None,
      }),
    ],
    ge_flag: FreeSpace,
    excitations: [{ tag: 1, segment: 11, voltage_re: 1.0, voltage_im: 0.0, }],
    plane_wave: None,
    loads: [
      { kind: WireConductivity(5.8e7), tag: 1, seg_start: 0, seg_end: 0, },
      { kind: SeriesRlc(25.0, 0.0, 0.0), tag: 1, seg_start: 11, seg_end: 11, },
    ],
    networks: [],
    transmission_lines: [],
    ground: FreeSpace,
    frequency: { mode: Linear, count: 5, start_mhz: 279.792458, step: 10.0, },
    pattern: Some({
      n_theta: 37,
      n_phi: 37,
      xnda: 1000,
      theta_start_deg: 0.0,
      phi_start_deg: 0.0,
      theta_step_deg: 5.0,
      phi_step_deg: 10.0,
    }),
    near_fields: [],
  }
}

///|
/// Built-in Fixture 5a: Exact physical twin of `fixture_halfwave_dipole` authored in
/// centimeters with `GS 0 0 0.01`, verifying `< 1e-12` physical unit invariance.
pub fn fixture_dipole_scaled_cm() -> NecDeck {
  {
    comments: [
      "Half-Wave Resonant Dipole authored in Centimeters (GS 0 0 0.01)", "Physical unit-invariance twin of dipole_halfwave.nec (< 1e-12 drift)",
    ],
    geometry_cards: [
      Gw({
        tag: 1,
        segments: 21,
        x1: 0.0,
        y1: 0.0,
        z1: -23.9,
        x2: 0.0,
        y2: 0.0,
        z2: 23.9,
        radius: 0.1,
        taper: None,
      }),
      Gs({ factor: 0.01, }),
    ],
    ge_flag: FreeSpace,
    excitations: [{ tag: 1, segment: 11, voltage_re: 1.0, voltage_im: 0.0, }],
    plane_wave: None,
    loads: [],
    networks: [],
    transmission_lines: [],
    ground: FreeSpace,
    frequency: { mode: Linear, count: 9, start_mhz: 259.792458, step: 10.0, },
    pattern: Some({
      n_theta: 37,
      n_phi: 37,
      xnda: 1000,
      theta_start_deg: 0.0,
      phi_start_deg: 0.0,
      theta_step_deg: 5.0,
      phi_step_deg: 10.0,
    }),
    near_fields: [],
  }
}

///|
/// Built-in Fixture 5b: Exact physical twin of `fixture_halfwave_dipole` authored in
/// international inches (`1 in = 0.0254 m`) with `GS 0 0 0.0254`.
pub fn fixture_dipole_scaled_inches() -> NecDeck {
  {
    comments: [
      "Half-Wave Resonant Dipole authored in Inches (GS 0 0 0.0254)", "Physical unit-invariance twin of dipole_halfwave.nec (< 1e-12 drift)",
    ],
    geometry_cards: [
      Gw({
        tag: 1,
        segments: 21,
        x1: 0.0,
        y1: 0.0,
        z1: -0.239 / 0.0254,
        x2: 0.0,
        y2: 0.0,
        z2: 0.239 / 0.0254,
        radius: 0.001 / 0.0254,
        taper: None,
      }),
      Gs({ factor: 0.0254, }),
    ],
    ge_flag: FreeSpace,
    excitations: [{ tag: 1, segment: 11, voltage_re: 1.0, voltage_im: 0.0, }],
    plane_wave: None,
    loads: [],
    networks: [],
    transmission_lines: [],
    ground: FreeSpace,
    frequency: { mode: Linear, count: 9, start_mhz: 259.792458, step: 10.0, },
    pattern: Some({
      n_theta: 37,
      n_phi: 37,
      xnda: 1000,
      theta_start_deg: 0.0,
      phi_start_deg: 0.0,
      theta_step_deg: 5.0,
      phi_step_deg: 10.0,
    }),
    near_fields: [],
  }
}

///|
/// Built-in Fixture 7: Coupled 2-element quadrature phased dipole array
/// (`d = 0.25 lambda = 0.25 m` along X, `L = 0.478 m`, `a = 1 mm`, 15 segs/element,
/// 90-degree progressive phase shift `V1 = 1+0j`, `V2 = 0-1j` producing an end-fire
/// cardioid beam along `+X` and enabling exact 2-port mutual impedance `Z12` & `.s2p` export).
pub fn fixture_phased_array_2el() -> NecDeck {
  {
    comments: [
      "2-Element Coupled Quadrature Phased Dipole Array (d=0.25m, 0/-90 deg end-fire +X)",
      "Verifies 2-port mutual impedance Z12, Lorentz reciprocity |Z12-Z21|, and Touchstone .s2p export",
    ],
    geometry_cards: [
      Gw({
        tag: 1,
        segments: 15,
        x1: -0.125,
        y1: 0.0,
        z1: -0.239,
        x2: -0.125,
        y2: 0.0,
        z2: 0.239,
        radius: 0.001,
        taper: None,
      }),
      Gw({
        tag: 2,
        segments: 15,
        x1: 0.125,
        y1: 0.0,
        z1: -0.239,
        x2: 0.125,
        y2: 0.0,
        z2: 0.239,
        radius: 0.001,
        taper: None,
      }),
    ],
    ge_flag: FreeSpace,
    excitations: [
      { tag: 1, segment: 8, voltage_re: 1.0, voltage_im: 0.0, },
      { tag: 2, segment: 8, voltage_re: 0.0, voltage_im: -1.0, },
    ],
    plane_wave: None,
    loads: [],
    networks: [],
    transmission_lines: [],
    ground: FreeSpace,
    frequency: { mode: Linear, count: 5, start_mhz: 279.792458, step: 10.0, },
    pattern: Some({
      n_theta: 37,
      n_phi: 37,
      xnda: 1000,
      theta_start_deg: 0.0,
      phi_start_deg: 0.0,
      theta_step_deg: 5.0,
      phi_step_deg: 10.0,
    }),
    near_fields: [],
  }
}

///|
/// Built-in Fixture 8: Classic 4-radial drooping quarter-wave ground-plane antenna
/// built with `GR 1 4` cylindrical symmetry (5-way KCL wire junction at feed origin,
/// naturally matched near 50 ohm with omnidirectional H-plane radiation).
pub fn fixture_ground_plane_4radial() -> NecDeck {
  {
    comments: [
      "4-Radial 45-deg Drooping Quarter-Wave Ground-Plane Antenna (GR 1 4, 37 segs)",
      "Verifies GR cylindrical symmetry, 5-way KCL wire junction, and natural ~50 ohm coax match",
    ],
    geometry_cards: [
      Gw({
        tag: 1,
        segments: 7,
        x1: 0.0,
        y1: 0.0,
        z1: 0.0,
        x2: 0.175,
        y2: 0.0,
        z2: -0.175,
        radius: 0.001,
        taper: None,
      }),
      Gr({ tag_increment: 1, num_copies: 4, }),
      Gw({
        tag: 5,
        segments: 9,
        x1: 0.0,
        y1: 0.0,
        z1: 0.0,
        x2: 0.0,
        y2: 0.0,
        z2: 0.239,
        radius: 0.001,
        taper: None,
      }),
    ],
    ge_flag: FreeSpace,
    excitations: [{ tag: 5, segment: 1, voltage_re: 1.0, voltage_im: 0.0, }],
    plane_wave: None,
    loads: [],
    networks: [],
    transmission_lines: [],
    ground: FreeSpace,
    frequency: { mode: Linear, count: 5, start_mhz: 279.792458, step: 10.0, },
    pattern: Some({
      n_theta: 37,
      n_phi: 37,
      xnda: 1000,
      theta_start_deg: 0.0,
      phi_start_deg: 0.0,
      theta_step_deg: 5.0,
      phi_step_deg: 10.0,
    }),
    near_fields: [],
  }
}

///|
/// Built-in Fixture 9: Coupled 3-element linear phased dipole array constructed with `GM`
/// replication (`d = 0.25 m`, 39 segs, 3 `EX 0` ports with 0/-90/-180 deg progressive phase),
/// verifying general N-port `[Y]`/`[Z]`/`[S]` extraction, mutual-coupling voltage synthesis, and `.s3p` export.
pub fn fixture_phased_array_3el() -> NecDeck {
  {
    comments: [
      "3-Element Coupled Linear Phased Dipole Array (GM replication, d=0.25m, 3 ports)",
      "Verifies 3x3 mutual impedance [Z], scattering [S], Lorentz reciprocity, and Touchstone .s3p export",
    ],
    geometry_cards: [
      Gw({
        tag: 1,
        segments: 13,
        x1: -0.25,
        y1: 0.0,
        z1: -0.239,
        x2: -0.25,
        y2: 0.0,
        z2: 0.239,
        radius: 0.001,
        taper: None,
      }),
      Gm({
        tag_increment: 1,
        num_new: 2,
        rot_x_deg: 0.0,
        rot_y_deg: 0.0,
        rot_z_deg: 0.0,
        dx: 0.25,
        dy: 0.0,
        dz: 0.0,
        start_tag: 1,
      }),
    ],
    ge_flag: FreeSpace,
    excitations: [
      { tag: 1, segment: 7, voltage_re: 1.0, voltage_im: 0.0, },
      { tag: 2, segment: 7, voltage_re: 0.0, voltage_im: -1.0, },
      { tag: 3, segment: 7, voltage_re: -1.0, voltage_im: 0.0, },
    ],
    plane_wave: None,
    loads: [],
    networks: [],
    transmission_lines: [],
    ground: FreeSpace,
    frequency: { mode: Linear, count: 3, start_mhz: 289.792458, step: 10.0, },
    pattern: Some({
      n_theta: 37,
      n_phi: 37,
      xnda: 1000,
      theta_start_deg: 0.0,
      phi_start_deg: 0.0,
      theta_step_deg: 5.0,
      phi_step_deg: 10.0,
    }),
    near_fields: [],
  }
}

///|
/// Built-in Fixture 10: 3-Element Log-Periodic Dipole Array (LPDA) interconnected by
/// crossed 180-degree phase-reversed `TL` transmission lines (`Z0 = -200 ohm`, `45` segs),
/// driven only at the front shortest element (`tag 1 seg 8`), radiating end-fire toward `+X`,
/// with an axial `NE` near-field probe line.
pub fn fixture_lpda_3el_tl() -> NecDeck {
  {
    comments: [
      "3-Element Log-Periodic Dipole Array with Crossed TL Phasing Lines (Z0=-200 ohm, 45 segs)",
      "Verifies TL two-port coupling, crossed 180-deg end-fire beamforming (+X), Poynting balance, and NE near-field",
    ],
    geometry_cards: [
      Gw({
        tag: 1,
        segments: 15,
        x1: 0.0,
        y1: -0.2025,
        z1: 0.0,
        x2: 0.0,
        y2: 0.2025,
        z2: 0.0,
        radius: 0.002,
        taper: None,
      }),
      Gw({
        tag: 2,
        segments: 15,
        x1: -0.14,
        y1: -0.234,
        z1: 0.0,
        x2: -0.14,
        y2: 0.234,
        z2: 0.0,
        radius: 0.002,
        taper: None,
      }),
      Gw({
        tag: 3,
        segments: 15,
        x1: -0.3,
        y1: -0.27,
        z1: 0.0,
        x2: -0.3,
        y2: 0.27,
        z2: 0.0,
        radius: 0.002,
        taper: None,
      }),
    ],
    ge_flag: FreeSpace,
    excitations: [{ tag: 1, segment: 8, voltage_re: 1.0, voltage_im: 0.0, }],
    plane_wave: None,
    loads: [],
    networks: [],
    transmission_lines: [
      {
        tag1: 1,
        seg1: 8,
        tag2: 2,
        seg2: 8,
        z0_ohm: -200.0,
        length_m: 0.0,
        y1_re: 0.0,
        y1_im: 0.0,
        y2_re: 0.0,
        y2_im: 0.0,
      },
      {
        tag1: 2,
        seg1: 8,
        tag2: 3,
        seg2: 8,
        z0_ohm: -200.0,
        length_m: 0.0,
        y1_re: 0.0,
        y1_im: 0.0,
        y2_re: 0.0,
        y2_im: 0.0,
      },
    ],
    ground: FreeSpace,
    frequency: { mode: Linear, count: 5, start_mhz: 279.792458, step: 10.0, },
    pattern: Some({
      n_theta: 37,
      n_phi: 37,
      xnda: 1000,
      theta_start_deg: 0.0,
      phi_start_deg: 0.0,
      theta_step_deg: 5.0,
      phi_step_deg: 10.0,
    }),
    near_fields: [
      {
        is_magnetic: false,
        coord_type: 0,
        nx: 3,
        ny: 1,
        nz: 1,
        x0: 0.25,
        y0: 0.0,
        z0: 0.0,
        dx: 0.25,
        dy: 0.0,
        dz: 0.0,
      },
    ],
  }
}
