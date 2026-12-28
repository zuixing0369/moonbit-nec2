///|
test "FIPS 180-4 SHA-256 standard NIST test vectors" {
  assert_eq(
    sha256_string_hex(""),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    sha256_string_hex("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_eq(
    sha256_string_hex(
      "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq",
    ),
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )
}

///|
test "complex arithmetic, Smith overflow-safe division, and asinh_d symmetry" {
  let a = c_new(3.0, 4.0)
  let b = c_new(1.0, -2.0)
  let q = c_div(a, b)
  let back = c_mul(q, b)
  assert_true(c_abs(c_sub(back, a)) < 1.0e-14)
  // Large-magnitude overflow-safe division
  let big_a = c_new(1.0e200, 2.0e200)
  let big_b = c_new(1.0e200, 0.0)
  let big_q = c_div(big_a, big_b)
  assert_true((big_q.re - 1.0).abs() < 1.0e-14)
  assert_true((big_q.im - 2.0).abs() < 1.0e-14)
  // asinh odd symmetry and extreme negative stability
  assert_true((asinh_d(-1000.0) + asinh_d(1000.0)).abs() < 1.0e-14)
  assert_true(asinh_d(0.0).abs() < 1.0e-15)
}

///|
test "solve_complex_linear exact 3x3 system and SingularMatrix detection" {
  let mat = [
    c_new(2.0, 1.0),
    c_new(1.0, -1.0),
    c_new(0.0, 2.0),
    c_new(1.0, 0.0),
    c_new(3.0, 2.0),
    c_new(-1.0, 1.0),
    c_new(0.0, -1.0),
    c_new(1.0, 1.0),
    c_new(4.0, -2.0),
  ]
  let x_true = [c_new(1.0, -1.0), c_new(0.5, 2.0), c_new(-1.5, 0.25)]
  let rhs : Array[Complex] = []
  let mut r = 0
  while r < 3 {
    let mut s = c_zero()
    let mut c = 0
    while c < 3 {
      s = c_add(s, c_mul(mat[r * 3 + c], x_true[c]))
      c = c + 1
    }
    rhs.push(s)
    r = r + 1
  }
  let x_sol = solve_complex_linear(3, mat, rhs).unwrap()
  let mut i = 0
  while i < 3 {
    assert_true(c_abs(c_sub(x_sol[i], x_true[i])) < 1.0e-14)
    i = i + 1
  }
  assert_true(complex_residual_rel(3, mat, x_sol, rhs) < 1.0e-15)

  let sing = [c_one(), c_one(), c_one(), c_one()]
  match solve_complex_linear(2, sing, [c_one(), c_one()]) {
    Err(SingularMatrix(_)) => ()
    _ => fail("Expected SingularMatrix")
  }
}

///|
test "wire_surface_impedance_per_m matches exact DC and high-frequency skin-effect limits" {
  let a = 0.001
  let sigma = 5.8e7
  // Low frequency (1 Hz): R_dc = 1 / (pi * a^2 * sigma), L_int = mu0 / (8 * pi)
  let z_dc = wire_surface_impedance_per_m(a, sigma, 1.0)
  let r_dc = 1.0 / (PI * a * a * sigma)
  assert_true((z_dc.re - r_dc).abs() / r_dc < 1.0e-5)

  // High frequency (300 MHz): skin depth delta = sqrt(2 / (w * mu0 * sigma))
  let f_rf = 3.0e8
  let z_rf = wire_surface_impedance_per_m(a, sigma, f_rf)
  let delta = (2.0 / (2.0 * PI * f_rf * MU0_H_PER_M * sigma)).sqrt()
  let r_skin = 1.0 / (2.0 * PI * a * sigma * delta)
  assert_true((z_rf.re - r_skin).abs() / r_skin < 0.005)
  assert_true((z_rf.im - r_skin).abs() / r_skin < 0.005)
}

///|
test "linear_piece_far_moment is continuous across small-alpha Taylor threshold" {
  let m_below = linear_piece_far_moment(0.05, 0.25, 0.75, 0.3, 0.9999e-4)
  let m_above = linear_piece_far_moment(0.05, 0.25, 0.75, 0.3, 1.0001e-4)
  assert_true(c_abs(c_sub(m_below, m_above)) < 1.0e-6)
}
