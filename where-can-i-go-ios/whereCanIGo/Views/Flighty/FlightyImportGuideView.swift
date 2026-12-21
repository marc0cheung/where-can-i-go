import SwiftUI
import UniformTypeIdentifiers

struct FlightyImportGuideView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var showImporter = false
    @State private var flightyURL: URL?
    @State private var flightySelection: FlightySelection?
    @State private var didCompleteImport = false
    @State private var importError: String?

    private struct FlightySelection: Identifiable {
        let id = UUID()
        let parsedLog: FlightyParsedLog
    }

    private var isBusy: Bool { flightyURL != nil || appState.isRestoring }

    var body: some View {
        Form {
            Section("flighty.guide.header") {
                guideStep(number: 1, text: "flighty.guide.step1")
                guideStep(number: 2, text: "flighty.guide.step2")
                guideStep(number: 3, text: "flighty.guide.step3")
            }

            Section {
                Button {
                    showImporter = true
                } label: {
                    Text("flighty.guide.selectFile")
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .buttonSizing(.flexible)
                .buttonStyle(.glassProminent)
                .disabled(isBusy)
                .listRowInsets(EdgeInsets(top: 6, leading: 4, bottom: 6, trailing: 4))
                .listRowBackground(Color.clear)

                if flightyURL != nil {
                    ProgressView("import.reading")
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }
            }
        }
        .navigationTitle("flighty.settings.entry")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.commaSeparatedText, .plainText]
        ) { result in
            switch result {
            case .success(let url):
                flightyURL = url
            case .failure(let error):
                if let cocoaError = error as? CocoaError, cocoaError.code == .userCancelled { return }
                importError = error.localizedDescription
            }
        }
        .task(id: flightyURL) {
            guard let flightyURL else { return }
            defer { self.flightyURL = nil }
            do {
                let parsed = try await FlightyCSV.readLog(from: flightyURL)
                try Task.checkCancellation()
                flightySelection = FlightySelection(parsedLog: parsed)
            } catch is CancellationError {
                return
            } catch {
                importError = error.localizedDescription
            }
        }
        // Pop the guide AFTER the sheet finishes dismissing so animations never collide.
        .sheet(item: $flightySelection, onDismiss: {
            if didCompleteImport {
                didCompleteImport = false
                dismiss()
            }
        }) { selection in
            FlightyImportView(parsedLog: selection.parsedLog) {
                didCompleteImport = true
            }
        }
        .optionalErrorAlert($importError, title: "import.error.title")
        .interactiveDismissDisabled(isBusy)
    }

    private func guideStep(number: Int, text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "\(number).circle.fill")
                .font(.title3)
                .foregroundStyle(Color.primary)
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
    }
}
