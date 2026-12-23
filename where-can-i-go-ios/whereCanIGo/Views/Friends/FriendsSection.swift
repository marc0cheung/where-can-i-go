import SwiftUI
import UniformTypeIdentifiers

/// Dedicated tab container hosting sheets, file importer, and alerts outside the scrollable `List`.
struct FriendsTabView: View {
    @Environment(FriendStore.self) private var friendStore

    @State private var showShare = false
    @State private var showImporter = false
    @State private var pickedURL: URL?
    @State private var incoming: IncomingTravelCard?
    @State private var pendingIncomingURL: URL?
    @State private var selectedFriend: Friend?
    @State private var pendingRemoval: Friend?
    @State private var errorMessage: String?
    @State private var errorTitle: LocalizedStringKey = "Couldn't Open Travel Card"

    private var hasActivePresentation: Bool {
        showShare || incoming != nil || selectedFriend != nil
    }

    var body: some View {
        List {
            FriendsSection(
                onShareTapped: { showShare = true },
                onAddTapped: { showImporter = true },
                onSelectFriend: { selectedFriend = $0 },
                onRemoveFriend: { pendingRemoval = $0 }
            )
        }
        .cardListStyle()
        .sheet(isPresented: $showShare) { ShareCardSheet() }
        .sheet(item: $incoming) { incoming in
            ReceiveCardSheet(incoming: incoming)
        }
        .sheet(item: $selectedFriend) { friend in
            FriendDetailSheet(friendID: friend.sharerID)
        }
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.travelCard, .json]) { result in
            switch result {
            case .success(let url): pickedURL = url
            case .failure(let error):
                if let cocoaError = error as? CocoaError, cocoaError.code == .userCancelled { return }
                showError(error)
            }
        }
        .task(id: friendStore.incomingCardURL) {
            guard let url = friendStore.incomingCardURL else { return }
            friendStore.incomingCardURL = nil
            if hasActivePresentation {
                pendingIncomingURL = url
            } else {
                await open(url)
            }
        }
        .onChange(of: hasActivePresentation) { _, active in
            guard !active, let url = pendingIncomingURL else { return }
            pendingIncomingURL = nil
            Task { await open(url) }
        }
        .task(id: pickedURL) {
            guard let url = pickedURL else { return }
            pickedURL = nil
            await open(url)
        }
        .confirmationDialog("Remove \(pendingRemoval?.name ?? "")?",
                            isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
                            titleVisibility: .visible,
                            presenting: pendingRemoval) { friend in
            Button("Remove Friend", role: .destructive) {
                do {
                    try friendStore.remove(id: friend.sharerID)
                } catch {
                    errorTitle = "Couldn't Save"
                    errorMessage = error.localizedDescription
                }
            }
        } message: { _ in
            Text("This deletes their card from this device. Your friend isn't notified, and they keep any card you shared.")
        }
        .optionalErrorAlert($errorMessage, title: errorTitle)
    }

    private func open(_ url: URL) async {
        do {
            let card = try await TravelCardReader.read(from: url)
            let ownID = try? SharingIdentity.currentSharerID()
            incoming = IncomingTravelCard(
                card: card,
                receipt: friendStore.receipt(for: card, ownSharerID: ownID)
            )
        } catch {
            showError(error)
        }
    }

    private func showError(_ error: Error) {
        errorTitle = "Couldn't Open Travel Card"
        errorMessage = error.localizedDescription
    }
}

/// Travel-card actions and friend rows for the Friends tab.
struct FriendsSection: View {
    @Environment(FriendStore.self) private var friendStore

    let onShareTapped: () -> Void
    let onAddTapped: () -> Void
    let onSelectFriend: (Friend) -> Void
    let onRemoveFriend: (Friend) -> Void

    var body: some View {
        VStack(spacing: 10) {
            Button(action: onShareTapped) {
                Label("Share My Travel Card", systemImage: "square.and.arrow.up")
                    .cardActionLabel()
            }
            .buttonStyle(.plain)

            Button(action: onAddTapped) {
                Label("Add Friend", systemImage: "person.badge.plus")
                    .cardActionLabel()
            }
            .buttonStyle(.plain)
        }
        .cardListRow()

        if let loadError = friendStore.loadError {
            VStack(alignment: .leading, spacing: 8) {
                Label("Couldn't load friends", systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)
                Text(verbatim: loadError).font(.caption).foregroundStyle(.secondary)
                Button("Try Again") { friendStore.load() }
                    .font(.subheadline)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .cardListRow()
        } else if friendStore.sortedFriends.isEmpty {
            EmptyStateCard(
                systemImage: "person.2",
                title: "No friends yet",
                message: "Exchange travel cards with friends to see where they've been and where they want to go, even offline. Cards update only when a friend shares again."
            )
            .cardListRow()
        } else {
            Text("Friends")
                .font(.subheadline.bold())
                .foregroundStyle(.secondary)
                .cardListRow()

            ForEach(friendStore.sortedFriends) { friend in
                Button {
                    onSelectFriend(friend)
                } label: {
                    FriendRow(friend: friend)
                }
                .buttonStyle(.plain)
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button {
                        onRemoveFriend(friend)
                    } label: {
                        Image(systemName: "person.badge.minus")
                    }
                    .accessibilityLabel(Text("Remove Friend"))
                    .tint(.red)
                }
                .cardListRow()
            }
        }
    }
}

struct FriendRow: View {
    let friend: Friend

    var body: some View {
        HStack(spacing: 12) {
            ProfileAvatar(photoData: friend.card.photo, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: friend.name)
                    .font(.subheadline.weight(.semibold))
                Text(TravelCardText.lastReceived(friend.lastReceivedAt))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .frame(minHeight: 56)
        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
