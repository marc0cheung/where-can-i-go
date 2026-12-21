import Foundation
import CryptoKit
import UniformTypeIdentifiers

extension UTType {
    /// Declared in whereCanIGo-Info.plist as an exported type conforming to public.data and
    /// public.content. The file is JSON, but a text type would make Files show a text preview
    /// when the card is tapped.
    nonisolated static let travelCard = UTType(exportedAs: "com.marcocheung.whereCanIGo.travelcard", conformingTo: .data)
}

/// Signed file exchanged between friends. See tech_notes.md, "Friends".
///
/// The signature covers the exact `payload` bytes, so the payload JSON is
/// stored as base64 and decoded only after the signature checks out.
nonisolated struct TravelCardEnvelope: Codable, Sendable {
    static let formatIdentifier = "wherecanigo.travelcard"
    static let currentSchemaVersion = 1
    static let fileExtension = "wcigcard"
    static let maxFileByteCount = 4 * 1024 * 1024

    var format: String = formatIdentifier
    var schemaVersion: Int = currentSchemaVersion
    var publicKey: Data
    var payload: Data
    var signature: Data
}

/// Which details a category includes. With every option off, the category
/// carries country codes only.
nonisolated struct TravelCardFields: Codable, Equatable, Hashable, Sendable {
    var dates = false
    var length = false
    var location = false
    var purpose = false
}

nonisolated struct TravelCardShared: Codable, Equatable, Sendable {
    var photo: Bool
    /// `nil` means the category is not shared.
    var been: TravelCardFields?
    var wishlist: TravelCardFields?
}

nonisolated struct TravelCardVisit: Codable, Equatable, Hashable, Sendable {
    var countryCode: String
    var startDate: String? = nil      // "yyyy-MM-dd"
    var endDate: String? = nil
    var days: Int? = nil
    var location: String? = nil
    var purpose: String? = nil        // VisitPurpose raw value
}

nonisolated struct TravelCardPlan: Codable, Equatable, Hashable, Sendable {
    var countryCode: String
    var startDate: String? = nil      // "yyyy-MM-dd"
    var endDate: String? = nil
    var days: Int? = nil
    var location: String? = nil
    var purpose: String? = nil        // VisitPurpose raw value
}

nonisolated struct TravelCardPayload: Codable, Equatable, Sendable {
    var sharerID: String
    var cardRevision: Int64
    var createdAt: String             // ISO 8601, see BackupTimestamp
    var displayName: String
    var photo: Data? = nil            // JPEG, base64 in JSON
    var been: [TravelCardVisit]? = nil
    var wishlist: [TravelCardPlan]? = nil
    var shared: TravelCardShared

    var createdDate: Date? { BackupTimestamp.date(from: createdAt) }
}

/// A card whose signature and contents have been checked.
nonisolated struct VerifiedTravelCard: Sendable {
    let publicKey: Data
    let payload: TravelCardPayload

    var sharerID: String { payload.sharerID }
}

nonisolated enum TravelCardLimits {
    static let displayNameLength = 60
    static let displayNameUTF8Bytes = 240
    static let locationLength = 200
    static let locationUTF8Bytes = 800
    static let purposeUTF8Bytes = 64
    static let beenCount = 5_000
    static let wishlistCount = 2_000
    static let maxDays = 36_500
    static let photoByteCount = 1024 * 1024
}

nonisolated enum TravelCardError: LocalizedError, Equatable, Sendable {
    case notATravelCard
    case unsupportedVersion(Int)
    case invalidSignature
    case invalidContent
    case fileTooLarge

    var errorDescription: String? {
        switch self {
        case .notATravelCard:
            return String(localized: "This file isn't a travel card.")
        case .unsupportedVersion:
            return String(localized: "This travel card was made by a newer version of the app. Update the app and try again.")
        case .invalidSignature:
            return String(localized: "This travel card couldn't be verified. It may have been changed after it was shared.")
        case .invalidContent:
            return String(localized: "This travel card contains invalid data.")
        case .fileTooLarge:
            return String(localized: "This file is too large to be a travel card.")
        }
    }
}

// MARK: - Identity helpers

nonisolated enum TravelCardCrypto {
    static func sharerID(forPublicKey raw: Data) -> String {
        CryptoHex.sha256Hex(of: raw)
    }

    /// Twelve digits derived from the public key, shown as three groups of four.
    static func safetyCode(forPublicKey raw: Data) -> String {
        let digest = Array(SHA256.hash(data: Data("wcig-safety".utf8) + raw))
        let value = digest.prefix(8).reduce(UInt64(0)) { ($0 << 8) | UInt64($1) } % 1_000_000_000_000
        let digits = String(format: "%012llu", value)
        return stride(from: 0, to: 12, by: 4).map { start in
            let lower = digits.index(digits.startIndex, offsetBy: start)
            return String(digits[lower..<digits.index(lower, offsetBy: 4)])
        }.joined(separator: " ")
    }
}

// MARK: - Encoding and verification

nonisolated extension TravelCardEnvelope {
    static func make(payload: TravelCardPayload, signingKey: P256.Signing.PrivateKey) throws -> TravelCardEnvelope {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let payloadData = try encoder.encode(payload)
        let signature = try signingKey.signature(for: payloadData)
        return TravelCardEnvelope(
            publicKey: signingKey.publicKey.rawRepresentation,
            payload: payloadData,
            signature: signature.rawRepresentation
        )
    }

    func encodedData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    /// Single-pass envelope decode: checks `format` and `schemaVersion` (1...currentSchemaVersion)
    /// without parsing the full JSON twice.
    static func decodeAndVerify(_ data: Data) throws -> VerifiedTravelCard {
        guard data.count <= maxFileByteCount else { throw TravelCardError.fileTooLarge }

        struct ProbeEnvelope: Decodable {
            var format: String?
            var schemaVersion: Int?
            var publicKey: Data?
            var payload: Data?
            var signature: Data?
        }

        let decoder = JSONDecoder()
        guard let probe = try? decoder.decode(ProbeEnvelope.self, from: data),
              probe.format == formatIdentifier,
              let version = probe.schemaVersion,
              version >= 1 else {
            throw TravelCardError.notATravelCard
        }
        guard version <= currentSchemaVersion else {
            throw TravelCardError.unsupportedVersion(version)
        }
        guard let publicKey = probe.publicKey,
              let payloadData = probe.payload,
              let signatureData = probe.signature else {
            throw TravelCardError.invalidContent
        }
        guard let key = try? P256.Signing.PublicKey(rawRepresentation: publicKey),
              let signature = try? P256.Signing.ECDSASignature(rawRepresentation: signatureData),
              key.isValidSignature(signature, for: payloadData) else {
            throw TravelCardError.invalidSignature
        }
        guard var payload = try? decoder.decode(TravelCardPayload.self, from: payloadData) else {
            throw TravelCardError.invalidContent
        }
        guard payload.sharerID == TravelCardCrypto.sharerID(forPublicKey: publicKey) else {
            throw TravelCardError.invalidSignature
        }
        try payload.validateAndNormalize()
        return VerifiedTravelCard(publicKey: publicKey, payload: payload)
    }
}

nonisolated extension TravelCardPayload {
    /// Checks limits and formats, drops unshared categories AND individual unshared fields,
    /// strips control/bidi override characters, and re-encodes the photo (stripping EXIF metadata).
    /// Cards restored from a backup were re-encoded when first received, so they pass `reencodePhoto: false`.
    mutating func validateAndNormalize(reencodePhoto: Bool = true) throws {
        let cleanedName = TextSanitizer.strippingControls(displayName)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedName.isEmpty,
              cleanedName.count <= TravelCardLimits.displayNameLength,
              cleanedName.utf8.count <= TravelCardLimits.displayNameUTF8Bytes,
              cardRevision > 0,
              createdDate != nil else {
            throw TravelCardError.invalidContent
        }
        displayName = cleanedName

        if let beenFields = shared.been {
            let source = been ?? []
            guard source.count <= TravelCardLimits.beenCount else { throw TravelCardError.invalidContent }
            been = try source.map { record in
                var item = record
                if !beenFields.dates { item.startDate = nil; item.endDate = nil }
                if !beenFields.length { item.days = nil }
                if !beenFields.location { item.location = nil }
                if !beenFields.purpose { item.purpose = nil }
                item.location = item.location.map { TextSanitizer.strippingControls($0) }
                try Self.validate(countryCode: item.countryCode, start: item.startDate, end: item.endDate,
                                  days: item.days, location: item.location, purpose: item.purpose)
                return item
            }
        } else {
            been = nil
        }

        if let wishFields = shared.wishlist {
            let source = wishlist ?? []
            guard source.count <= TravelCardLimits.wishlistCount else { throw TravelCardError.invalidContent }
            wishlist = try source.map { record in
                var item = record
                if !wishFields.dates { item.startDate = nil; item.endDate = nil }
                if !wishFields.length { item.days = nil }
                if !wishFields.location { item.location = nil }
                if !wishFields.purpose { item.purpose = nil }
                item.location = item.location.map { TextSanitizer.strippingControls($0) }
                try Self.validate(countryCode: item.countryCode, start: item.startDate, end: item.endDate,
                                  days: item.days, location: item.location, purpose: item.purpose)
                return item
            }
        } else {
            wishlist = nil
        }

        if shared.photo, let data = photo {
            guard data.count <= TravelCardLimits.photoByteCount else { throw TravelCardError.invalidContent }
            if reencodePhoto {
                guard let prepared = try? UserProfileStore.preparePhoto(data) else {
                    throw TravelCardError.invalidContent
                }
                photo = prepared
            }
        } else {
            photo = nil
        }
    }

    private static func validate(countryCode: String, start: String?, end: String?,
                                 days: Int?, location: String?, purpose: String?) throws {
        guard ISO3Code.isValid(countryCode) else {
            throw TravelCardError.invalidContent
        }
        let startDate: Date?
        if let start {
            guard let parsed = CalendarDay.parse(start) else { throw TravelCardError.invalidContent }
            startDate = parsed
        } else {
            startDate = nil
        }
        let endDate: Date?
        if let end {
            guard let parsed = CalendarDay.parse(end) else { throw TravelCardError.invalidContent }
            endDate = parsed
        } else {
            endDate = nil
        }
        if let startDate, let endDate, endDate < startDate { throw TravelCardError.invalidContent }
        if let days, !(1...TravelCardLimits.maxDays).contains(days) { throw TravelCardError.invalidContent }
        if let location,
           location.count > TravelCardLimits.locationLength || location.utf8.count > TravelCardLimits.locationUTF8Bytes {
            throw TravelCardError.invalidContent
        }
        if let purpose, purpose.utf8.count > TravelCardLimits.purposeUTF8Bytes {
            throw TravelCardError.invalidContent
        }
    }
}

// MARK: - Display helpers

nonisolated protocol TravelCardRecord {
    var startDate: String? { get }
    var endDate: String? { get }
    var days: Int? { get }
    var purpose: String? { get }
}

nonisolated extension TravelCardVisit: TravelCardRecord {}
nonisolated extension TravelCardPlan: TravelCardRecord {}

nonisolated extension TravelCardRecord {
    var purposeValue: VisitPurpose? {
        purpose.map { VisitPurpose(rawValue: $0) ?? .other }
    }

    var start: Date? { startDate.flatMap { CalendarDay.parse($0) } }
    var end: Date? { endDate.flatMap { CalendarDay.parse($0) } }

    var dayCount: Int? {
        if let days { return days }
        guard let start, let end else { return nil }
        return InclusiveDayCount.days(from: start, to: end)
    }
}

nonisolated extension TravelCardPlan {
    /// Converts to a read-only `PlannedTrip` so `WishlistStats` can be reused.
    var plannedTrip: PlannedTrip {
        let parsedStart = start
        let parsedEnd = end
        if parsedStart != nil || parsedEnd != nil {
            return PlannedTrip(countryCode: countryCode, createdAt: .distantPast,
                               location: location, purpose: purposeValue ?? .other,
                               durationMode: .dates, startDate: parsedStart, endDate: parsedEnd)
        }
        return PlannedTrip(countryCode: countryCode, createdAt: .distantPast,
                           location: location, purpose: purposeValue ?? .other,
                           durationMode: days == nil ? .notSet : .estimatedDays, estimatedDays: days)
    }
}
