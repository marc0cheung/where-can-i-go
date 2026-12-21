import CryptoKit
import Foundation

/// Defaults for the next travel card. Stored in UserDefaults; every option starts off.
nonisolated struct SharingOptions: Codable, Equatable, Sendable {
    var displayName = ""
    var includePhoto = false
    var includeBeen = false
    var beenFields = TravelCardFields()
    var includeWishlist = false
    var wishlistFields = TravelCardFields()

    private static let storageKey = "sharing.defaults"

    static func load(from defaults: UserDefaults = .standard) -> SharingOptions {
        guard let data = defaults.data(forKey: storageKey),
              let options = try? JSONDecoder().decode(SharingOptions.self, from: data) else {
            return SharingOptions()
        }
        return options
    }

    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }

    /// Display name for the card: the sharing name if set, otherwise the profile name.
    func resolvedDisplayName(profileName: String) -> String {
        let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = profileName.trimmingCharacters(in: .whitespacesAndNewlines)
        return String((name.isEmpty ? fallback : name).prefix(TravelCardLimits.displayNameLength))
    }
}

/// Builds and signs travel cards from the user's own data.
nonisolated enum TravelCardBuilder {
    struct Result: Sendable {
        let fileURL: URL
        let summary: TravelCardSummary
    }

    private static var temporaryFolder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("TravelCards", isDirectory: true)
    }

    static func payload(options: SharingOptions, profile: UserProfile, data: AppData,
                        sharerID: String, revision: Int64, now: Date = Date()) throws -> TravelCardPayload {
        let photo: Data? = options.includePhoto
            ? try profile.photoData.map { try UserProfileStore.preparePhoto($0) }
            : nil
        let been: [TravelCardVisit]? = options.includeBeen
            ? data.visits.map { visit(from: $0, fields: options.beenFields) }
            : nil
        let wishlist: [TravelCardPlan]? = options.includeWishlist
            ? data.plannedTrips.map { plan(from: $0, fields: options.wishlistFields) }
            : nil
        return TravelCardPayload(
            sharerID: sharerID,
            cardRevision: revision,
            createdAt: BackupTimestamp.string(from: now),
            displayName: options.resolvedDisplayName(profileName: profile.name),
            photo: photo,
            been: been,
            wishlist: wishlist,
            shared: TravelCardShared(
                photo: options.includePhoto,
                been: options.includeBeen ? options.beenFields : nil,
                wishlist: options.includeWishlist ? options.wishlistFields : nil)
        )
    }

    /// Builds, validates, signs, and writes a card file off `@MainActor`.
    /// Each share uses its own UUID folder with `.completeFileProtection` so concurrent shares do not collide.
    @concurrent
    static func makeFile(options: SharingOptions, profile: UserProfile, data: AppData) async throws -> Result {
        let key = try SharingIdentity.loadOrCreateKey()
        let sharerID = TravelCardCrypto.sharerID(forPublicKey: key.publicKey.rawRepresentation)
        var builtPayload = try payload(options: options, profile: profile, data: data,
                                       sharerID: sharerID, revision: try SharingIdentity.nextRevision())
        // Validate BEFORE signing so we never export a card that recipients reject as invalidContent.
        try builtPayload.validateAndNormalize(reencodePhoto: false)
        let envelope = try TravelCardEnvelope.make(payload: builtPayload, signingKey: key)

        let unique = temporaryFolder.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: unique,
            withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.complete]
        )
        let url = unique.appendingPathComponent(fileName(for: builtPayload.displayName))
        try envelope.encodedData().write(to: url, options: [.atomic, .completeFileProtection])
        return Result(fileURL: url, summary: TravelCardSummary(payload: builtPayload))
    }

    static func cleanupTemporaryFile(_ url: URL) {
        let dir = url.deletingLastPathComponent()
        let root = temporaryFolder.resolvingSymlinksInPath().standardizedFileURL
        guard dir.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL == root else {
            return
        }
        try? FileManager.default.removeItem(at: dir)
    }

    @concurrent
    static func cleanupStaleTemporaryFiles() async {
        let manager = FileManager.default
        guard manager.fileExists(atPath: temporaryFolder.path),
              let children = try? manager.contentsOfDirectory(
                at: temporaryFolder,
                includingPropertiesForKeys: [.contentModificationDateKey]
              ) else {
            return
        }
        let cutoff = Date().addingTimeInterval(-3600)
        for child in children {
            let modified = (try? child.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            if modified < cutoff {
                try? manager.removeItem(at: child)
            }
        }
    }

    static func fileName(for displayName: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\?%*|\"<>:").union(.newlines).union(.controlCharacters)
        var cleaned = displayName.components(separatedBy: invalid).joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while cleaned.hasPrefix(".") {
            cleaned.removeFirst()
        }
        let base = cleaned.isEmpty ? "Travel Card" : cleaned
        return "\(base).\(TravelCardEnvelope.fileExtension)"
    }

    private static func visit(from visit: Visit, fields: TravelCardFields) -> TravelCardVisit {
        TravelCardVisit(
            countryCode: visit.countryCode,
            startDate: fields.dates ? visit.startDate.map(BackupDay.string(from:)) : nil,
            endDate: fields.dates ? visit.endDate.map(BackupDay.string(from:)) : nil,
            days: fields.length ? visit.dayCount : nil,
            location: fields.location ? visit.location : nil,
            purpose: fields.purpose ? visit.purpose.rawValue : nil
        )
    }

    private static func plan(from trip: PlannedTrip, fields: TravelCardFields) -> TravelCardPlan {
        let hasDates = trip.durationMode == .dates
        return TravelCardPlan(
            countryCode: trip.countryCode,
            startDate: fields.dates && hasDates ? trip.startDate.map(BackupDay.string(from:)) : nil,
            endDate: fields.dates && hasDates ? trip.endDate.map(BackupDay.string(from:)) : nil,
            days: fields.length ? trip.plannedDayCount : nil,
            location: fields.location ? trip.location : nil,
            purpose: fields.purpose ? trip.purpose.rawValue : nil
        )
    }
}

/// What a card contains, for confirmation and change summaries.
nonisolated struct TravelCardSummary: Equatable, Sendable {
    var displayName: String
    var hasPhoto: Bool
    var photoShared: Bool
    var beenCount: Int?
    var beenFields: TravelCardFields?
    var wishlistCount: Int?
    var wishlistFields: TravelCardFields?

    init(
        displayName: String,
        hasPhoto: Bool,
        photoShared: Bool,
        beenCount: Int?,
        beenFields: TravelCardFields?,
        wishlistCount: Int?,
        wishlistFields: TravelCardFields?
    ) {
        self.displayName = displayName
        self.hasPhoto = hasPhoto
        self.photoShared = photoShared
        self.beenCount = beenCount
        self.beenFields = beenFields
        self.wishlistCount = wishlistCount
        self.wishlistFields = wishlistFields
    }

    init(payload: TravelCardPayload) {
        self.init(
            displayName: payload.displayName,
            hasPhoto: payload.photo != nil,
            photoShared: payload.shared.photo,
            beenCount: payload.been?.count,
            beenFields: payload.shared.been,
            wishlistCount: payload.wishlist?.count,
            wishlistFields: payload.shared.wishlist
        )
    }
}
