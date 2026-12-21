import Foundation

nonisolated struct BundledEntryPolicy: Decodable, Sendable {
    let updatedAt: Date
    let entries: [DefaultVisaEntry]

    private enum CodingKeys: String, CodingKey {
        case updatedAt, entries
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawUpdatedAt = try container.decode(String.self, forKey: .updatedAt)
        guard let parsed = CalendarDay.parse(rawUpdatedAt) else {
            throw DecodingError.dataCorruptedError(
                forKey: .updatedAt,
                in: container,
                debugDescription: "Expected updatedAt in yyyy-MM-dd format."
            )
        }
        updatedAt = parsed
        entries = try container.decode([DefaultVisaEntry].self, forKey: .entries)
    }
}
