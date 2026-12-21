#!/usr/bin/env python3
"""
Pre-bakes where-can-i-go-ios/DataSource/world-countries.geojson into a compact,
compressed binary LOD archive (whereCanIGo/Resources/world-countries.lodbin).

Contents:
- Section 0: precomputed visual centers + main polygon bounding rects +
  simplified unit-space [0, 1] x [0, 1] flat shapes (with interior enclave holes)
  for WorldMapView.
- Sections 1..5: all 5 exact Web Mercator LOD levels (tolerances 0.2, 0.06, 0.02,
  0.006, and 0.0 raw 1:10m) matching CountryMapGeometry.swift.

Each section is compressed independently with raw DEFLATE (wbits=-15) so iOS can
decompress directly with NSData.decompressed(using: .zlib).
"""

from __future__ import annotations

import json
import math
import struct
import zlib
from pathlib import Path

WORLD_WIDTH = 268435456.0  # MKMapSize.world.width
MAX_LAT = 85.05112877980659
COORD_SCALE = 4.0  # 0.25 map-point precision (~3.7 cm at equator), fits cleanly in uint32

TOLERANCE_DEGREES = [0.2, 0.06, 0.02, 0.006, 0.0]
FLAT_TOLERANCE_DEGREES = 0.55
FLAT_LAT_TOP = 83.0
FLAT_LAT_BOTTOM = -56.0

ROOT = Path(__file__).resolve().parent.parent
SRC_GEOJSON = ROOT / "where-can-i-go-ios" / "DataSource" / "world-countries.geojson"
OUT_LODBIN = ROOT / "where-can-i-go-ios" / "whereCanIGo" / "Resources" / "world-countries.lodbin"


def extract_iso3(props: dict | None) -> str:
    if not isinstance(props, dict):
        return ""
    for key in ("ISO_A3", "ISO3166-1-Alpha-3", "iso_a3", "ADM0_A3", "id", "ISO3"):
        value = props.get(key)
        if isinstance(value, str) and len(value) == 3 and value != "-99":
            return value.upper()
    name = props.get("name")
    if name == "France":
        return "FRA"
    if name == "Norway":
        return "NOR"
    if name == "Kosovo":
        return "XKX"
    return ""


def project_mercator(lon: float, lat: float) -> tuple[float, float]:
    clamped_lat = max(-MAX_LAT, min(MAX_LAT, lat))
    x = (lon + 180.0) / 360.0 * WORLD_WIDTH
    sin_lat = math.sin(math.radians(clamped_lat))
    y = (0.5 - math.log((1.0 + sin_lat) / (1.0 - sin_lat)) / (4.0 * math.pi)) * WORLD_WIDTH
    x = max(0.0, min(WORLD_WIDTH, x))
    y = max(0.0, min(WORLD_WIDTH, y))
    return (x, y)


def project_flat(lon: float, lat: float) -> tuple[float, float]:
    x = (lon + 180.0) / 360.0
    y = (FLAT_LAT_TOP - lat) / (FLAT_LAT_TOP - FLAT_LAT_BOTTOM)
    return (x, y)


def bounding_rect(ring: list[tuple[float, float]]) -> tuple[float, float, float, float]:
    xs = [p[0] for p in ring]
    ys = [p[1] for p in ring]
    min_x, max_x = min(xs), max(xs)
    min_y, max_y = min(ys), max(ys)
    return (min_x, min_y, max_x - min_x, max_y - min_y)


def squared_dist(a: tuple[float, float], b: tuple[float, float]) -> float:
    dx = a[0] - b[0]
    dy = a[1] - b[1]
    return dx * dx + dy * dy


def segment_dist(p: tuple[float, float], a: tuple[float, float], b: tuple[float, float]) -> float:
    dx = b[0] - a[0]
    dy = b[1] - a[1]
    len_sq = dx * dx + dy * dy
    if len_sq == 0.0:
        return math.hypot(p[0] - a[0], p[1] - a[1])
    t = max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / len_sq))
    return math.hypot(p[0] - (a[0] + t * dx), p[1] - (a[1] + t * dy))


def mark_rdp(points: list[tuple[float, float]], start: int, end: int, tolerance: float, keep: list[bool]) -> None:
    stack = [(start, end)]
    while stack:
        a, b = stack.pop()
        if b <= a + 1:
            continue
        pa, pb = points[a], points[b]
        max_d = -1.0
        index = a
        for i in range(a + 1, b):
            d = segment_dist(points[i], pa, pb)
            if d > max_d:
                max_d = d
                index = i
        if max_d > tolerance:
            keep[index] = True
            stack.append((a, index))
            stack.append((index, b))


def simplify_ring(ring: list[tuple[float, float]], tolerance: float) -> list[tuple[float, float]]:
    if tolerance <= 0.0 or len(ring) <= 4:
        return ring
    pts = ring[:-1] if (ring[0][0] == ring[-1][0] and ring[0][1] == ring[-1][1]) else list(ring)
    if len(pts) <= 4:
        return ring

    p0 = pts[0]
    split = 0
    farthest = -1.0
    for i in range(1, len(pts)):
        d = squared_dist(pts[i], p0)
        if d > farthest:
            farthest = d
            split = i
    if split == 0:
        return ring

    closed = pts + [p0]
    keep = [False] * len(closed)
    keep[0] = True
    keep[split] = True
    keep[-1] = True
    mark_rdp(closed, 0, split, tolerance, keep)
    mark_rdp(closed, split, len(closed) - 1, tolerance, keep)
    result = [closed[i] for i, k in enumerate(keep) if k]
    return result if len(result) >= 4 else ring


def simplify_polygon(
    outer: list[tuple[float, float]],
    holes: list[list[tuple[float, float]]],
    tolerance: float,
    keep_tiny: bool,
) -> tuple[list[tuple[float, float]], list[list[tuple[float, float]]]] | None:
    if len(outer) < 3:
        return None
    if tolerance <= 0.0:
        return (outer, [h for h in holes if len(h) >= 3])
    _, _, w, h = bounding_rect(outer)
    if not keep_tiny and max(w, h) < tolerance:
        return None
    s_outer = simplify_ring(outer, tolerance)
    if len(s_outer) < 3:
        return None
    s_holes = []
    for hole in holes:
        res = simplify_polygon(hole, [], tolerance, keep_tiny=False)
        if res is not None:
            s_holes.append(res[0])
    return (s_outer, s_holes)


def mercator_to_latlon(x: float, y: float) -> tuple[float, float]:
    lon = (x / WORLD_WIDTH) * 360.0 - 180.0
    n = math.pi - 2.0 * math.pi * (y / WORLD_WIDTH)
    lat = math.degrees(math.atan(0.5 * (math.exp(n) - math.exp(-n))))
    return (lat, lon)


def visual_center(
    outer: list[tuple[float, float]],
    holes: list[list[tuple[float, float]]],
    rect: tuple[float, float, float, float],
) -> tuple[float, float]:
    min_x, min_y, w, h = rect
    cx = min_x + w * 0.5
    cy = min_y + h * 0.5
    rings = [outer] + holes

    def crossings(y: float) -> list[float]:
        xs: list[float] = []
        for ring in rings:
            if len(ring) < 2:
                continue
            ax, ay = ring[-1]
            for bx, by in ring:
                if (ay > y) != (by > y):
                    xs.append(ax + (y - ay) * (bx - ax) / (by - ay))
                ax, ay = bx, by
        xs.sort()
        return xs

    c_xs = crossings(cy)
    inside = sum(1 for x in c_xs if x < cx) % 2 == 1
    if inside:
        return (cx, cy)

    best_width = 0.0
    best_pt = (cx, cy)
    for frac in (0.5, 0.4, 0.6, 0.3, 0.7, 0.2, 0.8):
        y = min_y + h * frac
        xs = crossings(y)
        i = 0
        while i + 1 < len(xs):
            span = xs[i + 1] - xs[i]
            if span > best_width:
                best_width = span
                best_pt = ((xs[i] + xs[i + 1]) * 0.5, y)
            i += 2
    return best_pt


def deflate_raw(data: bytes) -> bytes:
    comp = zlib.compressobj(level=9, method=zlib.DEFLATED, wbits=-15)
    return comp.compress(data) + comp.flush()


def encode_mercator_ring(buf: bytearray, ring: list[tuple[float, float]]) -> None:
    buf.extend(struct.pack("<I", len(ring)))
    if not ring:
        return
    # Delta-encode quantized uint32 coordinates for huge compression wins with ~3.7 cm precision.
    x0 = int(round(ring[0][0] * COORD_SCALE))
    y0 = int(round(ring[0][1] * COORD_SCALE))
    buf.extend(struct.pack("<ii", x0, y0))
    prev_x, prev_y = x0, y0
    for x, y in ring[1:]:
        qx = int(round(x * COORD_SCALE))
        qy = int(round(y * COORD_SCALE))
        buf.extend(struct.pack("<ii", qx - prev_x, qy - prev_y))
        prev_x, prev_y = qx, qy


def main() -> None:
    print(f"Reading {SRC_GEOJSON}...")
    raw_bytes = SRC_GEOJSON.read_bytes()
    geo = json.loads(raw_bytes)
    features = geo.get("features", [])
    print(f"Loaded {len(features)} features ({len(raw_bytes):,} bytes)")

    tolerances_mp = [deg * WORLD_WIDTH / 360.0 for deg in TOLERANCE_DEGREES]
    flat_tol_unit = FLAT_TOLERANCE_DEGREES / 360.0

    # Per-ISO tracking of the largest raw Mercator polygon (matches CountryMapView.Coordinator.mainPolygon)
    main_poly_by_iso: dict[str, tuple[float, tuple[float, float, float, float], list[tuple[float, float]], list[list[tuple[float, float]]]]] = {}

    lod_features: list[list[tuple[str, list[tuple[list[tuple[float, float]], list[list[tuple[float, float]]]]]]]] = [
        [] for _ in tolerances_mp
    ]
    flat_shapes: list[tuple[str, list[list[list[tuple[float, float]]]]]] = []

    for feature in features:
        geom = feature.get("geometry")
        if not geom:
            continue
        iso = extract_iso3(feature.get("properties"))
        gtype = geom.get("type")
        coords_raw = geom.get("coordinates")
        if gtype == "Polygon":
            raw_polys = [coords_raw]
        elif gtype == "MultiPolygon":
            raw_polys = coords_raw
        else:
            continue

        merc_polys: list[tuple[list[tuple[float, float]], list[list[tuple[float, float]]]]] = []
        flat_polys_for_feature: list[list[list[tuple[float, float]]]] = []

        for poly in raw_polys:
            if not poly or not poly[0] or len(poly[0]) < 3:
                continue
            outer_merc = [project_mercator(pt[0], pt[1]) for pt in poly[0]]
            holes_merc = [[project_mercator(pt[0], pt[1]) for pt in h] for h in poly[1:] if len(h) >= 3]
            merc_polys.append((outer_merc, holes_merc))

            if iso:
                rect = bounding_rect(outer_merc)
                area = rect[2] * rect[3]
                prev = main_poly_by_iso.get(iso)
                if prev is None or area > prev[0]:
                    main_poly_by_iso[iso] = (area, rect, outer_merc, holes_merc)

            # Build flat unit-space polygon WITH enclave holes for WorldMapView.
            outer_flat = [project_flat(pt[0], pt[1]) for pt in poly[0]]
            holes_flat = [[project_flat(pt[0], pt[1]) for pt in h] for h in poly[1:] if len(h) >= 3]
            flat_simplified = simplify_polygon(outer_flat, holes_flat, flat_tol_unit, keep_tiny=False)
            if flat_simplified is not None and len(flat_simplified[0]) >= 3:
                # Filter out tiny holes at world poster scale
                rings = [flat_simplified[0]] + [h for h in flat_simplified[1] if len(h) >= 3]
                flat_polys_for_feature.append(rings)

        if not merc_polys:
            continue

        if flat_polys_for_feature:
            flat_shapes.append((iso, flat_polys_for_feature))

        # Largest polygon index in this feature for keepTiny rule.
        largest_idx = max(
            range(len(merc_polys)),
            key=lambda i: (bounding_rect(merc_polys[i][0])[2] * bounding_rect(merc_polys[i][0])[3]),
        )

        for level_idx, tol in enumerate(tolerances_mp):
            parts = []
            for p_idx, (outer, holes) in enumerate(merc_polys):
                res = simplify_polygon(outer, holes, tol, keep_tiny=(p_idx == largest_idx))
                if res is not None:
                    parts.append(res)
            if parts:
                lod_features[level_idx].append((iso, parts))

    # Build Section 0: metadata (visual centers + main bounding rects) + WorldMapView flat shapes.
    sec0 = bytearray()
    sec0.extend(struct.pack("<I", len(main_poly_by_iso)))
    for iso in sorted(main_poly_by_iso.keys()):
        _, rect, outer, holes = main_poly_by_iso[iso]
        cx, cy = visual_center(outer, holes, rect)
        lat, lon = mercator_to_latlon(cx, cy)
        iso_bytes = iso.encode("ascii")
        sec0.extend(struct.pack("<B", len(iso_bytes)))
        sec0.extend(iso_bytes)
        sec0.extend(struct.pack("<dddddd", lat, lon, rect[0], rect[1], rect[2], rect[3]))

    sec0.extend(struct.pack("<I", len(flat_shapes)))
    flat_pts_total = 0
    for iso, polys in flat_shapes:
        iso_bytes = iso.encode("ascii")
        sec0.extend(struct.pack("<B", len(iso_bytes)))
        sec0.extend(iso_bytes)
        sec0.extend(struct.pack("<H", len(polys)))
        for rings in polys:
            sec0.extend(struct.pack("<H", len(rings)))
            for ring in rings:
                flat_pts_total += len(ring)
                sec0.extend(struct.pack("<I", len(ring)))
                for x, y in ring:
                    sec0.extend(struct.pack("<ff", x, y))

    sections_raw: list[bytes] = [bytes(sec0)]
    for level_idx, feat_list in enumerate(lod_features):
        buf = bytearray()
        buf.extend(struct.pack("<I", len(feat_list)))
        pts_total = 0
        for iso, parts in feat_list:
            iso_bytes = iso.encode("ascii")
            buf.extend(struct.pack("<B", len(iso_bytes)))
            buf.extend(iso_bytes)
            buf.extend(struct.pack("<H", len(parts)))
            for outer, holes in parts:
                buf.extend(struct.pack("<H", len(holes)))
                pts_total += len(outer)
                encode_mercator_ring(buf, outer)
                for hole in holes:
                    pts_total += len(hole)
                    encode_mercator_ring(buf, hole)
        print(f"LOD {level_idx} (tol={TOLERANCE_DEGREES[level_idx]}°): {len(feat_list)} features, {pts_total:,} pts, raw={len(buf):,} bytes")
        sections_raw.append(bytes(buf))

    print(f"Section 0 (centers={len(main_poly_by_iso)}, flatShapes={len(flat_shapes)}, flatPts={flat_pts_total:,}): raw={len(sec0):,} bytes")

    # Compress each section independently with raw DEFLATE (Apple CompressionAlgorithm.zlib).
    compressed_sections = [deflate_raw(s) for s in sections_raw]
    section_count = len(compressed_sections)

    header_size = 8 + 2 + 1 + 1 + (len(tolerances_mp) * 8) + (section_count * 12)
    out = bytearray()
    out.extend(b"WCIGLOD1")
    out.extend(struct.pack("<HBB", 1, len(tolerances_mp), 0))
    for tol in tolerances_mp:
        out.extend(struct.pack("<d", tol))

    offset = header_size
    for raw_s, comp_s in zip(sections_raw, compressed_sections):
        out.extend(struct.pack("<III", offset, len(comp_s), len(raw_s)))
        offset += len(comp_s)

    for comp_s in compressed_sections:
        out.extend(comp_s)

    OUT_LODBIN.parent.mkdir(parents=True, exist_ok=True)
    OUT_LODBIN.write_bytes(out)

    print(f"\nWrote {OUT_LODBIN}")
    print(f"Total size: {len(out):,} bytes ({len(out) / (1024 * 1024):.2f} MB) vs GeoJSON {len(raw_bytes) / (1024 * 1024):.2f} MB ({len(out) * 100 / len(raw_bytes):.1f}%)")
    for idx, (raw_s, comp_s) in enumerate(zip(sections_raw, compressed_sections)):
        print(f"  Section {idx}: {len(comp_s):>10,} bytes compressed (raw {len(raw_s):>10,} bytes)")


if __name__ == "__main__":
    main()
