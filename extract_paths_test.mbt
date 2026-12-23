///|
// Independent map for a five-leaf tree, in wire order. The rightmost leaf
// contains 17 bytes. Negative offsets below identify the payload stream
// using -(offset + 1), so even the first byte has an unambiguous address.
let wire_offsets : ReadOnlyArray[Int32] = [
  0, 8, 72, 136, 200, 1224, 2248, 2312, 3336, 4360,
]

///|
let split_offsets : ReadOnlyArray[Int32] = [
  0, 8, 72, 136, -1, -1025, 200, -2049, -3073, -4097,
]

///|
let record_sizes : ReadOnlyArray[Int32] = [
  8, 64, 64, 64, 1024, 1024, 64, 1024, 1024, 17,
]

///|
priv enum ReadFault {
  NoFault
  Refused
  ShortRead
  OverRead
  Capped
}

///|
async fn check_reads(
  split : Bool,
  offset : Int32,
  count : Int32,
  path : Array[Int32],
  fault~ : ReadFault = NoFault,
  at~ : Int32 = 0,
) -> Unit {
  let data = input_bytes(0, 4113)
  let (root, wire) = if split {
    @moonbao.encode_outboard(data[:])
  } else {
    @moonbao.encode_combined(data[:])
  }
  let map = if split { split_offsets } else { wire_offsets }
  let expected : Array[(Int32, Int32)] = []
  let mut limit = 0
  let mut largest = 0
  for i, id in path {
    let size = record_sizes[id]
    limit += size
    if size > largest {
      largest = size
    }
    if i == at && fault is Capped {
      limit -= 1
      break
    }
    expected.push((map[id], size))
    if i == at && !(fault is NoFault) {
      break
    }
  }
  let calls : Array[(Int32, Int32)] = []
  fn read(
    content : Bool,
    pos : UInt64,
    size : Int32,
  ) -> Result[Bytes, @moonbao.BaoError] {
    let start = pos.to_int()
    calls.push((if content { -1 - start } else { start }, size))
    if calls.length() == at + 1 {
      match fault {
        Refused => return Err(InvalidRootHash)
        ShortRead => return Ok(Bytes::make(size - 1, b'X'))
        OverRead => return Ok(Bytes::make(size + 1, b'X'))
        _ => ()
      }
    }
    let src = if content { data } else { wire }
    Ok(src[start:start + size].to_owned())
  }
  let range = range_of(offset.to_uint64(), count.to_uint64())
  let result = if split {
    @moonbao.extract_slice(
      range,
      (p, s) => read(false, p, s),
      content_at=(p, s) => read(true, p, s),
      max_slice_bytes=limit.to_uint64(),
    )
  } else {
    @moonbao.extract_slice(
      range,
      (p, s) => read(false, p, s),
      max_slice_bytes=limit.to_uint64(),
    )
  }
  assert_eq(calls, expected)
  match fault {
    Refused => assert_true(result is Err(InvalidRootHash))
    ShortRead | OverRead => assert_true(result is Err(Truncated))
    Capped => assert_true(result is Err(OutputLimitExceeded))
    NoFault => {
      guard result is Ok(extracted) else { fail("exact budget rejected") }
      assert_eq(extracted.bytes_read, limit.to_uint64())
      assert_eq(extracted.proof.length(), limit)
      assert_eq(extracted.largest_read, largest)
      assert_eq(extracted.read_count, path.length().to_uint64())
      guard @moonbao.decode_slice(root, range, extracted.proof[:])
        is Ok(decoded) else {
        fail("bad proof")
      }
      let start = if offset > 4113 { 4113 } else { offset }
      let end = if offset + count > 4113 { 4113 } else { offset + count }
      assert_eq(decoded.data, data[start:end].to_owned())
      assert_eq(decoded.offset, offset.to_uint64())
      assert_eq(
        decoded.verified_file_length,
        if path.last() == Some(9) {
          Some(4113UL)
        } else {
          None
        },
      )
    }
  }
}

///|
async fn check_span(offset : Int32, count : Int32, path : Array[Int32]) -> Unit {
  for split in [true, false] {
    check_reads(split, offset, count, path)
  }
}

///|
async test "extract combined length - Refused" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Refused, at=0)
}

///|
async test "extract combined length - ShortRead" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=ShortRead, at=0)
}

///|
async test "extract combined length - Capped" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Capped, at=0)
}

///|
async test "extract combined length - OverRead" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=OverRead, at=0)
}

///|
async test "extract outboard length - Refused" {
  check_reads(true, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Refused, at=0)
}

///|
async test "extract outboard length - ShortRead" {
  check_reads(true, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=ShortRead, at=0)
}

///|
async test "extract outboard length - OverRead" {
  check_reads(true, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=OverRead, at=0)
}

///|
async test "extract combined root - Refused" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Refused, at=1)
}

///|
async test "extract combined root - ShortRead" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=ShortRead, at=1)
}

///|
async test "extract combined root - Capped" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Capped, at=1)
}

///|
async test "extract outboard root - Refused" {
  check_reads(true, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Refused, at=1)
}

///|
async test "extract outboard root - ShortRead" {
  check_reads(true, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=ShortRead, at=1)
}

///|
async test "extract outboard root - Capped" {
  check_reads(true, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Capped, at=1)
}

///|
async test "extract combined left branch - Refused" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Refused, at=2)
}

///|
async test "extract combined left branch - ShortRead" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=ShortRead, at=2)
}

///|
async test "extract combined left branch - Capped" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Capped, at=2)
}

///|
async test "extract outboard left branch - Refused" {
  check_reads(true, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Refused, at=2)
}

///|
async test "extract outboard left branch - ShortRead" {
  check_reads(true, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=ShortRead, at=2)
}

///|
async test "extract outboard left branch - Capped" {
  check_reads(true, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Capped, at=2)
}

///|
async test "extract combined first pair - Refused" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Refused, at=3)
}

///|
async test "extract combined first pair - ShortRead" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=ShortRead, at=3)
}

///|
async test "extract combined first pair - Capped" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Capped, at=3)
}

///|
async test "extract combined first pair - OverRead" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=OverRead, at=3)
}

///|
async test "extract outboard first pair - Refused" {
  check_reads(true, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Refused, at=3)
}

///|
async test "extract outboard first pair - ShortRead" {
  check_reads(true, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=ShortRead, at=3)
}

///|
async test "extract outboard first pair - Capped" {
  check_reads(true, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Capped, at=3)
}

///|
async test "extract outboard first pair - OverRead" {
  check_reads(true, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=OverRead, at=3)
}

///|
async test "extract combined skipped-sibling chunk - Refused" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Refused, at=4)
}

///|
async test "extract combined skipped-sibling chunk - ShortRead" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=ShortRead, at=4)
}

///|
async test "extract combined skipped-sibling chunk - Capped" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Capped, at=4)
}

///|
async test "extract outboard skipped-sibling chunk - Refused" {
  check_reads(true, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Refused, at=4)
}

///|
async test "extract outboard skipped-sibling chunk - ShortRead" {
  check_reads(true, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=ShortRead, at=4)
}

///|
async test "extract outboard skipped-sibling chunk - Capped" {
  check_reads(true, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Capped, at=4)
}

///|
async test "extract combined second pair - Refused" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Refused, at=5)
}

///|
async test "extract combined second pair - ShortRead" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=ShortRead, at=5)
}

///|
async test "extract combined second pair - Capped" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Capped, at=5)
}

///|
async test "extract outboard second pair - Refused" {
  check_reads(true, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Refused, at=5)
}

///|
async test "extract outboard second pair - ShortRead" {
  check_reads(true, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=ShortRead, at=5)
}

///|
async test "extract outboard second pair - Capped" {
  check_reads(true, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Capped, at=5)
}

///|
async test "extract combined right-side chunk - Refused" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Refused, at=6)
}

///|
async test "extract combined right-side chunk - ShortRead" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=ShortRead, at=6)
}

///|
async test "extract combined right-side chunk - Capped" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Capped, at=6)
}

///|
async test "extract combined right-side chunk - OverRead" {
  check_reads(false, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=OverRead, at=6)
}

///|
async test "extract outboard right-side chunk - Refused" {
  check_reads(true, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Refused, at=6)
}

///|
async test "extract outboard right-side chunk - ShortRead" {
  check_reads(true, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=ShortRead, at=6)
}

///|
async test "extract outboard right-side chunk - Capped" {
  check_reads(true, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=Capped, at=6)
}

///|
async test "extract outboard right-side chunk - OverRead" {
  check_reads(true, 2047, 2, [0, 1, 2, 3, 5, 6, 7], fault=OverRead, at=6)
}

///|
async test "exact read plan for first chunk ending at boundary" {
  check_span(0, 1024, [0, 1, 2, 3, 4])
}

///|
async test "exact read plan for second chunk only" {
  check_span(1024, 1, [0, 1, 2, 3, 5])
}

///|
async test "exact read plan for third chunk only" {
  check_span(2048, 1024, [0, 1, 2, 6, 7])
}

///|
async test "exact read plan for last byte before tail" {
  check_span(4095, 1, [0, 1, 2, 6, 8])
}

///|
async test "exact read plan for tail clipped at EOF" {
  check_span(4096, 99, [0, 1, 9])
}

///|
async test "exact read plan for first sibling boundary" {
  check_span(1023, 2, [0, 1, 2, 3, 4, 5])
}

///|
async test "exact read plan for middle pair boundary" {
  check_span(2047, 2, [0, 1, 2, 3, 5, 6, 7])
}

///|
async test "exact read plan for right sibling boundary" {
  check_span(3071, 2, [0, 1, 2, 6, 7, 8])
}

///|
async test "exact read plan for root boundary" {
  check_span(4095, 2, [0, 1, 2, 6, 8, 9])
}

///|
async test "exact read plan for first three chunks" {
  check_span(17, 3055, [0, 1, 2, 3, 4, 5, 6, 7])
}

///|
async test "exact read plan for three interior chunks" {
  check_span(1024, 3072, [0, 1, 2, 3, 5, 6, 7, 8])
}

///|
async test "exact read plan for right pair and tail" {
  check_span(2048, 2065, [0, 1, 2, 6, 7, 8, 9])
}

///|
async test "exact read plan for entire left subtree" {
  check_span(0, 4096, [0, 1, 2, 3, 4, 5, 6, 7, 8])
}

///|
async test "exact read plan for all but first chunk" {
  check_span(1024, 3089, [0, 1, 2, 3, 5, 6, 7, 8, 9])
}

///|
async test "exact read plan for whole tree" {
  check_span(0, 4113, [0, 1, 2, 3, 4, 5, 6, 7, 8, 9])
}

///|
async test "exact read plan for empty prefix" {
  check_span(0, 0, [0, 1, 2, 3, 4])
}

///|
async test "exact read plan for empty at sibling boundary" {
  check_span(1024, 0, [0, 1, 2, 3, 5])
}

///|
async test "exact read plan for empty at pair boundary" {
  check_span(2048, 0, [0, 1, 2, 6, 7])
}

///|
async test "exact read plan for empty at root boundary" {
  check_span(4096, 0, [0, 1, 9])
}

///|
async test "exact read plan for empty at EOF" {
  check_span(4113, 0, [0, 1, 9])
}

///|
async test "exact read plan for beyond EOF" {
  check_span(9999, 12, [0, 1, 9])
}

///|
async test "empty input consumes header only in both layouts" {
  for split in [true, false] {
    let mut reads = 0
    let range = range_of(0UL, 0UL)
    let header = Bytes::make(8, b'\x00')
    let result = @moonbao.extract_slice(
      range,
      (_, _) => {
        reads += 1
        Ok(header)
      },
      content_at?=if split { Some((_, _) => Err(Truncated)) } else { None },
      max_slice_bytes=8UL,
    )
    guard result is Ok(x) else { fail("empty proof") }
    assert_eq(x.proof, header)
    assert_eq(reads, 1)
    assert_eq(x.read_count, 1UL)
    assert_eq(x.largest_read, 8)
  }
}

///|
async test "combined length plus tree overhead overflows before seeking" {
  let result = @moonbao.extract_slice(range_of(0UL, 1UL), (_, _) => {
    Ok(Bytes::make(8, b'\xff'))
  })
  assert_true(result is Err(RangeOverflow))
}

///|
async test "outboard can address the final partial chunk at UInt64 maximum" {
  let positions : Array[UInt64] = []
  let result = @moonbao.extract_slice(
    range_of(18446744073709551615UL, 0UL),
    (_, size) => Ok(Bytes::make(size, b'\xff')),
    content_at=(pos, size) => {
      positions.push(pos)
      Ok(Bytes::make(size, b'X'))
    },
  )
  guard result is Ok(x) else { fail("outboard offset overflow") }
  assert_eq(positions, [18446744073709550592UL])
  assert_eq(x.read_count, 56UL)
  assert_eq(x.largest_read, 1023)
}
