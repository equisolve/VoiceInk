import FluidAudio
import Foundation
import XCTest

@testable import VoiceInk

/// Every FluidAudio model VoiceInk offers downloads from a fixed Hugging Face commit and is checked against
/// hard-coded SHA-256 values before it loads.
final class PinnedFluidAudioModelsTests: XCTestCase {
    private var temporaryDirectories: [URL] = []

    override func tearDownWithError() throws {
        for url in temporaryDirectories {
            try? FileManager.default.removeItem(at: url)
        }
        temporaryDirectories = []
    }

    // MARK: - Pin data

    func testEveryPinIsAFullCommitWithHashedFiles() {
        let commit = try! NSRegularExpression(pattern: "^[0-9a-f]{40}$")
        let digest = try! NSRegularExpression(pattern: "^[0-9a-f]{64}$")
        func matches(_ expression: NSRegularExpression, _ value: String) -> Bool {
            expression.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)) != nil
        }

        for repository in PinnedFluidAudioModels.all {
            XCTAssertTrue(matches(commit, repository.revision), "\(repository.displayName) revision")
            XCTAssertFalse(repository.files.isEmpty, repository.displayName)
            XCTAssertEqual(
                Set(repository.files.map(\.path)).count,
                repository.files.count,
                "\(repository.displayName) lists a path twice"
            )
            for file in repository.files {
                XCTAssertTrue(matches(digest, file.sha256), "\(repository.displayName) \(file.path)")
                XCTAssertGreaterThan(file.size, 0, "\(repository.displayName) \(file.path)")
                XCTAssertFalse(file.path.hasPrefix("/"), "\(repository.displayName) \(file.path)")
                XCTAssertFalse(file.path.split(separator: "/").contains(".."), "\(repository.displayName) \(file.path)")
            }
        }
    }

    func testPinsMatchFluidAudioRepositories() {
        XCTAssertEqual(PinnedFluidAudioModels.parakeetV2.remotePath, Repo.parakeetV2.remotePath)
        XCTAssertEqual(PinnedFluidAudioModels.parakeetV3.remotePath, Repo.parakeetV3.remotePath)
        XCTAssertEqual(PinnedFluidAudioModels.parakeetUltra.remotePath, Repo.parakeetUltra.remotePath)
        XCTAssertEqual(PinnedFluidAudioModels.parakeetUnified.remotePath, Repo.parakeetUnified.remotePath)
        XCTAssertEqual(PinnedFluidAudioModels.nemotronLatin.remotePath, Repo.nemotronMultilingual.remotePath)
        XCTAssertEqual(PinnedFluidAudioModels.nemotronMultilingual.remotePath, Repo.nemotronMultilingual.remotePath)
        XCTAssertEqual(PinnedFluidAudioModels.vad.remotePath, Repo.vad.remotePath)
    }

    /// FluidAudio takes one revision per repository, so the two Nemotron pins must name the same commit.
    func testPinsOfOneRepositoryNameOneCommit() {
        let revisions = Dictionary(grouping: PinnedFluidAudioModels.all, by: \.remotePath)
            .mapValues { Set($0.map(\.revision)) }
        for (remotePath, commits) in revisions {
            XCTAssertEqual(commits.count, 1, remotePath)
        }
    }

    func testRevisionPinsPointFluidAudioAtEveryPinnedCommit() {
        PinnedFluidAudioModels.installRevisionPins()
        for repository in PinnedFluidAudioModels.all {
            XCTAssertEqual(
                ModelRegistry.revisionOverrides[repository.remotePath],
                repository.revision,
                repository.displayName
            )
        }
    }

    // MARK: - Coverage

    func testEveryFluidAudioModelInTheCatalogIsPinned() {
        let names = TranscriptionModelRegistry.models.filter { $0.provider == .fluidAudio }.map(\.name)
        XCTAssertFalse(names.isEmpty)
        for name in names {
            XCTAssertNotNil(FluidAudioModelManager.pinnedRepository(forModelNamed: name), name)
        }
    }

    func testEachModelUsesItsOwnPin() {
        let expected: [String: PinnedModelRepository] = [
            "parakeet-tdt-0.6b-v2": PinnedFluidAudioModels.parakeetV2,
            "parakeet-tdt-0.6b-v3": PinnedFluidAudioModels.parakeetV3,
            "parakeet-ultra": PinnedFluidAudioModels.parakeetUltra,
            "parakeet-unified-0.6b": PinnedFluidAudioModels.parakeetUnified,
            "nemotron-latin-0.6b": PinnedFluidAudioModels.nemotronLatin,
            "nemotron-multilingual-0.6b": PinnedFluidAudioModels.nemotronMultilingual,
        ]
        for (name, repository) in expected {
            XCTAssertEqual(
                FluidAudioModelManager.pinnedRepository(forModelNamed: name)?.displayName,
                repository.displayName,
                name
            )
        }
        XCTAssertEqual(PinnedFluidAudioModels.repository(for: .v2)?.displayName, "Parakeet V2")
        XCTAssertEqual(PinnedFluidAudioModels.repository(for: .v3)?.displayName, "Parakeet V3")
        XCTAssertEqual(PinnedFluidAudioModels.repository(for: .ultra)?.displayName, "Parakeet Ultra")
    }

    /// Each pin lists the files FluidAudio loads for the variant VoiceInk uses. A pin for another variant would fail
    /// verification after every download.
    func testPinsListTheFilesFluidAudioLoads() {
        assertPin(
            PinnedFluidAudioModels.parakeetV2,
            covers: ModelNames.ASR.requiredModels.union([ModelNames.ASR.vocabularyFile])
        )
        assertPin(
            PinnedFluidAudioModels.parakeetV3,
            covers: ModelNames.ASR.requiredModelsV3(precision: .int8).union([ModelNames.ASR.vocabularyFile])
        )
        assertPin(
            PinnedFluidAudioModels.parakeetUltra,
            covers: ModelNames.ASR.requiredModelsV3().union([ModelNames.ASR.vocabularyFile])
        )
        assertPin(PinnedFluidAudioModels.parakeetUnified, covers: FluidAudioModelManager.parakeetUnifiedRequiredFiles)
        assertPin(PinnedFluidAudioModels.vad, covers: ModelNames.VAD.requiredModels)

        // VoiceInk's Nemotron tier gets encoder_v2 in place of the single encoder.
        XCTAssertTrue(
            ModelNames.NemotronMultilingualStreaming.encoderV2ChunkMs.contains(FluidAudioModelManager.nemotronChunkMs)
        )
        let nemotronFiles: Set<String> = [
            ModelNames.NemotronMultilingualStreaming.metadata,
            ModelNames.NemotronMultilingualStreaming.tokenizer,
            ModelNames.NemotronMultilingualStreaming.preprocessorFile,
            ModelNames.NemotronMultilingualStreaming.encoderV2File,
            ModelNames.NemotronMultilingualStreaming.decoderFile,
            ModelNames.NemotronMultilingualStreaming.jointFile,
        ]
        for repository in [PinnedFluidAudioModels.nemotronLatin, PinnedFluidAudioModels.nemotronMultilingual] {
            assertPin(repository, covers: nemotronFiles)
            XCTAssertFalse(
                repository.files.contains {
                    $0.path.hasPrefix(ModelNames.NemotronMultilingualStreaming.encoderFile + "/")
                },
                repository.displayName
            )
        }
    }

    private func assertPin(
        _ repository: PinnedModelRepository,
        covers names: Set<String>,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        for name in names {
            let covered = repository.files.contains { $0.path == name || $0.path.hasPrefix(name + "/") }
            XCTAssertTrue(covered, "\(repository.displayName) does not pin \(name)", file: file, line: line)
        }
    }

    /// `all` drives the revision pins FluidAudio downloads from, so a pin missing from it downloads from FluidAudio's
    /// default revision instead of the pinned commit.
    func testEveryPinInUseIsInAll() {
        let pinned = Set(PinnedFluidAudioModels.all.map(\.displayName))
        let names = TranscriptionModelRegistry.models.filter { $0.provider == .fluidAudio }.map(\.name)
        for name in names {
            let repository = FluidAudioModelManager.pinnedRepository(forModelNamed: name)
            XCTAssertTrue(pinned.contains(repository?.displayName ?? ""), name)
        }
        XCTAssertTrue(pinned.contains(PinnedFluidAudioModels.vad.displayName))
    }

    /// Each pin lists exactly the files FluidAudio downloads for the variant VoiceInk uses. A listed file that is never
    /// downloaded fails verification after every download. The file counts come from the Hugging Face file listings
    /// at the pinned commits; update them with the pins.
    func testPinsListOnlyTheFilesFluidAudioDownloads() {
        // FluidAudio also fetches the JSON files at the root of each repository or variant folder.
        let expected: [(PinnedModelRepository, Set<String>, Int)] = [
            (
                PinnedFluidAudioModels.parakeetV2,
                ModelNames.ASR.requiredModels.union([ModelNames.ASR.vocabularyFile, "config.json"]),
                22
            ),
            (
                PinnedFluidAudioModels.parakeetV3,
                ModelNames.ASR.requiredModelsV3(precision: .int8)
                    .union([ModelNames.ASR.vocabularyFile, "parakeet_v3_vocab.json", "config.json"]),
                23
            ),
            (
                PinnedFluidAudioModels.parakeetUltra,
                ModelNames.ASR.requiredModelsV3()
                    .union([ModelNames.ASR.vocabularyFile, "parakeet_v3_vocab.json", "config.json"]),
                20
            ),
            (
                PinnedFluidAudioModels.parakeetUnified,
                FluidAudioModelManager.parakeetUnifiedRequiredFiles.union(["config.json", "metadata.json", "vocab.json"]),
                19
            ),
            (PinnedFluidAudioModels.nemotronLatin, Self.nemotronTopLevelFiles, 22),
            (PinnedFluidAudioModels.nemotronMultilingual, Self.nemotronTopLevelFiles, 22),
            (PinnedFluidAudioModels.vad, ModelNames.VAD.requiredModels.union(["config.json"]), 6),
        ]
        let bundleFiles: Set<String> = [
            "analytics/coremldata.bin", "coremldata.bin", "metadata.json", "model.mil", "weights/weight.bin",
        ]
        for (repository, topLevel, count) in expected {
            XCTAssertEqual(repository.files.count, count, repository.displayName)
            let listedTopLevel = Set(repository.files.map { String($0.path.split(separator: "/")[0]) })
            XCTAssertEqual(listedTopLevel, topLevel, repository.displayName)
            for file in repository.files where file.path.contains(".mlmodelc/") {
                let inner = String(file.path.split(separator: "/", maxSplits: 1)[1])
                XCTAssertTrue(bundleFiles.contains(inner), "\(repository.displayName) \(file.path)")
            }
        }
    }

    /// FluidAudio downloads the variant folder without its single encoder and adds encoder_v2. It also downloads
    /// decoder_joint, which VoiceInk doesn't load.
    private static let nemotronTopLevelFiles: Set<String> = [
        ModelNames.NemotronMultilingualStreaming.metadata,
        ModelNames.NemotronMultilingualStreaming.tokenizer,
        ModelNames.NemotronMultilingualStreaming.preprocessorFile,
        ModelNames.NemotronMultilingualStreaming.encoderV2File,
        ModelNames.NemotronMultilingualStreaming.decoderFile,
        ModelNames.NemotronMultilingualStreaming.jointFile,
        "decoder_joint.mlmodelc",
    ]

    /// The Nemotron pins list the files of the 1120 ms tier. Another tier has other files and fails verification.
    func testNemotronUsesThePinnedTier() {
        XCTAssertEqual(FluidAudioModelManager.nemotronChunkMs, 1120)
        XCTAssertEqual(
            FluidAudioModelManager.nemotronCacheDirectory(for: "nemotron-latin-0.6b").lastPathComponent,
            "1120ms"
        )
    }

    // MARK: - Before a download

    func testVerifiedInstallIsKeptWithoutADownload() async throws {
        let (repository, directory) = try makeInstall()

        let isVerified = await PinnedFluidAudioModels.prepareForDownload(repository, at: directory)

        XCTAssertTrue(isVerified)
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.appendingPathComponent("model.bin").path))
    }

    /// The pinned commit's marker doesn't protect a changed file; only the hash check catches it.
    func testInstallWithAChangedFileIsRemovedBeforeADownload() async throws {
        let (repository, directory) = try makeInstall()
        try Data("tampered weights".utf8).write(to: directory.appendingPathComponent("model.bin"))
        try writeMarker(repository.revision, in: directory)

        let isVerified = await PinnedFluidAudioModels.prepareForDownload(repository, at: directory)

        XCTAssertFalse(isVerified)
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }

    func testIncompleteInstallFromAnotherCommitIsRemovedBeforeADownload() async throws {
        let (repository, directory) = try makeInstall()
        try FileManager.default.removeItem(at: directory.appendingPathComponent("model.bin"))
        try Data("encoder".utf8).write(to: directory.appendingPathComponent("encoder.bin"))
        try writeMarker("0000000000000000000000000000000000000000", in: directory)

        let isVerified = await PinnedFluidAudioModels.prepareForDownload(repository, at: directory)

        XCTAssertFalse(isVerified)
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }

    /// A folder without a marker was not started by a download of the pin, so FluidAudio would not resume it.
    func testIncompleteInstallWithoutAMarkerIsRemovedBeforeADownload() async throws {
        let (repository, directory) = try makeInstall()
        try FileManager.default.removeItem(at: directory.appendingPathComponent("model.bin"))
        try Data("encoder".utf8).write(to: directory.appendingPathComponent("encoder.bin"))

        let isVerified = await PinnedFluidAudioModels.prepareForDownload(repository, at: directory)

        XCTAssertFalse(isVerified)
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }

    func testInterruptedDownloadOfThePinIsKeptToResume() async throws {
        let (repository, directory) = try makeInstall()
        try FileManager.default.removeItem(at: directory.appendingPathComponent("model.bin"))
        try Data("partial".utf8).write(to: directory.appendingPathComponent("model.bin.partial"))
        try writeMarker(repository.revision, in: directory)

        let isVerified = await PinnedFluidAudioModels.prepareForDownload(repository, at: directory)

        XCTAssertFalse(isVerified)
        XCTAssertTrue(
            FileManager.default.fileExists(atPath: directory.appendingPathComponent("model.bin.partial").path)
        )
    }

    /// FluidAudio skips the whole Nemotron variant once metadata.json exists, so a partial folder that has it never
    /// gets its missing files. It must be removed so the download starts over.
    func testPartialNemotronFolderWithMetadataIsRemovedBeforeADownload() async throws {
        let repository = PinnedFluidAudioModels.nemotronLatin
        let directory = try makeDirectory()
        try writeMarker(repository.revision, in: directory)
        try Data("{}".utf8).write(to: directory.appendingPathComponent(ModelNames.NemotronMultilingualStreaming.metadata))
        try writeTamperedFile(repository, path: "encoder_v2.mlmodelc/coremldata.bin", in: directory)

        let isVerified = await PinnedFluidAudioModels.prepareForDownload(repository, at: directory)

        XCTAssertFalse(isVerified)
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }

    /// Before metadata.json arrives, FluidAudio still downloads the variant and resumes the files it has.
    func testPartialNemotronFolderWithoutMetadataIsKeptToResume() async throws {
        let repository = PinnedFluidAudioModels.nemotronLatin
        let directory = try makeDirectory()
        try writeMarker(repository.revision, in: directory)
        try writeTamperedFile(repository, path: "decoder.mlmodelc/coremldata.bin", in: directory)

        let isVerified = await PinnedFluidAudioModels.prepareForDownload(repository, at: directory)

        XCTAssertFalse(isVerified)
        XCTAssertTrue(
            FileManager.default.fileExists(atPath: directory.appendingPathComponent("decoder.mlmodelc/coremldata.bin").path)
        )
    }

    /// FluidAudio skips the Nemotron variant files once metadata.json exists, but still downloads encoder_v2 into
    /// `encoder-v2/1120ms` and resumes it. A folder interrupted there has every variant file, so it stays.
    func testNemotronFolderInterruptedInTheEncoderIsKeptToResume() async throws {
        for repository in [PinnedFluidAudioModels.nemotronLatin, PinnedFluidAudioModels.nemotronMultilingual] {
            let directory = try makeDirectory()
            try writeMarker(repository.revision, in: directory)
            for file in repository.files where !file.path.hasPrefix("encoder_v2.mlmodelc/") {
                try writeTamperedFile(repository, path: file.path, in: directory)
            }
            let staging = directory.appendingPathComponent("encoder-v2/1120ms", isDirectory: true)
            let partial = staging.appendingPathComponent("encoder_v2.mlmodelc/weights/weight.bin.partial")
            try FileManager.default.createDirectory(
                at: partial.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data("partial".utf8).write(to: partial)
            try writeMarker(repository.revision, in: staging)

            let isVerified = await PinnedFluidAudioModels.prepareForDownload(repository, at: directory)

            XCTAssertFalse(isVerified, repository.displayName)
            XCTAssertTrue(FileManager.default.fileExists(atPath: partial.path), repository.displayName)
            XCTAssertTrue(
                FileManager.default.fileExists(atPath: directory.appendingPathComponent("metadata.json").path),
                repository.displayName
            )
        }
    }

    /// A folder interrupted while FluidAudio downloads the variant files, after metadata.json arrived, lacks a variant
    /// file that FluidAudio will skip. It must be removed even when the encoder download has started.
    func testNemotronFolderInterruptedInTheVariantIsRemovedBeforeADownload() async throws {
        let repository = PinnedFluidAudioModels.nemotronLatin
        let directory = try makeDirectory()
        try writeMarker(repository.revision, in: directory)
        for file in repository.files where file.path != "tokenizer.json" {
            try writeTamperedFile(repository, path: file.path, in: directory)
        }

        let isVerified = await PinnedFluidAudioModels.prepareForDownload(repository, at: directory)

        XCTAssertFalse(isVerified)
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }

    /// An `encoder_v2.mlmodelc` folder that lost a file (here `analytics/coremldata.bin`, which FluidAudio's
    /// completeness check doesn't read) would be skipped by FluidAudio, so every download would fail verification.
    /// The folder must be removed before a download.
    func testNemotronFolderWithAnIncompleteEncoderIsRemovedBeforeADownload() async throws {
        for repository in [PinnedFluidAudioModels.nemotronLatin, PinnedFluidAudioModels.nemotronMultilingual] {
            let directory = try makeDirectory()
            try writeMarker(repository.revision, in: directory)
            for file in repository.files where file.path != "encoder_v2.mlmodelc/analytics/coremldata.bin" {
                try writeTamperedFile(repository, path: file.path, in: directory)
            }

            let isVerified = await PinnedFluidAudioModels.prepareForDownload(repository, at: directory)

            XCTAssertFalse(isVerified, repository.displayName)
            XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path), repository.displayName)
        }
    }

    // MARK: - Downloaded state

    /// FluidAudio 762baf6 downloaded Nemotron from `main`: encoder.mlmodelc, no encoder_v2.mlmodelc, no marker. That
    /// folder can never load under the pin, so it must read as not downloaded for the UI to offer a download.
    @MainActor
    func testOldNemotronFolderReadsAsNotDownloaded() throws {
        try writeOldNemotronFolder()

        XCTAssertFalse(FluidAudioModelManager().isFluidAudioModelDownloaded(named: "nemotron-latin-0.6b"))
    }

    @MainActor
    func testNemotronFolderWithEveryPinnedFileReadsAsDownloaded() throws {
        let directory = FluidAudioModelManager.nemotronCacheDirectory(for: "nemotron-latin-0.6b")
        try writeTamperedInstall(PinnedFluidAudioModels.nemotronLatin, in: directory)

        XCTAssertTrue(FluidAudioModelManager().isFluidAudioModelDownloaded(named: "nemotron-latin-0.6b"))
    }

    func testDownloadReplacesAnOldNemotronFolder() async throws {
        let directory = try writeOldNemotronFolder()
        var downloadRan = false
        var oldFolderPresentDuringDownload = true

        do {
            try await FluidAudioModelManager.downloadPinned(PinnedFluidAudioModels.nemotronLatin, at: directory) {
                downloadRan = true
                oldFolderPresentDuringDownload = FileManager.default.fileExists(atPath: directory.path)
            }
            XCTFail("Verification passed without the pinned files")
        } catch PinnedModelVerificationError.notDownloaded {
        }

        XCTAssertTrue(downloadRan)
        XCTAssertFalse(oldFolderPresentDuringDownload)
    }

    /// Parakeet V2 and Silero VAD folders with every file FluidAudio loads but one pinned file missing read as not
    /// downloaded, and as downloaded once that file is there.
    @MainActor
    func testParakeetFolderMissingAPinnedFileReadsAsNotDownloaded() throws {
        let directory = FluidAudioModelManager.parakeetCacheDirectory(for: .v2)
        try writeTamperedInstall(PinnedFluidAudioModels.parakeetV2, in: directory)
        try FileManager.default.removeItem(at: directory.appendingPathComponent("config.json"))
        try writeTamperedInstall(PinnedFluidAudioModels.vad, in: PinnedFluidAudioModels.vadDirectory)
        let manager = FluidAudioModelManager()

        XCTAssertFalse(manager.isFluidAudioModelDownloaded(named: "parakeet-tdt-0.6b-v2"))

        try writeTamperedFile(PinnedFluidAudioModels.parakeetV2, path: "config.json", in: directory)
        XCTAssertTrue(manager.isFluidAudioModelDownloaded(named: "parakeet-tdt-0.6b-v2"))

        try FileManager.default.removeItem(at: PinnedFluidAudioModels.vadDirectory.appendingPathComponent("config.json"))
        XCTAssertFalse(manager.isFluidAudioModelDownloaded(named: "parakeet-tdt-0.6b-v2"))
    }

    @MainActor
    func testParakeetUnifiedFolderMissingAPinnedFileReadsAsNotDownloaded() throws {
        let directory = FluidAudioModelManager.parakeetUnifiedCacheDirectory()
        try writeTamperedInstall(PinnedFluidAudioModels.parakeetUnified, in: directory)
        try FileManager.default.removeItem(at: directory.appendingPathComponent("config.json"))
        let manager = FluidAudioModelManager()

        XCTAssertFalse(manager.isFluidAudioModelDownloaded(named: "parakeet-unified-0.6b"))

        try writeTamperedFile(PinnedFluidAudioModels.parakeetUnified, path: "config.json", in: directory)
        XCTAssertTrue(manager.isFluidAudioModelDownloaded(named: "parakeet-unified-0.6b"))
    }

    /// A Parakeet load stops at the presence check, with the message that sends the user to download, before it reads
    /// a folder that lacks a pinned file.
    func testParakeetLoadNeedsEveryPinnedFile() async throws {
        let directory = FluidAudioModelManager.parakeetCacheDirectory(for: .v2)
        try writeTamperedInstall(PinnedFluidAudioModels.parakeetV2, in: directory)
        try FileManager.default.removeItem(at: directory.appendingPathComponent("config.json"))

        do {
            _ = try await FluidAudioTranscriptionService().getOrLoadModels(for: .v2)
            XCTFail("Parakeet loaded without every pinned file")
        } catch AsrModelsError.loadingFailed {
        }

        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.path))
    }

    // MARK: - Verifying before a load

    /// A recording or prewarm can verify a folder while FluidAudio is still downloading into it. A missing file means
    /// the download isn't finished, so the folder stays.
    func testMissingFileThrowsWithoutDeletingTheFolder() async throws {
        let (repository, directory) = try makeInstall()
        try FileManager.default.removeItem(at: directory.appendingPathComponent("model.bin"))
        try Data("partial".utf8).write(to: directory.appendingPathComponent("model.bin.partial"))
        try writeMarker(repository.revision, in: directory)

        await assertVerificationError(repository, at: directory) {
            guard case .notDownloaded(_, "model.bin") = $0 else { return false }
            return true
        }

        XCTAssertTrue(
            FileManager.default.fileExists(atPath: directory.appendingPathComponent("model.bin.partial").path)
        )
    }

    func testMissingFileWithoutAMarkerThrowsWithoutDeletingTheFolder() async throws {
        let (repository, directory) = try makeInstall()
        try FileManager.default.removeItem(at: directory.appendingPathComponent("model.bin"))
        try Data("partial".utf8).write(to: directory.appendingPathComponent("model.bin.partial"))

        await assertVerificationError(repository, at: directory) {
            guard case .notDownloaded = $0 else { return false }
            return true
        }

        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.path))
    }

    func testIncompleteFolderFromAnotherCommitIsRemoved() async throws {
        let (repository, directory) = try makeInstall()
        try FileManager.default.removeItem(at: directory.appendingPathComponent("model.bin"))
        try writeMarker("0000000000000000000000000000000000000000", in: directory)

        await assertVerificationError(repository, at: directory) {
            guard case .otherRevision = $0 else { return false }
            return true
        }

        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }

    func testFileWithTheWrongSizeIsRemoved() async throws {
        let (repository, directory) = try makeInstall()
        try Data("short".utf8).write(to: directory.appendingPathComponent("model.bin"))
        try writeMarker(repository.revision, in: directory)

        await assertVerificationError(repository, at: directory) {
            guard case .invalidFileSize = $0 else { return false }
            return true
        }

        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }

    func testFileWithTheWrongHashIsRemoved() async throws {
        let (repository, directory) = try makeInstall()
        try Data("model weightz".utf8).write(to: directory.appendingPathComponent("model.bin"))
        try writeMarker(repository.revision, in: directory)

        await assertVerificationError(repository, at: directory) {
            guard case .invalidChecksum = $0 else { return false }
            return true
        }

        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }

    func testVerifiedInstallGetsTheMarkerAndARecord() async throws {
        let (repository, directory) = try makeInstall()

        try await PinnedFluidAudioModels.ensureVerified(repository, at: directory)

        XCTAssertTrue(PinnedFluidAudioModels.hasValidRecord(repository, at: directory))
        let marker = try String(contentsOf: directory.appendingPathComponent(".fluidaudio-revision"), encoding: .utf8)
        XCTAssertEqual(marker, repository.revision + "\n")
    }

    // MARK: - Downloading

    func testDownloadPinnedVerifiesTheDownloadedFiles() async throws {
        let (repository, directory) = try makeInstall()
        try FileManager.default.removeItem(at: directory)

        do {
            try await FluidAudioModelManager.downloadPinned(repository, at: directory) {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try Data("model weightz".utf8).write(to: directory.appendingPathComponent("model.bin"))
            }
            XCTFail("A download with a changed file passed verification")
        } catch PinnedModelVerificationError.invalidChecksum {
        }

        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }

    func testDownloadPinnedKeepsAMatchingDownload() async throws {
        let (repository, directory) = try makeInstall()
        try FileManager.default.removeItem(at: directory)

        try await FluidAudioModelManager.downloadPinned(repository, at: directory) {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try Data("model weights".utf8).write(to: directory.appendingPathComponent("model.bin"))
        }

        XCTAssertTrue(PinnedFluidAudioModels.hasValidRecord(repository, at: directory))
    }

    func testDownloadPinnedPointsFluidAudioAtThePinsFirst() async throws {
        let (repository, directory) = try makeInstall()
        var overrides = ModelRegistry.revisionOverrides
        for pinned in PinnedFluidAudioModels.all {
            overrides[pinned.remotePath] = nil
        }
        ModelRegistry.revisionOverrides = overrides
        try FileManager.default.removeItem(at: directory)

        var seenDuringDownload: [String: String] = [:]
        try await FluidAudioModelManager.downloadPinned(repository, at: directory) {
            seenDuringDownload = ModelRegistry.revisionOverrides
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try Data("model weights".utf8).write(to: directory.appendingPathComponent("model.bin"))
        }

        for pinned in PinnedFluidAudioModels.all {
            XCTAssertEqual(seenDuringDownload[pinned.remotePath], pinned.revision, pinned.displayName)
        }
    }

    // MARK: - Loading

    /// Tests keep FluidAudio models in a temporary folder, so they never touch an installed copy's models.
    func testModelsFolderIsTemporaryDuringTests() {
        let root = PinnedFluidAudioModels.fluidAudioModelsRootDirectory.standardizedFileURL.path
        XCTAssertTrue(root.hasPrefix(FileManager.default.temporaryDirectory.standardizedFileURL.path), root)
        XCTAssertTrue(
            FluidAudioModelManager.parakeetUnifiedCacheDirectory().standardizedFileURL.path.hasPrefix(root)
        )
        XCTAssertTrue(
            FluidAudioModelManager.nemotronCacheDirectory(for: "nemotron-latin-0.6b").standardizedFileURL.path
                .hasPrefix(root)
        )
        for version in [AsrModelVersion.v2, .v3, .ultra] {
            let directory = FluidAudioModelManager.parakeetCacheDirectory(for: version)
            XCTAssertTrue(directory.standardizedFileURL.path.hasPrefix(root), directory.path)
            XCTAssertEqual(directory.lastPathComponent, AsrModels.defaultCacheDirectory(for: version).lastPathComponent)
        }
    }

    /// The Parakeet load reads the folder inside the models folder, so it verifies, and deletes, the files there.
    func testParakeetLoadVerifiesTheFilesInTheModelsFolder() async throws {
        let directory = FluidAudioModelManager.parakeetCacheDirectory(for: .v2)
        try writeTamperedInstall(PinnedFluidAudioModels.parakeetV2, in: directory)

        do {
            _ = try await FluidAudioTranscriptionService().getOrLoadModels(for: .v2)
            XCTFail("Parakeet loaded files that fail verification")
        } catch PinnedModelVerificationError.invalidFileSize {
        }

        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }

    /// Downloads Parakeet Ultra from Hugging Face with the app's download code, into the test models folder, and loads
    /// it. Set VOICEINK_DOWNLOAD_TESTS=1 to run it; it downloads about 630 MB.
    func testParakeetUltraDownloadsFromThePinnedCommit() async throws {
        guard ProcessInfo.processInfo.environment["VOICEINK_DOWNLOAD_TESTS"] == "1" else {
            throw XCTSkip("Set VOICEINK_DOWNLOAD_TESTS=1 to download from Hugging Face")
        }
        let repository = PinnedFluidAudioModels.parakeetUltra
        let directory = PinnedFluidAudioModels.fluidAudioModelsRootDirectory
            .appendingPathComponent(Repo.parakeetUltra.folderName, isDirectory: true)
        temporaryDirectories.append(directory)
        try? FileManager.default.removeItem(at: directory)

        try await FluidAudioModelManager.downloadVerifiedParakeet(
            .parakeetUltra,
            version: .ultra,
            pinnedRepository: repository,
            to: directory,
            progressHandler: nil
        )

        XCTAssertTrue(PinnedFluidAudioModels.hasValidRecord(repository, at: directory))
        let marker = try String(contentsOf: directory.appendingPathComponent(".fluidaudio-revision"), encoding: .utf8)
        XCTAssertEqual(marker, repository.revision + "\n")
        let keptWithoutDownload = await PinnedFluidAudioModels.prepareForDownload(repository, at: directory)
        XCTAssertTrue(keptWithoutDownload)
        _ = try AsrModels.loadLocal(from: directory, version: .ultra, encoderPrecision: .int8)
    }

    func testBatchNemotronLoadVerifiesTheFiles() async throws {
        let directory = try makeTamperedNemotronInstall()

        do {
            try await FluidAudioTranscriptionService().ensureNemotronModelsLoaded(named: "nemotron-latin-0.6b")
            XCTFail("Nemotron loaded files that fail verification")
        } catch PinnedModelVerificationError.invalidFileSize {
        }

        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }

    func testStreamingNemotronLoadVerifiesTheFiles() async throws {
        let directory = try makeTamperedNemotronInstall()
        let model = try XCTUnwrap(TranscriptionModelRegistry.models.first { $0.name == "nemotron-latin-0.6b" })

        do {
            try await FluidAudioNemotronStreamingProvider().connect(model: model, language: nil)
            XCTFail("Nemotron streaming loaded files that fail verification")
        } catch PinnedModelVerificationError.invalidFileSize {
        }

        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }

    @MainActor
    func testParakeetUnifiedLoadVerifiesTheFiles() async throws {
        let directory = FluidAudioModelManager.parakeetUnifiedCacheDirectory()
        try writeTamperedInstall(PinnedFluidAudioModels.parakeetUnified, in: directory)
        let manager = RecordingUnifiedModel()
        let cache = UnifiedModelCache { manager }

        do {
            _ = try await cache.getOrLoad()
            XCTFail("Parakeet Unified loaded files that fail verification")
        } catch PinnedModelVerificationError.invalidFileSize {
        }

        XCTAssertEqual(manager.loadedDirectories, [])
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }

    // MARK: - Helpers

    private func assertVerificationError(
        _ repository: PinnedModelRepository,
        at directory: URL,
        file: StaticString = #filePath,
        line: UInt = #line,
        matches: (PinnedModelVerificationError) -> Bool
    ) async {
        do {
            try await PinnedFluidAudioModels.ensureVerified(repository, at: directory)
            XCTFail("Verification passed", file: file, line: line)
        } catch let error as PinnedModelVerificationError {
            XCTAssertTrue(matches(error), "Unexpected error \(error)", file: file, line: line)
        } catch {
            XCTFail("Unexpected error \(error)", file: file, line: line)
        }
    }

    private func makeDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PinnedFluidAudioModelsTests-\(UUID().uuidString)", isDirectory: true)
        temporaryDirectories.append(directory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func writeMarker(_ revision: String, in directory: URL) throws {
        try Data((revision + "\n").utf8).write(to: directory.appendingPathComponent(".fluidaudio-revision"))
    }

    /// Writes a one-byte file at a pinned path, so the file is present but fails its size check. A `model.mil` holds
    /// `}`, so FluidAudio's load-ready check, which wants a program that ends with a closing brace, accepts it.
    private func writeTamperedFile(_ repository: PinnedModelRepository, path: String, in directory: URL) throws {
        XCTAssertTrue(repository.files.contains { $0.path == path }, path)
        let url = directory.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data((url.lastPathComponent == "model.mil" ? "}" : "x").utf8).write(to: url)
    }

    /// Writes every pinned file with the wrong size.
    private func writeTamperedInstall(_ repository: PinnedModelRepository, in directory: URL) throws {
        temporaryDirectories.append(directory)
        try? FileManager.default.removeItem(at: directory)
        for file in repository.files {
            try writeTamperedFile(repository, path: file.path, in: directory)
        }
        try writeMarker(repository.revision, in: directory)
    }

    /// The Nemotron Latin folder FluidAudio 762baf6 left: encoder.mlmodelc instead of encoder_v2.mlmodelc, no marker.
    @discardableResult
    private func writeOldNemotronFolder() throws -> URL {
        let directory = FluidAudioModelManager.nemotronCacheDirectory(for: "nemotron-latin-0.6b")
        temporaryDirectories.append(directory)
        try? FileManager.default.removeItem(at: directory)
        let paths = [
            "metadata.json",
            "tokenizer.json",
            "encoder.mlmodelc/coremldata.bin",
            "encoder.mlmodelc/weights/weight.bin",
            "decoder.mlmodelc/coremldata.bin",
            "decoder_joint.mlmodelc/coremldata.bin",
            "joint.mlmodelc/coremldata.bin",
            "preprocessor.mlmodelc/coremldata.bin",
        ]
        for path in paths {
            let url = directory.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data("x".utf8).write(to: url)
        }
        return directory
    }

    private func makeTamperedNemotronInstall() throws -> URL {
        let directory = FluidAudioModelManager.nemotronCacheDirectory(for: "nemotron-latin-0.6b")
        try writeTamperedInstall(PinnedFluidAudioModels.nemotronLatin, in: directory)
        return directory
    }

    /// A one-file model in a temporary folder, with a pin that matches it.
    private func makeInstall() throws -> (PinnedModelRepository, URL) {
        let directory = try makeDirectory()
        let contents = Data("model weights".utf8)
        try contents.write(to: directory.appendingPathComponent("model.bin"))
        let repository = PinnedModelRepository(
            displayName: "Test model",
            remotePath: "example/test-model",
            revision: "1111111111111111111111111111111111111111",
            files: [
                PinnedModelFile(
                    path: "model.bin",
                    size: Int64(contents.count),
                    sha256: "a2d42c4aa884e21216cbb8da4c7ba2fcf9b6033b2331666e666145c24caf7a38"
                ),
            ]
        )
        return (repository, directory)
    }
}

/// Records the folders it is asked to load and loads nothing.
private final class RecordingUnifiedModel: UnifiedModel, @unchecked Sendable {
    private(set) var loadedDirectories: [URL] = []

    func loadModels(from directory: URL) async throws {
        loadedDirectories.append(directory)
    }

    func reset() async throws {}

    func cleanup() async {}
}
