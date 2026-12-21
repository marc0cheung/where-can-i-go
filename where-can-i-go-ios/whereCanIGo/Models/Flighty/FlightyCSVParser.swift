import Foundation

// MARK: - CSV Parsing

nonisolated enum FlightyCSV {
    static let maxFileByteCount = 16 * 1024 * 1024

    @concurrent
    static func readLog(from url: URL, referenceDate: Date = Date()) async throws -> FlightyParsedLog {
        let data: Data
        do {
            data = try await CoordinatedFileReader.readData(from: url, maxBytes: maxFileByteCount)
        } catch CoordinatedFileReader.ReadError.fileTooLarge {
            throw FlightyImportError.fileTooLarge
        } catch CoordinatedFileReader.ReadError.notRegularFile,
                CoordinatedFileReader.ReadError.fileSizeUnavailable {
            throw CocoaError(.fileReadCorruptFile)
        }
        try Task.checkCancellation()
        guard let text = String(data: data, encoding: .utf8)
                ?? String(data: data, encoding: .utf16) else {
            throw FlightyImportError.invalidEncoding
        }
        let today = FlightyDay.from(referenceDate)
        try Task.checkCancellation()
        return try parse(text, today: today)
    }

    static func parse(_ csvText: String, today: FlightyDay) throws -> FlightyParsedLog {
        let rows = parseRFC4180(csvText)
        guard let headerRowIndex = rows.firstIndex(where: { row in
            row.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        }) else {
            throw FlightyImportError.notAFlightyCSV
        }

        let headers = rows[headerRowIndex].enumerated().reduce(into: [String: Int]()) { dict, pair in
            let normalized = pair.element
                .replacingOccurrences(of: "\u{FEFF}", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            if !normalized.isEmpty, dict[normalized] == nil {
                dict[normalized] = pair.offset
            }
        }

        guard let fromCol = headers["from"],
              let toCol = headers["to"],
              headers["date"] != nil
                || headers["gate departure (scheduled)"] != nil
                || headers["gate departure (actual)"] != nil else {
            throw FlightyImportError.notAFlightyCSV
        }

        let dateCol = headers["date"]
        let airlineCol = headers["airline"]
        let flightCol = headers["flight"]
        let canceledCol = headers["canceled"] ?? headers["cancelled"]
        let reasonCol = headers["flight reason"] ?? headers["reason"]

        let depActualCols = [headers["gate departure (actual)"], headers["take off (actual)"]].compactMap { $0 }
        let depSchedCols = [headers["gate departure (scheduled)"], headers["take off (scheduled)"]].compactMap { $0 }
        let arrActualCols = [headers["gate arrival (actual)"], headers["landing (actual)"]].compactMap { $0 }
        let arrSchedCols = [headers["gate arrival (scheduled)"], headers["landing (scheduled)"]].compactMap { $0 }

        func field(_ row: [String], _ col: Int?) -> String {
            guard let col, col < row.count else { return "" }
            return row[col].trimmingCharacters(in: .whitespacesAndNewlines)
        }

        struct IndexedCandidate {
            let rowOrder: Int
            let flight: FlightyFlight
            let completeness: Int
        }

        var rawCandidates: [IndexedCandidate] = []
        rawCandidates.reserveCapacity(max(0, rows.count - headerRowIndex - 1))
        var canceledSkipped = 0
        var futureSkipped = 0

        for (offset, row) in rows.dropFirst(headerRowIndex + 1).enumerated() {
            if row.allSatisfy({ $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                continue
            }

            let canceledText = field(row, canceledCol).lowercased()
            if canceledText == "true" || canceledText == "1" || canceledText == "yes" {
                canceledSkipped += 1
                continue
            }

            let fromIATA = field(row, fromCol).uppercased()
            let toIATA = field(row, toCol).uppercased()
            guard ISO3Code.isValid(fromIATA), ISO3Code.isValid(toIATA), fromIATA != toIATA else {
                continue
            }

            let depActual = depActualCols.lazy.compactMap { parseLocalTimestamp(field(row, $0)) }.first
            let depSched = depSchedCols.lazy.compactMap { parseLocalTimestamp(field(row, $0)) }.first
            let fallbackDay = dateCol.flatMap { parseDateOnly(field(row, $0)) }

            guard let departure = depActual ?? depSched ?? fallbackDay.map({ FlightyLocalTime(day: $0, hour: nil, minute: nil) }) else {
                continue
            }

            let arrActual = arrActualCols.lazy.compactMap { parseLocalTimestamp(field(row, $0)) }.first
            let arrSched = arrSchedCols.lazy.compactMap { parseLocalTimestamp(field(row, $0)) }.first
            let hasActualFlightTime = depActual != nil || arrActual != nil

            if !hasActualFlightTime && departure.day > today {
                futureSkipped += 1
                continue
            }

            var arrival = arrActual ?? arrSched ?? FlightyLocalTime(day: departure.day, hour: nil, minute: nil)
            if arrival.day < departure.day && arrival.day.days(to: departure.day) > 2 {
                arrival = FlightyLocalTime(day: departure.day, hour: arrival.hour, minute: arrival.minute, utcOffsetSeconds: arrival.utcOffsetSeconds)
            }

            let airline = nonEmpty(field(row, airlineCol))
            let flightNumber = nonEmpty(field(row, flightCol))
            let purposeRaw = parseReasonRawValue(field(row, reasonCol))
            let completeness = (depActual != nil ? 4 : 0)
                + (arrActual != nil ? 4 : 0)
                + (departure.hasClockTime ? 2 : 0)
                + (arrival.hasClockTime ? 2 : 0)
                + (purposeRaw != nil ? 1 : 0)

            rawCandidates.append(IndexedCandidate(
                rowOrder: offset,
                flight: FlightyFlight(
                    id: UUID(),
                    fromIATA: fromIATA,
                    toIATA: toIATA,
                    airline: airline,
                    flightNumber: flightNumber,
                    departure: departure,
                    arrival: arrival,
                    purposeRawValue: purposeRaw
                ),
                completeness: completeness
            ))
        }

        let sorted = rawCandidates.sorted { lhs, rhs in
            if lhs.flight.departure != rhs.flight.departure {
                return lhs.flight.departure < rhs.flight.departure
            }
            if lhs.flight.arrival != rhs.flight.arrival {
                return lhs.flight.arrival < rhs.flight.arrival
            }
            return lhs.rowOrder < rhs.rowOrder
        }

        // O(n) route-bucketed deduplication with midnight-straddling ±30 minute window.
        var deduped: [IndexedCandidate] = []
        deduped.reserveCapacity(sorted.count)
        var routeBuckets: [String: [Int]] = [:]
        var duplicatesSkipped = 0

        for candidate in sorted {
            let routeKey = "\(candidate.flight.fromIATA)>\(candidate.flight.toIATA)"
            var matchedIndex: Int?
            if let indices = routeBuckets[routeKey] {
                for idx in indices.reversed() {
                    let existing = deduped[idx]
                    let dayDiff = abs(existing.flight.departure.day.days(to: candidate.flight.departure.day))
                    if dayDiff > 1 { break }
                    if areLikelySameDeparture(existing.flight, candidate.flight) {
                        matchedIndex = idx
                        break
                    }
                }
            }

            if let matchIndex = matchedIndex {
                duplicatesSkipped += 1
                if candidate.completeness > deduped[matchIndex].completeness {
                    deduped[matchIndex] = candidate
                }
            } else {
                routeBuckets[routeKey, default: []].append(deduped.count)
                deduped.append(candidate)
            }
        }

        guard !deduped.isEmpty else {
            throw FlightyImportError.noCompletedFlights
        }

        return FlightyParsedLog(
            flights: deduped.map(\.flight),
            canceledSkipped: canceledSkipped,
            futureSkipped: futureSkipped,
            duplicatesSkipped: duplicatesSkipped
        )
    }

    private static func areLikelySameDeparture(_ a: FlightyFlight, _ b: FlightyFlight) -> Bool {
        // When both flights have clock times, match within ±30 min (handles midnight straddling too).
        if a.departure.hasClockTime && b.departure.hasClockTime,
           let diff = a.departure.minutes(to: b.departure) {
            return abs(diff) <= 30
        }
        // Without clock times, only deduplicate if they share the exact same day AND flight number (or both lack flight number).
        guard a.departure.day == b.departure.day else { return false }
        if let f1 = a.flightNumber?.uppercased(), let f2 = b.flightNumber?.uppercased() {
            return f1 == f2
        }
        return a.flightNumber == nil && b.flightNumber == nil
    }

    private static func nonEmpty(_ text: String) -> String? {
        text.isEmpty ? nil : text
    }

    private static func parseReasonRawValue(_ text: String) -> String? {
        switch text.lowercased() {
        case "business", "work": return "business"
        case "leisure", "personal", "vacation", "holiday": return "leisure"
        case "family": return "family"
        case "study", "school", "education": return "study"
        case "transit", "connection": return "transit"
        case "": return nil
        default: return "other"
        }
    }

    /// Parses ISO-like airport-local timestamps such as `2024-01-12T04:34`, `2024-01-12 4:34`,
    /// or `2024-01-12T04:34:00+08:00` (preserving UTC offset when present).
    static func parseLocalTimestamp(_ text: String) -> FlightyLocalTime? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let bytes = Array(trimmed.utf8)
        guard bytes.count >= 10 else { return nil }
        let sep = bytes[4]
        guard (sep == UInt8(ascii: "-") || sep == UInt8(ascii: "/")),
              bytes[7] == sep else {
            return nil
        }
        guard let year = parseDigits(bytes, 0..<4),
              let month = parseDigits(bytes, 5..<7),
              let day = parseDigits(bytes, 8..<10),
              isValidDay(year: year, month: month, day: day) else {
            return nil
        }
        let localDay = FlightyDay(year: year, month: month, day: day)
        guard bytes.count > 10 else {
            return FlightyLocalTime(day: localDay, hour: nil, minute: nil)
        }
        let timeSep = bytes[10]
        guard timeSep == UInt8(ascii: "T") || timeSep == UInt8(ascii: "t") || timeSep == UInt8(ascii: " ") else {
            return nil
        }

        // Parse 1- or 2-digit hour followed by ':' and 2-digit minute.
        var idx = 11
        guard idx < bytes.count else { return nil }
        var hour = 0
        var hourDigits = 0
        while idx < bytes.count, bytes[idx] >= UInt8(ascii: "0"), bytes[idx] <= UInt8(ascii: "9"), hourDigits < 2 {
            hour = hour * 10 + Int(bytes[idx] - UInt8(ascii: "0"))
            hourDigits += 1
            idx += 1
        }
        guard hourDigits >= 1, idx < bytes.count, bytes[idx] == UInt8(ascii: ":") else {
            return nil
        }
        idx += 1
        guard idx + 1 < bytes.count, let minute = parseDigits(bytes, idx..<(idx + 2)) else {
            return nil
        }
        guard (0...23).contains(hour), (0...59).contains(minute) else {
            return nil
        }
        idx += 2

        // Optional seconds and fractional seconds
        if idx < bytes.count, bytes[idx] == UInt8(ascii: ":") {
            idx += 1
            guard idx + 1 < bytes.count, let sec = parseDigits(bytes, idx..<(idx + 2)), (0...59).contains(sec) else {
                return nil
            }
            idx += 2
            if idx < bytes.count, bytes[idx] == UInt8(ascii: ".") {
                idx += 1
                while idx < bytes.count, bytes[idx] >= UInt8(ascii: "0"), bytes[idx] <= UInt8(ascii: "9") {
                    idx += 1
                }
            }
        }

        // Optional timezone offset (`Z`, `+08:00`, `-0500`, `+08`)
        var offsetSeconds: Int?
        if idx < bytes.count {
            let tzByte = bytes[idx]
            if tzByte == UInt8(ascii: "Z") || tzByte == UInt8(ascii: "z") {
                offsetSeconds = 0
            } else if tzByte == UInt8(ascii: "+") || tzByte == UInt8(ascii: "-") {
                let sign = tzByte == UInt8(ascii: "+") ? 1 : -1
                idx += 1
                if idx + 1 < bytes.count, let oh = parseDigits(bytes, idx..<(idx + 2)), oh <= 18 {
                    idx += 2
                    var om = 0
                    if idx < bytes.count, bytes[idx] == UInt8(ascii: ":") { idx += 1 }
                    if idx + 1 < bytes.count, let m = parseDigits(bytes, idx..<(idx + 2)), m <= 59 {
                        om = m
                    }
                    offsetSeconds = sign * (oh * 3600 + om * 60)
                }
            }
        }

        return FlightyLocalTime(day: localDay, hour: hour, minute: minute, utcOffsetSeconds: offsetSeconds)
    }

    /// Parses standalone date strings (`2024-04-05`, Excel `7/28/19`, `7/28/2019 14:30`, `2024/4/5`).
    static func parseDateOnly(_ text: String) -> FlightyDay? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let ts = parseLocalTimestamp(trimmed) {
            return ts.day
        }
        // Strip optional trailing time portion (e.g. "7/28/19 14:30").
        let datePart = trimmed.split(whereSeparator: { $0 == " " || $0 == "T" || $0 == "t" }).first.map(String.init) ?? trimmed
        let separator: Character? = datePart.contains("/") ? "/" : (datePart.contains("-") ? "-" : (datePart.contains(".") ? "." : nil))
        guard let separator else { return nil }
        let parts = datePart.split(separator: separator).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 3,
              let p0 = Int(parts[0]), let p1 = Int(parts[1]), let p2 = Int(parts[2]) else {
            return nil
        }
        let year: Int
        let month: Int
        let day: Int
        if parts[0].count == 4 {
            year = p0; month = p1; day = p2
        } else {
            year = p2 < 100 ? (p2 < 70 ? 2000 + p2 : 1900 + p2) : p2
            if separator == "." || p0 > 12 {
                day = p0; month = p1
            } else {
                month = p0; day = p1
            }
        }
        guard isValidDay(year: year, month: month, day: day) else { return nil }
        return FlightyDay(year: year, month: month, day: day)
    }

    private static func parseDigits(_ bytes: [UInt8], _ range: Range<Int>) -> Int? {
        var value = 0
        for index in range {
            let b = bytes[index]
            guard b >= UInt8(ascii: "0"), b <= UInt8(ascii: "9") else { return nil }
            value = value * 10 + Int(b - UInt8(ascii: "0"))
        }
        return value
    }

    private static func isValidDay(year: Int, month: Int, day: Int) -> Bool {
        guard (1900...2100).contains(year), (1...12).contains(month), (1...31).contains(day) else {
            return false
        }
        let cal = CalendarDay.gregorianUTC
        let comps = DateComponents(year: year, month: month, day: day)
        guard let date = cal.date(from: comps) else { return false }
        return cal.component(.month, from: date) == month && cal.component(.day, from: date) == day
    }

    /// Minimal RFC 4180 parser supporting quoted fields, escaped quotes, leading whitespace before quotes,
    /// embedded line breaks, and pre-reserved buffers.
    static func parseRFC4180(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        rows.reserveCapacity(max(16, text.utf8.count / 120))
        var currentRow: [String] = []
        currentRow.reserveCapacity(24)
        var currentField = String()
        currentField.reserveCapacity(32)
        var inQuotes = false
        var iterator = text.unicodeScalars.makeIterator()
        var pendingScalar: UnicodeScalar?

        func nextScalar() -> UnicodeScalar? {
            if let s = pendingScalar {
                pendingScalar = nil
                return s
            }
            return iterator.next()
        }

        while let scalar = nextScalar() {
            if inQuotes {
                if scalar == "\"" {
                    if let peek = nextScalar() {
                        if peek == "\"" {
                            currentField.unicodeScalars.append("\"")
                        } else {
                            inQuotes = false
                            pendingScalar = peek
                        }
                    } else {
                        inQuotes = false
                    }
                } else {
                    currentField.unicodeScalars.append(scalar)
                }
            } else {
                switch scalar {
                case "\"":
                    // Allow whitespace-only prefix before opening quote (e.g. `, "Tokyo, Japan"`).
                    if currentField.isEmpty || currentField.unicodeScalars.allSatisfy({ $0 == " " || $0 == "\t" }) {
                        currentField.removeAll(keepingCapacity: true)
                        inQuotes = true
                    } else {
                        currentField.unicodeScalars.append(scalar)
                    }
                case ",":
                    currentRow.append(currentField)
                    currentField.removeAll(keepingCapacity: true)
                case "\r":
                    if let peek = nextScalar(), peek != "\n" {
                        pendingScalar = peek
                    }
                    currentRow.append(currentField)
                    rows.append(currentRow)
                    currentRow.removeAll(keepingCapacity: true)
                    currentField.removeAll(keepingCapacity: true)
                case "\n":
                    currentRow.append(currentField)
                    rows.append(currentRow)
                    currentRow.removeAll(keepingCapacity: true)
                    currentField.removeAll(keepingCapacity: true)
                default:
                    currentField.unicodeScalars.append(scalar)
                }
            }
        }

        if !currentField.isEmpty || !currentRow.isEmpty {
            currentRow.append(currentField)
            rows.append(currentRow)
        }
        return rows
    }
}
