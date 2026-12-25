import type { CountryCenter, SheetDetent } from './types';

export const MAX_CAMERA_LATITUDE = 85;
export const MIN_HOME_ZOOM = 2.2;
export const MAX_HOME_ZOOM = 5.2;
export const DEFAULT_FALLBACK_HOME_ZOOM = 3.5;

export const HOME_SPIN_DURATION_MS = 2500;
export const HOME_SPIN_REVOLUTIONS = 2;

export const HOME_BUTTON_SIZE_PX = 44;
export const MOBILE_SHEET_LOW_HEIGHT = 104;
export const MOBILE_SHEET_MEDIUM_HEIGHT = 286;
export const MOBILE_HOME_GAP_PX = 12;
export const MOBILE_HOME_TOP_CLEARANCE_PX = 60;
export const DESKTOP_HOME_BOTTOM_PX = 48;
export const HOME_BUTTON_RIGHT_PX = 16;

export interface ValidatedCoordinates {
  lon: number;
  lat: number;
}

export interface HomeSpinCameraState {
  lon: number;
  lat: number;
  zoom: number;
  pitch: number;
  bearing: number;
}

export interface HomeSpinTarget {
  lon: number;
  lat: number;
  zoom: number;
}

export interface HomeButtonLayoutInput {
  isDesktop: boolean;
  sheetDetent: SheetDetent;
  detailCardHeight: number;
  viewportHeight: number;
  safeBottom: number;
  safeTop: number;
  needsPassportSelection: boolean;
}

export interface HomeButtonLayout {
  visible: boolean;
  bottomPx: number;
  rightPx: number;
}

function clampLatitude(lat: number): number {
  if (!Number.isFinite(lat)) return 0;
  const clamped = Math.max(-MAX_CAMERA_LATITUDE, Math.min(MAX_CAMERA_LATITUDE, lat));
  return clamped === 0 ? 0 : clamped;
}

/** Normalizes any finite longitude/angle in degrees to the closed interval [-180, 180]. */
export function normalizeLongitude(degrees: number): number {
  if (!Number.isFinite(degrees)) return 0;
  let lon = degrees % 360;
  if (lon > 180) lon -= 360;
  if (lon < -180) lon += 360;
  return lon === 0 ? 0 : lon;
}

/**
 * Validates a country center object, clamps latitude to [-85, 85], and normalizes
 * longitude to [-180, 180]. Returns null if center or its lon/lat are missing/non-finite.
 */
export function validateCenterCoordinates(
  center: CountryCenter | null | undefined,
): ValidatedCoordinates | null {
  if (!center || typeof center !== 'object') return null;
  if (typeof center.lon !== 'number' || typeof center.lat !== 'number') return null;
  if (!Number.isFinite(center.lon) || !Number.isFinite(center.lat)) return null;
  return {
    lon: normalizeLongitude(center.lon),
    lat: clampLatitude(center.lat),
  };
}

/**
 * Computes the shortest signed angular delta in [-180, 180] from `fromLon` to `toLon`
 * across the antimeridian (e.g. 170 -> -170 = +20, -170 -> 170 = -20).
 */
export function computeShortestLonDelta(fromLon: number, toLon: number): number {
  if (!Number.isFinite(fromLon) || !Number.isFinite(toLon)) return 0;
  const from = normalizeLongitude(fromLon);
  const to = normalizeLongitude(toLon);
  let delta = to - from;
  while (delta > 180) delta -= 360;
  while (delta < -180) delta += 360;
  return delta === 0 ? 0 : delta;
}

/**
 * Computes target zoom matching MapGlobe's bbox framing, clamped to [2.2, 5.2]
 * so small city-states (e.g. HKG/MAC) stay framed on the 3D globe.
 */
export function computeHomeTargetZoom(
  center: CountryCenter | null | undefined,
): number {
  if (
    !center ||
    !Array.isArray(center.bbox) ||
    center.bbox.length < 4 ||
    !center.bbox.slice(0, 4).every((v) => typeof v === 'number' && Number.isFinite(v))
  ) {
    return DEFAULT_FALLBACK_HOME_ZOOM;
  }

  const [minLon, minLat, maxLon, maxLat] = center.bbox;
  const lonSpan = Math.abs(maxLon - minLon);
  const latSpan = Math.abs(maxLat - minLat);
  const span = Math.max(lonSpan, latSpan);

  let rawZoom: number;
  if (span > 90) rawZoom = 1.85;
  else if (span > 50) rawZoom = 2.6;
  else if (span > 25) rawZoom = 3.4;
  else if (span > 12) rawZoom = 4.2;
  else if (span > 5) rawZoom = 5.1;
  else if (span > 2) rawZoom = 6.0;
  else if (span > 0.6) rawZoom = 7.0;
  else rawZoom = 7.8;

  return Math.max(MIN_HOME_ZOOM, Math.min(MAX_HOME_ZOOM, rawZoom));
}

/**
 * Computes the camera state at normalized progress `rawProgress` in [0, 1] for the
 * iOS-matched 2-revolution cubic ease-out globe spin to the passport country.
 */
export function computeHomeSpinFrame(
  start: HomeSpinCameraState,
  target: HomeSpinTarget,
  rawProgress: number,
): HomeSpinCameraState {
  const startLon = normalizeLongitude(start.lon);
  const startLat = clampLatitude(start.lat);
  const startZoom = Number.isFinite(start.zoom) ? Math.max(0, start.zoom) : MIN_HOME_ZOOM;
  const startPitch = Number.isFinite(start.pitch) ? Math.max(0, start.pitch) : 0;
  const startBearing = normalizeLongitude(start.bearing);

  const targetLon = normalizeLongitude(target.lon);
  const targetLat = clampLatitude(target.lat);
  const targetZoom = Number.isFinite(target.zoom)
    ? Math.max(0, target.zoom)
    : DEFAULT_FALLBACK_HOME_ZOOM;

  const t = Number.isFinite(rawProgress) ? Math.max(0, Math.min(1, rawProgress)) : 1;

  if (t <= 0) {
    return {
      lon: startLon,
      lat: startLat,
      zoom: startZoom,
      pitch: startPitch,
      bearing: startBearing,
    };
  }

  if (t >= 1) {
    return {
      lon: targetLon,
      lat: targetLat,
      zoom: targetZoom,
      pitch: 0,
      bearing: 0,
    };
  }

  const eased = 1 - Math.pow(1 - t, 3);
  const totalLonTravel =
    HOME_SPIN_REVOLUTIONS * 360 + computeShortestLonDelta(startLon, targetLon);
  const lon = normalizeLongitude(startLon + totalLonTravel * eased);
  const lat = clampLatitude(startLat + (targetLat - startLat) * eased);

  // Subtle mid-spin pull-out arc keeps the 3D globe visible when starting/ending zoomed in.
  const linearZoom = startZoom + (targetZoom - startZoom) * eased;
  const arcPullOut = Math.max(0, linearZoom - MIN_HOME_ZOOM) * 0.45 * Math.sin(Math.PI * t);
  const zoom = Math.max(1.2, linearZoom - arcPullOut);

  const rawPitch = startPitch * (1 - eased);
  const rawBearing = startBearing * (1 - eased);

  return {
    lon,
    lat,
    zoom,
    pitch: rawPitch === 0 ? 0 : rawPitch,
    bearing: rawBearing === 0 ? 0 : rawBearing,
  };
}

/**
 * Computes Home button visibility and bottom/right positioning across desktop and mobile
 * layouts while avoiding collisions with MapLibre attribution, CountryDetailCard, and safe areas.
 */
export function computeHomeButtonLayout(
  input: HomeButtonLayoutInput,
): HomeButtonLayout {
  const {
    isDesktop,
    sheetDetent,
    detailCardHeight,
    viewportHeight,
    safeBottom,
    safeTop,
    needsPassportSelection,
  } = input;

  const visible = !needsPassportSelection && (isDesktop || sheetDetent !== 'high');

  if (isDesktop) {
    return {
      visible,
      bottomPx: DESKTOP_HOME_BOTTOM_PX,
      rightPx: HOME_BUTTON_RIGHT_PX,
    };
  }

  const safeBottomPx = Number.isFinite(safeBottom) && safeBottom > 0 ? safeBottom : 0;
  const safeTopPx = Number.isFinite(safeTop) && safeTop > 0 ? safeTop : 0;
  const cardH = Number.isFinite(detailCardHeight) && detailCardHeight > 0 ? detailCardHeight : 0;
  const vh = Number.isFinite(viewportHeight) && viewportHeight > 0 ? viewportHeight : 844;

  const sheetVisibleHeight =
    sheetDetent === 'low' ? MOBILE_SHEET_LOW_HEIGHT : MOBILE_SHEET_MEDIUM_HEIGHT;

  const rawBottom =
    sheetVisibleHeight +
    safeBottomPx +
    MOBILE_HOME_GAP_PX +
    (cardH > 0 ? cardH + MOBILE_HOME_GAP_PX : 0);

  const maxBottom = Math.max(
    0,
    vh - safeTopPx - MOBILE_HOME_TOP_CLEARANCE_PX - HOME_BUTTON_SIZE_PX,
  );

  return {
    visible,
    bottomPx: Math.max(0, Math.min(rawBottom, maxBottom)),
    rightPx: HOME_BUTTON_RIGHT_PX,
  };
}
