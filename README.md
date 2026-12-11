# moonbao

Pure MoonBit verification of [Bao slices](https://github.com/oconnor663/bao/blob/3466bb34287f10f746d29d899d92429b81cf4302/docs/spec.md). Verify one byte interval of a larger file against a trusted BLAKE3 root hash. The library takes a Bao slice and its original byte offset and count. The caller obtains the trusted root from an application-specific trusted source.

## Run the example

From the module directory with the MoonBit toolchain installed. Native builds on Windows also need an MSVC-compatible compiler and Windows SDK.

```sh
moon run --target native cmd/moonbao -- decode-slice --root 180154ee0644dede1b4f11d1a4e373fb5525b950699a709f1a25918723ef65fc --offset 8 --count 8 --input examples/message.slice --output _build/message.out
```

The CLI reports the verified offset and byte count, plus the file length when the proof authenticates the final chunk. The output file contains the eight UTF-8 bytes `verifies`. The CLI writes the output file after verification succeeds.

## Library

Import the `bbdleida/moonbao` package. Build a `RootHash` with `RootHash::from_hex` and a `ByteRange` with `ByteRange::new`, then pass those values and the Bao slice to `decode_slice`. It returns a `Result[VerifiedSlice, BaoError]`. The default limits are 16 MiB of encoded input and 8 MiB of verified output. Pass `DecodeLimits::new` to adjust them.

A requested range that reaches the authenticated end of the file returns just the available bytes. An empty request still authenticates the required chunk. Provide exactly one complete Bao slice. The API rejects trailing data.

## Verification and provenance

Use `moon check --deny-warn`, `moon test --deny-warn`, `moon fmt --check` and `moon info` to verify the module. The default backend is Wasm and the CLI targets native.

Verified-slice traversal and scalar BLAKE3 node hashing follow the [Bao format specification](https://github.com/oconnor663/bao/blob/3466bb34287f10f746d29d899d92429b81cf4302/docs/spec.md) and the [BLAKE3 specification](https://github.com/BLAKE3-team/BLAKE3-specs/blob/master/blake3.pdf). Tests use official BLAKE3 vectors and fixtures from Jack O’Connor’s [Bao CLI 0.13.1](https://crates.io/crates/bao_bin/0.13.1). The upstream Bao implementation is offered under CC0-1.0 or Apache-2.0. This project uses Apache-2.0.

## Reference CLI differential test

Build the native executable and run the harness with Node.js. Install the reference CLI with Cargo, or set `BAO` to the full path of an existing Bao 0.13.1 executable.

```sh
cargo install bao_bin --version 0.13.1 --locked
moon build --target native
node tests/oracle/compare.mjs
```

The harness generates its own inputs and checks each result against both Bao and the original file. It also checks rejection of damaged proofs and verifies that those failures preserve output files. See [fixture provenance](tests/fixtures/README.md) for the checked-in vectors.
