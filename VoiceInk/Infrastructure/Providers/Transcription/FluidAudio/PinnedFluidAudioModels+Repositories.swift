import FluidAudio

// The pins for the FluidAudio models other than Parakeet V3 and Silero VAD. Each file list is every file FluidAudio
// downloads at the pinned commit for the variant VoiceInk uses. To update a pin, see "Updating pinned dependencies" in
// BUILDING.md.
extension PinnedFluidAudioModels {
    static let parakeetV2 = PinnedModelRepository(
        displayName: "Parakeet V2",
        remotePath: "FluidInference/parakeet-tdt-0.6b-v2-coreml",
        revision: "ee09c569f73759e6d44c9bd16766f477b2b36d39",
        files: [
            PinnedModelFile(path: "Decoder.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "46de1a6fe2e49d19a2125bc91acf020df7f2aea84ba821532aade8427a440b05"),
            PinnedModelFile(path: "Decoder.mlmodelc/coremldata.bin", size: 554, sha256: "d200ca07694a347f6d02a3886a062ae839831e094e443222f2e48a14945966a8"),
            PinnedModelFile(path: "Decoder.mlmodelc/metadata.json", size: 3_427, sha256: "90a279b822496316458febc0ce761ab05954fadd9d66aa97bea077a35fc8f2b2"),
            PinnedModelFile(path: "Decoder.mlmodelc/model.mil", size: 13_106, sha256: "7b95a5a6b672c652000348a67b6d4d92bb8e176b978c6666fe73c28a4d7ec579"),
            PinnedModelFile(path: "Decoder.mlmodelc/weights/weight.bin", size: 14_429_952, sha256: "27d26890221d82322c1092fd99d7b40578e435d5cf4b83c887c42603caf97aba"),
            PinnedModelFile(path: "Encoder.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "42e638870d73f26b332918a3496ce36793fbb413a81cbd3d16ba01328637a105"),
            PinnedModelFile(path: "Encoder.mlmodelc/coremldata.bin", size: 485, sha256: "4def7aa848599ad0e17a8b9a982edcdbf33cf92e1f4b798de32e2ca0bc74b030"),
            PinnedModelFile(path: "Encoder.mlmodelc/metadata.json", size: 2_926, sha256: "58222fbc48c13c49d9715567803cd50cb9c23e4360462e0f8ffcea59a2c73c63"),
            PinnedModelFile(path: "Encoder.mlmodelc/model.mil", size: 959_769, sha256: "ed7b19156ca29fa7dfd6891deb9fda4b0e8893f68597c985d135736546a43808"),
            PinnedModelFile(path: "Encoder.mlmodelc/weights/weight.bin", size: 445_187_200, sha256: "4adc7ad44f9d05e1bffeb2b06d3bb02861a5c7602dff63a6b494aed3bf8a6c3e"),
            PinnedModelFile(path: "JointDecision.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "f1183ba213bb94a918c8d2cad19ab045320618f97f6ca662245b3936d7b090f7"),
            PinnedModelFile(path: "JointDecision.mlmodelc/coremldata.bin", size: 534, sha256: "e2c6752f1c8cf2d3f6f26ec93195c9bfa759ad59edf9f806696a138154f96f11"),
            PinnedModelFile(path: "JointDecision.mlmodelc/metadata.json", size: 2_936, sha256: "ba8d309417b9acd4a175fdb15687de6a941db2f5b06666a60e7cf3cc8e2d3c3c"),
            PinnedModelFile(path: "JointDecision.mlmodelc/model.mil", size: 9_722, sha256: "93bf82042235127cb81ab537dcae47a1c2e7e242ce4ffdaf772981b45eedc4f0"),
            PinnedModelFile(path: "JointDecision.mlmodelc/weights/weight.bin", size: 3_453_388, sha256: "ca22a65903a05e64137677da608077578a8606090a598abf4875fa6199aaa19d"),
            PinnedModelFile(path: "Preprocessor.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "03ab3c1327a054c54c07a40325db967ec574f2c91dcc8192bfa44aa561bcf2d8"),
            PinnedModelFile(path: "Preprocessor.mlmodelc/coremldata.bin", size: 494, sha256: "d88ea1fc349459c9e100d6a96688c5b29a1f0d865f544be103001724b986b6d6"),
            PinnedModelFile(path: "Preprocessor.mlmodelc/metadata.json", size: 2_974, sha256: "fb16c581ff5e1b962e7cb2181ed892cd32f9f84c12b6e80ff3e089f28e35bcbb"),
            PinnedModelFile(path: "Preprocessor.mlmodelc/model.mil", size: 27_166, sha256: "3e06d16fd061294c8a75be68c43a3b1ed1f593d4a9c35249e9cdbccadc59721e"),
            PinnedModelFile(path: "Preprocessor.mlmodelc/weights/weight.bin", size: 298_880, sha256: "a5f7df6c7f47147ae9486fe18cc7792f9a44d093ec3c6a11e91ef2dc363c48dc"),
            PinnedModelFile(path: "config.json", size: 3, sha256: "ca3d163bab055381827226140568f3bef7eaac187cebd76878e0b63e9e442356"),
            PinnedModelFile(path: "parakeet_vocab.json", size: 18_762, sha256: "57019fe3c745772ca83a1b048a4bb951cd51329504ea33d4d83316b96e279a97"),
        ]
    )

    static let parakeetUltra = PinnedModelRepository(
        displayName: "Parakeet Ultra",
        remotePath: "FluidInference/parakeet-ultra-coreml",
        revision: "95eaa59a39d4394f047a4dc5cce480388a60d1b6",
        files: [
            PinnedModelFile(path: "Decoder.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "fe92b6cfaa012abd5248c0bc877832f19807015abffc60d87b8ccc8ccb48b3b5"),
            PinnedModelFile(path: "Decoder.mlmodelc/coremldata.bin", size: 560, sha256: "3b06e66768f0df7e21795f50e2b29300e33eeb1a2579dc42c695279c2d308497"),
            PinnedModelFile(path: "Decoder.mlmodelc/model.mil", size: 13_110, sha256: "956f600207f88396017ca5c96cfa3acd5bfee60835a5b44b762e033a8fb28955"),
            PinnedModelFile(path: "Decoder.mlmodelc/weights/weight.bin", size: 23_604_992, sha256: "02a0d219f281b9665bc10c8768649403b2eebbbf4b44c627041d948e0de11bb4"),
            PinnedModelFile(path: "Encoder.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "d87101d824d6723cf95304da33755c3c60e762663b9ef2b0c4bd0aa166a09a0d"),
            PinnedModelFile(path: "Encoder.mlmodelc/coremldata.bin", size: 514, sha256: "397a84a4062f563cbc5f56077c674f09a61d85be5090f61d2f1932afb92ac0fe"),
            PinnedModelFile(path: "Encoder.mlmodelc/model.mil", size: 1_002_653, sha256: "f5d601568a4171d99a314c0fe3f6bc67715da2623732a3fb566e050ea83e5848"),
            PinnedModelFile(path: "Encoder.mlmodelc/weights/weight.bin", size: 594_211_328, sha256: "315ba01f33cadbf601d43ac7f5c86208b7aa75fdaa34705c9869d5abe3521c9b"),
            PinnedModelFile(path: "JointDecisionv3.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "68d38ca646aebafa7a9329e2efda50f5767c49e89fdb5f77f212072bb66f97c4"),
            PinnedModelFile(path: "JointDecisionv3.mlmodelc/coremldata.bin", size: 592, sha256: "5e3af5a4ce686f6c237cadbd9284e10d333bc0e1546633cd0e430e6194044bc4"),
            PinnedModelFile(path: "JointDecisionv3.mlmodelc/model.mil", size: 11_777, sha256: "791b3c3cf3eb2079c84623fc880f6bba008d1366e5f8b03e9a8ed8bd4d7194a0"),
            PinnedModelFile(path: "JointDecisionv3.mlmodelc/weights/weight.bin", size: 12_642_764, sha256: "3f310b85b82341c53ec383025ab094a4e462ee1c592e1ad7c6bfe39cff66ca25"),
            PinnedModelFile(path: "Preprocessor.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "c9beeb989c8d66f8be11df59bc6df277ec76cee404f6865b46243835ef562f6d"),
            PinnedModelFile(path: "Preprocessor.mlmodelc/coremldata.bin", size: 486, sha256: "dbde3f2300842c1fd51ef3ff948a0bcffe65ffd2dca10707f2509f32c1d65b1d"),
            PinnedModelFile(path: "Preprocessor.mlmodelc/metadata.json", size: 2_841, sha256: "2a98699e22d279dd37fa1d238aeb1c6db1df0d6fad687775324157689d8f3acf"),
            PinnedModelFile(path: "Preprocessor.mlmodelc/model.mil", size: 28_181, sha256: "4b8518a956450fec57f06c2a21bdffc26973f7f1fa6842fb38fe917f896b6b93"),
            PinnedModelFile(path: "Preprocessor.mlmodelc/weights/weight.bin", size: 491_072, sha256: "129b76e3aeafa8afa3ea76d995b964b145fe83700d579f6ff42c4c38fa0968ea"),
            PinnedModelFile(path: "config.json", size: 414, sha256: "965c69bf500c7be18958df6438dc1ba897721690ae412937ca7c91e28cec1870"),
            PinnedModelFile(path: "parakeet_v3_vocab.json", size: 151_122, sha256: "7ec60e05f1b24480736ec0eed40900f4626bce1fa9a60fd700ec7e2a59198735"),
            PinnedModelFile(path: "parakeet_vocab.json", size: 151_122, sha256: "7ec60e05f1b24480736ec0eed40900f4626bce1fa9a60fd700ec7e2a59198735"),
        ]
    )

    /// The int8 offline encoder and the int8 70_7_7 streaming encoder, the two `FluidAudioModelManager` downloads.
    static let parakeetUnified = PinnedModelRepository(
        displayName: "Parakeet Unified",
        remotePath: "FluidInference/parakeet-unified-en-0.6b-coreml",
        revision: "d32e972dd4315f1dc3f6be28fb2aab0ab3e80358",
        files: [
            PinnedModelFile(path: "config.json", size: 1_355, sha256: "6cbe6c76445410c5c6debf3d44c8c3b75e9966bf09bba5cd138c2378c62120f6"),
            PinnedModelFile(path: "metadata.json", size: 1_046, sha256: "2b26a96b76fe1f7a04d3e867f50c75d6ce5dd1650d0dbcd4c35b591b22305f0e"),
            PinnedModelFile(path: "parakeet_unified_decoder.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "9ae70f6559989f88b856b326e59315798f9f0d08207a19fcc2dd3287a30088a5"),
            PinnedModelFile(path: "parakeet_unified_decoder.mlmodelc/coremldata.bin", size: 560, sha256: "ce99c4488840fc463d59f8d4d6d2a9e8ceae8138ead51e3c265dde4d2ba4a0e9"),
            PinnedModelFile(path: "parakeet_unified_decoder.mlmodelc/model.mil", size: 13_102, sha256: "6e60965b89c93943aa2be2d991c2461108145851fde05e1d048223a32d4cb20d"),
            PinnedModelFile(path: "parakeet_unified_decoder.mlmodelc/weights/weight.bin", size: 14_429_952, sha256: "96f990461a5986d5e7309ad1a0f36084fbf0f4b28aec35948f8b8d0dcbf8599e"),
            PinnedModelFile(path: "parakeet_unified_encoder_int8.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "57e116a9d5765e39c0cdf754137ab744ddae34d9c6d68a5fdcad6600ae3a7b6b"),
            PinnedModelFile(path: "parakeet_unified_encoder_int8.mlmodelc/coremldata.bin", size: 492, sha256: "54f533d30343d5e62b324a0691e4c262a6768b07b6e88e7aa14c617a2baba8a3"),
            PinnedModelFile(path: "parakeet_unified_encoder_int8.mlmodelc/model.mil", size: 1_110_902, sha256: "c1c5d71c6cbf4d35bba08458746bde3640da7b1b444e1229a269393a58222c10"),
            PinnedModelFile(path: "parakeet_unified_encoder_int8.mlmodelc/weights/weight.bin", size: 595_051_904, sha256: "f984b81590a4deae041ae20fbab8981c2d2a5b528b2ac81fae81c432633535c6"),
            PinnedModelFile(path: "parakeet_unified_encoder_streaming_70_7_7_int8.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "2e1831ca50902be65664ab7dd1182f0d096eaef387e424b135f8cf896ffcec2e"),
            PinnedModelFile(path: "parakeet_unified_encoder_streaming_70_7_7_int8.mlmodelc/coremldata.bin", size: 513, sha256: "5f174a7cf6b1a9dd77fb479194f8a286e99d4375b67a86ffc66a42fb36e4d0dc"),
            PinnedModelFile(path: "parakeet_unified_encoder_streaming_70_7_7_int8.mlmodelc/model.mil", size: 935_329, sha256: "ce508730f3ea72cc8459ac491a8afd3477cee7f88b13d2eb5628ea60eef94f22"),
            PinnedModelFile(path: "parakeet_unified_encoder_streaming_70_7_7_int8.mlmodelc/weights/weight.bin", size: 589_979_840, sha256: "f145c8da6226eb2ad1c312d1a44c7757c97b0b941c73725b36b28ff17d12285b"),
            PinnedModelFile(path: "parakeet_unified_joint_decision_single_step.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "163877ad14af97ec4107cd854fd1c6d336ee5d40ad25a657cc764fb763f452f5"),
            PinnedModelFile(path: "parakeet_unified_joint_decision_single_step.mlmodelc/coremldata.bin", size: 556, sha256: "68a081570a48b52ec9379e153bd56748a5408a50be16767601563f231eaeff03"),
            PinnedModelFile(path: "parakeet_unified_joint_decision_single_step.mlmodelc/model.mil", size: 9_611, sha256: "03c21096090bcd0b71c896c5ae0eb815db31a91c6676f572a7868eee4299abe3"),
            PinnedModelFile(path: "parakeet_unified_joint_decision_single_step.mlmodelc/weights/weight.bin", size: 3_446_978, sha256: "06831afa6d1beb0c0b10350ebf7886bc37638e951d14e738d7e06fbd2a05012f"),
            PinnedModelFile(path: "vocab.json", size: 15_088, sha256: "e1a7bff4f5df133c0f4ad47b8e43c96f6bf1865d99126a4c4725ef51d0108bec"),
        ]
    )

    /// Paths are relative to the variant folder FluidAudio installs, `<language>/1120ms`. FluidAudio downloads the
    /// repository's `<language>/1120ms` folder without its `.mlpackage` sources and its single `encoder.mlmodelc`, then
    /// moves `encoder-v2/1120ms/encoder_v2.mlmodelc` into the variant folder. Once `metadata.json` is on disk,
    /// FluidAudio skips the variant files but still downloads, and resumes, the encoder.
    static let nemotronLatin = PinnedModelRepository(
        displayName: "Nemotron Latin",
        remotePath: "FluidInference/Nemotron-3.5-ASR-Streaming-Multilingual-0.6b-CoreML",
        revision: "a70b9d1c33594f1f4cf3f4eca9b4a0a8f44a9f59",
        files: [
            PinnedModelFile(path: "decoder.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "01fc1bb4684980fc85c4930db3ed32f95a226a5ec4fa64d23506600cb9fecd44"),
            PinnedModelFile(path: "decoder.mlmodelc/coremldata.bin", size: 433, sha256: "6b080ee69b1d930d18a8aac06527cd7a8e1aa767741f4a8a2fb645fd902954d2"),
            PinnedModelFile(path: "decoder.mlmodelc/model.mil", size: 11_739, sha256: "1b64970c51b2509937d61816d5c647ec707f2e2d4a2d398f5819e31a325fa0f0"),
            PinnedModelFile(path: "decoder.mlmodelc/weights/weight.bin", size: 16_739_072, sha256: "923df635dad8f9688d46afdf1689c0913cc977f9944db30e35a78e5b41799903"),
            PinnedModelFile(path: "decoder_joint.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "0908aa04510db0fde1188519ae0a067789a7826613e8f96c47832ded7d0de131"),
            PinnedModelFile(path: "decoder_joint.mlmodelc/coremldata.bin", size: 454, sha256: "468b807cf84fff48e2647a842a52b98e78048d1c10847d4cfb4e87e32cd733f7"),
            PinnedModelFile(path: "decoder_joint.mlmodelc/model.mil", size: 15_791, sha256: "f77316ac52546c2cdd96aa56d53c51723ea09e4bc366467451bd62c78e7e48d5"),
            PinnedModelFile(path: "decoder_joint.mlmodelc/weights/weight.bin", size: 22_498_714, sha256: "5792bda2b88daae2ccb66689069da286e801f7bd168a95aa430590efa93e8e04"),
            PinnedModelFile(path: "encoder_v2.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "5488ed81fa1e370dd5411218d9b0e0562d01ca33c45b9ea1935bab6c8e8dc943"),
            PinnedModelFile(path: "encoder_v2.mlmodelc/coremldata.bin", size: 572, sha256: "93d7f1b6412b965b379f3359e38f9c4330099b5b41f9d30b85bf7286b098a78d"),
            PinnedModelFile(path: "encoder_v2.mlmodelc/model.mil", size: 1_006_474, sha256: "c292d3e125751aa8cef27b59f9820a0f2209d1520d5f5eefd1ee1952fd377098"),
            PinnedModelFile(path: "encoder_v2.mlmodelc/weights/weight.bin", size: 564_646_848, sha256: "e3dbd37659c7ef51d2dc691afac42fbdd1f04998fa62816ff0f2eebec5cc3d01"),
            PinnedModelFile(path: "joint.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "0a9f038a2a7406a4586350cc19f2dbc373c7d8a4e2cc1b58235521e76d971cfe"),
            PinnedModelFile(path: "joint.mlmodelc/coremldata.bin", size: 341, sha256: "0118b671fdf025798c1bc9dd8af07ebaace0e7d79a8bb99be444062a3b711ccc"),
            PinnedModelFile(path: "joint.mlmodelc/model.mil", size: 5_065, sha256: "ab666e63d7bfc7d5641e387b80eb19ca3b97d9d790dc05b1aa1a8fdc8f1ca1a4"),
            PinnedModelFile(path: "joint.mlmodelc/weights/weight.bin", size: 5_759_706, sha256: "66b9d7405fad48fdd8413a7275c04d44933cb9beb80d318c158f80e52ff43fba"),
            PinnedModelFile(path: "metadata.json", size: 3_063, sha256: "bac793dab7167a8d5a6ea2d8a2bfe81066d6ae4759bd429128723926b7b21b24"),
            PinnedModelFile(path: "preprocessor.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "265c27d899f10ef55d65912885b59e3420ba752d15009a925a1167db666792da"),
            PinnedModelFile(path: "preprocessor.mlmodelc/coremldata.bin", size: 371, sha256: "622d8b08608509dc4753828f396466c04b43e9fdc354173ba1e2a7969df1a583"),
            PinnedModelFile(path: "preprocessor.mlmodelc/model.mil", size: 18_449, sha256: "12637d7ddfabea2d58e6b7986699c1be7fe970dc589eeac52fcb9ad25ae06ec9"),
            PinnedModelFile(path: "preprocessor.mlmodelc/weights/weight.bin", size: 592_384, sha256: "297514e2b211d14b0e53cb97193d679bb89ead98d28e578f3f1d049ddbcc36b3"),
            PinnedModelFile(path: "tokenizer.json", size: 47_848, sha256: "6ab62f1a8c2352b0a8359e2f749eff49ea108e02fddb2606fc673678e6ffde06"),
        ],
        skipsDownloadWhenPresent: ModelNames.NemotronMultilingualStreaming.metadata,
        downloadedSeparately: ModelNames.NemotronMultilingualStreaming.encoderV2File + "/"
    )

    /// Same layout as `nemotronLatin`, from the `multilingual/1120ms` folder of the same commit.
    static let nemotronMultilingual = PinnedModelRepository(
        displayName: "Nemotron Multilingual",
        remotePath: "FluidInference/Nemotron-3.5-ASR-Streaming-Multilingual-0.6b-CoreML",
        revision: "a70b9d1c33594f1f4cf3f4eca9b4a0a8f44a9f59",
        files: [
            PinnedModelFile(path: "decoder.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "fdb14a08e42b4806a2d1505501586be71e4f04ca9256c719544fd7ed6937e509"),
            PinnedModelFile(path: "decoder.mlmodelc/coremldata.bin", size: 433, sha256: "6d13f9f434a2485bf9bac16e353f0c2ea850ec5a98e44effc33bfe17da8559d5"),
            PinnedModelFile(path: "decoder.mlmodelc/model.mil", size: 11_743, sha256: "f3ed3e9cac9b70e1b00df48b53868dbd3c4dd8cf158af79ded0d05a96e0bf5dc"),
            PinnedModelFile(path: "decoder.mlmodelc/weights/weight.bin", size: 29_870_592, sha256: "dcdeccd4ccf46e2675224f9f030d46c1a89e2bda4abb316e901e1a21f1597f8f"),
            PinnedModelFile(path: "decoder_joint.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "8a8e98a54ed1f16c3d5125816a002b991e167d620beb8fcc557f26d9a1c092f8"),
            PinnedModelFile(path: "decoder_joint.mlmodelc/coremldata.bin", size: 454, sha256: "0cf3b4fe7bc448f822058c9de3e9fdc72f6277fb72f77836535c829ae3058d0a"),
            PinnedModelFile(path: "decoder_joint.mlmodelc/model.mil", size: 15_801, sha256: "62144df8c1928d571c1df508a576f2d574a6bd6b1f2dba7f3f15cf9605805d6a"),
            PinnedModelFile(path: "decoder_joint.mlmodelc/weights/weight.bin", size: 48_782_272, sha256: "01f21eb747fbc53bd0ed7efebea1bf0aa655ebf2816f21d0bb6554c9b7fcfc0b"),
            PinnedModelFile(path: "encoder_v2.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "5488ed81fa1e370dd5411218d9b0e0562d01ca33c45b9ea1935bab6c8e8dc943"),
            PinnedModelFile(path: "encoder_v2.mlmodelc/coremldata.bin", size: 572, sha256: "93d7f1b6412b965b379f3359e38f9c4330099b5b41f9d30b85bf7286b098a78d"),
            PinnedModelFile(path: "encoder_v2.mlmodelc/model.mil", size: 1_006_474, sha256: "c292d3e125751aa8cef27b59f9820a0f2209d1520d5f5eefd1ee1952fd377098"),
            PinnedModelFile(path: "encoder_v2.mlmodelc/weights/weight.bin", size: 564_646_848, sha256: "e3dbd37659c7ef51d2dc691afac42fbdd1f04998fa62816ff0f2eebec5cc3d01"),
            PinnedModelFile(path: "joint.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "a1a90a7d5f8b86f564a42ab45b42a43eb0bbce6682176916bd94591b28cca447"),
            PinnedModelFile(path: "joint.mlmodelc/coremldata.bin", size: 341, sha256: "15415f76583ac18c78be1a4192aad2023432acd9095baf4862b86e5122cf0958"),
            PinnedModelFile(path: "joint.mlmodelc/model.mil", size: 5_072, sha256: "521da827005ddcf3fbd439d12f85c34b1273642635b39a87bfbc931131cd3bf6"),
            PinnedModelFile(path: "joint.mlmodelc/weights/weight.bin", size: 18_911_744, sha256: "c0ef0a3a6598f962d2aad598dc6850e4428874033419817121e11f1fff4a9cfe"),
            PinnedModelFile(path: "metadata.json", size: 3_005, sha256: "c76ea7b1d9f0d32f872424bf6ba0cde46a9d05347e1b8595c09cef74180c5f8c"),
            PinnedModelFile(path: "preprocessor.mlmodelc/analytics/coremldata.bin", size: 243, sha256: "265c27d899f10ef55d65912885b59e3420ba752d15009a925a1167db666792da"),
            PinnedModelFile(path: "preprocessor.mlmodelc/coremldata.bin", size: 371, sha256: "3d1aa8c8e7e283e4944af4b0b701db760ed99ef14919d3f989c599b9f63335a2"),
            PinnedModelFile(path: "preprocessor.mlmodelc/model.mil", size: 18_449, sha256: "12637d7ddfabea2d58e6b7986699c1be7fe970dc589eeac52fcb9ad25ae06ec9"),
            PinnedModelFile(path: "preprocessor.mlmodelc/weights/weight.bin", size: 592_384, sha256: "297514e2b211d14b0e53cb97193d679bb89ead98d28e578f3f1d049ddbcc36b3"),
            PinnedModelFile(path: "tokenizer.json", size: 284_969, sha256: "fb70c8fcb6472cda2bdb799b156a8941e72762344a7c636d3b1275f1d53c4a6b"),
        ],
        skipsDownloadWhenPresent: ModelNames.NemotronMultilingualStreaming.metadata,
        downloadedSeparately: ModelNames.NemotronMultilingualStreaming.encoderV2File + "/"
    )
}
