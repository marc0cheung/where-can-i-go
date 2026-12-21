import SwiftUI

/// Caches pre-baked unit-space SwiftUI `Path`s (with enclave holes) from `world-countries.lodbin`
/// Section 0 — zero GeoJSON parsing and zero main-thread stalls.
@MainActor
@Observable
final class WorldShapeStore {
    static let shared = WorldShapeStore()

    struct CachedShape: Sendable {
        let iso: String
        let unitPath: Path
    }

    private(set) var shapes: [CachedShape] = []
    private var loadTask: Task<Void, Never>?

    func ensureLoaded() async {
        if !shapes.isEmpty { return }
        if let existing = loadTask {
            await existing.value
            return
        }
        let task = Task { @MainActor [weak self] in
            if let metadata = try? await CountryLODArchive.loadMetadata() {
                let built = await Self.buildPaths(from: metadata.flatShapes)
                self?.shapes = built
            }
        }
        loadTask = task
        await task.value
    }

    @concurrent
    private static func buildPaths(from flatShapes: [WorldFlatShape]) async -> [CachedShape] {
        flatShapes.map { CachedShape(iso: $0.iso, unitPath: $0.makeUnitPath()) }
    }
}

/// Flat equirectangular world map that fills visited countries with an accent color.
/// Works inside `ImageRenderer` (using preloaded `shapes` or `WorldShapeStore.shared.shapes`),
/// drawing cached unit-space paths with `eoFill` so enclaves remain cut out.
struct WorldMapView: View {
    let visitedCodes: Set<String>
    var landColor: Color = Color.white.opacity(0.13)
    var visitedColor: Color = Color(red: 0.95, green: 0.61, blue: 0.24)
    /// Optional preloaded shapes (used when rendering synchronously via `ImageRenderer`).
    var preloadedShapes: [WorldShapeStore.CachedShape]? = nil

    private let store = WorldShapeStore.shared

    // Crop the poles (Antarctica) so the map reads like a travel poster.
    private let latTop: Double = 83
    private let latBottom: Double = -56

    var body: some View {
        let shapes = preloadedShapes ?? store.shapes
        Canvas { context, size in
            let scale = CGAffineTransform(scaleX: size.width, y: size.height)
            let eo = FillStyle(eoFill: true)
            var visitedPaths: [Path] = []
            visitedPaths.reserveCapacity(visitedCodes.count)

            for shape in shapes {
                let transformed = shape.unitPath.applying(scale)
                if visitedCodes.contains(shape.iso) {
                    visitedPaths.append(transformed)
                } else {
                    context.fill(transformed, with: .color(landColor), style: eo)
                }
            }
            // Visited countries drawn last so they sit above their neighbors.
            for path in visitedPaths {
                context.fill(path, with: .color(visitedColor), style: eo)
            }
        }
        .aspectRatio(360 / (latTop - latBottom), contentMode: .fit)
        .task {
            if preloadedShapes == nil {
                await store.ensureLoaded()
            }
        }
    }
}
