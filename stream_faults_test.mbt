///|
// Five chunks force a parent read AFTER some data has already been emitted.
// Record order: length, root, left, pair01, c0, c1, pair23, c2, c3, tail.
// The second EOF probe is only required in outboard mode.
priv enum StreamFault {
  Source
  Short
  Long
  Damaged
  Budget
  Sink
  Capacity
  Extra
}

///|
fn check_stop(
  split : Bool,
  at : Int32,
  fault : StreamFault,
  prefix : Int32,
) -> Unit raise {
  let data = input_bytes(0, 4113)
  let (root, wire) = if split {
    @moonbao.encode_outboard(data[:])
  } else {
    @moonbao.encode_combined(data[:])
  }
  let records = [8, 64, 64, 64, 1024, 1024, 64, 1024, 1024, 17]
  let mut used = 0
  for i in 0..<records.length() {
    if i <= at {
      used += records[i]
    }
  }
  let limits = @moonbao.DecodeLimits::new(
    max_input_bytes=if fault is Budget {
      (used - 1).to_uint64()
    } else {
      4377UL
    },
    max_output_bytes=if fault is Capacity {
      (prefix + records[at] - 1).to_uint64()
    } else {
      4113UL
    },
  )
  let mut calls = 0
  fn wrap(bytes : Bytes) -> (Int32) -> Result[Bytes, @moonbao.BaoError] {
    let reader = sample_reader(bytes)
    size => {
      let i = calls
      calls += 1
      if i != at {
        return reader(size)
      }
      match fault {
        Source => Err(RangeOverflow)
        Short => reader(size - 1)
        Long => Ok(Bytes::make(size + 1, b'X'))
        Damaged => Ok(Bytes::make(size, b'X'))
        Extra => Ok(b"!")
        _ => reader(size)
      }
    }
  }
  let output : Array[Byte] = []
  let mut emits = 0
  fn emit(chunk : BytesView) -> Result[Unit, @moonbao.BaoError] {
    emits += 1
    if fault is Sink && calls == at + 1 {
      return Err(InvalidRootHash)
    }
    for byte in chunk {
      output.push(byte)
    }
    Ok(())
  }
  let result = if split {
    @moonbao.verify_outboard(root, wrap(wire), wrap(data), emit, limits~)
  } else {
    @moonbao.verify_combined(root, wrap(wire), emit, limits~)
  }
  let expected : @moonbao.BaoError = match fault {
    Budget => InputLimitExceeded
    Capacity => OutputLimitExceeded
    Sink => InvalidRootHash
    Damaged => HashMismatch
    Source => RangeOverflow
    Extra => TrailingData
    Short | Long => Truncated
  }
  assert_true(result is Err(e) && e == expected)
  assert_eq(calls, if fault is Budget { at } else { at + 1 })
  assert_eq(emits, (prefix + 1023) / 1024 + (if fault is Sink { 1 } else { 0 }))
  assert_eq(Bytes::from_array(output[:]), data[:prefix].to_owned())
}

///|
test "combined header - reader failure" {
  check_stop(false, 0, Source, 0)
}

///|
test "combined header - oversized read" {
  check_stop(false, 0, Long, 0)
}

///|
test "combined root pair - reader failure" {
  check_stop(false, 1, Source, 0)
}

///|
test "combined root pair - oversized read" {
  check_stop(false, 1, Long, 0)
}

///|
test "combined root pair - corrupt record" {
  check_stop(false, 1, Damaged, 0)
}

///|
test "combined left subtree - reader failure" {
  check_stop(false, 2, Source, 0)
}

///|
test "combined left subtree - oversized read" {
  check_stop(false, 2, Long, 0)
}

///|
test "combined left subtree - corrupt record" {
  check_stop(false, 2, Damaged, 0)
}

///|
test "combined first pair - reader failure" {
  check_stop(false, 3, Source, 0)
}

///|
test "combined first pair - oversized read" {
  check_stop(false, 3, Long, 0)
}

///|
test "combined first pair - corrupt record" {
  check_stop(false, 3, Damaged, 0)
}

///|
test "combined first chunk - reader failure" {
  check_stop(false, 4, Source, 0)
}

///|
test "combined first chunk - oversized read" {
  check_stop(false, 4, Long, 0)
}

///|
test "combined first chunk - corrupt record" {
  check_stop(false, 4, Damaged, 0)
}

///|
test "combined first chunk - sink cancellation" {
  check_stop(false, 4, Sink, 0)
}

///|
test "combined second chunk - reader failure" {
  check_stop(false, 5, Source, 1024)
}

///|
test "combined second chunk - oversized read" {
  check_stop(false, 5, Long, 1024)
}

///|
test "combined second chunk - corrupt record" {
  check_stop(false, 5, Damaged, 1024)
}

///|
test "combined second chunk - sink cancellation" {
  check_stop(false, 5, Sink, 1024)
}

///|
test "combined parent after two emissions - reader failure" {
  check_stop(false, 6, Source, 2048)
}

///|
test "combined parent after two emissions - oversized read" {
  check_stop(false, 6, Long, 2048)
}

///|
test "combined parent after two emissions - corrupt record" {
  check_stop(false, 6, Damaged, 2048)
}

///|
test "combined third chunk - reader failure" {
  check_stop(false, 7, Source, 2048)
}

///|
test "combined third chunk - oversized read" {
  check_stop(false, 7, Long, 2048)
}

///|
test "combined third chunk - corrupt record" {
  check_stop(false, 7, Damaged, 2048)
}

///|
test "combined third chunk - sink cancellation" {
  check_stop(false, 7, Sink, 2048)
}

///|
test "combined fourth chunk - reader failure" {
  check_stop(false, 8, Source, 3072)
}

///|
test "combined fourth chunk - oversized read" {
  check_stop(false, 8, Long, 3072)
}

///|
test "combined fourth chunk - corrupt record" {
  check_stop(false, 8, Damaged, 3072)
}

///|
test "combined fourth chunk - sink cancellation" {
  check_stop(false, 8, Sink, 3072)
}

///|
test "combined partial tail - reader failure" {
  check_stop(false, 9, Source, 4096)
}

///|
test "combined partial tail - oversized read" {
  check_stop(false, 9, Long, 4096)
}

///|
test "combined partial tail - corrupt record" {
  check_stop(false, 9, Damaged, 4096)
}

///|
test "combined partial tail - sink cancellation" {
  check_stop(false, 9, Sink, 4096)
}

///|
test "combined proof EOF - reader failure" {
  check_stop(false, 10, Source, 4113)
}

///|
test "combined proof EOF - unexpected suffix" {
  check_stop(false, 10, Extra, 4113)
}

///|
test "outboard header - reader failure" {
  check_stop(true, 0, Source, 0)
}

///|
test "outboard header - short read" {
  check_stop(true, 0, Short, 0)
}

///|
test "outboard header - stop before over-budget read" {
  check_stop(true, 0, Budget, 0)
}

///|
test "outboard root pair - reader failure" {
  check_stop(true, 1, Source, 0)
}

///|
test "outboard root pair - short read" {
  check_stop(true, 1, Short, 0)
}

///|
test "outboard root pair - stop before over-budget read" {
  check_stop(true, 1, Budget, 0)
}

///|
test "outboard left subtree - reader failure" {
  check_stop(true, 2, Source, 0)
}

///|
test "outboard left subtree - short read" {
  check_stop(true, 2, Short, 0)
}

///|
test "outboard left subtree - stop before over-budget read" {
  check_stop(true, 2, Budget, 0)
}

///|
test "outboard first pair - reader failure" {
  check_stop(true, 3, Source, 0)
}

///|
test "outboard first pair - short read" {
  check_stop(true, 3, Short, 0)
}

///|
test "outboard first pair - stop before over-budget read" {
  check_stop(true, 3, Budget, 0)
}

///|
test "outboard first chunk - reader failure" {
  check_stop(true, 4, Source, 0)
}

///|
test "outboard first chunk - short read" {
  check_stop(true, 4, Short, 0)
}

///|
test "outboard first chunk - stop before over-budget read" {
  check_stop(true, 4, Budget, 0)
}

///|
test "outboard first chunk - output one byte short" {
  check_stop(true, 4, Capacity, 0)
}

///|
test "outboard second chunk - reader failure" {
  check_stop(true, 5, Source, 1024)
}

///|
test "outboard second chunk - short read" {
  check_stop(true, 5, Short, 1024)
}

///|
test "outboard second chunk - stop before over-budget read" {
  check_stop(true, 5, Budget, 1024)
}

///|
test "outboard second chunk - output one byte short" {
  check_stop(true, 5, Capacity, 1024)
}

///|
test "outboard parent after two emissions - reader failure" {
  check_stop(true, 6, Source, 2048)
}

///|
test "outboard parent after two emissions - short read" {
  check_stop(true, 6, Short, 2048)
}

///|
test "outboard parent after two emissions - stop before over-budget read" {
  check_stop(true, 6, Budget, 2048)
}

///|
test "outboard third chunk - reader failure" {
  check_stop(true, 7, Source, 2048)
}

///|
test "outboard third chunk - short read" {
  check_stop(true, 7, Short, 2048)
}

///|
test "outboard third chunk - stop before over-budget read" {
  check_stop(true, 7, Budget, 2048)
}

///|
test "outboard third chunk - output one byte short" {
  check_stop(true, 7, Capacity, 2048)
}

///|
test "outboard fourth chunk - reader failure" {
  check_stop(true, 8, Source, 3072)
}

///|
test "outboard fourth chunk - short read" {
  check_stop(true, 8, Short, 3072)
}

///|
test "outboard fourth chunk - stop before over-budget read" {
  check_stop(true, 8, Budget, 3072)
}

///|
test "outboard fourth chunk - output one byte short" {
  check_stop(true, 8, Capacity, 3072)
}

///|
test "outboard partial tail - reader failure" {
  check_stop(true, 9, Source, 4096)
}

///|
test "outboard partial tail - short read" {
  check_stop(true, 9, Short, 4096)
}

///|
test "outboard partial tail - stop before over-budget read" {
  check_stop(true, 9, Budget, 4096)
}

///|
test "outboard partial tail - output one byte short" {
  check_stop(true, 9, Capacity, 4096)
}

///|
test "outboard proof EOF - reader failure" {
  check_stop(true, 10, Source, 4113)
}

///|
test "outboard proof EOF - unexpected suffix" {
  check_stop(true, 10, Extra, 4113)
}

///|
test "outboard content EOF - reader failure" {
  check_stop(true, 11, Source, 4113)
}

///|
test "outboard content EOF - unexpected suffix" {
  check_stop(true, 11, Extra, 4113)
}
