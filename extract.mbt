///|
/// A standard Bao slice and metrics from the source reads used to construct it.
pub struct ExtractedSlice {
  proof : Bytes
  bytes_read : UInt64
  read_count : UInt64
  largest_read : Int32
}

///|
priv struct Extractor {
  proof_at : async (UInt64, Int32) -> Result[Bytes, BaoError]
  content_at : (async (UInt64, Int32) -> Result[Bytes, BaoError])?
  length : UInt64
  first : UInt64
  last : UInt64
  output : @buffer.Buffer
  limit : UInt64
  mut reads : UInt64
  mut bytes_read : UInt64
  mut largest_read : Int32
}

///|
async fn Extractor::copy_record(
  self : Extractor,
  source : async (UInt64, Int32) -> Result[Bytes, BaoError],
  offset : UInt64,
  size : Int32,
) -> Result[Unit, BaoError] {
  if size == 0 {
    return Ok(())
  }
  if size.to_uint64() > self.limit - self.output.length().to_uint64() {
    return Err(OutputLimitExceeded)
  }
  match source(offset, size) {
    Ok(record) if record.length() == size => {
      self.reads += 1UL
      self.bytes_read += size.to_uint64()
      self.largest_read = @cmp.maximum(self.largest_read, size)
      self.output.write_bytesview(record[:])
      Ok(())
    }
    Ok(_) => Err(Truncated)
    Err(error) => Err(error)
  }
}

///|
async fn Extractor::visit(
  self : Extractor,
  index : UInt64,
  chunks : UInt64,
  position : UInt64,
) -> Result[Unit, BaoError] {
  if chunks == 1UL {
    let start = index * @format.CHUNK_SIZE
    let size = @cmp.minimum(@format.CHUNK_SIZE, self.length - start).to_int()
    return match self.content_at {
      Some(content) => self.copy_record(content, start, size)
      None => self.copy_record(self.proof_at, position, size)
    }
  }
  if self.copy_record(self.proof_at, position, 64) is Err(error) {
    return Err(error)
  }
  let left = @format.left_count(chunks)
  let boundary = index + left
  let first_child = position + 64UL
  if self.first < boundary {
    if self.visit(index, left, first_child) is Err(error) {
      return Err(error)
    }
  }
  if self.last >= boundary {
    let payload = if self.content_at is None {
      left * @format.CHUNK_SIZE
    } else {
      0UL
    }
    return self.visit(
      boundary,
      chunks - left,
      first_child + 64UL * (left - 1UL) + payload,
    )
  }
  Ok(())
}

///|
/// Extracts a slice by reading only its requested chunks and proof records.
/// Supply content_at for outboard input. Verify the result against a trusted root.
pub async fn extract_slice(
  range : ByteRange,
  proof_at : async (UInt64, Int32) -> Result[Bytes, BaoError],
  content_at? : async (UInt64, Int32) -> Result[Bytes, BaoError],
  max_slice_bytes~ : UInt64 = 16777216UL,
) -> Result[ExtractedSlice, BaoError] {
  if max_slice_bytes < 8UL {
    return Err(OutputLimitExceeded)
  }
  let header = match proof_at(0UL, 8) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  guard header.length() == 8 && @format.read_length(header[:]) is Some(length) else {
    return Err(Truncated)
  }
  let chunks = @format.chunk_count(length)
  let overhead = 8UL + 64UL * (chunks - 1UL)
  if content_at is None && length + overhead < length {
    return Err(RangeOverflow)
  }
  let final_chunk = chunks - 1UL
  let last_byte = if range.count == 0UL {
    range.offset
  } else {
    range.offset + range.count - 1UL
  }
  let output = @buffer.Buffer()
  output.write_bytesview(header[:])
  let extractor : Extractor = {
    proof_at,
    content_at,
    length,
    output,
    first: @cmp.minimum(range.offset / @format.CHUNK_SIZE, final_chunk),
    last: @cmp.minimum(last_byte / @format.CHUNK_SIZE, final_chunk),
    limit: @cmp.minimum(max_slice_bytes, 2147483647UL),
    reads: 1UL,
    bytes_read: 8UL,
    largest_read: 8,
  }
  match extractor.visit(0UL, chunks, 8UL) {
    Ok(_) =>
      Ok({
        proof: output.to_bytes(),
        bytes_read: extractor.bytes_read,
        read_count: extractor.reads,
        largest_read: extractor.largest_read,
      })
    Err(error) => Err(error)
  }
}
