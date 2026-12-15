import SwiftUI

@MainActor
final class OnboardingCoordinator: ObservableObject {
    let licenseViewModel = LicenseViewModel.shared
    @Published var licenseKeyDraft = ""

    @Published var storedStage: String {
        didSet {
            defaults.set(storedStage, forKey: OnboardingStorageKeys.stage)
            if storedStage == OnboardingStage.model.rawValue, !hasShownModelStep {
                hasShownModelStep = true
            }
        }
    }

    /// True once the model step has shown. Managed setup keeps counting it afterward, so step numbers don't repeat.
    @Published var hasShownModelStep: Bool {
        didSet {
            defaults.set(hasShownModelStep, forKey: OnboardingStorageKeys.shownModelStep)
        }
    }

    @Published var storedActivePermission: String {
        didSet {
            defaults.set(storedActivePermission, forKey: OnboardingStorageKeys.activePermission)
        }
    }

    @Published var hasRequestedScreenRecording: Bool {
        didSet {
            defaults.set(hasRequestedScreenRecording, forKey: OnboardingStorageKeys.requestedScreenRecording)
        }
    }

    @Published var experienceStepIndex: Int {
        didSet {
            defaults.set(experienceStepIndex, forKey: OnboardingStorageKeys.experienceIndex)
        }
    }

    @Published var storedOnboardingAIProvider: String {
        didSet {
            defaults.set(storedOnboardingAIProvider, forKey: OnboardingStorageKeys.aiProvider)
        }
    }

    @Published var storedTranscriptionSetupKind: String {
        didSet {
            defaults.set(storedTranscriptionSetupKind, forKey: OnboardingStorageKeys.transcriptionSetupKind)
        }
    }

    @Published var storedOnboardingTranscriptionProvider: String {
        didSet {
            defaults.set(storedOnboardingTranscriptionProvider, forKey: OnboardingStorageKeys.transcriptionProvider)
        }
    }

    @Published var hasSkippedAPISetup: Bool {
        didSet {
            defaults.set(hasSkippedAPISetup, forKey: OnboardingStorageKeys.skippedAPISetup)
        }
    }

    @Published var permissionStatuses: [OnboardingPermissionKind: OnboardingPermissionStatus] = [:]
    @Published var isSelectedTranscriptionProviderVerified = false
    @Published var isSelectedAPIProviderVerified = false
    @Published var isShowingSkipAPISetupWarning = false
    @Published var hasExperienceModeShortcut = false
    @Published var isExperienceModeInstalled = false
    @Published var experienceTextByKind: [OnboardingExperienceKind: String] = [:]
    @Published var isExperienceInIntroPhase = true
    @Published var clearedExperienceShortcutActions: Set<ShortcutAction> = []
    /// Selection keys of the transcription models that can run now. `OnboardingView` keeps it current from the
    /// model managers; managed setup uses it to decide whether a practice step can start.
    @Published var usableTranscriptionModelKeys: Set<String> = []

    let defaults: UserDefaults
    /// Whether someone has signed in with Equisolve for the organization AI endpoint. Tests replace it.
    var isManagedAISignedIn: () -> Bool = { ManagedAISignInController.shared.keyAlias != nil }
    var refreshTask: Task<Void, Never>?
    lazy var flow = OnboardingFlowController(coordinator: self)
    lazy var permissions = OnboardingPermissionController(coordinator: self)

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.storedStage = defaults.string(forKey: OnboardingStorageKeys.stage) ?? OnboardingStage.permissions.rawValue
        self.hasShownModelStep = defaults.bool(forKey: OnboardingStorageKeys.shownModelStep)
        self.storedActivePermission =
            defaults.string(forKey: OnboardingStorageKeys.activePermission)
            ?? OnboardingPermissionKind.microphone.rawValue
        self.hasRequestedScreenRecording = defaults.bool(forKey: OnboardingStorageKeys.requestedScreenRecording)
        self.experienceStepIndex = defaults.integer(forKey: OnboardingStorageKeys.experienceIndex)
        self.storedOnboardingAIProvider =
            defaults.string(forKey: OnboardingStorageKeys.aiProvider) ?? AIProvider.groq.rawValue
        self.storedTranscriptionSetupKind =
            defaults.string(
                forKey: OnboardingStorageKeys.transcriptionSetupKind
            ) ?? OnboardingTranscriptionSetupKind.local.rawValue
        self.storedOnboardingTranscriptionProvider =
            defaults.string(
                forKey: OnboardingStorageKeys.transcriptionProvider
            ) ?? ""
        self.hasSkippedAPISetup = defaults.bool(forKey: OnboardingStorageKeys.skippedAPISetup)
    }

    deinit {
        refreshTask?.cancel()
    }

    var stage: OnboardingStage {
        #if LOCAL_BUILD
            if storedStage == OnboardingStage.license.rawValue {
                return .trust
            }
        #endif

        if let stage = OnboardingStage(rawValue: storedStage) {
            return stage
        }

        if storedStage == "starterMode" || storedStage == "shortcut" {
            return .experience
        }

        return storedStage == "parakeet" ? .model : .permissions
    }

    var activePermission: OnboardingPermissionKind {
        OnboardingPermissionKind(rawValue: storedActivePermission) ?? .microphone
    }

    var requiredPermissionsGranted: Bool {
        OnboardingPermissionKind.required.allSatisfy { permissions.status(for: $0).isGranted }
    }

    var hasSelectedOnboardingMicrophone: Bool {
        defaults.audioInputModeRawValue == AudioInputMode.custom.rawValue && defaults.selectedAudioDeviceUID != nil
    }

    var currentStepNumber: Int {
        if stage == .experience {
            return experienceStepNumber(for: normalizedExperienceStepIndex)
        }

        if stage == .contextAwareness {
            return contextAwarenessStepNumber
        }

        if stage == .trust {
            return setupStepCount + activeExperienceSteps.count + contextAwarenessStepCount + 1
        }

        if stage == .license {
            return setupStepCount + activeExperienceSteps.count + contextAwarenessStepCount + 2
        }

        return stage.stepNumber
    }

    /// Steps before the practice steps. Managed setup skips the API key step, and the model step too unless
    /// onboarding has to wait there for a transcription model.
    var setupStepCount: Int {
        guard isManagedSetup else { return OnboardingStage.baseStepCount }
        return showsManagedModelStep ? OnboardingStage.model.stepNumber : OnboardingStage.microphone.stepNumber
    }

    private var showsManagedModelStep: Bool {
        stage == .model || hasShownModelStep || managedOnboardingTranscriptionModel == nil
    }

    var totalStepCount: Int {
        #if LOCAL_BUILD
            setupStepCount + activeExperienceSteps.count + contextAwarenessStepCount + 1
        #else
            setupStepCount + activeExperienceSteps.count + contextAwarenessStepCount + 2
        #endif
    }

    var experienceStep: OnboardingExperienceStep {
        if activeExperienceSteps.indices.contains(normalizedExperienceStepIndex) {
            return activeExperienceSteps[normalizedExperienceStepIndex]
        }

        return OnboardingExperienceCatalog.steps[0]
    }

    var experienceModeTemplate: StarterModeTemplate {
        StarterModeCatalog.templates.first { $0.kind == experienceStep.starterModeKind }
            ?? StarterModeCatalog.templates[0]
    }

    var normalizedExperienceStepIndex: Int {
        min(max(experienceStepIndex, 0), max(activeExperienceSteps.count - 1, 0))
    }

    var isLastExperienceStep: Bool {
        normalizedExperienceStepIndex == activeExperienceSteps.count - 1
    }

    var experienceShortcutAction: ShortcutAction {
        experienceStep.shortcutAction(modeTemplate: experienceModeTemplate)
    }

    /// The recording shortcut the organization recommends with `DefaultShortcut`, or nil.
    var recommendedShortcut: Shortcut? {
        ManagedDefaults(defaults: defaults).shortcut.flatMap(ManagedDefaultsResolution.shortcut(named:))
    }

    /// The shortcut the step starts with when its intro opens: the organization's recommendation for the recording
    /// shortcut, or none, so the person picks one.
    var experienceIntroShortcut: Shortcut? {
        experienceShortcutAction == .primaryRecording ? recommendedShortcut : nil
    }

    /// True when the step's shortcut is the one the organization recommends.
    var isUsingRecommendedShortcut: Bool {
        guard let recommended = experienceIntroShortcut else { return false }
        return ShortcutStore.shortcut(for: experienceShortcutAction) == recommended
    }

    /// True on the step where the person picks the recording shortcut while it uses Hybrid, the default mode, which
    /// both records while the key is held and starts and stops with single presses.
    var showsShortcutUsageHint: Bool {
        experienceStep.shouldClearShortcutOnIntro
            && experienceShortcutAction == .primaryRecording
            && primaryRecordingShortcutMode() == .hybrid
    }

    var primaryRecordingShortcutMode: () -> RecordingShortcutManager.Mode = {
        ShortcutMigration.savedShortcutMode(for: .primaryRecording)
    }

    var shouldSkipCurrentExperienceIntro: Bool {
        experienceStep.shouldSkipShortcutIntro(
            hasConfiguredShortcut: ShortcutStore.shortcut(for: experienceShortcutAction) != nil
        )
    }

    var shouldShowContextAwarenessAfterCurrentExperience: Bool {
        guard experienceStep.showsContextAwarenessAfterCompletion else { return false }
        let nextIndex = normalizedExperienceStepIndex + 1
        return activeExperienceSteps.indices.contains(nextIndex) || isLastExperienceStep
    }

    var shouldShowContextAwarenessBeforeCurrentExperience: Bool {
        let previousIndex = normalizedExperienceStepIndex - 1
        guard activeExperienceSteps.indices.contains(previousIndex) else {
            return false
        }

        return activeExperienceSteps[previousIndex].showsContextAwarenessAfterCompletion
    }

    var isShowingExperienceIntroPhase: Bool {
        isExperienceInIntroPhase && !shouldSkipCurrentExperienceIntro
    }

    var currentExperienceText: Binding<String> {
        Binding(
            get: { [weak self] in
                guard let self else { return "" }
                return experienceTextByKind[experienceStep.kind] ?? experienceStep.initialFieldText
            },
            set: { [weak self] newValue in
                guard let self else { return }
                var updatedText = experienceTextByKind
                updatedText[experienceStep.kind] = newValue
                experienceTextByKind = updatedText
            }
        )
    }

    var isCurrentExperienceComplete: Bool {
        if !experienceStep.requiresTextChangeForCompletion {
            return true
        }

        let text = experienceTextByKind[experienceStep.kind] ?? ""
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let initialText = experienceStep.initialFieldText.trimmingCharacters(in: .whitespacesAndNewlines)

        if !initialText.isEmpty {
            return !trimmedText.isEmpty && trimmedText != initialText
        }

        return !trimmedText.isEmpty
    }

    var onboardingProviderOptions: [AIProvider] {
        let preferredOrder: [AIProvider] = [
            .groq,
            .cerebras,
            .gemini,
            .openAI,
            .openRouter,
            .anthropic,
            .mistral,
        ]

        let supportedProviders = AIProvider.allCases.filter { provider in
            provider.supportsEnhancement && provider.requiresAPIKey && provider != .custom
        }

        return supportedProviders.sorted { first, second in
            let firstIndex = preferredOrder.firstIndex(of: first) ?? Int.max
            let secondIndex = preferredOrder.firstIndex(of: second) ?? Int.max

            if firstIndex != secondIndex {
                return firstIndex < secondIndex
            }

            return first.rawValue < second.rawValue
        }
    }

    var transcriptionSetupKind: OnboardingTranscriptionSetupKind {
        guard CloudPolicy.isCloudAllowed, !isManagedSetup else { return .local }
        return OnboardingTranscriptionSetupKind(rawValue: storedTranscriptionSetupKind) ?? .local
    }

    var onboardingTranscriptionProviderOptions: [any CloudProvider] {
        let preferredOrder = [
            "AssemblyAI", "Cartesia", "Deepgram", "ElevenLabs", "Soniox",
            "Speechmatics", "xAI", "Mistral", "Groq", "Gemini", "Zoom Scribe",
        ]

        return CloudProviderRegistry.allProviders.sorted { first, second in
            let firstIndex = preferredOrder.firstIndex(of: first.providerKey) ?? Int.max
            let secondIndex = preferredOrder.firstIndex(of: second.providerKey) ?? Int.max
            if firstIndex != secondIndex { return firstIndex < secondIndex }
            return first.providerKey < second.providerKey
        }
    }

    var selectedOnboardingTranscriptionProvider: (any CloudProvider)? {
        if let storedProvider = onboardingTranscriptionProviderOptions.first(where: {
            $0.providerKey.caseInsensitiveCompare(storedOnboardingTranscriptionProvider) == .orderedSame
        }) {
            return storedProvider
        }

        return recommendedOnboardingTranscriptionProvider ?? onboardingTranscriptionProviderOptions.first
    }

    var selectedOnboardingTranscriptionModel: (any TranscriptionModel)? {
        if isManagedSetup {
            return managedOnboardingTranscriptionModel ?? managedTargetTranscriptionModel
        }

        switch transcriptionSetupKind {
        case .local:
            return requiredTranscriptionModel
        case .cloud:
            guard let provider = selectedOnboardingTranscriptionProvider else { return nil }
            return selectedTranscriptionModel(for: provider)
        }
    }

    var selectedOnboardingTranscriptionModelName: String? {
        selectedOnboardingTranscriptionModel?.selectionKey
    }

    var selectedOnboardingTranscriptionUsesRealtime: Bool {
        guard let model = selectedOnboardingTranscriptionModel else { return true }
        return TranscriptionRealtimeSupport.isEnabled(for: model)
    }

    var selectedOnboardingTranscriptionLanguage: String {
        guard let model = selectedOnboardingTranscriptionModel else { return "auto" }
        return TranscriptionLanguageSupport.validLanguageOrFallback("auto", for: model)
    }

    var recommendedOnboardingTranscriptionProvider: (any CloudProvider)? {
        onboardingTranscriptionProviderOptions.first {
            $0.providerKey.caseInsensitiveCompare("AssemblyAI") == .orderedSame
        }
    }

    // MARK: - Managed setup

    /// True when the organization's profile sets up transcription or enhancement. Onboarding then skips entering an
    /// API key, and skips the model step unless it has to wait there for a transcription model to download. The
    /// permission and microphone steps stay.
    var isManagedSetup: Bool {
        ManagedDefaults(defaults: defaults).isPresent
    }

    var managedDefaultsResolution: ManagedDefaultsResolution {
        ManagedDefaultsResolution(
            ManagedDefaults(defaults: defaults),
            transcriptionModels: TranscriptionModelRegistry.models,
            isCloudAllowed: CloudPolicy.isCloudAllowed(in: defaults),
            voiceInkRefineUnavailableReason: VoiceInkRefineService.service(for: ManagedDefaults.voiceInkRefineModel).unavailableDescription
        )
    }

    /// The model the organization chose, or the usual onboarding model when the profile sets only enhancement.
    var managedTargetTranscriptionModel: (any TranscriptionModel)? {
        if let model = managedDefaultsResolution.transcriptionModel { return model }
        return defaultOnboardingTranscriptionModel
    }

    /// The model managed onboarding practices with: the target model once it can run, otherwise a local model
    /// already downloaded on this Mac. Nil while neither exists, and onboarding then waits on the model step,
    /// which shows the download progress.
    var managedOnboardingTranscriptionModel: (any TranscriptionModel)? {
        guard isManagedSetup else { return nil }
        if let target = managedTargetTranscriptionModel, usableTranscriptionModelKeys.contains(target.selectionKey) {
            return target
        }
        return TranscriptionModelRegistry.models.first {
            ManagedModelDownload(transcriptionModel: $0) != nil && usableTranscriptionModelKeys.contains($0.selectionKey)
        }
    }

    var skipsAPISetup: Bool {
        hasSkippedAPISetup || isManagedSetup
    }

    var stageAfterMicrophone: OnboardingStage {
        isManagedSetup && managedOnboardingTranscriptionModel != nil ? .experience : .model
    }

    /// Where the model step's Continue button goes.
    var stageAfterModel: OnboardingStage {
        isManagedSetup ? .experience : .api
    }

    var stageBeforeExperience: OnboardingStage {
        isManagedSetup ? .microphone : .api
    }

    var activeExperienceSteps: [OnboardingExperienceStep] {
        if skipsAPISetup && !isSelectedAPIProviderVerified && !practicesWithOrganizationEndpoint {
            return OnboardingExperienceCatalog.steps.filter { !$0.requiresVerifiedAPIProvider }
        }

        return OnboardingExperienceCatalog.steps
    }

    /// True in managed setup when `DefaultEnhancementProvider` names the organization AI endpoint and the endpoint is
    /// allowed. The AI practice steps then show and use that endpoint instead of a provider key entered in onboarding.
    var practicesWithOrganizationEndpoint: Bool {
        guard let name = ManagedDefaults(defaults: defaults).enhancementProvider,
            let endpoint = ManagedAIEndpoint.current(in: defaults),
            ManagedDefaultsResolution.enhancementProvider(named: name, managedEndpoint: endpoint) == .managed
        else {
            return false
        }
        return CloudPolicy.isEnhancementProviderAllowed(
            .managed, cloudAllowed: CloudPolicy.isCloudAllowed(in: defaults), managedEndpoint: endpoint)
    }

    /// The provider `LockEnhancementProvider` fixes for every mode, or nil when nothing is locked.
    var lockedEnhancementProvider: EnhancementProviderLock? {
        EnhancementProviderLock.resolve(
            defaults: defaults,
            isCloudAllowed: CloudPolicy.isCloudAllowed(in: defaults),
            voiceInkRefineUnavailableReason: VoiceInkRefineService.service(for: ManagedDefaults.voiceInkRefineModel).unavailableDescription,
            managedEndpoint: ManagedAIEndpoint.current(in: defaults)
        ).lock
    }

    /// The provider and model the practice steps' modes use. A locked provider wins, because every mode runs with it.
    var practiceEnhancementProvider: (provider: AIProvider, model: String?) {
        if let lock = lockedEnhancementProvider {
            let model = lock.model ?? (lock.provider == .managed ? ManagedAIEndpoint.current(in: defaults)?.model : nil)
            return (lock.provider, model ?? lock.provider.defaultModel)
        }
        if practicesWithOrganizationEndpoint, let endpoint = ManagedAIEndpoint.current(in: defaults) {
            return (.managed, endpoint.model)
        }
        return (selectedOnboardingProvider, selectedOnboardingProvider.defaultModel)
    }

    /// The sign-in URL when the current practice step runs AI enhancement and the organization AI endpoint needs the
    /// person to sign in first (see `ManagedAIEndpoint.requiresSignIn`). Nil when the step can run as it is.
    var signInURLRequiredForCurrentExperience: URL? {
        guard experienceStep.requiresVerifiedAPIProvider,
            practicesWithOrganizationEndpoint,
            let endpoint = ManagedAIEndpoint.current(in: defaults),
            ManagedAIEndpoint.requiresSignIn(
                endpoint: endpoint,
                profileToken: ManagedAIEndpoint.token(in: defaults),
                isSignedIn: isManagedAISignedIn()
            )
        else {
            return nil
        }
        return endpoint.signInURL
    }

    var isCurrentExperienceWaitingForSignIn: Bool {
        signInURLRequiredForCurrentExperience != nil
    }

    private var contextAwarenessInsertionIndices: [Int] {
        activeExperienceSteps.indices.compactMap { index in
            guard activeExperienceSteps[index].showsContextAwarenessAfterCompletion else {
                return nil
            }

            return index + 1
        }
    }

    private var contextAwarenessStepCount: Int {
        contextAwarenessInsertionIndices.count
    }

    private var contextAwarenessStepNumber: Int {
        guard let insertionIndex = contextAwarenessInsertionIndices.first else {
            return setupStepCount + activeExperienceSteps.count + 1
        }

        return setupStepCount + insertionIndex + 1
    }

    private func experienceStepNumber(for index: Int) -> Int {
        let priorContextScreens = contextAwarenessInsertionIndices.filter { $0 <= index }.count
        return setupStepCount + index + priorContextScreens + 1
    }

    var selectedOnboardingProvider: AIProvider {
        if let storedProvider = AIProvider(rawValue: storedOnboardingAIProvider),
            onboardingProviderOptions.contains(storedProvider)
        {
            return storedProvider
        }

        if onboardingProviderOptions.contains(.groq) {
            return .groq
        }

        return onboardingProviderOptions.first ?? .groq
    }

    /// The Parakeet model the model step's download card offers. In managed setup it's nil when the step shows
    /// another kind of model (see `managedModelStepModel`).
    var requiredTranscriptionModel: FluidAudioModel? {
        if isManagedSetup {
            return managedModelStepModel as? FluidAudioModel
        }
        return defaultOnboardingTranscriptionModel
    }

    /// What the managed model step shows and downloads: the organization's default when it's a local model of any
    /// kind, otherwise the default onboarding model, Parakeet Ultra (for a profile that sets only enhancement, or a default that needs no download
    /// but can't run yet). Nil outside managed setup.
    var managedModelStepContent: OnboardingManagedModel? {
        guard isManagedSetup else { return nil }
        if let model = managedDefaultsResolution.transcriptionModel, ManagedModelDownload(transcriptionModel: model) != nil {
            return OnboardingManagedModel(model: model, isOrganizationChoice: true)
        }
        return defaultOnboardingTranscriptionModel.map { OnboardingManagedModel(model: $0, isOrganizationChoice: false) }
    }

    private var managedModelStepModel: (any TranscriptionModel)? { managedModelStepContent?.model }

    private var defaultOnboardingTranscriptionModel: FluidAudioModel? {
        TranscriptionModelRegistry.models
            .compactMap { $0 as? FluidAudioModel }
            .first { $0.name == StarterModeFactory.defaultTranscriptionModelName }
    }

    func selectedOnboardingTranscriptionProviderKeyBinding() -> Binding<String> {
        Binding(
            get: { [weak self] in
                self?.selectedOnboardingTranscriptionProvider?.providerKey ?? ""
            },
            set: { [weak self] providerKey in
                self?.flow.selectOnboardingTranscriptionProvider(providerKey)
            }
        )
    }

    func selectedTranscriptionModel(for provider: any CloudProvider) -> CloudModel? {
        provider.models.first(where: \.supportsStreaming) ?? provider.models.first
    }

    func selectedOnboardingProviderBinding(aiService: AIService) -> Binding<AIProvider> {
        Binding(
            get: { [weak self] in
                self?.selectedOnboardingProvider ?? .groq
            },
            set: { [weak self] provider in
                self?.flow.selectOnboardingProvider(provider, aiService: aiService)
            }
        )
    }

    func isTranscriptionModelDownloaded(using modelManager: FluidAudioModelManager) -> Bool {
        guard let requiredTranscriptionModel else { return false }
        return modelManager.isFluidAudioModelDownloaded(requiredTranscriptionModel)
    }

    func isTranscriptionSetupReady(isTranscriptionModelDownloaded: Bool) -> Bool {
        // The practice steps need a model that can run now: the organization's, or one already downloaded.
        if isManagedSetup { return managedOnboardingTranscriptionModel != nil }

        switch transcriptionSetupKind {
        case .local:
            return isTranscriptionModelDownloaded
        case .cloud:
            guard selectedOnboardingTranscriptionModel != nil else { return false }
            return isSelectedTranscriptionProviderVerified
        }
    }

    func isReadyForExperience(isTranscriptionSetupReady: Bool) -> Bool {
        requiredPermissionsGranted && hasSelectedOnboardingMicrophone && isTranscriptionSetupReady
            && (isSelectedAPIProviderVerified || skipsAPISetup)
    }

    func isCurrentExperienceReady(isTranscriptionSetupReady: Bool) -> Bool {
        isReadyForExperience(isTranscriptionSetupReady: isTranscriptionSetupReady) && isExperienceModeInstalled
            && hasExperienceModeShortcut
    }

    /// Whether Next can leave the current practice step. A step waiting for Sign in with Equisolve is left only by
    /// signing in or by its Skip button (see `canSkipCurrentExperience`).
    func canAdvanceCurrentExperience(isTranscriptionSetupReady: Bool) -> Bool {
        isCurrentExperienceReady(isTranscriptionSetupReady: isTranscriptionSetupReady)
            && !isCurrentExperienceWaitingForSignIn
    }

    func canSkipCurrentExperience(isTranscriptionSetupReady: Bool) -> Bool {
        isReadyForExperience(isTranscriptionSetupReady: isTranscriptionSetupReady)
    }

}

enum OnboardingStorageKeys {
    static let stage = "onboardingStage"
    static let activePermission = "onboardingActivePermission"
    static let requestedScreenRecording = "onboardingRequestedScreenRecording"
    static let experienceIndex = "onboardingExperienceIndex"
    static let aiProvider = "onboardingAIProvider"
    static let transcriptionSetupKind = "onboardingTranscriptionSetupKind"
    static let transcriptionProvider = "onboardingTranscriptionProvider"
    static let skippedAPISetup = "onboardingSkippedAPISetup"
    static let shownModelStep = "onboardingShownModelStep"

    static let onboardingKeys = [
        stage,
        shownModelStep,
        activePermission,
        requestedScreenRecording,
        aiProvider,
        transcriptionSetupKind,
        transcriptionProvider,
        skippedAPISetup,
        experienceIndex,
        "onboardingStarterModeIndex",
    ]
}

enum OnboardingTranscriptionSetupKind: String, CaseIterable, Identifiable {
    case local
    case cloud

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .local:
            return "Local"
        case .cloud:
            return "Cloud"
        }
    }
}
