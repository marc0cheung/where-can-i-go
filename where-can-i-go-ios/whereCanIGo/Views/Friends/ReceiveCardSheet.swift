import SwiftUI

struct IncomingTravelCard: Identifiable {
    let id = UUID()
    let card: VerifiedTravelCard
    let receipt: TravelCardReceipt
}

/// Shows a received card, saves it, then offers to share the user's own card back.
struct ReceiveCardSheet: View {
    @Environment(FriendStore.self) private var friendStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let incoming: IncomingTravelCard

    @State private var savedFriend: Friend?
    @State private var shareBackOnlyFriend: Friend?
    @State private var wasUpdate = false
    @State private var showShare = false
    @State private var replaceCandidate: Friend?
    @State private var errorMessage: String?

    private var card: VerifiedTravelCard { incoming.card }
    private var payload: TravelCardPayload { card.payload }
    private var safetyCode: String { TravelCardCrypto.safetyCode(forPublicKey: card.publicKey) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    FriendHeader(
                        photoData: payload.photo,
                        title: payload.displayName,
                        subtitle: String(localized: "Safety code \(safetyCode)"),
                        caption: payload.createdDate.map {
                            String(localized: "Created \($0.formatted(date: .abbreviated, time: .shortened))")
                        })
                }

                if let savedFriend {
                    shareBackSections(savedFriend)
                } else {
                    receiptSections
                }
            }
            .navigationTitle("Travel Card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) { dismiss() }
                }
            }
            .navigationDestination(isPresented: $showShare) {
                ShareCardView(
                    recipientName: (savedFriend ?? shareBackOnlyFriend)?.name,
                    onFinish: { dismiss() }
                )
            }
            .confirmationDialog(
                "Replace \(replaceCandidate?.name ?? "")?",
                isPresented: Binding(get: { replaceCandidate != nil }, set: { if !$0 { replaceCandidate = nil } }),
                titleVisibility: .visible,
                presenting: replaceCandidate
            ) { friend in
                Button("Replace \(friend.name)", role: .destructive) {
                    save(replacing: friend.sharerID)
                }
            } message: { friend in
                Text("Future cards from \(friend.name) are accepted only from this new identity. Ask \(friend.name) to confirm that the safety code in their Sharing settings is \(safetyCode).")
            }
            .optionalErrorAlert($errorMessage, title: "Couldn't Save")
        }
    }

    @ViewBuilder
    private var receiptSections: some View {
        switch incoming.receipt {
        case .ownCard:
            Section {
                Text("This is your own travel card.")
            }

        case .unchanged(let existing):
            Section {
                Text("You already have this card from \(existing.name).")
            }
            Section {
                // Do not set `savedFriend` here so navigating back never shows a false "Added" banner.
                Button("Share My Travel Card") {
                    shareBackOnlyFriend = existing
                    showShare = true
                }
            }

        case .older(let existing):
            Section {
                Text("You already have a newer card from \(existing.name), received \(existing.lastReceivedAt.formatted(.relative(presentation: .named))). This card wasn't saved.")
            }

        case .update(let existing):
            Section {
                changeRow("Display Name",
                          old: existing.card.displayName, new: payload.displayName)
                changeRow("Profile Photo",
                          old: photoText(existing.card), new: photoText(payload),
                          forceChanged: existing.card.photo != payload.photo && existing.card.photo != nil && payload.photo != nil)
                changeRow("Been",
                          old: TravelCardText.count(existing.card.been?.count, wishlist: false),
                          new: TravelCardText.count(payload.been?.count, wishlist: false))
                changeRow("Wishlist",
                          old: TravelCardText.count(existing.card.wishlist?.count, wishlist: true),
                          new: TravelCardText.count(payload.wishlist?.count, wishlist: true))
            } header: {
                Text("Update \(existing.name)")
            } footer: {
                Text("The new card replaces the one you received \(existing.lastReceivedAt.formatted(.relative(presentation: .named))). Your nickname for this friend stays the same.")
            }
            Section {
                Button("Update Friend") { save() }
                    .bold()
            }

        case .new(let sameName):
            Section {
                TravelCardContentRows(summary: TravelCardSummary(payload: payload))
            } header: {
                Text("This Card Includes")
            }
            if sameName.isEmpty {
                Section {
                    Button("Add Friend") { save() }
                        .bold()
                }
            } else {
                Section {
                    Button("Add as New Friend") { save() }
                    ForEach(sameName) { friend in
                        Button {
                            replaceCandidate = friend
                        } label: {
                            HStack(spacing: 12) {
                                ProfileAvatar(photoData: friend.card.photo, size: 32)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Replace \(friend.name)")
                                        .foregroundStyle(.primary)
                                    Text(verbatim: "\(friend.safetyCode) · \(TravelCardText.lastReceived(friend.lastReceivedAt))")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } footer: {
                    Text("You already have a friend with this name. This card comes from a different sharing identity, such as a new phone or a different person. Replace the existing friend only after comparing safety codes.")
                }
            }
        }
    }

    private func changeRow(_ title: LocalizedStringKey, old: String, new: String, forceChanged: Bool = false) -> some View {
        LabeledContent(title) {
            if forceChanged {
                Text("Updated")
                    .foregroundStyle(.tint)
            } else if old == new {
                Text(verbatim: new)
            } else {
                Text(verbatim: "\(old) → \(new)")
                    .foregroundStyle(.tint)
                    .multilineTextAlignment(.trailing)
            }
        }
    }

    private func photoText(_ payload: TravelCardPayload) -> String {
        payload.photo == nil ? String(localized: "Not shared") : String(localized: "Included")
    }

    @ViewBuilder
    private func shareBackSections(_ friend: Friend) -> some View {
        Section {
            Label(wasUpdate ? "Updated \(friend.name)" : "Added \(friend.name)",
                  systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        }
        Section {
            Button("Share My Travel Card") { showShare = true }
                .bold()
            Button("Not Now") { dismiss() }
        } header: {
            Text("Share your travel card with \(friend.name)?")
        } footer: {
            Text("\(friend.name) can add you after receiving your card.")
        }
    }

    private func save(replacing replacedID: String? = nil) {
        if case .update = incoming.receipt { wasUpdate = true }
        if replacedID != nil { wasUpdate = true }
        do {
            let friend = try friendStore.save(card, replacing: replacedID)
            if reduceMotion {
                savedFriend = friend
            } else {
                withAnimation { savedFriend = friend }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
