///|
fn command() -> @argparse.Command {
  @argparse.Command(
    "moonbao",
    about="Verify a Bao slice against a trusted BLAKE3 root hash.",
    subcommand_required=true,
    subcommands=[
      slice_command(),
      verify_command(outboard=false),
      verify_command(outboard=true),
      encode_command("encode-combined"),
      encode_command("encode-outboard"),
      @argparse.Command("decode-slice", options=[
        @argparse.OptionArg("root", long="root", required=true),
        @argparse.OptionArg("offset", long="offset", required=true),
        @argparse.OptionArg("count", long="count", required=true),
        @argparse.OptionArg("input", long="input", required=true),
        @argparse.OptionArg("output", long="output", required=true),
      ]),
    ],
  )
}

///|
priv struct Config {
  root : @bao.RootHash
  range : @bao.ByteRange
  input : String
  output : String
}

///|
#derive(Debug)
suberror CliError {
  Usage(String)
  Decode(@bao.BaoError)
}

///|
fn config(matches : @argparse.Matches) -> Config raise {
  guard matches.subcommand is Some(("decode-slice", cmd)) &&
    cmd.values
    is {
      "root": [hex],
      "offset": [offset],
      "count": [count],
      "input": [input],
      "output": [output],
      ..
    } else {
    raise Usage("expected decode-slice with all five options")
  }
  let root = match @bao.RootHash::from_hex(hex) {
    Ok(root) => root
    Err(error) => raise Decode(error)
  }
  let start = @string.parse_uint64(offset[:], radix=10) catch {
    _ => raise Usage("--offset must be an unsigned 64-bit decimal integer")
  }
  let size = @string.parse_uint64(count[:], radix=10) catch {
    _ => raise Usage("--count must be an unsigned 64-bit decimal integer")
  }
  let range = match @bao.ByteRange::new(start, size) {
    Ok(range) => range
    Err(error) => raise Decode(error)
  }
  { root, range, input, output, }
}

///|
async fn read_slice(path : String, max_size : UInt64) -> Bytes {
  guard @fs.kind(path[:]) == Regular else {
    raise Usage("--input must be a regular file")
  }
  let file = @fs.open(path[:], mode=ReadOnly)
  defer file.close()
  guard file.kind() == Regular else {
    raise Usage("--input must be a regular file")
  }
  if file.size().reinterpret_as_uint64() > max_size {
    raise Decode(InputLimitExceeded)
  }
  let buffer = @buffer.Buffer()
  while file.read() is Some(part) {
    if buffer.length().to_uint64() + part.length().to_uint64() > max_size {
      raise Decode(InputLimitExceeded)
    }
    buffer.write_bytesview(part[:])
  }
  buffer.to_bytes()
}

///|
async fn decode_file(config : Config) -> Unit {
  let limits = @bao.DecodeLimits::default()
  let encoded = read_slice(config.input, limits.max_input_bytes)
  let slice = match
    @bao.decode_slice(config.root, config.range, encoded[:], limits~) {
    Ok(slice) => slice
    Err(error) => raise Decode(error)
  }
  @fs.write_binary(
    config.output[:],
    slice.data[:],
    create_mode=CreateOrTruncate,
  )
  let length = match slice.verified_file_length {
    None => ""
    Some(length) => "; authenticated file length: \{length}"
  }
  println(
    "Verified \{slice.data.length()} bytes at offset \{slice.offset}\{length}",
  )
}

///|
async fn main {
  let argv = @env.args()
  match command().parse_outcome(argv=argv[1:]) {
    Help(message) | Version(message) => println(message)
    Failed(error) => {
      @stdio.stderr.text.write_string("\{error}\n")
      @env.exit(2)
    }
    Parsed(matches) =>
      dispatch(matches) catch {
        Usage(message) => {
          @stdio.stderr.text.write_string("moonbao: \{message}\n")
          @env.exit(2)
        }
        Decode(error) => {
          @stdio.stderr.text.write_string(
            "moonbao: \{@debug.to_string(error)}\n",
          )
          @env.exit(1)
        }
        error => {
          @stdio.stderr.text.write_string("moonbao: \{error}\n")
          @env.exit(1)
        }
      }
  }
}
