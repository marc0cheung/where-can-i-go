import SwiftUI

struct OpenWorldEasterEggView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale

    @State private var openCodes: Set<String> = []
    @State private var showMessage = false
    @State private var finished = false

    private let openColor = Color(red: 0.36, green: 0.82, blue: 0.52)

    private var signatureText: String {
        let prefix = locale.language.languageCode?.identifier == "zh" ? "——" : "— "
        return "\(prefix)\(AppInfo.displayName)"
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: TravelCardPalette.colors,
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 36) {
                Spacer()

                WorldMapView(visitedCodes: openCodes, visitedColor: openColor)
                    .padding(.horizontal)
                    .accessibilityHidden(true)

                VStack(spacing: 14) {
                    Text("easteregg.message")
                        .font(.title2.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                    Text("easteregg.subtitle")
                        .font(.body)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.75))
                    Text(verbatim: signatureText)
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.5))
                        .padding(.top, 8)
                }
                .padding(.horizontal, 32)
                .opacity(showMessage ? 1 : 0)
                .offset(y: showMessage ? 0 : 12)

                Spacer()

                // Always visible & usable so users can dismiss immediately if desired.
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 52, height: 52)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("Close")
                .padding(.bottom)
            }
        }
        .environment(\.colorScheme, .dark)
        .sensoryFeedback(.success, trigger: finished)
        .task { await openTheWorld() }
    }

    private func openTheWorld() async {
        await WorldShapeStore.shared.ensureLoaded()
        let codes = Set(WorldShapeStore.shared.shapes.map(\.iso)).filter { !$0.isEmpty }
        guard !Task.isCancelled else { return }

        if reduceMotion {
            openCodes = codes
        } else {
            do {
                try await Task.sleep(for: .milliseconds(500))
                let shuffled = codes.shuffled()
                let steps = 40
                let batch = max(1, Int((Double(shuffled.count) / Double(steps)).rounded(.up)))
                for start in stride(from: 0, to: shuffled.count, by: batch) {
                    try Task.checkCancellation()
                    openCodes.formUnion(shuffled[start..<min(start + batch, shuffled.count)])
                    try await Task.sleep(for: .milliseconds(60))
                }
            } catch {
                return
            }
        }
        guard !Task.isCancelled else { return }
        finished = true
        withAnimation(reduceMotion ? nil : .easeOut(duration: 1.2).delay(0.3)) {
            showMessage = true
        }
    }
}

#Preview {
    OpenWorldEasterEggView()
}
