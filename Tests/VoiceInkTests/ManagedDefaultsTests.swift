import XCTest

@testable import VoiceInk

/// Stands in for the running app so tests can see what managed defaults change.
@MainActor
private final class FakeManagedDefaultsTarget: ManagedDefaultsTarget {
    var transcriptionModels: [any TranscriptionModel] = TranscriptionModelRegistry.models
    var currentTranscriptionSelectionKey: String? = "apple-speech"
    var canApplySettings = true
    var voiceInkRefineUnavailableReason: String?
    var downloaded: [ManagedModelDownload] = []
    var downloading: [ManagedModelDownload] = []

    var selectedModels: [String] = []
    var enhancements: [(provider: AIProvider?, model: String?, enabled: Bool?)] = []
    var startedDownloads: [ManagedModelDownload] = []
    var hasChosenRecordingShortcut = false
    var recordingShortcuts: [Shortcut] = []

    func setRecordingShortcut(_ shortcut: Shortcut) { recordingShortcuts.append(shortcut) }

    func isDownloaded(_ download: ManagedModelDownload) -> Bool { downloaded.contains(download) }
    func isDownloading(_ download: ManagedModelDownload) -> Bool { downloading.contains(download) }
    func startDownload(_ download: ManagedModelDownload) { startedDownloads.append(download) }

    func selectTranscriptionModel(_ model: any TranscriptionModel) {
        selectedModels.append(model.selectionKey)
        currentTranscriptionSelectionKey = model.selectionKey
    }

    func applyEnhancement(provider: AIProvider?, model: String?, enabled: Bool?) {
        enhancements.append((provider, model, enabled))
    }

    var locks: [EnhancementProviderLock] = []

    func applyEnhancementLock(_ lock: EnhancementProviderLock) {
        locks.append(lock)
    }

    var menuBarOnlyChanges: [Bool] = []
    var launchAtLoginChanges: [Bool] = []
    var launchAtLoginSucceeds = true
    /// Runs while a Launch at Login change is in progress, before it finishes.
    var whileSettingLaunchAtLogin: (() -> Void)?

    func setMenuBarOnly(_ menuBarOnly: Bool) { menuBarOnlyChanges.append(menuBarOnly) }

    func setLaunchAtLogin(_ enabled: Bool) async -> Bool {
        launchAtLoginChanges.append(enabled)
        await Task.yield()
        whileSettingLaunchAtLogin?()
        whileSettingLaunchAtLogin = nil
        return launchAtLoginSucceeds
    }
}

/// Every test reads and writes its own defaults suite, never the app's settings.
@MainActor
final class ManagedDefaultsTests: XCTestCase {
    private let parakeet = "parakeet-tdt-0.6b-v3"
    private let parakeetV2 = "parakeet-tdt-0.6b-v2"
    private var suiteName = ""
    private var defaults: UserDefaults!
    private var target: FakeManagedDefaultsTarget!
    private var cloudAllowed = true

    override func setUp() async throws {
        suiteName = "ManagedDefaultsTests.\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        target = FakeManagedDefaultsTarget()
        cloudAllowed = true
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func makeApplier() -> ManagedDefaultsApplier {
        ManagedDefaultsApplier(defaults: defaults, target: target, isCloudAllowed: { [unowned self] in cloudAllowed })
    }

    private func setProfile(
        transcription: String? = nil,
        provider: String? = nil,
        model: String? = nil,
        enabled: Bool? = nil,
        downloads: [String]? = nil,
        version: Int?
    ) {
        defaults.set(transcription, forKey: ManagedDefaults.transcriptionModelKey)
        defaults.set(provider, forKey: ManagedDefaults.enhancementProviderKey)
        defaults.set(model, forKey: ManagedDefaults.enhancementModelKey)
        defaults.set(enabled, forKey: ManagedDefaults.enhancementEnabledKey)
        defaults.set(downloads, forKey: ManagedDefaults.autoDownloadModelsKey)
        defaults.set(version, forKey: ManagedDefaults.versionKey)
    }

    private var cloudTranscriptionModel: any TranscriptionModel {
        TranscriptionModelRegistry.models.first {
            !CloudPolicy.isLocalTranscriptionProvider($0.provider) && $0.provider != .custom
                && $0.provider != .openRouter
        }!
    }

    // MARK: - Apply once

    func testAppliesOnceOnly() {
        target.downloaded = [.transcription(selectionKey: parakeet)]
        setProfile(transcription: parakeet, provider: "VoiceInk Refine", enabled: true, version: 1)

        makeApplier().apply()
        XCTAssertEqual(target.selectedModels, [parakeet])
        XCTAssertEqual(target.enhancements.count, 1)
        XCTAssertEqual(target.enhancements.first?.provider, .voiceInkRefine)
        XCTAssertEqual(target.enhancements.first?.enabled, true)
        XCTAssertEqual(defaults.integer(forKey: ManagedDefaults.appliedVersionKey), 1)

        makeApplier().apply()
        makeApplier().apply()
        XCTAssertEqual(target.selectedModels, [parakeet], "The same version must not be applied twice")
        XCTAssertEqual(target.enhancements.count, 1)
    }

    func testVersionBumpReapplies() {
        target.downloaded = [.transcription(selectionKey: parakeet)]
        setProfile(transcription: parakeet, version: 1)
        makeApplier().apply()

        target.currentTranscriptionSelectionKey = parakeetV2
        defaults.set(2, forKey: ManagedDefaults.versionKey)
        makeApplier().apply()

        XCTAssertEqual(target.selectedModels, [parakeet, parakeet])
        XCTAssertEqual(target.currentTranscriptionSelectionKey, parakeet)
        XCTAssertEqual(defaults.integer(forKey: ManagedDefaults.appliedVersionKey), 2)
    }

    func testLowerVersionDoesNotApply() {
        defaults.set(5, forKey: ManagedDefaults.appliedVersionKey)
        target.downloaded = [.transcription(selectionKey: parakeet)]
        setProfile(transcription: parakeet, version: 4)

        makeApplier().apply()

        XCTAssertEqual(target.selectedModels, [])
        XCTAssertEqual(defaults.integer(forKey: ManagedDefaults.appliedVersionKey), 5)
    }

    func testUserChangeSurvivesRelaunch() {
        target.downloaded = [.transcription(selectionKey: parakeet)]
        setProfile(transcription: parakeet, provider: "VoiceInk Refine", enabled: true, version: 1)
        makeApplier().apply()

        // The person picks another model, then VoiceInk relaunches with the same profile.
        target.currentTranscriptionSelectionKey = parakeetV2
        let relaunched = FakeManagedDefaultsTarget()
        relaunched.currentTranscriptionSelectionKey = parakeetV2
        relaunched.downloaded = target.downloaded
        target = relaunched
        makeApplier().apply()

        XCTAssertEqual(target.selectedModels, [])
        XCTAssertEqual(target.enhancements.count, 0)
        XCTAssertEqual(target.currentTranscriptionSelectionKey, parakeetV2)
    }

    func testMissingVersionAppliesNothing() {
        target.downloaded = [.transcription(selectionKey: parakeet)]
        setProfile(transcription: parakeet, downloads: [parakeet], version: nil)

        makeApplier().apply()

        XCTAssertEqual(target.selectedModels, [])
        XCTAssertNil(defaults.object(forKey: ManagedDefaults.appliedVersionKey))
    }

    func testWaitsForOnboardingBeforeApplying() {
        target.canApplySettings = false
        target.downloaded = [.transcription(selectionKey: parakeet)]
        setProfile(transcription: parakeet, downloads: ["VoiceInk Refine V1"], version: 1)

        makeApplier().apply()
        XCTAssertEqual(target.selectedModels, [])
        XCTAssertEqual(target.startedDownloads, [.voiceInkRefine], "Downloads start during onboarding")
        XCTAssertEqual(defaults.integer(forKey: ManagedDefaults.appliedVersionKey), 0)

        target.canApplySettings = true
        makeApplier().apply()
        XCTAssertEqual(target.selectedModels, [parakeet])
    }

    func testRuntimeProfileChangeApplies() async throws {
        target.downloaded = [.transcription(selectionKey: parakeet)]
        let applier = makeApplier()
        applier.start()
        defer { applier.stop() }
        XCTAssertEqual(target.selectedModels, [])

        setProfile(transcription: parakeet, version: 1)
        for _ in 0..<50 where target.selectedModels.isEmpty {
            try await Task.sleep(nanoseconds: 20_000_000)
        }

        XCTAssertEqual(target.selectedModels, [parakeet])
    }

    func testAbsentKeysChangeNothing() {
        let managed = ManagedDefaults(defaults: defaults)
        XCTAssertFalse(managed.isPresent)

        makeApplier().apply()

        XCTAssertEqual(target.selectedModels, [])
        XCTAssertEqual(target.enhancements.count, 0)
        XCTAssertEqual(target.startedDownloads, [])
        XCTAssertNil(defaults.object(forKey: ManagedDefaults.appliedVersionKey))
        XCTAssertEqual(target.recordingShortcuts, [])
    }

    // MARK: - Dock icon and Launch at Login

    /// Applies the profile the way a launch does, and waits for the Launch at Login change to finish.
    private func launch() async {
        let applier = makeApplier()
        applier.apply()
        await finishLaunchAtLogin(applier)
    }

    /// Waits for every Launch at Login change the applier starts, including one it starts after the last finishes.
    private func finishLaunchAtLogin(_ applier: ManagedDefaultsApplier) async {
        while let task = applier.launchAtLoginTask {
            await task.value
        }
    }

    /// Starts a new launch with the same settings and a fresh app.
    private func relaunchTarget() {
        target = FakeManagedDefaultsTarget()
    }

    func testDockIconAndLaunchAtLoginApplyOnce() async {
        defaults.set(true, forKey: ManagedDefaults.menuBarOnlyKey)
        defaults.set(true, forKey: ManagedDefaults.launchAtLoginKey)

        await launch()
        XCTAssertEqual(target.menuBarOnlyChanges, [true])
        XCTAssertEqual(target.launchAtLoginChanges, [true])
        XCTAssertEqual(defaults.object(forKey: ManagedDefaults.appliedMenuBarOnlyKey) as? Bool, true)
        XCTAssertEqual(defaults.object(forKey: ManagedDefaults.appliedLaunchAtLoginKey) as? Bool, true)

        await launch()
        await launch()
        XCTAssertEqual(target.menuBarOnlyChanges, [true], "The same value must not be applied twice")
        XCTAssertEqual(target.launchAtLoginChanges, [true], "The same value must not be applied twice")
    }

    func testPersonsDockIconAndLaunchAtLoginChoicesSurviveRelaunch() async {
        defaults.set(true, forKey: ManagedDefaults.menuBarOnlyKey)
        defaults.set(true, forKey: ManagedDefaults.launchAtLoginKey)
        await launch()

        // The person turns the Dock icon back on and Launch at Login off, then VoiceInk relaunches with the same
        // profile. Nothing calls back into the app to undo either choice.
        relaunchTarget()
        await launch()
        XCTAssertEqual(target.menuBarOnlyChanges, [])
        XCTAssertEqual(target.launchAtLoginChanges, [])
    }

    func testChangedProfileValueAppliesAgain() async {
        defaults.set(true, forKey: ManagedDefaults.menuBarOnlyKey)
        defaults.set(true, forKey: ManagedDefaults.launchAtLoginKey)
        await launch()

        defaults.set(false, forKey: ManagedDefaults.menuBarOnlyKey)
        defaults.set(false, forKey: ManagedDefaults.launchAtLoginKey)
        await launch()
        XCTAssertEqual(target.menuBarOnlyChanges, [true, false])
        XCTAssertEqual(target.launchAtLoginChanges, [true, false])

        defaults.set(true, forKey: ManagedDefaults.menuBarOnlyKey)
        defaults.set(true, forKey: ManagedDefaults.launchAtLoginKey)
        await launch()
        XCTAssertEqual(target.menuBarOnlyChanges, [true, false, true])
        XCTAssertEqual(target.launchAtLoginChanges, [true, false, true])
    }

    func testAbsentDockIconAndLaunchAtLoginKeysChangeNothing() async {
        await launch()

        XCTAssertEqual(target.menuBarOnlyChanges, [])
        XCTAssertEqual(target.launchAtLoginChanges, [])
        XCTAssertNil(defaults.object(forKey: ManagedDefaults.appliedMenuBarOnlyKey))
        XCTAssertNil(defaults.object(forKey: ManagedDefaults.appliedLaunchAtLoginKey))
    }

    func testDockIconAndLaunchAtLoginIgnoreTheVersion() async {
        // A version alone applies neither, and bumping it doesn't apply them again.
        setProfile(version: 1)
        await launch()
        XCTAssertEqual(target.menuBarOnlyChanges, [])
        XCTAssertEqual(target.launchAtLoginChanges, [])

        defaults.set(true, forKey: ManagedDefaults.menuBarOnlyKey)
        defaults.set(true, forKey: ManagedDefaults.launchAtLoginKey)
        await launch()
        XCTAssertEqual(target.menuBarOnlyChanges, [true])
        XCTAssertEqual(target.launchAtLoginChanges, [true])

        defaults.set(2, forKey: ManagedDefaults.versionKey)
        await launch()
        defaults.set(3, forKey: ManagedDefaults.appliedVersionKey)
        defaults.set(5, forKey: ManagedDefaults.versionKey)
        await launch()
        XCTAssertEqual(target.menuBarOnlyChanges, [true])
        XCTAssertEqual(target.launchAtLoginChanges, [true])
    }

    func testDockIconAndLaunchAtLoginApplyWithoutAVersion() async {
        defaults.set(true, forKey: ManagedDefaults.menuBarOnlyKey)
        defaults.set(true, forKey: ManagedDefaults.launchAtLoginKey)

        await launch()

        XCTAssertNil(defaults.object(forKey: ManagedDefaults.versionKey))
        XCTAssertEqual(target.menuBarOnlyChanges, [true])
        XCTAssertEqual(target.launchAtLoginChanges, [true])
    }

    func testFailedLaunchAtLoginIsTriedAgainAtTheNextLaunch() async {
        defaults.set(true, forKey: ManagedDefaults.launchAtLoginKey)
        target.launchAtLoginSucceeds = false
        await launch()
        XCTAssertEqual(target.launchAtLoginChanges, [true])
        XCTAssertNil(defaults.object(forKey: ManagedDefaults.appliedLaunchAtLoginKey))

        relaunchTarget()
        await launch()
        XCTAssertEqual(target.launchAtLoginChanges, [true])
        XCTAssertEqual(defaults.object(forKey: ManagedDefaults.appliedLaunchAtLoginKey) as? Bool, true)
    }

    func testDockIconAndLaunchAtLoginWaitForOnboarding() async {
        target.canApplySettings = false
        defaults.set(true, forKey: ManagedDefaults.menuBarOnlyKey)
        defaults.set(true, forKey: ManagedDefaults.launchAtLoginKey)
        await launch()
        XCTAssertEqual(target.menuBarOnlyChanges, [])
        XCTAssertEqual(target.launchAtLoginChanges, [])

        target.canApplySettings = true
        await launch()
        XCTAssertEqual(target.menuBarOnlyChanges, [true])
        XCTAssertEqual(target.launchAtLoginChanges, [true])
    }

    func testRuntimeDockIconChangeApplies() async throws {
        let applier = makeApplier()
        applier.start()
        defer { applier.stop() }

        defaults.set(true, forKey: ManagedDefaults.menuBarOnlyKey)
        for _ in 0..<50 where target.menuBarOnlyChanges.isEmpty {
            try await Task.sleep(nanoseconds: 20_000_000)
        }

        XCTAssertEqual(target.menuBarOnlyChanges, [true])
    }

    func testProfileChangeDuringALaunchAtLoginChangeAppliesWhenItFinishes() async {
        defaults.set(true, forKey: ManagedDefaults.launchAtLoginKey)
        target.whileSettingLaunchAtLogin = { [defaults] in
            defaults?.set(false, forKey: ManagedDefaults.launchAtLoginKey)
        }
        let applier = makeApplier()

        applier.apply()
        await finishLaunchAtLogin(applier)

        XCTAssertEqual(target.launchAtLoginChanges, [true, false])
        XCTAssertEqual(defaults.object(forKey: ManagedDefaults.appliedLaunchAtLoginKey) as? Bool, false)
    }

    func testFailedLaunchAtLoginIsTriedOnlyOncePerLaunch() async {
        defaults.set(true, forKey: ManagedDefaults.launchAtLoginKey)
        target.launchAtLoginSucceeds = false
        let applier = makeApplier()

        applier.apply()
        await finishLaunchAtLogin(applier)
        applier.apply()
        await finishLaunchAtLogin(applier)
        XCTAssertEqual(target.launchAtLoginChanges, [true], "A failed value must not be retried in the same run")

        // A different value from the profile is still applied in the same run.
        target.launchAtLoginSucceeds = true
        defaults.set(false, forKey: ManagedDefaults.launchAtLoginKey)
        applier.apply()
        await finishLaunchAtLogin(applier)
        XCTAssertEqual(target.launchAtLoginChanges, [true, false])
    }

    func testFinishingOnboardingAppliesDockIconAndLaunchAtLogin() async throws {
        target.canApplySettings = false
        defaults.set(true, forKey: ManagedDefaults.menuBarOnlyKey)
        defaults.set(true, forKey: ManagedDefaults.launchAtLoginKey)
        let applier = makeApplier()
        applier.start()
        defer { applier.stop() }
        await finishLaunchAtLogin(applier)
        XCTAssertEqual(target.menuBarOnlyChanges, [])
        XCTAssertEqual(target.launchAtLoginChanges, [])

        target.canApplySettings = true
        defaults.set(true, forKey: OnboardingSettings.completedV2Key)
        for _ in 0..<50 where target.launchAtLoginChanges.isEmpty {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        await finishLaunchAtLogin(applier)

        XCTAssertEqual(target.menuBarOnlyChanges, [true])
        XCTAssertEqual(target.launchAtLoginChanges, [true])
    }

    // MARK: - Recording shortcut

    private var rightOption: Shortcut { ManagedDefaultsResolution.shortcut(named: "rightOption")! }

    func testShortcutNameResolvesToItsKey() {
        XCTAssertEqual(rightOption.kind, .modifierOnly)
        XCTAssertEqual(rightOption.keyCode, 61, "Right Option")
        XCTAssertEqual(rightOption.modifierFlags, [.option])
        XCTAssertEqual(ManagedDefaultsResolution.shortcut(named: "RightOption"), rightOption)
        for name in ShortcutMigration.presetShortcutNames {
            XCTAssertNotNil(ManagedDefaultsResolution.shortcut(named: name), name)
        }
    }

    func testUnknownShortcutIsIgnoredWithAMessage() {
        defaults.set("capsLock", forKey: ManagedDefaults.shortcutKey)
        defaults.set(1, forKey: ManagedDefaults.versionKey)

        let resolution = ManagedDefaultsResolution(
            ManagedDefaults(defaults: defaults), transcriptionModels: target.transcriptionModels, isCloudAllowed: true,
            voiceInkRefineUnavailableReason: nil, managedEndpoint: nil)
        XCTAssertNil(resolution.shortcut)
        XCTAssertTrue(resolution.ignored.contains { $0.contains("DefaultShortcut capsLock is not a shortcut name") })

        makeApplier().apply()
        XCTAssertEqual(target.recordingShortcuts, [])
    }

    func testShortcutAppliesWhenThePersonHasNotChosenOne() {
        defaults.set("rightOption", forKey: ManagedDefaults.shortcutKey)
        defaults.set(1, forKey: ManagedDefaults.versionKey)

        makeApplier().apply()
        makeApplier().apply()

        XCTAssertEqual(target.recordingShortcuts, [rightOption], "The same version must not be applied twice")
    }

    func testPersonsOwnShortcutIsKeptEvenAfterAVersionBump() {
        target.hasChosenRecordingShortcut = true
        defaults.set("rightOption", forKey: ManagedDefaults.shortcutKey)
        defaults.set(1, forKey: ManagedDefaults.versionKey)
        makeApplier().apply()

        defaults.set(2, forKey: ManagedDefaults.versionKey)
        makeApplier().apply()

        XCTAssertEqual(target.recordingShortcuts, [])
        XCTAssertEqual(defaults.integer(forKey: ManagedDefaults.appliedVersionKey), 2)
    }

    func testShortcutWaitsForAVersion() {
        defaults.set("rightOption", forKey: ManagedDefaults.shortcutKey)
        makeApplier().apply()
        XCTAssertEqual(target.recordingShortcuts, [])
    }

    func testShortcutAloneIsNotManagedSetup() {
        defaults.set("rightOption", forKey: ManagedDefaults.shortcutKey)
        XCTAssertFalse(ManagedDefaults(defaults: defaults).isPresent)
        XCTAssertFalse(OnboardingCoordinator(defaults: defaults).isManagedSetup)
    }

    // MARK: - Cloud block

    func testCloudDefaultsIgnoredWhileCloudIsOff() {
        cloudAllowed = false
        let cloudModel = cloudTranscriptionModel
        setProfile(transcription: cloudModel.selectionKey, provider: "Groq", model: "llama", enabled: true, version: 1)

        let resolution = ManagedDefaultsResolution(
            ManagedDefaults(defaults: defaults), transcriptionModels: target.transcriptionModels, isCloudAllowed: false,
            voiceInkRefineUnavailableReason: nil)
        XCTAssertNil(resolution.transcriptionModel)
        XCTAssertNil(resolution.enhancementProvider)
        XCTAssertNil(resolution.enhancementEnabled, "Enhancement isn't turned on without the chosen provider")
        XCTAssertEqual(resolution.ignored.count, 3, "\(resolution.ignored)")

        makeApplier().apply()

        XCTAssertEqual(target.selectedModels, [])
        XCTAssertEqual(target.enhancements.count, 0)
        XCTAssertEqual(defaults.integer(forKey: ManagedDefaults.appliedVersionKey), 1)
    }

    func testTurningEnhancementOffAppliesEvenWhenTheProviderIsBlocked() {
        cloudAllowed = false
        setProfile(provider: "Groq", enabled: false, version: 1)

        makeApplier().apply()

        XCTAssertEqual(target.enhancements.count, 1)
        XCTAssertNil(target.enhancements.first?.provider)
        XCTAssertEqual(target.enhancements.first?.enabled, false)
    }

    // MARK: - VoiceInk Refine memory requirement

    func testRefineDefaultsSkippedOnAMacThatCantRunIt() {
        target.voiceInkRefineUnavailableReason = "Requires at least 16 GB of memory."
        target.downloaded = [.transcription(selectionKey: parakeet)]
        setProfile(
            transcription: parakeet, provider: "VoiceInk Refine", enabled: true,
            downloads: [parakeet, "VoiceInk Refine V1"], version: 1)

        let resolution = ManagedDefaultsResolution(
            ManagedDefaults(defaults: defaults), transcriptionModels: target.transcriptionModels, isCloudAllowed: true,
            voiceInkRefineUnavailableReason: target.voiceInkRefineUnavailableReason)
        XCTAssertNil(resolution.enhancementProvider)
        XCTAssertNil(resolution.enhancementEnabled)
        XCTAssertEqual(resolution.downloads, [.transcription(selectionKey: parakeet)])
        XCTAssertEqual(resolution.ignored.count, 3, "\(resolution.ignored)")
        XCTAssertTrue(
            resolution.ignored.allSatisfy { $0.contains("16 GB") || $0.contains("wasn't applied") }, "\(resolution.ignored)")

        makeApplier().apply()

        XCTAssertEqual(target.startedDownloads, [], "Refine isn't downloaded, and Parakeet is already on disk")
        XCTAssertEqual(target.enhancements.count, 0, "Enhancement stays as it was")
        XCTAssertEqual(target.selectedModels, [parakeet], "The transcription default still applies")
    }

    func testRefineDefaultsAppliedOnAMacThatCanRunIt() {
        target.downloaded = [.transcription(selectionKey: parakeet)]
        setProfile(provider: "VoiceInk Refine", enabled: true, downloads: ["VoiceInk Refine V1"], version: 1)

        makeApplier().apply()

        XCTAssertEqual(target.startedDownloads, [.voiceInkRefine])
        XCTAssertEqual(target.enhancements.first?.provider, .voiceInkRefine)
        XCTAssertEqual(target.enhancements.first?.enabled, true)
    }

    func testCloudDefaultsAppliedWhenCloudIsAllowed() {
        let cloudModel = cloudTranscriptionModel
        setProfile(transcription: cloudModel.selectionKey, provider: "Groq", model: "llama", version: 1)

        makeApplier().apply()

        XCTAssertEqual(target.selectedModels, [cloudModel.selectionKey], "Cloud models need no download")
        XCTAssertEqual(target.enhancements.first?.provider, .groq)
        XCTAssertEqual(target.enhancements.first?.model, "llama")
    }

    func testLocalProvidersAllowedWhileCloudIsOff() {
        let resolution = ManagedDefaultsResolution(
            ManagedDefaults(transcriptionModel: parakeet, enhancementProvider: "voiceink refine", enhancementModel: "other"),
            transcriptionModels: target.transcriptionModels,
            isCloudAllowed: false,
            voiceInkRefineUnavailableReason: nil
        )
        XCTAssertEqual(resolution.transcriptionModel?.selectionKey, parakeet)
        XCTAssertEqual(resolution.enhancementProvider, .voiceInkRefine)
        XCTAssertEqual(resolution.enhancementModel, ManagedDefaults.voiceInkRefineModel.rawValue, "Managed defaults always use the managed Refine model")
        XCTAssertEqual(resolution.ignored, [])
    }

    // MARK: - Organization AI endpoint

    private func setManagedEndpoint(_ url: String = "https://ai.example.com/v1", name: String? = nil) {
        defaults.set(url, forKey: ManagedAIEndpoint.endpointURLKey)
        defaults.set("voiceink-cleanup", forKey: ManagedAIEndpoint.modelKey)
        defaults.set(name, forKey: ManagedAIEndpoint.providerNameKey)
    }

    func testManagedProviderBecomesTheDefaultWhenItsEndpointIsSet() {
        cloudAllowed = false
        setManagedEndpoint()
        setProfile(provider: "Managed", model: "ignored-model", enabled: true, version: 1)

        makeApplier().apply()

        XCTAssertEqual(target.enhancements.count, 1)
        XCTAssertEqual(target.enhancements.first?.provider, .managed)
        XCTAssertEqual(target.enhancements.first?.model, "voiceink-cleanup", "The organization sets the managed model")
        XCTAssertEqual(target.enhancements.first?.enabled, true)
    }

    func testManagedProviderMatchesItsDisplayName() {
        setManagedEndpoint(name: "Example AI")
        setProfile(provider: "example ai", enabled: true, version: 1)

        makeApplier().apply()

        XCTAssertEqual(target.enhancements.first?.provider, .managed)
    }

    func testManagedProviderNameCantTakeOverABuiltInProvider() {
        let endpoint = ManagedAIEndpoint(
            baseURL: URL(string: "https://ai.example.com/v1")!, model: "voiceink-cleanup", providerName: "OpenAI")

        XCTAssertEqual(ManagedDefaultsResolution.enhancementProvider(named: "OpenAI", managedEndpoint: endpoint), .openAI)
        XCTAssertEqual(ManagedDefaultsResolution.enhancementProvider(named: "openai", managedEndpoint: endpoint), .openAI)
        XCTAssertEqual(ManagedDefaultsResolution.enhancementProvider(named: "Managed", managedEndpoint: endpoint), .managed)
        XCTAssertNil(
            ManagedDefaultsResolution.enhancementProvider(
                named: "Deepgram",
                managedEndpoint: ManagedAIEndpoint(
                    baseURL: endpoint.baseURL, model: endpoint.model, providerName: "Deepgram")),
            "A transcription-only provider's name doesn't become the managed provider either"
        )

        setManagedEndpoint(name: "OpenAI")
        setProfile(provider: "OpenAI", enabled: true, version: 1)
        makeApplier().apply()
        XCTAssertEqual(target.enhancements.first?.provider, .openAI)
    }

    func testManagedProviderFallsBackToRefineWithoutAnEndpoint() {
        cloudAllowed = false
        setProfile(provider: "Managed", enabled: true, version: 1)

        let resolution = ManagedDefaultsResolution(
            ManagedDefaults(defaults: defaults), transcriptionModels: target.transcriptionModels, isCloudAllowed: false,
            voiceInkRefineUnavailableReason: nil, managedEndpoint: nil)
        XCTAssertEqual(resolution.enhancementProvider, .voiceInkRefine)
        XCTAssertEqual(resolution.enhancementModel, ManagedDefaults.voiceInkRefineModel.rawValue)
        XCTAssertEqual(resolution.enhancementEnabled, true)
        XCTAssertEqual(resolution.ignored.count, 1, "\(resolution.ignored)")

        makeApplier().apply()
        XCTAssertEqual(target.enhancements.first?.provider, .voiceInkRefine)
    }

    func testManagedProviderOverPlainHTTPFallsBackWhileCloudIsOff() {
        cloudAllowed = false
        setManagedEndpoint("http://ai.example.com/v1")
        target.voiceInkRefineUnavailableReason = "Requires at least 16 GB of memory."
        setProfile(provider: "Managed", enabled: true, version: 1)

        makeApplier().apply()

        XCTAssertEqual(target.enhancements.count, 0, "No usable provider, so enhancement isn't turned on")
        XCTAssertEqual(defaults.integer(forKey: ManagedDefaults.appliedVersionKey), 1)
    }

    func testRefineStaysAValidDefaultNextToAManagedEndpoint() {
        cloudAllowed = false
        setManagedEndpoint()
        setProfile(provider: "VoiceInk Refine", enabled: true, version: 1)

        makeApplier().apply()

        XCTAssertEqual(target.enhancements.first?.provider, .voiceInkRefine)
    }

    // MARK: - Provider lock

    func testProviderLockAppliesOnEveryLaunchWithoutAVersion() {
        cloudAllowed = false
        setManagedEndpoint()
        setProfile(provider: "Managed", version: nil)
        defaults.set(true, forKey: EnhancementProviderLock.key)

        makeApplier().apply()
        makeApplier().apply()

        XCTAssertEqual(target.locks, Array(repeating: EnhancementProviderLock(provider: .managed, model: "voiceink-cleanup"), count: 2))
        XCTAssertTrue(target.enhancements.isEmpty, "The lock doesn't write the default mode or the on/off switch")
    }

    func testProviderLockFallsBackToRefineWhenTheEndpointIsMissing() {
        cloudAllowed = false
        setProfile(provider: "Managed", version: nil)
        defaults.set(true, forKey: EnhancementProviderLock.key)

        makeApplier().apply()

        XCTAssertEqual(target.locks.map(\.provider), [.voiceInkRefine])
    }

    func testProviderLockWaitsForOnboarding() {
        setManagedEndpoint()
        setProfile(provider: "Managed", version: nil)
        defaults.set(true, forKey: EnhancementProviderLock.key)
        target.canApplySettings = false

        makeApplier().apply()

        XCTAssertTrue(target.locks.isEmpty)
    }

    func testNoProviderLockWithoutTheKey() {
        setManagedEndpoint()
        setProfile(provider: "Managed", enabled: true, version: 1)

        makeApplier().apply()

        XCTAssertTrue(target.locks.isEmpty)
        XCTAssertEqual(target.enhancements.first?.provider, .managed)
    }

    // MARK: - Downloads

    func testAutoDownloadListResolution() {
        let cloudID = cloudTranscriptionModel.selectionKey
        let resolution = ManagedDefaultsResolution(
            ManagedDefaults(autoDownloadModels: [
                parakeet, "VoiceInk Refine V1", "apple-speech", "no-such-model", cloudID, parakeet, "VoiceInk Refine",
            ]),
            transcriptionModels: target.transcriptionModels,
            isCloudAllowed: true,
            voiceInkRefineUnavailableReason: nil
        )

        XCTAssertEqual(resolution.downloads, [.transcription(selectionKey: parakeet), .voiceInkRefine])
        XCTAssertEqual(resolution.ignored.count, 3, "\(resolution.ignored)")
    }

    func testDownloadsStartOnlyForMissingModelsAndRetryNextLaunch() {
        target.downloaded = [.transcription(selectionKey: parakeetV2)]
        target.downloading = [.voiceInkRefine]
        setProfile(downloads: [parakeet, parakeetV2, "VoiceInk Refine V1"], version: nil)

        makeApplier().apply()
        XCTAssertEqual(target.startedDownloads, [.transcription(selectionKey: parakeet)])

        // The download failed, so the next launch starts it again.
        target.downloading = []
        makeApplier().apply()
        XCTAssertEqual(
            target.startedDownloads,
            [.transcription(selectionKey: parakeet), .transcription(selectionKey: parakeet), .voiceInkRefine]
        )
    }

    func testSwitchesToDefaultModelWhenItsDownloadFinishes() {
        setProfile(transcription: parakeet, downloads: [parakeet], version: 1)
        let applier = makeApplier()
        applier.apply()

        XCTAssertEqual(target.selectedModels, [], "Keep the current model until the download finishes")
        XCTAssertEqual(target.currentTranscriptionSelectionKey, "apple-speech")
        XCTAssertEqual(defaults.integer(forKey: ManagedDefaults.appliedVersionKey), 1)

        applier.switchToPendingTranscriptionModel()
        XCTAssertEqual(target.selectedModels, [])

        target.downloaded = [.transcription(selectionKey: parakeet)]
        applier.switchToPendingTranscriptionModel()
        XCTAssertEqual(target.selectedModels, [parakeet])

        applier.switchToPendingTranscriptionModel()
        XCTAssertEqual(target.selectedModels, [parakeet], "Switches once")
    }

    func testNoSwitchAfterThePersonPicksAnotherModel() {
        setProfile(transcription: parakeet, version: 1)
        let applier = makeApplier()
        applier.apply()

        target.currentTranscriptionSelectionKey = parakeetV2
        target.downloaded = [.transcription(selectionKey: parakeet)]
        applier.switchToPendingTranscriptionModel()

        XCTAssertEqual(target.selectedModels, [])
        XCTAssertNil(defaults.string(forKey: ManagedDefaults.pendingTranscriptionModelKey))
    }

    func testNoSwitchAfterTheOrganizationChangesTheDefault() {
        setProfile(transcription: parakeet, version: 1)
        let applier = makeApplier()
        applier.apply()

        defaults.set(parakeetV2, forKey: ManagedDefaults.transcriptionModelKey)
        target.downloaded = [.transcription(selectionKey: parakeet)]
        applier.switchToPendingTranscriptionModel()

        XCTAssertEqual(target.selectedModels, [])
    }

    // MARK: - Onboarding

    func testOnboardingKeepsEveryStepWithoutManagedDefaults() {
        let coordinator = OnboardingCoordinator(defaults: defaults)

        XCTAssertFalse(coordinator.isManagedSetup)
        XCTAssertEqual(coordinator.stageAfterMicrophone, .model)
        XCTAssertEqual(coordinator.stageBeforeExperience, .api)
        XCTAssertFalse(coordinator.skipsAPISetup)
        XCTAssertFalse(coordinator.isTranscriptionSetupReady(isTranscriptionModelDownloaded: false))
    }

    func testOnboardingSkipsModelAndAPIKeyStepsWhenTheManagedModelIsReady() {
        defaults.set(parakeetV2, forKey: ManagedDefaults.transcriptionModelKey)
        let coordinator = OnboardingCoordinator(defaults: defaults)
        coordinator.usableTranscriptionModelKeys = [parakeetV2]

        XCTAssertTrue(coordinator.isManagedSetup)
        XCTAssertEqual(coordinator.stageAfterMicrophone, .experience)
        XCTAssertEqual(coordinator.stageBeforeExperience, .microphone)
        XCTAssertTrue(coordinator.skipsAPISetup)
        XCTAssertTrue(coordinator.isTranscriptionSetupReady(isTranscriptionModelDownloaded: false))
        XCTAssertEqual(coordinator.selectedOnboardingTranscriptionModelName, parakeetV2)
        XCTAssertFalse(coordinator.activeExperienceSteps.isEmpty)
        XCTAssertTrue(coordinator.activeExperienceSteps.allSatisfy { !$0.requiresVerifiedAPIProvider })
    }

    func testManagedOnboardingWaitsOnTheModelStepWhileTheModelDownloads() {
        defaults.set(parakeetV2, forKey: ManagedDefaults.transcriptionModelKey)
        let coordinator = OnboardingCoordinator(defaults: defaults)
        coordinator.usableTranscriptionModelKeys = ["apple-speech"]

        XCTAssertNil(coordinator.managedOnboardingTranscriptionModel, "Apple Speech isn't a downloaded fallback")
        XCTAssertFalse(coordinator.isTranscriptionSetupReady(isTranscriptionModelDownloaded: true))
        XCTAssertEqual(coordinator.stageAfterMicrophone, .model)
        XCTAssertEqual(coordinator.requiredTranscriptionModel?.name, parakeetV2, "The model step shows this download")
        XCTAssertEqual(coordinator.transcriptionSetupKind, .local)
        XCTAssertEqual(coordinator.stageAfterModel, .experience)

        // The download finishes.
        coordinator.usableTranscriptionModelKeys.insert(parakeetV2)
        XCTAssertTrue(coordinator.isTranscriptionSetupReady(isTranscriptionModelDownloaded: false))
        XCTAssertEqual(coordinator.selectedOnboardingTranscriptionModelName, parakeetV2)
    }

    func testManagedOnboardingFallsBackToADownloadedLocalModel() {
        defaults.set(parakeetV2, forKey: ManagedDefaults.transcriptionModelKey)
        let coordinator = OnboardingCoordinator(defaults: defaults)
        coordinator.usableTranscriptionModelKeys = [parakeet]

        XCTAssertEqual(coordinator.managedOnboardingTranscriptionModel?.selectionKey, parakeet)
        XCTAssertTrue(coordinator.isTranscriptionSetupReady(isTranscriptionModelDownloaded: false))
        XCTAssertEqual(coordinator.stageAfterMicrophone, .experience)
        XCTAssertEqual(coordinator.selectedOnboardingTranscriptionModelName, parakeet, "Practice uses the fallback")
    }

    func testNoModelStepWhenOnlyEnhancementIsManagedAndParakeetIsReady() {
        defaults.set("VoiceInk Refine", forKey: ManagedDefaults.enhancementProviderKey)
        let coordinator = OnboardingCoordinator(defaults: defaults)
        XCTAssertEqual(coordinator.stageAfterMicrophone, .model, "Nothing downloaded yet")

        coordinator.usableTranscriptionModelKeys = [parakeet]
        XCTAssertEqual(coordinator.stageAfterMicrophone, .experience)
        XCTAssertEqual(coordinator.selectedOnboardingTranscriptionModelName, parakeet)
    }

    // MARK: - Onboarding progress

    func testProgressCountsOnlyTheStepsManagedSetupShows() {
        // Upstream with the API step skipped has the same practice steps as managed setup.
        let skipped = OnboardingCoordinator(defaults: defaults)
        skipped.hasSkippedAPISetup = true
        let upstreamTotal = skipped.totalStepCount
        defaults.removeObject(forKey: OnboardingStorageKeys.skippedAPISetup)

        defaults.set(parakeetV2, forKey: ManagedDefaults.transcriptionModelKey)
        defaults.set(OnboardingStage.experience.rawValue, forKey: OnboardingStorageKeys.stage)
        defaults.set(0, forKey: OnboardingStorageKeys.experienceIndex)
        let ready = OnboardingCoordinator(defaults: defaults)
        ready.usableTranscriptionModelKeys = [parakeetV2]
        XCTAssertEqual(ready.activeExperienceSteps.count, skipped.activeExperienceSteps.count)
        XCTAssertEqual(ready.totalStepCount, upstreamTotal - 2, "No model step and no API key step")
        XCTAssertEqual(ready.currentStepNumber, 3, "The first practice step follows the microphone step")

        defaults.set(OnboardingStage.model.rawValue, forKey: OnboardingStorageKeys.stage)
        let waiting = OnboardingCoordinator(defaults: defaults)
        XCTAssertEqual(waiting.totalStepCount, upstreamTotal - 1, "The model step counts while it shows")
        XCTAssertEqual(waiting.currentStepNumber, 3)
    }

    func testProgressDoesNotRepeatAStepAfterTheModelStep() {
        defaults.set(parakeetV2, forKey: ManagedDefaults.transcriptionModelKey)
        let coordinator = OnboardingCoordinator(defaults: defaults)
        coordinator.storedStage = OnboardingStage.model.rawValue
        let total = coordinator.totalStepCount
        XCTAssertEqual(coordinator.currentStepNumber, 3)

        // The download finishes and Continue goes to the first practice step.
        coordinator.usableTranscriptionModelKeys = [parakeetV2]
        coordinator.experienceStepIndex = 0
        coordinator.storedStage = OnboardingStage.experience.rawValue
        XCTAssertEqual(coordinator.currentStepNumber, 4)
        XCTAssertEqual(coordinator.totalStepCount, total)

        // Also after a relaunch.
        let relaunched = OnboardingCoordinator(defaults: defaults)
        relaunched.usableTranscriptionModelKeys = [parakeetV2]
        XCTAssertEqual(relaunched.currentStepNumber, 4)
    }

    // MARK: - Managed model step

    func testModelStepShowsTheOrganizationsWhisperModel() {
        defaults.set("ggml-base.en", forKey: ManagedDefaults.transcriptionModelKey)
        let coordinator = OnboardingCoordinator(defaults: defaults)

        let content = coordinator.managedModelStepContent
        XCTAssertTrue(content?.model is WhisperModel)
        XCTAssertEqual(content?.model.selectionKey, "ggml-base.en")
        XCTAssertEqual(content?.isOrganizationChoice, true)
        XCTAssertNil(coordinator.requiredTranscriptionModel, "No Parakeet card stands in for the Whisper model")
        XCTAssertEqual(coordinator.stageAfterMicrophone, .model)

        coordinator.usableTranscriptionModelKeys = ["ggml-base.en"]
        XCTAssertEqual(coordinator.stageAfterMicrophone, .experience)
        XCTAssertEqual(coordinator.selectedOnboardingTranscriptionModelName, "ggml-base.en")
    }

    func testModelStepShowsTheOrganizationsTranscribeCppModel() {
        defaults.set("cohere-transcribe", forKey: ManagedDefaults.transcriptionModelKey)
        let content = OnboardingCoordinator(defaults: defaults).managedModelStepContent
        XCTAssertTrue(content?.model is TranscribeCppModel)
        XCTAssertEqual(content?.isOrganizationChoice, true)
    }

    func testModelStepShowsTheOrganizationsParakeetModel() {
        defaults.set(parakeetV2, forKey: ManagedDefaults.transcriptionModelKey)
        let coordinator = OnboardingCoordinator(defaults: defaults)
        XCTAssertEqual(coordinator.managedModelStepContent?.model.selectionKey, parakeetV2)
        XCTAssertEqual(coordinator.managedModelStepContent?.isOrganizationChoice, true)
        XCTAssertEqual(coordinator.requiredTranscriptionModel?.name, parakeetV2)
    }

    func testModelStepFallsBackToParakeetWithoutClaimingTheOrganizationChoseIt() {
        defaults.set("VoiceInk Refine", forKey: ManagedDefaults.enhancementProviderKey)
        let enhancementOnly = OnboardingCoordinator(defaults: defaults).managedModelStepContent
        XCTAssertEqual(enhancementOnly?.model.selectionKey, StarterModeFactory.defaultTranscriptionModelName)
        XCTAssertEqual(enhancementOnly?.isOrganizationChoice, false)

        defaults.set("apple-speech", forKey: ManagedDefaults.transcriptionModelKey)
        let noDownload = OnboardingCoordinator(defaults: defaults).managedModelStepContent
        XCTAssertEqual(noDownload?.model.selectionKey, StarterModeFactory.defaultTranscriptionModelName)
        XCTAssertEqual(noDownload?.isOrganizationChoice, false)
    }

    func testNoManagedModelStepContentWithoutAProfile() {
        XCTAssertNil(OnboardingCoordinator(defaults: defaults).managedModelStepContent)
    }

    func testOnboardingSkipsWhenOnlyEnhancementIsManaged() {
        defaults.set("VoiceInk Refine", forKey: ManagedDefaults.enhancementProviderKey)
        XCTAssertTrue(OnboardingCoordinator(defaults: defaults).isManagedSetup)
    }

    func testVersionAloneIsNotManagedSetup() {
        defaults.set(3, forKey: ManagedDefaults.versionKey)
        XCTAssertFalse(OnboardingCoordinator(defaults: defaults).isManagedSetup)
    }
}

/// Checks the connection to the running app: the default mode, the global model choice, and the AI service. Runs
/// in the test host's own settings domain and restores every key it touches.
@MainActor
final class LiveManagedDefaultsTargetTests: XCTestCase {
    private let preferences = TestPreferences.defaults
    private var savedConfigurations: [ModeConfig] = []
    private var modelsDirectory: URL!

    override func setUp() async throws {
        TestPreferences.reset()
        savedConfigurations = ModeManager.shared.configurations
        modelsDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDown() async throws {
        ModeManager.shared.replaceConfigurations(savedConfigurations)
        TestPreferences.reset()
        try? FileManager.default.removeItem(at: modelsDirectory)
    }

    private final class FakeMenuBarOnlySetting: MenuBarOnlySetting {
        var changes: [Bool] = []
        func setMenuBarOnlyKeepingWindows(_ menuBarOnly: Bool) { changes.append(menuBarOnly) }
    }

    private let menuBar = FakeMenuBarOnlySetting()

    private func makeTarget(launchAtLoginManager: LaunchAtLoginManager? = nil) -> LiveManagedDefaultsTarget {
        let whisper = WhisperModelManager(modelsDirectory: modelsDirectory)
        let fluidAudio = FluidAudioModelManager()
        return LiveManagedDefaultsTarget(
            transcriptionModelManager: TranscriptionModelManager(
                whisperModelManager: whisper, fluidAudioModelManager: fluidAudio),
            whisperModelManager: whisper,
            fluidAudioModelManager: fluidAudio,
            aiService: AIService(),
            menuBarManager: menuBar,
            launchAtLoginManager: launchAtLoginManager
        )
    }

    func testDockIconGoesThroughTheMenuBarManagerAndKeepsWindows() {
        let target = makeTarget()

        target.setMenuBarOnly(true)
        target.setMenuBarOnly(false)

        XCTAssertEqual(menuBar.changes, [true, false])
    }

    func testLaunchAtLoginGoesThroughTheLaunchAtLoginManager() async {
        let loginItem = FakeLoginItem(status: .notRegistered)
        let target = makeTarget(launchAtLoginManager: LaunchAtLoginManager(loginItem: loginItem))

        let succeeded = await target.setLaunchAtLogin(true)

        XCTAssertTrue(succeeded)
        XCTAssertEqual(loginItem.status, .enabled)
    }

    func testRecordingShortcutCountsAsChosenWhenSetOrRemoved() throws {
        // ShortcutStore keeps the shortcut in the app's own settings. Write the stored values directly, so no
        // shortcut change is announced to the running app, and put the previous values back.
        let standard = UserDefaults.standard
        let key = ShortcutAction.primaryRecording.userDefaultsKey
        let clearedKey = key + "_cleared"
        let savedShortcut = standard.object(forKey: key)
        let savedCleared = standard.object(forKey: clearedKey)
        defer {
            standard.set(savedShortcut, forKey: key)
            standard.set(savedCleared, forKey: clearedKey)
        }
        let target = makeTarget()

        standard.removeObject(forKey: key)
        standard.removeObject(forKey: clearedKey)
        XCTAssertFalse(target.hasChosenRecordingShortcut)

        let shortcut = try XCTUnwrap(ShortcutMigration.presetShortcut(named: "rightCommand"))
        standard.set(try JSONEncoder().encode(shortcut), forKey: key)
        XCTAssertTrue(target.hasChosenRecordingShortcut)

        standard.removeObject(forKey: key)
        standard.set(true, forKey: clearedKey)
        XCTAssertTrue(target.hasChosenRecordingShortcut, "Removing the shortcut on purpose is a choice too")
    }

    func testWritesDefaultsIntoTheDefaultMode() throws {
        let other = ModeConfig(name: "Other", isAIEnhancementEnabled: false, selectedTranscriptionModelName: "x")
        let dictation = ModeConfig(
            name: "Dictation", isAIEnhancementEnabled: false, selectedTranscriptionModelName: "apple-speech",
            isDefault: true)
        ModeManager.shared.replaceConfigurations([other, dictation])
        let target = makeTarget()
        let parakeet = try XCTUnwrap(
            TranscriptionModelRegistry.models.first { $0.selectionKey == "parakeet-tdt-0.6b-v2" })

        target.selectTranscriptionModel(parakeet)
        target.applyEnhancement(provider: .voiceInkRefine, model: ManagedDefaults.voiceInkRefineModel.rawValue, enabled: true)

        let mode = try XCTUnwrap(ModeManager.shared.getConfiguration(with: dictation.id))
        XCTAssertEqual(mode.selectedTranscriptionModelName, "parakeet-tdt-0.6b-v2")
        XCTAssertEqual(mode.selectedAIProvider, "VoiceInk Refine")
        XCTAssertEqual(mode.selectedAIModel, ManagedDefaults.voiceInkRefineModel.rawValue)
        XCTAssertTrue(mode.isAIEnhancementEnabled)
        XCTAssertEqual(mode.selectedPrompt, PromptTemplates.defaultPromptId.uuidString)
        XCTAssertEqual(preferences.string(forKey: "CurrentTranscriptionModel"), "parakeet-tdt-0.6b-v2")
        XCTAssertEqual(preferences.string(forKey: "selectedAIProvider"), "VoiceInk Refine")
        XCTAssertEqual(target.currentTranscriptionSelectionKey, "parakeet-tdt-0.6b-v2")

        let untouched = try XCTUnwrap(ModeManager.shared.getConfiguration(with: other.id))
        XCTAssertEqual(untouched.selectedTranscriptionModelName, "x")
        XCTAssertNil(untouched.selectedAIProvider)
    }

    func testTurningEnhancementOffKeepsTheProvider() throws {
        let dictation = ModeConfig(
            name: "Dictation", isAIEnhancementEnabled: true, selectedAIProvider: "Ollama", isDefault: true)
        ModeManager.shared.replaceConfigurations([dictation])

        makeTarget().applyEnhancement(provider: nil, model: nil, enabled: false)

        let mode = try XCTUnwrap(ModeManager.shared.getConfiguration(with: dictation.id))
        XCTAssertFalse(mode.isAIEnhancementEnabled)
        XCTAssertEqual(mode.selectedAIProvider, "Ollama")
    }
}
