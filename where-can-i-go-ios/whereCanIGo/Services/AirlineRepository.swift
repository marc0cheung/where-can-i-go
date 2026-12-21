import Foundation
import OSLog

nonisolated struct Airline: Decodable, Identifiable, Sendable {
    let id: String
    let name: String
    let destinationCountryCodes: Set<String>

    var localizedName: String {
        String(localized: String.LocalizationValue(name))
    }
}

nonisolated enum AirlineRepository {
    private static let logger = Logger(subsystem: "com.marcocheung.whereCanIGo", category: "AirlineRepository")

    static let catalog: Result<[Airline], Error> = Result {
        do {
            guard let url = Bundle.main.url(forResource: "airline_destinations", withExtension: "json") else {
                throw CocoaError(.fileNoSuchFile)
            }
            return try decode(Data(contentsOf: url))
        } catch {
            logger.error("Unable to load airline_destinations.json: \(error.localizedDescription)")
            throw error
        }
    }

    static func decode(_ data: Data) throws -> [Airline] {
        let airlines = try JSONDecoder().decode([Airline].self, from: data)
        guard !airlines.isEmpty,
              Set(airlines.map(\.id)).count == airlines.count,
              airlines.allSatisfy({ airline in
                  !airline.id.isEmpty && !airline.name.isEmpty &&
                  !airline.destinationCountryCodes.isEmpty &&
                  airline.destinationCountryCodes.allSatisfy(ISO3Code.isValid)
              }) else {
            throw DecodingError.dataCorrupted(.init(
                codingPath: [],
                debugDescription: "Airlines must have unique IDs, names, and ISO3 destinations."
            ))
        }
        return airlines
    }

    static func destinationCodes(for selectedIDs: Set<String>, in airlines: [Airline]) -> Set<String> {
        airlines.filter { selectedIDs.contains($0.id) }
            .reduce(into: Set<String>()) { $0.formUnion($1.destinationCountryCodes) }
    }
}
