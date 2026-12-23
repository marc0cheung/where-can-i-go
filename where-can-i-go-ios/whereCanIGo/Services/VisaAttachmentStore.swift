import Foundation
import ImageIO
import OSLog
import UIKit
import UniformTypeIdentifiers

nonisolated enum VisaAttachmentStore {
    static let maxAttachmentByteCount = BackupMediaPolicy.maxAttachmentByteCount
    private static let protectionFlagKey = "visaAttachmentsProtectedV1"

    private static var rootURL: URL {
        URL.documentsDirectory.appendingPathComponent("visa_attachments", isDirectory: true)
    }

    private static var restoreRoot: URL {
        rootURL.appendingPathComponent(".restore-tmp", isDirectory: true)
    }

    private static let logger = Logger(subsystem: "com.marcocheung.whereCanIGo", category: "VisaAttachmentStore")

    static func folderURL(for visaID: UUID) -> URL {
        rootURL.appendingPathComponent(visaID.uuidString, isDirectory: true)
    }

    static func fileURL(fileName: String, visaID: UUID) -> URL? {
        guard SafeFileName.isValid(fileName) else {
            logger.error("Rejected unsafe attachment filename: \(fileName, privacy: .private)")
            return nil
        }
        return folderURL(for: visaID).appendingPathComponent(fileName)
    }

    private static func createProtectedDirectory(at url: URL) throws {
        try FileManager.default.createDirectory(
            at: url, withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.complete]
        )
    }

    /// Saves validated attachment data under `visa_attachments/<visaID>/`.
    static func save(data: Data, fileExtension ext: String, for visaID: UUID) throws -> String {
        guard let safeExt = SafeFileName.sanitizedExtension(ext) else {
            throw AttachmentError.unsupportedType
        }
        guard !data.isEmpty, data.count <= maxAttachmentByteCount else {
            throw AttachmentError.fileTooLarge
        }
        guard let utType = UTType(filenameExtension: safeExt),
              BackupMediaPolicy.attachmentTypes.contains(where: { utType.conforms(to: $0) }),
              MediaMagicBytes.matchesExtension(safeExt, data: data) else {
            throw AttachmentError.unsupportedType
        }
        let folder = folderURL(for: visaID)
        try createProtectedDirectory(at: folder)
        let name = "\(UUID().uuidString).\(safeExt)"
        try data.write(to: folder.appendingPathComponent(name), options: [.atomic, .completeFileProtection])
        return name
    }

    /// Off-main-thread import helper: validates size/magic bytes, re-encodes images (stripping EXIF/GPS),
    /// and writes with `.completeFileProtection`.
    @concurrent
    static func importImage(data: Data, for visaID: UUID) async throws -> String {
        guard !data.isEmpty, data.count <= maxAttachmentByteCount else {
            throw AttachmentError.fileTooLarge
        }
        let stripped = try stripImageMetadata(data)
        return try save(data: stripped, fileExtension: "jpg", for: visaID)
    }

    /// Off-main-thread file import helper for PDFs and images picked from Files.
    @concurrent
    static func importFile(from url: URL, for visaID: UUID) async throws -> String {
        let data: Data
        do {
            data = try await CoordinatedFileReader.readData(from: url, maxBytes: maxAttachmentByteCount)
        } catch CoordinatedFileReader.ReadError.fileTooLarge {
            throw AttachmentError.fileTooLarge
        }
        guard let safeExt = SafeFileName.sanitizedExtension(url.pathExtension),
              let utType = UTType(filenameExtension: safeExt),
              BackupMediaPolicy.attachmentTypes.contains(where: { utType.conforms(to: $0) }) else {
            throw AttachmentError.unsupportedType
        }
        if utType.conforms(to: .image) {
            let stripped = try stripImageMetadata(data)
            return try save(data: stripped, fileExtension: "jpg", for: visaID)
        }
        return try save(data: data, fileExtension: safeExt, for: visaID)
    }

    /// Re-encodes image data via ImageIO to strip EXIF/GPS metadata and keep dimensions reasonable.
    static func stripImageMetadata(_ data: Data, maxPixelSize: Int = 2400) throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
              ] as CFDictionary),
              let jpeg = UIImage(cgImage: image).jpegData(compressionQuality: 0.85) else {
            throw AttachmentError.unsupportedType
        }
        return jpeg
    }

    /// Creates a temporary share copy so ShareLink never exposes the raw `Documents/visa_attachments/` path.
    @concurrent
    static func makeShareCopy(fileName: String, for visaID: UUID) async throws -> URL {
        guard let sourceURL = fileURL(fileName: fileName, visaID: visaID) else {
            throw AttachmentError.invalidFileName
        }
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("VisaAttachmentShares", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try createProtectedDirectory(at: dir)
        let destination = dir.appendingPathComponent(fileName)
        do {
            try FileManager.default.copyItem(at: sourceURL, to: destination)
            return destination
        } catch {
            try? FileManager.default.removeItem(at: dir)
            throw error
        }
    }

    static func cleanupShareDirectory(containing url: URL) {
        let dir = url.deletingLastPathComponent()
        let sharesRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("VisaAttachmentShares", isDirectory: true)
            .resolvingSymlinksInPath()
            .standardizedFileURL
        let resolvedDir = dir.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
        guard resolvedDir == sharesRoot else { return }
        try? FileManager.default.removeItem(at: dir)
    }

    /// Upgrades existing attachment files to `.completeFileProtection` once (tracked by UserDefaults flag)
    /// unless explicitly forced via retry. Runs off `@MainActor`.
    @concurrent
    static func protectExistingFiles(force: Bool = false) async throws {
        if !force && UserDefaults.standard.bool(forKey: protectionFlagKey) {
            return
        }
        guard FileManager.default.fileExists(atPath: rootURL.path) else {
            UserDefaults.standard.set(true, forKey: protectionFlagKey)
            return
        }
        try protect(rootURL)
        UserDefaults.standard.set(true, forKey: protectionFlagKey)
    }

    private static func protect(_ url: URL) throws {
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
        if try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true {
            for child in try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) {
                try protect(child)
            }
        }
    }

    /// Removes orphaned `.restore-tmp/<UUID>` folders left behind by a prior crash or terminated import.
    @concurrent
    static func cleanupStaleRestoreWorkspaces() async {
        let manager = FileManager.default
        guard manager.fileExists(atPath: restoreRoot.path),
              let children = try? manager.contentsOfDirectory(
                at: restoreRoot,
                includingPropertiesForKeys: [.contentModificationDateKey]
              ) else {
            return
        }
        let cutoff = Date().addingTimeInterval(-3600)
        for child in children {
            guard UUID(uuidString: child.lastPathComponent) != nil else { continue }
            let modified = (try? child.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            if modified < cutoff {
                cleanup(child)
            }
        }
    }

    static func delete(fileName: String, for visaID: UUID) {
        VisaAttachmentThumbnailCache.shared.remove(fileName: fileName, visaID: visaID)
        guard let url = fileURL(fileName: fileName, visaID: visaID) else { return }
        do {
            try FileManager.default.removeItem(at: url)
        } catch CocoaError.fileNoSuchFile {
            return
        } catch {
            logger.error("Failed to delete attachment \(fileName, privacy: .private): \(error.localizedDescription)")
        }
    }

    static func deleteFolder(for visaID: UUID) {
        VisaAttachmentThumbnailCache.shared.removeAll(for: visaID)
        do {
            try FileManager.default.removeItem(at: folderURL(for: visaID))
        } catch CocoaError.fileNoSuchFile {
            return
        } catch {
            logger.error("Failed to delete attachment folder for \(visaID.uuidString, privacy: .public): \(error.localizedDescription)")
        }
    }

    static func exportAttachmentFiles(for visa: PersonalVisa) throws -> [BackupFile] {
        var files: [BackupFile] = []
        for fileName in visa.attachmentFileNames {
            guard SafeFileName.isValid(fileName),
                  let url = fileURL(fileName: fileName, visaID: visa.id) else {
                throw RestoreError.invalidFileName
            }
            do {
                let data = try Data(contentsOf: url)
                files.append(BackupFile(fileName: fileName, data: data))
            } catch CocoaError.fileReadNoSuchFile {
                continue
            }
        }
        return files
    }

    static func makeRestoreWorkspace() throws -> (staging: URL, backup: URL) {
        let workspace = restoreRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let staging = workspace.appendingPathComponent("staging", isDirectory: true)
        let backup = workspace.appendingPathComponent("backup", isDirectory: true)
        do {
            try createProtectedDirectory(at: staging)
            try createProtectedDirectory(at: backup)
            return (staging, backup)
        } catch {
            cleanup(workspace)
            throw error
        }
    }

    static func stage(_ media: [BackupMedia], for visaID: UUID, in stagingRoot: URL, alreadyVerified: Bool = false) throws {
        let folder = stagingRoot.appendingPathComponent(visaID.uuidString, isDirectory: true)
        try createProtectedDirectory(at: folder)
        var fileNames: Set<String> = []
        for file in media {
            if !alreadyVerified {
                try file.validateIntegrity()
            } else {
                try file.validateStructure()
            }
            guard file.isSupported(for: .attachment) else {
                throw RestoreError.unsupportedMedia
            }
            guard SafeFileName.isValid(file.fileName) else {
                throw RestoreError.invalidFileName
            }
            // Case-insensitive uniqueness avoids silent overwrites on case-insensitive filesystems.
            guard fileNames.insert(file.fileName.lowercased()).inserted else {
                throw RestoreError.duplicateFileName
            }
            try file.data.write(to: folder.appendingPathComponent(file.fileName), options: [.atomic, .completeFileProtection])
        }
    }

    static func commitStaged(from stagingRoot: URL, visaIDs: Set<UUID>, backupRoot: URL) throws {
        let manager = FileManager.default
        let orderedIDs = visaIDs.sorted { $0.uuidString < $1.uuidString }
        for id in orderedIDs {
            var isDirectory: ObjCBool = false
            let staged = stagingRoot.appendingPathComponent(id.uuidString, isDirectory: true)
            guard manager.fileExists(atPath: staged.path, isDirectory: &isDirectory),
                  isDirectory.boolValue,
                  !manager.fileExists(atPath: backupRoot.appendingPathComponent(id.uuidString).path) else {
                throw RestoreError.invalidWorkspace
            }
        }

        var processed: Set<UUID> = []
        do {
            for id in orderedIDs {
                let destination = folderURL(for: id)
                if manager.fileExists(atPath: destination.path) {
                    try manager.moveItem(at: destination, to: backupRoot.appendingPathComponent(id.uuidString))
                }
                processed.insert(id)
                try manager.moveItem(
                    at: stagingRoot.appendingPathComponent(id.uuidString),
                    to: destination
                )
            }
        } catch {
            let originalError = error
            do {
                try rollbackCommitted(visaIDs: processed, backupRoot: backupRoot)
            } catch {
                throw CommitRecoveryError(
                    originalError: originalError,
                    rollbackError: error,
                    recoveryDirectory: backupRoot.deletingLastPathComponent()
                )
            }
            throw originalError
        }
    }

    static func rollbackCommitted(visaIDs: Set<UUID>, backupRoot: URL) throws {
        let manager = FileManager.default
        var failures: [String] = []
        for id in visaIDs.sorted(by: { $0.uuidString < $1.uuidString }) {
            do {
                let destination = folderURL(for: id)
                if manager.fileExists(atPath: destination.path) {
                    try manager.removeItem(at: destination)
                }
                let original = backupRoot.appendingPathComponent(id.uuidString)
                if manager.fileExists(atPath: original.path) {
                    try manager.moveItem(at: original, to: destination)
                }
            } catch {
                failures.append("\(id.uuidString): \(error.localizedDescription)")
            }
        }
        if !failures.isEmpty {
            throw RollbackError(details: failures.joined(separator: "\n"))
        }
    }

    static func cleanup(_ url: URL) {
        let workspace = ["staging", "backup"].contains(url.lastPathComponent)
            ? url.deletingLastPathComponent() : url
        let resolvedParent = workspace.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
        let resolvedRoot = restoreRoot.resolvingSymlinksInPath().standardizedFileURL
        guard UUID(uuidString: workspace.lastPathComponent) != nil,
              resolvedParent == resolvedRoot else {
            logger.error("Refusing to clean an invalid attachment restore workspace.")
            return
        }
        do {
            try FileManager.default.removeItem(at: workspace)
        } catch CocoaError.fileNoSuchFile {
            return
        } catch {
            logger.error("Unable to clean attachment restore workspace: \(error.localizedDescription, privacy: .public)")
        }
    }

    enum AttachmentError: LocalizedError, Sendable {
        case invalidFileName
        case unsupportedType
        case fileTooLarge

        var errorDescription: String? {
            switch self {
            case .invalidFileName:
                String(localized: "The attachment file name is invalid.")
            case .unsupportedType:
                String(localized: "This file type isn't supported. Please choose an image or PDF.")
            case .fileTooLarge:
                String(localized: "This file is too large. Please choose a file smaller than 20 MB.")
            }
        }
    }

    private enum RestoreError: LocalizedError {
        case invalidFileName, duplicateFileName, unsupportedMedia, invalidWorkspace

        var errorDescription: String? {
            switch self {
            case .invalidFileName:
                String(localized: "The backup contains an invalid attachment file name.")
            case .duplicateFileName:
                String(localized: "The backup contains duplicate attachment file names.")
            case .unsupportedMedia:
                String(localized: "The backup contains an unsupported attachment.")
            case .invalidWorkspace:
                String(localized: "The attachment restore workspace is incomplete or already in use.")
            }
        }
    }

    private struct RollbackError: LocalizedError {
        let details: String

        var errorDescription: String? {
            String(localized: "Some attachments could not be restored.") + "\n" + details
        }
    }

    struct CommitRecoveryError: LocalizedError {
        let originalError: Error
        let rollbackError: Error
        let recoveryDirectory: URL

        var errorDescription: String? {
            [
                String(localized: "Restore failed and rollback could not be completed. Recovery files have been kept for support."),
                originalError.localizedDescription,
                rollbackError.localizedDescription
            ].joined(separator: "\n")
        }
    }
}

/// Async downsampling thumbnail cache for visa attachment previews.
nonisolated final class VisaAttachmentThumbnailCache: @unchecked Sendable {
    static let shared = VisaAttachmentThumbnailCache()

    private let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 120
        return c
    }()
    private let keysLock = NSLock()
    private var keysByVisaID: [UUID: Set<NSString>] = [:]
    private var generationByVisaID: [UUID: UInt64] = [:]

    private func key(fileName: String, visaID: UUID, maxPixelSize: Int) -> NSString {
        "\(visaID.uuidString)|\(fileName)|\(maxPixelSize)" as NSString
    }

    func currentGeneration(for visaID: UUID) -> UInt64 {
        keysLock.lock()
        let generation = generationByVisaID[visaID] ?? 0
        keysLock.unlock()
        return generation
    }

    @discardableResult
    func storeIfCurrent(
        _ image: UIImage,
        fileName: String,
        visaID: UUID,
        maxPixelSize: Int,
        expectedGeneration: UInt64
    ) -> Bool {
        guard !Task.isCancelled else { return false }
        let cacheKey = key(fileName: fileName, visaID: visaID, maxPixelSize: maxPixelSize)
        keysLock.lock()
        defer { keysLock.unlock() }
        guard !Task.isCancelled, (generationByVisaID[visaID] ?? 0) == expectedGeneration else {
            return false
        }
        cache.setObject(image, forKey: cacheKey)
        keysByVisaID[visaID, default: []].insert(cacheKey)
        return true
    }

    func cachedImage(fileName: String, visaID: UUID, maxPixelSize: Int) -> UIImage? {
        cache.object(forKey: key(fileName: fileName, visaID: visaID, maxPixelSize: maxPixelSize))
    }

    func remove(fileName: String, visaID: UUID) {
        let prefix = "\(visaID.uuidString)|\(fileName)|"
        keysLock.lock()
        let matchingKeys = (keysByVisaID[visaID] ?? []).filter { ($0 as String).hasPrefix(prefix) }
        if !matchingKeys.isEmpty {
            keysByVisaID[visaID]?.subtract(matchingKeys)
        }
        keysLock.unlock()
        for cacheKey in matchingKeys {
            cache.removeObject(forKey: cacheKey)
        }
    }

    func removeAll(for visaID: UUID) {
        keysLock.lock()
        generationByVisaID[visaID] = (generationByVisaID[visaID] ?? 0) &+ 1
        let keys = keysByVisaID.removeValue(forKey: visaID) ?? []
        keysLock.unlock()
        for cacheKey in keys {
            cache.removeObject(forKey: cacheKey)
        }
    }

    @concurrent
    func loadThumbnail(fileName: String, visaID: UUID, maxPixelSize: Int = 240) async -> UIImage? {
        let expectedGeneration = currentGeneration(for: visaID)
        let cacheKey = key(fileName: fileName, visaID: visaID, maxPixelSize: maxPixelSize)
        if let hit = cache.object(forKey: cacheKey) {
            return hit
        }
        guard !Task.isCancelled,
              let url = VisaAttachmentStore.fileURL(fileName: fileName, visaID: visaID),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else {
            return nil
        }
        let image = UIImage(cgImage: cgImage)
        guard storeIfCurrent(
            image,
            fileName: fileName,
            visaID: visaID,
            maxPixelSize: maxPixelSize,
            expectedGeneration: expectedGeneration
        ) else {
            return nil
        }
        return image
    }
}
