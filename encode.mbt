///|
fn collect_parents(
  data : BytesView,
  index : UInt64,
  chunks : UInt64,
  parents : Array[Bytes],
  root~ : Bool,
) -> Bytes {
  if chunks == 1UL {
    let start = (index * @format.CHUNK_SIZE).to_int()
    let end = start + @cmp.minimum(1024, data.length() - start)
    return @blake3.chunk_hash(data[start:end], index, root~)
  }
  let slot = parents.length()
  parents.push(b"")
  let left = @format.left_count(chunks)
  let a = collect_parents(data, index, left, parents, root=false)
  let b = collect_parents(
    data,
    index + left,
    chunks - left,
    parents,
    root=false,
  )
  let pair = a + b
  parents[slot] = pair
  @blake3.parent_hash(pair[:], root~)
}

///|
fn write_combined(
  output : @buffer.Buffer,
  data : BytesView,
  index : UInt64,
  chunks : UInt64,
  parents : Iter[Bytes],
) -> Unit {
  if chunks == 1UL {
    let start = (index * @format.CHUNK_SIZE).to_int()
    let end = start + @cmp.minimum(1024, data.length() - start)
    output.write_bytesview(data[start:end])
    return
  }
  guard! parents.next() is Some(pair)
  output.write_bytesview(pair[:])
  let left = @format.left_count(chunks)
  write_combined(output, data, index, left, parents)
  write_combined(output, data, index + left, chunks - left, parents)
}

///|
/// Encodes bytes with Bao's inline proof records and returns the trusted root.
pub fn encode_combined(data : BytesView) -> (RootHash, Bytes) {
  let chunks = @format.chunk_count(data.length().to_uint64())
  let parents : Array[Bytes] = []
  let digest = collect_parents(data, 0UL, chunks, parents, root=true)
  let output = @buffer.Buffer()
  output.write_uint64_le(data.length().to_uint64())
  write_combined(output, data, 0UL, chunks, parents.iter())
  ({ digest, }, output.to_bytes())
}

///|
/// Encodes Bao's proof sidecar, leaving content in its original file.
pub fn encode_outboard(data : BytesView) -> (RootHash, Bytes) {
  let chunks = @format.chunk_count(data.length().to_uint64())
  let parents : Array[Bytes] = []
  let digest = collect_parents(data, 0UL, chunks, parents, root=true)
  let output = @buffer.Buffer()
  output.write_uint64_le(data.length().to_uint64())
  for pair in parents {
    output.write_bytesview(pair[:])
  }
  ({ digest, }, output.to_bytes())
}
