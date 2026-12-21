import CoreLocation
import Foundation
import MapKit
import OSLog
import SwiftUI

/// Country outlines prepared at several levels of detail (LOD).
///
/// MapKit renders `MKPolygonRenderer` overlays as GPU vector geometry, so the cost of
/// panning/zooming scales with the number of vertices on screen. Pre-baking all 5 LOD
/// levels (including raw 1:10m geometry at level 4) into `world-countries.lodbin`
/// eliminates on-device GeoJSON parsing and simplification CPU spikes while keeping
/// exact border precision at every zoom level.
nonisolated struct PreparedCountryOverlays: @unchecked Sendable {
    /// Overlays per level, ordered coarse → fine. The last level is the raw geometry.
    let levels: [[MKOverlay]]
    /// Simplification tolerance (in map points) used for each entry of `levels`.
    let tolerances: [Double]
}

nonisolated struct CountryVisualMeta: Sendable {
    let center: CLLocationCoordinate2D
    let mainBoundingRect: MKMapRect
}

/// Unit-space [0, 1] x [0, 1] flat polygon with exterior and optional interior (enclave) rings.
nonisolated struct WorldFlatPolygon: Sendable {
    let rings: [[CGPoint]]
}

nonisolated struct WorldFlatShape: Sendable {
    let iso: String
    let polygons: [WorldFlatPolygon]

    /// Precomputed unit-space Path scaled cleanly in `Canvas` via `CGAffineTransform`.
    func makeUnitPath() -> Path {
        var path = Path()
        for poly in polygons {
            for ring in poly.rings where ring.count > 2 {
                path.move(to: ring[0])
                for pt in ring.dropFirst() {
                    path.addLine(to: pt)
                }
                path.closeSubpath()
            }
        }
        return path
    }
}

nonisolated struct WorldArchiveMetadata: Sendable {
    let tolerances: [Double]
    let metaByISO: [String: CountryVisualMeta]
    let flatShapes: [WorldFlatShape]
}

nonisolated enum CountryGeometry {
    /// Tolerances in degrees of longitude, coarse → fine; `0` keeps the raw data.
    static let toleranceDegrees: [Double] = [0.2, 0.06, 0.02, 0.006, 0]

    static func mapPoints(fromDegrees degrees: Double) -> Double {
        degrees * MKMapSize.world.width / 360
    }

    /// Walks common property keys to find an ISO 3166-1 alpha-3 country code.
    static func extractISO3(from propertiesData: Data?) -> String? {
        guard let data = propertiesData,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        for key in ["ISO_A3", "ISO3166-1-Alpha-3", "iso_a3", "ADM0_A3", "id", "ISO3"] {
            if let value = json[key] as? String, value.count == 3, value != "-99" {
                return value.uppercased()
            }
        }
        switch json["name"] as? String {
        case "France": return "FRA"
        case "Norway": return "NOR"
        case "Kosovo": return "XKX"
        default: return nil
        }
    }

    static func prepare(features: [MKGeoJSONObject]) -> PreparedCountryOverlays {
        let tolerances = toleranceDegrees.map(mapPoints(fromDegrees:))
        var levels = [[MKOverlay]](repeating: [], count: tolerances.count)

        for object in features {
            guard let feature = object as? MKGeoJSONFeature else { continue }
            let iso = extractISO3(from: feature.properties)
            for geometry in feature.geometry {
                let polygons: [MKPolygon]
                if let polygon = geometry as? MKPolygon {
                    polygons = [polygon]
                } else if let multi = geometry as? MKMultiPolygon {
                    polygons = multi.polygons
                } else {
                    continue
                }
                guard !polygons.isEmpty else { continue }
                let largest = polygons.max { area(of: $0.boundingMapRect) < area(of: $1.boundingMapRect) }

                for (index, tolerance) in tolerances.enumerated() {
                    let shape: MKShape & MKOverlay
                    if tolerance == 0 {
                        if let raw = geometry as? (MKShape & MKOverlay) {
                            shape = raw
                        } else {
                            continue
                        }
                    } else {
                        let parts = polygons.compactMap { polygon in
                            simplified(polygon, tolerance: tolerance, keepTiny: polygon === largest)
                        }
                        guard !parts.isEmpty else { continue }
                        shape = parts.count == 1 ? parts[0] : MKMultiPolygon(parts)
                    }
                    shape.title = iso
                    levels[index].append(shape)
                }
            }
        }
        return PreparedCountryOverlays(levels: levels, tolerances: tolerances)
    }

    static func simplified(_ polygon: MKPolygon, tolerance: Double, keepTiny: Bool) -> MKPolygon? {
        let rect = polygon.boundingMapRect
        if !keepTiny && max(rect.width, rect.height) < tolerance { return nil }

        let outer = simplifiedRing(points(of: polygon), tolerance: tolerance)
        guard outer.count >= 3 else { return nil }
        let holes = (polygon.interiorPolygons ?? []).compactMap {
            simplified($0, tolerance: tolerance, keepTiny: false)
        }
        return outer.withUnsafeBufferPointer { buffer in
            guard let base = buffer.baseAddress else { return nil }
            return MKPolygon(points: base, count: buffer.count, interiorPolygons: holes.isEmpty ? nil : holes)
        }
    }

    static func points(of multiPoint: MKMultiPoint) -> [MKMapPoint] {
        guard multiPoint.pointCount > 0 else { return [] }
        return Array(UnsafeBufferPointer(start: multiPoint.points(), count: multiPoint.pointCount))
    }

    static func simplifiedRing(_ ring: [MKMapPoint], tolerance: Double) -> [MKMapPoint] {
        guard ring.count > 4 else { return ring }
        var points = ring
        if let first = points.first, let last = points.last, first.x == last.x, first.y == last.y {
            points.removeLast()
        }
        guard points.count > 4 else { return ring }

        var split = 0
        var farthest = -1.0
        for i in 1..<points.count {
            let d = squaredDistance(points[i], points[0])
            if d > farthest { farthest = d; split = i }
        }
        guard split > 0 else { return ring }

        var keep = [Bool](repeating: false, count: points.count + 1)
        let closed = points + [points[0]]
        keep[0] = true
        keep[split] = true
        keep[closed.count - 1] = true
        markRDP(closed, from: 0, to: split, tolerance: tolerance, keep: &keep)
        markRDP(closed, from: split, to: closed.count - 1, tolerance: tolerance, keep: &keep)

        var result: [MKMapPoint] = []
        result.reserveCapacity(64)
        for i in closed.indices where keep[i] { result.append(closed[i]) }
        return result.count >= 4 ? result : ring
    }

    private static func markRDP(_ points: [MKMapPoint], from start: Int, to end: Int,
                                tolerance: Double, keep: inout [Bool]) {
        var stack = [(start, end)]
        while let (a, b) = stack.popLast() {
            guard b > a + 1 else { continue }
            var maxDistance = -1.0
            var index = a
            for i in (a + 1)..<b {
                let d = segmentDistance(points[i], points[a], points[b])
                if d > maxDistance { maxDistance = d; index = i }
            }
            if maxDistance > tolerance {
                keep[index] = true
                stack.append((a, index))
                stack.append((index, b))
            }
        }
    }

    private static func segmentDistance(_ p: MKMapPoint, _ a: MKMapPoint, _ b: MKMapPoint) -> Double {
        let dx = b.x - a.x, dy = b.y - a.y
        let lengthSquared = dx * dx + dy * dy
        guard lengthSquared > 0 else { return squaredDistance(p, a).squareRoot() }
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / lengthSquared))
        return hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
    }

    private static func squaredDistance(_ a: MKMapPoint, _ b: MKMapPoint) -> Double {
        (a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)
    }

    static func area(of rect: MKMapRect) -> Double { rect.width * rect.height }

    /// Renderer-independent point-in-overlay test (respecting interior holes) used when
    /// MapKit hasn't materialized a renderer for an overlay yet.
    static func contains(_ point: MKMapPoint, in overlay: MKOverlay) -> Bool {
        if let polygon = overlay as? MKPolygon {
            return contains(point, in: polygon)
        } else if let multi = overlay as? MKMultiPolygon {
            return multi.polygons.contains { contains(point, in: $0) }
        }
        return false
    }

    static func contains(_ point: MKMapPoint, in polygon: MKPolygon) -> Bool {
        guard polygon.boundingMapRect.contains(point),
              ringContains(point, points: polygon.points(), count: polygon.pointCount) else {
            return false
        }
        for hole in polygon.interiorPolygons ?? [] {
            if hole.boundingMapRect.contains(point),
               ringContains(point, points: hole.points(), count: hole.pointCount) {
                return false
            }
        }
        return true
    }

    private static func ringContains(_ point: MKMapPoint, points: UnsafePointer<MKMapPoint>, count: Int) -> Bool {
        guard count >= 3 else { return false }
        var inside = false
        var j = count - 1
        for i in 0..<count {
            let pi = points[i]
            let pj = points[j]
            if ((pi.y > point.y) != (pj.y > point.y)) &&
                (point.x < (pj.x - pi.x) * (point.y - pi.y) / (pj.y - pi.y) + pi.x) {
                inside.toggle()
            }
            j = i
        }
        return inside
    }

    static func visualCenter(of polygon: MKPolygon) -> MKMapPoint {
        let rect = polygon.boundingMapRect
        let center = MKMapPoint(x: rect.midX, y: rect.midY)
        let rings = [points(of: polygon)] + (polygon.interiorPolygons ?? []).map { points(of: $0) }

        func crossings(atY y: Double) -> [Double] {
            var xs: [Double] = []
            for ring in rings where ring.count > 1 {
                var a = ring[ring.count - 1]
                for b in ring {
                    if (a.y > y) != (b.y > y) {
                        xs.append(a.x + (y - a.y) * (b.x - a.x) / (b.y - a.y))
                    }
                    a = b
                }
            }
            return xs.sorted()
        }

        let centerCrossings = crossings(atY: center.y)
        if centerCrossings.filter({ $0 < center.x }).count % 2 == 1 { return center }

        var best: (width: Double, point: MKMapPoint)?
        for fraction in [0.5, 0.4, 0.6, 0.3, 0.7, 0.2, 0.8] {
            let y = rect.minY + rect.height * fraction
            let xs = crossings(atY: y)
            var i = 0
            while i + 1 < xs.count {
                let width = xs[i + 1] - xs[i]
                if width > (best?.width ?? 0) {
                    best = (width, MKMapPoint(x: (xs[i] + xs[i + 1]) / 2, y: y))
                }
                i += 2
            }
        }
        return best?.point ?? center
    }
}

// MARK: - Pre-baked Binary LOD Archive Reader

nonisolated enum CountryLODArchive {
    private static let magic = Data("WCIGLOD1".utf8)
    private static let coordScale: Double = 4.0
    private static let logger = Logger(subsystem: "com.marcocheung.whereCanIGo", category: "CountryLODArchive")

    private struct SectionEntry: Sendable {
        let offset: Int
        let compressedSize: Int
        let uncompressedSize: Int
    }

    private struct ArchiveIndex: Sendable {
        let url: URL
        let data: Data
        let tolerances: [Double]
        let sections: [SectionEntry]
    }

    enum ArchiveError: Error {
        case missingFile
        case invalidHeader
        case invalidSection
        case truncated
    }

    private static let lock = NSLock()
    private nonisolated(unsafe) static var cachedIndex: ArchiveIndex?
    private nonisolated(unsafe) static var cachedMetadata: WorldArchiveMetadata?

    static func defaultURL() -> URL? {
        Bundle.main.url(forResource: "world-countries", withExtension: "lodbin")
    }

    private static func loadIndex(from url: URL) throws -> ArchiveIndex {
        if let existing = lock.withLock({ cachedIndex }), existing.url == url {
            return existing
        }

        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        guard data.count >= 12, data.prefix(8) == magic else {
            throw ArchiveError.invalidHeader
        }
        let index: ArchiveIndex = try data.withUnsafeBytes { raw in
            var off = 8
            let version = UInt16(littleEndian: raw.loadUnaligned(fromByteOffset: off, as: UInt16.self)); off += 2
            let lodCount = Int(raw.loadUnaligned(fromByteOffset: off, as: UInt8.self)); off += 2 // +1 reserved
            guard version == 1, lodCount >= 1 else { throw ArchiveError.invalidHeader }
            let sectionCount = lodCount + 1
            guard data.count >= off + lodCount * 8 + sectionCount * 12 else {
                throw ArchiveError.invalidHeader
            }

            var tolerances: [Double] = []
            tolerances.reserveCapacity(lodCount)
            for _ in 0..<lodCount {
                let bits = UInt64(littleEndian: raw.loadUnaligned(fromByteOffset: off, as: UInt64.self)); off += 8
                tolerances.append(Double(bitPattern: bits))
            }

            var sections: [SectionEntry] = []
            sections.reserveCapacity(sectionCount)
            for _ in 0..<sectionCount {
                let secOffset = Int(UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: off, as: UInt32.self))); off += 4
                let compSize = Int(UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: off, as: UInt32.self))); off += 4
                let rawSize = Int(UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: off, as: UInt32.self))); off += 4
                guard secOffset >= off, secOffset + compSize <= data.count else {
                    throw ArchiveError.invalidSection
                }
                sections.append(SectionEntry(offset: secOffset, compressedSize: compSize, uncompressedSize: rawSize))
            }
            return ArchiveIndex(url: url, data: data, tolerances: tolerances, sections: sections)
        }

        lock.withLock {
            cachedIndex = index
        }
        return index
    }

    private static func decompressSection(_ section: SectionEntry, from index: ArchiveIndex) throws -> Data {
        let compressed = index.data.subdata(in: section.offset..<(section.offset + section.compressedSize))
        return try (compressed as NSData).decompressed(using: .zlib) as Data
    }

    /// Loads & caches Section 0 (visual centers, main bounding rects, and WorldMapView flat shapes).
    @concurrent
    static func loadMetadata(from url: URL? = defaultURL()) async throws -> WorldArchiveMetadata {
        if let existing = lock.withLock({ cachedMetadata }), url == defaultURL() {
            return existing
        }

        guard let url else { throw ArchiveError.missingFile }
        let index = try loadIndex(from: url)
        let sec0 = try decompressSection(index.sections[0], from: index)
        let metadata = try parseSection0(sec0, tolerances: index.tolerances)

        if url == defaultURL() {
            lock.withLock {
                cachedMetadata = metadata
            }
        }
        return metadata
    }

    /// Decompresses and builds FRESH `MKOverlay` objects for a single LOD level (safe across multiple iPad windows).
    @concurrent
    static func loadLevel(_ level: Int, from url: URL? = defaultURL()) async throws -> [MKOverlay] {
        guard let url else { throw ArchiveError.missingFile }
        let index = try loadIndex(from: url)
        let sectionIndex = level + 1
        guard index.sections.indices.contains(sectionIndex) else {
            throw ArchiveError.invalidSection
        }
        let raw = try decompressSection(index.sections[sectionIndex], from: index)
        return try parseLODSection(raw)
    }

    private static func parseSection0(_ data: Data, tolerances: [Double]) throws -> WorldArchiveMetadata {
        var offset = 0
        func ensure(_ n: Int) throws { if offset + n > data.count { throw ArchiveError.truncated } }
        return try data.withUnsafeBytes { raw in
            func u8() throws -> UInt8 { try ensure(1); let v = raw.loadUnaligned(fromByteOffset: offset, as: UInt8.self); offset += 1; return v }
            func u16() throws -> UInt16 { try ensure(2); let v = UInt16(littleEndian: raw.loadUnaligned(fromByteOffset: offset, as: UInt16.self)); offset += 2; return v }
            func u32() throws -> UInt32 { try ensure(4); let v = UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: offset, as: UInt32.self)); offset += 4; return v }
            func f32() throws -> Float { Float(bitPattern: try u32()) }
            func f64() throws -> Double {
                try ensure(8)
                let b = UInt64(littleEndian: raw.loadUnaligned(fromByteOffset: offset, as: UInt64.self))
                offset += 8
                return Double(bitPattern: b)
            }
            func ascii(_ len: Int) throws -> String {
                try ensure(len)
                let s = String(decoding: UnsafeRawBufferPointer(rebasing: raw[offset..<(offset + len)]), as: UTF8.self)
                offset += len
                return s
            }

            let centerCount = Int(try u32())
            var metaByISO: [String: CountryVisualMeta] = [:]
            metaByISO.reserveCapacity(centerCount)
            for _ in 0..<centerCount {
                let iso = try ascii(Int(try u8()))
                let lat = try f64()
                let lon = try f64()
                let rx = try f64()
                let ry = try f64()
                let rw = try f64()
                let rh = try f64()
                metaByISO[iso] = CountryVisualMeta(
                    center: CLLocationCoordinate2D(latitude: lat, longitude: lon),
                    mainBoundingRect: MKMapRect(x: rx, y: ry, width: rw, height: rh)
                )
            }

            let shapeCount = Int(try u32())
            var flatShapes: [WorldFlatShape] = []
            flatShapes.reserveCapacity(shapeCount)
            for _ in 0..<shapeCount {
                let iso = try ascii(Int(try u8()))
                let polyCount = Int(try u16())
                var polys: [WorldFlatPolygon] = []
                polys.reserveCapacity(polyCount)
                for _ in 0..<polyCount {
                    let ringCount = Int(try u16())
                    var rings: [[CGPoint]] = []
                    rings.reserveCapacity(ringCount)
                    for _ in 0..<ringCount {
                        let ptCount = Int(try u32())
                        var pts: [CGPoint] = []
                        pts.reserveCapacity(ptCount)
                        for _ in 0..<ptCount {
                            let x = CGFloat(try f32())
                            let y = CGFloat(try f32())
                            pts.append(CGPoint(x: x, y: y))
                        }
                        rings.append(pts)
                    }
                    polys.append(WorldFlatPolygon(rings: rings))
                }
                flatShapes.append(WorldFlatShape(iso: iso, polygons: polys))
            }

            return WorldArchiveMetadata(tolerances: tolerances, metaByISO: metaByISO, flatShapes: flatShapes)
        }
    }

    private static func parseLODSection(_ data: Data) throws -> [MKOverlay] {
        var offset = 0
        func ensure(_ n: Int) throws { if offset + n > data.count { throw ArchiveError.truncated } }
        return try data.withUnsafeBytes { raw in
            func u8() throws -> UInt8 { try ensure(1); let v = raw.loadUnaligned(fromByteOffset: offset, as: UInt8.self); offset += 1; return v }
            func u16() throws -> UInt16 { try ensure(2); let v = UInt16(littleEndian: raw.loadUnaligned(fromByteOffset: offset, as: UInt16.self)); offset += 2; return v }
            func u32() throws -> UInt32 { try ensure(4); let v = UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: offset, as: UInt32.self)); offset += 4; return v }
            func i32() throws -> Int32 { try ensure(4); let v = Int32(littleEndian: raw.loadUnaligned(fromByteOffset: offset, as: Int32.self)); offset += 4; return v }
            func ascii(_ len: Int) throws -> String {
                try ensure(len)
                let s = String(decoding: UnsafeRawBufferPointer(rebasing: raw[offset..<(offset + len)]), as: UTF8.self)
                offset += len
                return s
            }
            func readRing() throws -> [MKMapPoint] {
                let count = Int(try u32())
                guard count > 0 else { return [] }
                var pts: [MKMapPoint] = []
                pts.reserveCapacity(count)
                var px = Int64(try i32())
                var py = Int64(try i32())
                pts.append(MKMapPoint(x: Double(px) / coordScale, y: Double(py) / coordScale))
                for _ in 1..<count {
                    px += Int64(try i32())
                    py += Int64(try i32())
                    pts.append(MKMapPoint(x: Double(px) / coordScale, y: Double(py) / coordScale))
                }
                return pts
            }

            let featureCount = Int(try u32())
            var overlays: [MKOverlay] = []
            overlays.reserveCapacity(featureCount)
            for _ in 0..<featureCount {
                let isoLen = Int(try u8())
                let iso = isoLen > 0 ? try ascii(isoLen) : nil
                let polyCount = Int(try u16())
                var parts: [MKPolygon] = []
                parts.reserveCapacity(polyCount)
                for _ in 0..<polyCount {
                    let holeCount = Int(try u16())
                    let outer = try readRing()
                    var holes: [MKPolygon] = []
                    holes.reserveCapacity(holeCount)
                    for _ in 0..<holeCount {
                        let holePts = try readRing()
                        if holePts.count >= 3 {
                            holePts.withUnsafeBufferPointer { buf in
                                if let base = buf.baseAddress {
                                    holes.append(MKPolygon(points: base, count: buf.count))
                                }
                            }
                        }
                    }
                    if outer.count >= 3 {
                        outer.withUnsafeBufferPointer { buf in
                            if let base = buf.baseAddress {
                                parts.append(MKPolygon(
                                    points: base,
                                    count: buf.count,
                                    interiorPolygons: holes.isEmpty ? nil : holes
                                ))
                            }
                        }
                    }
                }
                guard !parts.isEmpty else { continue }
                let shape: MKShape & MKOverlay = parts.count == 1 ? parts[0] : MKMultiPolygon(parts)
                shape.title = iso
                overlays.append(shape)
            }
            return overlays
        }
    }

    static func clearCache() {
        lock.lock()
        cachedIndex = nil
        cachedMetadata = nil
        lock.unlock()
    }
}
