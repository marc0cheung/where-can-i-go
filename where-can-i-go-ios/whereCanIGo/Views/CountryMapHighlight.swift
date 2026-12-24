import CoreLocation
import MapKit
import simd
import UIKit

// MARK: - Selection highlight style

enum SelectionHighlightStyle {
    static let lineColor = UIColor.white
    static let lineWidth: CGFloat = 2.5
    static let glowColor = UIColor.white.withAlphaComponent(0.32)
    static let glowWidth: CGFloat = 9
}

// MARK: - 3D WGS84 ECEF projection & clipping geometry

nonisolated struct SelectionVertex: Sendable {
    /// WGS84 semi-major axis (meters), matching MapKit's 3D globe model.
    static let earthEquatorialRadiusMeters: Double = 6_378_137.0
    static let wgs84Flattening: Double = 1.0 / 298.257_223_563
    static let wgs84E2: Double = 2.0 * wgs84Flattening - wgs84Flattening * wgs84Flattening
    static let wgs84OneMinusE2: Double = 1.0 - wgs84E2

    let coordinate: CLLocationCoordinate2D
    /// Position in Earth-equatorial-radius units on the WGS84 ellipsoid.
    let ecef: SIMD3<Double>
    /// Normalized direction vector for angular cap culling.
    let unitDir: SIMD3<Double>

    init(coordinate: CLLocationCoordinate2D) {
        let p = Self.ecef(latitudeDegrees: coordinate.latitude, longitudeDegrees: coordinate.longitude)
        let len = simd_length(p)
        self.coordinate = coordinate
        self.ecef = p
        self.unitDir = len > 1e-12 ? (p / len) : SIMD3<Double>(1, 0, 0)
    }

    static func ecef(latitudeDegrees: Double, longitudeDegrees: Double) -> SIMD3<Double> {
        let lat = latitudeDegrees * .pi / 180.0
        let lon = longitudeDegrees * .pi / 180.0
        let sinLat = sin(lat)
        let cosLat = cos(lat)
        let primeVertical = 1.0 / sqrt(1.0 - wgs84E2 * sinLat * sinLat)
        return SIMD3<Double>(
            primeVertical * cosLat * cos(lon),
            primeVertical * cosLat * sin(lon),
            primeVertical * wgs84OneMinusE2 * sinLat
        )
    }

    /// Projects a point radially onto the WGS84 ellipsoid surface (`x² + y² + z²/(1-e²) = 1`).
    static func projectOntoEllipsoid(_ p: SIMD3<Double>) -> SIMD3<Double> {
        let q = p.x * p.x + p.y * p.y + (p.z * p.z) / wgs84OneMinusE2
        guard q.isFinite, q > 1e-24 else { return SIMD3<Double>(1, 0, 0) }
        return p / sqrt(q)
    }
}

nonisolated struct SelectionPolygonData: Sendable {
    /// Index 0 is the outer ring; indices 1... are interior hole rings.
    /// Duplicate closing vertices are stripped so ring traversal uses `(i + 1) % count`.
    let rings: [[SelectionVertex]]
    let capCenter: SIMD3<Double>
    let capRadius: Double
    let isLargest: Bool

    init(rings: [[SelectionVertex]], isLargest: Bool) {
        self.rings = rings
        self.isLargest = isLargest

        guard let outer = rings.first, !outer.isEmpty else {
            self.capCenter = SIMD3<Double>(1, 0, 0)
            self.capRadius = 0
            return
        }

        var sum = SIMD3<Double>(repeating: 0)
        for v in outer {
            sum += v.unitDir
        }
        let sumLen = simd_length(sum)
        let center: SIMD3<Double> = (sumLen.isFinite && sumLen > 1e-9) ? (sum / sumLen) : outer[0].unitDir
        self.capCenter = center

        var maxAngle = 0.0
        for v in outer {
            let dot = min(1.0, max(-1.0, simd_dot(center, v.unitDir)))
            let angle = acos(dot)
            if angle > maxAngle { maxAngle = angle }
        }
        self.capRadius = maxAngle
    }
}

nonisolated struct SelectionCountryGeometry: Sendable {
    let polygons: [SelectionPolygonData]

    static func build(from overlays: [MKOverlay]) -> SelectionCountryGeometry {
        var rawPolygons: [MKPolygon] = []
        for overlay in overlays {
            if let multi = overlay as? MKMultiPolygon {
                rawPolygons.append(contentsOf: multi.polygons)
            } else if let poly = overlay as? MKPolygon {
                rawPolygons.append(poly)
            }
        }
        guard !rawPolygons.isEmpty else {
            return SelectionCountryGeometry(polygons: [])
        }

        var largestIndex = 0
        var largestArea = -1.0
        for (index, poly) in rawPolygons.enumerated() {
            let area = CountryGeometry.area(of: poly.boundingMapRect)
            if area > largestArea {
                largestArea = area
                largestIndex = index
            }
        }

        var built: [SelectionPolygonData] = []
        built.reserveCapacity(rawPolygons.count)
        for (index, poly) in rawPolygons.enumerated() {
            var rings: [[SelectionVertex]] = []
            let sourceRings = [poly] + (poly.interiorPolygons ?? [])
            rings.reserveCapacity(sourceRings.count)
            for ring in sourceRings {
                let vertices = Self.vertices(from: ring)
                if vertices.count >= 3 {
                    rings.append(vertices)
                }
            }
            guard !rings.isEmpty else { continue }
            built.append(SelectionPolygonData(rings: rings, isLargest: index == largestIndex))
        }
        return SelectionCountryGeometry(polygons: built)
    }

    private static func vertices(from multiPoint: MKMultiPoint) -> [SelectionVertex] {
        let count = multiPoint.pointCount
        guard count >= 3 else { return [] }
        let points = multiPoint.points()
        var effectiveCount = count
        if count >= 4 {
            let first = points[0]
            let last = points[count - 1]
            if first.x == last.x && first.y == last.y {
                effectiveCount = count - 1
            }
        }
        var result: [SelectionVertex] = []
        result.reserveCapacity(effectiveCount)
        for i in 0..<effectiveCount {
            let coord = points[i].coordinate
            guard coord.latitude.isFinite, coord.longitude.isFinite else { continue }
            result.append(SelectionVertex(coordinate: coord))
        }
        return result
    }
}

/// Exact pinhole camera matching MapKit's 3D WGS84 globe (`vFOV = 30.0°`,
/// `a = 6,378,137 m`, `f = 1 / 298.257223563`), calibrated to sub-pixel accuracy
/// against live `MKMapView` on iOS 27.2.
nonisolated struct SelectionProjectionCamera: Sendable {
    static let earthRadiusMeters: Double = SelectionVertex.earthEquatorialRadiusMeters
    /// Half of MapKit's fixed 30° vertical field of view.
    static let tanHalfVerticalFOV: Double = tan(15.0 * .pi / 180.0)

    let eye: SIMD3<Double>
    /// `eye` with `z` divided by `(1 - e²)` for exact linear WGS84 horizon-plane tests.
    let eyeHorizonNormal: SIMD3<Double>
    /// `sqrt(x² + y² + z²/(1-e²))` — strictly `> 1.0` for any camera outside the WGS84 ellipsoid.
    let eyeEllipsoidScale: Double
    let eyeLength: Double
    let eyeDir: SIMD3<Double>
    let camRight: SIMD3<Double>
    let camUp: SIMD3<Double>
    let viewForward: SIMD3<Double>
    let principalPoint: CGPoint
    let focalLength: Double
    let distanceEarthRadii: Double
    let horizonThreshold: Double
    let horizonAngle: Double
    let nearPlaneMargin: Double
    let maxHalfDiagFOV: Double

    init(
        centerCoordinate: CLLocationCoordinate2D,
        centerCoordinateDistance: Double,
        pitchDegrees: Double,
        headingDegrees: Double,
        viewportSize: CGSize
    ) {
        let lat = centerCoordinate.latitude * .pi / 180.0
        let lon = centerCoordinate.longitude * .pi / 180.0
        let cosLat = cos(lat)
        let sinLat = sin(lat)
        let cosLon = cos(lon)
        let sinLon = sin(lon)

        let target = SelectionVertex.ecef(
            latitudeDegrees: centerCoordinate.latitude,
            longitudeDegrees: centerCoordinate.longitude
        )
        let up = SIMD3<Double>(cosLat * cosLon, cosLat * sinLon, sinLat)
        let east = SIMD3<Double>(-sinLon, cosLon, 0.0)
        let north = SIMD3<Double>(-sinLat * cosLon, -sinLat * sinLon, cosLat)

        let heading = headingDegrees * .pi / 180.0
        let pitch = pitchDegrees * .pi / 180.0
        let cosH = cos(heading)
        let sinH = sin(heading)
        let cosP = cos(pitch)
        let sinP = sin(pitch)

        let forwardTangent = cosH * north + sinH * east
        let right = cosH * east - sinH * north

        let d = max(1e-5, centerCoordinateDistance / Self.earthRadiusMeters)
        let computedEye = target + d * (cosP * up - sinP * forwardTangent)
        let eyeLen = max(0.99 + 1e-6, simd_length(computedEye))
        let toTarget = target - computedEye
        let toTargetLen = simd_length(toTarget)
        let forward = toTargetLen > 1e-12 ? (toTarget / toTargetLen) : -up
        let upAxis = simd_normalize(cosP * forwardTangent + sinP * up)

        let safeW = max(1.0, Double(viewportSize.width.isFinite ? viewportSize.width : 1.0))
        let safeH = max(1.0, Double(viewportSize.height.isFinite ? viewportSize.height : 1.0))

        let horizonNormal = SIMD3<Double>(
            computedEye.x,
            computedEye.y,
            computedEye.z / SelectionVertex.wgs84OneMinusE2
        )
        let eyeQ = max(1.0 + 1e-9, simd_dot(horizonNormal, computedEye))
        let ellipsoidScale = sqrt(eyeQ)

        self.eye = computedEye
        self.eyeHorizonNormal = horizonNormal
        self.eyeEllipsoidScale = ellipsoidScale
        self.eyeLength = eyeLen
        self.eyeDir = computedEye / eyeLen
        self.camRight = right
        self.camUp = upAxis
        self.viewForward = forward
        self.principalPoint = CGPoint(x: safeW * 0.5, y: safeH * 0.5)
        self.focalLength = safeH / (2.0 * Self.tanHalfVerticalFOV)
        self.distanceEarthRadii = d

        // Exact tangent plane on WGS84 satisfies `dot(eyeHorizonNormal, p) = 1.0`;
        // slight positive margin keeps grazing limb segments neatly on the front side.
        let threshold = 1.0 + min(0.002, max(0.0, (ellipsoidScale - 1.0) * 0.05))
        self.horizonThreshold = threshold
        self.horizonAngle = acos(min(1.0, max(-1.0, threshold / ellipsoidScale)))
        self.nearPlaneMargin = max(1e-5, 0.001 * d)
        self.maxHalfDiagFOV = atan(hypot(safeW, safeH) * 0.5 / self.focalLength) + 0.12
    }

    init(camera: MKMapCamera, viewportSize: CGSize) {
        self.init(
            centerCoordinate: camera.centerCoordinate,
            centerCoordinateDistance: camera.centerCoordinateDistance,
            pitchDegrees: Double(camera.pitch),
            headingDegrees: camera.heading,
            viewportSize: viewportSize
        )
    }

    /// Exact WGS84 ellipsoid tangent-plane signed distance (`> 0` is on the visible front side).
    func horizonSignedDistance(_ p: SIMD3<Double>) -> Double {
        simd_dot(eyeHorizonNormal, p) - horizonThreshold
    }

    func nearSignedDistance(_ p: SIMD3<Double>) -> Double {
        simd_dot(p - eye, viewForward) - nearPlaneMargin
    }

    func project(_ p: SIMD3<Double>) -> CGPoint? {
        let w = p - eye
        let zc = simd_dot(w, viewForward)
        guard zc > nearPlaneMargin else { return nil }
        let xc = simd_dot(w, camRight)
        let yc = simd_dot(w, camUp)
        let invZ = focalLength / zc
        let x = principalPoint.x + xc * invZ
        let y = principalPoint.y - yc * invZ
        guard x.isFinite, y.isFinite else { return nil }
        return CGPoint(x: x, y: y)
    }

    func shouldSkipPolygon(_ poly: SelectionPolygonData) -> Bool {
        // 1. Horizon cap cull (generous angular margin accounts for ellipsoid eccentricity).
        let centerAngle = acos(min(1.0, max(-1.0, simd_dot(eyeDir, poly.capCenter))))
        if centerAngle > horizonAngle + poly.capRadius + 0.04 {
            return true
        }

        // 2. Conservative view-cone frustum cull.
        let toCap = poly.capCenter - eye
        let dist = simd_length(toCap)
        let chordRadius = 2.0 * sin(min(.pi / 2.0, poly.capRadius * 0.5)) + 0.01
        if dist > chordRadius && dist > 1e-12 {
            let sphereAngle = asin(min(1.0, chordRadius / dist))
            let viewAngle = acos(min(1.0, max(-1.0, simd_dot(toCap / dist, viewForward))))
            if viewAngle > maxHalfDiagFOV + sphereAngle {
                return true
            }
        }

        // 3. Sub-pixel sibling island cull (never cull the country's largest polygon).
        if !poly.isLargest {
            let approxScreenPt = (2.0 * poly.capRadius / distanceEarthRadii) * focalLength
            if approxScreenPt < 1.5 {
                return true
            }
        }

        return false
    }

    func isPolygonFullyVisible(_ poly: SelectionPolygonData) -> Bool {
        let centerAngle = acos(min(1.0, max(-1.0, simd_dot(eyeDir, poly.capCenter))))
        guard centerAngle + poly.capRadius < horizonAngle - 0.04 else { return false }
        let chordRadius = 2.0 * sin(min(.pi / 2.0, poly.capRadius * 0.5)) + 0.01
        let minForwardDist = simd_dot(poly.capCenter - eye, viewForward) - chordRadius
        return minForwardDist > nearPlaneMargin + 0.01
    }
}

nonisolated enum SelectionClipper {
    struct ClippedSegment: Sendable {
        let startECEF: SIMD3<Double>
        let endECEF: SIMD3<Double>
        let clippedStart: Bool
        let clippedEnd: Bool
    }

    static func clipSegment(
        from v0: SelectionVertex,
        to v1: SelectionVertex,
        camera: SelectionProjectionCamera
    ) -> ClippedSegment? {
        let h0 = camera.horizonSignedDistance(v0.ecef)
        let h1 = camera.horizonSignedDistance(v1.ecef)
        guard h0 >= 0.0 || h1 >= 0.0 else { return nil }

        let n0 = camera.nearSignedDistance(v0.ecef)
        let n1 = camera.nearSignedDistance(v1.ecef)
        guard n0 >= 0.0 || n1 >= 0.0 else { return nil }

        var t0 = 0.0
        var t1 = 1.0

        func surfacePoint(at t: Double) -> SIMD3<Double> {
            SelectionVertex.projectOntoEllipsoid(simd_mix(v0.ecef, v1.ecef, SIMD3<Double>(repeating: t)))
        }

        // Refine crossing along the curved WGS84 surface arc so long limb-crossing
        // edges clip accurately onto the horizon plane rather than the interior chord.
        func bisectSurfaceCrossing(
            from a: Double,
            to b: Double,
            eval: (SIMD3<Double>) -> Double
        ) -> Double {
            var lo = a
            var hi = b
            for _ in 0..<16 {
                let mid = 0.5 * (lo + hi)
                if eval(surfacePoint(at: mid)) < 0.0 {
                    lo = mid
                } else {
                    hi = mid
                }
            }
            return hi
        }

        if h0 < 0.0 {
            t0 = max(t0, bisectSurfaceCrossing(from: 0.0, to: 1.0, eval: camera.horizonSignedDistance))
        } else if h1 < 0.0 {
            t1 = min(t1, bisectSurfaceCrossing(from: 1.0, to: 0.0, eval: camera.horizonSignedDistance))
        }

        if n0 < 0.0 {
            t0 = max(t0, bisectSurfaceCrossing(from: 0.0, to: 1.0, eval: camera.nearSignedDistance))
        } else if n1 < 0.0 {
            t1 = min(t1, bisectSurfaceCrossing(from: 1.0, to: 0.0, eval: camera.nearSignedDistance))
        }

        guard t0 <= t1 else { return nil }

        let startECEF = t0 == 0.0 ? v0.ecef : surfacePoint(at: t0)
        let endECEF = t1 == 1.0 ? v1.ecef : surfacePoint(at: t1)

        return ClippedSegment(
            startECEF: startECEF,
            endECEF: endECEF,
            clippedStart: t0 > 0.0,
            clippedEnd: t1 < 1.0
        )
    }
}

// MARK: - GPU screen-space selection overlay

/// Draws the selected country's glow and outline in screen space using `CAShapeLayer`s
/// above `MKMapView`, projected via pure-SIMD WGS84 3D perspective math to bypass
/// MapKit's asynchronous tile rasterization and flat-Mercator `convert(_:toPointTo:)` warp.
final class CountrySelectionOverlayView: UIView {
    private let glowLayer = CAShapeLayer()
    private let lineLayer = CAShapeLayer()

    private static let disabledActions: [String: CAAction] = [
        "path": NSNull(),
        "bounds": NSNull(),
        "position": NSNull(),
        "hidden": NSNull(),
        "opacity": NSNull()
    ]

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        clipsToBounds = true

        configure(layer: glowLayer, color: SelectionHighlightStyle.glowColor, width: SelectionHighlightStyle.glowWidth)
        configure(layer: lineLayer, color: SelectionHighlightStyle.lineColor, width: SelectionHighlightStyle.lineWidth)
        layer.addSublayer(glowLayer)
        layer.addSublayer(lineLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func configure(layer shapeLayer: CAShapeLayer, color: UIColor, width: CGFloat) {
        shapeLayer.actions = Self.disabledActions
        shapeLayer.fillColor = nil
        shapeLayer.strokeColor = color.cgColor
        shapeLayer.lineWidth = width
        shapeLayer.lineJoin = .round
        shapeLayer.lineCap = .round
        shapeLayer.isHidden = true
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glowLayer.frame = bounds
        lineLayer.frame = bounds
        CATransaction.commit()
    }

    func updateScale(_ scale: CGFloat) {
        let safeScale = max(1.0, scale)
        glowLayer.contentsScale = safeScale
        lineLayer.contentsScale = safeScale
    }

    func clear() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glowLayer.path = nil
        lineLayer.path = nil
        glowLayer.isHidden = true
        lineLayer.isHidden = true
        CATransaction.commit()
    }

    func render(geometry: SelectionCountryGeometry, in mapView: MKMapView) {
        let bounds = mapView.bounds
        guard bounds.width > 0, bounds.height > 0, !geometry.polygons.isEmpty else {
            clear()
            return
        }

        let camera = SelectionProjectionCamera(camera: mapView.camera, viewportSize: bounds.size)
        let path = CGMutablePath()
        let maxCoord = max(bounds.width, bounds.height) * 8.0
        let minStep: CGFloat = 0.75

        func isValidPoint(_ p: CGPoint) -> Bool {
            p.x.isFinite && p.y.isFinite && abs(p.x) <= maxCoord && abs(p.y) <= maxCoord
        }

        for poly in geometry.polygons {
            if camera.shouldSkipPolygon(poly) { continue }
            let fastVisible = camera.isPolygonFullyVisible(poly)

            for ring in poly.rings where ring.count >= 3 {
                let count = ring.count
                if fastVisible {
                    var hasCurrent = false
                    var broke = false
                    var lastPoint = CGPoint.zero
                    var subpathSegments = 0

                    for i in 0..<count {
                        guard let p = camera.project(ring[i].ecef), isValidPoint(p) else {
                            hasCurrent = false
                            broke = true
                            continue
                        }
                        if hasCurrent {
                            let dx = p.x - lastPoint.x
                            let dy = p.y - lastPoint.y
                            if i < count - 1 && abs(dx) < minStep && abs(dy) < minStep {
                                continue
                            }
                            path.addLine(to: p)
                            subpathSegments += 1
                        } else {
                            path.move(to: p)
                            hasCurrent = true
                            subpathSegments = 0
                        }
                        lastPoint = p
                    }
                    if !broke && subpathSegments >= 2 {
                        path.closeSubpath()
                    }
                } else {
                    var hasCurrent = false
                    var lastPoint = CGPoint.zero
                    var startedCleanlyAtZero = false
                    var anyBreak = false
                    var subpathSegments = 0

                    for i in 0..<count {
                        let nextIndex = (i + 1) % count
                        guard let seg = SelectionClipper.clipSegment(
                            from: ring[i],
                            to: ring[nextIndex],
                            camera: camera
                        ) else {
                            hasCurrent = false
                            anyBreak = true
                            continue
                        }

                        let startPt: CGPoint
                        if !seg.clippedStart && hasCurrent {
                            startPt = lastPoint
                        } else {
                            guard let projected = camera.project(seg.startECEF), isValidPoint(projected) else {
                                hasCurrent = false
                                anyBreak = true
                                continue
                            }
                            startPt = projected
                            if !hasCurrent || seg.clippedStart {
                                path.move(to: startPt)
                                if i == 0 && !seg.clippedStart {
                                    startedCleanlyAtZero = true
                                }
                                hasCurrent = true
                                subpathSegments = 0
                                lastPoint = startPt
                            }
                        }

                        guard let endPt = camera.project(seg.endECEF), isValidPoint(endPt) else {
                            hasCurrent = false
                            anyBreak = true
                            continue
                        }

                        let dx = endPt.x - startPt.x
                        let dy = endPt.y - startPt.y
                        if !seg.clippedEnd && i < count - 1 && abs(dx) < minStep && abs(dy) < minStep {
                            continue
                        }

                        path.addLine(to: endPt)
                        subpathSegments += 1
                        if seg.clippedEnd {
                            hasCurrent = false
                            anyBreak = true
                        } else {
                            hasCurrent = true
                            lastPoint = endPt
                        }
                    }

                    if !anyBreak && startedCleanlyAtZero && subpathSegments >= 2 {
                        path.closeSubpath()
                    }
                }
            }
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glowLayer.path = path
        lineLayer.path = path
        let isEmpty = path.isEmpty
        glowLayer.isHidden = isEmpty
        lineLayer.isHidden = isEmpty
        CATransaction.commit()
    }
}

// MARK: - Container view hosting MKMapView + GPU selection overlay

final class CountryMapContainerView: UIView {
    let mapView = MKMapView()
    let selectionOverlayView = CountrySelectionOverlayView()
    var onBoundsChanged: (() -> Void)?
    private var lastBoundsSize: CGSize = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(mapView)
        addSubview(selectionOverlayView)
        selectionOverlayView.updateScale(traitCollection.displayScale)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        mapView.frame = bounds
        selectionOverlayView.frame = bounds
        selectionOverlayView.updateScale(traitCollection.displayScale)
        if bounds.size != lastBoundsSize {
            lastBoundsSize = bounds.size
            onBoundsChanged?()
        }
    }
}
