///|
/// FIPS 180-4 SHA-256 round constants `K[0..64]`.
let sha256_k : FixedArray[UInt32] = [
  0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U, 0x3956c25bU, 0x59f111f1U, 0x923f82a4U,
  0xab1c5ed5U, 0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U, 0x72be5d74U, 0x80deb1feU,
  0x9bdc06a7U, 0xc19bf174U, 0xe49b69c1U, 0xefbe4786U, 0x0fc19dc6U, 0x240ca1ccU, 0x2de92c6fU,
  0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU, 0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U,
  0xc6e00bf3U, 0xd5a79147U, 0x06ca6351U, 0x14292967U, 0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU,
  0x53380d13U, 0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U, 0xa2bfe8a1U, 0xa81a664bU,
  0xc24b8b70U, 0xc76c51a3U, 0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U, 0x19a4c116U,
  0x1e376c08U, 0x2748774cU, 0x34b0bcb5U, 0x391c0cb3U, 0x4ed8aa4aU, 0x5b9cca4fU, 0x682e6ff3U,
  0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U, 0x90befffaU, 0xa4506cebU, 0xbef9a3f7U,
  0xc67178f2U,
]

///|
fn rotr32(x : UInt32, n : Int32) -> UInt32 {
  (x >> n) | (x << (32 - n))
}

///|
fn write_u64_be(buf : FixedArray[Byte], offset : Int32, val : UInt64) -> Unit {
  buf[offset] = ((val >> 56) & 0xFFUL).to_byte()
  buf[offset + 1] = ((val >> 48) & 0xFFUL).to_byte()
  buf[offset + 2] = ((val >> 40) & 0xFFUL).to_byte()
  buf[offset + 3] = ((val >> 32) & 0xFFUL).to_byte()
  buf[offset + 4] = ((val >> 24) & 0xFFUL).to_byte()
  buf[offset + 5] = ((val >> 16) & 0xFFUL).to_byte()
  buf[offset + 6] = ((val >> 8) & 0xFFUL).to_byte()
  buf[offset + 7] = (val & 0xFFUL).to_byte()
}

///|
fn string_to_utf8_bytes(s : String) -> Bytes {
  let out : Array[Byte] = []
  let len = s.length()
  let mut i = 0
  while i < len {
    let cu = s[i].to_int()
    if cu < 0x80 {
      out.push(cu.to_byte())
      i = i + 1
    } else if cu < 0x800 {
      out.push((0xC0 | (cu >> 6)).to_byte())
      out.push((0x80 | (cu & 0x3F)).to_byte())
      i = i + 1
    } else if cu >= 0xD800 && cu <= 0xDBFF && i + 1 < len {
      let lo = s[i + 1].to_int()
      if lo >= 0xDC00 && lo <= 0xDFFF {
        let cp = 0x10000 + (((cu - 0xD800) << 10) | (lo - 0xDC00))
        out.push((0xF0 | (cp >> 18)).to_byte())
        out.push((0x80 | ((cp >> 12) & 0x3F)).to_byte())
        out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
        out.push((0x80 | (cp & 0x3F)).to_byte())
        i = i + 2
      } else {
        out.push((0xE0 | (cu >> 12)).to_byte())
        out.push((0x80 | ((cu >> 6) & 0x3F)).to_byte())
        out.push((0x80 | (cu & 0x3F)).to_byte())
        i = i + 1
      }
    } else {
      out.push((0xE0 | (cu >> 12)).to_byte())
      out.push((0x80 | ((cu >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cu & 0x3F)).to_byte())
      i = i + 1
    }
  }
  Bytes::from_array(out)
}

///|
fn hex_nibble(v : UInt32) -> Char {
  let d = (v & 0xFU).reinterpret_as_int()
  if d < 10 {
    (48 + d).unsafe_to_char()
  } else {
    (87 + d).unsafe_to_char()
  }
}

///|
/// Compute the lowercase hexadecimal FIPS 180-4 SHA-256 digest of raw bytes.
pub fn sha256_bytes_hex(data : Bytes) -> String {
  let msg_len = data.length()
  let bit_len = msg_len.to_uint64() * 8UL
  let rem = (msg_len + 9) % 64
  let pad_zeros = if rem == 0 { 0 } else { 64 - rem }
  let total_len = msg_len + 1 + pad_zeros + 8
  let buf : FixedArray[Byte] = FixedArray::make(total_len, b'\x00')
  let mut i = 0
  while i < msg_len {
    buf[i] = data[i]
    i = i + 1
  }
  buf[msg_len] = b'\x80'
  write_u64_be(buf, total_len - 8, bit_len)

  let mut h0 : UInt32 = 0x6a09e667U
  let mut h1 : UInt32 = 0xbb67ae85U
  let mut h2 : UInt32 = 0x3c6ef372U
  let mut h3 : UInt32 = 0xa54ff53aU
  let mut h4 : UInt32 = 0x510e527fU
  let mut h5 : UInt32 = 0x9b05688cU
  let mut h6 : UInt32 = 0x1f83d9abU
  let mut h7 : UInt32 = 0x5be0cd19U

  let w : FixedArray[UInt32] = FixedArray::make(64, 0U)
  let mut offset = 0
  while offset < total_len {
    let mut t = 0
    while t < 16 {
      let idx = offset + t * 4
      let b0 = buf[idx].to_int().reinterpret_as_uint()
      let b1 = buf[idx + 1].to_int().reinterpret_as_uint()
      let b2 = buf[idx + 2].to_int().reinterpret_as_uint()
      let b3 = buf[idx + 3].to_int().reinterpret_as_uint()
      w[t] = (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
      t = t + 1
    }
    while t < 64 {
      let s0 = rotr32(w[t - 15], 7) ^ rotr32(w[t - 15], 18) ^ (w[t - 15] >> 3)
      let s1 = rotr32(w[t - 2], 17) ^ rotr32(w[t - 2], 19) ^ (w[t - 2] >> 10)
      w[t] = w[t - 16] + s0 + w[t - 7] + s1
      t = t + 1
    }
    let mut a = h0
    let mut b = h1
    let mut c = h2
    let mut d = h3
    let mut e = h4
    let mut f = h5
    let mut g = h6
    let mut h = h7
    let mut j = 0
    while j < 64 {
      let s1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25)
      let ch = (e & f) ^ (e.lnot() & g)
      let temp1 = h + s1 + ch + sha256_k[j] + w[j]
      let s0 = rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22)
      let maj = (a & b) ^ (a & c) ^ (b & c)
      let temp2 = s0 + maj
      h = g
      g = f
      f = e
      e = d + temp1
      d = c
      c = b
      b = a
      a = temp1 + temp2
      j = j + 1
    }
    h0 = h0 + a
    h1 = h1 + b
    h2 = h2 + c
    h3 = h3 + d
    h4 = h4 + e
    h5 = h5 + f
    h6 = h6 + g
    h7 = h7 + h
    offset = offset + 64
  }

  let words : FixedArray[UInt32] = [h0, h1, h2, h3, h4, h5, h6, h7]
  let sb = StringBuilder(capacity=64)
  let mut k = 0
  while k < 8 {
    let word = words[k]
    sb.write_char(hex_nibble(word >> 28))
    sb.write_char(hex_nibble(word >> 24))
    sb.write_char(hex_nibble(word >> 20))
    sb.write_char(hex_nibble(word >> 16))
    sb.write_char(hex_nibble(word >> 12))
    sb.write_char(hex_nibble(word >> 8))
    sb.write_char(hex_nibble(word >> 4))
    sb.write_char(hex_nibble(word))
    k = k + 1
  }
  sb.to_string()
}

///|
/// Compute the lowercase hexadecimal FIPS 180-4 SHA-256 digest of a UTF-8 encoded string.
pub fn sha256_string_hex(text : String) -> String {
  sha256_bytes_hex(string_to_utf8_bytes(text))
}
