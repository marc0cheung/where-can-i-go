import AVFoundation
import PhotosUI
import SwiftUI

struct UserProfileView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    var profileStore: UserProfileStore

    @State private var draft: UserProfile
    @State private var passportCode: String
    @State private var showPassportPicker = false
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var showPhotoPicker = false
    @State private var showCamera = false
    @State private var pendingPhoto: ProfilePhotoSelection?
    @State private var pendingPhotoError: String?
    @State private var photoToCrop: ProfilePhotoSelection?
    @State private var isLoadingPhoto = false
    @State private var photoError: String?
    @State private var saveError: String?

    init(profileStore: UserProfileStore, passportCode: String) {
        self.profileStore = profileStore
        _draft = State(initialValue: profileStore.profile)
        _passportCode = State(initialValue: passportCode)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    if profileStore.loadFailed {
                        Label(
                            profileStore.loadError ?? String(localized: "Unable to load profile."),
                            systemImage: "exclamationmark.triangle.fill"
                        )
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                    }

                    VStack(spacing: 8) {
                        Menu {
                            if draft.photoData != nil {
                                Button("Edit Photo", systemImage: "crop") {
                                    editPhoto()
                                }
                            }
                            Button("Take Photo", systemImage: "camera") {
                                Task { await takePhoto() }
                            }
                            Button("Choose from Album", systemImage: "photo.on.rectangle") {
                                showPhotoPicker = true
                            }
                            if draft.photoData != nil {
                                Button("Remove Photo", systemImage: "trash", role: .destructive) {
                                    draft.photoData = nil
                                    draft.photoSourceData = nil
                                    draft.photoCrop = nil
                                }
                            }
                        } label: {
                            ProfileAvatar(photoData: draft.photoData, size: 88)
                        }
                        .accessibilityLabel("Profile photo")
                        .accessibilityHint("Open photo options")
                        .disabled(isLoadingPhoto || appState.isRestoring)

                        if isLoadingPhoto {
                            ProgressView()
                                .accessibilityLabel("Loading photo")
                        }
                    }
                    .padding(.top, 12)

                    VStack(spacing: 16) {
                        HStack(spacing: 16) {
                            Text("Name")
                                .foregroundStyle(.secondary)
                            TextField("Your name", text: $draft.name)
                                .multilineTextAlignment(.trailing)
                                .textContentType(.name)
                                .textInputAutocapitalization(.words)
                                .submitLabel(.done)
                                .accessibilityLabel("Name")
                        }
                        .padding()
                        .background(Color(uiColor: .secondarySystemBackground),
                                    in: RoundedRectangle(cornerRadius: 12))

                        Button {
                            showPassportPicker = true
                        } label: {
                            HStack {
                                Text("Passport")
                                    .foregroundStyle(.secondary)
                                Spacer()
                                if let country = appState.country(for: passportCode) {
                                    Text("\(country.flag) \(country.localizedName())")
                                } else {
                                    Text(verbatim: passportCode)
                                }
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                                    .accessibilityHidden(true)
                            }
                            .foregroundStyle(.primary)
                            .padding()
                            .background(Color(uiColor: .secondarySystemBackground),
                                        in: RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Edit Profile")
            .centeredNavigationTitle("Edit Profile")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save Profile", systemImage: "checkmark") { save() }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.circle)
                        .disabled(isLoadingPhoto || profileStore.loadFailed || appState.isRestoring)
                }
            }
            .sheet(isPresented: $showPassportPicker) {
                PassportPickerView(isFirstLaunch: false, initialCode: passportCode) {
                    passportCode = $0
                }
            }
            .photosPicker(isPresented: $showPhotoPicker, selection: $selectedPhoto, matching: .images)
            .onChange(of: showPhotoPicker) { _, isPresented in
                if !isPresented { presentPendingPhoto() }
            }
            .fullScreenCover(isPresented: $showCamera, onDismiss: presentPendingPhoto) {
                CameraImagePicker { image in
                    isLoadingPhoto = true
                    Task {
                        defer { isLoadingPhoto = false }
                        do {
                            let selection = try await Self.prepareCameraSelection(image)
                            pendingPhoto = selection
                        } catch {
                            // Surface after camera cover finishes dismissing so alert isn't dropped.
                            pendingPhotoError = error.localizedDescription
                        }
                    }
                }
                .ignoresSafeArea()
            }
            .sheet(item: $photoToCrop) { photo in
                ProfilePhotoEditorSheet(image: photo.image, initialCrop: photo.crop) { data, crop in
                    draft.photoData = data
                    draft.photoSourceData = photo.sourceData
                    draft.photoCrop = crop
                    photoToCrop = nil
                }
            }
            .task(id: selectedPhoto) {
                guard let selectedPhoto else { return }
                isLoadingPhoto = true
                defer {
                    isLoadingPhoto = false
                    self.selectedPhoto = nil
                }
                do {
                    guard let data = try await selectedPhoto.loadTransferable(type: Data.self) else {
                        throw ProfilePhotoError.invalidImage
                    }
                    try Task.checkCancellation()
                    pendingPhoto = try await Self.prepareDataSelection(data)
                    presentPendingPhoto()
                } catch is CancellationError {
                    return
                } catch {
                    photoError = error.localizedDescription
                }
            }
            .optionalErrorAlert($photoError, title: "Unable to Load Photo")
            .optionalErrorAlert($saveError, title: "Unable to Save Profile")
        }
    }

    private func editPhoto() {
        let sourceData = draft.photoSourceData ?? profileStore.loadPhotoSource()
        if let sourceData, let image = UIImage(data: sourceData) {
            photoToCrop = ProfilePhotoSelection(image: image, sourceData: sourceData, crop: draft.photoCrop)
            return
        }
        guard let data = draft.photoData, let image = UIImage(data: data) else {
            photoError = ProfilePhotoError.invalidImage.localizedDescription
            return
        }
        photoToCrop = ProfilePhotoSelection(image: image, sourceData: data, crop: nil)
    }

    @concurrent
    private static func prepareDataSelection(_ data: Data) async throws -> ProfilePhotoSelection {
        let prepared = try UserProfileStore.preparePhoto(data, maximumPixelSize: 2048)
        guard let image = UIImage(data: prepared) else {
            throw ProfilePhotoError.invalidImage
        }
        return ProfilePhotoSelection(image: image, sourceData: prepared, crop: nil)
    }

    @concurrent
    private static func prepareCameraSelection(_ image: UIImage) async throws -> ProfilePhotoSelection {
        let prepared = try UserProfileStore.preparePhoto(from: image, maximumPixelSize: 2048)
        guard let decoded = UIImage(data: prepared) else {
            throw ProfilePhotoError.invalidImage
        }
        return ProfilePhotoSelection(image: decoded, sourceData: prepared, crop: nil)
    }

    private func presentPendingPhoto() {
        guard !showPhotoPicker, !showCamera else { return }
        if let err = pendingPhotoError {
            pendingPhotoError = nil
            photoError = err
            return
        }
        if let pendingPhoto {
            photoToCrop = pendingPhoto
            self.pendingPhoto = nil
        }
    }

    private func takePhoto() async {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            photoError = String(localized: "A camera is not available on this device.")
            return
        }
        isLoadingPhoto = true
        defer { isLoadingPhoto = false }
        let authorized: Bool
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            authorized = true
        case .notDetermined:
            authorized = await AVCaptureDevice.requestAccess(for: .video)
        default:
            authorized = false
        }
        guard authorized else {
            photoError = String(localized: "Allow camera access in Settings to take a photo.")
            return
        }
        showCamera = true
    }

    private func save() {
        guard !appState.isRestoring else { return }
        do {
            try profileStore.save(draft)
            if passportCode != appState.data.passportCode {
                try appState.completePassportSelection(passportCode)
            }
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }
}
