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
}
