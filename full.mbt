///|
/// Verifies a complete combined encoding and sends authenticated chunks to emit.
pub fn verify_combined(
  root : RootHash,
  read : (Int32) -> Result[Bytes, BaoError],
  emit : (BytesView) -> Result[Unit, BaoError],
  limits~ : DecodeLimits = DecodeLimits::default(),
) -> Result[UInt64, BaoError] {
  match verify_stream(root, None, read, read, emit, limits) {
    Ok(Some(length)) => Ok(length)
    Ok(None) => Err(Truncated)
    Err(error) => Err(error)
  }
}

///|
/// Verifies an outboard proof alongside the original content stream.
pub fn verify_outboard(
  root : RootHash,
  proof : (Int32) -> Result[Bytes, BaoError],
  content : (Int32) -> Result[Bytes, BaoError],
  emit : (BytesView) -> Result[Unit, BaoError],
  limits~ : DecodeLimits = DecodeLimits::default(),
) -> Result[UInt64, BaoError] {
  match verify_stream(root, None, proof, content, emit, limits) {
    Ok(Some(length)) =>
      match content(1) {
        Ok(extra) if extra.is_empty() => Ok(length)
        Ok(_) => Err(TrailingData)
        Err(error) => Err(error)
      }
    Ok(None) => Err(Truncated)
    Err(error) => Err(error)
  }
}
