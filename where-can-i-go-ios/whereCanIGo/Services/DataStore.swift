import Foundation

nonisolated final class DataStore: Sendable {
    private static let fileName = "app_data.json"
    private let fileURL: URL

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    init(directory: URL? = nil) {
        let directory = directory ?? URL.documentsDirectory
        fileURL = directory.appendingPathComponent(Self.fileName)
    }

    func loadAppData() throws -> AppData {
        let data = try Data(contentsOf: fileURL)
        return try Self.decoder.decode(AppData.self, from: data)
    }

    func saveAppData(_ data: AppData) throws {
        let bytes = try Self.encoder.encode(data)
        try bytes.write(to: fileURL, options: [.atomic, .completeFileProtection])
    }
}
