import MapKit
import OSLog
import SwiftUI

nonisolated enum CountryCameraFraming {
    private static let earthRadiusMeters: Double = 6_371_000.0
    private static let tanHalfVerticalFOV: Double = tan(15.5 * .pi / 180.0)
    private static let metersPerDegreeLatitude: Double = 111_320.0
    static let minDistance: Double = 2_200_000.0
    static let maxDistance: Double = 28_000_000.0
    static let maxCameraLatitude: Double = 85.0

    /// Normalizes any longitude in degrees to the closed interval `[-180, 180]`.
    static func normalizedLongitude(_ degrees: Double) -> Double {
        guard degrees.isFinite else { return 0.0 }
        var lon = degrees.truncatingRemainder(dividingBy: 360.0)
        if lon > 180.0 { lon -= 360.0 }
        if lon < -180.0 { lon += 360.0 }
        return lon
    }

    private static func isValidRect(_ rect: MKMapRect) -> Bool {
        !rect.isNull
            && rect.origin.x.isFinite && rect.origin.y.isFinite
            && rect.size.width.isFinite && rect.size.height.isFinite
            && rect.size.width >= 0.0 && rect.size.height >= 0.0
    }

    /// Deterministically expands `mainRect` with nearby sibling polygons using fixed-point
    /// iteration sorted by descending area then origin, avoiding order-dependent chaining.
    static func combinedFramingRect(mainRect: MKMapRect, candidateRects: [MKMapRect]) -> MKMapRect {
        guard isValidRect(mainRect) else { return mainRect }
        let maxGap = min(
            max(mainRect.width, mainRect.height) * 0.65,
            CountryGeometry.mapPoints(fromDegrees: 8.0)
        )
        let maxTotalWidth = CountryGeometry.mapPoints(fromDegrees: 140.0)
        let sorted = candidateRects
            .filter(isValidRect)
            .sorted { lhs, rhs in
                let lhsArea = lhs.size.width * lhs.size.height
                let rhsArea = rhs.size.width * rhs.size.height
                if lhsArea != rhsArea { return lhsArea > rhsArea }
                if lhs.origin.x != rhs.origin.x { return lhs.origin.x < rhs.origin.x }
                if lhs.origin.y != rhs.origin.y { return lhs.origin.y < rhs.origin.y }
                if lhs.size.width != rhs.size.width { return lhs.size.width > rhs.size.width }
                return lhs.size.height > rhs.size.height
            }

        var combined = mainRect
        var didExpand = true
        while didExpand {
            didExpand = false
            for rect in sorted {
                guard combined.insetBy(dx: -maxGap, dy: -maxGap).intersects(rect) else { continue }
                let candidate = combined.union(rect)
                guard candidate.width <= maxTotalWidth, !MKMapRectEqualToRect(candidate, combined) else { continue }
                combined = candidate
                didExpand = true
            }
        }
        return combined
    }

    /// Exact Earth central angle (radians) subtended from camera nadir to a point at
    /// `screenHeightFraction` of full screen height from center.
    static func centralAngle(distance: Double, screenHeightFraction: Double) -> Double {
        guard distance.isFinite, screenHeightFraction.isFinite else { return 0.0 }
        let safeDistance = max(0.0, distance)
        let alpha = atan(2.0 * abs(screenHeightFraction) * tanHalfVerticalFOV)
        let sinTerm = ((earthRadiusMeters + safeDistance) / earthRadiusMeters) * sin(alpha)
        if !sinTerm.isFinite || sinTerm >= 1.0 {
            return max(0.0, .pi / 2.0 - alpha)
        }
        return asin(sinTerm) - alpha
    }

    /// Solves the inverse spherical camera equation for distance so `meters` fills
    /// `fillRatio` of `availableFractionOfFullHeight` of the full screen height.
    static func distanceForSpan(meters: Double, availableFractionOfFullHeight: Double, fillRatio: Double) -> Double {
        guard meters.isFinite, availableFractionOfFullHeight.isFinite, fillRatio.isFinite else {
            return minDistance
        }
        let safeMeters = max(0.0, meters)
        let halfArc = min((safeMeters / 2.0) / earthRadiusMeters, 55.0 * .pi / 180.0)
        let halfScreenFraction = 0.5 * max(0.0, availableFractionOfFullHeight) * max(0.0, fillRatio)
        let alpha = atan(2.0 * halfScreenFraction * tanHalfVerticalFOV)
        let sinAlpha = sin(alpha)
        guard alpha > 1e-9, sinAlpha > 1e-9 else { return maxDistance }
        let computed = earthRadiusMeters * (sin(halfArc + alpha) / sinAlpha - 1.0)
        guard computed.isFinite else { return maxDistance }
        return max(0.0, computed)
    }

    static func framing(
        for rect: MKMapRect,
        viewportSize: CGSize,
        safeAreaInsets: UIEdgeInsets,
        bottomOcclusion: CGFloat,
        isLandscapeOrRegular: Bool
    ) -> (targetCoordinate: CLLocationCoordinate2D, cameraCenterLat: Double, distance: Double) {
        guard isValidRect(rect) else {
            return (
                targetCoordinate: CLLocationCoordinate2D(latitude: 0, longitude: 0),
                cameraCenterLat: 0,
                distance: minDistance
            )
        }

        let northLat = MKMapPoint(x: rect.midX, y: rect.minY).coordinate.latitude
        let southLat = MKMapPoint(x: rect.midX, y: rect.maxY).coordinate.latitude
        let westLon = MKMapPoint(x: rect.minX, y: rect.midY).coordinate.longitude
        let widthDegrees = min(360.0, max(0.0, rect.width / MKMapSize.world.width * 360.0))
        let midLat = (northLat + southLat) / 2.0
        let midLon = normalizedLongitude(westLon + widthDegrees / 2.0)

        guard midLat.isFinite, midLon.isFinite, northLat.isFinite, southLat.isFinite else {
            return (
                targetCoordinate: CLLocationCoordinate2D(latitude: 0, longitude: 0),
                cameraCenterLat: 0,
                distance: minDistance
            )
        }

        let heightMeters = abs(northLat - southLat) * metersPerDegreeLatitude
        let crossesEquator = (southLat <= 0.0 && northLat >= 0.0) || (northLat <= 0.0 && southLat >= 0.0)
        let widthLatCosine = crossesEquator
            ? 1.0
            : max(cos(southLat * .pi / 180.0), cos(northLat * .pi / 180.0), 0.15)
        let widthMeters = widthDegrees * metersPerDegreeLatitude * widthLatCosine

        let fullHeight = viewportSize.height.isFinite && viewportSize.height > 0
            ? Double(viewportSize.height)
            : 852.0
        let fullWidth = viewportSize.width.isFinite && viewportSize.width > 0
            ? Double(viewportSize.width)
            : 393.0
        let safeTop = safeAreaInsets.top.isFinite ? max(0.0, Double(safeAreaInsets.top)) : 0.0
        let safeBottom = safeAreaInsets.bottom.isFinite ? max(0.0, Double(safeAreaInsets.bottom)) : 0.0
        let safeOcclusion = bottomOcclusion.isFinite ? max(0.0, Double(bottomOcclusion)) : 0.0

        let topInset = safeTop + 12.0
        let bottomInset = isLandscapeOrRegular ? (safeBottom + 24.0) : (safeBottom + safeOcclusion)
        let availableHeight = (fullHeight - bottomInset) - topInset
        let framingHeight = max(120.0, availableHeight)
        let visibleWidth = max(120.0, fullWidth - 32.0)

        let dHeight = distanceForSpan(
            meters: heightMeters,
            availableFractionOfFullHeight: framingHeight / fullHeight,
            fillRatio: 0.72
        )
        let dWidth = distanceForSpan(
            meters: widthMeters,
            availableFractionOfFullHeight: visibleWidth / fullHeight,
            fillRatio: 0.78
        )
        let distance = min(max(max(dHeight, dWidth), minDistance), maxDistance)

        let latOffset: Double
        if isLandscapeOrRegular {
            latOffset = 0.0
        } else {
            let visibleCenterY: Double
            if availableHeight > 0.0 {
                let desiredY = topInset + availableHeight * 0.53
                visibleCenterY = min(max(desiredY, topInset), fullHeight - bottomInset)
            } else {
                // Sheet covers or exceeds viewport; keep target pinned near the top safe area.
                visibleCenterY = min(topInset, fullHeight * 0.5)
            }
            let shiftUpFraction = (fullHeight * 0.5 - visibleCenterY) / fullHeight
            let sign = shiftUpFraction >= 0 ? 1.0 : -1.0
            latOffset = -centralAngle(distance: distance, screenHeightFraction: shiftUpFraction) * (180.0 / .pi) * sign
        }
        let cameraCenterLat = min(max(midLat + latOffset, -maxCameraLatitude), maxCameraLatitude)

        return (
            targetCoordinate: CLLocationCoordinate2D(latitude: midLat, longitude: midLon),
            cameraCenterLat: cameraCenterLat,
            distance: distance
        )
    }
}

/// MapKit-backed choropleth of the world. Each country polygon is filled with the
/// color of the matching `VisaCategory` for the currently-selected passport.
struct CountryMapView: UIViewRepresentable {
    @Environment(AppState.self) var appState
    var bottomOcclusionHeight: CGFloat = 0
    var onGeometryLoaded: () -> Void = {}
    var onCountryTapped: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(appState: appState, bottomOcclusionHeight: bottomOcclusionHeight, onGeometryLoaded: onGeometryLoaded)
    }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator

        map.preferredConfiguration = MKHybridMapConfiguration(elevationStyle: .realistic)
        map.pointOfInterestFilter = .excludingAll
        map.showsCompass = false
        map.showsScale = false
        map.isRotateEnabled = true
        map.isPitchEnabled = true

        map.setCameraBoundary(nil, animated: false)
        map.setCameraZoomRange(nil, animated: false)

        let worldCamera = MKMapCamera(
            lookingAtCenter: CLLocationCoordinate2D(latitude: 20, longitude: 20),
            fromDistance: 35_000_000,
            pitch: 0,
            heading: 0
        )
        map.setCamera(worldCamera, animated: false)

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tap.cancelsTouchesInView = false
        tap.delegate = context.coordinator
        map.addGestureRecognizer(tap)

        context.coordinator.loadInitialArchive(into: map)
        return map
    }

    func updateUIView(_ uiView: MKMapView, context: Context) {
        context.coordinator.appState = appState
        context.coordinator.bottomOcclusionHeight = bottomOcclusionHeight
        context.coordinator.onGeometryLoaded = onGeometryLoaded
        context.coordinator.onCountryTapped = onCountryTapped
        context.coordinator.refreshOverlayColors(on: uiView)
        context.coordinator.handleDiceSpinTargetIfNeeded(appState.diceSpinTarget, in: uiView)
    }

    static func dismantleUIView(_ uiView: MKMapView, coordinator: Coordinator) {
        coordinator.stop(mapView: uiView)
        uiView.delegate = nil
    }

    // MARK: - Coordinator

    final class Coordinator: NSObject, MKMapViewDelegate, UIGestureRecognizerDelegate {
        private static let logger = Logger(subsystem: "com.marcocheung.whereCanIGo", category: "CountryMap")
        var appState: AppState
        var bottomOcclusionHeight: CGFloat
        var onGeometryLoaded: () -> Void
        var onCountryTapped: () -> Void = {}
        private var geometryTask: Task<Void, Never>?
        private var lodLoadTasks: [Int: Task<Void, Never>] = [:]
        private var memoryWarningObserver: NSObjectProtocol?
        private var isLoadingGeometry = true

        private var lastVisaSignature: Int? = nil
        private var lastVisitSignature: Int? = nil
        private var lastSelectedCode: String? = nil
        private var categoryByISO3: [String: VisaCategory] = [:]
        private var visitedCodes: Set<String> = []
        private var visitedAnnotationsByCode: [String: VisitedAnnotation] = [:]

        private static let visitedMarkerImage: UIImage = {
            let size = CGSize(width: 20, height: 20)
            let amber = UIColor(red: 0.95, green: 0.61, blue: 0.24, alpha: 1.0)
            return UIGraphicsImageRenderer(size: size).image { _ in
                let rect = CGRect(origin: .zero, size: size).insetBy(dx: 1.5, dy: 1.5)
                amber.setFill()
                UIBezierPath(ovalIn: rect).fill()
                let check = UIBezierPath()
                check.lineWidth = 2
                check.lineCapStyle = .round
                check.lineJoinStyle = .round
                check.move(to: CGPoint(x: size.width * 0.30, y: size.height * 0.52))
                check.addLine(to: CGPoint(x: size.width * 0.44, y: size.height * 0.67))
                check.addLine(to: CGPoint(x: size.width * 0.72, y: size.height * 0.34))
                UIColor.white.setStroke()
                check.stroke()
                UIColor.white.withAlphaComponent(0.9).setStroke()
                let ring = UIBezierPath(ovalIn: rect)
                ring.lineWidth = 1.5
                ring.stroke()
            }
        }()

        private static let borderColor = UIColor.white.withAlphaComponent(0.7)
        private static let fillColors: [VisaCategory: UIColor] = Dictionary(
            uniqueKeysWithValues: VisaCategory.allCases.map { ($0, UIColor($0.color)) })
        private var rendererCache: [ObjectIdentifier: MKOverlayPathRenderer] = [:]

        // MARK: Level of detail (lazy per-level with O(1) ISO index)
        private var metaByISO: [String: CountryVisualMeta] = [:]
        private var levelOverlays: [Int: [MKOverlay]] = [:]
        private var levelOverlaysByISO: [Int: [String: [MKOverlay]]] = [:]
        private var levelTolerances: [Double] = []
        private var currentLevel = 0
        private var retiringLevel: Int?
        private var retireWorkItem: DispatchWorkItem?
        private let retireDelay: TimeInterval = 0.25
        private let maxToleranceInPoints = 0.5
        private let minToleranceInPoints = 0.18

        // MARK: Selection highlight
        private var highlightOverlays: [MKOverlay] = []

        // MARK: Dice spin state (CADisplayLink for smooth 60/120 Hz ProMotion)
        private var lastDiceSpinTarget: String? = nil
        private var spinDisplayLink: CADisplayLink?
        private var spinStartTime: CFTimeInterval = 0
        private let spinDuration: CFTimeInterval = 2.5
        private var spinStartLon: Double = 0
        private var spinStartLat: Double = 20
        private var spinStartDistance: Double = 35_000_000
        private var spinStartPitch: CGFloat = 0
        private var spinStartHeading: CLLocationDirection = 0
        private var spinEndDistance: Double = CountryCameraFraming.maxDistance
        private var spinTotalLonTravel: Double = 0
        private var spinTargetCode: String = ""
        private var spinEndCameraLat: Double = 20
        private weak var spinMapView: MKMapView?
        private var savedInteractionEnabled = true

        init(appState: AppState, bottomOcclusionHeight: CGFloat, onGeometryLoaded: @escaping () -> Void) {
            self.appState = appState
            self.bottomOcclusionHeight = bottomOcclusionHeight
            self.onGeometryLoaded = onGeometryLoaded
            super.init()
            memoryWarningObserver = NotificationCenter.default.addObserver(
                forName: UIApplication.didReceiveMemoryWarningNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.evictInactiveLevels()
                }
            }
        }

        deinit {
            geometryTask?.cancel()
            for task in lodLoadTasks.values { task.cancel() }
            spinDisplayLink?.invalidate()
            retireWorkItem?.cancel()
            if let memoryWarningObserver {
                NotificationCenter.default.removeObserver(memoryWarningObserver)
            }
        }

        func stop(mapView: MKMapView) {
            geometryTask?.cancel()
            geometryTask = nil
            for task in lodLoadTasks.values { task.cancel() }
            lodLoadTasks.removeAll()
            cancelSpin(restoreInteraction: true)
            retireWorkItem?.cancel()
            retireWorkItem = nil
            mapView.removeOverlays(mapView.overlays)
            mapView.removeAnnotations(Array(visitedAnnotationsByCode.values))
            rendererCache.removeAll()
            highlightOverlays.removeAll()
            visitedAnnotationsByCode.removeAll()
            levelOverlays.removeAll()
            levelOverlaysByISO.removeAll()
        }

        private func evictInactiveLevels() {
            let keep = Set([currentLevel, retiringLevel].compactMap { $0 })
            for level in Array(levelOverlays.keys) where !keep.contains(level) {
                levelOverlays.removeValue(forKey: level)
                levelOverlaysByISO.removeValue(forKey: level)
            }
            CountryLODArchive.clearCache()
        }

        // MARK: - UIGestureRecognizerDelegate (preserve MapKit double-tap-to-zoom)

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRequireFailureOf otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            if let otherTap = otherGestureRecognizer as? UITapGestureRecognizer,
               otherTap.numberOfTapsRequired == 2 {
                return true
            }
            return false
        }

        // MARK: - Country geometry lookups

        private var currentLevelOverlays: [MKOverlay] {
            levelOverlays[currentLevel] ?? []
        }

        private func indexOverlays(_ overlays: [MKOverlay]) -> [String: [MKOverlay]] {
            var map: [String: [MKOverlay]] = [:]
            for overlay in overlays {
                if let iso = (overlay as? MKShape)?.title {
                    map[iso, default: []].append(overlay)
                }
            }
            return map
        }

        nonisolated private static func polygons(of overlay: MKOverlay) -> [MKPolygon] {
            if let multi = overlay as? MKMultiPolygon { return multi.polygons }
            if let polygon = overlay as? MKPolygon { return [polygon] }
            return []
        }

        func centroid(for isoCode: String) -> CLLocationCoordinate2D? {
            metaByISO[isoCode]?.center
        }

        /// Builds a framing rect starting from the country's main polygon and unioning
        /// nearby sibling polygons (e.g., Japan/NZ/Italy/Indonesia archipelagos) while
        /// rejecting far-flung overseas territories and antimeridian wraparound.
        private func framingRect(for isoCode: String) -> MKMapRect? {
            guard let mainRect = metaByISO[isoCode]?.mainBoundingRect else { return nil }
            var candidateRects: [MKMapRect] = []
            if let overlays = levelOverlaysByISO[currentLevel]?[isoCode] {
                for overlay in overlays {
                    for polygon in Self.polygons(of: overlay) {
                        candidateRects.append(polygon.boundingMapRect)
                    }
                }
            }
            return CountryCameraFraming.combinedFramingRect(mainRect: mainRect, candidateRects: candidateRects)
        }

        // MARK: - Dice spin animation

        func handleDiceSpinTargetIfNeeded(_ target: String?, in mapView: MKMapView) {
            guard !isLoadingGeometry else { return }
            if let target {
                guard target != lastDiceSpinTarget else { return }
                lastDiceSpinTarget = target
                if let rect = framingRect(for: target) {
                    startSpinAnimation(toRect: rect, targetCode: target, in: mapView)
                } else if let coordinate = centroid(for: target) {
                    startSpinAnimation(toCoordinate: coordinate, targetCode: target, in: mapView)
                } else {
                    // Never mutate @Observable state synchronously inside updateUIView.
                    Task { @MainActor [weak self, weak mapView] in
                        guard let self else { return }
                        self.appState.selectCountry(code: target)
                        if let mapView { self.refreshOverlayColors(on: mapView) }
                        self.appState.diceSpinTarget = nil
                        self.lastDiceSpinTarget = nil
                    }
                }
            } else {
                // Cancel any in-flight spin if target is cleared externally (e.g. backup restore).
                if isSpinning {
                    cancelSpin(restoreInteraction: true)
                }
                lastDiceSpinTarget = nil
            }
        }

        private func startSpinAnimation(toRect rect: MKMapRect,
                                        targetCode: String,
                                        in mapView: MKMapView) {
            let isLandscape = mapView.bounds.width > mapView.bounds.height && mapView.bounds.width > 500
            let isRegularWidth = mapView.traitCollection.horizontalSizeClass == .regular
            let framing = CountryCameraFraming.framing(
                for: rect,
                viewportSize: mapView.bounds.size,
                safeAreaInsets: mapView.safeAreaInsets,
                bottomOcclusion: bottomOcclusionHeight,
                isLandscapeOrRegular: isLandscape || isRegularWidth
            )
            startSpinAnimation(
                toCoordinate: framing.targetCoordinate,
                cameraCenterLat: framing.cameraCenterLat,
                endDistance: framing.distance,
                targetCode: targetCode,
                in: mapView
            )
        }

        private func startSpinAnimation(toCoordinate coordinate: CLLocationCoordinate2D,
                                        targetCode: String,
                                        in mapView: MKMapView) {
            startSpinAnimation(
                toCoordinate: coordinate,
                cameraCenterLat: min(
                    max(coordinate.latitude, -CountryCameraFraming.maxCameraLatitude),
                    CountryCameraFraming.maxCameraLatitude
                ),
                endDistance: CountryCameraFraming.minDistance,
                targetCode: targetCode,
                in: mapView
            )
        }

        private func startSpinAnimation(toCoordinate coordinate: CLLocationCoordinate2D,
                                        cameraCenterLat: Double,
                                        endDistance: Double,
                                        targetCode: String,
                                        in mapView: MKMapView) {
            cancelSpin(restoreInteraction: true)

            let cam = mapView.camera
            spinStartTime = CACurrentMediaTime()
            spinStartLon = cam.centerCoordinate.longitude
            spinStartLat = cam.centerCoordinate.latitude
            spinStartDistance = cam.centerCoordinateDistance
            spinStartPitch = cam.pitch
            spinStartHeading = cam.heading
            spinEndDistance = endDistance
            spinEndCameraLat = cameraCenterLat
            spinTargetCode = targetCode
            spinMapView = mapView
            savedInteractionEnabled = mapView.isUserInteractionEnabled
            mapView.isUserInteractionEnabled = false

            var lonDelta = coordinate.longitude - spinStartLon
            while lonDelta > 180 { lonDelta -= 360 }
            while lonDelta < -180 { lonDelta += 360 }
            spinTotalLonTravel = 2 * 360 + lonDelta

            let link = CADisplayLink(target: self, selector: #selector(spinTick))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 60)
            link.add(to: .main, forMode: .common)
            spinDisplayLink = link
        }

        private func cancelSpin(restoreInteraction: Bool) {
            spinDisplayLink?.invalidate()
            spinDisplayLink = nil
            if restoreInteraction, let mapView = spinMapView {
                mapView.isUserInteractionEnabled = savedInteractionEnabled
            }
            spinMapView = nil
        }

        @objc private func spinTick() {
            guard let mapView = spinMapView else {
                cancelSpin(restoreInteraction: false)
                return
            }

            let elapsed = CACurrentMediaTime() - spinStartTime
            let t = min(elapsed / spinDuration, 1.0)
            let ease = 1.0 - pow(1.0 - t, 3.0)

            let lon = spinStartLon + spinTotalLonTravel * ease
            let lat = spinStartLat + (spinEndCameraLat - spinStartLat) * ease
            let distance = spinStartDistance + (spinEndDistance - spinStartDistance) * ease
            let pitch = spinStartPitch * CGFloat(1.0 - ease)
            let heading = spinStartHeading * (1.0 - ease)

            var wrappedLon = lon.truncatingRemainder(dividingBy: 360)
            if wrappedLon > 180 { wrappedLon -= 360 }
            if wrappedLon < -180 { wrappedLon += 360 }

            let camera = MKMapCamera(
                lookingAtCenter: CLLocationCoordinate2D(latitude: lat, longitude: wrappedLon),
                fromDistance: max(distance, 1_000_000),
                pitch: pitch,
                heading: heading
            )
            mapView.setCamera(camera, animated: false)

            guard t >= 1.0 else { return }
            let targetCode = spinTargetCode
            cancelSpin(restoreInteraction: true)
            updateOverlayDetailIfNeeded(on: mapView)
            appState.selectCountry(code: targetCode)
            refreshOverlayColors(on: mapView)
            appState.diceSpinTarget = nil
            lastDiceSpinTarget = nil
        }

        private var isSpinning: Bool { spinDisplayLink != nil }

        // MARK: - Tap handling

        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard let mapView = recognizer.view as? MKMapView, !isSpinning else { return }
            let coordinate = mapView.convert(recognizer.location(in: mapView), toCoordinateFrom: mapView)
            let tappedISO = hitTest(mapPoint: MKMapPoint(coordinate))

            appState.selectCountry(code: tappedISO == appState.selectedCountryCode ? nil : tappedISO)
            if appState.selectedCountryCode != nil { onCountryTapped() }
            refreshOverlayColors(on: mapView)
        }

        private func hitTest(mapPoint: MKMapPoint) -> String? {
            var bestISO: String? = nil
            var bestArea: Double = .infinity

            for overlay in currentLevelOverlays {
                let rect = overlay.boundingMapRect
                guard rect.contains(mapPoint) else { continue }
                let matches: Bool
                if let renderer = rendererCache[ObjectIdentifier(overlay)], let path = renderer.path {
                    matches = path.contains(renderer.point(for: mapPoint))
                } else {
                    // Fallback when MapKit hasn't created a renderer for this overlay yet.
                    matches = CountryGeometry.contains(mapPoint, in: overlay)
                }
                guard matches else { continue }
                let area = CountryGeometry.area(of: rect)
                if area < bestArea {
                    bestArea = area
                    bestISO = (overlay as? MKShape)?.title ?? nil
                }
            }
            return bestISO
        }

        // MARK: - Loading pre-baked LOD archive

        func loadInitialArchive(into map: MKMapView) {
            geometryTask = Task { @MainActor [weak self, weak map] in
                do {
                    async let metadataTask = CountryLODArchive.loadMetadata()
                    async let level0Task = CountryLODArchive.loadLevel(0)
                    let (metadata, overlays0) = try await (metadataTask, level0Task)
                    guard !Task.isCancelled, let self, let map else { return }

                    metaByISO = metadata.metaByISO
                    levelTolerances = metadata.tolerances
                    levelOverlays[0] = overlays0
                    levelOverlaysByISO[0] = indexOverlays(overlays0)
                    currentLevel = 0
                    categoryByISO3 = Self.buildCategoryLookup(from: appState)
                    lastVisaSignature = Self.visaSignature(for: appState)
                    lastVisitSignature = nil
                    isLoadingGeometry = false

                    map.addOverlays(overlays0, level: .aboveRoads)
                    refreshOverlayColors(on: map)
                    handleDiceSpinTargetIfNeeded(appState.diceSpinTarget, in: map)
                    onGeometryLoaded()

                    // Pre-warm LOD 1 quietly for snappy initial zoom-in.
                    ensureLevelLoaded(1, for: map, activateWhenReady: false)
                } catch {
                    guard !Task.isCancelled, let self, let map else { return }
                    isLoadingGeometry = false
                    Self.logger.error("LOD archive load error: \(error.localizedDescription)")
                    handleDiceSpinTargetIfNeeded(appState.diceSpinTarget, in: map)
                    onGeometryLoaded()
                }
            }
        }

        private func ensureLevelLoaded(_ level: Int, for map: MKMapView, activateWhenReady: Bool) {
            guard levelOverlays[level] == nil, lodLoadTasks[level] == nil else { return }
            lodLoadTasks[level] = Task { @MainActor [weak self, weak map] in
                defer { self?.lodLoadTasks.removeValue(forKey: level) }
                do {
                    let overlays = try await CountryLODArchive.loadLevel(level)
                    guard !Task.isCancelled, let self, let map else { return }
                    self.levelOverlays[level] = overlays
                    self.levelOverlaysByISO[level] = self.indexOverlays(overlays)
                    if activateWhenReady, self.desiredLevel(for: map) == level {
                        self.activateLevel(level, on: map)
                    }
                } catch {
                    Self.logger.error("Failed loading LOD \(level): \(error.localizedDescription)")
                }
            }
        }

        // MARK: - Overlay coloring

        func refreshOverlayColors(on map: MKMapView) {
            guard !isLoadingGeometry else { return }

            if !isSpinning { updateOverlayDetailIfNeeded(on: map) }

            let newSelected = appState.selectedCountryCode
            let selectionChanged = newSelected != lastSelectedCode

            let visaSignature = Self.visaSignature(for: appState)
            let visaChanged = visaSignature != lastVisaSignature

            let visitSignature = Self.visitSignature(for: appState)
            let visitDataChanged = visitSignature != lastVisitSignature

            guard visaChanged || visitDataChanged || selectionChanged else { return }

            var codesToRedraw = selectionChanged
                ? Set([lastSelectedCode, newSelected].compactMap { $0 })
                : Set<String>()
            if visaChanged {
                lastVisaSignature = visaSignature
                let nextCategories = Self.buildCategoryLookup(from: appState)
                codesToRedraw.formUnion(Self.changedCountryCodes(from: categoryByISO3, to: nextCategories))
                categoryByISO3 = nextCategories
            }

            if visitDataChanged {
                lastVisitSignature = visitSignature
                let newVisited = appState.visitedCountryCodes
                if newVisited != visitedCodes {
                    diffVisitedAnnotations(from: visitedCodes, to: newVisited, on: map)
                    visitedCodes = newVisited
                }
            }

            if !codesToRedraw.isEmpty {
                let byISO = levelOverlaysByISO[currentLevel] ?? [:]
                for iso in codesToRedraw {
                    for overlay in byISO[iso] ?? [] {
                        guard let renderer = rendererCache[ObjectIdentifier(overlay)] else { continue }
                        apply(renderer: renderer, for: overlay)
                        renderer.setNeedsDisplay()
                    }
                }
            }

            lastSelectedCode = newSelected
            if selectionChanged {
                rebuildSelectionHighlight(on: map)
            }
        }

        static func changedCountryCodes(from previous: [String: VisaCategory],
                                        to next: [String: VisaCategory]) -> Set<String> {
            Set(previous.keys).union(next.keys).filter {
                (previous[$0] ?? .visaRequired) != (next[$0] ?? .visaRequired)
            }
        }

        private func apply(renderer: MKOverlayPathRenderer, for overlay: MKOverlay) {
            let iso = (overlay as? MKShape)?.title ?? nil
            let category = iso.flatMap { categoryByISO3[$0] } ?? .visaRequired
            let isSelected = iso != nil && iso == appState.selectedCountryCode
            renderer.fillColor = Self.fillColors[category]?.withAlphaComponent(isSelected ? 1.0 : 0.85)
            renderer.strokeColor = Self.borderColor
            renderer.lineWidth = 0.5
        }

        /// Incrementally adds/removes only changed visited annotations (zero full rebuilds).
        private func diffVisitedAnnotations(from oldCodes: Set<String>, to newCodes: Set<String>, on map: MKMapView) {
            let removed = oldCodes.subtracting(newCodes)
            let added = newCodes.subtracting(oldCodes)

            if !removed.isEmpty {
                let toRemove = removed.compactMap { visitedAnnotationsByCode.removeValue(forKey: $0) }
                if !toRemove.isEmpty { map.removeAnnotations(toRemove) }
            }

            var toAdd: [VisitedAnnotation] = []
            for code in added {
                guard let coordinate = centroid(for: code) else { continue }
                let annotation = VisitedAnnotation()
                annotation.coordinate = coordinate
                annotation.title = code
                visitedAnnotationsByCode[code] = annotation
                toAdd.append(annotation)
            }
            if !toAdd.isEmpty { map.addAnnotations(toAdd) }
        }

        // MARK: - Level of detail switching

        private func desiredLevel(for map: MKMapView) -> Int? {
            guard !levelTolerances.isEmpty, map.bounds.width > 0 else { return nil }
            let mapPointsPerPoint = map.visibleMapRect.size.width / Double(map.bounds.width)
            guard mapPointsPerPoint.isFinite, mapPointsPerPoint > 0 else { return nil }

            func coarsestLevel(maxPoints: Double) -> Int {
                levelTolerances.firstIndex { $0 <= maxPoints * mapPointsPerPoint } ?? levelTolerances.count - 1
            }
            let needed = coarsestLevel(maxPoints: maxToleranceInPoints)
            if needed > currentLevel { return needed }
            let relaxed = coarsestLevel(maxPoints: minToleranceInPoints)
            return relaxed < currentLevel ? relaxed : currentLevel
        }

        private func updateOverlayDetailIfNeeded(on map: MKMapView) {
            guard !levelTolerances.isEmpty,
                  let next = desiredLevel(for: map),
                  next != currentLevel else { return }

            guard levelOverlays[next] != nil else {
                ensureLevelLoaded(next, for: map, activateWhenReady: true)
                return
            }
            activateLevel(next, on: map)
        }

        private func activateLevel(_ next: Int, on map: MKMapView) {
            guard let nextOverlays = levelOverlays[next], next != currentLevel else { return }

            retireWorkItem?.cancel()
            // Remove any stale retiring level before swapping to avoid z-order inversion or double-alpha stacking.
            if let retiring = retiringLevel, let oldOverlays = levelOverlays[retiring], retiring != next {
                removeOverlays(oldOverlays, from: map)
                retiringLevel = nil
            }

            let previous = currentLevel
            let wasRetiringNext = (retiringLevel == next)
            currentLevel = next

            if !wasRetiringNext {
                map.addOverlays(nextOverlays, level: .aboveRoads)
            }
            // Refresh colors for the new level's overlays in case visas changed while inactive.
            for overlay in nextOverlays {
                if let renderer = rendererCache[ObjectIdentifier(overlay)] {
                    apply(renderer: renderer, for: overlay)
                    renderer.setNeedsDisplay()
                }
            }
            rebuildSelectionHighlight(on: map)

            if wasRetiringNext {
                // Previous level was on top; remove it immediately to preserve clean z-order.
                if let prevOverlays = levelOverlays[previous] {
                    removeOverlays(prevOverlays, from: map)
                }
                retiringLevel = nil
            } else {
                retiringLevel = previous
                let work = DispatchWorkItem { [weak self, weak map] in
                    guard let self, let map, let retiring = self.retiringLevel else { return }
                    if let oldOverlays = self.levelOverlays[retiring] {
                        self.removeOverlays(oldOverlays, from: map)
                    }
                    self.retiringLevel = nil
                }
                retireWorkItem = work
                DispatchQueue.main.asyncAfter(deadline: .now() + retireDelay, execute: work)
            }
        }

        private func removeOverlays(_ overlays: [MKOverlay], from map: MKMapView) {
            map.removeOverlays(overlays)
            for overlay in overlays {
                rendererCache.removeValue(forKey: ObjectIdentifier(overlay))
            }
        }

        // MARK: - Selection highlight

        private func rebuildSelectionHighlight(on map: MKMapView) {
            if !highlightOverlays.isEmpty {
                map.removeOverlays(highlightOverlays)
                highlightOverlays.removeAll()
            }

            guard let code = appState.selectedCountryCode,
                  let matching = levelOverlaysByISO[currentLevel]?[code] else { return }

            let polygons = matching.flatMap(Self.polygons(of:))
            guard !polygons.isEmpty else { return }

            var rings: [MKPolyline] = []
            for polygon in polygons {
                for ring in [polygon] + (polygon.interiorPolygons ?? []) {
                    if ring.pointCount >= 2 {
                        rings.append(MKPolyline(points: ring.points(), count: ring.pointCount))
                    }
                }
            }
            guard !rings.isEmpty else { return }
            highlightOverlays = [SelectionGlowOverlay(rings), SelectionLineOverlay(rings)]
            map.addOverlays(highlightOverlays, level: .aboveRoads)
        }

        static func visaSignature(for appState: AppState) -> Int {
            var hasher = Hasher()
            hasher.combine(appState.dataRevision)
            hasher.combine(appState.data.passportCode)
            hasher.combine(Calendar.current.startOfDay(for: appState.visaReferenceDate))
            for entry in appState.data.defaultVisas {
                hasher.combine(entry.countryCode)
                hasher.combine(entry.category)
            }
            for visa in appState.data.personalVisas {
                hasher.combine(visa.id)
                hasher.combine(visa.countryCode)
                hasher.combine(visa.expiryDate.timeIntervalSince1970)
                hasher.combine(visa.effectiveDate?.timeIntervalSince1970)
                hasher.combine(visa.coverage)
            }
            return hasher.finalize()
        }

        static func visitSignature(for appState: AppState) -> Int {
            var hasher = Hasher()
            hasher.combine(appState.dataRevision)
            hasher.combine(appState.visitedCountryCodes.count)
            for code in appState.visitedCountryCodes.sorted() {
                hasher.combine(code)
            }
            return hasher.finalize()
        }

        static func buildCategoryLookup(from appState: AppState) -> [String: VisaCategory] {
            var lookup = appState.eligibilityByCode.mapValues(\.category)
            for code in VisaCoverage.schengenCountryCodes where lookup[code] == nil {
                lookup[code] = appState.visaCategory(for: code)
            }
            return lookup
        }

        // MARK: MKMapViewDelegate

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            switch overlay {
            case let glow as SelectionGlowOverlay:
                return Self.outlineRenderer(for: glow, color: SelectionHighlightStyle.glowColor,
                                            width: SelectionHighlightStyle.glowWidth)
            case let line as SelectionLineOverlay:
                return Self.outlineRenderer(for: line, color: SelectionHighlightStyle.lineColor,
                                            width: SelectionHighlightStyle.lineWidth)
            case let polygon as MKPolygon:
                return cachedFillRenderer(MKPolygonRenderer(polygon: polygon), for: overlay)
            case let multiPolygon as MKMultiPolygon:
                return cachedFillRenderer(MKMultiPolygonRenderer(multiPolygon: multiPolygon), for: overlay)
            default:
                return MKOverlayRenderer(overlay: overlay)
            }
        }

        private static func outlineRenderer(for overlay: MKMultiPolyline, color: UIColor, width: CGFloat) -> MKOverlayRenderer {
            let renderer = MKMultiPolylineRenderer(multiPolyline: overlay)
            renderer.strokeColor = color
            renderer.lineWidth = width
            renderer.lineJoin = .round
            renderer.lineCap = .round
            return renderer
        }

        private func cachedFillRenderer(_ renderer: MKOverlayPathRenderer, for overlay: MKOverlay) -> MKOverlayRenderer {
            rendererCache[ObjectIdentifier(overlay)] = renderer
            apply(renderer: renderer, for: overlay)
            return renderer
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard annotation is VisitedAnnotation else { return nil }
            let id = "visited-badge"
            let view = mapView.dequeueReusableAnnotationView(withIdentifier: id)
                ?? MKAnnotationView(annotation: annotation, reuseIdentifier: id)
            view.annotation = annotation
            view.image = Self.visitedMarkerImage
            view.canShowCallout = false
            view.displayPriority = .required
            view.collisionMode = .circle
            return view
        }

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            if !isSpinning { updateOverlayDetailIfNeeded(on: mapView) }
        }
    }
}

final class VisitedAnnotation: MKPointAnnotation {}
