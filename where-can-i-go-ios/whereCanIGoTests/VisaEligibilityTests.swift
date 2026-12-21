import Foundation
import XCTest
@testable import whereCanIGo

final class VisaEligibilityTests: XCTestCase {
    private var calendar: Calendar { Calendar.current }

    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    func testVisaFreeTakesPrecedenceOverActivePersonalVisa() {
        let visa = PersonalVisa(
            countryCode: "JPN",
            visaType: "Tourist",
            duration: "90 days",
            expiryDate: day(2027, 12, 31)
        )
        let result = VisaEligibility(
            countryCode: "JPN",
            defaultCategory: .visaFree,
            personalVisas: [visa],
            date: day(2026, 6, 1),
            calendar: calendar
        )
        XCTAssertEqual(result.category, .visaFree)
        XCTAssertNil(result.sourceVisa)
        XCTAssertTrue(result.isAccessible)
    }

    func testDirectVisaBeatsSchengenVisaAndLaterExpiryWins() {
        let schengenVisa = PersonalVisa(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            countryCode: "FRA",
            visaType: "Schengen",
            duration: "90 days",
            expiryDate: day(2028, 12, 31),
            coverage: .schengenArea
        )
        let directEarlier = PersonalVisa(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
            countryCode: "DEU",
            visaType: "National",
            duration: "90 days",
            expiryDate: day(2027, 1, 1)
        )
        let directLater = PersonalVisa(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!,
            countryCode: "DEU",
            visaType: "National",
            duration: "180 days",
            expiryDate: day(2027, 6, 1)
        )

        let deuResult = VisaEligibility(
            countryCode: "DEU",
            defaultCategory: .visaRequired,
            personalVisas: [schengenVisa, directEarlier, directLater],
            date: day(2026, 6, 1),
            calendar: calendar
        )
        XCTAssertEqual(deuResult.category, .myVisa)
        XCTAssertEqual(deuResult.sourceVisa?.id, directLater.id)

        // For ITA (no direct visa), the Schengen visa applies.
        let itaResult = VisaEligibility(
            countryCode: "ITA",
            defaultCategory: .visaRequired,
            personalVisas: [schengenVisa, directEarlier],
            date: day(2026, 6, 1),
            calendar: calendar
        )
        XCTAssertEqual(itaResult.category, .myVisa)
        XCTAssertEqual(itaResult.sourceVisa?.id, schengenVisa.id)
    }

    func testTieBrokenByUUIDString() {
        let lowID = UUID(uuidString: "00000000-0000-0000-0000-00000000000A")!
        let highID = UUID(uuidString: "00000000-0000-0000-0000-00000000000B")!
        let v1 = PersonalVisa(id: highID, countryCode: "USA", visaType: "B1/B2", duration: "180 days", expiryDate: day(2030, 1, 1))
        let v2 = PersonalVisa(id: lowID, countryCode: "USA", visaType: "B1/B2", duration: "180 days", expiryDate: day(2030, 1, 1))

        let result = VisaEligibility(
            countryCode: "USA",
            defaultCategory: .visaRequired,
            personalVisas: [v1, v2],
            date: day(2026, 6, 1),
            calendar: calendar
        )
        XCTAssertEqual(result.sourceVisa?.id, lowID)
    }

    func testEffectiveAndExpiryInclusiveBoundaries() {
        let visa = PersonalVisa(
            countryCode: "GBR",
            visaType: "Standard Visitor",
            duration: "180 days",
            expiryDate: day(2026, 6, 10),
            effectiveDate: day(2026, 6, 1)
        )

        XCTAssertEqual(
            VisaEligibility(countryCode: "GBR", defaultCategory: .visaRequired, personalVisas: [visa], date: day(2026, 5, 31), calendar: calendar).category,
            .visaRequired
        )
        XCTAssertEqual(
            VisaEligibility(countryCode: "GBR", defaultCategory: .visaRequired, personalVisas: [visa], date: day(2026, 6, 1), calendar: calendar).category,
            .myVisa
        )
        XCTAssertEqual(
            VisaEligibility(countryCode: "GBR", defaultCategory: .visaRequired, personalVisas: [visa], date: day(2026, 6, 10), calendar: calendar).category,
            .myVisa
        )
        XCTAssertEqual(
            VisaEligibility(countryCode: "GBR", defaultCategory: .visaRequired, personalVisas: [visa], date: day(2026, 6, 11), calendar: calendar).category,
            .visaRequired
        )
    }

    func testIsAccessibleExcludesETAAndVisaRequired() {
        XCTAssertTrue(VisaEligibility(countryCode: "JPN", defaultCategory: .visaFree, personalVisas: [], date: day(2026, 6, 1), calendar: calendar).isAccessible)
        XCTAssertTrue(VisaEligibility(countryCode: "EGY", defaultCategory: .visaOnArrival, personalVisas: [], date: day(2026, 6, 1), calendar: calendar).isAccessible)

        let visa = PersonalVisa(countryCode: "USA", visaType: "B1", duration: "180 days", expiryDate: day(2027, 1, 1))
        XCTAssertTrue(VisaEligibility(countryCode: "USA", defaultCategory: .visaRequired, personalVisas: [visa], date: day(2026, 6, 1), calendar: calendar).isAccessible)

        XCTAssertFalse(VisaEligibility(countryCode: "AUS", defaultCategory: .eta, personalVisas: [], date: day(2026, 6, 1), calendar: calendar).isAccessible)
        XCTAssertFalse(VisaEligibility(countryCode: "IND", defaultCategory: .visaRequired, personalVisas: [], date: day(2026, 6, 1), calendar: calendar).isAccessible)
    }

    @MainActor
    func testAppStateAccessibleCountsMatchFilteredCategoriesUniquely() {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = DataStore(directory: tempDir)
        let state = AppState(store: store)
        state.countries = [
            Country(code: "HKG", iso2: "HK", name: "Hong Kong", flag: "🇭🇰"),
            Country(code: "JPN", iso2: "JP", name: "Japan", flag: "🇯🇵"),
            Country(code: "EGY", iso2: "EG", name: "Egypt", flag: "🇪🇬"),
            Country(code: "AUS", iso2: "AU", name: "Australia", flag: "🇦🇺"),
            Country(code: "FRA", iso2: "FR", name: "France", flag: "🇫🇷"),
            Country(code: "USA", iso2: "US", name: "United States", flag: "🇺🇸")
        ]

        let future = Calendar.current.date(byAdding: .year, value: 2, to: Date())!
        state.data = AppData(
            passportCode: "HKG",
            defaultVisas: [
                DefaultVisaEntry(countryCode: "HKG", category: .visaFree, duration: nil),
                DefaultVisaEntry(countryCode: "JPN", category: .visaFree, duration: "90 days"),
                DefaultVisaEntry(countryCode: "EGY", category: .visaOnArrival, duration: "30 days"),
                DefaultVisaEntry(countryCode: "AUS", category: .eta, duration: "90 days"),
                DefaultVisaEntry(countryCode: "FRA", category: .visaRequired, duration: nil),
                DefaultVisaEntry(countryCode: "USA", category: .visaRequired, duration: nil)
            ],
            personalVisas: [
                // Two visas for FRA should only count FRA once.
                PersonalVisa(countryCode: "FRA", visaType: "Schengen 1", duration: "90 days", expiryDate: future),
                PersonalVisa(countryCode: "FRA", visaType: "Schengen 2", duration: "90 days", expiryDate: future),
                // Expired visa for USA should not count.
                PersonalVisa(countryCode: "USA", visaType: "B1", duration: "180 days", expiryDate: day(2020, 1, 1)),
                // Personal visa for visa-free JPN should stay counted as visaFree, not double-counted as myVisa.
                PersonalVisa(countryCode: "JPN", visaType: "Tourist", duration: "90 days", expiryDate: future)
            ]
        )

        // Counts match OverviewTab's filtered category lists 1:1 (including passport entry HKG as visaFree).
        XCTAssertEqual(state.accessibleCounts.visaFree, 2)
        XCTAssertEqual(state.accessibleCounts.visaOnArrival, 1)
        XCTAssertEqual(state.accessibleCounts.eta, 1)
        XCTAssertEqual(state.accessibleCounts.myVisa, 1)
        XCTAssertEqual(state.accessibleCounts.totalAccessible, 4)
    }
}
