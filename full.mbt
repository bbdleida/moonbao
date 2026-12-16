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
