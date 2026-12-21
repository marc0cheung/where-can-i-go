import Foundation

// MARK: - Validation

nonisolated extension UserDataBackup {
    /// Full decode + structural validation (for tests and small files).
    static func decode(from data: Data) throws -> UserDataBackup {
        let backup = try decodeVerifyingMedia(from: data)
        try backup.validate(checkMediaChecksums: false)
        return backup
    }

    /// Validates limits, uniqueness, country codes, dates, and media structure.
    func validate(checkMediaChecksums: Bool = true) throws {
        _ = try validatedModels(checkMediaChecksums: checkMediaChecksums)
    }

    /// Validates once and returns already-converted model records so callers do not repeat `toModel()`.
    func validatedModels(checkMediaChecksums: Bool) throws -> ValidatedBackupModels {
        guard personalVisas.count <= Self.maxPersonalVisas,
              visits.count <= Self.maxVisits,
              wishlist.count <= Self.maxWishlist,
              (friends?.count ?? 0) <= Self.maxFriends else {
            throw UserDataBackupError.corrupted
        }

        if let code = passport?.code { try Self.requireCountryCode(code) }
        if let entryPolicies {
            let overrideCodes = entryPolicies.overrides.map(\.countryCode)
            let removedCodes = entryPolicies.removedCountryCodes
            try (overrideCodes + removedCodes).forEach { try Self.requireCountryCode($0) }
            try Self.requireUnique(overrideCodes)
            try Self.requireUnique(removedCodes)
            let overrideSet = Set(overrideCodes)
            if let overlap = removedCodes.first(where: { overrideSet.contains($0) }) {
                throw UserDataBackupError.duplicateRecord(overlap)
            }
        }

        try Self.requireUnique(personalVisas.map(\.id))
        try Self.requireUnique(visits.map(\.id))
        try Self.requireUnique(wishlist.map(\.id))

        func check(_ media: BackupMedia) throws {
            if checkMediaChecksums { try media.validateIntegrity() } else { try media.validateStructure() }
        }

        var validatedVisas: [(record: PersonalVisaRecord, model: PersonalVisa)] = []
        validatedVisas.reserveCapacity(personalVisas.count)
        for record in personalVisas {
            let media = record.attachments ?? []
            guard media.count <= Self.maxAttachmentsPerVisa else {
                throw UserDataBackupError.corrupted
            }
            try Self.requireUnique(media.map { $0.fileName.lowercased() })
            try media.forEach(check)
            let model = try record.toModel(attachmentFileNames: [])
            validatedVisas.append((record, model))
        }

        var validatedVisits: [Visit] = []
        validatedVisits.reserveCapacity(visits.count)
        for record in visits {
            validatedVisits.append(try record.toModel())
        }

        var validatedWishlist: [PlannedTrip] = []
        validatedWishlist.reserveCapacity(wishlist.count)
        for record in wishlist {
            validatedWishlist.append(try record.toModel())
        }

        if let photo = profile?.photo { try check(photo) }
        try sharingIdentity?.validate()

        var validatedFriends: [Friend]? = nil
        if let friends {
            try Self.requireUnique(friends.map(\.sharerID))
            var mapped: [Friend] = []
            mapped.reserveCapacity(friends.count)
            for record in friends {
                mapped.append(try record.toModel())
            }
            validatedFriends = mapped
        }

        return ValidatedBackupModels(
            visas: validatedVisas,
            visits: validatedVisits,
            wishlist: validatedWishlist,
            friends: validatedFriends
        )
    }
}

nonisolated struct ValidatedBackupModels: Sendable {
    var visas: [(record: PersonalVisaRecord, model: PersonalVisa)]
    var visits: [Visit]
    var wishlist: [PlannedTrip]
    var friends: [Friend]?
}

// MARK: - Export

nonisolated struct UserDataExportResult: Sendable {
    var backup: UserDataBackup
    /// Files left out because this app version can't include them (unsupported type / too large).
    var skippedFileNames: [String]
}

nonisolated extension UserDataBackup {
    static func make(from data: AppData,
                     displayName: String?,
                     profilePhoto: BackupFile?,
                     attachmentLoader: ((PersonalVisa) throws -> [BackupFile])?,
                     bundledDefaults: [DefaultVisaEntry],
                     sharingIdentity: SharingIdentityRecord? = nil,
                     friends: [Friend]? = nil,
                     exportedAt: Date = Date()) throws -> UserDataExportResult {
        var skipped: [String] = []

        func pack(_ files: [BackupFile], purpose: BackupMedia.Purpose) -> [BackupMedia] {
            var names = Set<String>()
            var packed: [BackupMedia] = []
            for file in files {
                if names.insert(file.fileName.lowercased()).inserted,
                   let media = BackupMedia.forExport(file, purpose: purpose) {
                    packed.append(media)
                } else {
                    skipped.append(file.fileName)
                }
            }
            return packed
        }

        var visaRecords: [PersonalVisaRecord] = []
        visaRecords.reserveCapacity(data.personalVisas.count)
        for visa in data.personalVisas {
            var media: [BackupMedia]? = nil
            if let attachmentLoader { media = pack(try attachmentLoader(visa), purpose: .attachment) }
            visaRecords.append(PersonalVisaRecord(visa, attachments: media))
        }

        var photo: BackupMedia? = nil
        if let profilePhoto { photo = pack([profilePhoto], purpose: .profilePhoto).first }

        let name = displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let backup = UserDataBackup(
            kind: .fullBackup,
            exportedAt: exportedAt,
            app: .current,
            profile: Profile(displayName: name?.isEmpty == false ? name : nil, photo: photo),
            passport: Passport(code: data.passportCode),
            entryPolicies: EntryPolicies.diff(current: data.defaultVisas, bundled: bundledDefaults),
            personalVisas: visaRecords,
            visits: data.visits.map { VisitRecord($0) },
            wishlist: data.plannedTrips.map { WishlistRecord($0) },
            sharingIdentity: sharingIdentity,
            friends: friends?.map { FriendRecord($0) }
        )
        try backup.validate(checkMediaChecksums: false)
        return UserDataExportResult(backup: backup, skippedFileNames: skipped)
    }
}

// MARK: - Import planning (pure, no side effects)

nonisolated struct UserDataImportPlan: Sendable {
    let mode: UserDataImportMode
    /// Pass to AppState.commitRestoredData(_:).
    var data: AppData
    var summary: UserDataRestoreSummary
    /// Visa ID → the full new set of files for that visa (may be empty = clear the folder).
    /// Visas not listed here keep their existing folder untouched.
    var attachmentsToStage: [UUID: [BackupMedia]]
    /// Pass to UserProfileStore.restore(_:mode:). Unsupported photos are already removed.
    var profile: UserDataBackup.Profile?
    /// nil = the file has no friends section; local friends stay as they are.
    var friends: [Friend]?
    var sharingIdentity: SharingIdentityRecord?
}

nonisolated extension UserDataBackup {
    /// Builds an import plan using a single validation pass (no redundant `toModel()` calls).
    func makeImportPlan(mode: UserDataImportMode,
                        local: AppData,
                        prevalidated: ValidatedBackupModels? = nil,
                        bundledDefaults: (String) -> [DefaultVisaEntry]) throws -> UserDataImportPlan {
        guard kind == .fullBackup else { throw UserDataBackupError.unsupportedKind(kind.rawValue) }
        let models = try prevalidated ?? validatedModels(checkMediaChecksums: false)

        var result = local
        var summary = UserDataRestoreSummary(mode: mode)
        var staged: [UUID: [BackupMedia]] = [:]

        func usable(_ media: [BackupMedia]) -> [BackupMedia] {
            let supported = media.filter { $0.isSupported(for: .attachment) }
            summary.mediaSkipped += media.count - supported.count
            return supported
        }

        switch mode {
        case .replace:
            let passportCode = passport?.code ?? local.passportCode
            result.passportCode = passportCode
            summary.passportChanged = passportCode != local.passportCode

            if let entryPolicies {
                let applied = entryPolicies.applied(to: bundledDefaults(passportCode))
                result.defaultVisas = applied.entries
                summary.entryPoliciesSkipped = applied.skipped
                summary.entryPolicyEdits = entryPolicies.overrides.count - applied.skipped
                    + entryPolicies.removedCountryCodes.count
            } else if summary.passportChanged {
                result.defaultVisas = bundledDefaults(passportCode)
            }

            let localVisas = Dictionary(local.personalVisas.map { ($0.id, $0) },
                                        uniquingKeysWith: { first, _ in first })
            var visas: [PersonalVisa] = []
            visas.reserveCapacity(models.visas.count)
            for (record, baseModel) in models.visas {
                let fileNames: [String]
                if let media = record.attachments {
                    let files = usable(media)
                    staged[record.id] = files
                    fileNames = files.map(\.fileName)
                } else {
                    fileNames = localVisas[record.id]?.attachmentFileNames ?? []
                }
                visas.append(PersonalVisa(
                    id: baseModel.id,
                    countryCode: baseModel.countryCode,
                    visaType: baseModel.visaType,
                    duration: baseModel.duration,
                    expiryDate: baseModel.expiryDate,
                    effectiveDate: baseModel.effectiveDate,
                    notes: baseModel.notes,
                    attachmentFileNames: fileNames,
                    coverage: baseModel.coverage
                ))
            }
            result.personalVisas = visas
            result.visits = models.visits
            result.plannedTrips = models.wishlist

        case .merge:
            var visaIDs = Set(local.personalVisas.map(\.id))
            for (record, baseModel) in models.visas {
                guard visaIDs.insert(record.id).inserted else { summary.personalVisasSkipped += 1; continue }
                let files = usable(record.attachments ?? [])
                if record.attachments != nil { staged[record.id] = files }
                result.personalVisas.append(PersonalVisa(
                    id: baseModel.id,
                    countryCode: baseModel.countryCode,
                    visaType: baseModel.visaType,
                    duration: baseModel.duration,
                    expiryDate: baseModel.expiryDate,
                    effectiveDate: baseModel.effectiveDate,
                    notes: baseModel.notes,
                    attachmentFileNames: files.map(\.fileName),
                    coverage: baseModel.coverage
                ))
                summary.personalVisasAdded += 1
            }

            var visitIDs = Set(local.visits.map(\.id))
            for visit in models.visits {
                guard visitIDs.insert(visit.id).inserted else { summary.visitsSkipped += 1; continue }
                result.visits.append(visit)
                summary.visitsAdded += 1
            }

            var tripIDs = Set(local.plannedTrips.map(\.id))
            for trip in models.wishlist {
                guard !visitIDs.contains(trip.id), tripIDs.insert(trip.id).inserted else {
                    summary.wishlistSkipped += 1; continue
                }
                result.plannedTrips.append(trip)
                summary.wishlistAdded += 1
            }
        }

        // A planned trip completed on either device now exists as a Visit with the same ID.
        let allVisitIDs = Set(result.visits.map(\.id))
        let tripCountBefore = result.plannedTrips.count
        result.plannedTrips.removeAll { allVisitIDs.contains($0.id) }
        summary.wishlistResolvedAsVisited = tripCountBefore - result.plannedTrips.count

        if mode == .replace {
            summary.personalVisasAdded = result.personalVisas.count
            summary.visitsAdded = result.visits.count
            summary.wishlistAdded = result.plannedTrips.count
        }
        summary.attachmentsRestored = staged.values.reduce(0) { $0 + $1.count }

        var importedProfile = profile
        if let photo = importedProfile?.photo, !photo.isSupported(for: .profilePhoto) {
            importedProfile?.photo = nil
            summary.mediaSkipped += 1
        }

        return UserDataImportPlan(mode: mode, data: result, summary: summary,
                                  attachmentsToStage: staged, profile: importedProfile,
                                  friends: models.friends,
                                  sharingIdentity: sharingIdentity)
    }
}
