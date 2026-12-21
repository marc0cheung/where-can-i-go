import CryptoKit
import Foundation
import XCTest
@testable import whereCanIGo

final class UserDataBackupTests: XCTestCase {
    private let validJPEG = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46])

    private func makeSampleAppData() -> AppData {
        let visit = Visit(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
            countryCode: "JPN",
            startDate: CalendarDay.parse("2026-04-01"),
            endDate: CalendarDay.parse("2026-04-05"),
            purpose: .leisure,
            location: "Tokyo"
        )
        let trip = PlannedTrip(
            id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
            countryCode: "ISL",
            createdAt: Date(timeIntervalSince1970: 1_750_000_000),
            location: "Reykjavik",
            purpose: .leisure,
            durationMode: .estimatedDays,
            estimatedDays: 7
        )
        let visa = PersonalVisa(
            id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
            countryCode: "USA",
            visaType: "B1/B2",
            duration: "180 days",
            expiryDate: CalendarDay.parse("2030-01-01")!,
            attachmentFileNames: ["visa.jpg"]
        )
        return AppData(
            passportCode: "HKG",
            defaultVisas: [
                DefaultVisaEntry(countryCode: "JPN", category: .visaFree, duration: "90 days"),
                DefaultVisaEntry(countryCode: "THA", category: .visaOnArrival, duration: "15 days")
            ],
            personalVisas: [visa],
            visits: [visit],
            plannedTrips: [trip]
        )
    }

    func testExportDecodeValidateRoundTripPreservesV1WireFormat() throws {
        let bundled = [
            DefaultVisaEntry(countryCode: "JPN", category: .visaFree, duration: "90 days"),
            DefaultVisaEntry(countryCode: "THA", category: .visaFree, duration: "30 days"),
            DefaultVisaEntry(countryCode: "GBR", category: .visaFree, duration: "180 days")
        ]
        let exported = try UserDataBackup.make(
            from: makeSampleAppData(),
            displayName: "Alice",
            profilePhoto: BackupFile(fileName: "avatar.jpg", data: validJPEG),
            attachmentLoader: { _ in [BackupFile(fileName: "visa.jpg", data: self.validJPEG)] },
            bundledDefaults: bundled,
            exportedAt: Date(timeIntervalSince1970: 1_760_000_000.123)
        )
        XCTAssertTrue(exported.skippedFileNames.isEmpty)

        let data = try exported.backup.encodedData()
        let rawJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(rawJSON["format"] as? String, "wherecanigo.backup")
        XCTAssertEqual(rawJSON["schemaVersion"] as? Int, 1)
        XCTAssertEqual(rawJSON["kind"] as? String, "fullBackup")
        let exportedAtString = try XCTUnwrap(rawJSON["exportedAt"] as? String)
        XCTAssertTrue(exportedAtString.contains("."), "Expected millisecond ISO-8601 UTC timestamp, got \(exportedAtString)")
        let visitsJSON = try XCTUnwrap(rawJSON["visits"] as? [[String: Any]])
        XCTAssertEqual(visitsJSON.first?["startDate"] as? String, "2026-04-01")

        let decoded = try UserDataBackup.decode(from: data)
        XCTAssertEqual(decoded.passport?.code, "HKG")
        XCTAssertEqual(decoded.visits.count, 1)
        XCTAssertEqual(decoded.wishlist.count, 1)
        XCTAssertEqual(decoded.personalVisas.count, 1)
        XCTAssertEqual(decoded.entryPolicies?.removedCountryCodes, ["GBR"])
    }

    func testRejectsTamperedMediaTraversalMagicMismatchOverflowAndFutureVersion() throws {
        // 1. Tampered SHA-256
        var badSHA = BackupMedia(fileName: "a.jpg", data: validJPEG)
        badSHA.sha256 = String(repeating: "0", count: 64)
        XCTAssertThrowsError(try badSHA.validateIntegrity())

        // 2. Path traversal filename
        let traversal = BackupMedia(fileName: "../a.jpg", data: validJPEG)
        XCTAssertThrowsError(try traversal.validateStructure())
        XCTAssertNil(BackupMedia.forExport(BackupFile(fileName: "../a.jpg", data: validJPEG), purpose: .attachment))

        // 3. Invalid magic bytes disguised as .jpg
        let fakeJPG = BackupMedia(fileName: "fake.jpg", data: Data("not a jpeg".utf8))
        XCTAssertFalse(fakeJPG.isSupported(for: .attachment))
        XCTAssertNil(BackupMedia.forExport(BackupFile(fileName: "fake.jpg", data: Data("not a jpeg".utf8)), purpose: .attachment))

        // 4. SharingIdentityRecord rejects Int64.max
        let key = P256.Signing.PrivateKey()
        let overflowIdentity = SharingIdentityRecord(privateKey: key.rawRepresentation, lastRevision: Int64.max)
        XCTAssertThrowsError(try overflowIdentity.validate())

        let validIdentity = SharingIdentityRecord(privateKey: key.rawRepresentation, lastRevision: 42)
        XCTAssertNoThrow(try validIdentity.validate())

        // 5. Overlapping / duplicate removedCountryCodes rejected
        var overlapBackup = UserDataBackup(
            passport: .init(code: "HKG"),
            entryPolicies: .init(
                overrides: [EntryPolicyRecord(countryCode: "FRA", category: "visa_free")],
                removedCountryCodes: ["FRA"]
            )
        )
        XCTAssertThrowsError(try overlapBackup.validate(checkMediaChecksums: false))

        overlapBackup.entryPolicies = .init(overrides: [], removedCountryCodes: ["FRA", "FRA"])
        XCTAssertThrowsError(try overlapBackup.validate(checkMediaChecksums: false))

        // 6. Future schemaVersion rejected
        let futureJSON = """
        {"format":"wherecanigo.backup","schemaVersion":99,"kind":"fullBackup"}
        """.data(using: .utf8)!
        XCTAssertThrowsError(try UserDataBackup.decode(from: futureJSON)) { error in
            XCTAssertEqual(error as? UserDataBackupError, .unsupportedVersion(99))
        }
    }

    func testEntryPoliciesDiffAndAppliedRoundTrip() {
        let bundled = [
            DefaultVisaEntry(countryCode: "JPN", category: .visaFree, duration: "90 days"),
            DefaultVisaEntry(countryCode: "THA", category: .visaFree, duration: "30 days"),
            DefaultVisaEntry(countryCode: "GBR", category: .visaFree, duration: "180 days")
        ]
        let current = [
            DefaultVisaEntry(countryCode: "JPN", category: .visaFree, duration: "90 days"),
            DefaultVisaEntry(countryCode: "THA", category: .eta, duration: "60 days"),
            DefaultVisaEntry(countryCode: "FRA", category: .visaRequired, duration: nil)
        ]

        let diff = UserDataBackup.EntryPolicies.diff(current: current, bundled: bundled)
        XCTAssertEqual(diff.removedCountryCodes, ["GBR"])
        XCTAssertEqual(diff.overrides.map(\.countryCode), ["FRA", "THA"])

        let applied = diff.applied(to: bundled)
        XCTAssertEqual(applied.skipped, 0)
        XCTAssertEqual(Set(applied.entries), Set(current))
    }

    func testMakeImportPlanReplaceAndIdempotentMerge() throws {
        let sharedID = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
        let localVisit = Visit(id: sharedID, countryCode: "JPN", startDate: CalendarDay.parse("2026-01-01"), endDate: CalendarDay.parse("2026-01-03"))
        let localData = AppData(
            passportCode: "HKG",
            defaultVisas: [DefaultVisaEntry(countryCode: "JPN", category: .visaFree, duration: "90 days")],
            personalVisas: [],
            visits: [localVisit],
            plannedTrips: [PlannedTrip(id: sharedID, countryCode: "JPN")]
        )

        let incoming = UserDataBackup(
            passport: .init(code: "GBR"),
            visits: [VisitRecord(localVisit), VisitRecord(id: UUID(), countryCode: "KOR")],
            wishlist: [
                WishlistRecord(id: sharedID, countryCode: "JPN", createdAt: Date(timeIntervalSince1970: 1_750_000_000)),
                WishlistRecord(id: UUID(), countryCode: "NZL", createdAt: Date(timeIntervalSince1970: 1_750_000_000))
            ]
        )

        // Merge: local passport wins, duplicate visit skipped, completed wishlist removed.
        let merge1 = try incoming.makeImportPlan(mode: .merge, local: localData, bundledDefaults: { _ in [] })
        XCTAssertEqual(merge1.data.passportCode, "HKG")
        XCTAssertEqual(merge1.data.visits.count, 2)
        XCTAssertEqual(merge1.data.plannedTrips.map(\.countryCode), ["NZL"])
        XCTAssertEqual(merge1.summary.visitsAdded, 1)
        XCTAssertEqual(merge1.summary.visitsSkipped, 1)
        XCTAssertEqual(merge1.summary.wishlistResolvedAsVisited, 1)

        // Second merge of the exact same backup is a no-op.
        let merge2 = try incoming.makeImportPlan(mode: .merge, local: merge1.data, bundledDefaults: { _ in [] })
        XCTAssertEqual(merge2.data.visits.count, 2)
        XCTAssertEqual(merge2.data.plannedTrips.count, 1)
        XCTAssertEqual(merge2.summary.visitsAdded, 0)
        XCTAssertEqual(merge2.summary.wishlistAdded, 0)

        // Replace: file passport wins, completed wishlist removed.
        let replace = try incoming.makeImportPlan(mode: .replace, local: localData, bundledDefaults: { _ in [] })
        XCTAssertEqual(replace.data.passportCode, "GBR")
        XCTAssertTrue(replace.summary.passportChanged)
        XCTAssertEqual(replace.data.visits.count, 2)
        XCTAssertEqual(replace.data.plannedTrips.map(\.countryCode), ["NZL"])
        XCTAssertEqual(replace.summary.wishlistResolvedAsVisited, 1)
    }
}
