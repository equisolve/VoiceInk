import SwiftUI

/// Shown above a practice step that runs AI enhancement through the organization AI endpoint before the person has
/// signed in. Offers Sign in with Equisolve, or Skip to leave the step and sign in later in AI Models.
struct OnboardingSignInRequiredCard: View {
    let signInURL: URL
    let onSkip: () -> Void
    @ObservedObject private var controller = ManagedAISignInController.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "person.crop.circle.badge.exclamationmark")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(AppTheme.Accent.primary)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Sign in to use AI enhancement")
                        .font(.system(size: 15, weight: .semibold))
                    Text(
                        "Your organization's AI cleanup needs your Equisolve account. Sign in to try it here, or skip and sign in later in AI Models."
                    )
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 10) {
                if controller.isSigningIn {
                    ProgressView().controlSize(.small)
                    Text("Finish signing in in your browser.")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    Button("Cancel") { controller.cancelSignIn() }
                        .controlSize(.large)
                } else {
                    Button("Sign in with Equisolve") {
                        controller.signIn(signInURL: signInURL)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    Spacer(minLength: 8)
                }

                Button("Skip") {
                    controller.cancelSignIn()
                    onSkip()
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .help("Continue without signing in. You can sign in later in AI Models.")
            }

            if let errorMessage = controller.errorMessage {
                Text(errorMessage)
                    .font(.system(size: 12))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppGroupedCardBackground(cornerRadius: AppTheme.Radius.large))
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.large, style: .continuous)
                .strokeBorder(AppTheme.Accent.border, lineWidth: 1)
        )
        .onAppear { controller.reload() }
    }
}
