import SwiftUI

struct ProfilePhotoSelection: Identifiable, @unchecked Sendable {
    let id = UUID()
    let image: UIImage
    let sourceData: Data
    let crop: ProfilePhotoCrop?
}

struct ProfilePhotoEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let image: UIImage
    let onChoose: (Data, ProfilePhotoCrop) -> Void

    @State private var zoom: CGFloat
    /// Offset relative to the crop circle diameter, so it survives layout changes.
    @State private var offset: CGSize
    @State private var dragStartOffset: CGSize?
    @State private var pinchStartZoom: CGFloat?
    @State private var cropDiameter: CGFloat = 1
    @State private var isExporting = false
    @State private var photoError: String?

    init(
        image: UIImage, initialCrop: ProfilePhotoCrop?,
        onChoose: @escaping (Data, ProfilePhotoCrop) -> Void
    ) {
        self.image = image
        self.onChoose = onChoose
        _zoom = State(initialValue: min(max(CGFloat(initialCrop?.zoom ?? 1), 1), 6))
        _offset = State(
            initialValue: CGSize(
                width: initialCrop?.offsetX ?? 0, height: initialCrop?.offsetY ?? 0))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                GeometryReader { geometry in
                    let diameter = max(1, min(geometry.size.width, geometry.size.height) - 32)
                    let currentOffset = clampedOffset(
                        CGSize(width: offset.width * diameter, height: offset.height * diameter),
                        diameter: diameter, zoom: zoom)
                    let size = displayedSize(diameter: diameter, zoom: zoom)

                    ZStack {
                        Color.black
                        Image(uiImage: image)
                            .resizable()
                            .frame(width: size.width, height: size.height)
                            .position(
                                x: geometry.size.width / 2 + currentOffset.width,
                                y: geometry.size.height / 2 + currentOffset.height)

                        Path { path in
                            path.addRect(CGRect(origin: .zero, size: geometry.size))
                            path.addEllipse(
                                in: CGRect(
                                    x: (geometry.size.width - diameter) / 2,
                                    y: (geometry.size.height - diameter) / 2,
                                    width: diameter, height: diameter))
                        }
                        .fill(.black.opacity(0.6), style: FillStyle(eoFill: true))
                        .allowsHitTesting(false)

                        Circle()
                            .stroke(.white.opacity(0.5), lineWidth: 1)
                            .frame(width: diameter, height: diameter)
                            .allowsHitTesting(false)
                    }
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
                    .contentShape(Rectangle())
                    // Separate drag & magnify gestures so lifting one finger never discards zoom or snaps back.
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                let base = dragStartOffset ?? offset
                                if dragStartOffset == nil { dragStartOffset = base }
                                offset = normalizedOffset(
                                    CGSize(
                                        width: base.width * diameter + value.translation.width,
                                        height: base.height * diameter + value.translation.height
                                    ),
                                    diameter: diameter,
                                    zoom: zoom
                                )
                            }
                            .onEnded { _ in
                                dragStartOffset = nil
                            }
                    )
                    .simultaneousGesture(
                        MagnifyGesture()
                            .onChanged { value in
                                let baseZoom = pinchStartZoom ?? zoom
                                if pinchStartZoom == nil { pinchStartZoom = baseZoom }
                                let nextZoom = clampedZoom(baseZoom * value.magnification)
                                let ratio = zoom > 0 ? nextZoom / zoom : 1
                                zoom = nextZoom
                                offset = normalizedOffset(
                                    CGSize(
                                        width: offset.width * diameter * ratio,
                                        height: offset.height * diameter * ratio
                                    ),
                                    diameter: diameter,
                                    zoom: nextZoom
                                )
                            }
                            .onEnded { _ in
                                pinchStartZoom = nil
                            }
                    )
                    .accessibilityLabel("Photo crop preview")
                    .accessibilityHint("Drag to move the photo. Pinch to scale.")
                    .onChange(of: diameter, initial: true) { _, newDiameter in
                        cropDiameter = newDiameter
                        offset = normalizedOffset(
                            pointOffset(diameter: newDiameter), diameter: newDiameter, zoom: zoom)
                    }
                }
                VStack(spacing: 16) {
                    Slider(value: $zoom, in: 1...6) {
                        Text("Photo zoom")
                    }
                    .onChange(of: zoom) { _, newZoom in
                        offset = normalizedOffset(
                            pointOffset(diameter: cropDiameter), diameter: cropDiameter,
                            zoom: newZoom)
                    }
                    HStack {
                        Button("Cancel") { dismiss() }
                            .disabled(isExporting)
                        Spacer()
                        if isExporting {
                            ProgressView()
                        } else {
                            Button("Choose") {
                                choose(diameter: cropDiameter)
                            }
                            .fontWeight(.semibold)
                            .disabled(image.size.width <= 0 || image.size.height <= 0)
                        }
                    }
                    .frame(minHeight: 44)
                }
                .padding()
                .background(.black)
            }
            .background(.black)
            .navigationTitle("Move & Scale")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .optionalErrorAlert($photoError, title: "Unable to Save Photo")
        }
        .environment(\.colorScheme, .dark)
        .presentationBackground(.black)
        .tint(.white)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled()
    }

    private func clampedZoom(_ value: CGFloat) -> CGFloat {
        min(max(value, 1), 6)
    }

    private func displayedSize(diameter: CGFloat, zoom: CGFloat) -> CGSize {
        guard image.size.width > 0, image.size.height > 0, diameter > 0 else {
            return CGSize(width: max(1, diameter), height: max(1, diameter))
        }
        let scale = max(diameter / image.size.width, diameter / image.size.height) * zoom
        return CGSize(width: image.size.width * scale, height: image.size.height * scale)
    }

    private func clampedOffset(_ value: CGSize, diameter: CGFloat, zoom: CGFloat) -> CGSize {
        let size = displayedSize(diameter: diameter, zoom: zoom)
        let limitX = max(0, (size.width - diameter) / 2)
        let limitY = max(0, (size.height - diameter) / 2)
        return CGSize(
            width: min(max(value.width, -limitX), limitX),
            height: min(max(value.height, -limitY), limitY))
    }

    private func pointOffset(diameter: CGFloat) -> CGSize {
        CGSize(width: offset.width * diameter, height: offset.height * diameter)
    }

    private func normalizedOffset(_ value: CGSize, diameter: CGFloat, zoom: CGFloat) -> CGSize {
        guard diameter > 0 else { return .zero }
        let clamped = clampedOffset(value, diameter: diameter, zoom: zoom)
        return CGSize(width: clamped.width / diameter, height: clamped.height / diameter)
    }

    private func choose(diameter: CGFloat) {
        guard diameter > 0, image.size.width > 0, image.size.height > 0, !isExporting else { return }
        let size = displayedSize(diameter: diameter, zoom: zoom)
        let position = clampedOffset(pointOffset(diameter: diameter), diameter: diameter, zoom: zoom)
        let currentZoom = zoom
        let sourceImage = image
        let crop = ProfilePhotoCrop(
            zoom: Double(currentZoom),
            offsetX: Double(position.width / diameter),
            offsetY: Double(position.height / diameter)
        )
        isExporting = true
        Task {
            defer { isExporting = false }
            do {
                let data = try await Self.renderCrop(
                    image: sourceImage,
                    diameter: diameter,
                    displayedSize: size,
                    position: position
                )
                onChoose(data, crop)
            } catch {
                photoError = error.localizedDescription
            }
        }
    }

    @concurrent
    private static func renderCrop(
        image: UIImage,
        diameter: CGFloat,
        displayedSize size: CGSize,
        position: CGSize
    ) async throws -> Data {
        let outputSide: CGFloat = 512
        let scale = outputSide / diameter
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(
            size: CGSize(width: outputSide, height: outputSide), format: format)
        let cropped = renderer.image { context in
            UIColor.black.setFill()
            context.fill(CGRect(x: 0, y: 0, width: outputSide, height: outputSide))
            image.draw(
                in: CGRect(
                    x: (diameter / 2 + position.width - size.width / 2) * scale,
                    y: (diameter / 2 + position.height - size.height / 2) * scale,
                    width: size.width * scale, height: size.height * scale))
        }
        guard let data = cropped.jpegData(compressionQuality: 0.85) else {
            throw ProfilePhotoError.invalidImage
        }
        return data
    }
}
