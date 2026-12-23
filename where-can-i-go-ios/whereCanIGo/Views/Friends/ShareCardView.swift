import SwiftUI

/// Confirms what the next card contains, then builds & signs off `@MainActor` before opening the share sheet.
struct ShareCardView: View {
    @Environment(AppState.self) private var appState
    @Environment(UserProfileStore.self) private var profileStore

    var recipientName: String?
    let onFinish: () -> Void

    @State private var options = SharingOptions.load()
    @State private var rememberAsDefault = false
    @State private var sharedFile: SharedFile?
    @State private var isCreatingCard = false
    @State private var errorMessage: String?

    private var displayName: String {
        options.resolvedDisplayName(profileName: profileStore.profile.name)
    }

    private var hasPhoto: Bool { profileStore.profile.photoData != nil }

    private var summary: TravelCardSummary {
        TravelCardSummary(
            displayName: displayName,
            hasPhoto: options.includePhoto && hasPhoto,
            photoShared: options.includePhoto,
            beenCount: options.includeBeen ? appState.data.visits.count : nil,
            beenFields: options.includeBeen ? options.beenFields : nil,
            wishlistCount: options.includeWishlist ? appState.data.plannedTrips.count : nil,
            wishlistFields: options.includeWishlist ? options.wishlistFields : nil
        )
    }

    var body: some View {
        Form {
            Section {
                TravelCardContentRows(summary: summary)
            } header: {
                Text("This Card Includes")
            } footer: {
                Text("Notes, passport details, My Visas and visa attachments stay on this device. Friends keep the copy they receive, and later changes reach them only when you share again.")
            }

            SharingOptionsSections(options: $options,
                                   profileName: profileStore.profile.name,
                                   hasProfilePhoto: hasPhoto)

            Section {
                Toggle("Remember as Default", isOn: $rememberAsDefault)
            }
        }
        .navigationTitle(Text(verbatim: recipientName.map { String(localized: "Share with \($0)") }
                              ?? String(localized: "Share My Travel Card")))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if isCreatingCard {
                    ProgressView()
                } else {
                    Button("Share") { share() }
                        .disabled(displayName.isEmpty || profileStore.loadFailed)
                }
            }
        }
        .onAppear {
            if !hasPhoto { options.includePhoto = false }
        }
        .sheet(item: $sharedFile) { file in
            ActivityView(items: [file.url]) { completed in
                TravelCardBuilder.cleanupTemporaryFile(file.url)
                sharedFile = nil
                if completed { onFinish() }
            }
            .presentationDetents([.medium, .large])
        }
        .optionalErrorAlert($errorMessage, title: "Couldn't Create Travel Card")
    }

    private func share() {
        guard !isCreatingCard else { return }
        if rememberAsDefault { options.save() }
        isCreatingCard = true
        let opts = options
        let profile = profileStore.profile
        let data = appState.exportSnapshot()
        Task {
            defer { isCreatingCard = false }
            do {
                let result = try await TravelCardBuilder.makeFile(options: opts, profile: profile, data: data)
                sharedFile = SharedFile(url: result.fileURL)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

struct ShareCardSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ShareCardView(onFinish: { dismiss() })
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(role: .cancel) { dismiss() }
                    }
                }
        }
    }
}
