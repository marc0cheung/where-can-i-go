import SwiftUI
import UniformTypeIdentifiers

struct UserDataBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    let encodedData: Data

    /// Pre-encoded off the main thread so `fileWrapper` returns immediately without blocking UI.
    init(encodedData: Data) {
        self.encodedData = encodedData
    }

    init(backup: UserDataBackup) throws {
        self.encodedData = try backup.encodedData()
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.encodedData = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: encodedData)
    }

    static func defaultFileName(date: Date = Date()) -> String {
        "WhereCanIGo-Backup-\(CalendarDay.string(from: date))"
    }
}
