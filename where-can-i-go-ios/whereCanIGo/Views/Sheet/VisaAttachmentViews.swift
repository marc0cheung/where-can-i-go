import PDFKit
import SwiftUI

// MARK: - Shared attachment model

struct AttachmentPreviewItem: Identifiable {
    let id: String  // file name
}

// MARK: - Attachment thumbnail (async downsampled, accessible, no nested Button)

struct AttachmentThumbnailView: View {
    let fileName: String
    let visaID: UUID
    let onTap: () -> Void
    let onDelete: () -> Void

    @State private var thumbnail: UIImage?

    private var isPDF: Bool { fileName.lowercased().hasSuffix(".pdf") }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: onTap) {
                Group {
                    if isPDF {
                        VStack(spacing: 4) {
                            Image(systemName: "doc.richtext.fill")
                                .font(.system(size: 28))
                                .foregroundStyle(.red)
                            Text("PDF")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .frame(width: 80, height: 80)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
                    } else if let thumbnail {
                        Image(uiImage: thumbnail)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 80, height: 80)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(.thinMaterial)
                            ProgressView()
                                .controlSize(.small)
                        }
                        .frame(width: 80, height: 80)
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPDF ? Text("Preview PDF attachment") : Text("Preview image attachment"))

            // Placed outside the preview Button so hit-testing and VoiceOver focus work cleanly.
            Button(action: onDelete) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(.white)
                    .background(Color.black.opacity(0.6), in: Circle())
                    .frame(width: 36, height: 36)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove attachment")
            .offset(x: 12, y: -12)
        }
        .task(id: "\(visaID.uuidString)|\(fileName)") {
            guard !isPDF else { return }
            if let cached = VisaAttachmentThumbnailCache.shared.cachedImage(fileName: fileName, visaID: visaID, maxPixelSize: 240) {
                thumbnail = cached
            } else {
                thumbnail = await VisaAttachmentThumbnailCache.shared.loadThumbnail(
                    fileName: fileName, visaID: visaID, maxPixelSize: 240
                )
            }
        }
    }
}

// MARK: - Preview sheet (async loading, corrupt PDF fallback, temp share copy)

struct VisaAttachmentPreviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    let fileName: String
    let visaID: UUID

    @State private var loadedImage: UIImage?
    @State private var pdfDocument: PDFDocument?
    @State private var isLoading = true
    @State private var shareURL: URL?
    @State private var didDisappear = false

    private var isPDF: Bool { fileName.lowercased().hasSuffix(".pdf") }

    var body: some View {
        NavigationStack {
            previewContent
                .navigationTitle(Text(verbatim: displayTitle))
                .centeredNavigationTitle(verbatim: displayTitle)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(role: .close) { dismiss() }
                    }
                    if let shareURL {
                        ToolbarItem(placement: .topBarTrailing) {
                            ShareLink(item: shareURL) {
                                Image(systemName: "square.and.arrow.up")
                            }
                        }
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear {
            didDisappear = false
        }
        .task(id: "\(visaID.uuidString)|\(fileName)") {
            if let existingShareURL = shareURL {
                shareURL = nil
                VisaAttachmentStore.cleanupShareDirectory(containing: existingShareURL)
            }
            isLoading = true
            defer { isLoading = false }
            if isPDF {
                pdfDocument = await Self.loadPDF(fileName: fileName, visaID: visaID)
            } else {
                loadedImage = await VisaAttachmentThumbnailCache.shared.loadThumbnail(
                    fileName: fileName, visaID: visaID, maxPixelSize: 2048
                )
            }
            guard !Task.isCancelled, !didDisappear else { return }
            let url = try? await VisaAttachmentStore.makeShareCopy(fileName: fileName, for: visaID)
            if Task.isCancelled || didDisappear {
                if let url {
                    VisaAttachmentStore.cleanupShareDirectory(containing: url)
                }
                return
            }
            if let previous = shareURL, previous != url {
                VisaAttachmentStore.cleanupShareDirectory(containing: previous)
            }
            shareURL = url
        }
        .onDisappear {
            didDisappear = true
            if let shareURL {
                self.shareURL = nil
                VisaAttachmentStore.cleanupShareDirectory(containing: shareURL)
            }
        }
    }

    @ViewBuilder
    private var previewContent: some View {
        if isLoading {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if isPDF {
            if let pdfDocument {
                PDFKitView(document: pdfDocument)
            } else {
                ContentUnavailableView("Cannot Preview", systemImage: "doc.questionmark")
            }
        } else if let loadedImage {
            ZoomableImageView(image: loadedImage)
        } else {
            ContentUnavailableView("Cannot Preview", systemImage: "doc.questionmark")
        }
    }

    @concurrent
    private static func loadPDF(fileName: String, visaID: UUID) async -> PDFDocument? {
        guard let url = VisaAttachmentStore.fileURL(fileName: fileName, visaID: visaID) else { return nil }
        return PDFDocument(url: url)
    }

    private var displayTitle: String {
        let ext = (fileName as NSString).pathExtension.uppercased()
        return ext.isEmpty
            ? String(localized: "Attachment")
            : String(localized: "\(ext) Document")
    }
}

// MARK: - PDFKit view

struct PDFKitView: UIViewRepresentable {
    let document: PDFDocument

    func makeUIView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.document = document
        return pdfView
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        if uiView.document !== document {
            uiView.document = document
        }
    }
}

// MARK: - Zoomable image view (zero-size safe, re-fits on resize/detent change, clamps zoom scale)

struct ZoomableImageView: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> UIScrollView {
        let scrollView = UIScrollView()
        scrollView.maximumZoomScale = 5.0
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.bouncesZoom = true
        scrollView.delegate = context.coordinator

        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        scrollView.addSubview(imageView)

        context.coordinator.imageView = imageView
        context.coordinator.image = image
        return scrollView
    }

    func updateUIView(_ uiView: UIScrollView, context: Context) {
        if context.coordinator.image !== image {
            context.coordinator.image = image
            context.coordinator.imageView?.image = image
            context.coordinator.lastBoundsSize = .zero
        }
        DispatchQueue.main.async {
            context.coordinator.fitImageIfNeeded(in: uiView)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        weak var imageView: UIImageView?
        var image: UIImage?
        var lastBoundsSize: CGSize = .zero

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            centerImage(in: scrollView)
        }

        func fitImageIfNeeded(in scrollView: UIScrollView) {
            guard let imageView, let image else { return }
            let size = scrollView.bounds.size
            guard size.width > 0, size.height > 0,
                  image.size.width > 0, image.size.height > 0 else { return }
            guard abs(size.width - lastBoundsSize.width) > 0.5 || abs(size.height - lastBoundsSize.height) > 0.5 else {
                return
            }
            lastBoundsSize = size

            imageView.frame = CGRect(origin: .zero, size: image.size)
            scrollView.contentSize = image.size

            let fitScale = min(size.width / image.size.width, size.height / image.size.height)
            scrollView.minimumZoomScale = fitScale
            scrollView.maximumZoomScale = max(5.0, fitScale * 4.0)
            scrollView.zoomScale = fitScale
            centerImage(in: scrollView)
        }

        func centerImage(in scrollView: UIScrollView) {
            guard let imageView else { return }
            let sv = scrollView.bounds.size
            let iv = imageView.frame.size
            scrollView.contentInset = UIEdgeInsets(
                top:    max(0, (sv.height - iv.height) / 2),
                left:   max(0, (sv.width  - iv.width)  / 2),
                bottom: max(0, (sv.height - iv.height) / 2),
                right:  max(0, (sv.width  - iv.width)  / 2)
            )
        }
    }
}

// MARK: - Camera image picker

struct CameraImagePicker: UIViewControllerRepresentable {
    let onImagePicked: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            picker.sourceType = .camera
        } else {
            picker.sourceType = .photoLibrary
        }
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraImagePicker
        init(_ parent: CameraImagePicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImagePicked(image)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
