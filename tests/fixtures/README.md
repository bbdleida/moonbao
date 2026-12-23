# Reference fixtures

The input pattern for BLAKE3 vectors and Bao range cases is byte `i % 251` at offset `i`. The checked-in MoonBit tests use the first 32 bytes of the [official unkeyed BLAKE3 vectors](https://github.com/BLAKE3-team/BLAKE3/blob/master/test_vectors/test_vectors.json) and the 2049-byte Bao tree's parent records. The upstream Bao 0.13.1 CLI generates the differential fixtures from scratch.

`examples/message.slice` encodes the UTF-8 bytes of `MoonBit verifies Bao slices.` with no final newline. Generate it by saving those bytes as `message.txt` and running:

```sh
bao hash message.txt
bao encode message.txt message.bao
bao slice 8 8 message.bao examples/message.slice
```

The root hash is `180154ee0644dede1b4f11d1a4e373fb5525b950699a709f1a25918723ef65fc`. The correct decoded range is `verifies`.

## Wire-format regression vectors

Each case in `wire_vectors_test.mbt` fixes three BLAKE3 digests produced by
Bao 0.13.1. For a case of length N, write exactly N bytes with byte i equal
to `(37 * i + 139) % 256` (zero-based) into `data`. Run the following commands
in a scratch directory. The three hashes are the arguments after N, in order.

```sh
bao encode data combined
bao encode data --outboard outboard
bao hash data
bao hash combined
bao hash outboard
```

The MoonBit encoder gets a view starting three bytes into a larger array.
The prefixes and suffixes are excluded from the reference files. Cases cover
word and block endings, chunk splits, and balanced and ragged subtrees.
The live CLI comparisons in CI also compare raw encodings byte for byte.
