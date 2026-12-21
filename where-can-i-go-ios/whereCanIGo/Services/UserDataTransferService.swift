import CryptoKit
import Foundation
import OSLog

@MainActor
final class UserDataTransferService {
    nonisolated struct ExportOptions: Sendable {
        var includeProfilePhoto = false
        var includeVisaAttachments = false
        var includeSharingIdentity = false
        var includeFriends = false
    }

    private let appState: AppState
    private let profileStore: UserProfileStore
    private let friendStore: FriendStore
    private static let logger = Logger(subsystem: "com.marcocheung.whereCanIGo", category: "UserDataTransfer")

    init(appState: AppState, profileStore: UserProfileStore, friendStore: FriendStore) {
        self.appState = appState
        self.profileStore = profileStore
        self.friendStore = friendStore
    }

    var friendCount: Int { friendStore.friends.count }

    /// Runs attachment disk I/O, SHA-256 hashing, and JSON encoding off `@MainActor`.
    func makeBackup(options: ExportOptions = ExportOptions()) async throws -> (result: UserDataExportResult, encodedData: Data) {
        guard !profileStore.loadFailed else {
            throw TransferError.profileUnavailable
        }
        if options.includeFriends, friendStore.loadError != nil {
            throw TransferError.friendsUnavailable
        }
        let data = appState.exportSnapshot()
        let bundledDefaults = appState.bundledDefaultVisas(for: data.passportCode)
        let displayName = profileStore.exportDisplayName
        let profilePhoto = options.includeProfilePhoto ? try profileStore.exportPhotoFile() : nil
        let friendsSnapshot = options.includeFriends ? friendStore.snapshot() : nil

        return try await Self.buildAndEncodeBackup(
            data: data,
            displayName: displayName,
            profilePhoto: profilePhoto,
            includeVisaAttachments: options.includeVisaAttachments,
            includeSharingIdentity: options.includeSharingIdentity,
            bundledDefaults: bundledDefaults,
            friends: friendsSnapshot
        )
    }

    @concurrent
    private static func buildAndEncodeBackup(
        data: AppData,
        displayName: String?,
        profilePhoto: BackupFile?,
        includeVisaAttachments: Bool,
        includeSharingIdentity: Bool,
        bundledDefaults: [DefaultVisaEntry],
        friends: [Friend]?
    ) async throws -> (result: UserDataExportResult, encodedData: Data) {
        let attachmentLoader: ((PersonalVisa) throws -> [BackupFile])? = includeVisaAttachments
            ? { try VisaAttachmentStore.exportAttachmentFiles(for: $0) } : nil
        var identity: SharingIdentityRecord?
        if includeSharingIdentity, let key = try SharingIdentity.currentKey() {
            identity = SharingIdentityRecord(privateKey: key.rawRepresentation,
                                             lastRevision: try SharingIdentity.lastRevision())
        }
        let result = try UserDataBackup.make(
            from: data,
            displayName: displayName,
            profilePhoto: profilePhoto,
            attachmentLoader: attachmentLoader,
            bundledDefaults: bundledDefaults,
            sharingIdentity: identity,
            friends: friends
        )
        let encoded = try result.backup.encodedData()
        return (result, encoded)
    }

    /// Reads, decodes, verifies media checksums, and validates structure completely off `@MainActor`.
    func readBackup(from url: URL) async throws -> UserDataBackup {
        let limit = UserDataBackup.maxFileByteCount
        let data: Data
        do {
            data = try await CoordinatedFileReader.readData(from: url, maxBytes: limit)
        } catch CoordinatedFileReader.ReadError.fileTooLarge {
            throw UserDataBackupError.fileTooLarge
        } catch CoordinatedFileReader.ReadError.notRegularFile,
                CoordinatedFileReader.ReadError.fileSizeUnavailable {
            throw CocoaError(.fileReadCorruptFile)
        }
        try Task.checkCancellation()
        return try await Self.decodeAndValidate(data: data)
    }

    @concurrent
    private static func decodeAndValidate(data: Data) async throws -> UserDataBackup {
        try Task.checkCancellation()
        let backup = try UserDataBackup.decodeVerifyingMedia(from: data)
        try Task.checkCancellation()
        try backup.validate(checkMediaChecksums: false)
        return backup
    }

    func preview(_ backup: UserDataBackup, mode: UserDataImportMode) async throws -> UserDataRestoreSummary {
        let local = appState.exportSnapshot()
        return try await Self.planOffMain(backup: backup, mode: mode, local: local).summary
    }

    @concurrent
    private static func planOffMain(
        backup: UserDataBackup,
        mode: UserDataImportMode,
        local: AppData
    ) async throws -> UserDataImportPlan {
        try backup.makeImportPlan(
            mode: mode,
            local: local,
            bundledDefaults: { (try? CountryRepository.loadDefaultVisas(passport: $0)) ?? [] }
        )
    }

    func importBackup(_ backup: UserDataBackup, mode: UserDataImportMode) async throws -> UserDataRestoreSummary {
        try Task.checkCancellation()
        guard !profileStore.loadFailed else {
            throw TransferError.profileUnavailable
        }
        if backup.friends != nil, friendStore.loadError != nil {
            throw TransferError.friendsUnavailable
        }
        try appState.beginRestore()
        defer { appState.endRestore() }

        let oldData = appState.exportSnapshot()
        let oldProfile = profileStore.snapshot()
        let oldFriends = friendStore.snapshot()

        // Plan, snapshot recovery backups, and stage attachments off `@MainActor` (no double SHA-256).
        let prepared = try await Self.prepareWorkspaceAndStage(
            backup: backup,
            mode: mode,
            oldData: oldData,
            oldProfile: oldProfile,
            oldFriends: oldFriends
        )
        let plan = prepared.plan
        let workspace = prepared.workspace
        let stagedIDs = prepared.stagedIDs
        var shouldCleanupWorkspace = true
        defer {
            if shouldCleanupWorkspace { VisaAttachmentStore.cleanup(workspace.staging) }
        }

        try Task.checkCancellation()
        let removedIDs = try appState.commitRestoredData(plan.data)
        do {
            try VisaAttachmentStore.commitStaged(
                from: workspace.staging,
                visaIDs: stagedIDs,
                backupRoot: workspace.backup
            )
        } catch {
            let originalError = error
            shouldCleanupWorkspace = !(originalError is VisaAttachmentStore.CommitRecoveryError)
            do {
                _ = try appState.commitRestoredData(oldData)
            } catch {
                shouldCleanupWorkspace = false
                Self.logger.error("Rollback failed; recovery retained at \(workspace.backup.deletingLastPathComponent().path, privacy: .public)")
                throw RecoveryError(
                    originalError: originalError,
                    rollbackErrors: [error],
                    recoveryDirectory: workspace.backup.deletingLastPathComponent()
                )
            }
            throw originalError
        }

        let profileUpdated: Bool
        var friendsRestored = 0
        var identityResult = IdentityRestore.none
        do {
            profileUpdated = try profileStore.restore(plan.profile, mode: mode, alreadyVerified: true)
            if let friends = plan.friends {
                switch mode {
                case .replace:
                    try friendStore.replaceAll(with: friends)
                    friendsRestored = friends.count
                case .merge:
                    friendsRestored = try friendStore.merge(friends)
                }
            }
            // Last step: a Keychain write has no rollback here.
            if let identity = plan.sharingIdentity {
                identityResult = try restoreIdentity(identity, mode: mode)
            }
        } catch {
            let originalError = error
            var rollbackErrors: [Error] = []
            do {
                _ = try appState.commitRestoredData(oldData)
            } catch {
                rollbackErrors.append(error)
            }
            do {
                try VisaAttachmentStore.rollbackCommitted(visaIDs: stagedIDs, backupRoot: workspace.backup)
            } catch {
                rollbackErrors.append(error)
            }
            do {
                try profileStore.restoreSnapshot(oldProfile)
            } catch {
                rollbackErrors.append(error)
            }
            if friendStore.snapshot() != oldFriends {
                do {
                    try friendStore.replaceAll(with: oldFriends)
                } catch {
                    rollbackErrors.append(error)
                }
            }
            if !rollbackErrors.isEmpty {
                shouldCleanupWorkspace = false
                Self.logger.error("Rollback failed; recovery retained at \(workspace.backup.deletingLastPathComponent().path, privacy: .public)")
                throw RecoveryError(
                    originalError: originalError,
                    rollbackErrors: rollbackErrors,
                    recoveryDirectory: workspace.backup.deletingLastPathComponent()
                )
            }
            throw originalError
        }

        for id in removedIDs {
            VisaAttachmentStore.deleteFolder(for: id)
        }
        VisaAttachmentStore.cleanup(workspace.staging)
        shouldCleanupWorkspace = false
        var summary = plan.summary
        summary.profileUpdated = profileUpdated
        summary.friendsRestored = friendsRestored
        summary.sharingIdentityRestored = identityResult == .installed
        summary.sharingIdentityKept = identityResult == .kept
        return summary
    }

    @concurrent
    private static func prepareWorkspaceAndStage(
        backup: UserDataBackup,
        mode: UserDataImportMode,
        oldData: AppData,
        oldProfile: UserProfileStore.ProfileSnapshot,
        oldFriends: [Friend]
    ) async throws -> (plan: UserDataImportPlan, workspace: (staging: URL, backup: URL), stagedIDs: Set<UUID>) {
        let plan = try backup.makeImportPlan(
            mode: mode,
            local: oldData,
            bundledDefaults: { (try? CountryRepository.loadDefaultVisas(passport: $0)) ?? [] }
        )
        let workspace = try VisaAttachmentStore.makeRestoreWorkspace()
        do {
            // Keep durable originals of all stores so recovery is complete if rollback fails.
            try DataStore(directory: workspace.backup).saveAppData(oldData)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            try encoder.encode(oldProfile).write(
                to: workspace.backup.appendingPathComponent("user_profile.json"),
                options: [.atomic, .completeFileProtection]
            )
            try encoder.encode(oldFriends).write(
                to: workspace.backup.appendingPathComponent("friends.json"),
                options: [.atomic, .completeFileProtection]
            )
            let stagedIDs = Set(plan.attachmentsToStage.keys)
            for (id, media) in plan.attachmentsToStage.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
                try VisaAttachmentStore.stage(media, for: id, in: workspace.staging, alreadyVerified: true)
            }
            return (plan, workspace, stagedIDs)
        } catch {
            VisaAttachmentStore.cleanup(workspace.staging)
            throw error
        }
    }

    private enum IdentityRestore { case none, installed, kept }

    private func restoreIdentity(_ record: SharingIdentityRecord, mode: UserDataImportMode) throws -> IdentityRestore {
        let current = try SharingIdentity.currentKey()?.rawRepresentation
        if mode == .merge, let current, current != record.privateKey {
            return .kept
        }
        try SharingIdentity.install(privateKey: record.privateKey, lastRevision: record.lastRevision)
        return current == record.privateKey ? .none : .installed
    }

    private enum TransferError: LocalizedError {
        case profileUnavailable
        case friendsUnavailable

        var errorDescription: String? {
            switch self {
            case .profileUnavailable:
                String(localized: "Your profile could not be loaded. Retry loading it before transferring data.")
            case .friendsUnavailable:
                String(localized: "Your friends could not be loaded. Retry loading them in Travels before transferring data.")
            }
        }
    }

    private struct RecoveryError: LocalizedError {
        let originalError: Error
        let rollbackErrors: [Error]
        let recoveryDirectory: URL

        var errorDescription: String? {
            // Avoid exposing sandbox container UUID paths in user-facing alerts; logged via OSLog.
            ([
                String(localized: "Restore failed and rollback could not be completed. Recovery files have been kept for support."),
                originalError.localizedDescription
            ] + rollbackErrors.map(\.localizedDescription)).joined(separator: "\n")
        }
    }
}
