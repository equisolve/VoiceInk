import Foundation
import XCTest

@testable import VoiceInk

/// The AI Models catalog hides what DisableCloudServices blocks.
@MainActor
final class ModelCatalogPolicyTests: XCTestCase {
    private func builder(
        isCloudAllowed: Bool,
        isLocalCLIAllowed: Bool,
        customEnhancementModels: [CustomAIProviderConfig] = [],
        isCustomEnhancementAllowed: @escaping (CustomAIProviderConfig) -> Bool = { _ in true }
    ) -> ModelCatalogBuilder {
        let modelsDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        return ModelCatalogBuilder(
            localModels: [],
            providers: ProviderDescriptor.catalog,
            customTranscriptionModels: [],
            customEnhancementModels: customEnhancementModels,
            controller: LocalModelController(
                whisperModelManager: WhisperModelManager(modelsDirectory: modelsDirectory),
                fluidAudioModelManager: FluidAudioModelManager(),
                transcribeCppModelManager: TranscribeCppModelManager.shared,
                warmupCoordinator: WhisperModelWarmupCoordinator.shared
            ),
            isProviderConnected: { _ in false },
            enhancementModels: { _ in [] },
            isCloudAllowed: isCloudAllowed,
            isLocalCLIAllowed: isLocalCLIAllowed,
            isCustomEnhancementAllowed: isCustomEnhancementAllowed
        )
    }

    private func itemIDs(_ sections: [ModelCatalogSection]) -> [String] {
        sections.flatMap { $0.items.map(\.id) }
    }

    func testCloudAllowedShowsCloudProvidersAndCustomTranscription() {
        let sections = builder(isCloudAllowed: true, isLocalCLIAllowed: true)
            .sections(scope: nil, query: "", showsAllLocalModels: true)
        let sectionIDs = sections.map(\.id)

        XCTAssertTrue(sectionIDs.contains("cloud"))
        XCTAssertTrue(sectionIDs.contains("custom-transcription"))
        XCTAssertTrue(itemIDs(sections).contains(ModelCatalogItem.localCLI.id))
        XCTAssertTrue(ProviderDescriptor.catalog.contains { $0.providerKey == "Zoom Scribe" })
    }

    func testCloudBlockedHidesCloudProvidersCustomTranscriptionAndCLI() {
        let catalog = builder(isCloudAllowed: false, isLocalCLIAllowed: false)

        for scope in [nil] + ModelCatalogScope.allCases.map(Optional.some) {
            let sections = catalog.sections(scope: scope, query: "", showsAllLocalModels: true)
            let sectionIDs = sections.map(\.id)
            let ids = itemIDs(sections)
            XCTAssertFalse(sectionIDs.contains("cloud"), "scope \(String(describing: scope))")
            XCTAssertFalse(sectionIDs.contains("custom-transcription"), "scope \(String(describing: scope))")
            XCTAssertFalse(ids.contains { $0.hasPrefix("provider:") }, "scope \(String(describing: scope))")
            XCTAssertFalse(ids.contains(ModelCatalogItem.localCLI.id), "scope \(String(describing: scope))")
        }

        XCTAssertEqual(catalog.count(for: .cloud), 0)
        // Searching for a cloud provider by name finds nothing.
        XCTAssertTrue(catalog.sections(scope: nil, query: "Zoom Scribe", showsAllLocalModels: true).isEmpty)
    }

    func testCloudBlockedKeepsOnlyAllowedCustomEnhancementModels() {
        let local = CustomAIProviderConfig(name: "Local", baseURL: "http://localhost:1234/v1", models: ["local"], selectedModel: "local")
        let remote = CustomAIProviderConfig(name: "Remote", baseURL: "https://api.example.com/v1", models: ["remote"], selectedModel: "remote")
        let catalog = builder(
            isCloudAllowed: false,
            isLocalCLIAllowed: false,
            customEnhancementModels: [local, remote],
            isCustomEnhancementAllowed: { CloudPolicy.isEnhancementProviderAllowed(.custom, customBaseURL: $0.baseURL, cloudAllowed: false) }
        )

        let ids = itemIDs(catalog.sections(scope: .custom, query: "", showsAllLocalModels: true))
        XCTAssertTrue(ids.contains(ModelCatalogItem.customEnhancement(local).id))
        XCTAssertFalse(ids.contains(ModelCatalogItem.customEnhancement(remote).id))
    }
}
