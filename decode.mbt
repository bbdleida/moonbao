///|
/// Hard byte limits for one in-memory slice and its verified output.
pub struct DecodeLimits {
  max_input_bytes : UInt64
  max_output_bytes : UInt64
}

///|
pub fn DecodeLimits::new(
  max_input_bytes~ : UInt64,
  max_output_bytes~ : UInt64,
) -> DecodeLimits {
  { max_input_bytes, max_output_bytes, }
}

///|
/// Allows 16 MiB of encoded input and 8 MiB of verified output.
pub fn DecodeLimits::default() -> DecodeLimits {
  {
    max_input_bytes: 16UL * 1024UL * 1024UL,
    max_output_bytes: 8UL * 1024UL * 1024UL,
  }
}

///|
/// The requested bytes and, when the final chunk is verified, the file length.
pub struct VerifiedSlice {
  offset : UInt64
  data : Bytes
  verified_file_length : UInt64?
}

///|
priv struct SliceVerifier {
  read : (Int32) -> Result[Bytes, BaoError]
  read_content : (Int32) -> Result[Bytes, BaoError]
  content_length : UInt64
  first_chunk : UInt64
  last_chunk : UInt64
  range : ByteRange
  max_output_bytes : UInt64
  emit : (BytesView) -> Result[Unit, BaoError]
  mut emitted : UInt64
  max_input_bytes : UInt64
  mut position : UInt64
}

///|
fn SliceVerifier::take(
  self : SliceVerifier,
  size : Int32,
  content~ : Bool = false,
) -> Result[Bytes, BaoError] {
  if size.to_uint64() > self.max_input_bytes - self.position {
    return Err(InputLimitExceeded)
  }
  let reader = if content { self.read_content } else { self.read }
  let bytes = match reader(size) {
    Ok(bytes) => bytes
    Err(error) => return Err(error)
  }
  if bytes.length() != size {
    return Err(Truncated)
  }
  self.position += size.to_uint64()
  Ok(bytes)
}

///|
fn SliceVerifier::verify_chunk(
  self : SliceVerifier,
  index : UInt64,
  expected : BytesView,
  root~ : Bool,
) -> Result[Unit, BaoError] {
  let start = index * @format.CHUNK_SIZE
  let size = @cmp.minimum(@format.CHUNK_SIZE, self.content_length - start)
  let chunk = match self.take(size.to_int(), content=true) {
    Ok(bytes) => bytes
    Err(error) => return Err(error)
  }
  let actual = @blake3.chunk_hash(chunk[:], index, root~)
  if actual[:] != expected {
    return Err(HashMismatch)
  }
  let take_from = @cmp.maximum(start, self.range.offset)
  let take_to = @cmp.minimum(start + size, self.range.offset + self.range.count)
  if take_from < take_to {
    if take_to - take_from > self.max_output_bytes - self.emitted {
      return Err(OutputLimitExceeded)
    }
    self.emitted += take_to - take_from
    return (self.emit)(
      chunk[(take_from - start).to_int():(take_to - start).to_int()],
    )
  }
  Ok(())
}

///|
fn SliceVerifier::verify_node(
  self : SliceVerifier,
  index : UInt64,
  chunks : UInt64,
  expected : BytesView,
  root~ : Bool,
) -> Result[Unit, BaoError] {
  if chunks == 1UL {
    return self.verify_chunk(index, expected, root~)
  }
  let children = match self.take(64) {
    Ok(bytes) => bytes
    Err(error) => return Err(error)
  }
  let actual = @blake3.parent_hash(children[:], root~)
  if actual[:] != expected {
    return Err(HashMismatch)
  }
  let left = @format.left_count(chunks)
  let right_index = index + left
  // Bao slices omit entire subtrees outside the selected chunk interval.
  if self.first_chunk < right_index {
    if self.verify_node(index, left, children[:32], root=false) is Err(error) {
      return Err(error)
    }
  }
  if self.last_chunk >= right_index {
    return self.verify_node(
      right_index,
      chunks - left,
      children[32:],
      root=false,
    )
  }
  Ok(())
}

///|
/// Reads successive proof records and emits only authenticated bytes.
/// The reader returns up to the requested count. A short record signals EOF.
/// After an error the caller must discard any partial result it accumulated.
pub fn verify_slice_stream(
  root : RootHash,
  range : ByteRange,
  read : (Int32) -> Result[Bytes, BaoError],
  emit : (BytesView) -> Result[Unit, BaoError],
  limits~ : DecodeLimits = DecodeLimits::default(),
) -> Result[UInt64?, BaoError] {
  verify_stream(root, Some(range), read, read, emit, limits)
}

///|
fn verify_stream(
  root : RootHash,
  requested : ByteRange?,
  read : (Int32) -> Result[Bytes, BaoError],
  read_content : (Int32) -> Result[Bytes, BaoError],
  emit : (BytesView) -> Result[Unit, BaoError],
  limits : DecodeLimits,
) -> Result[UInt64?, BaoError] {
  if limits.max_input_bytes < 8UL {
    return Err(InputLimitExceeded)
  }
  let header = match read(8) {
    Ok(bytes) => bytes
    Err(error) => return Err(error)
  }
  guard header.length() == 8 && @format.read_length(header[:]) is Some(length) else {
    return Err(Truncated)
  }
  let range = match requested {
    Some(range) => range
    None => { offset: 0UL, count: length, }
  }
  let chunks = @format.chunk_count(length)
  let final_chunk = chunks - 1UL
  let end_byte = if range.count == 0UL {
    range.offset
  } else {
    range.offset + range.count - 1UL
  }
  let last_chunk = @cmp.minimum(end_byte / @format.CHUNK_SIZE, final_chunk)
  let verifier : SliceVerifier = {
    read,
    read_content,
    content_length: length,
    first_chunk: @cmp.minimum(range.offset / @format.CHUNK_SIZE, final_chunk),
    last_chunk,
    range,
    emit,
    emitted: 0UL,
    max_output_bytes: limits.max_output_bytes,
    max_input_bytes: limits.max_input_bytes,
    position: 8UL,
  }
  let digest = root.bytes()
  if verifier.verify_node(0UL, chunks, digest[:], root=true) is Err(error) {
    return Err(error)
  }
  match read(1) {
    Ok(extra) if extra.is_empty() =>
      Ok(if last_chunk == final_chunk { Some(length) } else { None })
    Ok(_) => Err(TrailingData)
    Err(error) => Err(error)
  }
}

///|
/// Verifies a Bao slice with the supplied trusted root hash.
pub fn decode_slice(
  root : RootHash,
  range : ByteRange,
  encoded : BytesView,
  limits~ : DecodeLimits = DecodeLimits::default(),
) -> Result[VerifiedSlice, BaoError] {
  if encoded.length().to_uint64() > limits.max_input_bytes {
    return Err(InputLimitExceeded)
  }
  let mut cursor = 0
  let out = @buffer.Buffer()
  let read = size => {
    let end = cursor + @cmp.minimum(size, encoded.length() - cursor)
    let bytes = encoded[cursor:end].to_owned()
    cursor = end
    Ok(bytes)
  }
  match
    verify_slice_stream(
      root,
      range,
      read,
      bytes => {
        out.write_bytesview(bytes)
        Ok(())
      },
      limits~,
    ) {
    Ok(length) =>
      Ok({
        offset: range.offset,
        data: out.to_bytes(),
        verified_file_length: length,
      })
    Err(error) => Err(error)
  }
}
