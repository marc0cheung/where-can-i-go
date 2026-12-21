import Foundation
import XCTest
@testable import whereCanIGo

final class ModelCodingTests: XCTestCase {
    func testDefaultVisaEntrySplitsLegacyDuration() throws {
        let json = """
        {
            "countryCode": "THA",
            "category": "visa_free",
            "duration": "30 days; e-visa available"
        }
        """.data(using: .utf8)!
        let entry = try JSONDecoder().decode(DefaultVisaEntry.self, from: json)
        XCTAssertEqual(entry.countryCode, "THA")
        XCTAssertEqual(entry.category, .visaFree)
        XCTAssertEqual(entry.duration, "30 days")
        XCTAssertEqual(entry.remark, "e-visa available")

        // When remark key is present, decoder preserves duration verbatim.
        let modernJSON = """
        {
            "countryCode": "JPN",
            "category": "visa_free",
            "duration": "90 days; extendable",
            "remark": "Tourism only"
        }
        """.data(using: .utf8)!
        let modern = try JSONDecoder().decode(DefaultVisaEntry.self, from: modernJSON)
        XCTAssertEqual(modern.duration, "90 days; extendable")
        XCTAssertEqual(modern.remark, "Tourism only")
    }

    func testPersonalVisaNormalizesCodeAndForcesNonSchengenCoverage() {
        let expiry = CalendarDay.parse("2028-05-01")!
        let nonSchengen = PersonalVisa(
            countryCode: " jpn ",
            visaType: " Tourist ",
            duration: " 90 days ",
            expiryDate: expiry,
            coverage: .schengenArea
        )
        XCTAssertEqual(nonSchengen.countryCode, "JPN")
        XCTAssertEqual(nonSchengen.visaType, "Tourist")
        XCTAssertEqual(nonSchengen.duration, "90 days")
        XCTAssertEqual(nonSchengen.coverage, .issuingCountry)

        let schengen = PersonalVisa(
            countryCode: "fra",
            visaType: "Schengen",
            duration: "90 days",
            expiryDate: expiry,
            coverage: .schengenArea
        )
        XCTAssertEqual(schengen.countryCode, "FRA")
        XCTAssertEqual(schengen.coverage, .schengenArea)
        XCTAssertTrue(schengen.covers("DEU"))
        XCTAssertFalse(schengen.covers("GBR"))
    }

    func testVisitAndPlannedTripEncodeCalendarDaysAndDecodeLegacyISO8601() throws {
        let start = CalendarDay.parse("2026-04-01")!
        let end = CalendarDay.parse("2026-04-05")!

        let visit = Visit(
            countryCode: "jpn",
            startDate: start,
            endDate: end,
            purpose: .leisure,
            location: "Tokyo",
            notes: "Cherry blossoms"
        )
        let visitData = try JSONEncoder().encode(visit)
        let visitJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: visitData) as? [String: Any])
        XCTAssertEqual(visitJSON["startDate"] as? String, "2026-04-01")
        XCTAssertEqual(visitJSON["endDate"] as? String, "2026-04-05")

        let decodedVisit = try JSONDecoder().decode(Visit.self, from: visitData)
        XCTAssertEqual(decodedVisit.countryCode, "JPN")
        XCTAssertEqual(decodedVisit.dayCount, 5)
        XCTAssertEqual(decodedVisit.startDate.map { CalendarDay.string(from: $0) }, "2026-04-01")

        let legacyVisitJSON = """
        {
            "id": "\(UUID().uuidString)",
            "countryCode": "KOR",
            "startDate": "2025-10-12T00:00:00Z",
            "endDate": "2025-10-15T12:30:00.000Z",
            "purpose": "leisure"
        }
        """.data(using: .utf8)!
        let legacyVisit = try JSONDecoder().decode(Visit.self, from: legacyVisitJSON)
        XCTAssertEqual(legacyVisit.dayCount, 4)

        let plan = PlannedTrip(
            countryCode: "isl",
            location: "Reykjavik",
            purpose: .leisure,
            durationMode: .dates,
            estimatedDays: 99,
            startDate: start,
            endDate: end
        )
        XCTAssertNil(plan.estimatedDays)
        XCTAssertEqual(plan.plannedDayCount, 5)

        let planData = try JSONEncoder().encode(plan)
        let planJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: planData) as? [String: Any])
        XCTAssertEqual(planJSON["startDate"] as? String, "2026-04-01")
        let decodedPlan = try JSONDecoder().decode(PlannedTrip.self, from: planData)
        XCTAssertEqual(decodedPlan.plannedDayCount, 5)
    }

    func testCompletePlannedTripTransfersIDAndInclusiveDayCountHandlesBounds() throws {
        let start = CalendarDay.parse("2026-07-10")!
        let end = CalendarDay.parse("2026-07-10")!
        XCTAssertEqual(InclusiveDayCount.days(from: start, to: end), 1)
        XCTAssertNil(InclusiveDayCount.days(from: CalendarDay.parse("2026-07-12")!, to: start))

        let tripID = UUID()
        let trip = PlannedTrip(id: tripID, countryCode: "PRT", location: "Lisbon", purpose: .leisure)
        var data = AppData(passportCode: "HKG", defaultVisas: [], personalVisas: [], visits: [], plannedTrips: [trip])

        try data.completePlannedTrip(tripID, with: trip.visitDraft)
        XCTAssertTrue(data.plannedTrips.isEmpty)
        XCTAssertEqual(data.visits.count, 1)
        XCTAssertEqual(data.visits[0].id, tripID)
        XCTAssertEqual(data.visits[0].countryCode, "PRT")

        XCTAssertThrowsError(try data.completePlannedTrip(tripID, with: trip.visitDraft))
    }
}
