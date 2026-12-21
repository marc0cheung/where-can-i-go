import CryptoKit
import Foundation
import UniformTypeIdentifiers

// MARK: - Lenient enum mapping (forward compatibility)

nonisolated enum BackupValue {
    /// Missing → `missing`; unknown value (e.g. written by a newer app) → `unknown`.
    static func decode<T: RawRepresentable>(_ raw: String?, missing: T, unknown: T) -> T where T.RawValue == String {
        guard let raw else { return missing }
        return T(rawValue: raw) ?? unknown
    }
}

// MARK: - Records

/// Maps to `DefaultVisaEntry`. Independent from its legacy Codable (duration/remark splitting).
nonisolated struct EntryPolicyRecord: Codable, Equatable, Sendable {
    var countryCode: String
    var category: String          // VisaCategory raw value, e.g. "visa_free"
    var duration: String? = nil
    var remark: String? = nil

    init(countryCode: String, category: String, duration: String? = nil, remark: String? = nil) {
        self.countryCode = countryCode
        self.category = category
        self.duration = duration
        self.remark = remark
    }

    init(_ entry: DefaultVisaEntry) {
        self.init(countryCode: entry.countryCode, category: entry.category.rawValue,
                  duration: entry.duration, remark: entry.remark)
    }

    /// nil = category unknown to this app version.
    func toModel() -> DefaultVisaEntry? {
        guard let category = VisaCategory(rawValue: category) else { return nil }
        return DefaultVisaEntry(countryCode: countryCode, category: category, duration: duration, remark: remark)
    }
}

nonisolated struct PersonalVisaRecord: Codable, Sendable {
    var id: UUID
    var countryCode: String
    var visaType: String
    var duration: String
    var expiryDate: String            // "yyyy-MM-dd"
    var effectiveDate: String? = nil  // "yyyy-MM-dd"
    var notes: String? = nil
    var coverage: String? = nil       // VisaCoverage raw value
    /// nil = attachments not included in this file; [] = visa has no attachments.
    var attachments: [BackupMedia]? = nil

    init(id: UUID,
         countryCode: String,
         visaType: String,
         duration: String,
         expiryDate: String,
         effectiveDate: String? = nil,
         notes: String? = nil,
         coverage: String? = nil,
         attachments: [BackupMedia]? = nil) {
        self.id = id
        self.countryCode = countryCode
        self.visaType = visaType
        self.duration = duration
        self.expiryDate = expiryDate
        self.effectiveDate = effectiveDate
        self.notes = notes
        self.coverage = coverage
        self.attachments = attachments
    }

    init(_ visa: PersonalVisa, attachments: [BackupMedia]?) {
        self.init(id: visa.id,
                  countryCode: visa.countryCode,
                  visaType: visa.visaType,
                  duration: visa.duration,
                  expiryDate: BackupDay.string(from: visa.expiryDate),
                  effectiveDate: visa.effectiveDate.map { BackupDay.string(from: $0) },
                  notes: visa.notes,
                  coverage: visa.coverage.rawValue,
                  attachments: attachments)
    }

    func toModel(attachmentFileNames: [String]) throws -> PersonalVisa {
        try UserDataBackup.requireCountryCode(countryCode)
        return PersonalVisa(id: id,
                            countryCode: countryCode,
                            visaType: visaType,
                            duration: duration,
                            expiryDate: try BackupDay.date(from: expiryDate),
                            effectiveDate: try effectiveDate.map { try BackupDay.date(from: $0) },
                            notes: notes,
                            attachmentFileNames: attachmentFileNames,
                            coverage: BackupValue.decode(coverage, missing: VisaCoverage.issuingCountry,
                                                         unknown: .issuingCountry))
    }
}

nonisolated struct VisitRecord: Codable, Sendable {
    var id: UUID
    var countryCode: String
    var startDate: String? = nil      // "yyyy-MM-dd"
    var endDate: String? = nil
    var purpose: String? = nil        // VisitPurpose raw value
    var location: String? = nil
    var notes: String? = nil

    init(id: UUID,
         countryCode: String,
         startDate: String? = nil,
         endDate: String? = nil,
         purpose: String? = nil,
         location: String? = nil,
         notes: String? = nil) {
        self.id = id
        self.countryCode = countryCode
        self.startDate = startDate
        self.endDate = endDate
        self.purpose = purpose
        self.location = location
        self.notes = notes
    }

    init(_ visit: Visit) {
        self.init(id: visit.id,
                  countryCode: visit.countryCode,
                  startDate: visit.startDate.map { BackupDay.string(from: $0) },
                  endDate: visit.endDate.map { BackupDay.string(from: $0) },
                  purpose: visit.purpose.rawValue,
                  location: visit.location,
                  notes: visit.notes)
    }

    func toModel() throws -> Visit {
        try UserDataBackup.requireCountryCode(countryCode)
        return Visit(id: id,
                     countryCode: countryCode,
                     startDate: try startDate.map { try BackupDay.date(from: $0) },
                     endDate: try endDate.map { try BackupDay.date(from: $0) },
                     purpose: BackupValue.decode(purpose, missing: VisitPurpose.leisure, unknown: .other),
                     location: location,
                     notes: notes)
    }
}

/// Maps to `PlannedTrip`.
nonisolated struct WishlistRecord: Codable, Sendable {
    var id: UUID
    var countryCode: String
    var createdAt: Date
    var location: String? = nil
    var purpose: String? = nil        // VisitPurpose raw value
    var notes: String? = nil
    var durationMode: String? = nil   // PlannedDurationMode raw value
    var estimatedDays: Int? = nil
    var startDate: String? = nil      // "yyyy-MM-dd"
    var endDate: String? = nil

    init(id: UUID,
         countryCode: String,
         createdAt: Date,
         location: String? = nil,
         purpose: String? = nil,
         notes: String? = nil,
         durationMode: String? = nil,
         estimatedDays: Int? = nil,
         startDate: String? = nil,
         endDate: String? = nil) {
        self.id = id
        self.countryCode = countryCode
        self.createdAt = createdAt
        self.location = location
        self.purpose = purpose
        self.notes = notes
        self.durationMode = durationMode
        self.estimatedDays = estimatedDays
        self.startDate = startDate
        self.endDate = endDate
    }

    init(_ trip: PlannedTrip) {
        self.init(id: trip.id,
                  countryCode: trip.countryCode,
                  createdAt: trip.createdAt,
                  location: trip.location,
                  purpose: trip.purpose.rawValue,
                  notes: trip.notes,
                  durationMode: trip.durationMode.rawValue,
                  estimatedDays: trip.estimatedDays,
                  startDate: trip.startDate.map { BackupDay.string(from: $0) },
                  endDate: trip.endDate.map { BackupDay.string(from: $0) })
    }

    func toModel() throws -> PlannedTrip {
        try UserDataBackup.requireCountryCode(countryCode)
        return PlannedTrip(id: id,
                           countryCode: countryCode,
                           createdAt: createdAt,
                           location: location,
                           purpose: BackupValue.decode(purpose, missing: VisitPurpose.leisure, unknown: .other),
                           notes: notes,
                           durationMode: BackupValue.decode(durationMode, missing: PlannedDurationMode.notSet,
                                                            unknown: .notSet),
                           estimatedDays: estimatedDays,
                           startDate: try startDate.map { try BackupDay.date(from: $0) },
                           endDate: try endDate.map { try BackupDay.date(from: $0) })
    }
}

nonisolated struct SharingIdentityRecord: Codable, Sendable {
    var privateKey: Data              // raw P-256 key, base64 in JSON
    var lastRevision: Int64

    func validate() throws {
        // Reject Int64.max so the next call to `lastRevision + 1` can never trap on overflow.
        guard (try? P256.Signing.PrivateKey(rawRepresentation: privateKey)) != nil,
              lastRevision >= 0,
              lastRevision < Int64.max else {
            throw UserDataBackupError.corrupted
        }
    }
}

nonisolated struct FriendRecord: Codable, Sendable {
    var sharerID: String
    var publicKey: Data
    var nickname: String? = nil
    var addedAt: Date
    var lastReceivedAt: Date
    var card: TravelCardPayload

    init(_ friend: Friend) {
        sharerID = friend.sharerID
        publicKey = friend.publicKey
        nickname = friend.nickname
        addedAt = friend.addedAt
        lastReceivedAt = friend.lastReceivedAt
        card = friend.card
    }

    /// The card signature isn't stored, so this checks that the ID matches
    /// the key and that the card passes the same limits as a received card.
    func toModel() throws -> Friend {
        guard (try? P256.Signing.PublicKey(rawRepresentation: publicKey)) != nil,
              sharerID == TravelCardCrypto.sharerID(forPublicKey: publicKey),
              card.sharerID == sharerID else {
            throw UserDataBackupError.corrupted
        }
        var card = card
        do { try card.validateAndNormalize(reencodePhoto: false) }
        catch { throw UserDataBackupError.corrupted }
        return Friend(sharerID: sharerID, publicKey: publicKey,
                      nickname: Friend.normalizedNickname(nickname),
                      addedAt: addedAt, lastReceivedAt: lastReceivedAt, card: card)
    }
}

// MARK: - Media

/// Single place to extend supported file types. Adding a type here needs no JSON format change.
nonisolated enum BackupMediaPolicy {
    static let attachmentTypes: [UTType] = [.image, .pdf]
    static let profilePhotoTypes: [UTType] = [.image]

    static let maxAttachmentByteCount = 20 * 1024 * 1024
    static let maxProfilePhotoByteCount = 10 * 1024 * 1024

    static func type(forFileName name: String) -> UTType? {
        let ext = (name as NSString).pathExtension
        return ext.isEmpty ? nil : UTType(filenameExtension: ext)
    }

    static func mimeType(forFileName name: String) -> String {
        type(forFileName: name)?.preferredMIMEType ?? "application/octet-stream"
    }

    static func isSupported(fileName: String, byteCount: Int, purpose: BackupMedia.Purpose) -> Bool {
        guard let type = type(forFileName: fileName) else { return false }
        let (allowed, limit) = purpose == .attachment
            ? (attachmentTypes, maxAttachmentByteCount)
            : (profilePhotoTypes, maxProfilePhotoByteCount)
        return byteCount <= limit && allowed.contains { type.conforms(to: $0) }
    }
}

/// Raw file read from disk, before packing into the backup.
nonisolated struct BackupFile: Sendable {
    var fileName: String
    var data: Data
}

nonisolated struct BackupMedia: Codable, Equatable, Sendable {
    nonisolated enum Purpose: Sendable { case attachment, profilePhoto }

    var fileName: String
    /// Informational only; the app derives the type from `fileName`'s extension.
    var mimeType: String
    var byteCount: Int
    var sha256: String
    var data: Data                    // base64 in JSON

    init(fileName: String, data: Data) {
        self.fileName = fileName
        self.mimeType = BackupMediaPolicy.mimeType(forFileName: fileName)
        self.byteCount = data.count
        self.sha256 = CryptoHex.sha256Hex(of: data)
        self.data = data
    }

    /// nil = this app version can't include the file (unsafe name, unsupported type, magic mismatch, too large).
    static func forExport(_ file: BackupFile, purpose: Purpose) -> BackupMedia? {
        let ext = (file.fileName as NSString).pathExtension
        guard isSafeFileName(file.fileName),
              !file.data.isEmpty,
              BackupMediaPolicy.isSupported(fileName: file.fileName, byteCount: file.data.count, purpose: purpose),
              MediaMagicBytes.matchesExtension(ext, data: file.data)
        else { return nil }
        return BackupMedia(fileName: file.fileName, data: file.data)
    }

    /// Cheap checks: safe file name and declared size.
    func validateStructure() throws {
        guard Self.isSafeFileName(fileName), byteCount > 0, data.count == byteCount else {
            throw UserDataBackupError.invalidAttachment(fileName)
        }
    }

    /// Full check including checksum. Tampered/corrupted → throws and the whole import is rejected.
    func validateIntegrity() throws {
        try validateStructure()
        guard CryptoHex.sha256Hex(of: data) == sha256.lowercased() else {
            throw UserDataBackupError.invalidAttachment(fileName)
        }
    }

    /// Intact, supported type/size, AND matching magic bytes.
    func isSupported(for purpose: Purpose) -> Bool {
        let ext = (fileName as NSString).pathExtension
        return BackupMediaPolicy.isSupported(fileName: fileName, byteCount: byteCount, purpose: purpose)
            && MediaMagicBytes.matchesExtension(ext, data: data)
    }

    static func isSafeFileName(_ name: String) -> Bool {
        SafeFileName.isValid(name)
    }

    static func sha256Hex(_ data: Data) -> String {
        CryptoHex.sha256Hex(of: data)
    }
}
