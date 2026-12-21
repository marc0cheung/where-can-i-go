import Foundation

nonisolated enum FlightyImportError: LocalizedError, Equatable, Sendable {
    case fileTooLarge
    case invalidEncoding
    case notAFlightyCSV
    case noCompletedFlights
    case airportCatalogUnavailable

    var errorDescription: String? {
        switch self {
        case .fileTooLarge:
            return String(localized: "flighty.error.fileTooLarge")
        case .invalidEncoding:
            return String(localized: "flighty.error.invalidEncoding")
        case .notAFlightyCSV:
            return String(localized: "flighty.error.notAFlightyCSV")
        case .noCompletedFlights:
            return String(localized: "flighty.error.noCompletedFlights")
        case .airportCatalogUnavailable:
            return String(localized: "flighty.error.airportCatalogUnavailable")
        }
    }
}

/// Calendar day independent of time zone, so airport-local dates stay exact on any device.
nonisolated struct FlightyDay: Hashable, Comparable, Sendable {
    let year: Int
    let month: Int
    let day: Int

    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    static func from(_ date: Date, calendar: Calendar = .current) -> Self {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return Self(year: comps.year ?? 1970, month: comps.month ?? 1, day: comps.day ?? 1)
    }

    func toDate(calendar: Calendar = .current) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))
            .map { calendar.startOfDay(for: $0) } ?? Date.distantPast
    }

    /// Whole days from `self` to `other` using a cached UTC Gregorian calendar (no per-call allocations).
    func days(to other: Self) -> Int {
        let cal = CalendarDay.gregorianUTC
        guard let start = cal.date(from: DateComponents(year: year, month: month, day: day)),
              let end = cal.date(from: DateComponents(year: other.year, month: other.month, day: other.day)) else {
            return 0
        }
        return cal.dateComponents([.day], from: start, to: end).day ?? 0
    }

    /// Whole epoch minutes for midnight of this day (UTC calendar).
    var epochMinutesUTC: Int? {
        guard let date = CalendarDay.gregorianUTC.date(from: DateComponents(year: year, month: month, day: day)) else {
            return nil
        }
        return Int(date.timeIntervalSince1970 / 60.0)
    }
}

/// Airport-local wall-clock date, optional time of day, and optional UTC offset when present in the CSV.
nonisolated struct FlightyLocalTime: Hashable, Comparable, Sendable {
    let day: FlightyDay
    let hour: Int?
    let minute: Int?
    let utcOffsetSeconds: Int?

    init(day: FlightyDay, hour: Int?, minute: Int?, utcOffsetSeconds: Int? = nil) {
        self.day = day
        self.hour = hour
        self.minute = minute
        self.utcOffsetSeconds = utcOffsetSeconds
    }

    var hasClockTime: Bool { hour != nil && minute != nil }

    static func < (lhs: Self, rhs: Self) -> Bool {
        if lhs.day != rhs.day { return lhs.day < rhs.day }
        return (lhs.hour ?? 0, lhs.minute ?? 0) < (rhs.hour ?? 0, rhs.minute ?? 0)
    }

    /// UTC epoch seconds using the parsed offset, or a supplied fallback offset (e.g., from airport longitude).
    func approxEpochSeconds(fallbackOffsetSeconds: Int = 0) -> Int? {
        guard let dayMinutes = day.epochMinutesUTC else { return nil }
        let localSeconds = (dayMinutes + (hour ?? 0) * 60 + (minute ?? 0)) * 60
        let offset = utcOffsetSeconds ?? fallbackOffsetSeconds
        return localSeconds - offset
    }

    /// Elapsed minutes between two timestamps, accounting for UTC offset when known or supplied.
    func minutes(to other: Self, fromOffsetSeconds: Int? = nil, toOffsetSeconds: Int? = nil) -> Int? {
        guard let h1 = hour, let m1 = minute, let h2 = other.hour, let m2 = other.minute else {
            return nil
        }
        let eff1 = utcOffsetSeconds ?? fromOffsetSeconds
        let eff2 = other.utcOffsetSeconds ?? toOffsetSeconds
        if let o1 = eff1, let o2 = eff2,
           let d1 = day.epochMinutesUTC, let d2 = other.day.epochMinutesUTC {
            let utc1 = d1 + h1 * 60 + m1 - (o1 / 60)
            let utc2 = d2 + h2 * 60 + m2 - (o2 / 60)
            return utc2 - utc1
        }
        return day.days(to: other.day) * 1_440 + (h2 * 60 + m2) - (h1 * 60 + m1)
    }
}

nonisolated struct FlightyFlight: Identifiable, Hashable, Sendable {
    let id: UUID
    let fromIATA: String
    let toIATA: String
    let airline: String?
    let flightNumber: String?
    let departure: FlightyLocalTime
    let arrival: FlightyLocalTime
    let purposeRawValue: String?

    var routeLabel: String { "\(fromIATA) → \(toIATA)" }

    /// Stable key matching the same flight across re-analyses when resolving unknown airports.
    var stableKey: String {
        "\(departure.day.year)-\(departure.day.month)-\(departure.day.day)|\(departure.hour ?? -1):\(departure.minute ?? -1)|\(fromIATA)|\(toIATA)"
    }
}

nonisolated struct FlightyUnknownAirport: Identifiable, Hashable, Sendable {
    var id: String { iata }
    let iata: String
    let flightCount: Int
    let sampleRoute: String
}

nonisolated struct FlightyParsedLog: Sendable {
    let flights: [FlightyFlight]
    let canceledSkipped: Int
    let futureSkipped: Int
    let duplicatesSkipped: Int
}

nonisolated enum FlightyTransitPolicy: String, CaseIterable, Identifiable, Sendable {
    case skip
    case includeAsTransit

    var id: String { rawValue }
}

nonisolated enum FlightyImportGranularity: String, CaseIterable, Identifiable, Sendable {
    case allTrips
    case newCountriesOnly

    var id: String { rawValue }
}

nonisolated enum FlightySkipReason: Hashable, Sendable {
    case transit(minutes: Int?)
    case alreadyLogged
    case alreadyVisitedCountry
}

nonisolated struct FlightyStayItem: Identifiable, Hashable, Sendable {
    let id: UUID
    var countryCode: String
    var startDay: FlightyDay
    var endDay: FlightyDay
    var cities: [String]
    var customLocation: String?
    var purpose: VisitPurpose
    var userOverrodePurpose: Bool
    var notes: String
    let flights: [FlightyFlight]
    let isShortTransit: Bool
    let transitMinutes: Int?
    let isOpenJaw: Bool

    init(
        id: UUID,
        countryCode: String,
        startDay: FlightyDay,
        endDay: FlightyDay,
        cities: [String],
        customLocation: String?,
        purpose: VisitPurpose,
        userOverrodePurpose: Bool = false,
        notes: String,
        flights: [FlightyFlight],
        isShortTransit: Bool,
        transitMinutes: Int?,
        isOpenJaw: Bool
    ) {
        self.id = id
        self.countryCode = countryCode
        self.startDay = startDay
        self.endDay = endDay
        self.cities = cities
        self.customLocation = customLocation
        self.purpose = purpose
        self.userOverrodePurpose = userOverrodePurpose
        self.notes = notes
        self.flights = flights
        self.isShortTransit = isShortTransit
        self.transitMinutes = transitMinutes
        self.isOpenJaw = isOpenJaw
    }

    var locationText: String {
        if let customLocation { return customLocation }
        return cities.joined(separator: ", ")
    }

    var dayCount: Int {
        max(0, startDay.days(to: endDay)) + 1
    }

    var canSplitFlights: Bool {
        flights.count > 1
    }

    func effectivePurpose(transitPolicy: FlightyTransitPolicy) -> VisitPurpose {
        if isShortTransit && transitPolicy == .includeAsTransit && purpose == .leisure && !userOverrodePurpose {
            return .transit
        }
        return purpose
    }

    func toVisit(transitPolicy: FlightyTransitPolicy, calendar: Calendar = .current) -> Visit {
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let loc = locationText.trimmingCharacters(in: .whitespacesAndNewlines)
        return Visit(
            countryCode: countryCode,
            startDate: startDay.toDate(calendar: calendar),
            endDate: endDay.toDate(calendar: calendar),
            purpose: effectivePurpose(transitPolicy: transitPolicy),
            location: loc.isEmpty ? nil : loc,
            notes: trimmedNotes.isEmpty ? nil : trimmedNotes
        )
    }
}
