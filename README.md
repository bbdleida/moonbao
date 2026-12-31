# moonbao

MoonBit library and native CLI for BLAKE3 Bao. Generate and verify combined encodings and outboard proofs, extract a range by seeking to its proof records, and stream authenticated data to a caller-provided sink.

## Installation

Install the [MoonBit toolchain](https://www.moonbitlang.com/download/) and
run `moon version --all` to check the compiler version. CI tests moonbao
with `moonc` 1.0.0-rc3.

### Add the library to a MoonBit project

From your module directory, install [moonbao from Mooncakes](https://mooncakes.io/docs/bbdleida/moonbao).

```sh
moon add bbdleida/moonbao
```

Add `"bbdleida/moonbao",` to the `import` block in the consuming package's
`moon.pkg` and use `@moonbao` in your code. If only tests use the library,
add this test import to `moon.pkg` instead.

```moonbit
import {
  "bbdleida/moonbao",
} for "test"
```

To check the installation, save this as `example_test.mbt` next to that
`moon.pkg` and run `moon test --filter 'encode a message'` from the package
directory. The combined encoding contains an 8-byte length and 5 payload bytes.

```moonbit
///|
test "encode a message" {
  let (_, encoded) = @moonbao.encode_combined(b"hello"[:])
  assert_eq(encoded.length(), 13)
}
```

### Build the native CLI from source

On Windows, native builds require an MSVC-compatible compiler and Windows SDK.

```sh
git clone https://github.com/bbdleida/moonbao.git
cd moonbao
moon build --target native
```

## Run the CLI

The checked-in example uses a trusted root from a fixed fixture. Run the following from the module directory. The result file contains the eight UTF-8 bytes `verifies`.

```sh
moon run --target native cmd/moonbao -- decode-slice --root 180154ee0644dede1b4f11d1a4e373fb5525b950699a709f1a25918723ef65fc --offset 8 --count 8 --input examples/message.slice --output _build/message.out
```

Use `encode-combined --input FILE --output ENCODED` or `encode-outboard --input FILE --output PROOF` to generate an encoding and print its root. Then use `verify-combined --root HEX --input ENCODED --output FILE` or `verify-outboard --root HEX --input ORIGINAL --outboard PROOF --output FILE`. The native encoders buffer up to 16 MiB of source data. The whole-file verification commands buffer up to 128 MiB of input and 64 MiB of verified output.

Use `slice --offset N --count N --input ENCODED --output SLICE` for combined input. For outboard input, pass the original file to `--input` and the proof to `--outboard`. Feed that slice and the same range to `decode-slice` with a trusted root.

## Library examples

The [executable API examples](README.mbt.md) cover local verification, resuming a download, and reading an object by range. Run them with `moon test` from the moonbao checkout.

The default in-memory slice decoder allows 16 MiB of encoded input and 8 MiB of verified output. Use `DecodeLimits::new` to adjust the limits. A range reaching authenticated EOF returns the available bytes. An empty range still authenticates the required chunk. Streaming sinks may receive chunks before a later error, so retain the final result when deciding whether to commit the whole file.

## Reproduce the checks

```sh
moon check --deny-warn
moon test --deny-warn
moon fmt --check
moon info
cargo install bao_bin --version 0.13.1 --locked
moon build --target native
node tests/oracle/compare.mjs
node tests/oracle/benchmark.mjs
```

The differential harness generates its inputs and compares each implementation against the other and the original bytes. See the [fixture provenance](tests/fixtures/README.md) and [benchmark results](tests/oracle/PERFORMANCE.md).

## Provenance

The implementation follows the [Bao format specification](https://github.com/oconnor663/bao/blob/3466bb34287f10f746d29d899d92429b81cf4302/docs/spec.md) and the [BLAKE3 specification](https://github.com/BLAKE3-team/BLAKE3-specs/blob/master/blake3.pdf). Tests use official BLAKE3 vectors and fixtures from Jack O’Connor’s [Bao CLI 0.13.1](https://crates.io/crates/bao_bin/0.13.1). The upstream Bao implementation is offered under CC0-1.0 or Apache-2.0. This project uses Apache-2.0.
