import Foundation
import XCTest
@testable import whereCanIGo

final class ContinentAndLocalizationTests: XCTestCase {
    func testAllBundledCountriesExceptATFMapToContinent() throws {
        let countries = try CountryRepository.loadAllCountries()
        XCTAssertFalse(countries.isEmpty)

        var unmapped: [String] = []
        for country in countries {
            if country.code == "ATF" { continue }
            if Continent.of(country.code) == nil {
                unmapped.append(country.code)
            }
        }
        XCTAssertEqual(unmapped, [], "Unmapped ISO3 codes: \(unmapped)")

        XCTAssertEqual(Continent.of("HKG"), .asia)
        XCTAssertEqual(Continent.of("MAC"), .asia)
        XCTAssertEqual(Continent.of("TWN"), .asia)
        XCTAssertEqual(Continent.of("ABW"), .northAmerica)
        XCTAssertEqual(Continent.of("GRL"), .northAmerica)
        XCTAssertEqual(Continent.of("REU"), .africa)
        XCTAssertEqual(Continent.of("MNP"), .oceania)
        XCTAssertEqual(Continent.of("PYF"), .oceania)
    }

    func testCountryNameCacheAndChinaOverrides() {
        let cache = CountryNameCache()
        let china = Country(code: "CHN", iso2: "CN", name: "China", flag: "🇨🇳")
        let japan = Country(code: "JPN", iso2: "JP", name: "Japan", flag: "🇯🇵")

        XCTAssertEqual(cache.name(for: china, locale: Locale(identifier: "zh-Hant")), "中國")
        XCTAssertEqual(cache.name(for: china, locale: Locale(identifier: "zh_HK")), "中國")
        XCTAssertEqual(cache.name(for: china, locale: Locale(identifier: "zh_TW")), "中國")
        XCTAssertEqual(cache.name(for: china, locale: Locale(identifier: "zh-Hans")), "中国")
        XCTAssertEqual(cache.name(for: china, locale: Locale(identifier: "zh_CN")), "中国")
        XCTAssertEqual(cache.name(for: china, locale: Locale(identifier: "en_US")), "China")

        // Repeated lookups with the same locale remain consistent.
        let jpFirst = cache.name(for: japan, locale: Locale(identifier: "en_US"))
        let jpSecond = cache.name(for: japan, locale: Locale(identifier: "en_US"))
        XCTAssertEqual(jpFirst, "Japan")
        XCTAssertEqual(jpSecond, "Japan")
    }
}
