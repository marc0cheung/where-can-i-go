import Foundation
import ImageIO
import Observation
import OSLog
import UIKit
import UniformTypeIdentifiers

nonisolated struct UserProfile: Codable, Sendable {
    var name = ""
    var photoData: Data?
    /// Uncropped photo and crop position, kept locally on disk so the avatar can be re-cropped lazily.
    var photoSourceData: Data?
    var photoCrop: ProfilePhotoCrop?

    var displayName: String {
        name.isEmpty ? String(localized: "Your Profile") : name
    }
}

nonisolated struct ProfilePhotoCrop: Codable, Equatable, Sendable {
    var zoom: Double
    var offsetX: Double
    var offsetY: Double
}

@MainActor
@Observable
final class UserProfileStore {
    private(set) var profile = UserProfile()
    private(set) var loadFailed = false
    var loadError: String?

    private let fileURL: URL
    private let photosDirectory: URL
    private static let logger = Logger(subsystem: "com.marcocheung.whereCanIGo", category: "UserProfileStore")

    private var avatarFileURL: URL { photosDirectory.appendingPathComponent("avatar.jpg") }
    private var sourceFileURL: URL { photosDirectory.appendingPathComponent("source.jpg") }

    /// Compact on-disk JSON (photos live in `profile_photos/` instead of base64 JSON).
    private struct StoredProfile: Codable {
        var name: String
        var hasAvatar: Bool?
        var hasSource: Bool?
        var photoCrop: ProfilePhotoCrop?
        // Legacy v0 inline fields (read-only for transparent migration).
        var photoData: Data?
        var photoSourceData: Data?
    }

    init(fileURL: URL? = nil, photosDirectory: URL? = nil) {
        let resolvedFile = fileURL ?? URL.documentsDirectory.appendingPathComponent("user_profile.json")
        self.fileURL = resolvedFile
        self.photosDirectory = photosDirectory
            ?? resolvedFile.deletingLastPathComponent().appendingPathComponent("profile_photos", isDirectory: true)
        load()
    }

    func load() {
        do {
            let data = try Data(contentsOf: fileURL)
            let stored = try JSONDecoder().decode(StoredProfile.self, from: data)

            // One-time transparent migration from inline base64 JSON to protected external image files.
            if stored.photoData != nil || stored.photoSourceData != nil {
                var migrated = UserProfile(
                    name: stored.name,
                    photoData: stored.photoData,
                    photoSourceData: stored.photoSourceData,
                    photoCrop: stored.photoCrop
                )
                if let photoData = migrated.photoData, !Self.isValidImageData(photoData) {
                    throw ProfilePhotoError.invalidImage
                }
                if migrated.photoData == nil
                    || migrated.photoSourceData.map({ !Self.isValidImageData($0) }) == true {
                    migrated.photoSourceData = nil
                    migrated.photoCrop = nil
                }
                try persist(migrated, writeSource: true)
                return
            }

            var loadedAvatar: Data?
            if stored.hasAvatar == true {
                if let bytes = try? Data(contentsOf: avatarFileURL), Self.isValidImageData(bytes) {
                    loadedAvatar = bytes
                }
            }
            let hasValidSource = loadedAvatar != nil && stored.hasSource == true
                && FileManager.default.fileExists(atPath: sourceFileURL.path)
            profile = UserProfile(
                name: stored.name,
                photoData: loadedAvatar,
                photoSourceData: nil, // Loaded lazily on edit!
                photoCrop: hasValidSource ? stored.photoCrop : nil
            )
            loadFailed = false
            loadError = nil
        } catch CocoaError.fileReadNoSuchFile {
            profile = UserProfile()
            loadFailed = false
            loadError = nil
        } catch {
            Self.logger.error("Failed to load profile: \(error.localizedDescription)")
            loadFailed = true
            loadError = error.localizedDescription
        }
    }

    /// Lazily loads the uncropped source photo from disk when opening the crop editor.
    func loadPhotoSource() -> Data? {
        guard FileManager.default.fileExists(atPath: sourceFileURL.path),
              let data = try? Data(contentsOf: sourceFileURL),
              Self.isValidImageData(data) else {
            return nil
        }
        return data
    }

    var hasPhotoSource: Bool {
        profile.photoData != nil && FileManager.default.fileExists(atPath: sourceFileURL.path)
    }

    func save(_ draft: UserProfile) throws {
        var savedProfile = draft
        savedProfile.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        try persist(savedProfile, writeSource: savedProfile.photoSourceData != nil || savedProfile.photoData == nil)
    }

    private func persist(_ savedProfile: UserProfile, writeSource: Bool) throws {
        let manager = FileManager.default
        if savedProfile.photoData != nil || (writeSource && savedProfile.photoSourceData != nil) {
            try manager.createDirectory(
                at: photosDirectory,
                withIntermediateDirectories: true,
                attributes: [.protectionKey: FileProtectionType.complete]
            )
        }

        if let avatarData = savedProfile.photoData {
            try avatarData.write(to: avatarFileURL, options: [.atomic, .completeFileProtection])
        } else if manager.fileExists(atPath: avatarFileURL.path) {
            try? manager.removeItem(at: avatarFileURL)
        }

        if writeSource {
            if let sourceData = savedProfile.photoSourceData {
                try sourceData.write(to: sourceFileURL, options: [.atomic, .completeFileProtection])
            } else if manager.fileExists(atPath: sourceFileURL.path) {
                try? manager.removeItem(at: sourceFileURL)
            }
        }

        let hasSourceOnDisk = savedProfile.photoData != nil
            && (savedProfile.photoSourceData != nil || manager.fileExists(atPath: sourceFileURL.path))
        let stored = StoredProfile(
            name: savedProfile.name,
            hasAvatar: savedProfile.photoData != nil,
            hasSource: hasSourceOnDisk,
            photoCrop: hasSourceOnDisk ? savedProfile.photoCrop : nil,
            photoData: nil,
            photoSourceData: nil
        )
        let data = try JSONEncoder().encode(stored)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtection])

        // Keep source photo out of resident RAM once persisted.
        profile = UserProfile(
            name: savedProfile.name,
            photoData: savedProfile.photoData,
            photoSourceData: nil,
            photoCrop: hasSourceOnDisk ? savedProfile.photoCrop : nil
        )
        loadFailed = false
        loadError = nil
        ProfileAvatarCache.shared.invalidateAll()
    }

    var exportDisplayName: String? {
        let name = profile.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }

    func exportPhotoFile() throws -> BackupFile? {
        guard let data = profile.photoData else { return nil }
        guard let ext = Self.photoExtension(for: data) else {
            throw ProfilePhotoError.invalidImage
        }
        return BackupFile(fileName: "avatar.\(ext)", data: data)
    }

    nonisolated struct ProfileSnapshot: Codable, Sendable {
        let name: String
        let photoData: Data?
        var photoSourceData: Data?
        var photoCrop: ProfilePhotoCrop?
    }

    func snapshot() -> ProfileSnapshot {
        ProfileSnapshot(
            name: profile.name,
            photoData: profile.photoData,
            photoSourceData: loadPhotoSource(),
            photoCrop: profile.photoCrop
        )
    }

    func restoreSnapshot(_ snapshot: ProfileSnapshot) throws {
        try persist(UserProfile(
            name: snapshot.name,
            photoData: snapshot.photoData,
            photoSourceData: snapshot.photoSourceData,
            photoCrop: snapshot.photoCrop), writeSource: true)
    }

    func restore(_ importedProfile: UserDataBackup.Profile?, mode: UserDataImportMode, alreadyVerified: Bool = false) throws -> Bool {
        guard let importedProfile else { return false }
        var updated = profile
        if mode == .replace || exportDisplayName == nil {
            updated.name = importedProfile.displayName ?? ""
        }
        updated.name = updated.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let shouldRestorePhoto = mode == .replace || profile.photoData == nil
        var photoChanged = false
        if shouldRestorePhoto, let photo = importedProfile.photo {
            if !alreadyVerified {
                try photo.validateIntegrity()
            } else {
                try photo.validateStructure()
            }
            guard photo.isSupported(for: .profilePhoto) else {
                throw ProfilePhotoError.invalidImage
            }
            // Re-encode imported profile photo to strip EXIF/GPS metadata.
            let stripped = try Self.preparePhoto(photo.data)
            updated.photoData = stripped
            updated.photoSourceData = nil
            updated.photoCrop = nil
            photoChanged = true
        }
        guard updated.name != profile.name || photoChanged else {
            return false
        }
        try persist(updated, writeSource: photoChanged)
        return true
    }

    private nonisolated static func isValidImageData(_ data: Data) -> Bool {
        CGImageSourceCreateWithData(data as CFData, nil) != nil
    }

    private nonisolated static func photoExtension(for data: Data) -> String? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source) else {
            return nil
        }
        return UTType(type as String)?.preferredFilenameExtension
    }

    nonisolated static func preparePhoto(_ data: Data, maximumPixelSize: Int = 512) throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maximumPixelSize
              ] as CFDictionary),
              let jpeg = UIImage(cgImage: thumbnail).jpegData(compressionQuality: 0.85) else {
            throw ProfilePhotoError.invalidImage
        }
        return jpeg
    }

    /// Downscales a `UIImage` directly without an intermediate full-res JPEG encode/decode round-trip.
    nonisolated static func preparePhoto(from image: UIImage, maximumPixelSize: Int = 2048) throws -> Data {
        let size = image.size
        guard size.width > 0, size.height > 0 else {
            throw ProfilePhotoError.invalidImage
        }
        let maxSide = max(size.width, size.height)
        let scale = maxSide > CGFloat(maximumPixelSize) ? CGFloat(maximumPixelSize) / maxSide : 1
        let targetSize = CGSize(width: max(1, (size.width * scale).rounded()), height: max(1, (size.height * scale).rounded()))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        guard let jpeg = rendered.jpegData(compressionQuality: 0.85) else {
            throw ProfilePhotoError.invalidImage
        }
        return jpeg
    }
}

nonisolated enum ProfilePhotoError: LocalizedError, Sendable {
    case invalidImage

    var errorDescription: String? {
        String(localized: "The selected photo could not be opened. Please choose another photo.")
    }
}

/// Decoded `UIImage` cache for `ProfileAvatar` so scrolling and typing never re-decode JPEGs inside SwiftUI `body`.
nonisolated final class ProfileAvatarCache: @unchecked Sendable {
    static let shared = ProfileAvatarCache()

    private let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 80
        return c
    }()

    func image(for data: Data, maxPixelSize: Int = 160) -> UIImage? {
        let key = "\(data.count)-\(data.hashValue)-\(maxPixelSize)" as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        let decoded: UIImage?
        if let source = CGImageSourceCreateWithData(data as CFData, nil),
           let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true
           ] as CFDictionary) {
            decoded = UIImage(cgImage: cgImage)
        } else {
            decoded = UIImage(data: data)
        }
        if let decoded {
            cache.setObject(decoded, forKey: key)
        }
        return decoded
    }

    func invalidateAll() {
        cache.removeAllObjects()
    }
}
