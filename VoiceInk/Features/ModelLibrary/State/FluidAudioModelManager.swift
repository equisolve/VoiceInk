import AppKit
import FluidAudio
import Foundation
import os

struct FluidAudioDownloadStatus: Equatable {
    let fractionCompleted: Double
    let message: String
    let isIndeterminate: Bool

    init(fractionCompleted: Double, message: String, isIndeterminate: Bool = false) {
        self.fractionCompleted = fractionCompleted
        self.message = message
        self.isIndeterminate = isIndeterminate
    }
}

@MainActor
class FluidAudioModelManager: ObservableObject {
    @Published private var downloadStatuses: [String: FluidAudioDownloadStatus] = [:]
    @Published private var modelStateRevision = 0
    private var activeDownloadIDs: [String: UUID] = [:]
    private var activeNetworkProgressIDs: [String: UUID] = [:]
    private var activeDownloadTasks: [String: Task<Void, Never>] = [:]

    var onModelDeleted: ((String) -> Void)?
    var onModelsChanged: (() -> Void)?

    private let logger = Logger(subsystem: "com.prakashjoshipax.voiceink", category: "FluidAudioModelManager")

    // Add new Fluid Audio models here when support is added.
    nonisolated private static let modelVersionMap: [String: AsrModelVersion] = [
        "parakeet-tdt-0.6b-v2": .v2,
        "parakeet-tdt-0.6b-v3": .v3,
        "parakeet-ultra": .ultra,
    ]

    private enum FluidAudioModelKind {
        case parakeet(AsrModelVersion)
        case parakeetUnified
        case nemotron(NemotronVariant)
    }

    nonisolated static func asrVersion(for modelName: String) -> AsrModelVersion {
        modelVersionMap[modelName] ?? .v3
    }

    nonisolated static func isParakeetUnifiedModel(named modelName: String) -> Bool {
        modelName == "parakeet-unified-0.6b"
    }

    nonisolated static let parakeetUnifiedPrecision: UnifiedEncoderPrecision = .int8
    nonisolated static let parakeetUnifiedStreamingConfig = UnifiedConfig(
        leftFrames: 70,
        chunkFrames: 7,
        rightFrames: 7
    )
    nonisolated private static var parakeetUnifiedStreamingVariant: String? {
        parakeetUnifiedPrecision == .fp16 ? "fp16" : nil
    }
    nonisolated private static var parakeetUnifiedOfflineVariant: String {
        parakeetUnifiedPrecision == .fp16 ? "offline-fp16" : "offline"
    }
    /// The Nemotron pins list the files of this tier only.
    nonisolated static let nemotronChunkMs = 1120

    nonisolated private static var parakeetUnifiedStreamingEncoderFile: String {
        ModelNames.ParakeetUnified.streamingEncoderFile(
            precision: parakeetUnifiedPrecision,
            contextSuffix: parakeetUnifiedStreamingConfig.contextSuffix
        )
    }

    private enum NemotronVariant {
        case latin
        case multilingual

        init?(modelName: String) {
            switch modelName {
            case "nemotron-latin-0.6b":
                self = .latin
            case "nemotron-multilingual-0.6b":
                self = .multilingual
            default:
                return nil
            }
        }

        var downloadLanguageCode: String {
            switch self {
            case .latin:
                return "en"
            case .multilingual:
                return "auto"
            }
        }

        var pinnedRepository: PinnedModelRepository {
            switch self {
            case .latin:
                return PinnedFluidAudioModels.nemotronLatin
            case .multilingual:
                return PinnedFluidAudioModels.nemotronMultilingual
            }
        }
    }

    /// The pinned repository for a FluidAudio model, or nil for a Parakeet version VoiceInk doesn't offer.
    nonisolated static func pinnedRepository(forModelNamed modelName: String) -> PinnedModelRepository? {
        switch modelKind(for: modelName) {
        case .nemotron(let variant):
            return variant.pinnedRepository
        case .parakeetUnified:
            return PinnedFluidAudioModels.parakeetUnified
        case .parakeet(let version):
            return PinnedFluidAudioModels.repository(for: version)
        }
    }

    /// Verifies the installed Nemotron files against the pin and returns their folder. Throws without deleting anything
    /// when a file is missing, because a download may be writing the folder now. Deletes the files and throws when a
    /// size or hash differs from the pin. See `PinnedFluidAudioModels.ensureVerified`.
    nonisolated static func verifiedNemotronCacheDirectory(for modelName: String) async throws -> URL {
        let variant = NemotronVariant(modelName: modelName) ?? .multilingual
        let directory = nemotronCacheDirectory(for: variant)
        try await PinnedFluidAudioModels.ensureVerified(variant.pinnedRepository, at: directory)
        return directory
    }

    /// Verifies the installed Parakeet Unified files against the pin and returns their folder. Behaves like
    /// `verifiedNemotronCacheDirectory(for:)`.
    nonisolated static func verifiedParakeetUnifiedCacheDirectory() async throws -> URL {
        let directory = parakeetUnifiedCacheDirectory()
        try await PinnedFluidAudioModels.ensureVerified(PinnedFluidAudioModels.parakeetUnified, at: directory)
        return directory
    }

    nonisolated static func isNemotronModel(named modelName: String) -> Bool {
        NemotronVariant(modelName: modelName) != nil
    }

    nonisolated static func requiresRealtime(named modelName: String) -> Bool {
        isNemotronModel(named: modelName)
    }

    nonisolated private static func modelKind(for modelName: String) -> FluidAudioModelKind {
        if let nemotronVariant = NemotronVariant(modelName: modelName) {
            return .nemotron(nemotronVariant)
        }

        if isParakeetUnifiedModel(named: modelName) {
            return .parakeetUnified
        }

        return .parakeet(asrVersion(for: modelName))
    }

    nonisolated static func nemotronLanguageHint(from languageCode: String?) -> String {
        let trimmed = languageCode?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else { return "auto" }

        let dashed = trimmed.replacingOccurrences(of: "_", with: "-")
        return dashed.lowercased() == "auto" ? "auto" : dashed
    }

    nonisolated static func nemotronCacheDirectory(for modelName: String) -> URL {
        nemotronCacheDirectory(for: NemotronVariant(modelName: modelName) ?? .multilingual)
    }

    nonisolated private static func nemotronCacheDirectory(for variant: NemotronVariant) -> URL {
        let languageDirectory = StreamingNemotronMultilingualAsrManager.languageDirectory(
            for: variant.downloadLanguageCode
        )
        return fluidAudioModelsRootDirectory()
            .appendingPathComponent(Repo.nemotronMultilingual.folderName, isDirectory: true)
            .appendingPathComponent(languageDirectory, isDirectory: true)
            .appendingPathComponent("\(nemotronChunkMs)ms", isDirectory: true)
    }

    nonisolated static func languageHint(from languageCode: String?, for modelName: String) -> Language? {
        guard !isParakeetUnifiedModel(named: modelName),
            !isNemotronModel(named: modelName),
            asrVersion(for: modelName).isV3Family,
            let languageCode,
            languageCode != "auto"
        else { return nil }

        return Language(rawValue: languageCode)
    }

    private var pinnedModelRemovedObserver: NSObjectProtocol?

    init() {
        // Verification can delete a model folder from a download, a transcription, or a VAD load. Refresh the model
        // list whichever one did it.
        pinnedModelRemovedObserver = NotificationCenter.default.addObserver(
            forName: .pinnedFluidAudioModelRemoved,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let error = notification.userInfo?[pinnedModelErrorKey] as? Error
            MainActor.assumeIsolated {
                self?.handlePinnedModelRemoved(error: error)
            }
        }
    }

    private func handlePinnedModelRemoved(error: Error?) {
        modelStateRevision += 1
        onModelsChanged?()
        guard let error else { return }
        logger.error("Pinned model failed verification and was removed: \(error.localizedDescription, privacy: .public)")
        NotificationManager.shared.showNotification(
            title: error.localizedDescription,
            type: .error,
            duration: 8.0
        )
    }

    // MARK: - Query helpers

    /// True when FluidAudio's load-ready check passes and every pinned file is present. A folder from before the pins,
    /// such as a Nemotron folder with `encoder.mlmodelc` and no `encoder_v2.mlmodelc`, reads as not downloaded, so the
    /// UI offers a download, and the download replaces the folder.
    func isFluidAudioModelDownloaded(named modelName: String) -> Bool {
        switch Self.modelKind(for: modelName) {
        case .nemotron(let variant):
            let directory = Self.nemotronCacheDirectory(for: variant)
            return Self.nemotronRequiredFilesExist(in: directory)
                && PinnedFluidAudioModels.allFilesPresent(variant.pinnedRepository, at: directory)
        case .parakeetUnified:
            let directory = cacheDirectory(for: modelName)
            return Self.parakeetUnifiedRequiredFiles.allSatisfy {
                Self.modelFileIsReady(at: directory.appendingPathComponent($0))
            } && PinnedFluidAudioModels.allFilesPresent(PinnedFluidAudioModels.parakeetUnified, at: directory)
        case .parakeet(let version):
            return Self.parakeetModelFilesExist(for: version, at: cacheDirectory(for: version))
                && Self.vadModelFilesExist()
        }
    }

    /// True when FluidAudio's load-ready check passes for the Parakeet model in `directory` and, for a pinned version,
    /// every pinned file is present.
    nonisolated static func parakeetModelFilesExist(for version: AsrModelVersion, at directory: URL) -> Bool {
        guard AsrModels.modelsExist(at: directory, version: version) else {
            return false
        }
        guard let pinnedRepository = PinnedFluidAudioModels.repository(for: version) else {
            return true
        }
        return PinnedFluidAudioModels.allFilesPresent(pinnedRepository, at: directory)
    }

    func isFluidAudioModelDownloaded(_ model: FluidAudioModel) -> Bool {
        isFluidAudioModelDownloaded(named: model.name)
    }

    func isFluidAudioModelDownloading(_ model: FluidAudioModel) -> Bool {
        downloadStatuses[model.name] != nil
    }

    func downloadStatus(for model: FluidAudioModel) -> FluidAudioDownloadStatus? {
        downloadStatuses[model.name]
    }

    // MARK: - Download

    func startDownload(_ model: FluidAudioModel) {
        guard activeDownloadTasks[model.name] == nil else { return }
        activeDownloadTasks[model.name] = Task { [weak self] in
            guard let self else { return }
            await self.downloadFluidAudioModel(model)
            self.activeDownloadTasks[model.name] = nil
        }
    }

    func cancelDownload(_ model: FluidAudioModel) {
        activeDownloadTasks[model.name]?.cancel()
    }

    private func downloadFluidAudioModel(_ model: FluidAudioModel) async {
        if isFluidAudioModelDownloaded(model) || isFluidAudioModelDownloading(model) {
            return
        }

        let modelName = model.name
        let downloadID = UUID()
        activeDownloadIDs[modelName] = downloadID
        activeNetworkProgressIDs[modelName] = downloadID
        downloadStatuses[modelName] = FluidAudioDownloadStatus(
            fractionCompleted: 0.0,
            message: String(localized: "Preparing FluidAudio download...")
        )
        defer {
            clearDownloadStatus(for: modelName, downloadID: downloadID)
            onModelsChanged?()
        }

        // Coalesce chunk callbacks before they reach the main actor and invalidate SwiftUI.
        let (progressStream, progressContinuation) = AsyncStream<DownloadProgress>.makeStream(
            bufferingPolicy: .bufferingNewest(1)
        )
        let progressTask = Task { @MainActor [weak self] in
            for await progress in progressStream {
                guard !Task.isCancelled else { break }
                self?.updateDownloadProgress(progress, for: modelName, downloadID: downloadID)
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
        defer {
            progressContinuation.finish()
            progressTask.cancel()
        }
        let progressHandler: ProgressHandler = { progress in
            progressContinuation.yield(progress)
        }
        do {
            switch Self.modelKind(for: modelName) {
            case .parakeetUnified:
                try await Self.downloadPinned(
                    PinnedFluidAudioModels.parakeetUnified,
                    at: Self.parakeetUnifiedCacheDirectory()
                ) {
                    try await ModelHub.download(
                        .parakeetUnified,
                        to: Self.fluidAudioModelsRootDirectory(),
                        variant: Self.parakeetUnifiedOfflineVariant,
                        additionalModelNames: [Self.parakeetUnifiedStreamingEncoderFile],
                        progressHandler: Self.downloadOnlyProgressHandler(forwarding: progressHandler)
                    )
                }
                beginModelPreparation(for: modelName, downloadID: downloadID)
                try await Self.optimizeParakeetUnifiedRealtimeModel()
                try Task.checkCancellation()
                try await Self.optimizeParakeetUnifiedBatchModel()
                try Task.checkCancellation()
            case .nemotron(let variant):
                let modelDirectory = Self.nemotronCacheDirectory(for: variant)
                try await Self.downloadPinned(variant.pinnedRepository, at: modelDirectory) {
                    let downloadedDirectory = try await StreamingNemotronMultilingualAsrManager.downloadVariant(
                        languageCode: variant.downloadLanguageCode,
                        chunkMs: Self.nemotronChunkMs,
                        to: Self.fluidAudioModelsRootDirectory(),
                        progressHandler: progressHandler
                    )
                    guard downloadedDirectory.standardizedFileURL == modelDirectory.standardizedFileURL else {
                        throw AsrModelsError.loadingFailed("Nemotron downloaded to an unexpected folder.")
                    }
                }
                beginModelPreparation(for: modelName, downloadID: downloadID)
                let manager = StreamingNemotronMultilingualAsrManager()
                do {
                    try await manager.loadModels(from: modelDirectory)
                } catch {
                    await manager.cleanup()
                    throw error
                }
                await manager.cleanup()
                try Task.checkCancellation()
            case .parakeet(let version):
                guard let repo = Self.parakeetRepo(for: version),
                    let pinnedRepository = PinnedFluidAudioModels.repository(for: version)
                else {
                    throw AsrModelsError.loadingFailed("Unsupported Parakeet model version.")
                }
                let cacheDirectory = Self.parakeetCacheDirectory(for: version)
                try await Self.downloadVerifiedParakeet(
                    repo,
                    version: version,
                    pinnedRepository: pinnedRepository,
                    to: cacheDirectory,
                    progressHandler: progressHandler
                )
                try await PinnedFluidAudioModels.prepareVad()
                try Task.checkCancellation()
                beginModelPreparation(for: modelName, downloadID: downloadID)
                // Core ML compiles the model on its first load, which takes seconds; keep that off the main actor.
                // loadLocal reads only the verified files; FluidAudio's load could download unverified ones.
                try await Task.detached(priority: .userInitiated) {
                    _ = try AsrModels.loadLocal(
                        from: cacheDirectory,
                        version: version,
                        encoderPrecision: .int8
                    )
                }.value
                try Task.checkCancellation()
                _ = try await PinnedFluidAudioModels.loadVerifiedVadManager()
                try Task.checkCancellation()
            }
            try Task.checkCancellation()
            modelStateRevision += 1
        } catch {
            if error is CancellationError || Task.isCancelled {
                // FluidAudio validates and resumes partial downloads on the next attempt.
                modelStateRevision += 1
            } else {
                // A verification failure has already refreshed the model state and told the user, through
                // handlePinnedModelRemoved.
                logger.error("❌ FluidAudio download failed for \(modelName, privacy: .public): \(error, privacy: .public)")
            }
        }
    }

    /// Downloads a Parakeet model's pinned files into `cacheDirectory`, whose last component must be the repository's
    /// folder name, and verifies them.
    nonisolated static func downloadVerifiedParakeet(
        _ repo: Repo,
        version: AsrModelVersion,
        pinnedRepository: PinnedModelRepository,
        to cacheDirectory: URL,
        progressHandler: ProgressHandler?
    ) async throws {
        try await downloadPinned(pinnedRepository, at: cacheDirectory) {
            try await ModelHub.download(
                repo,
                to: cacheDirectory.deletingLastPathComponent(),
                variant: version == .v3 ? ParakeetEncoderPrecision.int8.rawValue : nil,
                additionalModelNames: [ModelNames.ASR.vocabularyFile],
                progressHandler: downloadOnlyProgressHandler(forwarding: progressHandler)
            )
        }
    }

    nonisolated private static let pinnedDownloadLogger = Logger(
        subsystem: "com.prakashjoshipax.voiceink",
        category: "FluidAudioModelManager"
    )

    /// Points FluidAudio at the pinned commits, keeps an install that already matches the pin or runs `download`, then
    /// verifies every file. Verification deletes the files and throws when any size or hash differs from the pin.
    nonisolated static func downloadPinned(
        _ repository: PinnedModelRepository,
        at directory: URL,
        download: () async throws -> Void
    ) async throws {
        PinnedFluidAudioModels.installRevisionPins()
        if await PinnedFluidAudioModels.prepareForDownload(repository, at: directory) {
            pinnedDownloadLogger.notice(
                "Existing \(repository.displayName, privacy: .public) files match the pinned hashes; skipping download"
            )
        } else {
            try await download()
        }
        try Task.checkCancellation()
        try await PinnedFluidAudioModels.ensureVerified(repository, at: directory)
        pinnedDownloadLogger.notice(
            "Verified \(repository.remotePath, privacy: .public) at \(repository.revision, privacy: .public)"
        )
    }

    nonisolated private static func optimizeParakeetUnifiedRealtimeModel() async throws {
        let streamingManager = StreamingUnifiedAsrManager(
            config: parakeetUnifiedStreamingConfig,
            encoderPrecision: parakeetUnifiedPrecision
        )
        do {
            try await streamingManager.loadModels(from: parakeetUnifiedCacheDirectory())
        } catch {
            await streamingManager.cleanup()
            throw error
        }
        await streamingManager.cleanup()
    }

    nonisolated private static func optimizeParakeetUnifiedBatchModel() async throws {
        let batchManager = UnifiedAsrManager(encoderPrecision: parakeetUnifiedPrecision)
        do {
            try await batchManager.loadModels(from: parakeetUnifiedCacheDirectory())
        } catch {
            await batchManager.cleanup()
            throw error
        }
        await batchManager.cleanup()
    }

    /// The folder of a Parakeet model, inside `fluidAudioModelsRootDirectory`. In the app this is the folder
    /// `AsrModels.defaultCacheDirectory(for:)` returns. A version VoiceInk doesn't offer falls back to that folder.
    nonisolated static func parakeetCacheDirectory(for version: AsrModelVersion) -> URL {
        guard let repo = parakeetRepo(for: version) else {
            return AsrModels.defaultCacheDirectory(for: version)
        }
        return fluidAudioModelsRootDirectory().appendingPathComponent(repo.folderName, isDirectory: true)
    }

    nonisolated private static func parakeetRepo(for version: AsrModelVersion) -> Repo? {
        switch version {
        case .v2:
            return .parakeetV2
        case .v3:
            return .parakeetV3
        case .ultra:
            return .parakeetUltra
        default:
            return nil
        }
    }

    // MARK: - Delete

    func deleteFluidAudioModel(_ model: FluidAudioModel) {
        let cacheDirectory = cacheDirectory(for: model)

        do {
            if FileManager.default.fileExists(atPath: cacheDirectory.path) {
                try FileManager.default.removeItem(at: cacheDirectory)
            }
        } catch {
            // Silently ignore removal errors
        }

        // Notify TranscriptionModelManager to clear currentTranscriptionModel if it matches
        modelStateRevision += 1
        onModelDeleted?(model.name)
    }

    // MARK: - Finder

    func showFluidAudioModelInFinder(_ model: FluidAudioModel) {
        let cacheDirectory = cacheDirectory(for: model)

        if FileManager.default.fileExists(atPath: cacheDirectory.path) {
            NSWorkspace.shared.selectFile(cacheDirectory.path, inFileViewerRootedAtPath: "")
        }
    }

    // MARK: - Private helpers

    private func cacheDirectory(for model: FluidAudioModel) -> URL {
        cacheDirectory(for: model.name)
    }

    private func cacheDirectory(for modelName: String) -> URL {
        switch Self.modelKind(for: modelName) {
        case .nemotron(let variant):
            return Self.nemotronCacheDirectory(for: variant)
        case .parakeetUnified:
            return Self.parakeetUnifiedCacheDirectory()
        case .parakeet(let version):
            return cacheDirectory(for: version)
        }
    }

    private func cacheDirectory(for version: AsrModelVersion) -> URL {
        Self.parakeetCacheDirectory(for: version)
    }

    nonisolated static var parakeetUnifiedRequiredFiles: Set<String> {
        ModelNames.ParakeetUnified.requiredModels(variant: parakeetUnifiedStreamingVariant)
            .union(ModelNames.ParakeetUnified.requiredModels(variant: parakeetUnifiedOfflineVariant))
            .union([parakeetUnifiedStreamingEncoderFile])
    }

    nonisolated private static func vadModelFilesExist() -> Bool {
        let directory = PinnedFluidAudioModels.vadDirectory
        return ModelNames.VAD.requiredModels.allSatisfy {
            modelFileIsReady(at: directory.appendingPathComponent($0))
        } && PinnedFluidAudioModels.allFilesPresent(PinnedFluidAudioModels.vad, at: directory)
    }

    // Match FluidAudio's load-ready check so preserved partial downloads stay retryable.
    nonisolated private static func modelFileIsReady(at url: URL) -> Bool {
        let fileManager = FileManager.default
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory) else { return false }
        guard url.pathExtension == "mlmodelc" else { return true }
        guard isDirectory.boolValue,
            fileManager.fileExists(atPath: url.appendingPathComponent("coremldata.bin").path),
            let enumerator = fileManager.enumerator(at: url, includingPropertiesForKeys: nil)
        else { return false }

        for case let file as URL in enumerator where file.pathExtension == "partial" {
            return false
        }
        return true
    }

    nonisolated private static func nemotronRequiredFilesExist(in directory: URL) -> Bool {
        let requiredFiles = [
            ModelNames.NemotronMultilingualStreaming.metadata,
            ModelNames.NemotronMultilingualStreaming.tokenizer,
        ]

        let requiredFilesExist = requiredFiles.allSatisfy {
            modelFileIsReady(at: directory.appendingPathComponent($0))
        }
        guard requiredFilesExist else { return false }

        // Newer downloads ship encoder_v2 instead of encoder; FluidAudio loads either.
        let hasEncoder = [
            ModelNames.NemotronMultilingualStreaming.encoderV2File,
            ModelNames.NemotronMultilingualStreaming.encoderFile,
        ].contains { modelFileIsReady(at: directory.appendingPathComponent($0)) }
        guard hasEncoder else { return false }

        let hasFusedDecoder = [
            "decoder_joint_argmax.mlmodelc",
            "decoder_joint_noencproj.mlmodelc",
            "decoder_joint.mlmodelc",
        ].contains { modelFileIsReady(at: directory.appendingPathComponent($0)) }
        let hasBareDecoderAndJoint =
            modelFileIsReady(
                at: directory.appendingPathComponent(ModelNames.NemotronMultilingualStreaming.decoderFile)
            )
            && modelFileIsReady(
                at: directory.appendingPathComponent(ModelNames.NemotronMultilingualStreaming.jointFile)
            )

        return hasFusedDecoder || hasBareDecoderAndJoint
    }

    nonisolated static func parakeetUnifiedCacheDirectory() -> URL {
        fluidAudioModelsRootDirectory()
            .appendingPathComponent(Repo.parakeetUnified.folderName, isDirectory: true)
    }

    // Matches the cache root used by FluidAudio's Unified managers.
    nonisolated private static func fluidAudioModelsRootDirectory() -> URL {
        PinnedFluidAudioModels.fluidAudioModelsRootDirectory
    }

    nonisolated private static func downloadOnlyProgressHandler(
        forwarding progressHandler: ProgressHandler?
    ) -> ProgressHandler {
        { progress in
            // ModelHub reports downloads in 0...0.5, so expose the network phase as 0...1.
            let downloadFraction = min(max(progress.fractionCompleted * 2.0, 0.0), 1.0)
            progressHandler?(
                DownloadProgress(
                    fractionCompleted: downloadFraction,
                    phase: progress.phase
                ))
        }
    }

    private func beginModelPreparation(
        for modelName: String,
        downloadID: UUID,
        message: String = String(localized: "Optimizing model for your device")
    ) {
        guard activeDownloadIDs[modelName] == downloadID else { return }
        activeNetworkProgressIDs[modelName] = nil
        downloadStatuses[modelName] = FluidAudioDownloadStatus(
            fractionCompleted: 1.0,
            message: message,
            isIndeterminate: true
        )
    }

    private func clearDownloadStatus(for modelName: String, downloadID: UUID) {
        guard activeDownloadIDs[modelName] == downloadID else { return }
        activeDownloadIDs[modelName] = nil
        activeNetworkProgressIDs[modelName] = nil
        downloadStatuses[modelName] = nil
    }

    private func updateDownloadProgress(_ progress: DownloadProgress, for modelName: String, downloadID: UUID) {
        guard activeDownloadIDs[modelName] == downloadID,
            activeNetworkProgressIDs[modelName] == downloadID
        else { return }

        let reportedFraction = min(max(progress.fractionCompleted, 0.0), 1.0)
        let currentFraction = downloadStatuses[modelName]?.fractionCompleted ?? 0.0
        guard reportedFraction >= currentFraction else { return }

        let status = FluidAudioDownloadStatus(
            fractionCompleted: reportedFraction,
            message: FluidAudioModelManager.statusMessage(for: progress),
            isIndeterminate: Self.isIndeterminatePhase(progress.phase)
        )
        guard status != downloadStatuses[modelName] else { return }
        downloadStatuses[modelName] = status
    }

    private static func isIndeterminatePhase(_ phase: DownloadPhase) -> Bool {
        if case .compiling(let modelName) = phase {
            return modelName.isEmpty
        }

        return false
    }

    private static func statusMessage(for progress: DownloadProgress) -> String {
        switch progress.phase {
        case .listing:
            return String(localized: "Listing files from repository...")
        case .downloading(let completedFiles, let totalFiles):
            guard totalFiles > 0 else {
                return String(localized: "Checking cached models...")
            }
            return String(
                format: String(localized: "Downloading model files: %lld/%lld"), Int64(completedFiles),
                Int64(totalFiles))
        case .compiling(let modelName):
            guard !modelName.isEmpty else {
                return String(localized: "Finalizing models...")
            }
            return String(format: String(localized: "Compiling %@"), displayName(forModelComponent: modelName))
        }
    }

    private static func displayName(forModelComponent modelName: String) -> String {
        modelName.replacingOccurrences(of: ".mlmodelc", with: "")
    }
}
