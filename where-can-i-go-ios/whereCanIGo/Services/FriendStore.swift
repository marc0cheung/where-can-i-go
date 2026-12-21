import Foundation
import Observation
import OSLog

@MainActor
@Observable
final class FriendStore {
    private(set) var friends: [Friend] = [] {
        didSet { rebuildIndices() }
    }
    private(set) var sortedFriends: [Friend] = []
    private var friendsByID: [String: Friend] = [:]
    private(set) var loadError: String?
    /// A card file opened from outside the app, waiting for the Friends screen.
    var incomingCardURL: URL?

    private let fileURL: URL
    private let photosDirectory: URL
    private static let logger = Logger(subsystem: "com.marcocheung.whereCanIGo", category: "FriendStore")

    private struct StoredFile: Codable {
        var schemaVersion = 1
        var friends: [Friend]
    }

    init(fileURL: URL? = nil, photosDirectory: URL? = nil) {
        let resolvedFile = fileURL ?? URL.documentsDirectory.appendingPathComponent("friends.json")
        self.fileURL = resolvedFile
        self.photosDirectory = photosDirectory
            ?? resolvedFile.deletingLastPathComponent().appendingPathComponent("friend_photos", isDirectory: true)
        load()
    }

    private func rebuildIndices() {
        friendsByID = Dictionary(friends.map { ($0.sharerID, $0) }, uniquingKeysWith: { first, _ in first })
        sortedFriends = friends.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func friend(id: String) -> Friend? {
        friendsByID[id]
    }

    func load() {
        do {
            let data = try Data(contentsOf: fileURL)
            let decoded = try Self.decoder.decode(StoredFile.self, from: data)
            let hasInlinePhotos = decoded.friends.contains { $0.card.photo != nil }

            // Rehydrate external photos into memory for cards whose photo flag is on.
            var loaded = decoded.friends
            for idx in loaded.indices {
                if loaded[idx].card.photo == nil && loaded[idx].card.shared.photo {
                    let photoURL = photoFileURL(for: loaded[idx].sharerID)
                    if let photoBytes = try? Data(contentsOf: photoURL) {
                        loaded[idx].card.photo = photoBytes
                    }
                }
            }

            if hasInlinePhotos {
                // One-time transparent migration: extract inline base64 photos into `.completeFileProtection` files.
                try persist(loaded, force: true)
            } else {
                friends = loaded
                loadError = nil
            }
        } catch CocoaError.fileReadNoSuchFile {
            friends = []
            loadError = nil
        } catch {
            Self.logger.error("Failed to load friends.json: \(error.localizedDescription)")
            loadError = error.localizedDescription
        }
    }

    // MARK: Receiving

    func receipt(for card: VerifiedTravelCard, ownSharerID: String?) -> TravelCardReceipt {
        if card.sharerID == ownSharerID { return .ownCard }
        if let existing = friend(id: card.sharerID) {
            if card.payload.cardRevision > existing.card.cardRevision { return .update(existing: existing) }
            if card.payload.cardRevision == existing.card.cardRevision { return .unchanged(existing: existing) }
            return .older(existing: existing)
        }
        let name = card.payload.displayName.lowercased()
        let sameName = friends.filter {
            $0.card.displayName.lowercased() == name || $0.name.lowercased() == name
        }
        return .new(sameName: sameName)
    }

    /// Saves the card as a new friend, or replaces the snapshot of an existing one.
    @discardableResult
    func save(_ card: VerifiedTravelCard, replacing replacedID: String? = nil, now: Date = Date()) throws -> Friend {
        guard loadError == nil else { throw StoreError.loadFailed }
        let existing = friend(id: card.sharerID)
        if let existing {
            guard existing.publicKey == card.publicKey,
                  card.payload.cardRevision > existing.card.cardRevision else {
                return existing
            }
        }
        let previous = existing ?? replacedID.flatMap(friend(id:))
        var updated = friends
        updated.removeAll { $0.sharerID == card.sharerID || $0.sharerID == replacedID }
        // friends.json stores whole seconds, so the in-memory copy matches what reloads.
        let now = Date(timeIntervalSince1970: now.timeIntervalSince1970.rounded(.down))
        let friend = Friend(
            sharerID: card.sharerID,
            publicKey: card.publicKey,
            nickname: previous?.nickname,
            addedAt: previous?.addedAt ?? now,
            lastReceivedAt: now,
            card: card.payload
        )
        updated.append(friend)
        try persist(updated)
        return friend
    }

    func setNickname(_ nickname: String?, for id: String) throws {
        guard loadError == nil else { throw StoreError.loadFailed }
        guard let index = friends.firstIndex(where: { $0.sharerID == id }) else { return }
        var updated = friends
        updated[index].nickname = Friend.normalizedNickname(nickname)
        try persist(updated)
    }

    func remove(id: String) throws {
        guard loadError == nil else { throw StoreError.loadFailed }
        try persist(friends.filter { $0.sharerID != id })
    }

    // MARK: Backup

    func snapshot() -> [Friend] { friends }

    func replaceAll(with newFriends: [Friend]) throws {
        try persist(newFriends, force: true)
    }

    /// Keeps the newer card for each friend; local nicknames on this device win.
    func merge(_ incoming: [Friend]) throws -> Int {
        guard loadError == nil else { throw StoreError.loadFailed }
        var byID = friendsByID
        var changed = 0
        for friend in incoming {
            if var existing = byID[friend.sharerID] {
                guard existing.publicKey == friend.publicKey else { continue }
                if friend.card.cardRevision > existing.card.cardRevision {
                    existing.card = friend.card
                    existing.lastReceivedAt = max(existing.lastReceivedAt, friend.lastReceivedAt)
                    if existing.nickname == nil { existing.nickname = friend.nickname }
                    byID[friend.sharerID] = existing
                    changed += 1
                } else if friend.card.cardRevision == existing.card.cardRevision,
                          existing.nickname == nil, let incomingNickname = friend.nickname {
                    existing.nickname = incomingNickname
                    byID[friend.sharerID] = existing
                    changed += 1
                }
            } else {
                byID[friend.sharerID] = friend
                changed += 1
            }
        }
        if changed > 0 {
            let sorted = byID.values.sorted { $0.sharerID < $1.sharerID }
            try persist(sorted)
        }
        return changed
    }

    // MARK: Persistence

    private func photoFileURL(for sharerID: String) -> URL {
        photosDirectory.appendingPathComponent("\(sharerID).jpg")
    }

    private func persist(_ newFriends: [Friend], force: Bool = false) throws {
        guard force || loadError == nil else { throw StoreError.loadFailed }

        let manager = FileManager.default
        let activeIDs = Set(newFriends.map(\.sharerID))
        let needsPhotoDir = newFriends.contains { $0.card.photo != nil }
        if needsPhotoDir {
            try manager.createDirectory(
                at: photosDirectory,
                withIntermediateDirectories: true,
                attributes: [.protectionKey: FileProtectionType.complete]
            )
        }

        // Write each friend's photo to its own protected file and strip inline base64 from friends.json.
        var strippedForJSON: [Friend] = []
        strippedForJSON.reserveCapacity(newFriends.count)
        for friend in newFriends {
            let photoURL = photoFileURL(for: friend.sharerID)
            if let photoData = friend.card.photo {
                try photoData.write(to: photoURL, options: [.atomic, .completeFileProtection])
            } else if manager.fileExists(atPath: photoURL.path) {
                try? manager.removeItem(at: photoURL)
            }
            var stripped = friend
            stripped.card.photo = nil
            strippedForJSON.append(stripped)
        }

        // Clean up orphaned friend photo files.
        if let existingFiles = try? manager.contentsOfDirectory(at: photosDirectory, includingPropertiesForKeys: nil) {
            for file in existingFiles where file.pathExtension == "jpg" {
                let id = file.deletingPathExtension().lastPathComponent
                if !activeIDs.contains(id) {
                    try? manager.removeItem(at: file)
                }
            }
        }

        let data = try Self.encoder.encode(StoredFile(friends: strippedForJSON))
        try data.write(to: fileURL, options: [.atomic, .completeFileProtection])
        friends = newFriends
        loadError = nil
    }

    enum StoreError: LocalizedError {
        case loadFailed

        var errorDescription: String? {
            String(localized: "Your friends could not be loaded. Retry loading them before making changes.")
        }
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
