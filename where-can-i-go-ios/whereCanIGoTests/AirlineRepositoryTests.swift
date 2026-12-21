import Foundation
import XCTest
@testable import whereCanIGo

final class AirlineRepositoryTests: XCTestCase {
    func testBundledAirlineCatalogDecodes() throws {
        let airlines = try AirlineRepository.catalog.get()
        XCTAssertFalse(airlines.isEmpty)
        XCTAssertEqual(Set(airlines.map(\.id)).count, airlines.count)
    }

    func testDecodeRejectsDuplicateIDsEmptyNamesAndInvalidISO3() {
        let duplicateIDs = """
        [
            {"id": "cx", "name": "Cathay", "destinationCountryCodes": ["JPN"]},
            {"id": "cx", "name": "Cathay 2", "destinationCountryCodes": ["KOR"]}
        ]
        """.data(using: .utf8)!
        XCTAssertThrowsError(try AirlineRepository.decode(duplicateIDs))

        let emptyName = """
        [
            {"id": "cx", "name": "", "destinationCountryCodes": ["JPN"]}
        ]
        """.data(using: .utf8)!
        XCTAssertThrowsError(try AirlineRepository.decode(emptyName))

        let invalidCode = """
        [
            {"id": "cx", "name": "Cathay", "destinationCountryCodes": ["jp"]}
        ]
        """.data(using: .utf8)!
        XCTAssertThrowsError(try AirlineRepository.decode(invalidCode))
    }
}
