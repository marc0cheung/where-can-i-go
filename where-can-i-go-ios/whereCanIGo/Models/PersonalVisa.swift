import SwiftUI

nonisolated enum VisaCoverage: String, Codable, Hashable, Sendable {
    case issuingCountry = "issuing_country"
    case schengenArea = "schengen_area"

    static let schengenCountryCodes: Set<String> = [
        "AUT", "BEL", "BGR", "HRV", "CZE", "DNK", "EST", "FIN", "FRA", "DEU",
        "GRC", "HUN", "ISL", "ITA", "LVA", "LIE", "LTU", "LUX", "MLT", "NLD",
        "NOR", "POL", "PRT", "ROU", "SVK", "SVN", "ESP", "SWE", "CHE"
    ]
}

nonisolated struct PersonalVisa: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    let countryCode: String   // ISO3
    let visaType: String
    let duration: String
    let expiryDate: Date
    let effectiveDate: Date?
    let notes: String?
    let attachmentFileNames: [String]
    let coverage: VisaCoverage

    init(id: UUID = UUID(),
         countryCode: String,
         visaType: String,
         duration: String,
         expiryDate: Date,
         effectiveDate: Date? = nil,
         notes: String? = nil,
         attachmentFileNames: [String] = [],
         coverage: VisaCoverage = .issuingCountry) {
        let normalizedCode = countryCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        self.id = id
        self.countryCode = normalizedCode
        self.visaType = visaType.trimmingCharacters(in: .whitespacesAndNewlines)
        self.duration = duration.trimmingCharacters(in: .whitespacesAndNewlines)
        let cal = Calendar.current
        self.expiryDate = cal.startOfDay(for: expiryDate)
        self.effectiveDate = effectiveDate.map { cal.startOfDay(for: $0) }
        let trimmedNotes = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.notes = trimmedNotes?.isEmpty == false ? trimmedNotes : nil
        self.attachmentFileNames = attachmentFileNames
        self.coverage = VisaCoverage.schengenCountryCodes.contains(normalizedCode) ? coverage : .issuingCountry
    }

    private enum CodingKeys: String, CodingKey {
        case id, countryCode, visaType, duration, expiryDate, effectiveDate, notes, attachmentFileNames, coverage
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let expiry = try CalendarDayCoding.decode(forKey: .expiryDate, in: container)
        let effective = try CalendarDayCoding.decodeIfPresent(forKey: .effectiveDate, in: container)
        self.init(
            id: try container.decode(UUID.self, forKey: .id),
            countryCode: try container.decode(String.self, forKey: .countryCode),
            visaType: try container.decode(String.self, forKey: .visaType),
            duration: try container.decode(String.self, forKey: .duration),
            expiryDate: expiry,
            effectiveDate: effective,
            notes: try container.decodeIfPresent(String.self, forKey: .notes),
            attachmentFileNames: try container.decodeIfPresent([String].self, forKey: .attachmentFileNames) ?? [],
            coverage: try container.decodeIfPresent(VisaCoverage.self, forKey: .coverage) ?? .issuingCountry
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(countryCode, forKey: .countryCode)
        try container.encode(visaType, forKey: .visaType)
        try container.encode(duration, forKey: .duration)
        try CalendarDayCoding.encode(expiryDate, forKey: .expiryDate, in: &container)
        try CalendarDayCoding.encodeIfPresent(effectiveDate, forKey: .effectiveDate, in: &container)
        try container.encodeIfPresent(notes, forKey: .notes)
        try container.encode(attachmentFileNames, forKey: .attachmentFileNames)
        try container.encode(coverage, forKey: .coverage)
    }

    func covers(_ code: String) -> Bool {
        let normalized = code.uppercased()
        return countryCode == normalized || (coverage == .schengenArea && VisaCoverage.schengenCountryCodes.contains(normalized))
    }

    func isValid(on date: Date, calendar: Calendar = .current) -> Bool {
        let day = calendar.startOfDay(for: date)
        return calendar.startOfDay(for: expiryDate) >= day &&
            (effectiveDate.map { calendar.startOfDay(for: $0) <= day } ?? true)
    }

    func expiryReminderColor(referenceDate: Date, calendar: Calendar = .current) -> Color {
        let today = calendar.startOfDay(for: referenceDate)
        let expiry = calendar.startOfDay(for: expiryDate)
        if expiry < today {
            return .red
        }
        guard let daysUntilExpiry = calendar.dateComponents([.day], from: today, to: expiry).day else {
            return .secondary
        }
        if daysUntilExpiry <= 30 {
            return .orange
        }
        return .secondary
    }
}
