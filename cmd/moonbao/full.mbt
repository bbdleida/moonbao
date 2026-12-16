///|
fn combined_command() -> @argparse.Command {
  @argparse.Command("verify-combined", options=[
    @argparse.OptionArg("root", long="root", required=true),
    @argparse.OptionArg("input", long="input", required=true),
    @argparse.OptionArg("output", long="output", required=true),
  ])
}

///|
fn memory_reader(input : Bytes) -> (Int32) -> Result[Bytes, @bao.BaoError] {
  let mut cursor = 0
  size => {
    let count = if size < input.length() - cursor {
      size
    } else {
      input.length() - cursor
    }
    let end = cursor + count
    let part = input[cursor:end].to_owned()
    cursor = end
    Ok(part)
  }
}

///|
async fn dispatch(matches : @argparse.Matches) -> Unit {
  if matches.subcommand is Some(("encode-combined", cmd)) {
    return encode_file(cmd, @bao.encode_combined)
  }
  guard matches.subcommand is Some(("verify-combined", cmd)) else {
    return decode_file(config(matches))
  }
  guard cmd.values
    is { "root": [hex], "input": [input], "output": [output], .. } else {
    raise Usage("expected root, input, and output")
  }
  let root = match @bao.RootHash::from_hex(hex) {
    Ok(value) => value
    Err(error) => raise Decode(error)
  }
  let limits = @bao.DecodeLimits::default()
  let encoded = read_slice(input, limits.max_input_bytes)
  let buffer = @buffer.Buffer()
  let length = match
    @bao.verify_combined(
      root,
      memory_reader(encoded),
      part => {
        buffer.write_bytesview(part)
        Ok(())
      },
      limits~,
    ) {
    Ok(length) => length
    Err(error) => raise Decode(error)
  }
  let bytes = buffer.to_bytes()
  @fs.write_binary(output[:], bytes[:], create_mode=CreateOrTruncate)
  println("Verified \{length} bytes")
}
