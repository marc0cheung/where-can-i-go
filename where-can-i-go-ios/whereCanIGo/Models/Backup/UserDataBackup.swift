import Foundation
import OSLog
import UniformTypeIdentifiers

// MARK: - Root document

/// Portable, versioned backup file. It has its own record types, separate from the persisted
/// `AppData` format, so internal models can change without breaking exported files.
///
/// Compatibility rules (kept 100% v1-compatible with Android):
/// - Additive changes (new optional fields, new enum values) keep `schemaVersion`;
///   older apps ignore unknown keys and fall back on unknown enum values.
/// - Breaking changes bump `schemaVersion`; older apps reject newer versions.
/// - A missing optional section means the section was left out of the file.
///   An empty array means the user has no records of that type.
nonisolated struct UserDataBackup: Codable, Sendable {
    static let formatIdentifier = "wherecanigo.backup"
    static let currentSchemaVersion = 1
    static let maxFileByteCount = 100 * 1024 * 1024

    // Upper bounds to protect against abusive / malformed backup payloads.
    static let maxPersonalVisas = 2_000
    static let maxVisits = 20_000
    static let maxWishlist = 5_000
    static let maxAttachmentsPerVisa = 50
    static let maxFriends = 2_000

    fileprivate static let logger = Logger(subsystem: "com.marcocheung.whereCanIGo", category: "UserDataBackup")

    var format: String = UserDataBackup.formatIdentifier
    var schemaVersion: Int = UserDataBackup.currentSchemaVersion
    var kind: Kind = .fullBackup
    var exportedAt: Date = Date()
    var app: AppInfo? = nil
    var profile: Profile? = nil
    var passport: Passport? = nil
    var entryPolicies: EntryPolicies? = nil
    var personalVisas: [PersonalVisaRecord] = []
    var visits: [VisitRecord] = []
    var wishlist: [WishlistRecord] = []
    /// Optional. Holds the travel card signing key in plain form.
    var sharingIdentity: SharingIdentityRecord? = nil
    /// Optional. nil = friends not included in this file.
    var friends: [FriendRecord]? = nil

    enum CodingKeys: String, CodingKey {
        case format, schemaVersion, kind, exportedAt, app, profile, passport,
             entryPolicies, personalVisas, visits, wishlist, sharingIdentity, friends
    }
}

nonisolated extension UserDataBackup {
    /// Open-ended kind so unknown future values still decode (and are rejected gracefully).
    nonisolated struct Kind: RawRepresentable, Codable, Hashable, Sendable {
        let rawValue: String
        init(rawValue: String) { self.rawValue = rawValue }

        static let fullBackup = Kind(rawValue: "fullBackup")
        /// Reserved and unused. Travel cards have their own format in TravelCard.swift.
        static let visitShare = Kind(rawValue: "visitShare")
    }

    nonisolated struct AppInfo: Codable, Sendable {
        var version: String?
        var build: String?
        var platform: String?

        static var current: AppInfo {
            let info = Bundle.main.infoDictionary
            return AppInfo(version: info?["CFBundleShortVersionString"] as? String,
                           build: info?["CFBundleVersion"] as? String,
                           platform: "iOS")
        }
    }

    nonisolated struct Profile: Codable, Sendable {
        var displayName: String?
        /// nil = photo not included in this file.
        var photo: BackupMedia?
    }

    nonisolated struct Passport: Codable, Sendable {
        var code: String
    }

    /// Only the user's edits relative to the bundled defaults for `passport.code`.
    nonisolated struct EntryPolicies: Codable, Sendable {
        var overrides: [EntryPolicyRecord] = []
        var removedCountryCodes: [String] = []

        enum CodingKeys: String, CodingKey { case overrides, removedCountryCodes }

        init(overrides: [EntryPolicyRecord] = [], removedCountryCodes: [String] = []) {
            self.overrides = overrides
            self.removedCountryCodes = removedCountryCodes
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            overrides = try c.decodeIfPresent([EntryPolicyRecord].self, forKey: .overrides) ?? []
            removedCountryCodes = try c.decodeIfPresent([String].self, forKey: .removedCountryCodes) ?? []
        }

        /// The user's edits compared with the bundled defaults.
        static func diff(current: [DefaultVisaEntry], bundled: [DefaultVisaEntry]) -> Self {
            let bundledByCode = Dictionary(bundled.map { ($0.countryCode, $0) }, uniquingKeysWith: { _, last in last })
            let currentCodes = Set(current.map(\.countryCode))
            let overrides = current
                .filter { bundledByCode[$0.countryCode] != $0 }
                .sorted { $0.countryCode < $1.countryCode }
                .map { EntryPolicyRecord($0) }
            let removed = bundledByCode.keys.filter { !currentCodes.contains($0) }.sorted()
            return Self(overrides: overrides, removedCountryCodes: removed)
        }

        /// Bundled defaults, minus removals, with overrides applied.
        /// Overrides with a category unknown to this app version are skipped (bundled entry kept).
        func applied(to bundled: [DefaultVisaEntry]) -> (entries: [DefaultVisaEntry], skipped: Int) {
            let removed = Set(removedCountryCodes)
            var overridesByCode: [String: DefaultVisaEntry] = [:]
            var skipped = 0
            for record in overrides {
                if let entry = record.toModel() { overridesByCode[entry.countryCode] = entry } else { skipped += 1 }
            }
            var result = bundled.filter { !removed.contains($0.countryCode) && overridesByCode[$0.countryCode] == nil }
            result.append(contentsOf: overridesByCode.values.sorted { $0.countryCode < $1.countryCode })
            return (result, skipped)
        }
    }

    // Tolerant decoding: missing arrays/sections default to empty.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = try c.decode(String.self, forKey: .format)
        schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
        kind = try c.decodeIfPresent(Kind.self, forKey: .kind) ?? .fullBackup
        exportedAt = try c.decodeIfPresent(Date.self, forKey: .exportedAt) ?? .distantPast
        app = try c.decodeIfPresent(AppInfo.self, forKey: .app)
        profile = try c.decodeIfPresent(Profile.self, forKey: .profile)
        passport = try c.decodeIfPresent(Passport.self, forKey: .passport)
        entryPolicies = try c.decodeIfPresent(EntryPolicies.self, forKey: .entryPolicies)
        personalVisas = try c.decodeIfPresent([PersonalVisaRecord].self, forKey: .personalVisas) ?? []
        visits = try c.decodeIfPresent([VisitRecord].self, forKey: .visits) ?? []
        wishlist = try c.decodeIfPresent([WishlistRecord].self, forKey: .wishlist) ?? []
        sharingIdentity = try c.decodeIfPresent(SharingIdentityRecord.self, forKey: .sharingIdentity)
        friends = try c.decodeIfPresent([FriendRecord].self, forKey: .friends)
    }
}

// MARK: - Date helpers

/// Calendar-day fields ("yyyy-MM-dd"), Gregorian, in the device's current time zone,
/// so a trip on 1 April stays on 1 April after moving to a phone in another time zone.
nonisolated enum BackupDay {
    static func string(from date: Date) -> String {
        CalendarDay.string(from: date)
    }

    static func date(from value: String) throws -> Date {
        guard let date = CalendarDay.parse(value) else {
            throw UserDataBackupError.invalidDate(value)
        }
        return date
    }
}

/// Exact instants (createdAt, exportedAt), UTC with milliseconds.
/// Uses `Date.ISO8601FormatStyle` (Sendable value type) to eliminate data races on `ISO8601DateFormatter`.
nonisolated enum BackupTimestamp {
    private static let fractionalStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let wholeSecondStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: false)

    static func string(from date: Date) -> String {
        fractionalStyle.format(date)
    }

    static func date(from value: String) -> Date? {
        if let date = try? fractionalStyle.parse(value) { return date }
        return try? wholeSecondStyle.parse(value)
    }
}

// MARK: - Errors

nonisolated enum UserDataBackupError: LocalizedError, Equatable, Sendable {
    case notABackupFile
    case corrupted
    case fileTooLarge
    case unsupportedVersion(Int)
    case unsupportedKind(String)
    case invalidCountryCode(String)
    case duplicateRecord(String)
    case invalidDate(String)
    case invalidAttachment(String)

    var errorDescription: String? {
        switch self {
        case .notABackupFile:             return String(localized: "backup.error.notABackup")
        case .corrupted:                  return String(localized: "backup.error.corrupted")
        case .fileTooLarge:               return String(localized: "backup.error.fileTooLarge")
        case .unsupportedVersion(let v):  return String(localized: "backup.error.unsupportedVersion \(v)")
        case .unsupportedKind(let k):     return String(localized: "backup.error.unsupportedKind \(k)")
        case .invalidCountryCode(let c):  return String(localized: "backup.error.invalidCountryCode \(c)")
        case .duplicateRecord:            return String(localized: "backup.error.duplicateRecord")
        case .invalidDate(let d):         return String(localized: "backup.error.invalidDate \(d)")
        case .invalidAttachment(let n):   return String(localized: "backup.error.invalidAttachment \(n)")
        }
    }
}

// MARK: - Encode / decode (background-safe)

nonisolated extension UserDataBackup {
    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(BackupTimestamp.string(from: date))
        }
        return encoder
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            guard let date = BackupTimestamp.date(from: raw) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid timestamp: \(raw)")
            }
            return date
        }
        return decoder
    }

    func encodedData() throws -> Data {
        try Self.makeEncoder().encode(self)
    }

    /// Background-safe single-pass decode: parses the JSON once on the happy path,
    /// checks `format` and `schemaVersion`, then verifies every media SHA-256 off the main thread.
    static func decodeVerifyingMedia(from data: Data) throws -> UserDataBackup {
        guard data.count <= maxFileByteCount else { throw UserDataBackupError.fileTooLarge }

        let backup: UserDataBackup
        do {
            backup = try makeDecoder().decode(UserDataBackup.self, from: data)
        } catch {
            // Only probe the header on failure so valid large files are parsed exactly once.
            if let header = try? JSONDecoder().decode(BackupHeader.self, from: data) {
                guard header.format == formatIdentifier,
                      let version = header.schemaVersion,
                      version >= 1 else {
                    throw UserDataBackupError.notABackupFile
                }
                if version > currentSchemaVersion {
                    throw UserDataBackupError.unsupportedVersion(version)
                }
            } else {
                throw UserDataBackupError.notABackupFile
            }
            logger.error("Backup decode failed: \(String(describing: error))")
            throw UserDataBackupError.corrupted
        }

        guard backup.format == formatIdentifier, backup.schemaVersion >= 1 else {
            throw UserDataBackupError.notABackupFile
        }
        guard backup.schemaVersion <= currentSchemaVersion else {
            throw UserDataBackupError.unsupportedVersion(backup.schemaVersion)
        }

        for record in backup.personalVisas {
            try (record.attachments ?? []).forEach { try $0.validateIntegrity() }
        }
        try backup.profile?.photo?.validateIntegrity()
        return backup
    }

    static func requireCountryCode(_ code: String) throws {
        guard ISO3Code.isValid(code) else {
            throw UserDataBackupError.invalidCountryCode(code)
        }
    }

    static func requireUnique<T: Hashable & CustomStringConvertible>(_ values: [T]) throws {
        var seen = Set<T>()
        seen.reserveCapacity(values.count)
        for value in values where !seen.insert(value).inserted {
            throw UserDataBackupError.duplicateRecord(value.description)
        }
    }
}

/// Minimal header used on decode error paths to distinguish non-backup / newer files from corruption.
nonisolated private struct BackupHeader: Decodable {
    var format: String?
    var schemaVersion: Int?
}
