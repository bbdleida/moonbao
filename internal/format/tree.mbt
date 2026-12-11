///|
pub const CHUNK_SIZE : UInt64 = 1024UL

///|
/// The empty file consists of one empty chunk.
pub fn chunk_count(length : UInt64) -> UInt64 {
  if length == 0UL {
    1UL
  } else {
    (length - 1UL) / CHUNK_SIZE + 1UL
  }
}

///|
/// The left subtree contains the largest power of two below the parent count.
pub fn left_count(chunks : UInt64) -> UInt64 {
  let mut left = 1UL
  while left <= (chunks - 1UL) / 2UL {
    left = left << 1
  }
  left
}
