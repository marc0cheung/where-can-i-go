import SwiftUI
import UniformTypeIdentifiers

struct ExportDataView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    let service: UserDataTransferService

    @State private var options = UserDataTransferService.ExportOptions()
    @State private var isPreparing = false
    @State private var showExporter = false
    @State private var showIdentityWarning = false
    @State private var exportDocument: UserDataBackupDocument?
    @State private var skippedFileNames: [String] = []
    @State private var exportCompleted = false
    @State private var notice: TransferNotice?
    @State private var hasSharingIdentity = false

    private var isBusy: Bool { isPreparing || showExporter || appState.isRestoring }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("export.recordsOnly.note")
                    Toggle("transfer.profilePhoto", isOn: $options.includeProfilePhoto)
                    Toggle("transfer.visaAttachments", isOn: $options.includeVisaAttachments)
                } footer: {
                    if options.includeProfilePhoto || options.includeVisaAttachments {
                        Text("export.mediaPrivacy.note")
                    }
                }
                BackupRecordCounts(
                    visas: appState.data.personalVisas.count,
                    visits: appState.data.visits.count,
                    wishlist: appState.data.plannedTrips.count
                )
                Section {
                    Toggle("Friends (\(service.friendCount))", isOn: $options.includeFriends)
                        .disabled(service.friendCount == 0)
                    Toggle("Sharing Identity", isOn: $options.includeSharingIdentity)
                        .disabled(!hasSharingIdentity)
                } header: {
                    Text("Friends")
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        if options.includeFriends {
                            Text("Friends' cards contain other people's travel records. Store this file somewhere private.")
                        }
                        if options.includeSharingIdentity {
                            Text("The sharing identity is saved without a password. Anyone with this file can make travel cards that your friends accept as yours.")
                        } else {
                            Text("Include the sharing identity when moving to a device without iCloud Keychain, so friends keep recognizing your cards.")
                        }
                    }
                }
                if exportCompleted, !skippedFileNames.isEmpty {
                    Section("export.skipped.title") {
                        ForEach(Array(skippedFileNames.enumerated()), id: \.offset) { _, name in
                            Text(verbatim: name)
                        }
                    }
                }
            }
            .disabled(isBusy)
            .navigationTitle("Export Data")
            .centeredNavigationTitle("Export Data")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .cancel) { dismiss() }
                        .disabled(isBusy)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if isPreparing {
                        ProgressView()
                            .accessibilityLabel("export.preparing")
                    } else {
                        Button("export.action") {
                            if options.includeSharingIdentity {
                                showIdentityWarning = true
                            } else {
                                startExport()
                            }
                        }
                        .disabled(isBusy)
                    }
                }
            }
            .alert("Export Private Signing Key?", isPresented: $showIdentityWarning) {
                Button("Export Anyway", role: .destructive) { startExport() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This backup will contain your sharing identity in plain text without a password. Store it somewhere private and never share it with others.")
            }
            .fileExporter(
                isPresented: $showExporter,
                document: exportDocument,
                contentType: .json,
                defaultFilename: UserDataBackupDocument.defaultFileName(),
                onCompletion: finishExport
            )
            .task(id: isPreparing) {
                guard isPreparing else { return }
                defer { isPreparing = false }
                do {
                    try Task.checkCancellation()
                    let built = try await service.makeBackup(options: options)
                    try Task.checkCancellation()
                    skippedFileNames = built.result.skippedFileNames
                    exportDocument = UserDataBackupDocument(encodedData: built.encodedData)
                    showExporter = true
                } catch is CancellationError {
                    return
                } catch {
                    notice = TransferNotice(title: "export.error.title", message: error.localizedDescription)
                }
            }
            .alert(
                notice?.title ?? "",
                isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })
            ) {
                Button("OK", role: .cancel) { notice = nil }
            } message: {
                Text(verbatim: notice?.message ?? "")
            }
            .task {
                do {
                    hasSharingIdentity = try SharingIdentity.currentKey() != nil
                } catch {
                    hasSharingIdentity = false
                }
            }
        }
        .interactiveDismissDisabled(isBusy)
    }

    private func startExport() {
        exportCompleted = false
        skippedFileNames = []
        exportDocument = nil
        isPreparing = true
    }

    private func finishExport(_ completion: Result<URL, Error>) {
        // Drop the pre-encoded backup bytes (which may include raw private key + media) immediately.
        exportDocument = nil
        switch completion {
        case .success:
            exportCompleted = true
            var message = String(localized: "export.success.message")
            if !skippedFileNames.isEmpty {
                message += "\n\n" + String(localized: "export.skipped.title")
            }
            notice = TransferNotice(title: "export.success.title", message: message)
        case .failure(let error):
            if let cocoaError = error as? CocoaError, cocoaError.code == .userCancelled { return }
            notice = TransferNotice(title: "export.error.title", message: error.localizedDescription)
        }
    }
}

struct ImportPreviewView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    let service: UserDataTransferService
    let backup: UserDataBackup

    @State private var mode: UserDataImportMode = .merge
    @State private var initialized = false
    @State private var summary: UserDataRestoreSummary?
    @State private var showReplaceConfirmation = false
    @State private var isImporting = false
    @State private var didImport = false
    @State private var notice: TransferNotice?

    private var isBusy: Bool { isImporting || appState.isRestoring }

    var body: some View {
        NavigationStack {
            Form {
                let details = backup.previewDetails
                Section("import.backupDetails") {
                    LabeledContent("import.exportedAt") {
                        Text(details.exportedAt, format: .dateTime.year().month().day().hour().minute())
                    }
                    LabeledContent("import.appVersion", value: displayValue(details.appVersion))
                    LabeledContent("Passport", value: displayValue(details.passportCode))
                    LabeledContent("transfer.profilePhoto", value: inclusionText(details.includesProfilePhoto))
                    LabeledContent("transfer.visaAttachments", value: inclusionText(details.includesVisaAttachments))
                    LabeledContent("Friends",
                                   value: details.friendCount.map { $0.formatted() }
                                   ?? String(localized: "transfer.notIncluded"))
                    LabeledContent("Sharing Identity", value: inclusionText(details.includesSharingIdentity))
                }
                BackupRecordCounts(
                    visas: details.personalVisaCount,
                    visits: details.visitCount,
                    wishlist: details.wishlistCount
                )
                Section {
                    Picker("import.mode", selection: $mode) {
                        Text("import.mode.replace").tag(UserDataImportMode.replace)
                        Text("import.mode.merge").tag(UserDataImportMode.merge)
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    switch mode {
                    case .replace: Text("import.replace.note")
                    case .merge: Text("import.merge.note")
                    }
                }
                if details.personalVisaCount > 0 && !details.includesVisaAttachments {
                    Section {
                        Text("import.attachmentsNotIncluded.note")
                            .foregroundStyle(.secondary)
                    }
                }
                if details.friendCount != nil || details.includesSharingIdentity {
                    Section {
                        switch mode {
                        case .replace:
                            Text("Friends and the sharing identity in the file replace the ones on this device.")
                        case .merge:
                            Text("Friends in the file are added, and newer cards update existing friends. The sharing identity is used only if this device doesn't have one yet.")
                        }
                    }
                    .foregroundStyle(.secondary)
                }
                if let summary {
                    Section {
                        let rows = restoreSummaryRows(summary, completed: didImport)
                        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                            LabeledContent {
                                Text(verbatim: row.value)
                            } label: {
                                Text(row.title)
                            }
                        }
                        if summary.mediaSkipped > 0 || summary.entryPoliciesSkipped > 0 {
                            Text("import.newerContent.note")
                                .foregroundStyle(.secondary)
                        }
                    } header: {
                        if didImport {
                            Text("import.success.title")
                        } else {
                            Text("import.preview.title")
                        }
                    }
                }
            }
            .disabled(isBusy || didImport)
            .navigationTitle("Import Data")
            .centeredNavigationTitle("Import Data")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if didImport {
                        Button(role: .close) { dismiss() }
                    } else {
                        Button(role: .cancel) { dismiss() }
                            .disabled(isBusy)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if isImporting {
                        ProgressView()
                            .accessibilityLabel("import.progress")
                    } else if !didImport {
                        Button("import.action") {
                            switch mode {
                            case .replace: showReplaceConfirmation = true
                            case .merge: isImporting = true
                            }
                        }
                        .disabled(isBusy || summary == nil)
                    }
                }
            }
            .task {
                if !initialized {
                    initialized = true
                    let bundled = appState.bundledDefaultVisas(for: appState.data.passportCode)
                    let isDefaultPolicies = appState.data.defaultVisas == bundled
                    let isEmptyDevice = appState.data.personalVisas.isEmpty
                        && appState.data.visits.isEmpty
                        && appState.data.plannedTrips.isEmpty
                        && service.friendCount == 0
                        && isDefaultPolicies
                    let initialMode: UserDataImportMode = isEmptyDevice ? .replace : .merge
                    if mode != initialMode {
                        mode = initialMode
                    } else {
                        await refreshPreview()
                    }
                }
            }
            .onChange(of: mode) { _, _ in
                Task { await refreshPreview() }
            }
            .onChange(of: appState.dataRevision) { _, _ in
                guard !isBusy, !didImport else { return }
                showReplaceConfirmation = false
                Task { await refreshPreview() }
            }
            .alert("import.replace.confirm.title", isPresented: $showReplaceConfirmation) {
                Button("import.mode.replace", role: .destructive) { isImporting = true }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("import.replace.confirm.message")
            }
            .task(id: isImporting) {
                guard isImporting else { return }
                defer { isImporting = false }
                do {
                    let restored = try await service.importBackup(backup, mode: mode)
                    summary = restored
                    didImport = true
                    let message = restoreSummaryRows(restored, completed: true).map {
                        String(localized: $0.title) + ": " + $0.value
                    }.joined(separator: "\n")
                    notice = TransferNotice(title: "import.success.title", message: message)
                } catch is CancellationError {
                    return
                } catch {
                    await refreshPreview()
                    notice = TransferNotice(title: "import.error.title", message: error.localizedDescription)
                }
            }
            .alert(
                notice?.title ?? "",
                isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })
            ) {
                Button("OK", role: .cancel) {
                    notice = nil
                    if didImport { dismiss() }
                }
            } message: {
                Text(verbatim: notice?.message ?? "")
            }
        }
        .interactiveDismissDisabled(isBusy)
    }

    private func refreshPreview() async {
        do {
            summary = try await service.preview(backup, mode: mode)
        } catch {
            summary = nil
            notice = TransferNotice(title: "import.error.title", message: error.localizedDescription)
        }
    }

    private func displayValue(_ value: String) -> String {
        value.isEmpty ? String(localized: "transfer.notProvided") : value
    }

    private func inclusionText(_ included: Bool) -> String {
        included ? String(localized: "transfer.included") : String(localized: "transfer.notIncluded")
    }
}

private struct BackupRecordCounts: View {
    let visas: Int
    let visits: Int
    let wishlist: Int

    var body: some View {
        Section("transfer.records") {
            LabeledContent("My Visas", value: visas.formatted())
            LabeledContent("transfer.visits", value: visits.formatted())
            LabeledContent("Wishlist", value: wishlist.formatted())
        }
    }
}

private struct TransferNotice: Identifiable {
    let id = UUID()
    let title: LocalizedStringKey
    let message: String
}

private func restoreSummaryRows(
    _ summary: UserDataRestoreSummary, completed: Bool
) -> [(title: LocalizedStringResource, value: String)] {
    func countText(_ added: Int, _ skipped: Int) -> String {
        switch summary.mode {
        case .replace:
            let format = completed
                ? String(localized: "import.count.imported")
                : String(localized: "import.count.willImport")
            return String.localizedStringWithFormat(format, added)
        case .merge:
            let format = completed
                ? String(localized: "import.count.merged")
                : String(localized: "import.count.willMerge")
            return String.localizedStringWithFormat(format, added, skipped)
        }
    }
    var rows: [(title: LocalizedStringResource, value: String)] = [
        ("My Visas", countText(summary.personalVisasAdded, summary.personalVisasSkipped)),
        ("transfer.visits", countText(summary.visitsAdded, summary.visitsSkipped)),
        ("Wishlist", countText(summary.wishlistAdded, summary.wishlistSkipped))
    ]
    if summary.mediaSkipped > 0 {
        rows.append(("import.summary.mediaSkipped", summary.mediaSkipped.formatted()))
    }
    if summary.entryPoliciesSkipped > 0 {
        rows.append(("import.summary.entryPoliciesSkipped", summary.entryPoliciesSkipped.formatted()))
    }
    if summary.wishlistResolvedAsVisited > 0 {
        rows.append(("import.summary.wishlistResolved", summary.wishlistResolvedAsVisited.formatted()))
    }
    if summary.passportChanged {
        rows.append((
            "Passport",
            completed ? String(localized: "import.updated") : String(localized: "import.willUpdate")
        ))
    }
    if completed, summary.profileUpdated {
        rows.append(("User Profile", String(localized: "import.updated")))
    }
    if completed, summary.friendsRestored > 0 {
        rows.append(("Friends", summary.friendsRestored.formatted()))
    }
    if completed, summary.sharingIdentityRestored {
        rows.append(("Sharing Identity", String(localized: "import.updated")))
    }
    if completed, summary.sharingIdentityKept {
        rows.append(("Sharing Identity", String(localized: "Kept this device's identity")))
    }
    return rows
}
