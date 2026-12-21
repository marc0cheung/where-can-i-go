import Foundation

// MARK: - Reading card files

nonisolated enum TravelCardReader {
    /// Reads and verifies a card from a file URL off `@MainActor`.
    /// Uses `CoordinatedFileReader` for iCloud Drive download, cancellation safety,
    /// `fileSize` validation, and safe `Documents/Inbox` cleanup.
    @concurrent
    static func read(from url: URL) async throws -> VerifiedTravelCard {
        let data: Data
        do {
            data = try await CoordinatedFileReader.readData(
                from: url,
                maxBytes: TravelCardEnvelope.maxFileByteCount,
                cleanupInbox: true
            )
        } catch CoordinatedFileReader.ReadError.fileTooLarge {
            throw TravelCardError.fileTooLarge
        } catch CoordinatedFileReader.ReadError.notRegularFile,
                CoordinatedFileReader.ReadError.fileSizeUnavailable {
            throw TravelCardError.notATravelCard
        }
        return try TravelCardEnvelope.decodeAndVerify(data)
    }
}
