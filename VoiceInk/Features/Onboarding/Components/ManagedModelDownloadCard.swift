import SwiftUI

/// The model managed onboarding waits for, and whether the organization chose it.
struct OnboardingManagedModel {
    let model: any TranscriptionModel
    let isOrganizationChoice: Bool
}

/// A download card for a Whisper or transcribe.cpp model, so managed onboarding can show and download the
/// organization's default whatever kind of local model it is. It uses the same download state as AI Models.
struct ManagedModelDownloadCard: View {
    let model: any TranscriptionModel
    @EnvironmentObject private var whisperModelManager: WhisperModelManager
    @EnvironmentObject private var fluidAudioModelManager: FluidAudioModelManager
    @ObservedObject private var transcribeCppModelManager = TranscribeCppModelManager.shared
    @ObservedObject private var warmupCoordinator = WhisperModelWarmupCoordinator.shared

    private var controller: LocalModelController {
        LocalModelController(
            whisperModelManager: whisperModelManager,
            fluidAudioModelManager: fluidAudioModelManager,
            transcribeCppModelManager: transcribeCppModelManager,
            warmupCoordinator: warmupCoordinator
        )
    }

    var body: some View {
        let state = controller.state(for: model)
        let sizeText = controller.specs(for: model).sizeText

        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(model.displayName)
                    .font(.system(size: 15, weight: .semibold))
                if let sizeText {
                    Text(sizeText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }

            Text(model.description)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            switch state {
            case .notDownloaded:
                Button("Download") { controller.download(model) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            case .downloading(let progress, let isIndeterminate):
                HStack(spacing: 10) {
                    if isIndeterminate {
                        ProgressView().controlSize(.small)
                        Text("Downloading…").font(.caption).foregroundStyle(.secondary)
                    } else {
                        ProgressView(value: progress)
                        Text(progress, format: .percent.precision(.fractionLength(0)))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Button("Cancel") { controller.cancelDownload(model) }
                        .controlSize(.small)
                }
            case .optimizing:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Optimizing for this Mac…").font(.caption).foregroundStyle(.secondary)
                }
            case .downloaded, .builtIn:
                Label("Downloaded", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(AppTheme.Status.positive)
            case .unavailable(let reason):
                Text(reason)
                    .font(.caption)
                    .foregroundStyle(AppTheme.Status.error)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .appGroupedCard(cornerRadius: AppTheme.Radius.large)
    }
}
