import Foundation
import XCTest
@testable import whereCanIGo

final class FlightyImportTests: XCTestCase {
    private let airports: [String: AirportInfo] = [
        "HKG": AirportInfo(iata: "HKG", countryCode: "HKG", city: "Hong Kong", latitude: 22.308, longitude: 113.918),
        "NRT": AirportInfo(iata: "NRT", countryCode: "JPN", city: "Tokyo", latitude: 35.764, longitude: 140.386),
        "CTS": AirportInfo(iata: "CTS", countryCode: "JPN", city: "Sapporo", latitude: 42.775, longitude: 141.692),
        "ICN": AirportInfo(iata: "ICN", countryCode: "KOR", city: "Seoul", latitude: 37.460, longitude: 126.440),
        "SIN": AirportInfo(iata: "SIN", countryCode: "SGP", city: "Singapore", latitude: 1.364, longitude: 103.991),
        "SFO": AirportInfo(iata: "SFO", countryCode: "USA", city: "San Francisco", latitude: 37.621, longitude: -122.379)
    ]

    func testRFC4180ParsingQuotesFilteringAndCodeshareDedup() throws {
        let csv = #"""
        Date,Airline,Flight,From,To,Gate Departure (Actual),Gate Arrival (Actual),Canceled,Notes
        4/1/26, "CX, Cathay",504,HKG,NRT,2026-04-01 09:00,2026-04-01 14:30,false,"Quoted ""note"""
        2026-04-01,JL,7004,HKG,NRT,2026-04-01 09:10,2026-04-01 14:30,false,
        2026-04-02,CX,500,HKG,NRT,2026-04-02 10:00,2026-04-02 15:00,true,Canceled
        2026-04-03,CX,999,HKG,HKG,2026-04-03 10:00,2026-04-03 11:00,false,Diversion
        2030-01-01,CX,504,HKG,NRT,,,false,Future
        """#
        let today = FlightyDay(year: 2026, month: 6, day: 1)
        let parsed = try FlightyCSV.parse(csv, today: today)
        XCTAssertEqual(parsed.flights.count, 1)
        XCTAssertEqual(parsed.duplicatesSkipped, 1)
        XCTAssertEqual(parsed.canceledSkipped, 1)
        XCTAssertEqual(parsed.futureSkipped, 1)
        XCTAssertEqual(parsed.flights[0].fromIATA, "HKG")
        XCTAssertEqual(parsed.flights[0].toIATA, "NRT")
    }

    func testStayReconstructionDomesticMergeOpenJawAndTransit() throws {
        let today = FlightyDay(year: 2026, month: 12, day: 1)

        // 1. International + domestic merge + return
        let japanCSV = """
        Date,From,To,Gate Departure (Actual),Gate Arrival (Actual)
        2026-04-01,HKG,NRT,2026-04-01 09:00,2026-04-01 14:00
        2026-04-03,NRT,CTS,2026-04-03 10:00,2026-04-03 11:45
        2026-04-06,CTS,HKG,2026-04-06 15:00,2026-04-06 19:30
        """
        let japanParsed = try FlightyCSV.parse(japanCSV, today: today)
        let japanAnalysis = FlightyImportEngine.analyze(flights: japanParsed.flights, airports: airports)
        let japanStays = japanAnalysis.stays.filter { $0.countryCode == "JPN" }
        XCTAssertEqual(japanStays.count, 1)
        XCTAssertEqual(japanStays[0].cities, ["Tokyo", "Sapporo"])
        XCTAssertEqual(japanStays[0].dayCount, 6)
        XCTAssertFalse(japanStays[0].isShortTransit)

        // 2. Short transit (A -> B -> C within 24h) vs same-day round-trip (A -> B -> A)
        let transitCSV = """
        Date,From,To,Gate Departure (Actual),Gate Arrival (Actual)
        2026-05-01,HKG,SIN,2026-05-01 08:00,2026-05-01 12:00
        2026-05-01,SIN,NRT,2026-05-01 18:00,2026-05-02 02:00
        2026-05-10,NRT,HKG,2026-05-10 10:00,2026-05-10 14:00
        """
        let transitAnalysis = FlightyImportEngine.analyze(flights: try FlightyCSV.parse(transitCSV, today: today).flights, airports: airports)
        let sinStay = try XCTUnwrap(transitAnalysis.stays.first { $0.countryCode == "SGP" })
        XCTAssertTrue(sinStay.isShortTransit)
        XCTAssertEqual(sinStay.effectivePurpose(transitPolicy: .includeAsTransit), .transit)

        let roundTripCSV = """
        Date,From,To,Gate Departure (Actual),Gate Arrival (Actual)
        2026-05-01,HKG,SIN,2026-05-01 08:00,2026-05-01 12:00
        2026-05-01,SIN,HKG,2026-05-01 18:00,2026-05-01 22:00
        """
        let rtAnalysis = FlightyImportEngine.analyze(flights: try FlightyCSV.parse(roundTripCSV, today: today).flights, airports: airports)
        let rtSin = try XCTUnwrap(rtAnalysis.stays.first { $0.countryCode == "SGP" })
        XCTAssertFalse(rtSin.isShortTransit)

        // 3. Surface / open-jaw gap flags the exited country
        let openJawCSV = """
        Date,From,To,Gate Departure (Actual),Gate Arrival (Actual)
        2026-06-01,HKG,NRT,2026-06-01 09:00,2026-06-01 14:00
        2026-06-05,ICN,HKG,2026-06-05 16:00,2026-06-05 19:00
        """
        let ojAnalysis = FlightyImportEngine.analyze(flights: try FlightyCSV.parse(openJawCSV, today: today).flights, airports: airports)
        let ojJapan = try XCTUnwrap(ojAnalysis.stays.first { $0.countryCode == "JPN" })
        XCTAssertTrue(ojJapan.isOpenJaw)
    }
}
