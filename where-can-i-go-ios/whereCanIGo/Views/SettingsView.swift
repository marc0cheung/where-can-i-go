import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    let profileStore: UserProfileStore
    let friendStore: FriendStore

    @State private var showExport = false
    @State private var showImporter = false
    @State private var importURL: URL?
    @State private var importSelection: ImportSelection?
    @State private var importError: String?
    @AppStorage(SearchEngine.storageKey) private var searchEngine: SearchEngine = .google

    private var service: UserDataTransferService {
        UserDataTransferService(appState: appState, profileStore: profileStore, friendStore: friendStore)
    }

    private var isBusy: Bool { importURL != nil || appState.isRestoring }

    private struct ImportSelection: Identifiable {
        let id = UUID()
        let backup: UserDataBackup
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("General") {
                    Picker(selection: $searchEngine) {
                        ForEach(SearchEngine.allCases) { engine in
                            Text(verbatim: engine.displayName).tag(engine)
                        }
                    } label: {
                        Label("Search Engine", systemImage: "magnifyingglass")
                            .foregroundStyle(Color.primary)
                    }
                }

                Section {
                    NavigationLink {
                        SharingSettingsView()
                    } label: {
                        Label("Sharing", systemImage: "person.2")
                            .foregroundStyle(Color.primary)
                    }
                } header: {
                    Text("Friends")
                } footer: {
                    Text("Choose what your travel card includes by default.")
                }

                Section("Manage Data") {
                    Button {
                        showExport = true
                    } label: {
                        Label("Export Data", systemImage: "square.and.arrow.up")
                            .foregroundStyle(Color.primary)
                    }
                    Button {
                        showImporter = true
                    } label: {
                        Label("Import Data", systemImage: "square.and.arrow.down")
                            .foregroundStyle(Color.primary)
                    }
                    NavigationLink {
                        FlightyImportGuideView()
                    } label: {
                        Label("flighty.settings.entry", systemImage: "paperplane")
                            .foregroundStyle(Color.primary)
                    }
                    if importURL != nil {
                        ProgressView("import.reading")
                    }
                }

                Section("Support") {
                    NavigationLink {
                        FAQView()
                    } label: {
                        Label("FAQ", systemImage: "questionmark.circle")
                            .foregroundStyle(Color.primary)
                    }
                    NavigationLink {
                        FeedbackView()
                    } label: {
                        Label("Send Feedback", systemImage: "envelope")
                            .foregroundStyle(Color.primary)
                    }
                }

                Section {
                    NavigationLink {
                        AboutView()
                    } label: {
                        Label("About", systemImage: "info.circle")
                            .foregroundStyle(Color.primary)
                    }
                    NavigationLink {
                        PrivacyPolicyView()
                    } label: {
                        Label("Privacy Policy", systemImage: "hand.raised")
                            .foregroundStyle(Color.primary)
                    }
                } header: {
                    Text("About")
                } footer: {
                    VStack(spacing: 2) {
                        Text("Version \(AppInfo.version) (\(AppInfo.build))")
                        BundledPolicyUpdatedNote(updatedAt: appState.bundledEntryPolicyUpdatedAt, style: .footer)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                }
            }
            .disabled(isBusy)
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) { dismiss() }
                        .disabled(isBusy)
                }
            }
            .sheet(isPresented: $showExport) {
                ExportDataView(service: service)
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
                switch result {
                case .success(let url):
                    importURL = url
                case .failure(let error):
                    if let cocoaError = error as? CocoaError, cocoaError.code == .userCancelled { return }
                    importError = error.localizedDescription
                }
            }
            .task(id: importURL) {
                guard let importURL else { return }
                defer { self.importURL = nil }
                do {
                    let backup = try await service.readBackup(from: importURL)
                    try Task.checkCancellation()
                    importSelection = ImportSelection(backup: backup)
                } catch is CancellationError {
                    return
                } catch {
                    importError = error.localizedDescription
                }
            }
            .sheet(item: $importSelection) { selection in
                ImportPreviewView(service: service, backup: selection.backup)
            }
            .optionalErrorAlert($importError, title: "import.error.title")
        }
        .interactiveDismissDisabled(isBusy)
    }
}
