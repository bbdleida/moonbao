# moonbao

MoonBit library and native CLI for BLAKE3 Bao. Generate and verify combined encodings and outboard proofs, extract a range by seeking to its proof records, and stream authenticated data to a caller-provided sink.

[Try a verified download resume](#resume-a-download-with-a-trusted-root).
In the 64 MiB example, the server reads 71,624 bytes to deliver a verified
64 KiB range using a precomputed Bao encoding.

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

## Resume a download with a trusted root

Suppose a download stops after 524,305 verified bytes. You have the file's
32-byte BLAKE3 root from a signed manifest. You can authenticate the next
64 KiB even if the server supplying the bytes is untrusted.

From the repository root with Node.js 24 and the native toolchain installed, run

```sh
moon build --target native
node examples/resume.mjs
```

The [local demo](examples/resume.mjs) simulates both ends with temporary files.
It pins the root of a deterministic 1 MiB fixture, flips one bit in the first
response, then retries with the original proof. A successful run prints the following output.

```text
Proof: 71240 bytes, source: 71240 bytes, reads: 139, largest read: 1024 bytes
Corrupt slice rejected. Saved prefix intact.
Verified 65536 bytes at offset 524305
Resume offset: 524305 -> 589841
```

1. **Server** — Use `extract_slice` (CLI `slice`) to read the required chunks
   and proof records from a precomputed Bao encoding. Send the resulting
   71,240-byte slice for the 65,536-byte request.
2. **Client** — Call `decode_slice` with the trusted root and the original
   offset and count. The proof includes bytes from the boundary chunks.
   Only the requested bytes are returned after verification.
3. **Checkpoint** — On failure, keep the saved prefix. On success, check that
   the local length still matches the requested offset, append the verified
   bytes and advance by the actual number written. Keep the checkpoint tied
   to the same root. Near EOF the verified result can be shorter than requested.

The demo checks the resumed file byte for byte. Your application handles
transport, persistent checkpoints and recovery after interrupted writes.

### How much does the server read?

For a 64 KiB request starting 17 bytes past the midpoint, the source grew
64-fold while the extractor read just 384 extra bytes. These measurements
use a prebuilt combined encoding. Each extracted slice was verified against
the trusted root and compared with the original range.

| Original file | Combined encoding (bytes) | Extractor bytes read | Reads | Slice sent (bytes) |
| ---: | ---: | ---: | ---: | ---: |
| 1 MiB | 1,114,056 | 71,240 | 139 | 71,240 |
| 16 MiB | 17,825,736 | 71,496 | 143 | 71,496 |
| 64 MiB | 71,303,112 | 71,624 | 145 | 71,624 |

The counters measure reads from the encoded file. They exclude initial
encoding, OS caching and network overhead. The largest individual read was
1,024 bytes. From the checkout, use Cargo and Node.js 24 to reproduce the table.
Make sure Cargo's binary directory is on your PATH.

```sh
cargo install bao_bin --version 0.13.1 --locked
bao --version
moon build --target native
node tests/oracle/benchmark.mjs
```

Compare the CSV fields `source_bytes`, `reads` and `slice_bytes`. The
[benchmark notes](tests/oracle/PERFORMANCE.md) explain timing and memory
accounting. CI runs `node tests/oracle/benchmark.mjs --quick` on 1 and 2 MiB
files and enforces an 80 KiB read limit per request.

### Choosing a MoonBit BLAKE3 library

A digest of the next 64 KiB alone cannot establish its position in the file.
A Bao slice carries the proof needed to verify that range against the file root.

| Package and version checked | Public API for this workflow |
| --- | --- |
| [justjavac/blake3 0.1.0](https://mooncakes.io/docs/justjavac/blake3@0.1.0) | Compute the file digest with `hash` or incremental `Hasher::write` and `digest`. Offers SIMD selection and extendable output. |
| [moonbitstack/mooncrypt 0.8.0](https://mooncakes.io/docs/moonbitstack/mooncrypt@0.8.0/hash/blake3) | Its `hash/blake3` package provides `hash`, incremental hashing, keyed hashing and key derivation. |
| [bbdleida/moonbao 0.1.0](https://mooncakes.io/docs/bbdleida/moonbao) | Create combined or outboard records, extract a proof by range, then authenticate the range with `decode_slice` or `verify_slice_stream`. |

Both hash packages expose the unkeyed digest needed to pin a root. Their
listed versions expose no Bao slice encoder or verifier. For the fixture
above, both `hash` functions, the root returned by `encode_combined` and
`bao hash` 0.13.1 agreed on
`30da6097d3743118ab033c363f90aac1fd73f6ae2e5a5282b9bfe6da07cdf9a8`.

To reproduce the root comparison, run the following in a fresh MoonBit module
created with `moon new baseline --user audit --name baseline` and `cd baseline`.

```sh
moon add justjavac/blake3@0.1.0
moon add moonbitstack/mooncrypt@0.8.0
moon add bbdleida/moonbao@0.1.0
```

Use these test imports in the root `moon.pkg` of the fresh module.

```moonbit
import {
  "justjavac/blake3" @simd,
  "moonbitstack/mooncrypt/hash/blake3" @crypto,
  "bbdleida/moonbao",
} for "test"
```

Save this as `interoperability_test.mbt` alongside `moon.pkg` and run
`moon test --filter "match the trusted fixture root"`.

```moonbit
///|
test "match the trusted fixture root" {
  let source = Bytes::makei(1048576, i => (i * 17 % 251).to_byte())
  let (root, _) = @moonbao.encode_combined(source[:])
  guard @moonbao.RootHash::from_hex("30da6097d3743118ab033c363f90aac1fd73f6ae2e5a5282b9bfe6da07cdf9a8") is Ok(expected) else { fail("root") }
  assert_eq(root.bytes(), expected.bytes())
  assert_eq(@simd.hash(source[:]), expected.bytes())
  assert_eq(@crypto.hash(source[:]), expected.bytes())
}
```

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
