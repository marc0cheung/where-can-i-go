import Foundation
import UIKit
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

    // MARK: - VisaStatus.status

    func testVisaStatusBoundaries() {
        let ref = day(2026, 6, 1)

        let yesterday = PersonalVisa(countryCode: "JPN", visaType: "Tourist", duration: "90d", expiryDate: day(2026, 5, 31))
        XCTAssertEqual(VisaStatus.status(for: yesterday, on: ref, calendar: calendar), .expired)

        let today = PersonalVisa(countryCode: "JPN", visaType: "Tourist", duration: "90d", expiryDate: ref)
        XCTAssertEqual(VisaStatus.status(for: today, on: ref, calendar: calendar), .expiringSoon)

        let plus30 = PersonalVisa(countryCode: "JPN", visaType: "Tourist", duration: "90d", expiryDate: day(2026, 7, 1))
        XCTAssertEqual(VisaStatus.status(for: plus30, on: ref, calendar: calendar), .expiringSoon)

        let plus31 = PersonalVisa(countryCode: "JPN", visaType: "Tourist", duration: "90d", expiryDate: day(2026, 7, 2))
        XCTAssertEqual(VisaStatus.status(for: plus31, on: ref, calendar: calendar), .active)

        let effectiveToday = PersonalVisa(
            countryCode: "GBR", visaType: "Visitor", duration: "180d",
            expiryDate: day(2026, 8, 1), effectiveDate: ref
        )
        XCTAssertEqual(VisaStatus.status(for: effectiveToday, on: ref, calendar: calendar), .active)

        let effectiveTomorrow = PersonalVisa(
            countryCode: "GBR", visaType: "Visitor", duration: "180d",
            expiryDate: day(2026, 8, 1), effectiveDate: day(2026, 6, 2)
        )
        XCTAssertEqual(VisaStatus.status(for: effectiveTomorrow, on: ref, calendar: calendar), .upcoming)

        let upcomingExpiringSoon = PersonalVisa(
            countryCode: "GBR", visaType: "Visitor", duration: "10d",
            expiryDate: day(2026, 6, 20), effectiveDate: day(2026, 6, 10)
        )
        XCTAssertEqual(VisaStatus.status(for: upcomingExpiringSoon, on: ref, calendar: calendar), .upcoming)
    }

    func testVisaStatusInvertedDatesAndDSTAndLeapDay() {
        var nyCalendar = Calendar(identifier: .gregorian)
        nyCalendar.timeZone = TimeZone(identifier: "America/New_York")!

        func nyDay(_ year: Int, _ month: Int, _ dayOfMonth: Int) -> Date {
            nyCalendar.date(from: DateComponents(year: year, month: month, day: dayOfMonth, hour: 12))!
        }

        // Inverted backup dates: expired takes precedence when expiry < today.
        let invertedExpired = PersonalVisa(
            countryCode: "USA", visaType: "B1", duration: "30d",
            expiryDate: nyDay(2026, 5, 1), effectiveDate: nyDay(2026, 7, 1)
        )
        let invertedRef = nyCalendar.date(byAdding: .day, value: 31, to: invertedExpired.expiryDate)!
        XCTAssertEqual(VisaStatus.status(for: invertedExpired, on: invertedRef, calendar: nyCalendar), .expired)

        // Inverted backup dates with future expiry currently classify as upcoming.
        let invertedFuture = PersonalVisa(
            countryCode: "USA", visaType: "B1", duration: "30d",
            expiryDate: nyDay(2026, 6, 15), effectiveDate: nyDay(2026, 6, 20)
        )
        let futureRef = nyCalendar.date(byAdding: .day, value: -14, to: invertedFuture.expiryDate)!
        XCTAssertEqual(VisaStatus.status(for: invertedFuture, on: futureRef, calendar: nyCalendar), .upcoming)

        // DST spring-forward (2026-03-08 in NY): measure exactly 30/31 calendar days before stored expiry.
        let springVisa = PersonalVisa(countryCode: "CAN", visaType: "Visitor", duration: "90d", expiryDate: nyDay(2026, 3, 22))
        let spring30Ref = nyCalendar.date(byAdding: .day, value: -30, to: nyCalendar.startOfDay(for: springVisa.expiryDate))!
        let spring31Ref = nyCalendar.date(byAdding: .day, value: -31, to: nyCalendar.startOfDay(for: springVisa.expiryDate))!
        XCTAssertEqual(VisaStatus.status(for: springVisa, on: spring30Ref, calendar: nyCalendar), .expiringSoon)
        XCTAssertEqual(VisaStatus.status(for: springVisa, on: spring31Ref, calendar: nyCalendar), .active)

        // DST fall-back (2026-11-01 in NY): measure exactly 30/31 calendar days before stored expiry.
        let fallVisa = PersonalVisa(countryCode: "CAN", visaType: "Visitor", duration: "90d", expiryDate: nyDay(2026, 11, 14))
        let fall30Ref = nyCalendar.date(byAdding: .day, value: -30, to: nyCalendar.startOfDay(for: fallVisa.expiryDate))!
        let fall31Ref = nyCalendar.date(byAdding: .day, value: -31, to: nyCalendar.startOfDay(for: fallVisa.expiryDate))!
        XCTAssertEqual(VisaStatus.status(for: fallVisa, on: fall30Ref, calendar: nyCalendar), .expiringSoon)
        XCTAssertEqual(VisaStatus.status(for: fallVisa, on: fall31Ref, calendar: nyCalendar), .active)

        // Leap day 2028-02-29: measure exactly 30/31 calendar days before stored expiry.
        let leapVisa = PersonalVisa(countryCode: "JPN", visaType: "Tourist", duration: "90d", expiryDate: nyDay(2028, 2, 29))
        let leap30Ref = nyCalendar.date(byAdding: .day, value: -30, to: nyCalendar.startOfDay(for: leapVisa.expiryDate))!
        let leap31Ref = nyCalendar.date(byAdding: .day, value: -31, to: nyCalendar.startOfDay(for: leapVisa.expiryDate))!
        XCTAssertEqual(VisaStatus.status(for: leapVisa, on: leap30Ref, calendar: nyCalendar), .expiringSoon)
        XCTAssertEqual(VisaStatus.status(for: leapVisa, on: leap31Ref, calendar: nyCalendar), .active)

        // Cross-timezone evaluation (UTC+14 vs UTC) around the stored expiry instant.
        var plus14 = Calendar(identifier: .gregorian)
        plus14.timeZone = TimeZone(secondsFromGMT: 14 * 3600)!
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let crossTZVisa = PersonalVisa(
            countryCode: "AUS", visaType: "ETA", duration: "90d",
            expiryDate: day(2026, 6, 10)
        )
        let nextInPlus14 = plus14.date(byAdding: .day, value: 1, to: plus14.startOfDay(for: crossTZVisa.expiryDate))!
        let nextInUTC = utc.date(byAdding: .day, value: 1, to: utc.startOfDay(for: crossTZVisa.expiryDate))!
        XCTAssertNotEqual(nextInPlus14, nextInUTC)
        let boundaryInstant = min(nextInPlus14, nextInUTC)
        let expiredCal = nextInPlus14 < nextInUTC ? plus14 : utc
        let activeCal = nextInPlus14 < nextInUTC ? utc : plus14
        XCTAssertEqual(VisaStatus.status(for: crossTZVisa, on: boundaryInstant, calendar: expiredCal), .expired)
        XCTAssertEqual(VisaStatus.status(for: crossTZVisa, on: boundaryInstant, calendar: activeCal), .expiringSoon)
    }

    // MARK: - VisaSummaryStats

    func testVisaSummaryStatsEmptyAndSchengenDedupAndEmptyFlagFiltered() {
        let ref = day(2026, 6, 1)
        let empty = VisaSummaryStats(visas: [], countries: [], referenceDate: ref, calendar: calendar)
        XCTAssertEqual(empty.activeCount, 0)
        XCTAssertEqual(empty.coveredCountryCount, 0)
        XCTAssertEqual(empty.expiringSoonCount, 0)
        XCTAssertEqual(empty.totalCount, 0)
        XCTAssertTrue(empty.flags.isEmpty)

        let countries = [
            Country(code: "FRA", iso2: "FR", name: "France", flag: "🇫🇷"),
            Country(code: "JPN", iso2: "JP", name: "Japan", flag: "🇯🇵"),
            Country(code: "USA", iso2: "US", name: "United States", flag: ""),
            Country(code: "GBR", iso2: "GB", name: "United Kingdom", flag: "🇬🇧")
        ]
        let visas = [
            PersonalVisa(countryCode: "FRA", visaType: "Schengen", duration: "90d", expiryDate: day(2027, 1, 1), coverage: .schengenArea),
            PersonalVisa(countryCode: "FRA", visaType: "Student", duration: "365d", expiryDate: day(2026, 6, 15)),
            PersonalVisa(countryCode: "USA", visaType: "B1", duration: "180d", expiryDate: day(2025, 1, 1)),
            PersonalVisa(countryCode: "GBR", visaType: "Visitor", duration: "180d", expiryDate: day(2027, 6, 1), effectiveDate: day(2026, 9, 1))
        ]
        let stats = VisaSummaryStats(visas: visas, countries: countries, referenceDate: ref, calendar: calendar)
        XCTAssertEqual(stats.activeCount, 2)
        XCTAssertEqual(stats.expiringSoonCount, 1)
        XCTAssertEqual(stats.coveredCountryCount, VisaCoverage.schengenCountryCodes.count)
        XCTAssertEqual(stats.totalCount, 4)
        XCTAssertFalse(stats.flags.contains(""))
        XCTAssertEqual(stats.flags, ["🇫🇷", "🇬🇧"].sorted())
    }

    func testVisaSummaryStatsSortedBucketsAndTieBreakAndTimezoneShift() {
        let localCal = calendar
        let ref = localCal.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 12))!

        let expiringLater = PersonalVisa(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            countryCode: "AAA", visaType: "T", duration: "30d",
            expiryDate: localCal.date(from: DateComponents(year: 2026, month: 6, day: 20))!
        )
        let expiringSoonest = PersonalVisa(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
            countryCode: "ZZZ", visaType: "T", duration: "30d",
            expiryDate: localCal.date(from: DateComponents(year: 2026, month: 6, day: 5))!
        )
        let activeSameDayHighUUID = PersonalVisa(
            id: UUID(uuidString: "00000000-0000-0000-0000-00000000000B")!,
            countryCode: "CAN", visaType: "T", duration: "90d",
            expiryDate: localCal.date(from: DateComponents(year: 2026, month: 9, day: 1, hour: 2))!
        )
        let activeSameDayLowUUID = PersonalVisa(
            id: UUID(uuidString: "00000000-0000-0000-0000-00000000000A")!,
            countryCode: "CAN", visaType: "T", duration: "90d",
            expiryDate: localCal.date(from: DateComponents(year: 2026, month: 9, day: 1, hour: 22))!
        )
        let activeSameDayOtherCountry = PersonalVisa(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000009")!,
            countryCode: "AUS", visaType: "T", duration: "90d",
            expiryDate: localCal.date(from: DateComponents(year: 2026, month: 9, day: 1, hour: 23))!
        )
        let upcoming = PersonalVisa(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!,
            countryCode: "GBR", visaType: "T", duration: "90d",
            expiryDate: localCal.date(from: DateComponents(year: 2027, month: 1, day: 1))!,
            effectiveDate: localCal.date(from: DateComponents(year: 2026, month: 7, day: 1))!
        )
        let expiredRecent = PersonalVisa(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000004")!,
            countryCode: "FRA", visaType: "T", duration: "90d",
            expiryDate: localCal.date(from: DateComponents(year: 2026, month: 5, day: 15))!
        )
        let expiredOld = PersonalVisa(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000005")!,
            countryCode: "JPN", visaType: "T", duration: "90d",
            expiryDate: localCal.date(from: DateComponents(year: 2024, month: 1, day: 1))!
        )

        let sorted = VisaSummaryStats.sorted(
            [
                expiredOld, upcoming, activeSameDayHighUUID, expiringLater,
                activeSameDayLowUUID, expiredRecent, expiringSoonest, activeSameDayOtherCountry
            ],
            on: ref,
            calendar: localCal
        )
        XCTAssertEqual(
            sorted.map(\.id),
            [
                expiringSoonest.id,
                expiringLater.id,
                activeSameDayOtherCountry.id,
                activeSameDayLowUUID.id,
                activeSameDayHighUUID.id,
                upcoming.id,
                expiredRecent.id,
                expiredOld.id
            ]
        )

        // Distinct evaluation timezones (UTC+14 vs UTC) shift bucket order across the midnight boundary.
        var plus14 = Calendar(identifier: .gregorian)
        plus14.timeZone = TimeZone(secondsFromGMT: 14 * 3600)!
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let edgeVisa = PersonalVisa(
            id: UUID(uuidString: "00000000-0000-0000-0000-00000000000C")!,
            countryCode: "NZL", visaType: "T", duration: "90d", expiryDate: day(2026, 6, 10)
        )
        let activeVisa = PersonalVisa(
            id: UUID(uuidString: "00000000-0000-0000-0000-00000000000D")!,
            countryCode: "GBR", visaType: "T", duration: "90d", expiryDate: day(2026, 8, 1)
        )
        let nextInPlus14 = plus14.date(byAdding: .day, value: 1, to: plus14.startOfDay(for: edgeVisa.expiryDate))!
        let nextInUTC = utc.date(byAdding: .day, value: 1, to: utc.startOfDay(for: edgeVisa.expiryDate))!
        XCTAssertNotEqual(nextInPlus14, nextInUTC)
        let boundaryRef = min(nextInPlus14, nextInUTC)
        let expiredCal = nextInPlus14 < nextInUTC ? plus14 : utc
        let activeCal = nextInPlus14 < nextInUTC ? utc : plus14
        // In activeCal, edgeVisa is still expiringSoon (before activeVisa).
        XCTAssertEqual(
            VisaSummaryStats.sorted([activeVisa, edgeVisa], on: boundaryRef, calendar: activeCal).map(\.id),
            [edgeVisa.id, activeVisa.id]
        )
        // In expiredCal, edgeVisa has expired (after activeVisa).
        XCTAssertEqual(
            VisaSummaryStats.sorted([activeVisa, edgeVisa], on: boundaryRef, calendar: expiredCal).map(\.id),
            [activeVisa.id, edgeVisa.id]
        )
    }

    // MARK: - Helpers

    func testPlannedTripEstimatedDaysValidationAndStepper() {
        XCTAssertFalse(PlannedTripEditorSheet.isValidEstimatedDays(nil))
        XCTAssertFalse(PlannedTripEditorSheet.isValidEstimatedDays(0))
        XCTAssertFalse(PlannedTripEditorSheet.isValidEstimatedDays(-5))
        XCTAssertTrue(PlannedTripEditorSheet.isValidEstimatedDays(1))
        XCTAssertTrue(PlannedTripEditorSheet.isValidEstimatedDays(PlannedTripEditorSheet.maxStepperDays))
        XCTAssertFalse(PlannedTripEditorSheet.isValidEstimatedDays(PlannedTripEditorSheet.maxStepperDays + 1))
        XCTAssertFalse(PlannedTripEditorSheet.isValidEstimatedDays(Int.max))

        XCTAssertEqual(PlannedTripEditorSheet.steppedEstimatedDays(current: nil, increment: true), 1)
        XCTAssertEqual(PlannedTripEditorSheet.steppedEstimatedDays(current: 0, increment: true), 1)
        XCTAssertEqual(PlannedTripEditorSheet.steppedEstimatedDays(current: -3, increment: false), 1)
        XCTAssertEqual(PlannedTripEditorSheet.steppedEstimatedDays(current: 1, increment: false), 1)
        XCTAssertEqual(PlannedTripEditorSheet.steppedEstimatedDays(current: 1, increment: true), 2)
        XCTAssertEqual(PlannedTripEditorSheet.steppedEstimatedDays(current: 99_999, increment: true), 99_999)
        XCTAssertEqual(PlannedTripEditorSheet.steppedEstimatedDays(current: 100_000, increment: false), 99_999)

        // Parse & localized-digit tests
        XCTAssertEqual(PlannedTripEditorSheet.parseEstimatedDays("1"), .valid(1))
        XCTAssertEqual(PlannedTripEditorSheet.parseEstimatedDays("30"), .valid(30))
        XCTAssertEqual(PlannedTripEditorSheet.parseEstimatedDays("99999"), .valid(99_999))
        XCTAssertEqual(PlannedTripEditorSheet.parseEstimatedDays(" 007 "), .valid(7))
        XCTAssertEqual(PlannedTripEditorSheet.parseEstimatedDays("١٥"), .valid(15))
        XCTAssertEqual(PlannedTripEditorSheet.parseEstimatedDays("٩٩٩٩٩"), .valid(99_999))
        XCTAssertEqual(PlannedTripEditorSheet.parseEstimatedDays("١٠٠٠٠٠"), .exceedsMax)
        XCTAssertEqual(PlannedTripEditorSheet.parseEstimatedDays("۱۲۳"), .valid(123))
        XCTAssertEqual(PlannedTripEditorSheet.parseEstimatedDays("999999999999999999999999999"), .exceedsMax)
        XCTAssertEqual(PlannedTripEditorSheet.parseEstimatedDays("999999999999999999999abc"), .invalid)
        XCTAssertEqual(PlannedTripEditorSheet.parseEstimatedDays(""), .invalid)
        XCTAssertEqual(PlannedTripEditorSheet.parseEstimatedDays("0"), .invalid)
        XCTAssertEqual(PlannedTripEditorSheet.parseEstimatedDays("00"), .invalid)
        XCTAssertEqual(PlannedTripEditorSheet.parseEstimatedDays("٠٠"), .invalid)
        XCTAssertEqual(PlannedTripEditorSheet.parseEstimatedDays("-5"), .invalid)
        XCTAssertEqual(PlannedTripEditorSheet.parseEstimatedDays("12.5"), .invalid)

        XCTAssertEqual(PlannedTripEditorSheet.steppedEstimatedDays(for: .valid(1), increment: false), 1)
        XCTAssertEqual(PlannedTripEditorSheet.steppedEstimatedDays(for: .valid(1), increment: true), 2)
        XCTAssertEqual(PlannedTripEditorSheet.steppedEstimatedDays(for: .valid(99_999), increment: true), 99_999)
        XCTAssertEqual(PlannedTripEditorSheet.steppedEstimatedDays(for: .exceedsMax, increment: true), 99_999)
        XCTAssertEqual(PlannedTripEditorSheet.steppedEstimatedDays(for: .exceedsMax, increment: false), 99_999)
        XCTAssertEqual(PlannedTripEditorSheet.steppedEstimatedDays(for: .invalid, increment: true), 1)
        XCTAssertEqual(PlannedTripEditorSheet.steppedEstimatedDays(for: .invalid, increment: false), 1)
    }

    func testFlightyStayDateRangeComparesStartOfDay() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let morning = utc.date(from: DateComponents(year: 2026, month: 6, day: 10, hour: 8))!
        let evening = utc.date(from: DateComponents(year: 2026, month: 6, day: 10, hour: 22))!
        let nextDay = utc.date(from: DateComponents(year: 2026, month: 6, day: 11, hour: 1))!

        XCTAssertTrue(FlightyStayEditorSheet.isValidDateRange(start: evening, end: morning, calendar: utc))
        XCTAssertTrue(FlightyStayEditorSheet.isValidDateRange(start: morning, end: nextDay, calendar: utc))
        XCTAssertFalse(FlightyStayEditorSheet.isValidDateRange(start: nextDay, end: evening, calendar: utc))
        XCTAssertFalse(FlightyStayEditorSheet.isValidDateRange(start: nil, end: morning, calendar: utc))
        XCTAssertFalse(FlightyStayEditorSheet.isValidDateRange(start: morning, end: nil, calendar: utc))
    }

    func testPanelVisibleHeightCalculatorClampsAndGuardsNonFinite() {
        let windowBounds = CGRect(x: 0, y: 0, width: 393, height: 852)

        // Flush with bottom of screen: subtracts bottom safe area (34pt).
        XCTAssertEqual(
            PanelVisibleHeightCalculator.computeVisibleHeight(
                frameInWindow: CGRect(x: 0, y: 553, width: 393, height: 299),
                windowBounds: windowBounds,
                bottomSafeAreaInset: 34
            ),
            265
        )
        // Slight bounce above bottom edge stays continuous (no 34pt jump).
        XCTAssertEqual(
            PanelVisibleHeightCalculator.computeVisibleHeight(
                frameInWindow: CGRect(x: 0, y: 553, width: 393, height: 297),
                windowBounds: windowBounds,
                bottomSafeAreaInset: 34
            ),
            265
        )
        // Above bottom safe area (e.g., keyboard): uses frame's actual bottom.
        XCTAssertEqual(
            PanelVisibleHeightCalculator.computeVisibleHeight(
                frameInWindow: CGRect(x: 0, y: 200, width: 393, height: 300),
                windowBounds: windowBounds,
                bottomSafeAreaInset: 34
            ),
            300
        )
        // Non-finite frame returns 0 safely.
        XCTAssertEqual(
            PanelVisibleHeightCalculator.computeVisibleHeight(
                frameInWindow: CGRect(x: 0, y: CGFloat.nan, width: 393, height: 300),
                windowBounds: windowBounds,
                bottomSafeAreaInset: 34
            ),
            0
        )
        // Non-finite windowBounds or bottomSafeAreaInset return 0 safely.
        XCTAssertEqual(
            PanelVisibleHeightCalculator.computeVisibleHeight(
                frameInWindow: CGRect(x: 0, y: 553, width: 393, height: 299),
                windowBounds: CGRect(x: 0, y: 0, width: 393, height: CGFloat.infinity),
                bottomSafeAreaInset: 34
            ),
            0
        )
        XCTAssertEqual(
            PanelVisibleHeightCalculator.computeVisibleHeight(
                frameInWindow: CGRect(x: 0, y: 553, width: 393, height: 299),
                windowBounds: windowBounds,
                bottomSafeAreaInset: .nan
            ),
            0
        )
        // Negative safe-area inset is clamped to 0.
        XCTAssertEqual(
            PanelVisibleHeightCalculator.computeVisibleHeight(
                frameInWindow: CGRect(x: 0, y: 553, width: 393, height: 299),
                windowBounds: windowBounds,
                bottomSafeAreaInset: -20
            ),
            299
        )
        // Fully off-screen below the safe area clamps to 0.
        XCTAssertEqual(
            PanelVisibleHeightCalculator.computeVisibleHeight(
                frameInWindow: CGRect(x: 0, y: 900, width: 393, height: 200),
                windowBounds: windowBounds,
                bottomSafeAreaInset: 34
            ),
            0
        )
    }

    func testThumbnailCacheRejectsStaleStoreAfterRemoveAllAndEvictsTrackedSizes() {
        let cache = VisaAttachmentThumbnailCache()
        let visaID = UUID()
        let fileName = "scan.jpg"
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2))
        let image = renderer.image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
        }

        let staleGeneration = cache.currentGeneration(for: visaID)
        cache.removeAll(for: visaID)

        // Simulates an in-flight decode finishing after the visa was deleted.
        let didStoreStale = cache.storeIfCurrent(
            image,
            fileName: fileName,
            visaID: visaID,
            maxPixelSize: 512,
            expectedGeneration: staleGeneration
        )
        XCTAssertFalse(didStoreStale)
        XCTAssertNil(cache.cachedImage(fileName: fileName, visaID: visaID, maxPixelSize: 512))

        // Fresh generation stores and arbitrary maxPixelSize is evicted by remove(fileName:visaID:).
        let freshGeneration = cache.currentGeneration(for: visaID)
        let didStoreFresh = cache.storeIfCurrent(
            image,
            fileName: fileName,
            visaID: visaID,
            maxPixelSize: 512,
            expectedGeneration: freshGeneration
        )
        XCTAssertTrue(didStoreFresh)
        XCTAssertNotNil(cache.cachedImage(fileName: fileName, visaID: visaID, maxPixelSize: 512))

        cache.remove(fileName: fileName, visaID: visaID)
        XCTAssertNil(cache.cachedImage(fileName: fileName, visaID: visaID, maxPixelSize: 512))
    }
}
