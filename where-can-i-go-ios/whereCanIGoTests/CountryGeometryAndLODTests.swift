import CoreLocation
import Foundation
import MapKit
import XCTest
@testable import whereCanIGo

final class CountryGeometryAndLODTests: XCTestCase {
    func testSimplifyClosedRingAndEmptySafety() {
        XCTAssertTrue(CountryGeometry.simplifiedRing([], tolerance: 1000).isEmpty)

        // Closed square with extra collinear points along edges.
        let pts: [MKMapPoint] = [
            MKMapPoint(x: 0, y: 0),
            MKMapPoint(x: 500, y: 0),
            MKMapPoint(x: 1000, y: 0),
            MKMapPoint(x: 1000, y: 500),
            MKMapPoint(x: 1000, y: 1000),
            MKMapPoint(x: 500, y: 1000),
            MKMapPoint(x: 0, y: 1000),
            MKMapPoint(x: 0, y: 500),
            MKMapPoint(x: 0, y: 0)
        ]
        let simplified = CountryGeometry.simplifiedRing(pts, tolerance: 10)
        XCTAssertGreaterThanOrEqual(simplified.count, 4)
        XCTAssertEqual(simplified.first?.x, simplified.last?.x)
        XCTAssertEqual(simplified.first?.y, simplified.last?.y)
        XCTAssertLessThan(simplified.count, pts.count)
    }

    func testContainsRespectsEnclaveHole() {
        var outer = [
            MKMapPoint(x: 0, y: 0),
            MKMapPoint(x: 1000, y: 0),
            MKMapPoint(x: 1000, y: 1000),
            MKMapPoint(x: 0, y: 1000)
        ]
        var hole = [
            MKMapPoint(x: 400, y: 400),
            MKMapPoint(x: 600, y: 400),
            MKMapPoint(x: 600, y: 600),
            MKMapPoint(x: 400, y: 600)
        ]
        let holePoly = MKPolygon(points: &hole, count: hole.count)
        let polygon = MKPolygon(points: &outer, count: outer.count, interiorPolygons: [holePoly])

        XCTAssertTrue(CountryGeometry.contains(MKMapPoint(x: 100, y: 100), in: polygon))
        XCTAssertFalse(CountryGeometry.contains(MKMapPoint(x: 500, y: 500), in: polygon))
        XCTAssertFalse(CountryGeometry.contains(MKMapPoint(x: 1500, y: 1500), in: polygon))
    }

    func testBundledLODArchiveMetadataAndAllFiveLevels() async throws {
        let url = try XCTUnwrap(CountryLODArchive.defaultURL(), "Missing world-countries.lodbin in app bundle")
        let metadata = try await CountryLODArchive.loadMetadata(from: url)

        XCTAssertEqual(metadata.tolerances.count, 5)
        XCTAssertEqual(metadata.metaByISO.count, 239)
        XCTAssertEqual(metadata.flatShapes.count, 209)

        // Spot-check visual centers & MKMapPoint projection against MapKit.
        let jpnCenter = try XCTUnwrap(metadata.metaByISO["JPN"]?.center)
        XCTAssertGreaterThan(jpnCenter.latitude, 20)
        XCTAssertLessThan(jpnCenter.latitude, 50)
        XCTAssertGreaterThan(jpnCenter.longitude, 120)
        XCTAssertLessThan(jpnCenter.longitude, 155)

        var totalPointsPerLevel: [Int] = []
        for level in 0..<5 {
            let overlays = try await CountryLODArchive.loadLevel(level, from: url)
            XCTAssertFalse(overlays.isEmpty, "LOD \(level) returned no overlays")

            let pointCount = overlays.reduce(0) { sum, overlay in
                if let poly = overlay as? MKPolygon {
                    let holes = (poly.interiorPolygons ?? []).reduce(0) { $0 + $1.pointCount }
                    return sum + poly.pointCount + holes
                } else if let multi = overlay as? MKMultiPolygon {
                    return sum + multi.polygons.reduce(0) { pSum, poly in
                        let holes = (poly.interiorPolygons ?? []).reduce(0) { $0 + $1.pointCount }
                        return pSum + poly.pointCount + holes
                    }
                }
                return sum
            }
            totalPointsPerLevel.append(pointCount)
        }

        // Coarser levels should have monotonically fewer points, and LOD 4 keeps raw 1:10m density.
        for i in 0..<(totalPointsPerLevel.count - 1) {
            XCTAssertLessThan(totalPointsPerLevel[i], totalPointsPerLevel[i + 1])
        }
        XCTAssertGreaterThan(totalPointsPerLevel[4], 500_000)

        // Verify raw overlay points are valid Mercator coordinates matching MapKit's projection range.
        let level0 = try await CountryLODArchive.loadLevel(0, from: url)
        let jpnOverlay = try XCTUnwrap(level0.first { $0.title == "JPN" })
        let expectedJPN = MKMapPoint(jpnCenter)
        let rect = jpnOverlay.boundingMapRect
        XCTAssertTrue(
            rect.contains(expectedJPN) || hypot(rect.midX - expectedJPN.x, rect.midY - expectedJPN.y) < MKMapSize.world.width * 0.05
        )
    }

    // MARK: - CountryCameraFraming

    private func mapRect(south: Double, north: Double, west: Double, east: Double) -> MKMapRect {
        let topLeft = MKMapPoint(CLLocationCoordinate2D(latitude: north, longitude: west))
        let bottomRight = MKMapPoint(CLLocationCoordinate2D(latitude: south, longitude: east))
        let width = (east - west) / 360.0 * MKMapSize.world.width
        return MKMapRect(
            x: topLeft.x,
            y: topLeft.y,
            width: max(0.0, width),
            height: max(0.0, bottomRight.y - topLeft.y)
        )
    }

    func testFramingAntimeridianEnd180DoesNotWrapMidLon() {
        let russia = mapRect(south: 41.19, north: 77.74, west: 27.33, east: 180.0)
        let result = CountryCameraFraming.framing(
            for: russia,
            viewportSize: CGSize(width: 393, height: 852),
            safeAreaInsets: UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0),
            bottomOcclusion: 377,
            isLandscapeOrRegular: false
        )
        XCTAssertEqual(result.targetCoordinate.longitude, 103.665, accuracy: 0.5)
        XCTAssertTrue(result.distance.isFinite)
        XCTAssertEqual(result.distance, CountryCameraFraming.maxDistance, accuracy: 1.0)
    }

    func testFramingFullWorldWidthDoesNotCollapseWidthToZero() {
        let antarctica = MKMapRect(
            x: 0,
            y: MKMapPoint(CLLocationCoordinate2D(latitude: -63.21, longitude: 0)).y,
            width: MKMapSize.world.width,
            height: MKMapPoint(CLLocationCoordinate2D(latitude: -85.05, longitude: 0)).y
                - MKMapPoint(CLLocationCoordinate2D(latitude: -63.21, longitude: 0)).y
        )
        let result = CountryCameraFraming.framing(
            for: antarctica,
            viewportSize: CGSize(width: 393, height: 852),
            safeAreaInsets: UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0),
            bottomOcclusion: 377,
            isLandscapeOrRegular: false
        )
        XCTAssertEqual(result.distance, CountryCameraFraming.maxDistance, accuracy: 1.0)
        XCTAssertEqual(result.targetCoordinate.longitude, 0.0, accuracy: 0.5)
        // Antarctica must shift south past the old -75° clamp to stay above the sheet.
        XCTAssertLessThan(result.cameraCenterLat, -75.0)
        XCTAssertGreaterThanOrEqual(result.cameraCenterLat, -CountryCameraFraming.maxCameraLatitude)
    }

    func testFramingNullAndNaNRectReturnFiniteSafeValues() {
        let nanRect = MKMapRect(x: .nan, y: 100, width: 10, height: 10)
        let negRect = MKMapRect(x: 100, y: 100, width: -10, height: 10)
        for rect in [MKMapRect.null, nanRect, negRect] {
            let result = CountryCameraFraming.framing(
                for: rect,
                viewportSize: CGSize(width: 393, height: 852),
                safeAreaInsets: .zero,
                bottomOcclusion: 377,
                isLandscapeOrRegular: false
            )
            XCTAssertTrue(result.targetCoordinate.latitude.isFinite)
            XCTAssertTrue(result.targetCoordinate.longitude.isFinite)
            XCTAssertTrue(result.cameraCenterLat.isFinite)
            XCTAssertTrue(result.distance.isFinite)
            XCTAssertEqual(result.distance, CountryCameraFraming.minDistance, accuracy: 1.0)
        }
    }

    func testFramingZeroAreaCountryClampsToMinDistance() {
        let point = MKMapPoint(CLLocationCoordinate2D(latitude: 41.90, longitude: 12.45))
        let vatican = MKMapRect(x: point.x, y: point.y, width: 0, height: 0)
        let result = CountryCameraFraming.framing(
            for: vatican,
            viewportSize: CGSize(width: 393, height: 852),
            safeAreaInsets: UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0),
            bottomOcclusion: 377,
            isLandscapeOrRegular: false
        )
        XCTAssertEqual(result.distance, CountryCameraFraming.minDistance, accuracy: 1.0)
        XCTAssertEqual(result.targetCoordinate.latitude, 41.90, accuracy: 0.05)
        XCTAssertEqual(result.targetCoordinate.longitude, 12.45, accuracy: 0.05)
        XCTAssertTrue(result.cameraCenterLat.isFinite)
    }

    func testFramingHighLatitudeTallCountryUsesEquatorwardWidth() {
        let highLatRect = mapRect(south: 50.0, north: 70.0, west: -100.0, east: -60.0)
        let viewport = CGSize(width: 393, height: 852)
        let insets = UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0)
        let result = CountryCameraFraming.framing(
            for: highLatRect, viewportSize: viewport, safeAreaInsets: insets,
            bottomOcclusion: 377, isLandscapeOrRegular: true
        )
        let widthDeg = 40.0
        let availWidthFrac = (393.0 - 32.0) / 852.0
        let equatorwardWidthMeters = widthDeg * 111_320.0 * cos(50.0 * .pi / 180.0)
        let midLatWidthMeters = widthDeg * 111_320.0 * cos(60.0 * .pi / 180.0)
        let expectedFromEquatorward = CountryCameraFraming.distanceForSpan(
            meters: equatorwardWidthMeters,
            availableFractionOfFullHeight: availWidthFrac,
            fillRatio: 0.78
        )
        let distanceFromMidLat = CountryCameraFraming.distanceForSpan(
            meters: midLatWidthMeters,
            availableFractionOfFullHeight: availWidthFrac,
            fillRatio: 0.78
        )
        // Ensure width governs and stays well inside [minDistance, maxDistance].
        XCTAssertGreaterThan(expectedFromEquatorward, CountryCameraFraming.minDistance)
        XCTAssertLessThan(expectedFromEquatorward, CountryCameraFraming.maxDistance)
        XCTAssertGreaterThan(expectedFromEquatorward, distanceFromMidLat + 1_000_000.0)
        XCTAssertEqual(result.distance, expectedFromEquatorward, accuracy: 100.0)
    }

    func testFramingShortViewportPinsCenterAboveSheet() {
        let japan = mapRect(south: 30.0, north: 45.5, west: 129.5, east: 145.8)
        let result = CountryCameraFraming.framing(
            for: japan,
            viewportSize: CGSize(width: 393, height: 450),
            safeAreaInsets: UIEdgeInsets(top: 47, left: 0, bottom: 34, right: 0),
            bottomOcclusion: 377,
            isLandscapeOrRegular: false
        )
        XCTAssertTrue(result.cameraCenterLat.isFinite)
        XCTAssertLessThan(result.cameraCenterLat, result.targetCoordinate.latitude)
        XCTAssertGreaterThanOrEqual(result.distance, CountryCameraFraming.minDistance)
        // With sheet exceeding viewport, shift must be stronger than the old clamped visibleHeight=120 math.
        let shiftDegrees = result.targetCoordinate.latitude - result.cameraCenterLat
        XCTAssertGreaterThan(shiftDegrees, 20.0)
    }

    func testFramingZeroViewportSizeFallsBackSafely() {
        let japan = mapRect(south: 30.0, north: 45.5, west: 129.5, east: 145.8)
        let result = CountryCameraFraming.framing(
            for: japan,
            viewportSize: .zero,
            safeAreaInsets: .zero,
            bottomOcclusion: 0,
            isLandscapeOrRegular: false
        )
        XCTAssertTrue(result.targetCoordinate.latitude.isFinite)
        XCTAssertTrue(result.cameraCenterLat.isFinite)
        XCTAssertTrue(result.distance.isFinite)
        XCTAssertGreaterThanOrEqual(result.distance, CountryCameraFraming.minDistance)
    }

    func testCentralAngleHandlesNaNNegativeZeroAndHugeDistance() {
        XCTAssertEqual(CountryCameraFraming.centralAngle(distance: .nan, screenHeightFraction: 0.2), 0.0)
        XCTAssertEqual(CountryCameraFraming.centralAngle(distance: 10_000_000, screenHeightFraction: .nan), 0.0)
        XCTAssertTrue(CountryCameraFraming.centralAngle(distance: -1, screenHeightFraction: 0.2).isFinite)
        XCTAssertEqual(CountryCameraFraming.centralAngle(distance: 0, screenHeightFraction: 0.0), 0.0)
        let huge = CountryCameraFraming.centralAngle(distance: 1e9, screenHeightFraction: 0.25)
        XCTAssertTrue(huge.isFinite)
        XCTAssertGreaterThan(huge, 0.0)
    }

    func testFramingSouthernHemisphereShiftsCameraSouth() {
        let australia = mapRect(south: -43.6, north: -10.7, west: 112.9, east: 153.6)
        let chile = mapRect(south: -55.9, north: -17.5, west: -75.7, east: -66.4)
        let viewport = CGSize(width: 393, height: 852)
        let insets = UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0)
        for rect in [australia, chile] {
            let result = CountryCameraFraming.framing(
                for: rect, viewportSize: viewport, safeAreaInsets: insets,
                bottomOcclusion: 377, isLandscapeOrRegular: false
            )
            XCTAssertLessThan(result.cameraCenterLat, result.targetCoordinate.latitude)
        }
    }

    func testCombinedFramingRectIsOrderIndependent() {
        let main = mapRect(south: -5.9, north: 5.7, west: 95.2, east: 106.1)
        let islandA = mapRect(south: -8.5, north: -5.9, west: 105.5, east: 114.6)
        let islandB = mapRect(south: -8.8, north: -8.0, west: 115.0, east: 120.5)
        let islandC = mapRect(south: -10.5, north: -8.2, west: 120.6, east: 127.0)
        let farAway = mapRect(south: -20.0, north: -18.0, west: 170.0, east: 172.0)

        let order1 = [islandA, islandB, islandC, farAway]
        let order2 = [farAway, islandC, islandB, islandA]
        let order3 = [islandB, farAway, islandA, islandC]

        let rect1 = CountryCameraFraming.combinedFramingRect(mainRect: main, candidateRects: order1)
        let rect2 = CountryCameraFraming.combinedFramingRect(mainRect: main, candidateRects: order2)
        let rect3 = CountryCameraFraming.combinedFramingRect(mainRect: main, candidateRects: order3)

        XCTAssertTrue(MKMapRectEqualToRect(rect1, rect2))
        XCTAssertTrue(MKMapRectEqualToRect(rect2, rect3))
        XCTAssertFalse(rect1.intersects(farAway))
        XCTAssertTrue(rect1.intersects(islandC))
    }

    // MARK: - TravelConfirmationNotice

    func testTravelConfirmationNoticeReflowPreservesParagraphBreaks() {
        XCTAssertEqual(
            TravelConfirmationNotice.reflow("Line one.\nLine two.\n\nParagraph two."),
            "Line one. Line two.\n\nParagraph two."
        )
        XCTAssertEqual(
            TravelConfirmationNotice.reflow("第一句。\n第二句。\n\n第二段。"),
            "第一句。第二句。\n\n第二段。"
        )
        XCTAssertEqual(
            TravelConfirmationNotice.reflow("僅供規劃參考。\n出發前請確認。"),
            "僅供規劃參考。出發前請確認。"
        )
        XCTAssertEqual(
            TravelConfirmationNotice.reflow("Line one.\r\nLine two.\r\n\r\nParagraph two."),
            "Line one. Line two.\n\nParagraph two."
        )
        XCTAssertEqual(
            TravelConfirmationNotice.reflow("第一句。\r\n第二句。\r\n\r\n第二段。"),
            "第一句。第二句。\n\n第二段。"
        )
    }

    func testTravelConfirmationNoticeRespectsLocaleBundles() {
        let cases: [(identifier: String, expectedSubstring: String)] = [
            ("en", "Entry policies"),
            ("en-GB", "Entry policies"),
            ("zh-Hans", "入境信息"),
            ("zh-Hant", "入境資料"),
            ("zh-Hant-HK", "入境資料"),
            ("zh-Hant-TW", "入境資料")
        ]
        for (identifier, expected) in cases {
            let bundle = TravelConfirmationNotice.localizedBundle(for: Locale(identifier: identifier))
            let text = TravelConfirmationNotice.reflow(
                NSLocalizedString("travel.warning.body", bundle: bundle, comment: "")
            )
            XCTAssertTrue(text.contains(expected), "Locale \(identifier) resolved to: \(text)")
            XCTAssertFalse(text.contains("\n"), "Locale \(identifier) still contained newline: \(text)")
            XCTAssertFalse(text.contains("\r"), "Locale \(identifier) still contained CR: \(text)")
        }
    }
}
