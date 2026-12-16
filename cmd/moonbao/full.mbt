///|
fn verify_command(outboard~ : Bool) -> @argparse.Command {
  let options = [
    @argparse.OptionArg("root", long="root", required=true),
    @argparse.OptionArg("input", long="input", required=true),
    @argparse.OptionArg("output", long="output", required=true),
  ]
  if outboard {
    options.push(
      @argparse.OptionArg("outboard", long="outboard", required=true),
    )
  }
  @argparse.Command(
    if outboard {
      "verify-outboard"
    } else {
      "verify-combined"
    },
    options=options[:],
  )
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
  if matches.subcommand is Some(("slice", cmd)) {
    return slice_file(cmd)
  }
  if matches.subcommand is Some(("encode-combined", cmd)) {
    return encode_file(cmd, @bao.encode_combined)
  }
  if matches.subcommand is Some(("encode-outboard", cmd)) {
    return encode_file(cmd, @bao.encode_outboard)
  }
  guard matches.subcommand is Some(("verify-combined" | "verify-outboard", cmd)) else {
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
  let limits = @bao.DecodeLimits::new(
    max_input_bytes=134217728UL,
    max_output_bytes=67108864UL,
  )
  let encoded = read_slice(input, limits.max_input_bytes)
  let buffer = @buffer.Buffer()
  let emit = part => {
    buffer.write_bytesview(part)
    Ok(())
  }
  let result = if cmd.values is { "outboard": [proof_path], .. } {
    let proof = read_slice(proof_path, limits.max_input_bytes)
    @bao.verify_outboard(
      root,
      memory_reader(proof),
      memory_reader(encoded),
      emit,
      limits~,
    )
  } else {
    @bao.verify_combined(root, memory_reader(encoded), emit, limits~)
  }
  let length = match result {
    Ok(length) => length
    Err(error) => raise Decode(error)
  }
  let bytes = buffer.to_bytes()
  @fs.write_binary(output[:], bytes[:], create_mode=CreateOrTruncate)
  println("Verified \{length} bytes")
}
