///|
/// Construct a complex number `re + j * im`.
pub fn c_new(re : Double, im : Double) -> Complex {
  { re, im, }
}

///|
/// Complex zero `0 + 0j`.
pub fn c_zero() -> Complex {
  { re: 0.0, im: 0.0, }
}

///|
/// Complex unity `1 + 0j`.
pub fn c_one() -> Complex {
  { re: 1.0, im: 0.0, }
}

///|
/// Imaginary unit `0 + 1j`.
pub fn c_j() -> Complex {
  { re: 0.0, im: 1.0, }
}

///|
/// Complex addition `a + b`.
pub fn c_add(a : Complex, b : Complex) -> Complex {
  { re: a.re + b.re, im: a.im + b.im, }
}

///|
/// Complex subtraction `a - b`.
pub fn c_sub(a : Complex, b : Complex) -> Complex {
  { re: a.re - b.re, im: a.im - b.im, }
}

///|
/// Complex negation `-a`.
pub fn c_neg(a : Complex) -> Complex {
  { re: -a.re, im: -a.im, }
}

///|
/// Complex conjugate `a*`.
pub fn c_conj(a : Complex) -> Complex {
  { re: a.re, im: -a.im, }
}

///|
/// Real scalar multiplication `s * a`.
pub fn c_scale(s : Double, a : Complex) -> Complex {
  { re: s * a.re, im: s * a.im, }
}

///|
/// Complex multiplication `a * b`.
pub fn c_mul(a : Complex, b : Complex) -> Complex {
  { re: a.re * b.re - a.im * b.im, im: a.re * b.im + a.im * b.re, }
}

///|
/// Complex division `a / b` using Smith's overflow-safe scaling algorithm.
pub fn c_div(a : Complex, b : Complex) -> Complex {
  if b.re.abs() >= b.im.abs() {
    if b.re == 0.0 {
      return { re: 0.0, im: 0.0, }
    }
    let r = b.im / b.re
    let denom = b.re + b.im * r
    { re: (a.re + a.im * r) / denom, im: (a.im - a.re * r) / denom, }
  } else {
    let r = b.re / b.im
    let denom = b.im + b.re * r
    { re: (a.re * r + a.im) / denom, im: (a.im * r - a.re) / denom, }
  }
}

///|
/// Squared modulus `|a|^2 = re^2 + im^2`.
pub fn c_abs2(a : Complex) -> Double {
  a.re * a.re + a.im * a.im
}

///|
/// Overflow-safe Euclidean modulus `|a|`.
pub fn c_abs(a : Complex) -> Double {
  let ar = a.re.abs()
  let ai = a.im.abs()
  if ar == 0.0 && ai == 0.0 {
    0.0
  } else if ar >= ai {
    let r = ai / ar
    ar * (1.0 + r * r).sqrt()
  } else {
    let r = ar / ai
    ai * (1.0 + r * r).sqrt()
  }
}

///|
/// Complex phase angle in radians (`atan2(im, re)`).
pub fn c_arg_rad(a : Complex) -> Double {
  @math.atan2(a.im, a.re)
}

///|
/// Complex phase angle in degrees.
pub fn c_arg_deg(a : Complex) -> Double {
  c_arg_rad(a) * RAD_TO_DEG
}

///|
/// Complex unit phasor `exp(j * phase_rad)`.
pub fn c_exp_j(phase_rad : Double) -> Complex {
  { re: @math.cos(phase_rad), im: @math.sin(phase_rad), }
}

///|
/// Numerically stable inverse hyperbolic sine `asinh(x)` avoiding negative cancellation.
pub fn asinh_d(x : Double) -> Double {
  let ax = x.abs()
  let res = if ax > 1.0e8 {
    @math.ln(2.0 * ax)
  } else {
    @math.ln(ax + (ax * ax + 1.0).sqrt())
  }
  if x < 0.0 {
    -res
  } else {
    res
  }
}

///|
/// Compute the exact internal skin-effect impedance per unit length (ohm/m)
/// of a solid cylindrical wire of radius `radius_m` and conductivity `sigma_s_per_m`
/// at frequency `freq_hz` using the modified Bessel ratio:
/// `Z'_w = (1 / (pi * a^2 * sigma)) * (z / 2) * I_0(z) / I_1(z)`, where `z = (1 + j) * a / delta`.
pub fn wire_surface_impedance_per_m(
  radius_m : Double,
  sigma_s_per_m : Double,
  freq_hz : Double,
) -> Complex {
  let omega = 2.0 * PI * freq_hz
  let r_dc = 1.0 / (PI * radius_m * radius_m * sigma_s_per_m)
  let q = radius_m * (0.5 * omega * MU0_H_PER_M * sigma_s_per_m).sqrt()
  if q < 1.0e-7 {
    return c_new(r_dc, omega * MU0_H_PER_M / (8.0 * PI))
  }
  let z = c_new(q, q)
  let ratio = if q <= 12.0 {
    // Convergent power series: I_0(z) = sum_{k>=0} (z^2/4)^k / (k!)^2
    // I_1(z) = (z/2) * sum_{k>=0} (z^2/4)^k / (k! * (k+1)!)
    // So (z/2) * I_0(z) / I_1(z) = sum_0 / sum_1!
    let w = c_scale(0.25, c_mul(z, z))
    let mut term0 = c_one()
    let mut sum0 = c_one()
    let mut sum1 = c_one()
    let mut k = 1
    while k <= 80 {
      let kf = k.to_double()
      term0 = c_scale(1.0 / (kf * kf), c_mul(term0, w))
      sum0 = c_add(sum0, term0)
      sum1 = c_add(sum1, c_scale(1.0 / (kf + 1.0), term0))
      if c_abs(term0) <= 1.0e-16 * c_abs(sum0) {
        break
      }
      k = k + 1
    }
    c_div(sum0, sum1)
  } else {
    // High-frequency asymptotic expansion for I_0(z) / I_1(z) (Re(z) = q > 12):
    // I_0(z) / I_1(z) ~ 1 + 1/(2z) + 3/(8z^2) + 3/(8z^3) + 63/(128z^4) + 27/(32z^5)
    let inv_z = c_div(c_one(), z)
    let inv_z2 = c_mul(inv_z, inv_z)
    let inv_z3 = c_mul(inv_z2, inv_z)
    let inv_z4 = c_mul(inv_z3, inv_z)
    let inv_z5 = c_mul(inv_z4, inv_z)
    let bessel_ratio = c_add(
      c_one(),
      c_add(
        c_scale(0.5, inv_z),
        c_add(
          c_scale(0.375, inv_z2),
          c_add(
            c_scale(0.375, inv_z3),
            c_add(c_scale(0.4921875, inv_z4), c_scale(0.84375, inv_z5)),
          ),
        ),
      ),
    )
    c_mul(c_scale(0.5, z), bessel_ratio)
  }
  c_scale(r_dc, ratio)
}

///|
/// Solve the dense `n x n` complex linear system `A * x = b` via Gaussian elimination
/// with partial pivoting. `matrix_flat` is row-major of length `n * n`.
pub fn solve_complex_linear(
  n : Int32,
  matrix_flat : Array[Complex],
  rhs : Array[Complex],
) -> Result[Array[Complex], NecError] {
  if n <= 0 || matrix_flat.length() != n * n || rhs.length() != n {
    return Err(
      InvalidParameter(
        "Complex linear system dimensions mismatch (n=" + n.to_string() + ")",
      ),
    )
  }
  // Copy matrix and RHS so callers retain unmodified originals for residual checks
  let a : FixedArray[Complex] = FixedArray::make(n * n, c_zero())
  let b : FixedArray[Complex] = FixedArray::make(n, c_zero())
  let mut idx = 0
  while idx < n * n {
    a[idx] = matrix_flat[idx]
    idx = idx + 1
  }
  let mut ri = 0
  while ri < n {
    b[ri] = rhs[ri]
    ri = ri + 1
  }

  // Forward elimination with partial pivoting
  let mut col = 0
  while col < n {
    let mut pivot_row = col
    let mut pivot_abs = c_abs(a[col * n + col])
    let mut row = col + 1
    while row < n {
      let cur = c_abs(a[row * n + col])
      if cur > pivot_abs {
        pivot_abs = cur
        pivot_row = row
      }
      row = row + 1
    }
    if pivot_abs <= 1.0e-30 || pivot_abs.is_nan() || pivot_abs.is_inf() {
      return Err(SingularMatrix(col))
    }
    if pivot_row != col {
      let mut j = col
      while j < n {
        let tmp = a[col * n + j]
        a[col * n + j] = a[pivot_row * n + j]
        a[pivot_row * n + j] = tmp
        j = j + 1
      }
      let tmp_b = b[col]
      b[col] = b[pivot_row]
      b[pivot_row] = tmp_b
    }

    let pivot = a[col * n + col]
    let mut r = col + 1
    while r < n {
      let factor = c_div(a[r * n + col], pivot)
      a[r * n + col] = c_zero()
      if factor.re != 0.0 || factor.im != 0.0 {
        let mut c = col + 1
        while c < n {
          a[r * n + c] = c_sub(a[r * n + c], c_mul(factor, a[col * n + c]))
          c = c + 1
        }
        b[r] = c_sub(b[r], c_mul(factor, b[col]))
      }
      r = r + 1
    }
    col = col + 1
  }

  // Back substitution
  let x : FixedArray[Complex] = FixedArray::make(n, c_zero())
  let mut r = n - 1
  while r >= 0 {
    let mut sum = b[r]
    let mut c = r + 1
    while c < n {
      sum = c_sub(sum, c_mul(a[r * n + c], x[c]))
      c = c + 1
    }
    let diag = a[r * n + r]
    if c_abs(diag) <= 1.0e-30 {
      return Err(SingularMatrix(r))
    }
    x[r] = c_div(sum, diag)
    r = r - 1
  }

  let out : Array[Complex] = []
  let mut k = 0
  while k < n {
    out.push(x[k])
    k = k + 1
  }
  Ok(out)
}

///|
/// Compute the relative L2 linear system residual `||A * x - b||_2 / ||b||_2`.
pub fn complex_residual_rel(
  n : Int32,
  matrix_flat : Array[Complex],
  x : Array[Complex],
  rhs : Array[Complex],
) -> Double {
  let mut num2 = 0.0
  let mut den2 = 0.0
  let mut r = 0
  while r < n {
    let mut acc = c_zero()
    let mut c = 0
    while c < n {
      acc = c_add(acc, c_mul(matrix_flat[r * n + c], x[c]))
      c = c + 1
    }
    let diff = c_sub(acc, rhs[r])
    num2 = num2 + c_abs2(diff)
    den2 = den2 + c_abs2(rhs[r])
    r = r + 1
  }
  if den2 <= 0.0 {
    num2.sqrt()
  } else {
    (num2 / den2).sqrt()
  }
}
