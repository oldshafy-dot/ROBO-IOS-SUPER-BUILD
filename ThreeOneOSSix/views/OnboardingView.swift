import SwiftUI

/// Legacy onboarding entry point kept for project compatibility.
/// The active AIM CORE flow is presented by ContentView.
struct OnboardingView: View {
    var onComplete: () -> Void

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 18) {
                Text("AIM CORE")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)

                Text("Ready")
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.72))

                Button("Continue") {
                    onComplete()
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(24)
        }
        .preferredColorScheme(.dark)
    }
}
