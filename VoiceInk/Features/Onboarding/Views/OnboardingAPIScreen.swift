import SwiftUI

struct OnboardingAPIScreen: View {
    @ObservedObject private var cloudPolicyMonitor = CloudPolicyMonitor.shared
    @ObservedObject var aiService: AIService

    let contentMaxWidth: CGFloat
    let providerOptions: [AIProvider]
    @Binding var selectedProvider: AIProvider
    let isSelectedProviderVerified: Bool
    let canContinue: Bool
    @Binding var isShowingSkipWarning: Bool
    let onVerificationChanged: () -> Void
    let onBack: () -> Void
    let onContinue: () -> Void
    let onRequestSkip: () -> Void
    let onConfirmSkip: () -> Void

    var body: some View {
        OnboardingStepScreen(
            stage: .api,
            contentMaxWidth: contentMaxWidth
        ) {
            if CloudPolicy.isCloudAllowed {
                AIProviderVerificationCard(
                    aiService: aiService,
                    providerOptions: providerOptions,
                    selectedProvider: $selectedProvider,
                    onVerificationChanged: onVerificationChanged
                )
            } else {
                ManagedByOrganizationNotice(
                    message:
                        "Cloud AI providers are off. You can set up Ollama or VoiceInk Refine later in AI Models."
                )
            }
        } bottomBar: {
            if CloudPolicy.isCloudAllowed {
                cloudBottomBar
            } else {
                managedBottomBar
            }
        }
        .alert("Set up AI enhancement later?", isPresented: $isShowingSkipWarning) {
            Button("Go Back", role: .cancel) {}
            Button("Set It Up Later") {
                onConfirmSkip()
            }
        } message: {
            Text("Enhancement modes and AI actions will stay off until you add a key. You can set this up anytime from Settings.")
        }
    }

    /// With cloud providers off there's no key to enter, so Continue skips this step.
    private var managedBottomBar: some View {
        HStack(spacing: 0) {
            OnboardingSecondaryButton(title: "Back", action: onBack)

            Spacer(minLength: 12)

            OnboardingPrimaryButton(title: "Continue", isEnabled: true, action: onConfirmSkip)
        }
        .frame(maxWidth: OnboardingLayout.chromeMaxWidth)
    }

    private var cloudBottomBar: some View {
        HStack(spacing: 0) {
            OnboardingSecondaryButton(title: "Back", action: onBack)

            Spacer(minLength: 12)

            if !isSelectedProviderVerified {
                OnboardingTextButton(title: "Set It Up Later", action: onRequestSkip)
                    .padding(.trailing, 16)
            }

            OnboardingPrimaryButton(
                title: "Continue",
                isEnabled: canContinue && isSelectedProviderVerified,
                action: onContinue
            )
        }
        .frame(maxWidth: OnboardingLayout.chromeMaxWidth)
    }
}
