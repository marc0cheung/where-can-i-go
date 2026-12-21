import Foundation

// MARK: - Stay Reconstruction & Rules

/// Pre-indexed existing visits keyed by ISO3 country code so overlap checks are O(1) bucket lookup.
nonisolated struct ExistingVisitIndex: Sendable {
    struct DayRange: Sendable {
        let start: FlightyDay
        let end: FlightyDay
    }

    private let rangesByCountry: [String: [DayRange]]
    let visitedCountryCodes: Set<String>

    init(visits: [Visit], calendar: Calendar = .current) {
        var map: [String: [DayRange]] = [:]
        var codes = Set<String>()
        codes.reserveCapacity(visits.count)
        for visit in visits {
            codes.insert(visit.countryCode)
            guard let vStart = visit.startDate else { continue }
            let startDay = FlightyDay.from(vStart, calendar: calendar)
            let endDay = visit.endDate.map { FlightyDay.from($0, calendar: calendar) } ?? startDay
            map[visit.countryCode, default: []].append(DayRange(start: startDay, end: endDay))
        }
        self.rangesByCountry = map
        self.visitedCountryCodes = codes
    }

    func overlaps(_ stay: FlightyStayItem) -> Bool {
        guard let ranges = rangesByCountry[stay.countryCode] else { return false }
        return ranges.contains { stay.startDay <= $0.end && $0.start <= stay.endDay }
    }
}

nonisolated enum FlightyImportEngine {
    static let domesticSplitGapDays = 14
    static let maxInternationalDomesticGapDays = 60
    static let maxTransitMinutes = 24 * 60

    struct Analysis: Sendable {
        let stays: [FlightyStayItem]
        let unknownAirports: [FlightyUnknownAirport]
        let detectedPrimaryBase: String?
        let frequentCountryCodes: [String]
    }

    private static func visitPurpose(for flight: FlightyFlight) -> VisitPurpose? {
        flight.purposeRawValue.flatMap(VisitPurpose.init(rawValue:))
    }

    /// Approximate solar UTC offset in seconds from airport longitude when CSV timestamps lack explicit offsets.
    private static func approxOffsetSeconds(for iata: String, airports: [String: AirportInfo]) -> Int {
        guard let info = airports[iata] else { return 0 }
        let hours = max(-12.0, min(14.0, (info.longitude / 15.0).rounded()))
        return Int(hours) * 3_600
    }

    /// Chronologically orders flights by approximate UTC instant so westbound/dateline connections stay in order.
    private static func sortedChronologically(
        _ flights: [FlightyFlight],
        airports: [String: AirportInfo]
    ) -> [FlightyFlight] {
        guard flights.count > 1 else { return flights }
        return flights.enumerated().map { idx, flight -> (idx: Int, depEpoch: Int?, arrEpoch: Int?, flight: FlightyFlight) in
            let fromOffset = approxOffsetSeconds(for: flight.fromIATA, airports: airports)
            let toOffset = approxOffsetSeconds(for: flight.toIATA, airports: airports)
            return (
                idx,
                flight.departure.approxEpochSeconds(fallbackOffsetSeconds: fromOffset),
                flight.arrival.approxEpochSeconds(fallbackOffsetSeconds: toOffset),
                flight
            )
        }.sorted { lhs, rhs in
            if let l = lhs.depEpoch, let r = rhs.depEpoch, l != r { return l < r }
            if lhs.flight.departure != rhs.flight.departure { return lhs.flight.departure < rhs.flight.departure }
            if let l = lhs.arrEpoch, let r = rhs.arrEpoch, l != r { return l < r }
            return lhs.idx < rhs.idx
        }.map(\.flight)
    }

    static func analyze(
        flights: [FlightyFlight],
        airports: [String: AirportInfo],
        airportOverrides: [String: String] = [:]
    ) -> Analysis {
        let orderedFlights = sortedChronologically(flights, airports: airports)

        func resolve(_ iata: String) -> (countryCode: String, city: String?)? {
            if let info = airports[iata] {
                return (info.countryCode, info.city.isEmpty ? nil : info.city)
            }
            if let countryCode = airportOverrides[iata] {
                return (countryCode, nil)
            }
            return nil
        }

        // 1. Track unknown IATA codes and country frequencies.
        var unknownCounts: [String: (count: Int, sample: String)] = [:]
        var countryTouches: [String: Int] = [:]

        for flight in orderedFlights {
            if let from = resolve(flight.fromIATA) {
                countryTouches[from.countryCode, default: 0] += 1
            } else {
                let old = unknownCounts[flight.fromIATA]
                unknownCounts[flight.fromIATA] = ((old?.count ?? 0) + 1, old?.sample ?? flight.routeLabel)
            }

            if let to = resolve(flight.toIATA) {
                countryTouches[to.countryCode, default: 0] += 1
            } else {
                let old = unknownCounts[flight.toIATA]
                unknownCounts[flight.toIATA] = ((old?.count ?? 0) + 1, old?.sample ?? flight.routeLabel)
            }
        }

        let unknownAirports = unknownCounts
            .map { FlightyUnknownAirport(iata: $0.key, flightCount: $0.value.count, sampleRoute: $0.value.sample) }
            .sorted { lhs, rhs in
                if lhs.flightCount != rhs.flightCount { return lhs.flightCount > rhs.flightCount }
                return lhs.iata < rhs.iata
            }

        let frequentCountries = countryTouches
            .sorted { lhs, rhs in
                if lhs.value != rhs.value { return lhs.value > rhs.value }
                return lhs.key < rhs.key
            }
            .map(\.key)

        // 2. Reconstruct chronological stays across countries.
        struct ActiveStay {
            var countryCode: String
            var startDay: FlightyDay
            var endDay: FlightyDay
            var cities: [String]
            var entryFromCountry: String?
            var entryTime: FlightyLocalTime?
            var entryAirportIATA: String?
            var domesticOriginIATA: String?
            var domesticLegCount: Int
            var flights: [FlightyFlight]
            var explicitPurposes: [VisitPurpose]
            var openJaw: Bool

            mutating func addCity(_ city: String?) {
                guard let city, !city.isEmpty, !cities.contains(city) else { return }
                cities.append(city)
            }

            mutating func addPurpose(_ purpose: VisitPurpose?) {
                if let purpose { explicitPurposes.append(purpose) }
            }
        }

        var completed: [FlightyStayItem] = []
        var active: ActiveStay?

        func finalizeActive(
            endDay: FlightyDay? = nil,
            exitToCountry: String? = nil,
            exitTime: FlightyLocalTime? = nil,
            exitAirportIATA: String? = nil,
            markOpenJaw: Bool = false
        ) {
            guard var current = active else { return }
            active = nil
            if let endDay, endDay >= current.startDay {
                current.endDay = endDay
            }
            if markOpenJaw {
                current.openJaw = true
            }

            var isTransit = false
            var layoverMinutes: Int?
            if let entryCountry = current.entryFromCountry,
               let exitCountry = exitToCountry,
               entryCountry != exitCountry,
               current.domesticLegCount == 0,
               let entryTime = current.entryTime,
               let exitTime {
                let entryOffset = current.entryAirportIATA.map { approxOffsetSeconds(for: $0, airports: airports) }
                let exitOffset = exitAirportIATA.map { approxOffsetSeconds(for: $0, airports: airports) }
                if let mins = entryTime.minutes(to: exitTime, fromOffsetSeconds: entryOffset, toOffsetSeconds: exitOffset),
                   mins >= 0, mins < maxTransitMinutes {
                    isTransit = true
                    layoverMinutes = mins
                }
            }

            let resolvedPurpose = current.explicitPurposes.first ?? .leisure
            completed.append(FlightyStayItem(
                id: UUID(),
                countryCode: current.countryCode,
                startDay: current.startDay,
                endDay: current.endDay,
                cities: current.cities,
                customLocation: nil,
                purpose: resolvedPurpose,
                notes: "",
                flights: current.flights,
                isShortTransit: isTransit,
                transitMinutes: layoverMinutes,
                isOpenJaw: current.openJaw
            ))
        }

        for flight in orderedFlights {
            let resolvedFrom = resolve(flight.fromIATA)
            let resolvedTo = resolve(flight.toIATA)

            switch (resolvedFrom, resolvedTo) {
            case let (from?, to?) where from.countryCode == to.countryCode:
                if let existing = active, existing.countryCode == from.countryCode {
                    let gap = existing.endDay.days(to: flight.departure.day)
                    let maxAllowedGap = existing.entryFromCountry != nil ? maxInternationalDomesticGapDays : domesticSplitGapDays
                    if gap <= maxAllowedGap {
                        active?.endDay = max(existing.endDay, flight.arrival.day)
                        active?.domesticLegCount += 1
                        active?.flights.append(flight)
                        active?.addCity(from.city)
                        active?.addCity(to.city)
                        active?.addPurpose(visitPurpose(for: flight))
                        if existing.entryFromCountry == nil,
                           let origin = existing.domesticOriginIATA,
                           flight.toIATA == origin {
                            finalizeActive()
                        }
                        continue
                    } else {
                        finalizeActive(markOpenJaw: existing.entryFromCountry != nil)
                    }
                } else if let existing = active {
                    finalizeActive(markOpenJaw: existing.entryFromCountry != nil)
                }

                var fresh = ActiveStay(
                    countryCode: from.countryCode,
                    startDay: flight.departure.day,
                    endDay: max(flight.departure.day, flight.arrival.day),
                    cities: [],
                    entryFromCountry: nil,
                    entryTime: flight.departure,
                    entryAirportIATA: flight.fromIATA,
                    domesticOriginIATA: flight.fromIATA,
                    domesticLegCount: 1,
                    flights: [flight],
                    explicitPurposes: [],
                    openJaw: false
                )
                fresh.addCity(from.city)
                fresh.addCity(to.city)
                fresh.addPurpose(visitPurpose(for: flight))
                active = fresh

            case let (from?, to?):
                if let existing = active {
                    if existing.countryCode == from.countryCode {
                        active?.addCity(from.city)
                        active?.addPurpose(visitPurpose(for: flight))
                        active?.flights.append(flight)
                        finalizeActive(
                            endDay: flight.departure.day,
                            exitToCountry: to.countryCode,
                            exitTime: flight.departure,
                            exitAirportIATA: flight.fromIATA
                        )
                    } else {
                        let hadForeignArrival = existing.entryFromCountry != nil
                        finalizeActive(markOpenJaw: hadForeignArrival)
                        completed.append(FlightyStayItem(
                            id: UUID(),
                            countryCode: from.countryCode,
                            startDay: flight.departure.day,
                            endDay: flight.departure.day,
                            cities: from.city.map { [$0] } ?? [],
                            customLocation: nil,
                            purpose: visitPurpose(for: flight) ?? .leisure,
                            notes: "",
                            flights: [flight],
                            isShortTransit: false,
                            transitMinutes: nil,
                            isOpenJaw: hadForeignArrival
                        ))
                    }
                } else {
                    completed.append(FlightyStayItem(
                        id: UUID(),
                        countryCode: from.countryCode,
                        startDay: flight.departure.day,
                        endDay: flight.departure.day,
                        cities: from.city.map { [$0] } ?? [],
                        customLocation: nil,
                        purpose: visitPurpose(for: flight) ?? .leisure,
                        notes: "",
                        flights: [flight],
                        isShortTransit: false,
                        transitMinutes: nil,
                        isOpenJaw: false
                    ))
                }

                var destinationStay = ActiveStay(
                    countryCode: to.countryCode,
                    startDay: flight.arrival.day,
                    endDay: flight.arrival.day,
                    cities: [],
                    entryFromCountry: from.countryCode,
                    entryTime: flight.arrival,
                    entryAirportIATA: flight.toIATA,
                    domesticOriginIATA: nil,
                    domesticLegCount: 0,
                    flights: [flight],
                    explicitPurposes: [],
                    openJaw: false
                )
                destinationStay.addCity(to.city)
                destinationStay.addPurpose(visitPurpose(for: flight))
                active = destinationStay

            case let (from?, nil):
                if let existing = active, existing.countryCode == from.countryCode {
                    active?.addCity(from.city)
                    active?.addPurpose(visitPurpose(for: flight))
                    active?.flights.append(flight)
                    finalizeActive(endDay: flight.departure.day, exitTime: flight.departure, exitAirportIATA: flight.fromIATA)
                } else {
                    finalizeActive(markOpenJaw: active?.entryFromCountry != nil)
                    completed.append(FlightyStayItem(
                        id: UUID(),
                        countryCode: from.countryCode,
                        startDay: flight.departure.day,
                        endDay: flight.departure.day,
                        cities: from.city.map { [$0] } ?? [],
                        customLocation: nil,
                        purpose: visitPurpose(for: flight) ?? .leisure,
                        notes: "",
                        flights: [flight],
                        isShortTransit: false,
                        transitMinutes: nil,
                        isOpenJaw: false
                    ))
                }

            case let (nil, to?):
                finalizeActive(markOpenJaw: active?.entryFromCountry != nil)
                var destinationStay = ActiveStay(
                    countryCode: to.countryCode,
                    startDay: flight.arrival.day,
                    endDay: flight.arrival.day,
                    cities: [],
                    entryFromCountry: nil,
                    entryTime: flight.arrival,
                    entryAirportIATA: flight.toIATA,
                    domesticOriginIATA: nil,
                    domesticLegCount: 0,
                    flights: [flight],
                    explicitPurposes: [],
                    openJaw: false
                )
                destinationStay.addCity(to.city)
                destinationStay.addPurpose(visitPurpose(for: flight))
                active = destinationStay

            case (nil, nil):
                break
            }
        }

        finalizeActive()

        return Analysis(
            stays: completed,
            unknownAirports: unknownAirports,
            detectedPrimaryBase: frequentCountries.first,
            frequentCountryCodes: Array(frequentCountries.prefix(5))
        )
    }

    /// Checks whether an imported stay overlaps an existing logged visit for the same country.
    static func matchesExistingVisit(
        _ stay: FlightyStayItem,
        existingVisits: [Visit],
        calendar: Calendar = .current
    ) -> Bool {
        ExistingVisitIndex(visits: existingVisits, calendar: calendar).overlaps(stay)
    }

    /// Splits a multi-flight stay into one stay per flight relevant to that country.
    static func split(_ stay: FlightyStayItem, airports: [String: AirportInfo], overrides: [String: String]) -> [FlightyStayItem] {
        func city(for iata: String, matching country: String) -> String? {
            if let info = airports[iata], info.countryCode == country, !info.city.isEmpty {
                return info.city
            }
            return nil
        }

        let parts = stay.flights.map { flight -> FlightyStayItem in
            let fromCountry = airports[flight.fromIATA]?.countryCode ?? overrides[flight.fromIATA]
            let toCountry = airports[flight.toIATA]?.countryCode ?? overrides[flight.toIATA]
            let dayStart = toCountry == stay.countryCode && fromCountry != stay.countryCode
                ? flight.arrival.day
                : flight.departure.day
            let dayEnd = fromCountry == stay.countryCode && toCountry != stay.countryCode
                ? flight.departure.day
                : max(dayStart, flight.arrival.day)
            var cities: [String] = []
            if let c1 = city(for: flight.fromIATA, matching: stay.countryCode) { cities.append(c1) }
            if let c2 = city(for: flight.toIATA, matching: stay.countryCode), !cities.contains(c2) { cities.append(c2) }

            return FlightyStayItem(
                id: UUID(),
                countryCode: stay.countryCode,
                startDay: dayStart,
                endDay: dayEnd,
                cities: cities,
                customLocation: nil,
                purpose: visitPurpose(for: flight) ?? stay.purpose,
                userOverrodePurpose: stay.userOverrodePurpose,
                notes: stay.notes,
                flights: [flight],
                isShortTransit: false,
                transitMinutes: nil,
                isOpenJaw: false
            )
        }
        return parts.isEmpty ? [stay] : parts
    }

    /// Merges two stays of the same country into one continuous stay.
    static func merge(_ first: FlightyStayItem, _ second: FlightyStayItem) -> FlightyStayItem {
        guard first.countryCode == second.countryCode else {
            return first
        }
        let ordered = first.startDay <= second.startDay ? (first, second) : (second, first)
        var combinedCities = ordered.0.cities
        for city in ordered.1.cities where !combinedCities.contains(city) {
            combinedCities.append(city)
        }
        var combinedFlights = ordered.0.flights
        for flight in ordered.1.flights where !combinedFlights.contains(flight) {
            combinedFlights.append(flight)
        }
        combinedFlights.sort { lhs, rhs in
            if lhs.departure != rhs.departure { return lhs.departure < rhs.departure }
            return lhs.arrival < rhs.arrival
        }
        let customLoc: String?
        if ordered.0.customLocation != nil || ordered.1.customLocation != nil {
            let parts = [ordered.0.locationText, ordered.1.locationText]
                .flatMap { $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } }
                .filter { !$0.isEmpty }
            var unique: [String] = []
            for p in parts where !unique.contains(p) { unique.append(p) }
            customLoc = unique.joined(separator: ", ")
        } else {
            customLoc = nil
        }
        let mergedNotes = [ordered.0.notes, ordered.1.notes]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        let mergedPurpose = ordered.0.purpose != .leisure ? ordered.0.purpose : ordered.1.purpose
        let mergedOverride = ordered.0.userOverrodePurpose || ordered.1.userOverrodePurpose

        return FlightyStayItem(
            id: UUID(),
            countryCode: ordered.0.countryCode,
            startDay: min(ordered.0.startDay, ordered.1.startDay),
            endDay: max(ordered.0.endDay, ordered.1.endDay),
            cities: combinedCities,
            customLocation: customLoc,
            purpose: mergedPurpose,
            userOverrodePurpose: mergedOverride,
            notes: mergedNotes,
            flights: combinedFlights,
            isShortTransit: false,
            transitMinutes: nil,
            isOpenJaw: false
        )
    }
}
