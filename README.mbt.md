# Using moonbao

The examples exercise the public MoonBit API. Run them with the repository's normal `moon test` command. A caller supplies the trusted BLAKE3 root when verifying data from another source.

## Verify a local file

Read combined records in order and receive each authenticated chunk. A successful result confirms the complete file length.

```mbt check
///|
test "local combined verification" {
  let (root, encoded) = @moonbao.encode_combined(b"local file"[:])
  let mut cursor = 0
  let output : Array[Bytes] = []
  let verified = @moonbao.verify_combined(
    root,
    size => {
      let count = if size <= encoded.length() - cursor {
        size
      } else {
        encoded.length() - cursor
      }
      let end = cursor + count
      let bytes = encoded[cursor:end].to_owned()
      cursor = end
      Ok(bytes)
    },
    part => {
      output.push(part.to_owned())
      Ok(())
    },
  )
  assert_true(verified is Ok(10UL))
  assert_eq(output, [b"local file"])
}
```

## Resume a download by checking its next range

Validate the incoming proof and place its bytes at the requested destination offset. The in-memory API returns data after validating the whole slice.

```mbt check
///|
test "resume with an authenticated range" {
  let proof = b"\x1c\x00\x00\x00\x00\x00\x00\x00MoonBit verifies Bao slices."
  guard @moonbao.RootHash::from_hex(
      "180154ee0644dede1b4f11d1a4e373fb5525b950699a709f1a25918723ef65fc",
    )
    is Ok(root) else {
    fail("invalid root")
  }
  guard @moonbao.ByteRange::new(8UL, 8UL) is Ok(range) else {
    fail("invalid range")
  }
  guard @moonbao.decode_slice(root, range, proof[:]) is Ok(slice) else {
    fail("verification failed")
  }
  assert_eq(slice.offset, 8UL)
  assert_eq(slice.data, b"verifies")
}
```

## Read an object by range

Supply a reader for each of the proof object and content object. These in-memory readers stand in for ranged reads through the application's storage client. Use the generated slice with the root already held by the receiving application.

```mbt check
///|
async test "use separate readers for object data and sidecar" {
  let object = Bytes::makei(2049, i => (i % 251).to_byte())
  let (trusted, sidecar) = @moonbao.encode_outboard(object[:])
  guard @moonbao.ByteRange::new(2047UL, 2UL) is Ok(range) else {
    fail("invalid range")
  }
  let result = @moonbao.extract_slice(
    range,
    (offset, size) => {
      let start = offset.to_int()
      Ok(sidecar[start:start + size].to_owned())
    },
    content_at=(offset, size) => {
      let start = offset.to_int()
      Ok(object[start:start + size].to_owned())
    },
  )
  guard result is Ok(slice) else { fail("extraction failed") }
  guard @moonbao.decode_slice(trusted, range, slice.proof[:]) is Ok(decoded) else {
    fail("verification failed")
  }
  assert_eq(decoded.data, object[2047:].to_owned())
  assert_true(slice.bytes_read < object.length().to_uint64())
}
```

Sequential readers fill each requested record or return a shorter result at EOF. A streaming sink receives authenticated bytes even if verification later fails. Use the final result to decide whether to commit the accumulated output. File length is authenticated only after verifying the last chunk.
