///|
fn encode_command(name : String) -> @argparse.Command {
  @argparse.Command(name[:], options=[
    @argparse.OptionArg("input", long="input", required=true),
    @argparse.OptionArg("output", long="output", required=true),
  ])
}

///|
fn root_hex(root : @bao.RootHash) -> String {
  let digits : FixedArray[Char] = [
    '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f',
  ]
  let text = StringBuilder()
  for byte in root.bytes() {
    text.write_char(digits[byte.to_int() >> 4])
    text.write_char(digits[byte.to_int() & 15])
  }
  text.to_string()
}

///|
async fn encode_file(
  cmd : @argparse.Matches,
  encode : (BytesView) -> (@bao.RootHash, Bytes),
) -> Unit {
  guard cmd.values is { "input": [input], "output": [output], .. } else {
    raise Usage("expected input and output")
  }
  let data = read_slice(input, @bao.DecodeLimits::default().max_input_bytes)
  let (root, encoded) = encode(data[:])
  @fs.write_binary(output[:], encoded[:], create_mode=CreateOrTruncate)
  println(root_hex(root))
}
