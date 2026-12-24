import SwiftUI
import UniformTypeIdentifiers

// MARK: - Full-Page Summary + Share

struct TravelSummaryView: View {
    let stats: TravelStats
    var title: LocalizedStringKey = "Where I've Been"
    var allowsSharing = true
    @Environment(\.dismiss) private var dismiss

    @State private var cardTapCount = 0
    @State private var lastCardTap = Date.distantPast
    @State private var showEasterEgg = false
    @State private var showShareOptions = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    TravelPassportCard(stats: stats, title: title)
                        .frame(maxWidth: 400)
                        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .onTapGesture(perform: registerCardTap)
                        .sensoryFeedback(.impact(weight: .light), trigger: cardTapCount) { _, new in new > 0 }
                }
                .padding()
            }
            .fullScreenCover(isPresented: $showEasterEgg) {
                OpenWorldEasterEggView()
            }
            .sheet(isPresented: Binding(
                get: { allowsSharing && showShareOptions },
                set: { showShareOptions = $0 }
            )) {
                TravelCardShareSheet(stats: stats, title: title)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if allowsSharing {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showShareOptions = true
                        } label: {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                    }
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
    }

    private func registerCardTap() {
        let now = Date()
        cardTapCount = now.timeIntervalSince(lastCardTap) < 1.5 ? cardTapCount + 1 : 1
        lastCardTap = now
        if cardTapCount >= 5 {
            cardTapCount = 0
            showEasterEgg = true
        }
    }
}

// MARK: - Share Options

/// What the exported card includes. Hashable so the share image re-renders when it changes.
struct TravelCardContent: Hashable {
    var showsDates = true
    var showsDays = true
    var showsHandle = false
}

/// Backdrop for the full-screen (9:16) story image. Instagram flattens shared photos, so
/// transparency turns black there — the user picks the background in-app instead.
enum TravelCardBackdrop: String, CaseIterable, Identifiable {
    case night, sunset, sand, black, white, custom

    var id: String { rawValue }

    var name: LocalizedStringKey {
        switch self {
        case .night: "Night"
        case .sunset: "Sunset"
        case .sand: "Sand"
        case .black: "Black"
        case .white: "White"
        case .custom: "Custom Colour"
        }
    }

    func gradient(custom: Color) -> LinearGradient {
        let colors: [Color] = switch self {
        case .night: [Color(red: 0.20, green: 0.11, blue: 0.38), Color(red: 0.03, green: 0.10, blue: 0.20)]
        case .sunset: [Color(red: 0.99, green: 0.62, blue: 0.33), Color(red: 0.84, green: 0.27, blue: 0.53)]
        case .sand: [Color(red: 0.97, green: 0.94, blue: 0.88), Color(red: 0.87, green: 0.82, blue: 0.73)]
        case .black: [.black, .black]
        case .white: [.white, .white]
        case .custom: [custom, custom]
        }
        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }
}

/// Stores a user-picked colour in `@AppStorage` as `#RRGGBB`.
enum HexColor {
    static func string(from color: Color) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ v: CGFloat) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
    }

    static func color(from string: String) -> Color? {
        let hex = string.hasPrefix("#") ? String(string.dropFirst()) : string
        guard hex.count == 6,
              hex.allSatisfy(\.isHexDigit),
              let value = UInt32(hex, radix: 16) else { return nil }
        return Color(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

/// The 9:16 story composition (backdrop + centred card). Used both for the live, animated
/// preview and for rendering the shared image, so they always match.
private struct TravelStoryCanvas<Card: View>: View {
    static var size: CGSize { CGSize(width: 450, height: 800) }

    let background: LinearGradient
    let card: Card

    var body: some View {
        ZStack {
            background
            card
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .dynamicTypeSize(.large)
    }
}

/// A rendered travel card exported as PNG (keeps transparency where present).
struct TravelCardShareImage: Transferable {
    let pngData: Data
    let preview: Image

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { $0.pngData }
            .suggestedFileName("Where Can I Go.png")
    }
}

/// Shown after tapping Share: live preview, background + privacy options, then either the
/// system share sheet (story-sized image) or "Copy as Sticker" (transparent PNG for pasting
/// into an Instagram Story, which keeps transparency — no Meta App ID needed).
struct TravelCardShareSheet: View {
    let stats: TravelStats
    let title: LocalizedStringKey
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    // Remembered between shares.
    @AppStorage("travelCardShare.showsDates") private var showsDates = true
    @AppStorage("travelCardShare.showsDays") private var showsDays = true
    @AppStorage("travelCardShare.backdrop") private var backdrop = TravelCardBackdrop.night
    @AppStorage("travelCardShare.customColor") private var customColorHex = "#2A9D8F"
    @State private var storyImage: TravelCardShareImage?
    /// Options the current `storyImage` was rendered with; differs from `renderKey` while stale.
    @State private var renderedKey: RenderKey?
    @State private var renderFailed = false
    @State private var renderAttempt = 0
    @State private var showCopiedAlert = false
    @State private var showStickerErrorAlert = false
    @State private var isCopyingSticker = false
    @State private var stickerCopyTask: Task<Void, Never>?
    @State private var stickerCopyGeneration = 0

    private struct RenderKey: Hashable {
        let content: TravelCardContent
        let backdrop: TravelCardBackdrop
        let customColorHex: String
        let attempt: Int
    }

    private static let previewHeight: CGFloat = 400
    private static let contentAnimationDuration = 0.4

    private var renderKey: RenderKey {
        RenderKey(content: content, backdrop: backdrop, customColorHex: customColorHex, attempt: renderAttempt)
    }

    private var customColor: Color {
        HexColor.color(from: customColorHex) ?? .teal
    }

    private var customColorBinding: Binding<Color> {
        Binding(
            get: { customColor },
            set: { customColorHex = HexColor.string(from: $0) }
        )
    }

    private var backgroundGradient: LinearGradient {
        backdrop.gradient(custom: customColor)
    }

    private var content: TravelCardContent {
        TravelCardContent(showsDates: showsDates, showsDays: showsDays, showsHandle: true)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    livePreview
                        .frame(maxWidth: .infinity)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                Section("Background") {
                    backdropPicker
                    if backdrop == .custom {
                        ColorPicker("Custom Colour", selection: customColorBinding, supportsOpacity: false)
                    }
                }

                Section {
                    if stats.firstTrip != nil {
                        Toggle("Show trip dates", isOn: $showsDates)
                    }
                    Toggle("Show days travelled", isOn: $showsDays)
                } footer: {
                    Text("Your choices are remembered for next time.")
                }

                Section {
                    Button(action: copySticker) {
                        Label("Copy as Sticker", systemImage: "square.on.square")
                    }
                    .disabled(isCopyingSticker)
                } footer: {
                    Text(
                        "Copies just the card with a transparent background. Paste it into an Instagram Story to place it on any colour or photo."
                    )
                }
            }
            .navigationTitle("Share Card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if renderFailed {
                        Button("Retry") {
                            renderFailed = false
                            renderAttempt += 1
                        }
                    } else if let storyImage {
                        // Keep the button in place while re-rendering (swapping it for a spinner
                        // would re-layout the toolbar mid-animation); just disable it until fresh.
                        ShareLink(
                            item: storyImage,
                            preview: SharePreview(Text(title), image: storyImage.preview)
                        ) {
                            Text("Share")
                        }
                        .disabled(renderedKey != renderKey)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                }
            }
            .alert("Sticker Copied", isPresented: $showCopiedAlert) {
                Button("Open Instagram") { openInstagram() }
                Button("OK", role: .cancel) {}
            } message: {
                Text("In Instagram, start a Story, then tap and hold on the screen and choose Paste.")
            }
            .alert("Couldn't Copy Sticker", isPresented: $showStickerErrorAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("The travel card image couldn't be rendered. Please try again.")
            }
            .onChange(of: content) { _, _ in
                cancelStickerCopy()
            }
            .onDisappear {
                cancelStickerCopy()
            }
            // Re-render only when the chosen options change — never inside `body`.
            .task(id: renderKey) {
                let key = renderKey
                renderFailed = false
                // Wait until the preview animation has fully finished (and rapid toggles / colour
                // drags have settled) so the heavy render never competes with animation frames.
                if renderedKey != nil {
                    try? await Task.sleep(for: .seconds(Self.contentAnimationDuration + 0.2))
                    guard !Task.isCancelled else { return }
                }
                await WorldShapeStore.shared.ensureLoaded()
                guard !Task.isCancelled else { return }
                guard let image = await renderStoryImage(shapes: WorldShapeStore.shared.shapes) else {
                    if !Task.isCancelled { renderFailed = true }
                    return
                }
                guard !Task.isCancelled else { return }
                storyImage = image
                renderedKey = key
            }
        }
    }

    /// Live SwiftUI preview (not the rendered PNG) so toggling content animates smoothly.
    private var livePreview: some View {
        let scale = Self.previewHeight / TravelStoryCanvas<EmptyView>.size.height
        return TravelStoryCanvas(
            background: backgroundGradient,
            card: card(shapes: nil)
        )
        .scaleEffect(scale)
        .frame(
            width: TravelStoryCanvas<EmptyView>.size.width * scale,
            height: Self.previewHeight
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(.secondary.opacity(0.25), lineWidth: 1)
        )
        .animation(.spring(duration: Self.contentAnimationDuration), value: content)
        .animation(.easeInOut(duration: 0.25), value: backdrop)
        .accessibilityElement(children: .combine)
    }

    private var backdropPicker: some View {
        HStack(spacing: 10) {
            ForEach(TravelCardBackdrop.allCases) { option in
                Button {
                    withAnimation(.snappy) { backdrop = option }
                } label: {
                    swatch(for: option)
                        .frame(width: 36, height: 36)
                        .padding(3)
                        .overlay(
                            Circle().strokeBorder(Color.accentColor, lineWidth: backdrop == option ? 2.5 : 0)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(option.name))
                .accessibilityAddTraits(backdrop == option ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .sensoryFeedback(.selection, trigger: backdrop)
    }

    @ViewBuilder
    private func swatch(for option: TravelCardBackdrop) -> some View {
        if option == .custom {
            // Rainbow ring signals "pick your own"; centre shows the current custom colour.
            Circle()
                .fill(AngularGradient(
                    colors: [.red, .orange, .yellow, .green, .blue, .purple, .red],
                    center: .center
                ))
                .overlay(Circle().fill(customColor).padding(6))
        } else {
            Circle()
                .fill(option.gradient(custom: customColor))
                .overlay(Circle().strokeBorder(.secondary.opacity(0.3), lineWidth: 1))
        }
    }

    private func card(shapes: [WorldShapeStore.CachedShape]?) -> some View {
        TravelPassportCard(stats: stats, title: title, preloadedShapes: shapes, content: content)
            .frame(width: 380)
            .shadow(color: .black.opacity(0.3), radius: 16, y: 8)
    }

    /// Full-screen 1080×1920 story image: card centred on the chosen backdrop, so it fills an
    /// Instagram Story edge to edge and never needs a background change inside Instagram.
    /// Rasterising must happen on the main actor, but the expensive PNG encode runs off it.
    private func renderStoryImage(shapes: [WorldShapeStore.CachedShape]) async -> TravelCardShareImage? {
        let canvas = TravelStoryCanvas<EmptyView>.size
        let renderer = ImageRenderer(
            content: TravelStoryCanvas(background: backgroundGradient, card: card(shapes: shapes))
        )
        renderer.isOpaque = true
        renderer.scale = 1080 / canvas.width
        guard let uiImage = renderer.uiImage else { return nil }
        let png = await Task.detached(priority: .userInitiated) { uiImage.pngData() }.value
        guard let png else { return nil }
        return TravelCardShareImage(pngData: png, preview: Image(uiImage: uiImage))
    }

    /// Card only, on a **transparent** canvas — for pasting as an Instagram sticker.
    private func renderStickerPNG() async -> Data? {
        await WorldShapeStore.shared.ensureLoaded()
        guard !Task.isCancelled else { return nil }
        let renderer = ImageRenderer(
            content: card(shapes: WorldShapeStore.shared.shapes)
                .padding(24)
                .dynamicTypeSize(.large)
        )
        renderer.isOpaque = false
        renderer.scale = 3
        guard let uiImage = renderer.uiImage else { return nil }
        return await Task.detached(priority: .userInitiated) { uiImage.pngData() }.value
    }

    private func cancelStickerCopy() {
        stickerCopyGeneration += 1
        stickerCopyTask?.cancel()
        stickerCopyTask = nil
        isCopyingSticker = false
    }

    private func copySticker() {
        guard !isCopyingSticker else { return }
        stickerCopyGeneration += 1
        let generation = stickerCopyGeneration
        isCopyingSticker = true
        stickerCopyTask = Task {
            defer {
                if stickerCopyGeneration == generation {
                    isCopyingSticker = false
                    stickerCopyTask = nil
                }
            }
            guard let png = await renderStickerPNG() else {
                if !Task.isCancelled, stickerCopyGeneration == generation {
                    showStickerErrorAlert = true
                }
                return
            }
            guard !Task.isCancelled, stickerCopyGeneration == generation else { return }
            UIPasteboard.general.setData(png, forPasteboardType: UTType.png.identifier)
            showCopiedAlert = true
        }
    }

    private func openInstagram() {
        guard let url = URL(string: "instagram://story-camera") else { return }
        openURL(url) { accepted in
            if !accepted, let web = URL(string: "https://www.instagram.com/") {
                openURL(web)
            }
        }
    }
}

// MARK: - Exportable Passport Card

struct TravelPassportCard: View {
    let stats: TravelStats
    let title: LocalizedStringKey
    var preloadedShapes: [WorldShapeStore.CachedShape]? = nil
    var content = TravelCardContent()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            WorldMapView(visitedCodes: stats.visitedCodes, preloadedShapes: preloadedShapes)
                .padding(.horizontal, 4)
                .padding(.top, 4)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .textCase(.uppercase)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(2)
                HStack(alignment: .top, spacing: 16) {
                    countBlock(stats.countryCount, stats.countryCount == 1 ? "country" : "countries")
                    countBlock(stats.tripCount, stats.tripCount == 1 ? "trip" : "trips")
                }
            }

            if !stats.flags.isEmpty {
                FlagWrap(flags: Array(stats.flags.prefix(30)))
            }

            HStack(spacing: 12) {
                statBlock("\(stats.continentCount)", "Continents")
                if content.showsDays {
                    statBlock("\(stats.totalDays)", "Days")
                }
            }

            if content.showsDates, let first = stats.firstTrip {
                HStack(alignment: .top, spacing: 32) {
                    labeledDate("First trip", first)
                    if let last = stats.lastTrip {
                        labeledDate("Latest trip", last)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Tracked with Where Can I Go?")
                if content.showsHandle {
                    Text(verbatim: "@\(AppInfo.instagramHandle)")
                        .fontWeight(.semibold)
                }
            }
            .font(.caption2)
            .foregroundStyle(.white.opacity(0.5))
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: TravelCardPalette.colors,
                startPoint: .topLeading, endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
    }

    private func countBlock(_ value: Int, _ label: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value, format: .number)
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(label)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func statBlock(_ value: String, _ label: LocalizedStringResource) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title2.weight(.bold)).foregroundStyle(.white)
            Text(label)
                .textCase(.uppercase)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func labeledDate(_ label: LocalizedStringResource, _ date: Date) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .textCase(.uppercase)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.7))
            Text(date.formatted(date: .abbreviated, time: .omitted))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct FlagWrap: View {
    let flags: [String]

    var body: some View {
        let columns = [GridItem(.adaptive(minimum: 26), spacing: 4)]
        LazyVGrid(columns: columns, alignment: .leading, spacing: 4) {
            ForEach(Array(flags.enumerated()), id: \.offset) { _, flag in
                Text(flag).font(.title3)
            }
        }
        .accessibilityHidden(true)
    }
}
