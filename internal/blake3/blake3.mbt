///|
// Scalar BLAKE3 compression as specified by BLAKE3. This package only
// implements the unkeyed 32-byte node outputs needed by Bao.
let iv : FixedArray[UInt32] = [
  0x6a09e667U, 0xbb67ae85U, 0x3c6ef372U, 0xa54ff53aU, 0x510e527fU, 0x9b05688cU, 0x1f83d9abU,
  0x5be0cd19U,
]

///|
let schedules : FixedArray[FixedArray[Int32]] = [
  [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15],
  [2, 6, 3, 10, 7, 0, 4, 13, 1, 11, 12, 5, 9, 14, 15, 8],
  [3, 4, 10, 12, 13, 2, 7, 14, 6, 5, 9, 0, 11, 15, 8, 1],
  [10, 7, 12, 9, 14, 3, 13, 15, 4, 0, 11, 2, 5, 8, 1, 6],
  [12, 13, 9, 11, 15, 10, 14, 8, 7, 2, 5, 3, 0, 1, 6, 4],
  [9, 14, 11, 5, 8, 12, 15, 1, 13, 3, 0, 10, 2, 6, 4, 7],
  [11, 15, 5, 0, 1, 9, 8, 6, 14, 10, 2, 12, 3, 4, 7, 13],
]

///|
fn rotate_right(word : UInt32, bits : Int32) -> UInt32 {
  (word >> bits) | (word << (32 - bits))
}

///|
fn mix(
  state : FixedArray[UInt32],
  a : Int32,
  b : Int32,
  c : Int32,
  d : Int32,
  x : UInt32,
  y : UInt32,
) -> Unit {
  state[a] = state[a] + state[b] + x
  state[d] = rotate_right(state[d] ^ state[a], 16)
  state[c] = state[c] + state[d]
  state[b] = rotate_right(state[b] ^ state[c], 12)
  state[a] = state[a] + state[b] + y
  state[d] = rotate_right(state[d] ^ state[a], 8)
  state[c] = state[c] + state[d]
  state[b] = rotate_right(state[b] ^ state[c], 7)
}

///|
fn compress(
  chaining : FixedArray[UInt32],
  block : BytesView,
  counter : UInt64,
  flags : UInt32,
) -> FixedArray[UInt32] {
  let words = FixedArray::make(16, 0U)
  for i in 0..<block.length() {
    words[i / 4] = words[i / 4] | (block[i].to_uint() << (8 * (i % 4)))
  }
  let state = FixedArray::make(16, 0U)
  for i in 0..<8 {
    state[i] = chaining[i]
  }
  for i in 0..<4 {
    state[i + 8] = iv[i]
  }
  state[12] = counter.to_uint()
  state[13] = (counter >> 32).to_uint()
  state[14] = block.length().reinterpret_as_uint()
  state[15] = flags
  for schedule in schedules {
    mix(state, 0, 4, 8, 12, words[schedule[0]], words[schedule[1]])
    mix(state, 1, 5, 9, 13, words[schedule[2]], words[schedule[3]])
    mix(state, 2, 6, 10, 14, words[schedule[4]], words[schedule[5]])
    mix(state, 3, 7, 11, 15, words[schedule[6]], words[schedule[7]])
    mix(state, 0, 5, 10, 15, words[schedule[8]], words[schedule[9]])
    mix(state, 1, 6, 11, 12, words[schedule[10]], words[schedule[11]])
    mix(state, 2, 7, 8, 13, words[schedule[12]], words[schedule[13]])
    mix(state, 3, 4, 9, 14, words[schedule[14]], words[schedule[15]])
  }
  FixedArray::makei(8, i => state[i] ^ state[i + 8])
}

///|
fn digest(words : FixedArray[UInt32]) -> Bytes {
  Bytes::makei(32, i => (words[i / 4] >> (i % 4 * 8)).to_byte())
}

///|
/// Hashes a Bao chunk (at most 1024 bytes) at its original file chunk index.
pub fn chunk_hash(chunk : BytesView, index : UInt64, root~ : Bool) -> Bytes {
  let mut chaining = iv
  let mut offset = 0
  while true {
    let end = @cmp.minimum(offset + 64, chunk.length())
    let last = end == chunk.length()
    let mut flags = if offset == 0 { 1U } else { 0U } // CHUNK_START
    if last {
      flags = flags | 2U // CHUNK_END
      if root {
        flags = flags | 8U // ROOT
      }
    }
    chaining = compress(chaining, chunk[offset:end], index, flags)
    if last {
      break
    }
    offset = end
  }
  digest(chaining)
}

///|
/// Hashes the 64-byte concatenation of the left and right child chaining values.
pub fn parent_hash(children : BytesView, root~ : Bool) -> Bytes {
  let flags = if root { 12U } else { 4U } // PARENT, optionally ROOT
  digest(compress(iv, children, 0UL, flags))
}
