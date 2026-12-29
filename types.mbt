///|
/// Mathematical constant `pi`.
pub const PI : Double = @math.PI

///|
/// Degrees-to-radians conversion factor (`pi / 180`).
pub const DEG_TO_RAD : Double = 0.017453292519943295

///|
/// Radians-to-degrees conversion factor (`180 / pi`).
pub const RAD_TO_DEG : Double = 57.29577951308232

///|
/// Exact speed of light in vacuum (`299,792,458 m/s`).
pub const C0_M_PER_S : Double = 299792458.0

///|
/// Free-space magnetic permeability (`4 * pi * 1e-7 H/m`).
pub const MU0_H_PER_M : Double = 1.2566370614359173e-6

///|
/// Intrinsic wave impedance of free space (`eta0 = mu0 * c0 = 376.73031346177066 ohm`).
pub const ETA0_OHM : Double = 376.73031346177066

///|
/// Default reference characteristic impedance for S11 / VSWR / Smith chart (`50.0 ohm`).
pub const DEFAULT_Z0_OHM : Double = 50.0

///|
/// 3D Cartesian vector / point in meters.
#derive(Debug, Eq, ToJson)
pub(all) struct Vec3 {
  x : Double
  y : Double
  z : Double
}

///|
/// Construct a 3D Cartesian vector.
pub fn vec3(x : Double, y : Double, z : Double) -> Vec3 {
  { x, y, z, }
}

///|
/// Complex number `re + j * im` (IEEE-754 double precision).
#derive(Debug, Eq, ToJson)
pub(all) struct Complex {
  re : Double
  im : Double
}

///|
/// Fail-closed diagnostic errors emitted by the NEC-2 parser, geometry expander, and MoM solver.
#derive(Debug, Eq, ToJson)
pub(all) enum NecError {
  /// Input text contains no non-whitespace characters.
  EmptyInput
  /// Syntax or structural card error at 1-based line number.
  InvalidCard(Int32, String)
  /// Valid NEC-2 mnemonic that is explicitly outside the supported thin-wire/PEC scope (fail-closed).
  UnsupportedCard(Int32, String)
  /// Card at 1-based line number has fewer fields than required (`line, mnemonic, expected_min, actual`).
  InvalidFieldCount(Int32, String, Int32, Int32)
  /// Malformed numeric literal (`line, field_name, token`).
  InvalidNumber(Int32, String, String)
  /// Invalid wire, arc, helix, transform, or scale geometry (`line, detail`).
  InvalidGeometry(Int32, String)
  /// Missing geometry termination card `GE`.
  MissingGeometryEnd
  /// Missing deck termination card `EN`.
  MissingDeckEnd
  /// Invalid or unsupported `EX` excitation card (`line, detail`).
  InvalidExcitation(Int32, String)
  /// Invalid or unsupported `LD` load card (`line, detail`).
  InvalidLoad(Int32, String)
  /// Invalid or unsupported `GN` ground card (`line, detail`).
  InvalidGround(Int32, String)
  /// Invalid `FR` frequency sweep card (`line, detail`).
  InvalidFrequency(Int32, String)
  /// Invalid `RP` radiation pattern card (`line, detail`).
  InvalidPattern(Int32, String)
  /// Invalid `NT` admittance network or `TL` transmission line card (`line, detail`).
  InvalidNetwork(Int32, String)
  /// Invalid `NE` / `NH` near-field request card (`line, detail`).
  InvalidNearField(Int32, String)
  /// Expanded mesh contains zero wire segments.
  NoWireSegments
  /// Deck contains no `EX` excitation source.
  NoExcitation
  /// Dense complex MoM impedance matrix is singular at pivot index `row`.
  SingularMatrix(Int32)
  /// Invalid UTF-8 or UTF-16 byte encoding (`detail`).
  InvalidEncoding(String)
  /// Invalid runtime API or audit parameter.
  InvalidParameter(String)
}

///|
/// Format a `NecError` as a human-readable diagnostic string.
pub fn NecError::message(self : NecError) -> String {
  match self {
    EmptyInput => "Empty NEC-2 input deck"
    InvalidCard(line, msg) => "Line " + line.to_string() + ": " + msg
    UnsupportedCard(line, card) =>
      "Line " +
      line.to_string() +
      ": unsupported NEC-2 card '" +
      card +
      "' (fail-closed)"
    InvalidFieldCount(line, card, expected, actual) =>
      "Line " +
      line.to_string() +
      ": card '" +
      card +
      "' requires at least " +
      expected.to_string() +
      " fields, got " +
      actual.to_string()
    InvalidNumber(line, field, tok) =>
      "Line " +
      line.to_string() +
      ": invalid number for " +
      field +
      " ('" +
      tok +
      "')"
    InvalidGeometry(line, msg) =>
      "Line " + line.to_string() + ": geometry error: " + msg
    MissingGeometryEnd => "Missing required 'GE' (Geometry End) card"
    MissingDeckEnd => "Missing required 'EN' (End of Run) card"
    InvalidExcitation(line, msg) =>
      "Line " + line.to_string() + ": excitation error: " + msg
    InvalidLoad(line, msg) =>
      "Line " + line.to_string() + ": load error: " + msg
    InvalidGround(line, msg) =>
      "Line " + line.to_string() + ": ground error: " + msg
    InvalidFrequency(line, msg) =>
      "Line " + line.to_string() + ": frequency error: " + msg
    InvalidPattern(line, msg) =>
      "Line " + line.to_string() + ": radiation pattern error: " + msg
    InvalidNetwork(line, msg) =>
      "Line " + line.to_string() + ": network/transmission-line error: " + msg
    InvalidNearField(line, msg) =>
      "Line " + line.to_string() + ": near-field error: " + msg
    NoWireSegments => "Expanded geometry contains zero wire segments"
    NoExcitation => "NEC-2 deck defines no excitation (EX) source"
    SingularMatrix(row) =>
      "Singular complex MoM impedance matrix at pivot row " + row.to_string()
    InvalidEncoding(msg) => "Invalid byte encoding: " + msg
    InvalidParameter(msg) => "Invalid parameter: " + msg
  }
}

///|
/// Tapered wire continuation card (`GC`), immediately following a `GW` with `radius == 0`.
#derive(Debug, Eq, ToJson)
pub(all) struct WireTaperCard {
  /// Geometric ratio of successive segment lengths (`rdel = 1.0` gives equal lengths).
  length_ratio : Double
  /// Wire radius of the first segment (meters).
  radius_start : Double
  /// Wire radius of the last segment (meters).
  radius_end : Double
}

///|
/// Straight wire geometry card (`GW`), with optional `GC` length/radius taper continuation.
#derive(Debug, Eq, ToJson)
pub(all) struct WireCard {
  tag : Int32
  segments : Int32
  x1 : Double
  y1 : Double
  z1 : Double
  x2 : Double
  y2 : Double
  z2 : Double
  radius : Double
  taper : WireTaperCard?
}

///|
/// Circular wire arc card in the X-Z plane (`GA`).
#derive(Debug, Eq, ToJson)
pub(all) struct ArcCard {
  tag : Int32
  segments : Int32
  arc_radius : Double
  angle1_deg : Double
  angle2_deg : Double
  wire_radius : Double
}

///|
/// Helix or spiral geometry card along the Z axis (`GH`).
#derive(Debug, Eq, ToJson)
pub(all) struct HelixCard {
  tag : Int32
  segments : Int32
  turn_spacing : Double
  total_length : Double
  rx_start : Double
  ry_start : Double
  rx_end : Double
  ry_end : Double
  wire_radius : Double
}

///|
/// Coordinate rotation, translation, and replication card (`GM`).
#derive(Debug, Eq, ToJson)
pub(all) struct TransformCard {
  tag_increment : Int32
  num_new : Int32
  rot_x_deg : Double
  rot_y_deg : Double
  rot_z_deg : Double
  dx : Double
  dy : Double
  dz : Double
  start_tag : Int32
}

///|
/// Cylindrical rotational replication card around the Z axis (`GR`).
#derive(Debug, Eq, ToJson)
pub(all) struct CylindricalSymmetryCard {
  tag_increment : Int32
  num_copies : Int32
}

///|
/// Coordinate-plane reflection card (`GX`).
#derive(Debug, Eq, ToJson)
pub(all) struct ReflectionCard {
  tag_increment : Int32
  reflect_x : Bool
  reflect_y : Bool
  reflect_z : Bool
}

///|
/// Global structure geometry scale card (`GS`).
#derive(Debug, Eq, ToJson)
pub(all) struct ScaleCard {
  factor : Double
}

///|
/// Ordered NEC-2 geometry section cards (before `GE`).
#derive(Debug, Eq, ToJson)
pub(all) enum GeometryCard {
  Gw(WireCard)
  Ga(ArcCard)
  Gh(HelixCard)
  Gm(TransformCard)
  Gr(CylindricalSymmetryCard)
  Gx(ReflectionCard)
  Gs(ScaleCard)
}

///|
/// Ground-plane indicator on the `GE` geometry-end card.
#derive(Debug, Eq, ToJson)
pub(all) enum GroundEndFlag {
  /// `GE 0`: free space (no ground plane image).
  FreeSpace
  /// `GE 1`: ground plane present; wires touching `z = 0` connect seamlessly to PEC images.
  PecGroundImage
  /// `GE -1`: ground plane present; wires touching `z = 0` are NOT connected to PEC images.
  PecGroundUnconnected
}

///|
/// Return the NEC-2 numeric code (`0`, `1`, or `-1`) for `GE`.
pub fn GroundEndFlag::code(self : GroundEndFlag) -> Int32 {
  match self {
    FreeSpace => 0
    PecGroundImage => 1
    PecGroundUnconnected => -1
  }
}

///|
/// Excitation card (`EX 0` applied E-field voltage source or `EX 1` linearly polarized incident plane wave).
#derive(Debug, Eq, ToJson)
pub(all) struct ExcitationCard {
  tag : Int32
  segment : Int32
  voltage_re : Double
  voltage_im : Double
}

///|
/// Linearly polarized incident plane-wave excitation (`EX 1`).
#derive(Debug, Eq, ToJson)
pub(all) struct PlaneWaveCard {
  theta_deg : Double
  phi_deg : Double
  eta_deg : Double
}

///|
/// Non-radiating two-port admittance network card (`NT`).
#derive(Debug, Eq, ToJson)
pub(all) struct NetworkCard {
  tag1 : Int32
  seg1 : Int32
  tag2 : Int32
  seg2 : Int32
  y11_re : Double
  y11_im : Double
  y12_re : Double
  y12_im : Double
  y22_re : Double
  y22_im : Double
}

///|
/// Two-port lossless transmission-line card (`TL`).
/// Negative `z0_ohm` signals a 180-degree crossed/phase-reversed line per NEC-2 spec.
/// Non-positive `length_m` uses the straight-line Euclidean distance between connected ports.
#derive(Debug, Eq, ToJson)
pub(all) struct TransmissionLineCard {
  tag1 : Int32
  seg1 : Int32
  tag2 : Int32
  seg2 : Int32
  z0_ohm : Double
  length_m : Double
  y1_re : Double
  y1_im : Double
  y2_re : Double
  y2_im : Double
}

///|
/// Near-field grid request card (`NE` electric or `NH` magnetic, rectangular `coord_type = 0` or spherical `1`).
#derive(Debug, Eq, ToJson)
pub(all) struct NearFieldCard {
  is_magnetic : Bool
  coord_type : Int32
  nx : Int32
  ny : Int32
  nz : Int32
  x0 : Double
  y0 : Double
  z0 : Double
  dx : Double
  dy : Double
  dz : Double
}

///|
/// NEC-2 lumped or distributed impedance loading kind (`LD`).
#derive(Debug, Eq, ToJson)
pub(all) enum LoadKind {
  /// `LD -1`: Clear/nullify all previously entered loads.
  ClearLoads
  /// `LD 0`: Series RLC lumped load (`r_ohm`, `l_henry`, `c_farad`).
  SeriesRlc(Double, Double, Double)
  /// `LD 1`: Parallel RLC lumped load (`r_ohm`, `l_henry`, `c_farad`).
  ParallelRlc(Double, Double, Double)
  /// `LD 2`: Distributed series RLC per unit length (`r_ohm_per_m`, `l_h_per_m`, `c_f_m`).
  SeriesRlcPerMeter(Double, Double, Double)
  /// `LD 3`: Distributed parallel RLC per unit length (`r_ohm_per_m`, `l_h_per_m`, `c_f_m`).
  ParallelRlcPerMeter(Double, Double, Double)
  /// `LD 4`: Fixed complex impedance (`r_ohm`, `x_ohm`).
  ComplexImpedance(Double, Double)
  /// `LD 5`: Finite wire conductivity (`sigma_s_per_m` in S/m) with skin-effect surface impedance.
  WireConductivity(Double)
}

///|
/// Impedance loading card (`LD`).
#derive(Debug, Eq, ToJson)
pub(all) struct LoadCard {
  kind : LoadKind
  tag : Int32
  seg_start : Int32
  seg_end : Int32
}

///|
/// Ground specification (`GN`).
#derive(Debug, Eq, ToJson)
pub(all) enum GroundKind {
  /// `GN -1` (or omitted with `GE 0`): free space.
  FreeSpace
  /// `GN 1`: infinite perfectly conducting (PEC) ground plane at `z = 0` via exact image theory.
  PerfectGround
}

///|
/// Frequency stepping mode (`FR`).
#derive(Debug, Eq, ToJson)
pub(all) enum FrequencySweepMode {
  /// `FR 0`: linear additive step (`f_k = start + k * step`).
  Linear
  /// `FR 1`: multiplicative geometric step (`f_k = start * step^k`).
  Multiplicative
}

///|
/// Frequency specification card (`FR`).
#derive(Debug, Eq, ToJson)
pub(all) struct FrequencyCard {
  mode : FrequencySweepMode
  count : Int32
  start_mhz : Double
  step : Double
}

///|
/// Expand a `FrequencyCard` into its list of frequencies in MHz.
pub fn FrequencyCard::frequencies_mhz(self : FrequencyCard) -> Array[Double] {
  let out : Array[Double] = []
  let mut f = self.start_mhz
  let mut i = 0
  while i < self.count {
    out.push(f)
    match self.mode {
      Linear => f = self.start_mhz + (i + 1).to_double() * self.step
      Multiplicative => f = f * self.step
    }
    i = i + 1
  }
  out
}

///|
/// Far-field radiation pattern request card (`RP 0`).
#derive(Debug, Eq, ToJson)
pub(all) struct PatternCard {
  n_theta : Int32
  n_phi : Int32
  xnda : Int32
  theta_start_deg : Double
  phi_start_deg : Double
  theta_step_deg : Double
  phi_step_deg : Double
}

///|
/// Complete parsed NEC-2 input card deck.
#derive(Debug, Eq, ToJson)
pub(all) struct NecDeck {
  comments : Array[String]
  geometry_cards : Array[GeometryCard]
  ge_flag : GroundEndFlag
  excitations : Array[ExcitationCard]
  plane_wave : PlaneWaveCard?
  loads : Array[LoadCard]
  networks : Array[NetworkCard]
  transmission_lines : Array[TransmissionLineCard]
  ground : GroundKind
  frequency : FrequencyCard
  pattern : PatternCard?
  near_fields : Array[NearFieldCard]
}

///|
/// Return a display title derived from the first non-empty `CM` comment line.
pub fn NecDeck::title(self : NecDeck) -> String {
  for c in self.comments {
    let trimmed = c.trim().to_owned()
    if trimmed.length() > 0 {
      return trimmed
    }
  }
  "Untitled NEC-2 Antenna"
}

///|
/// Return whether PEC ground plane image theory is active (`GE 1`, `GE -1`, or `GN 1`).
pub fn NecDeck::has_pec_ground(self : NecDeck) -> Bool {
  match self.ground {
    PerfectGround => true
    FreeSpace =>
      match self.ge_flag {
        PecGroundImage | PecGroundUnconnected => true
        FreeSpace => false
      }
  }
}

///|
/// Return whether wire endpoints touching `z = 0` connect seamlessly into PEC ground images (`GE 1`).
pub fn NecDeck::connects_ground_images(self : NecDeck) -> Bool {
  if !self.has_pec_ground() {
    false
  } else {
    match self.ge_flag {
      PecGroundUnconnected => false
      PecGroundImage | FreeSpace => true
    }
  }
}

///|
/// Expanded thin-wire segment in SI meters.
#derive(Debug, Eq, ToJson)
pub(all) struct WireSegment {
  index : Int32
  tag : Int32
  seg_in_tag : Int32
  p1 : Vec3
  p2 : Vec3
  midpoint : Vec3
  tangent : Vec3
  length_m : Double
  radius_m : Double
}

///|
/// Expanded 3D wire mesh ready for Method-of-Moments assembly.
#derive(Debug, Eq, ToJson)
pub(all) struct WireMesh {
  segments : Array[WireSegment]
  pec_ground : Bool
  connect_ground_images : Bool
  bbox_min : Vec3
  bbox_max : Vec3
  total_wire_length_m : Double
}

///|
/// Solved complex current and ohmic loss on a single wire segment.
#derive(Debug, Eq, ToJson)
pub(all) struct SegmentCurrent {
  segment_index : Int32
  tag : Int32
  seg_in_tag : Int32
  current : Complex
  magnitude_a : Double
  phase_deg : Double
  load_impedance : Complex
  ohmic_loss_w : Double
}

///|
/// Solved feedpoint port metrics at one excitation segment.
#derive(Debug, Eq, ToJson)
pub(all) struct FeedpointMetrics {
  tag : Int32
  segment_in_tag : Int32
  global_segment : Int32
  voltage : Complex
  current : Complex
  z_in : Complex
  r_in_ohm : Double
  x_in_ohm : Double
  gamma : Complex
  gamma_mag : Double
  return_loss_db : Double
  vswr : Double
  p_in_w : Double
}

///|
/// Far-field electric field and gain/directivity at one `(theta, phi)` grid sample.
#derive(Debug, Eq, ToJson)
pub(all) struct PatternPoint {
  theta_deg : Double
  phi_deg : Double
  e_theta : Complex
  e_phi : Complex
  intensity_w_sr : Double
  directivity_dbi : Double
  gain_dbi : Double
}

///|
/// 3D far-field radiation pattern solution and beamwidth / front-to-back metrics.
#derive(Debug, Eq, ToJson)
pub(all) struct RadiationPattern {
  pec_ground : Bool
  theta_angles_deg : Array[Double]
  phi_angles_deg : Array[Double]
  points : Array[PatternPoint]
  e_plane_cut : Array[(Double, Double)]
  h_plane_cut : Array[(Double, Double)]
  p_rad_w : Double
  u_max_w_sr : Double
  max_directivity_dbi : Double
  max_gain_dbi : Double
  peak_theta_deg : Double
  peak_phi_deg : Double
  front_to_back_db : Double
  hpbw_e_deg : Double
  hpbw_h_deg : Double
}

///|
/// Full electromagnetic solution at a single frequency.
#derive(Debug, Eq, ToJson)
pub(all) struct FrequencySolution {
  freq_mhz : Double
  wavelength_m : Double
  z0_ohm : Double
  currents : Array[SegmentCurrent]
  feedpoints : Array[FeedpointMetrics]
  primary_feed : FeedpointMetrics
  p_in_w : Double
  p_rad_w : Double
  p_loss_w : Double
  network_loss_w : Double
  radiation_efficiency : Double
  poynting_rel_error : Double
  linear_residual_rel : Double
  matrix_symmetry_err : Double
  pattern : RadiationPattern
}

///|
/// Complete multi-frequency NEC-2 simulation result.
#derive(Debug, Eq, ToJson)
pub(all) struct NecSimulationResult {
  deck_title : String
  canonical_sha256_hex : String
  mesh : WireMesh
  solutions : Array[FrequencySolution]
  resonant_freq_mhz : Double
  min_vswr : Double
  min_vswr_freq_mhz : Double
  max_gain_dbi : Double
}

///|
/// Single pass/fail engineering check in `NecAuditCertificate`.
#derive(Debug, Eq, ToJson)
pub(all) struct AuditCheckItem {
  name : String
  passed : Bool
  measured : Double
  threshold : Double
  detail : String
}

///|
/// Independent Poynting power conservation & numerical integrity audit certificate.
#derive(Debug, Eq, ToJson)
pub(all) struct NecAuditCertificate {
  certified : Bool
  deck_title : String
  canonical_sha256_hex : String
  freq_mhz : Double
  p_in_w : Double
  p_rad_w : Double
  p_loss_w : Double
  radiation_efficiency : Double
  poynting_rel_error : Double
  linear_residual_rel : Double
  matrix_symmetry_err : Double
  max_seg_over_lambda : Double
  max_radius_over_seg : Double
  checks : Array[AuditCheckItem]
  failed_checks : Array[String]
}

///|
/// Snapshot regression diff comparing two NEC-2 antenna designs.
#derive(Debug, Eq, ToJson)
pub(all) struct NecDiffReport {
  freq_count_a : Int32
  freq_count_b : Int32
  z_in_max_abs_diff_ohm : Double
  z_in_max_rel_diff : Double
  vswr_max_abs_diff : Double
  gain_max_abs_diff_db : Double
  fb_delta_db : Double
  resonant_freq_shift_mhz : Double
  within_tolerance : Bool
}

///|
/// Full 2-port mutual admittance `[Y]`, mutual impedance `[Z]`, and scattering `[S]`
/// network parameters at one frequency for a coupled two-port wire antenna array.
#derive(Debug, Eq, ToJson)
pub(all) struct TwoPortPoint {
  freq_mhz : Double
  z0_ohm : Double
  y11 : Complex
  y12 : Complex
  y21 : Complex
  y22 : Complex
  z11 : Complex
  z12 : Complex
  z21 : Complex
  z22 : Complex
  s11 : Complex
  s12 : Complex
  s21 : Complex
  s22 : Complex
  s11_db : Double
  s21_db : Double
  s12_db : Double
  s22_db : Double
  z_reciprocity_err : Double
  s_reciprocity_err : Double
  passivity_col1 : Double
  passivity_col2 : Double
  linear_residual_rel : Double
}

///|
/// Multi-frequency 2-port coupled antenna network solution (ready for `.s2p` Touchstone export).
#derive(Debug, Eq, ToJson)
pub(all) struct TwoPortNetworkResult {
  deck_title : String
  canonical_sha256_hex : String
  z0_ohm : Double
  port1_tag : Int32
  port1_segment : Int32
  port1_global : Int32
  port2_tag : Int32
  port2_segment : Int32
  port2_global : Int32
  points : Array[TwoPortPoint]
  max_z_reciprocity_err : Double
  max_s_reciprocity_err : Double
  is_passive : Bool
}

///|
/// Port descriptor `(tag, segment_in_tag, global_segment)` in an N-port antenna array network.
#derive(Debug, Eq, ToJson)
pub(all) struct NetworkPort {
  tag : Int32
  segment_in_tag : Int32
  global_segment : Int32
}

///|
/// General N-port mutual admittance `[Y]`, open-circuit mutual impedance `[Z]`,
/// and Kurokawa scattering `[S]` parameter matrices (row-major `N x N`) at one frequency.
#derive(Debug, Eq, ToJson)
pub(all) struct MultiPortPoint {
  freq_mhz : Double
  z0_ohm : Double
  num_ports : Int32
  y_matrix : Array[Complex]
  z_matrix : Array[Complex]
  s_matrix : Array[Complex]
  z_reciprocity_err : Double
  s_reciprocity_err : Double
  max_passivity_col : Double
  linear_residual_rel : Double
}

///|
/// General multi-frequency N-port coupled antenna network solution (ready for `.s1p`/`.s2p`/`.sNp` export
/// and mutual-coupling-compensated phased-array voltage synthesis).
#derive(Debug, Eq, ToJson)
pub(all) struct MultiPortNetworkResult {
  deck_title : String
  canonical_sha256_hex : String
  z0_ohm : Double
  ports : Array[NetworkPort]
  points : Array[MultiPortPoint]
  max_z_reciprocity_err : Double
  max_s_reciprocity_err : Double
  is_passive : Bool
}

///|
/// 3D complex electric and magnetic near-field sample `(E, H)` at one Cartesian observation point.
#derive(Debug, Eq, ToJson)
pub(all) struct NearFieldSample {
  position : Vec3
  ex : Complex
  ey : Complex
  ez : Complex
  hx : Complex
  hy : Complex
  hz : Complex
  e_mag_v_per_m : Double
  h_mag_a_per_m : Double
  poynting_vec : Vec3
  poynting_mag_w_per_m2 : Double
}

///|
/// Complete 3D near-field evaluation result for a `NecDeck` at one frequency.
#derive(Debug, Eq, ToJson)
pub(all) struct NearFieldResult {
  deck_title : String
  freq_mhz : Double
  wavelength_m : Double
  pec_ground : Bool
  samples : Array[NearFieldSample]
  max_e_v_per_m : Double
  max_h_a_per_m : Double
  max_power_density_w_per_m2 : Double
}

///|
/// Plane-wave electromagnetic scattering and Radar Cross Section (RCS) result (`EX 1`).
#derive(Debug, Eq, ToJson)
pub(all) struct PlaneWaveRcsResult {
  deck_title : String
  canonical_sha256_hex : String
  freq_mhz : Double
  wavelength_m : Double
  theta_inc_deg : Double
  phi_inc_deg : Double
  eta_deg : Double
  monostatic_rcs_m2 : Double
  monostatic_rcs_dbsm : Double
  monostatic_rcs_over_lambda2 : Double
  forward_rcs_m2 : Double
  total_scattering_cross_section_m2 : Double
  extinction_cross_section_m2 : Double
  optical_theorem_rel_err : Double
  linear_residual_rel : Double
  max_induced_current_a : Double
}
