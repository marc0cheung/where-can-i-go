import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Tracks staged vs. committed visa attachments so cancelling or deleting never leaks PII files on disk.
@MainActor
@Observable
final class VisaAttachmentDraftState {
    let visaID: UUID
    private(set) var fileNames: [String]
    /// Files newly written to disk during this editing session; deleted if cancelled or removed.
    private var stagedAdded: Set<String> = []
    /// Existing committed files marked for deletion; deleted from disk only once the parent saves.
    private var pendingDeleted: Set<String> = []

    var isImporting = false
    var errorMessage: String?

    init(visaID: UUID, existingFileNames: [String]) {
        self.visaID = visaID
        self.fileNames = existingFileNames
    }

    var hasChanges: Bool {
        !stagedAdded.isEmpty || !pendingDeleted.isEmpty
    }

    func appendStaged(_ fileName: String) {
        stagedAdded.insert(fileName)
        fileNames.append(fileName)
    }

    func remove(_ fileName: String) {
        fileNames.removeAll { $0 == fileName }
        if stagedAdded.remove(fileName) != nil {
            // Added in this unsaved session — safe to remove from disk right away.
            VisaAttachmentStore.delete(fileName: fileName, for: visaID)
        } else {
            pendingDeleted.insert(fileName)
        }
    }

    /// Call AFTER persisting the visa record to disk. Deletes files the user removed.
    func commit() {
        for fileName in pendingDeleted {
            VisaAttachmentStore.delete(fileName: fileName, for: visaID)
        }
        stagedAdded.removeAll()
        pendingDeleted.removeAll()
    }

    /// Call on cancel / sheet dismiss without saving. Deletes newly staged files immediately.
    func rollback() {
        for fileName in stagedAdded {
            VisaAttachmentStore.delete(fileName: fileName, for: visaID)
        }
        stagedAdded.removeAll()
        pendingDeleted.removeAll()
    }
}

/// Shared visa attachment grid + Photos/Camera/Files importer used by both `VisaDetailsSheet` and `EntryPolicySheet`.
struct VisaAttachmentEditorSection: View {
    @Bindable var draft: VisaAttachmentDraftState
    var onPresentPicker: () -> Void = {}

    @State private var showSourceDialog = false
    @State private var showPhotoPicker = false
    @State private var showCamera = false
    @State private var showFileImporter = false
    @State private var photoPickerItem: PhotosPickerItem?
    @State private var previewItem: AttachmentPreviewItem?

    private var cameraAvailable: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                FormSectionLabel("Attachments")
                Spacer()
                if draft.isImporting {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            if !draft.fileNames.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 10)], spacing: 10) {
                    ForEach(draft.fileNames, id: \.self) { fileName in
                        AttachmentThumbnailView(
                            fileName: fileName,
                            visaID: draft.visaID,
                            onTap: { previewItem = AttachmentPreviewItem(id: fileName) },
                            onDelete: { draft.remove(fileName) }
                        )
                    }
                }
            }

            Button {
                onPresentPicker()
                showSourceDialog = true
            } label: {
                Label("Add Attachment", systemImage: "paperclip")
                    .frame(maxWidth: .infinity, minHeight: 40)
            }
            .buttonStyle(.bordered)
            .disabled(draft.isImporting)
        }
        .confirmationDialog("Add Attachment", isPresented: $showSourceDialog, titleVisibility: .visible) {
            Button("Photo Library") { showPhotoPicker = true }
            if cameraAvailable {
                Button("Take Photo") { showCamera = true }
            }
            Button("Choose File") { showFileImporter = true }
            Button("Cancel", role: .cancel) {}
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoPickerItem, matching: .images)
        .onChange(of: photoPickerItem) { _, item in
            guard let item else { return }
            photoPickerItem = nil
            importPhotoPickerItem(item)
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: BackupMediaPolicy.attachmentTypes,
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                importFileURL(url)
            case .failure(let error):
                draft.errorMessage = error.localizedDescription
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraImagePicker { image in
                importCameraImage(image)
            }
            .ignoresSafeArea()
        }
        .sheet(item: $previewItem) { item in
            VisaAttachmentPreviewSheet(fileName: item.id, visaID: draft.visaID)
        }
        .optionalErrorAlert($draft.errorMessage, title: "Unable to Add Attachment")
    }

    private func importPhotoPickerItem(_ item: PhotosPickerItem) {
        draft.isImporting = true
        let visaID = draft.visaID
        Task {
            defer { draft.isImporting = false }
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    throw VisaAttachmentStore.AttachmentError.unsupportedType
                }
                let savedName = try await VisaAttachmentStore.importImage(data: data, for: visaID)
                draft.appendStaged(savedName)
            } catch {
                draft.errorMessage = error.localizedDescription
            }
        }
    }

    private func importFileURL(_ url: URL) {
        draft.isImporting = true
        let visaID = draft.visaID
        Task {
            defer { draft.isImporting = false }
            do {
                let savedName = try await VisaAttachmentStore.importFile(from: url, for: visaID)
                draft.appendStaged(savedName)
            } catch {
                draft.errorMessage = error.localizedDescription
            }
        }
    }

    private func importCameraImage(_ image: UIImage) {
        draft.isImporting = true
        let visaID = draft.visaID
        Task {
            defer { draft.isImporting = false }
            do {
                let savedName = try await Self.encodeAndSaveCameraImage(image, for: visaID)
                draft.appendStaged(savedName)
            } catch {
                draft.errorMessage = error.localizedDescription
            }
        }
    }

    @concurrent
    private static func encodeAndSaveCameraImage(_ image: UIImage, for visaID: UUID) async throws -> String {
        let jpeg = try UserProfileStore.preparePhoto(from: image, maximumPixelSize: 2400)
        return try VisaAttachmentStore.save(data: jpeg, fileExtension: "jpg", for: visaID)
    }
}
