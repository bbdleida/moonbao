///|
// Bao CLI 0.13.1 golden values: hashes of the input and both serialized
// encodings (see tests/fixtures/README.md). Guard bytes exercise BytesView.
fn check_wire(
  size : Int32,
  digest : String,
  combined_hash : String,
  outboard_hash : String,
) -> Unit raise {
  let guarded = b"abc" +
    Bytes::makei(size, i => ((i * 37 + 139) % 256).to_byte()) +
    b"xyz"
  let data = guarded[3:3 + size]
  let root = root_of(digest)
  let (a, combined) = @moonbao.encode_combined(data)
  let (b, outboard) = @moonbao.encode_outboard(data)
  assert_eq(a.bytes(), root.bytes())
  assert_eq(b.bytes(), root.bytes())
  let (ch, _) = @moonbao.encode_combined(combined[:])
  let (oh, _) = @moonbao.encode_combined(outboard[:])
  assert_eq(ch.bytes(), root_of(combined_hash).bytes())
  assert_eq(oh.bytes(), root_of(outboard_hash).bytes())
  let chunks = if size == 0 { 1 } else { (size + 1023) / 1024 }
  assert_eq(outboard.length(), 8 + 64 * (chunks - 1))
  assert_eq(combined.length(), size + outboard.length())
  let limits = @moonbao.DecodeLimits::new(
    max_input_bytes=combined.length().to_uint64(),
    max_output_bytes=size.to_uint64(),
  )
  for split in [true, false] {
    let output : Array[Byte] = []
    fn emit(bytes : BytesView) -> Result[Unit, @moonbao.BaoError] {
      for byte in bytes {
        output.push(byte)
      }
      Ok(())
    }
    let result = if split {
      @moonbao.verify_outboard(
        root,
        sample_reader(outboard),
        sample_reader(data.to_owned()),
        emit,
        limits~,
      )
    } else {
      @moonbao.verify_combined(root, sample_reader(combined), emit, limits~)
    }
    assert_true(result is Ok(n) && n == size.to_uint64())
    assert_eq(Bytes::from_array(output[:]), data.to_owned())
  }
}

///|
test "Bao 0.13.1 wire encodings for 0 bytes" {
  check_wire(
    0, "af1349b9f5f9a1a6a0404dea36dcc9499bcb25c9adc112b7cc9a93cae41f3262", "71e0a99173564931c0b8acc52d2685a8e39c64dc52e3d02390fdac2a12b155cb",
    "71e0a99173564931c0b8acc52d2685a8e39c64dc52e3d02390fdac2a12b155cb",
  )
}

///|
test "Bao 0.13.1 wire encodings for 3 bytes" {
  check_wire(
    3, "3f8a3488de1dd750aa1a85b38808c0c4ca93298d5998951244695bfabf394e4a", "b5ce3376fe347288a99d1e1d8bc9d2d28a0d145d50396577becc9c3ffc651ea6",
    "e3d5003ead1a936380020220637f7b8e1c2812992da64345e823b227195fb97c",
  )
}

///|
test "Bao 0.13.1 wire encodings for 4 bytes" {
  check_wire(
    4, "53ed6a128698679a23d68dc88b5dad5f877420252ed966d350922f73185ef267", "4695a81cf51f2d2d43950421e79dae2ecafa886ef33bbb1bdaa297a6832898ad",
    "846333980f613b6bffc8021457063c938c56ae0cee82eb27c27cc625c2ca116a",
  )
}

///|
test "Bao 0.13.1 wire encodings for 5 bytes" {
  check_wire(
    5, "753b4761f58e21e3432c491590421fe8dc883876a6cd3930ef39802d98e52754", "ab96222bcdacbbbe4f48daa368ae987364d7caf7184895aefed42e24dccb98c5",
    "7670a5a683b5119971841294a5291a339464be45d612a0e0e083dc6b09de86f3",
  )
}

///|
test "Bao 0.13.1 wire encodings for 63 bytes" {
  check_wire(
    63, "d0a922b85638f0b70afeb4ff86e17b388556b3522dc47b339d3f1f38a4c3b928", "2f038c2fe6b6d90595adb5de4555e322a12b4a051684b69f2901be93aaf32722",
    "95977eeb4e0abbee16a8e16d825d18a5cdcf4cb0b8747282503486559aebe6db",
  )
}

///|
test "Bao 0.13.1 wire encodings for 64 bytes" {
  check_wire(
    64, "545ba96e09b19cf7684f429d6846c455fee6582a69ef6ece73978ff0ba2731bf", "7f4d60075eb0cdaa71fbe524f23e894cb93dbac8a8563cf9b11f2d1f86d0099b",
    "97bfdbb3a068069557128c8746b8d922d6da8b2c43a547a15f65bc74db91176e",
  )
}

///|
test "Bao 0.13.1 wire encodings for 65 bytes" {
  check_wire(
    65, "6e986ef08ab6b53777aa1c3db44a131bb1ed480af9d1116b1aa1bb06a1128cff", "08eb57207a80913677db949d174050aaa727dc3bbd4d4ec5334f6172ec2e1dca",
    "6b3d4d082c3101c33469c64def29f366cd5256a3ca3d6e98c6153eb0c2dcb1c5",
  )
}

///|
test "Bao 0.13.1 wire encodings for 127 bytes" {
  check_wire(
    127, "f5d29c3af96d8b0445d8f72c34aa709bb99fd1a862cc4d157d21289ac3d1e176", "e6d915214282bd3c7533fed05183d372e66002d4c24a4e3363625fadcdb606f8",
    "2e3407107be95e5dde1c3b3c988889a1bfe62b2f6709449461c5872410c86304",
  )
}

///|
test "Bao 0.13.1 wire encodings for 128 bytes" {
  check_wire(
    128, "43ecfa38d1d7205ea576dcfa473702ef044d561773e9b12015ec97c4a129493a", "3db283e5d489d3e04bd20de2d9ee98ad0ae364674df62878bd243a47c38fa25e",
    "2f7bd91a657a1afd8d89d05995cf8ea70aa71165cf805cc6c69b623f44fbc9f8",
  )
}

///|
test "Bao 0.13.1 wire encodings for 129 bytes" {
  check_wire(
    129, "116080a8d283764bc51d0d2d4a4509ea743b7b0f3e20b1b4d6d7989e9f9c7148", "c0d61401cf110b9ef2de91fcbe0331272852e20c105f6697c9667fadae05564b",
    "435cfeb916354af4395c2c53909ff0e76135a6d5bb9a6c0388b90c23b033cf80",
  )
}

///|
test "Bao 0.13.1 wire encodings for 959 bytes" {
  check_wire(
    959, "88dcbf997e39f4e8d92e87c7750410be49308f65f385bb9d1b4f89fd704225d0", "f3bef5d5ff47ebdf938014c4df2111192f6f7a1b362bfd6c3c544979db07c088",
    "ff7224f5e6427dffd0497adf1108a6afb3e522f40cdd61fa1e354b014010e5b2",
  )
}

///|
test "Bao 0.13.1 wire encodings for 960 bytes" {
  check_wire(
    960, "b2aa75ae028dd040874c70d1f003758ac1692d50fcb71aac36b373e5df3f0c7e", "92b403b3f8cdbf2b76af3021a79b084aab3e43f53e82f0d359218e445fdd8996",
    "cdeab5ea0069c9f7a35c36602f0adb899817521ff5865702fa1cb31544e78e3a",
  )
}

///|
test "Bao 0.13.1 wire encodings for 961 bytes" {
  check_wire(
    961, "8b2145af511d313cdf3bdf23a5d641dc8890f6104cc682ba6a67aab4c89b3109", "cfe3ba1e39df2d6ff385ee8d29dae5b8e4a4589f844a33e8eaeffbe520f0cc82",
    "4338bf50f3a111dd11942a1a311cd1988e2e25534f1b826e6e9374f0e4e03799",
  )
}

///|
test "Bao 0.13.1 wire encodings for 1023 bytes" {
  check_wire(
    1023, "3494db89b80b7b6be915968a200f3ac3c2933b7444e5a4a5b86a45100f33ac90", "e8bc31362d358b18c7f9215ee7e17a9119ac25583920575461f575bcf2506bb5",
    "044eb61340254eec36c5e66bf8fed9275fef9ad1894f8ae55221a98d5e25e255",
  )
}

///|
test "Bao 0.13.1 wire encodings for 1024 bytes" {
  check_wire(
    1024, "5617b28a4f0b1fd4ee8662c01afe6d533bd00e28643ee56af42b51a9f9604f13", "5c2b076f87dba398393678ee2cc77a180c4c59191fd69c86a92f6bdd565d369d",
    "d27e778a2b838caf6be23c7528e6f1f7beb6bff048f9cf9a8fdb2767c74215b3",
  )
}

///|
test "Bao 0.13.1 wire encodings for 1025 bytes" {
  check_wire(
    1025, "80b09530787e98137a247657dd44cb52130e14ac7a01dad9339e6cec385d0c84", "9a754b15f928f14d3bdc2daad6ec05e3a2472448c6edac9f494e09d07a37aace",
    "b62a107f688d35467bcba717aea639493cb6e7752208bc5303b6314de81dfd43",
  )
}

///|
test "Bao 0.13.1 wire encodings for 1087 bytes" {
  check_wire(
    1087, "b1a02383a0d34e06f184c8eff506b0900ef26ca8eade34c0ed23a324b0e1d9af", "d3fe4584dd8f93fce58e9f381de712595af7446c5231dc3ba04e4467a859dcb5",
    "137abd3c4d806afd44876f1d6d752af064747b09e5cc5e7660441a48c4b1361a",
  )
}

///|
test "Bao 0.13.1 wire encodings for 1088 bytes" {
  check_wire(
    1088, "dd3be1dcf4f83b51b28a4d47324a6904d44119a934c847ca982d4814b688b24d", "fe4fe5aa613a7ad16c0b85ec9396b14a9f4d60730952c33b261868e42b30054f",
    "69e3948f383a386d1266d4c26ddf6bbf59a85c9ee117a1de177e15d5dc2da912",
  )
}

///|
test "Bao 0.13.1 wire encodings for 1089 bytes" {
  check_wire(
    1089, "c5a630fda9ec3b86c167d49d623cb308cdb82db760dd9e55be39dba31673e99a", "0d5c27944eb9050d8181f4922aa8823a1eb759f4aba8d9884ddc987b596e4f76",
    "00ebe2ce14ac1a8a6284c57edd513dc1cc54eb9a2b1472e53ab47de4c34dce1f",
  )
}

///|
test "Bao 0.13.1 wire encodings for 2047 bytes" {
  check_wire(
    2047, "d6b90c38f770e98afc0a4acc3db36ab51cf4cbca8d7c7f814f14a0ce5459ae4d", "ef4aa079db35faf75b6b8cc79243ebc1f7c5ae74c6de2d52ec5bf93a652a0976",
    "66bd061e06a56408e43d5ffdfb6df13570ad7eaef35e2b0a99bb705dc74d6a91",
  )
}

///|
test "Bao 0.13.1 wire encodings for 2048 bytes" {
  check_wire(
    2048, "37480b963dd8225acce280372036c8f34ee0a8bc3526e5dc4a1204fea8944e75", "6cc58cfd0e103eb2a9bf74e6a92ba7350fdae4c8ec1c7cc69249b406bcb32a02",
    "4a849aaa43fa9dc2debd1b52fcca21b95cf087a80c4bfe487df28298d663c16d",
  )
}

///|
test "Bao 0.13.1 wire encodings for 2049 bytes" {
  check_wire(
    2049, "2e318e27e1821fcc84378dce26a48629930cbf5c844fa69a7c7fff3303c7a453", "751aeb886716811400c068518d3bae68db99bb32bf15b9b79b8922b8bfb40bc9",
    "8f250cccc4538bb6311daf092ba5e070f9c0838499773649b5f53a9ae1136ee4",
  )
}

///|
test "Bao 0.13.1 wire encodings for 3071 bytes" {
  check_wire(
    3071, "d713dacb47357663504a3735593751bbc708bde399a807396fd2b9a870dce877", "8d1eaa99b607829f0776b4e98db0c64cc77ddfea5f6a9e1220ba4922e619600d",
    "43da1a9bd157f4337df3d46b24a648badde7fc0b1a97f4e19b3842cfba6c6f6a",
  )
}

///|
test "Bao 0.13.1 wire encodings for 3072 bytes" {
  check_wire(
    3072, "f043b933aab96423bda73dac75a0d2d83512de2ca3c51a5759676be6e166cfb2", "ff44cb3b70dda308d059c6ea013cb01e73b422b5d94997d26c1fd14c55c0ad3c",
    "5e4c67915cb2c3ef987dbd5d1830a6c85dbb94c29a673ce01dbd37c0f268bf1c",
  )
}

///|
test "Bao 0.13.1 wire encodings for 3073 bytes" {
  check_wire(
    3073, "5b24386cd1bc0c3d9c022959b16ebb61f5b9fcca0badc31cfc33a13efc3d7fcd", "7699cc2c4558aa082f4fe7e58c7ac76ca5ac69d599d1da9a5c380ddb1f449002",
    "fd783a995220ba821f04d9a546b2db15add641f310120b5aaf7fbf157ccae72c",
  )
}

///|
test "Bao 0.13.1 wire encodings for 4095 bytes" {
  check_wire(
    4095, "a09923f7653c951941ef91442d746a040d577e6eec46a5cf444f389742f0b184", "6adf98286e5d6770d80bc37767612054d1b5caa2c530c64b59dfb4365a23a466",
    "b779846a33d494eb5f46240dba25f20e80d1f5b5bf73d05413cb5d74200d506f",
  )
}

///|
test "Bao 0.13.1 wire encodings for 4096 bytes" {
  check_wire(
    4096, "225383c991966ac701bb465342a6dbaf673ba2087f68079b8d7258264d731be1", "eb56e1beb6d7ae601b44e3dc9a30229d958ffe27cab358173d7b9a9090a69feb",
    "1b1a4d3a3af3c4368eb31094cc786abb4692f2ae2420ac177df957407a50e19b",
  )
}

///|
test "Bao 0.13.1 wire encodings for 4097 bytes" {
  check_wire(
    4097, "2fae0274cc627e8a31b710a95939252be15370b4069cd89ee6b7b5cd9a6ddf8d", "64b923d96d2cd3cc0d790a18ecc857796ea8b63bac3f999311ddb834609265ec",
    "523e545a144b8f29e42062614a0ac8123cb52ed819cba316e4214aa12fd82034",
  )
}

///|
test "Bao 0.13.1 wire encodings for 5120 bytes" {
  check_wire(
    5120, "6b27b110cf4c26a3fd3ae9655c1568cb81f7cab7ad5f64395031e5102c26561a", "b410a2679cbc23b0e90fb5d83c16508b43b784439e8ed68bbef58b426028f5bd",
    "2b8404e94d987341add2c17f51c8572ade02540fb5d9d9747c7717ed937bc9d0",
  )
}

///|
test "Bao 0.13.1 wire encodings for 6144 bytes" {
  check_wire(
    6144, "47d17d4039ad249df3e630835fc85915e143e0f7cf4df62a073af642dffb84bc", "67bcd8bdc841e186c891740976bd91b63f7cae15d7640a0af2183602613614dd",
    "9d7004dee7625c60de2d32af13010c1279f95e81f3e11022997a4c512955bc40",
  )
}

///|
test "Bao 0.13.1 wire encodings for 7168 bytes" {
  check_wire(
    7168, "f657b316bf155faf3f9c2b1737b91cc5578c06054207320a3e50d7bdce1f8b3f", "e512dfc2138b16679a828969d1cde889760d11bff7fad1d5acfa91297c569b4b",
    "26555b9016249d8d0070625a6783c88616c5c904afe6dcb51a28c4f679e6c53c",
  )
}

///|
test "Bao 0.13.1 wire encodings for 8191 bytes" {
  check_wire(
    8191, "671aeac031475151af85cfe2eba5f77568f4a309a5059b5f08fc9c3d147ac903", "5c8d584602ec35b8844b144d159f84aefa9d02b6ef7bf77b088f24e4e166184f",
    "7fba4573b734bf0169fb2d2765b2cbda5d1545bff97559cb90ea5cb883f18084",
  )
}

///|
test "Bao 0.13.1 wire encodings for 8192 bytes" {
  check_wire(
    8192, "674e3fcad0ac4a12f972465fd33d824c87a645ebf52fcef1aa0d84c860fc57a4", "cbeff8ac13a51e389f2d718d32b9c90cae3f078d1c656f511847b19397cc0496",
    "90e1f4d7607004a83c3a859aeec01f2531fd30b51b7950c0a35b67ffaf1ec953",
  )
}

///|
test "Bao 0.13.1 wire encodings for 8193 bytes" {
  check_wire(
    8193, "be4e9611544b1dabb401f98920e50e377959c5873ca154d11a7787c77af9f7fe", "ef954c6591fa4b195f7629a30feb2948b096d4bbdab5047034f51ead5541be85",
    "28990cda167fe010b88ab1e7bd88b0dd7b0ef248d3b16d780b32b101495eba2c",
  )
}

///|
test "Bao 0.13.1 wire encodings for 13313 bytes" {
  check_wire(
    13313, "eb39abef459692e552b52d306525e2062a61357796029e4c8cbfc433cef1ec37", "21dfa1658027362d18283bed96cb5524394ff744a21efbda02bb0b275add71d9",
    "2a78fa098971fe9c67b5ec9d4c5d8270d4475ffd115a700535161fa6ebdafdb4",
  )
}

///|
test "Bao 0.13.1 wire encodings for 16385 bytes" {
  check_wire(
    16385, "143fa813c1c559cdb46aa61dc1e1838cff7b804e0ea854cfd76745b2a438270d", "7afd8e11a51fca5ef17f674e3720609b7200244c3ba521babd24f85d40a00998",
    "9aa1eafa38145d9107f2d1d89f1e1d222ae7663485984a6bc2d90f684a16891e",
  )
}
