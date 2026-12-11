///|
// Official test-vector inputs repeat bytes 0 through 250.
fn vector_input(length : Int32) -> Bytes {
  Bytes::makei(length, i => (i % 251).to_byte())
}

///|
fn vector_hex(bytes : BytesView) -> String {
  let digits : FixedArray[Char] = [
    '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f',
  ]
  let output = StringBuilder()
  for byte in bytes {
    output.write_char(digits[byte.to_int() >> 4])
    output.write_char(digits[byte.to_int() & 15])
  }
  output.to_string()
}

///|
test "official BLAKE3 single-chunk vectors" {
  let cases = [
    (0, "af1349b9f5f9a1a6a0404dea36dcc9499bcb25c9adc112b7cc9a93cae41f3262"),
    (1, "2d3adedff11b61f14c886e35afa036736dcd87a74d27b5c1510225d0f592e213"),
    (63, "e9bc37a594daad83be9470df7f7b3798297c3d834ce80ba85d6e207627b7db7b"),
    (64, "4eed7141ea4a5cd4b788606bd23f46e212af9cacebacdc7d1f4c6dc7f2511b98"),
    (65, "de1e5fa0be70df6d2be8fffd0e99ceaa8eb6e8c93a63f2d8d1c30ecb6b263dee"),
    (1023, "10108970eeda3eb932baac1428c7a2163b0e924c9a9e25b35bba72b28f70bd11"),
    (1024, "42214739f095a406f3fc83deb889744ac00df831c10daa55189b5d121c855af7"),
  ]
  for (length, expected) in cases {
    let input = vector_input(length)
    let hash = @blake3.chunk_hash(input[:], 0UL, root=true)
    assert_eq(vector_hex(hash[:]), expected)
  }
}

///|
test "official BLAKE3 vectors across chunk and parent boundaries" {
  let cases = [
    (1025, "d00278ae47eb27b34faecf67b4fe263f82d5412916c1ffd97c8cb7fb814b8444"),
    (2048, "e776b6028c7cd22a4d0ba182a8bf62205d2ef576467e838ed6f2529b85fba24a"),
    (2049, "5f4d72f40d7a5f82b15ca2b2e44b1de3c2ef86c426c95c1af0b6879522563030"),
  ]
  for (length, expected) in cases {
    let input = vector_input(length)
    let left = @blake3.chunk_hash(input[:1024], 0UL, root=false)
    let right_end = @cmp.minimum(length, 2048)
    let right = @blake3.chunk_hash(input[1024:right_end], 1UL, root=false)
    let children = left + right
    let root = if length <= 2048 {
      @blake3.parent_hash(children[:], root=true)
    } else {
      let parent = @blake3.parent_hash(children[:], root=false)
      let last = @blake3.chunk_hash(input[2048:], 2UL, root=false)
      let root_children = parent + last
      @blake3.parent_hash(root_children[:], root=true)
    }
    assert_eq(vector_hex(root[:]), expected)
  }
}

///|
// Values extracted from the parent records of `bao encode` 0.13.1 for
// the 2049-byte BLAKE3 input pattern. The subtree at the right is chunk 2.
test "Bao encoder non-root chunk and parent chaining values" {
  let input = vector_input(2049)
  let first = @blake3.chunk_hash(input[:1024], 0UL, root=false)
  let second = @blake3.chunk_hash(input[1024:2048], 1UL, root=false)
  let children = first + second
  let parent = @blake3.parent_hash(children[:], root=false)
  let tail = @blake3.chunk_hash(input[2048:], 2UL, root=false)
  assert_eq(
    vector_hex(second[:]),
    "5b1f23b8390368a2c15095910389d1b716eb52a6dfd34d0aa66a22a21b761ca7",
  )
  assert_eq(
    vector_hex(parent[:]),
    "811f7d4f1735258e27c68b9214ff7c4aac866d47f73deef1fd8908b5e38f804f",
  )
  assert_eq(
    vector_hex(tail[:]),
    "1ad5f780a5e31e5ae4584c8ea23e6e256eda8d14d4aba69c5350c4ec54be7f0a",
  )
}
