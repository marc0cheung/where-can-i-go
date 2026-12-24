#!/usr/bin/env python3
"""
Prepares static data files for where-can-i-go-web/public/data/ from the single
source of truth in where-can-i-go-ios/ (read-only).

Outputs:
- Copied JSON resources:
  countries.json, default_visas_{HKG,MAC,CHN,TWN}.json, airline_destinations.json
- world-countries.geojson: WGS84 GeoJSON simplified at 0.04° tolerance
  (keeping each country's largest polygon so city-states survive), rounded to 4 decimals.
- country-centers.json: visual center (lon/lat) + bbox per ISO3 computed on the
  largest Mercator polygon.
- world-flat.json: unit-space [0, 1] x [0, 1] flat shapes (simplified at 0.55°,
  holes preserved) for Travel Passport canvas rendering.
"""

from __future__ import annotations

import json
import math
import shutil
import sys
from pathlib import Path

WORLD_WIDTH = 268435456.0
MAX_LAT = 85.05112877980659
SIMPLIFY_TOLERANCE_DEG = 0.075
FLAT_TOLERANCE_DEGREES = 1.1
FLAT_LAT_TOP = 83.0
FLAT_LAT_BOTTOM = -56.0
COORD_DECIMALS = 3
FLAT_DECIMALS = 3

ROOT = Path(__file__).resolve().parent.parent
SRC_GEOJSON = ROOT / "where-can-i-go-ios" / "DataSource" / "world-countries.geojson"
SRC_RES = ROOT / "where-can-i-go-ios" / "whereCanIGo" / "Resources"
OUT_DIR = ROOT / "where-can-i-go-web" / "public" / "data"

COPY_FILES = [
    "countries.json",
    "default_visas_HKG.json",
    "default_visas_MAC.json",
    "default_visas_CHN.json",
    "default_visas_TWN.json",
    "airline_destinations.json",
]

GEO_OUTPUTS = [
    OUT_DIR / "world-countries.geojson",
    OUT_DIR / "country-centers.json",
    OUT_DIR / "world-flat.json",
]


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


def mercator_to_lonlat(x: float, y: float) -> tuple[float, float]:
    lon = (x / WORLD_WIDTH) * 360.0 - 180.0
    n = math.pi - 2.0 * math.pi * (y / WORLD_WIDTH)
    lat = math.degrees(math.atan(0.5 * (math.exp(n) - math.exp(-n))))
    return (lon, lat)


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


def mark_rdp(
    points: list[tuple[float, float]],
    start: int,
    end: int,
    tolerance: float,
    keep: list[bool],
) -> None:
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


def ensure_closed_rounded(ring: list[tuple[float, float]], decimals: int) -> list[list[float]]:
    out = [[round(x, decimals), round(y, decimals)] for x, y in ring]
    if len(out) >= 3 and out[0] != out[-1]:
        out.append([out[0][0], out[0][1]])
    return out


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


def extract_polygons(geometry: dict) -> list[tuple[list[tuple[float, float]], list[list[tuple[float, float]]]]]:
    gtype = geometry.get("type")
    coords = geometry.get("coordinates") or []
    raw_polys = []
    if gtype == "Polygon":
        raw_polys = [coords]
    elif gtype == "MultiPolygon":
        raw_polys = coords

    result = []
    for poly in raw_polys:
        if not poly:
            continue
        outer = [(float(pt[0]), float(pt[1])) for pt in poly[0] if len(pt) >= 2]
        if len(outer) < 3:
            continue
        holes = [
            [(float(pt[0]), float(pt[1])) for pt in ring if len(pt) >= 2]
            for ring in poly[1:]
        ]
        holes = [h for h in holes if len(h) >= 3]
        result.append((outer, holes))
    return result


def copy_static_resources() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for name in COPY_FILES:
        src = SRC_RES / name
        dst = OUT_DIR / name
        if not src.exists():
            raise FileNotFoundError(f"Missing required source file: {src}")
        if not dst.exists() or src.stat().st_mtime > dst.stat().st_mtime:
            shutil.copy2(src, dst)


def generate_geometry() -> None:
    print(f"Reading {SRC_GEOJSON}...")
    geo = json.loads(SRC_GEOJSON.read_bytes())
    features = geo.get("features", [])
    print(f"Loaded {len(features)} features")

    flat_tol_unit = FLAT_TOLERANCE_DEGREES / 360.0
    out_features: list[dict] = []
    centers: dict[str, dict] = {}
    flat_shapes: dict[str, list[list[list[list[float]]]]] = {}

    for feature in features:
        iso3 = extract_iso3(feature.get("properties"))
        if not iso3:
            continue
        geom = feature.get("geometry")
        if not geom:
            continue

        polys = extract_polygons(geom)
        if not polys:
            continue

        # Identify the largest polygon (in Mercator area proxy) so tiny countries keep at least one polygon.
        largest_idx = 0
        largest_area = -1.0
        merc_polys = []
        for idx, (outer, holes) in enumerate(polys):
            m_outer = [project_mercator(lon, lat) for lon, lat in outer]
            m_holes = [[project_mercator(lon, lat) for lon, lat in h] for h in holes]
            rect = bounding_rect(m_outer)
            area = rect[2] * rect[3]
            if area > largest_area:
                largest_area = area
                largest_idx = idx
            merc_polys.append((m_outer, m_holes, rect))

        # 1) Visual center + overall WGS84 bbox
        main_m_outer, main_m_holes, main_rect = merc_polys[largest_idx]
        vc_x, vc_y = visual_center(main_m_outer, main_m_holes, main_rect)
        vc_lon, vc_lat = mercator_to_lonlat(vc_x, vc_y)

        # Compute bbox across main polygon (better framing for countries with distant territories like FRA/USA)
        main_outer_ll = polys[largest_idx][0]
        lons = [p[0] for p in main_outer_ll]
        lats = [p[1] for p in main_outer_ll]
        centers[iso3] = {
            "lon": round(vc_lon, 4),
            "lat": round(vc_lat, 4),
            "bbox": [
                round(min(lons), 4),
                round(min(lats), 4),
                round(max(lons), 4),
                round(max(lats), 4),
            ],
        }

        # 2) Simplified WGS84 GeoJSON polygons
        simplified_polys: list[list[list[list[float]]]] = []
        for idx, (outer, holes) in enumerate(polys):
            res = simplify_polygon(outer, holes, SIMPLIFY_TOLERANCE_DEG, keep_tiny=(idx == largest_idx))
            if res is None:
                continue
            s_outer, s_holes = res
            outer_r = ensure_closed_rounded(s_outer, COORD_DECIMALS)
            if len(outer_r) < 4:
                continue
            rings = [outer_r]
            for h in s_holes:
                h_r = ensure_closed_rounded(h, COORD_DECIMALS)
                if len(h_r) >= 4:
                    rings.append(h_r)
            simplified_polys.append(rings)

        if simplified_polys:
            if len(simplified_polys) == 1:
                out_geom = {"type": "Polygon", "coordinates": simplified_polys[0]}
            else:
                out_geom = {"type": "MultiPolygon", "coordinates": simplified_polys}
            out_features.append(
                {
                    "type": "Feature",
                    "properties": {"iso3": iso3},
                    "geometry": out_geom,
                }
            )

        # 3) Flat unit-space shapes for Travel Passport canvas (skip Antarctica like WorldMapView)
        if iso3 != "ATA":
            f_polys: list[list[list[list[float]]]] = []
            for idx, (outer, holes) in enumerate(polys):
                f_outer = [project_flat(lon, lat) for lon, lat in outer if lat >= -65.0]
                if len(f_outer) < 3:
                    continue
                f_holes = [
                    [project_flat(lon, lat) for lon, lat in h]
                    for h in holes
                ]
                res = simplify_polygon(
                    f_outer,
                    f_holes,
                    flat_tol_unit * (1.0 if idx == largest_idx else 3.5),
                    keep_tiny=(idx == largest_idx),
                )
                if res is None:
                    continue
                so, sh = res
                # Filter out degenerate sub-unit artifacts after clamping
                rings = [ensure_closed_rounded(so, FLAT_DECIMALS)]
                for h in sh:
                    hr = ensure_closed_rounded(h, FLAT_DECIMALS)
                    if len(hr) >= 4:
                        rings.append(hr)
                if len(rings[0]) >= 4:
                    f_polys.append(rings)
            if f_polys:
                flat_shapes[iso3] = f_polys

    out_geojson_path = OUT_DIR / "world-countries.geojson"
    out_centers_path = OUT_DIR / "country-centers.json"
    out_flat_path = OUT_DIR / "world-flat.json"

    fc = {"type": "FeatureCollection", "features": out_features}
    out_geojson_path.write_text(json.dumps(fc, separators=(",", ":")), encoding="utf-8")
    out_centers_path.write_text(json.dumps(centers, separators=(",", ":")), encoding="utf-8")
    out_flat_path.write_text(json.dumps(flat_shapes, separators=(",", ":")), encoding="utf-8")

    for p in (out_geojson_path, out_centers_path, out_flat_path):
        print(f"Wrote {p.relative_to(ROOT)} ({p.stat().st_size:,} bytes)")
    print(f"Countries in GeoJSON: {len(out_features)}, centers: {len(centers)}, flat: {len(flat_shapes)}")


def main() -> None:
    force = "--force" in sys.argv
    copy_static_resources()

    src_mtime = SRC_GEOJSON.stat().st_mtime
    needs_geo = force or any(
        (not p.exists()) or (p.stat().st_mtime < src_mtime) for p in GEO_OUTPUTS
    )
    if needs_geo:
        generate_geometry()
    else:
        print("Web geometry data is up to date (use --force to regenerate).")


if __name__ == "__main__":
    main()
