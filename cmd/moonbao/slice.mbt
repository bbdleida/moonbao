///|
fn slice_command() -> @argparse.Command {
  @argparse.Command("slice", options=[
    @argparse.OptionArg("input", long="input", required=true),
    @argparse.OptionArg("output", long="output", required=true),
    @argparse.OptionArg("offset", long="offset", required=true),
    @argparse.OptionArg("count", long="count", required=true),
    @argparse.OptionArg("outboard", long="outboard"),
  ])
}

///|
async fn read_at(
  file : @fs.File,
  offset : UInt64,
  size : Int32,
) -> Result[Bytes, @bao.BaoError] {
  if offset > 9223372036854775807UL {
    return Err(RangeOverflow)
  }
  let view = file.at(offset.reinterpret_as_int64())
  Ok(view.read_exactly(size)) catch {
    _ => Err(Truncated)
  }
}

///|
async fn slice_file(cmd : @argparse.Matches) -> Unit {
  guard cmd.values
    is {
      "input": [input],
      "output": [output],
      "offset": [start],
      "count": [size],
      ..
    } else {
    raise Usage("expected input, output, offset, and count")
  }
  let offset = @string.parse_uint64(start[:], radix=10) catch {
    _ => raise Usage("invalid offset")
  }
  let count = @string.parse_uint64(size[:], radix=10) catch {
    _ => raise Usage("invalid count")
  }
  let range = match @bao.ByteRange::new(offset, count) {
    Ok(range) => range
    Err(error) => raise Decode(error)
  }
  guard @fs.kind(input[:]) == Regular else {
    raise Usage("--input must be a regular file")
  }
  let file = @fs.open(input[:], mode=ReadOnly)
  defer file.close()
  let result = if cmd.values is { "outboard": [path], .. } {
    guard @fs.kind(path[:]) == Regular else {
      raise Usage("--outboard must be a regular file")
    }
    let proof = @fs.open(path[:], mode=ReadOnly)
    defer proof.close()
    @bao.extract_slice(range, (offset, size) => read_at(proof, offset, size), content_at=(
      offset,
      size,
    ) => read_at(file, offset, size))
  } else {
    @bao.extract_slice(range, (offset, size) => read_at(file, offset, size))
  }
  let value = match result {
    Ok(value) => value
    Err(error) => raise Decode(error)
  }
  @fs.write_binary(output[:], value.proof[:], create_mode=CreateOrTruncate)
  println(
    "Proof: \{value.proof.length()} bytes, source: \{value.bytes_read} bytes, reads: \{value.read_count}, largest read: \{value.largest_read} bytes",
  )
}
