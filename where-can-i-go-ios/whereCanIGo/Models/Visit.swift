import Foundation

/// A single trip to a country. Multiple visits can share the same countryCode.
nonisolated struct Visit: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    let countryCode: String   // ISO3
    var startDate: Date?
    var endDate: Date?
    var purpose: VisitPurpose
    var location: String?
    var notes: String?

    init(id: UUID = UUID(),
         countryCode: String,
         startDate: Date? = nil,
         endDate: Date? = nil,
         purpose: VisitPurpose = .leisure,
         location: String? = nil,
         notes: String? = nil) {
        self.id = id
        self.countryCode = countryCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let cal = Calendar.current
        self.startDate = startDate.map { cal.startOfDay(for: $0) }
        self.endDate = endDate.map { cal.startOfDay(for: $0) }
        self.purpose = purpose
        let trimmedLocation = location?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.location = trimmedLocation?.isEmpty == false ? trimmedLocation : nil
        let trimmedNotes = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.notes = trimmedNotes?.isEmpty == false ? trimmedNotes : nil
    }

    private enum CodingKeys: String, CodingKey {
        case id, countryCode, startDate, endDate, purpose, location, notes
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(UUID.self, forKey: .id),
            countryCode: try container.decode(String.self, forKey: .countryCode),
            startDate: try CalendarDayCoding.decodeIfPresent(forKey: .startDate, in: container),
            endDate: try CalendarDayCoding.decodeIfPresent(forKey: .endDate, in: container),
            purpose: try container.decode(VisitPurpose.self, forKey: .purpose),
            location: try container.decodeIfPresent(String.self, forKey: .location),
            notes: try container.decodeIfPresent(String.self, forKey: .notes)
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(countryCode, forKey: .countryCode)
        try CalendarDayCoding.encodeIfPresent(startDate, forKey: .startDate, in: &container)
        try CalendarDayCoding.encodeIfPresent(endDate, forKey: .endDate, in: &container)
        try container.encode(purpose, forKey: .purpose)
        try container.encodeIfPresent(location, forKey: .location)
        try container.encodeIfPresent(notes, forKey: .notes)
    }

    /// Whole days spent, inclusive of both endpoints, when both dates are set and ordered.
    var dayCount: Int? {
        guard let startDate, let endDate else { return nil }
        return InclusiveDayCount.days(from: startDate, to: endDate)
    }
}
