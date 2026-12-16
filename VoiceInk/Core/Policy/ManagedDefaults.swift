import Foundation

/// Starting settings an organization pushes in a configuration profile. Unlike `DisableCloudServices`, these are
/// defaults: VoiceInk copies them into its own settings once per `ManagedDefaultsVersion`, and the person using the
/// Mac can change them afterward. The profile keys stay separate from the settings they seed, because a profile
/// forces every key it sets.
struct ManagedDefaults: Equatable {
    static let transcriptionModelKey = "DefaultTranscriptionModel"
    static let enhancementProviderKey = "DefaultEnhancementProvider"
    static let enhancementModelKey = "DefaultEnhancementModel"
    static let enhancementEnabledKey = "DefaultEnhancementEnabled"
    static let autoDownloadModelsKey = "AutoDownloadModels"
    static let shortcutKey = "DefaultShortcut"
    static let versionKey = "ManagedDefaultsVersion"
    /// Hides the Dock icon. Applied once per value, independent of `ManagedDefaultsVersion`.
    static let menuBarOnlyKey = "DefaultMenuBarOnly"
    /// Opens VoiceInk at login. Applied once per value, independent of `ManagedDefaultsVersion`.
    static let launchAtLoginKey = "DefaultLaunchAtLogin"

    /// The VoiceInk Refine model the managed defaults use: `AutoDownloadModels` downloads it when it names
    /// `VoiceInk Refine` or this model, and `DefaultEnhancementProvider` `VoiceInk Refine` selects it. Upstream 2.21
    /// had only this model, so existing profiles keep the same model.
    static let voiceInkRefineModel: VoiceInkRefineModel = .v1

    static let profileKeys = [
        transcriptionModelKey, enhancementProviderKey, enhancementModelKey,
        enhancementEnabledKey, autoDownloadModelsKey, shortcutKey, versionKey, EnhancementProviderLock.key,
        menuBarOnlyKey, launchAtLoginKey,
    ]

    /// VoiceInk's own record of the last version it applied. Never set by a profile.
    static let appliedVersionKey = "ManagedDefaultsAppliedVersion"
    /// VoiceInk's own record of the last `DefaultMenuBarOnly` and `DefaultLaunchAtLogin` values it applied. Never
    /// set by a profile.
    static let appliedMenuBarOnlyKey = "ManagedDefaultsAppliedMenuBarOnly"
    static let appliedLaunchAtLoginKey = "ManagedDefaultsAppliedLaunchAtLogin"
    /// The default transcription model waiting for its download to finish, and the model that was selected when
    /// it was queued. VoiceInk switches only if the selection hasn't changed since.
    static let pendingTranscriptionModelKey = "ManagedDefaultsPendingTranscriptionModel"
    static let pendingReplacedModelKey = "ManagedDefaultsPendingReplacedModel"

    var transcriptionModel: String?
    var enhancementProvider: String?
    var enhancementModel: String?
    var enhancementEnabled: Bool?
    var autoDownloadModels: [String]
    /// The recording shortcut as a preset name such as `rightOption`.
    var shortcut: String?
    var version: Int?
    var menuBarOnly: Bool?
    var launchAtLogin: Bool?

    init(
        transcriptionModel: String? = nil,
        enhancementProvider: String? = nil,
        enhancementModel: String? = nil,
        enhancementEnabled: Bool? = nil,
        autoDownloadModels: [String] = [],
        shortcut: String? = nil,
        version: Int? = nil,
        menuBarOnly: Bool? = nil,
        launchAtLogin: Bool? = nil
    ) {
        self.transcriptionModel = transcriptionModel
        self.enhancementProvider = enhancementProvider
        self.enhancementModel = enhancementModel
        self.enhancementEnabled = enhancementEnabled
        self.autoDownloadModels = autoDownloadModels
        self.shortcut = shortcut
        self.version = version
        self.menuBarOnly = menuBarOnly
        self.launchAtLogin = launchAtLogin
    }

    init(defaults: UserDefaults) {
        func string(_ key: String) -> String? {
            let value = defaults.string(forKey: key)?.trimmingCharacters(in: .whitespacesAndNewlines)
            return value?.isEmpty == false ? value : nil
        }
        func bool(_ key: String) -> Bool? {
            defaults.object(forKey: key) == nil ? nil : defaults.bool(forKey: key)
        }

        self.init(
            transcriptionModel: string(Self.transcriptionModelKey),
            enhancementProvider: string(Self.enhancementProviderKey),
            enhancementModel: string(Self.enhancementModelKey),
            enhancementEnabled: bool(Self.enhancementEnabledKey),
            autoDownloadModels: (defaults.array(forKey: Self.autoDownloadModelsKey) as? [String] ?? [])
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty },
            shortcut: string(Self.shortcutKey),
            version: defaults.object(forKey: Self.versionKey) == nil
                ? nil : defaults.integer(forKey: Self.versionKey),
            menuBarOnly: bool(Self.menuBarOnlyKey),
            launchAtLogin: bool(Self.launchAtLoginKey)
        )
    }

    static var current: ManagedDefaults { ManagedDefaults(defaults: .standard) }

    /// True when the profile sets up transcription or enhancement, so onboarding can skip choosing a model and
    /// entering an API key. `DefaultShortcut` alone doesn't count, because it doesn't set up either one.
    var isPresent: Bool {
        transcriptionModel != nil || enhancementProvider != nil || enhancementEnabled != nil
            || !autoDownloadModels.isEmpty
    }
}

/// A model VoiceInk can download for the organization.
enum ManagedModelDownload: Equatable {
    case transcription(selectionKey: String)
    case voiceInkRefine

    /// The download a transcription model needs, or nil for one that runs without a download (Apple Speech or a
    /// cloud model).
    init?(transcriptionModel model: any TranscriptionModel) {
        switch model.provider {
        case .whisper, .fluidAudio, .transcribeCpp:
            self = .transcription(selectionKey: model.selectionKey)
        default:
            return nil
        }
    }
}

/// What the managed defaults mean on this Mac: the models and provider that resolve and are allowed, the downloads
/// to start, and a log line for each value that was ignored.
struct ManagedDefaultsResolution {
    var transcriptionModel: (any TranscriptionModel)?
    var enhancementProvider: AIProvider?
    var enhancementModel: String?
    var enhancementEnabled: Bool?
    var shortcut: Shortcut?
    var downloads: [ManagedModelDownload] = []
    var ignored: [String] = []

    /// - Parameter voiceInkRefineUnavailableReason: Why VoiceInk Refine can't run on this Mac, or nil when it can.
    ///   Comes from the `unavailableDescription` of the `ManagedDefaults.voiceInkRefineModel` service.
    /// - Parameter managedEndpoint: The organization AI endpoint, which `DefaultEnhancementProvider` can name.
    init(
        _ managed: ManagedDefaults,
        transcriptionModels: [any TranscriptionModel],
        isCloudAllowed: Bool,
        voiceInkRefineUnavailableReason: String?,
        managedEndpoint: ManagedAIEndpoint? = ManagedAIEndpoint.current
    ) {
        if let id = managed.transcriptionModel {
            if let model = TranscriptionModelRegistry.model(forSelectionKey: id, in: transcriptionModels) {
                if CloudPolicy.isTranscriptionAllowed(model, cloudAllowed: isCloudAllowed) {
                    transcriptionModel = model
                } else {
                    ignored.append("\(ManagedDefaults.transcriptionModelKey) \(id) is a cloud model and cloud services are off")
                }
            } else {
                ignored.append("\(ManagedDefaults.transcriptionModelKey) \(id) is not a known model")
            }
        }

        if let name = managed.enhancementProvider {
            if let provider = Self.enhancementProvider(named: name, managedEndpoint: managedEndpoint) {
                if provider == .managed {
                    resolveManagedProvider(
                        named: name, endpoint: managedEndpoint, isCloudAllowed: isCloudAllowed,
                        voiceInkRefineUnavailableReason: voiceInkRefineUnavailableReason)
                } else if !CloudPolicy.isEnhancementProviderAllowed(
                    provider, cloudAllowed: isCloudAllowed, managedEndpoint: managedEndpoint)
                {
                    ignored.append("\(ManagedDefaults.enhancementProviderKey) \(name) is blocked while cloud services are off")
                } else if provider == .voiceInkRefine, let reason = voiceInkRefineUnavailableReason {
                    ignored.append("\(ManagedDefaults.enhancementProviderKey) \(name) can't run on this Mac: \(reason)")
                } else {
                    enhancementProvider = provider
                    enhancementModel = provider == .voiceInkRefine ? ManagedDefaults.voiceInkRefineModel.rawValue : managed.enhancementModel
                }
            } else {
                ignored.append("\(ManagedDefaults.enhancementProviderKey) \(name) is not an enhancement provider")
            }
        }

        // Turning enhancement on only makes sense with the provider the organization chose. Turning it off is
        // always safe.
        if managed.enhancementEnabled == true, managed.enhancementProvider != nil, enhancementProvider == nil {
            ignored.append(
                "\(ManagedDefaults.enhancementEnabledKey) is ignored because \(ManagedDefaults.enhancementProviderKey) wasn't applied"
            )
        } else {
            enhancementEnabled = managed.enhancementEnabled
        }

        if let name = managed.shortcut {
            if let shortcut = Self.shortcut(named: name) {
                self.shortcut = shortcut
            } else {
                ignored.append(
                    "\(ManagedDefaults.shortcutKey) \(name) is not a shortcut name; use one of "
                        + ShortcutMigration.presetShortcutNames.joined(separator: ", "))
            }
        }

        for id in managed.autoDownloadModels {
            if id.caseInsensitiveCompare(ManagedDefaults.voiceInkRefineModel.rawValue) == .orderedSame
                || id.caseInsensitiveCompare(AIProvider.voiceInkRefine.rawValue) == .orderedSame
            {
                if let reason = voiceInkRefineUnavailableReason {
                    ignored.append("\(ManagedDefaults.autoDownloadModelsKey) \(id) can't run on this Mac: \(reason)")
                } else {
                    append(.voiceInkRefine)
                }
            } else if let model = TranscriptionModelRegistry.model(forSelectionKey: id, in: transcriptionModels) {
                if let download = ManagedModelDownload(transcriptionModel: model) {
                    append(download)
                } else {
                    ignored.append("\(ManagedDefaults.autoDownloadModelsKey) \(id) is not a downloadable model")
                }
            } else {
                ignored.append("\(ManagedDefaults.autoDownloadModelsKey) \(id) is not a known model")
            }
        }
    }

    private mutating func append(_ download: ManagedModelDownload) {
        if !downloads.contains(download) { downloads.append(download) }
    }

    /// The recording shortcut for a `DefaultShortcut` value such as `rightOption`, matched without regard to case,
    /// or nil when the name isn't a preset.
    static func shortcut(named name: String) -> Shortcut? {
        ShortcutMigration.presetShortcutNames
            .first { $0.caseInsensitiveCompare(name) == .orderedSame }
            .flatMap(ShortcutMigration.presetShortcut(named:))
    }

    /// The organization provider matches `Managed` or its `ManagedAIProviderName`. A built-in provider's name always
    /// means that provider, so a `ManagedAIProviderName` such as `OpenAI` can't take it over.
    static func enhancementProvider(
        named name: String,
        managedEndpoint: ManagedAIEndpoint? = ManagedAIEndpoint.current
    ) -> AIProvider? {
        if let builtIn = AIProvider.allCases.first(where: { $0.rawValue.caseInsensitiveCompare(name) == .orderedSame }) {
            return builtIn.supportsEnhancement ? builtIn : nil
        }
        if let managedEndpoint, managedEndpoint.providerName.caseInsensitiveCompare(name) == .orderedSame {
            return .managed
        }
        return nil
    }

    /// Selects the organization provider when its endpoint is set up and allowed. Otherwise falls back to
    /// VoiceInk Refine when it can run on this Mac, so enhancement still has a local default.
    private mutating func resolveManagedProvider(
        named name: String,
        endpoint: ManagedAIEndpoint?,
        isCloudAllowed: Bool,
        voiceInkRefineUnavailableReason: String?
    ) {
        if let endpoint,
            CloudPolicy.isEnhancementProviderAllowed(.managed, cloudAllowed: isCloudAllowed, managedEndpoint: endpoint)
        {
            enhancementProvider = .managed
            enhancementModel = endpoint.model
            return
        }

        let reason =
            endpoint == nil
            ? "\(ManagedAIEndpoint.endpointURLKey) and \(ManagedAIEndpoint.modelKey) aren't both set"
            : "its endpoint must use https or a loopback host while cloud services are off"
        if voiceInkRefineUnavailableReason == nil {
            ignored.append("\(ManagedDefaults.enhancementProviderKey) \(name) is unavailable because \(reason); using VoiceInk Refine")
            enhancementProvider = .voiceInkRefine
            enhancementModel = ManagedDefaults.voiceInkRefineModel.rawValue
        } else {
            ignored.append("\(ManagedDefaults.enhancementProviderKey) \(name) is unavailable because \(reason)")
        }
    }
}
