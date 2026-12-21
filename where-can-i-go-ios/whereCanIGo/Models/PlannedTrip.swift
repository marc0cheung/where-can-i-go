import Foundation

nonisolated enum PlannedTripError: Error, Sendable {
    case notFound
    case alreadyCompleted
}

nonisolated enum PlannedDurationMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case notSet
    case estimatedDays
    case dates

    var id: String { rawValue }
}

nonisolated struct PlannedTrip: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    let countryCode: String
    let createdAt: Date
    var location: String?
    var purpose: VisitPurpose
    var notes: String?
    var durationMode: PlannedDurationMode
    var estimatedDays: Int?
    var startDate: Date?
    var endDate: Date?

    init(id: UUID = UUID(), countryCode: String, createdAt: Date = Date(),
         location: String? = nil, purpose: VisitPurpose = .leisure, notes: String? = nil,
         durationMode: PlannedDurationMode = .notSet, estimatedDays: Int? = nil,
         startDate: Date? = nil, endDate: Date? = nil) {
        self.id = id
        self.countryCode = countryCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        self.createdAt = createdAt
        let trimmedLocation = location?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.location = trimmedLocation?.isEmpty == false ? trimmedLocation : nil
        self.purpose = purpose
        let trimmedNotes = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.notes = trimmedNotes?.isEmpty == false ? trimmedNotes : nil
        self.durationMode = durationMode
        self.estimatedDays = durationMode == .estimatedDays ? estimatedDays : nil
        self.startDate = durationMode == .dates ? startDate.map { Calendar.current.startOfDay(for: $0) } : nil
        self.endDate = durationMode == .dates ? endDate.map { Calendar.current.startOfDay(for: $0) } : nil
    }

    private enum CodingKeys: String, CodingKey {
        case id, countryCode, createdAt, location, purpose, notes, durationMode, estimatedDays, startDate, endDate
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(UUID.self, forKey: .id),
            countryCode: try container.decode(String.self, forKey: .countryCode),
            createdAt: try container.decode(Date.self, forKey: .createdAt),
            location: try container.decodeIfPresent(String.self, forKey: .location),
            purpose: try container.decode(VisitPurpose.self, forKey: .purpose),
            notes: try container.decodeIfPresent(String.self, forKey: .notes),
            durationMode: try container.decode(PlannedDurationMode.self, forKey: .durationMode),
            estimatedDays: try container.decodeIfPresent(Int.self, forKey: .estimatedDays),
            startDate: try CalendarDayCoding.decodeIfPresent(forKey: .startDate, in: container),
            endDate: try CalendarDayCoding.decodeIfPresent(forKey: .endDate, in: container)
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(countryCode, forKey: .countryCode)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encodeIfPresent(location, forKey: .location)
        try container.encode(purpose, forKey: .purpose)
        try container.encodeIfPresent(notes, forKey: .notes)
        try container.encode(durationMode, forKey: .durationMode)
        try container.encodeIfPresent(estimatedDays, forKey: .estimatedDays)
        try CalendarDayCoding.encodeIfPresent(startDate, forKey: .startDate, in: &container)
        try CalendarDayCoding.encodeIfPresent(endDate, forKey: .endDate, in: &container)
    }

    var plannedDayCount: Int? {
        switch durationMode {
        case .notSet:
            return nil
        case .estimatedDays:
            guard let estimatedDays, estimatedDays > 0 else { return nil }
            return estimatedDays
        case .dates:
            guard let startDate, let endDate else { return nil }
            return InclusiveDayCount.days(from: startDate, to: endDate)
        }
    }

    var visitDraft: Visit {
        Visit(id: id, countryCode: countryCode,
              startDate: durationMode == .dates ? startDate : nil,
              endDate: durationMode == .dates ? endDate : nil,
              purpose: purpose, location: location, notes: notes)
    }
}