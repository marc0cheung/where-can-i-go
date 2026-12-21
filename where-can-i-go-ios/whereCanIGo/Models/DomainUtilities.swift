import CryptoKit
import Foundation
import OSLog

/// Shared ISO 3166-1 alpha-3 validation and normalization.
nonisolated enum ISO3Code {
    static func isValid(_ code: String) -> Bool {
        code.count == 3 && code.allSatisfy { $0.isASCII && $0.isUppercase }
    }

    static func normalized(_ code: String) -> String? {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard trimmed.count == 3, trimmed.allSatisfy({ $0.isASCII && $0.isLetter }) else {
            return nil
        }
        return trimmed
    }
}

/// Inclusive calendar-day count shared by visits, planned trips, travel cards, and Flighty stays.
/// Returns `nil` if `end` is earlier than `start`.
nonisolated enum InclusiveDayCount {
    static func days(from start: Date, to end: Date, calendar: Calendar = .current) -> Int? {
        let startDay = calendar.startOfDay(for: start)
        let endDay = calendar.startOfDay(for: end)
        guard endDay >= startDay else { return nil }
        guard let diff = calendar.dateComponents([.day], from: startDay, to: endDay).day, diff >= 0 else {
            return nil
        }
        return diff + 1
    }
}

/// Validates a single path component filename against traversal, separators, colons, leading dots, and control chars.
nonisolated enum SafeFileName {
    static func isValid(_ fileName: String, allowLeadingDot: Bool = false) -> Bool {
        guard !fileName.isEmpty,
              fileName.utf8.count <= 255,
              fileName != ".",
              fileName != "..",
              !fileName.contains("/"),
              !fileName.contains("\\"),
              !fileName.contains(":"),
              fileName == (fileName as NSString).lastPathComponent,
              fileName.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) })
        else {
            return false
        }
        if !allowLeadingDot && fileName.hasPrefix(".") {
            return false
        }
        return true
    }

    static func sanitizedExtension(_ raw: String) -> String? {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard !cleaned.isEmpty,
              cleaned.count <= 16,
              cleaned.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) })
        else {
            return nil
        }
        return cleaned
    }
}

/// Lowercase hex SHA-256 helper shared across travel cards and backups.
nonisolated enum CryptoHex {
    static func sha256Hex(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

/// Lightweight magic-byte checks to prevent arbitrary payloads disguised by file extension.
nonisolated enum MediaMagicBytes {
    static func matchesExtension(_ ext: String, data: Data) -> Bool {
        guard data.count >= 4 else { return false }
        let bytes = Array(data.prefix(16))
        switch ext.lowercased() {
        case "jpg", "jpeg":
            return bytes.count >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF
        case "png":
            return bytes.count >= 8
                && bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47
                && bytes[4] == 0x0D && bytes[5] == 0x0A && bytes[6] == 0x1A && bytes[7] == 0x0A
        case "gif":
            return bytes.count >= 6
                && bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46 && bytes[3] == 0x38
                && (bytes[4] == 0x37 || bytes[4] == 0x39) && bytes[5] == 0x61
        case "heic", "heif", "avif":
            // ISO BMFF box: bytes 4..7 == "ftyp"
            return bytes.count >= 12
                && bytes[4] == 0x66 && bytes[5] == 0x74 && bytes[6] == 0x79 && bytes[7] == 0x70
        case "webp":
            // RIFF....WEBP
            return bytes.count >= 12
                && bytes[0] == 0x52 && bytes[1] == 0x49 && bytes[2] == 0x46 && bytes[3] == 0x46
                && bytes[8] == 0x57 && bytes[9] == 0x45 && bytes[10] == 0x42 && bytes[11] == 0x50
        case "tif", "tiff":
            return (bytes[0] == 0x49 && bytes[1] == 0x49 && bytes[2] == 0x2A && bytes[3] == 0x00)
                || (bytes[0] == 0x4D && bytes[1] == 0x4D && bytes[2] == 0x00 && bytes[3] == 0x2A)
        case "pdf":
            return bytes.count >= 5
                && bytes[0] == 0x25 && bytes[1] == 0x50 && bytes[2] == 0x44 && bytes[3] == 0x46 && bytes[4] == 0x2D
        default:
            return false
        }
    }
}

/// Timezone-independent calendar day formatting/parsing (`yyyy-MM-dd`).
/// Uses a cached Gregorian calendar in the current time zone for fast, allocation-free day arithmetic.
nonisolated enum CalendarDay {
    static let gregorianUTC: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return cal
    }()

    static func string(from date: Date, timeZone: TimeZone = .autoupdatingCurrent) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 1970, c.month ?? 1, c.day ?? 1)
    }

    static func parse(_ string: String, timeZone: TimeZone = .autoupdatingCurrent) -> Date? {
        let bytes = Array(string.utf8)
        guard bytes.count == 10, bytes[4] == UInt8(ascii: "-"), bytes[7] == UInt8(ascii: "-") else {
            return nil
        }
        guard let year = parseDigits(bytes, 0..<4),
              let month = parseDigits(bytes, 5..<7),
              let day = parseDigits(bytes, 8..<10),
              year >= 1, month >= 1, month <= 12, day >= 1, day <= 31
        else {
            return nil
        }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        var comps = DateComponents()
        comps.calendar = cal
        comps.timeZone = timeZone
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = 0
        comps.minute = 0
        comps.second = 0
        guard let date = cal.date(from: comps) else { return nil }
        let check = cal.dateComponents([.year, .month, .day], from: date)
        guard check.year == year, check.month == month, check.day == day else { return nil }
        return date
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
}

/// Backward-compatible coding helpers for local `app_data.json` calendar-day fields.
/// New writes always store `"yyyy-MM-dd"` so dates never shift when traveling across time zones.
/// Reads accept `"yyyy-MM-dd"` first, then fall back to ISO-8601 timestamps from older `app_data.json` files.
nonisolated enum CalendarDayCoding {
    static func encode<K: CodingKey>(_ date: Date, forKey key: K, in container: inout KeyedEncodingContainer<K>) throws {
        try container.encode(CalendarDay.string(from: date), forKey: key)
    }

    static func encodeIfPresent<K: CodingKey>(_ date: Date?, forKey key: K, in container: inout KeyedEncodingContainer<K>) throws {
        if let date {
            try container.encode(CalendarDay.string(from: date), forKey: key)
        }
    }

    static func decode<K: CodingKey>(forKey key: K, in container: KeyedDecodingContainer<K>) throws -> Date {
        if let raw = try? container.decode(String.self, forKey: key) {
            if let day = CalendarDay.parse(raw) {
                return day
            }
            if let instant = parseISO8601(raw) {
                return Calendar.current.startOfDay(for: instant)
            }
            throw DecodingError.dataCorruptedError(
                forKey: key,
                in: container,
                debugDescription: "Invalid calendar day string: \(raw)"
            )
        }
        let date = try container.decode(Date.self, forKey: key)
        return Calendar.current.startOfDay(for: date)
    }

    static func decodeIfPresent<K: CodingKey>(forKey key: K, in container: KeyedDecodingContainer<K>) throws -> Date? {
        guard container.contains(key), !(try container.decodeNil(forKey: key)) else {
            return nil
        }
        return try decode(forKey: key, in: container)
    }

    private static func parseISO8601(_ string: String) -> Date? {
        let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        if let date = try? fractional.parse(string) { return date }
        let whole = Date.ISO8601FormatStyle(includingFractionalSeconds: false)
        return try? whole.parse(string)
    }
}

/// Sanitizes untrusted display strings (travel cards, backups) by stripping control chars and bidi override chars.
nonisolated enum TextSanitizer {
    private static let bidiControlScalars: Set<UInt32> = [
        0x200E, 0x200F,
        0x202A, 0x202B, 0x202C, 0x202D, 0x202E,
        0x2066, 0x2067, 0x2068, 0x2069
    ]

    static func containsForbiddenControl(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            CharacterSet.controlCharacters.contains(scalar) || bidiControlScalars.contains(scalar.value)
        }
    }

    static func strippingControls(_ text: String) -> String {
        let filtered = text.unicodeScalars.filter { scalar in
            !CharacterSet.controlCharacters.contains(scalar) && !bidiControlScalars.contains(scalar.value)
        }
        return String(String.UnicodeScalarView(filtered))
    }
}

/// Thread-safe, cancellation-safe, iCloud-coordinated file reader for security-scoped imports.
nonisolated enum CoordinatedFileReader {
    enum ReadError: Error {
        case notRegularFile
        case fileSizeUnavailable
        case fileTooLarge(maxBytes: Int)
        case coordinationFailed(Error)
    }

    @concurrent
    static func readData(
        from url: URL,
        maxBytes: Int,
        cleanupInbox: Bool = false
    ) async throws -> Data {
        let cancellationState = CancellationBox()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    let accessing = url.startAccessingSecurityScopedResource()
                    defer {
                        if accessing { url.stopAccessingSecurityScopedResource() }
                        if cleanupInbox { removeIfInsideInbox(url) }
                    }

                    if cancellationState.isCancelled {
                        continuation.resume(throwing: CancellationError())
                        return
                    }

                    var coordinatorError: NSError?
                    var result: Result<Data, Error>?
                    let coordinator = NSFileCoordinator(filePresenter: nil)
                    coordinator.coordinate(readingItemAt: url, options: [], error: &coordinatorError) { readURL in
                        result = Result {
                            if cancellationState.isCancelled {
                                throw CancellationError()
                            }
                            let values = try readURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
                            guard values.isRegularFile == true else {
                                throw ReadError.notRegularFile
                            }
                            guard let fileSize = values.fileSize else {
                                throw ReadError.fileSizeUnavailable
                            }
                            guard fileSize <= maxBytes else {
                                throw ReadError.fileTooLarge(maxBytes: maxBytes)
                            }
                            let data = try Data(contentsOf: readURL, options: .mappedIfSafe)
                            guard data.count <= maxBytes else {
                                throw ReadError.fileTooLarge(maxBytes: maxBytes)
                            }
                            return data
                        }
                    }

                    if let coordinatorError {
                        continuation.resume(throwing: ReadError.coordinationFailed(coordinatorError))
                    } else if let result {
                        continuation.resume(with: result)
                    } else {
                        continuation.resume(throwing: CocoaError(.fileReadUnknown))
                    }
                }
            }
        } onCancel: {
            cancellationState.cancel()
        }
    }

    private static func removeIfInsideInbox(_ url: URL) {
        let inbox = URL.documentsDirectory
            .appendingPathComponent("Inbox", isDirectory: true)
            .resolvingSymlinksInPath()
            .standardizedFileURL
        let resolved = url.resolvingSymlinksInPath().standardizedFileURL
        let inboxPrefix = inbox.path.hasSuffix("/") ? inbox.path : inbox.path + "/"
        guard resolved.path.hasPrefix(inboxPrefix) else { return }
        do {
            try FileManager.default.removeItem(at: resolved)
        } catch {
            Logger(subsystem: "com.marcocheung.whereCanIGo", category: "CoordinatedFileReader")
                .warning("Failed to remove inbox file: \(error.localizedDescription)")
        }
    }

    private final class CancellationBox: @unchecked Sendable {
        private let lock = NSLock()
        private var cancelled = false

        var isCancelled: Bool {
            lock.lock()
            defer { lock.unlock() }
            return cancelled
        }

        func cancel() {
            lock.lock()
            cancelled = true
            lock.unlock()
        }
    }
}
