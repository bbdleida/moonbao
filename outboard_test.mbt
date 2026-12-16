///|
fn sample_reader(bytes : Bytes) -> (Int32) -> Result[Bytes, @moonbao.BaoError] {
  let mut offset = 0
  size => {
    let end = offset +
      (if size < bytes.length() - offset {
        size
      } else {
        bytes.length() - offset
      })
    let part = bytes[offset:end].to_owned()
    offset = end
    Ok(part)
  }
}

///|
test "outboard reads original chunks separately and requires content EOF" {
  let data = input_bytes(0, 2049)
  let proof = three_chunk_header +
    three_chunk_root_proof +
    three_chunk_left_proof
  let root = root_of(three_chunk_hash)
  let output : Array[Byte] = []
  let result = @moonbao.verify_outboard(
    root,
    sample_reader(proof),
    sample_reader(data),
    chunk => {
      for byte in chunk {
        output.push(byte)
      }
      Ok(())
    },
  )
  assert_true(result is Ok(2049UL))
  assert_eq(Bytes::from_array(output[:]), data)
  assert_true(
    @moonbao.verify_outboard(
      root,
      sample_reader(proof),
      sample_reader(data + b"x"),
      _ => Ok(()),
    )
    is Err(TrailingData),
  )
  assert_true(
    @moonbao.verify_outboard(
      root,
      sample_reader(proof),
      sample_reader(data[:2048].to_owned()),
      _ => Ok(()),
    )
    is Err(Truncated),
  )
}
