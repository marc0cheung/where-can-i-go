import { describe, expect, it } from 'vitest';
import {
  DESKTOP_HOME_BOTTOM_PX,
  HOME_BUTTON_RIGHT_PX,
  HOME_BUTTON_SIZE_PX,
  MAX_CAMERA_LATITUDE,
  MAX_HOME_ZOOM,
  MIN_HOME_ZOOM,
  computeHomeButtonLayout,
  computeHomeSpinFrame,
  computeHomeTargetZoom,
  computeShortestLonDelta,
  normalizeLongitude,
  validateCenterCoordinates,
} from '../globeSpin';
import type { CountryCenter } from '../types';

const HKG_CENTER: CountryCenter = {
  lon: 114.1491,
  lat: 22.4112,
  bbox: [113.897, 22.2583, 114.4013, 22.5639],
};

const MAC_CENTER: CountryCenter = {
  lon: 113.5599,
  lat: 22.1356,
  bbox: [113.5322, 22.1054, 113.5875, 22.1658],
};

const TWN_CENTER: CountryCenter = {
  lon: 121.0289,
  lat: 23.6069,
  bbox: [120.0524, 21.9046, 122.0054, 25.2874],
};

const CHN_CENTER: CountryCenter = {
  lon: 104.1874,
  lat: 38.8146,
  bbox: [73.6023, 20.2383, 134.7726, 53.5694],
};

const RUS_CENTER: CountryCenter = {
  lon: 103.664,
  lat: 65.1018,
  bbox: [27.328, 41.1927, 180, 77.7375],
};

const ATA_CENTER: CountryCenter = {
  lon: 0,
  lat: -78.416,
  bbox: [-180, -90, 180, -63.2148],
};

describe('normalizeLongitude', () => {
  it('preserves values already in [-180, 180]', () => {
    expect(normalizeLongitude(0)).toBe(0);
    expect(normalizeLongitude(114.15)).toBeCloseTo(114.15);
    expect(normalizeLongitude(-180)).toBe(-180);
    expect(normalizeLongitude(180)).toBe(180);
  });

  it('wraps values outside [-180, 180] across multiple revolutions', () => {
    expect(normalizeLongitude(190)).toBeCloseTo(-170);
    expect(normalizeLongitude(-190)).toBeCloseTo(170);
    expect(normalizeLongitude(360)).toBe(0);
    expect(normalizeLongitude(-360)).toBe(0);
    expect(Object.is(normalizeLongitude(-360), -0)).toBe(false);
    expect(normalizeLongitude(720 + 114)).toBeCloseTo(114);
    expect(normalizeLongitude(-540)).toBe(-180);
  });

  it('returns 0 for non-finite inputs', () => {
    expect(normalizeLongitude(Number.NaN)).toBe(0);
    expect(normalizeLongitude(Number.POSITIVE_INFINITY)).toBe(0);
    expect(normalizeLongitude(Number.NEGATIVE_INFINITY)).toBe(0);
  });
});

describe('validateCenterCoordinates', () => {
  it('validates and preserves valid country centers', () => {
    expect(validateCenterCoordinates(HKG_CENTER)).toEqual({
      lon: 114.1491,
      lat: 22.4112,
    });
  });

  it('clamps polar latitudes beyond [-85, 85] and normalizes out-of-range longitudes', () => {
    expect(
      validateCenterCoordinates({ lon: 195, lat: 95, bbox: [0, 0, 1, 1] }),
    ).toEqual({ lon: -165, lat: MAX_CAMERA_LATITUDE });

    expect(
      validateCenterCoordinates({ lon: -200, lat: -90, bbox: [0, 0, 1, 1] }),
    ).toEqual({ lon: 160, lat: -MAX_CAMERA_LATITUDE });
  });

  it('returns null for null, undefined, or non-finite coordinates', () => {
    expect(validateCenterCoordinates(null)).toBeNull();
    expect(validateCenterCoordinates(undefined)).toBeNull();
    expect(
      validateCenterCoordinates({ lon: Number.NaN, lat: 22, bbox: [0, 0, 1, 1] }),
    ).toBeNull();
    expect(
      validateCenterCoordinates({
        lon: 114,
        lat: Number.POSITIVE_INFINITY,
        bbox: [0, 0, 1, 1],
      }),
    ).toBeNull();
    expect(
      validateCenterCoordinates({
        lon: Number.NEGATIVE_INFINITY,
        lat: 0,
        bbox: [0, 0, 1, 1],
      }),
    ).toBeNull();
  });
});

describe('computeShortestLonDelta', () => {
  it('computes direct delta when not crossing antimeridian', () => {
    expect(computeShortestLonDelta(10, 40)).toBeCloseTo(30);
    expect(computeShortestLonDelta(40, 10)).toBeCloseTo(-30);
    expect(computeShortestLonDelta(114, 114)).toBe(0);
  });

  it('takes the shortest path across the antimeridian in both directions', () => {
    expect(computeShortestLonDelta(170, -170)).toBeCloseTo(20);
    expect(computeShortestLonDelta(-170, 170)).toBeCloseTo(-20);
    expect(computeShortestLonDelta(179.5, -179.5)).toBeCloseTo(1);
    expect(computeShortestLonDelta(-179.5, 179.5)).toBeCloseTo(-1);
  });

  it('handles unnormalized input longitudes and non-finite inputs safely', () => {
    expect(computeShortestLonDelta(370, 350)).toBeCloseTo(-20);
    expect(computeShortestLonDelta(Number.NaN, 10)).toBe(0);
    expect(computeShortestLonDelta(10, Number.POSITIVE_INFINITY)).toBe(0);
  });
});

describe('computeHomeTargetZoom', () => {
  it('caps small city-states (HKG, MAC, TWN) at MAX_HOME_ZOOM (5.2)', () => {
    expect(computeHomeTargetZoom(HKG_CENTER)).toBe(MAX_HOME_ZOOM);
    expect(computeHomeTargetZoom(MAC_CENTER)).toBe(MAX_HOME_ZOOM);
    expect(computeHomeTargetZoom(TWN_CENTER)).toBe(MAX_HOME_ZOOM);
  });

  it('preserves regional framing for medium/large countries and clamps huge spans to MIN_HOME_ZOOM (2.2)', () => {
    expect(computeHomeTargetZoom(CHN_CENTER)).toBeCloseTo(2.6);
    expect(computeHomeTargetZoom(RUS_CENTER)).toBe(MIN_HOME_ZOOM);
    expect(computeHomeTargetZoom(ATA_CENTER)).toBe(MIN_HOME_ZOOM);
    expect(
      computeHomeTargetZoom({
        lon: 138,
        lat: 36,
        bbox: [129, 30, 146, 45], // span 17 -> 4.2
      }),
    ).toBeCloseTo(4.2);
  });

  it('returns a safe clamped fallback when center or bbox is invalid', () => {
    const nullZoom = computeHomeTargetZoom(null);
    expect(nullZoom).toBeGreaterThanOrEqual(MIN_HOME_ZOOM);
    expect(nullZoom).toBeLessThanOrEqual(MAX_HOME_ZOOM);

    const nanZoom = computeHomeTargetZoom({
      lon: 114,
      lat: 22,
      bbox: [Number.NaN, 22, 115, 23],
    });
    expect(nanZoom).toBeGreaterThanOrEqual(MIN_HOME_ZOOM);
    expect(nanZoom).toBeLessThanOrEqual(MAX_HOME_ZOOM);
  });
});

describe('computeHomeSpinFrame', () => {
  const start = {
    lon: -74.0,
    lat: 40.7,
    zoom: 4.5,
    pitch: 45,
    bearing: 30,
  };
  const target = {
    lon: HKG_CENTER.lon,
    lat: HKG_CENTER.lat,
    zoom: MAX_HOME_ZOOM,
  };

  it('starts at exact start camera state when progress <= 0', () => {
    const frame0 = computeHomeSpinFrame(start, target, 0);
    expect(frame0).toEqual(start);

    const frameNeg = computeHomeSpinFrame(start, target, -0.5);
    expect(frameNeg).toEqual(start);
  });

  it('lands exactly on target with pitch 0 and bearing 0 when progress >= 1', () => {
    const frame1 = computeHomeSpinFrame(start, target, 1);
    expect(frame1).toEqual({
      lon: target.lon,
      lat: target.lat,
      zoom: target.zoom,
      pitch: 0,
      bearing: 0,
    });

    const frameOver = computeHomeSpinFrame(start, target, 1.8);
    expect(frameOver).toEqual(frame1);
  });

  it('completes 2 full revolutions plus shortest longitude delta with cubic ease-out', () => {
    // At t = 0.5, cubic ease-out is 1 - (0.5)^3 = 0.875
    const eased = 1 - Math.pow(0.5, 3);
    const shortestDelta = computeShortestLonDelta(start.lon, target.lon); // -74 -> 114.1491 => -171.8509
    const expectedLon = normalizeLongitude(start.lon + (720 + shortestDelta) * eased);
    const expectedLat = start.lat + (target.lat - start.lat) * eased;

    const mid = computeHomeSpinFrame(start, target, 0.5);
    expect(mid.lon).toBeCloseTo(expectedLon, 6);
    expect(mid.lat).toBeCloseTo(expectedLat, 6);
    expect(mid.pitch).toBeCloseTo(start.pitch * (1 - eased), 6);
    expect(mid.bearing).toBeCloseTo(start.bearing * (1 - eased), 6);
    expect(mid.lon).toBeGreaterThanOrEqual(-180);
    expect(mid.lon).toBeLessThanOrEqual(180);

    // Verify 2 full eastward revolutions by sampling monotonically along the spin
    let unwrappedDelta = 0;
    let prev = computeHomeSpinFrame(start, target, 0).lon;
    const steps = 100;
    for (let i = 1; i <= steps; i++) {
      const curr = computeHomeSpinFrame(start, target, i / steps).lon;
      let step = curr - prev;
      if (step < -180) step += 360;
      if (step > 180) step -= 360;
      unwrappedDelta += step;
      prev = curr;
    }
    expect(unwrappedDelta).toBeCloseTo(720 + shortestDelta, 4);
  });

  it('takes shortest path to bearing 0 when starting near 360° (e.g. 350° -> -10° -> 0°)', () => {
    const startNearWrap = { ...start, bearing: 350 };
    const mid = computeHomeSpinFrame(startNearWrap, target, 0.5);
    // normalized start bearing = -10, at t=0.5 (1-eased = 0.125) => -1.25
    expect(mid.bearing).toBeCloseTo(-1.25, 6);
  });

  it('keeps wrapped longitudes in [-180, 180] and clamps polar target latitudes', () => {
    const polarTarget = { lon: 175, lat: 95, zoom: 3.0 };
    const mid = computeHomeSpinFrame(
      { lon: -175, lat: -92, zoom: 5, pitch: 20, bearing: -40 },
      polarTarget,
      0.25,
    );
    expect(mid.lon).toBeGreaterThanOrEqual(-180);
    expect(mid.lon).toBeLessThanOrEqual(180);
    expect(mid.lat).toBeGreaterThanOrEqual(-MAX_CAMERA_LATITUDE);
    expect(mid.lat).toBeLessThanOrEqual(MAX_CAMERA_LATITUDE);

    const end = computeHomeSpinFrame(start, polarTarget, 1);
    expect(end.lat).toBe(MAX_CAMERA_LATITUDE);
  });

  it('handles NaN progress safely by landing at target', () => {
    const frame = computeHomeSpinFrame(start, target, Number.NaN);
    expect(frame).toEqual({
      lon: target.lon,
      lat: target.lat,
      zoom: target.zoom,
      pitch: 0,
      bearing: 0,
    });
  });
});

describe('computeHomeButtonLayout', () => {
  it('hides during passport onboarding on both mobile and desktop', () => {
    expect(
      computeHomeButtonLayout({
        isDesktop: true,
        sheetDetent: 'medium',
        detailCardHeight: 0,
        viewportHeight: 900,
        safeBottom: 0,
        safeTop: 0,
        needsPassportSelection: true,
      }).visible,
    ).toBe(false);

    expect(
      computeHomeButtonLayout({
        isDesktop: false,
        sheetDetent: 'low',
        detailCardHeight: 0,
        viewportHeight: 844,
        safeBottom: 34,
        safeTop: 59,
        needsPassportSelection: true,
      }).visible,
    ).toBe(false);
  });

  it('stays visible on desktop across all detents at bottomPx=48, rightPx=16', () => {
    for (const sheetDetent of ['low', 'medium', 'high'] as const) {
      expect(
        computeHomeButtonLayout({
          isDesktop: true,
          sheetDetent,
          detailCardHeight: 200,
          viewportHeight: 900,
          safeBottom: 0,
          safeTop: 0,
          needsPassportSelection: false,
        }),
      ).toEqual({
        visible: true,
        bottomPx: DESKTOP_HOME_BOTTOM_PX,
        rightPx: HOME_BUTTON_RIGHT_PX,
      });
    }
  });

  it('hides on mobile when sheetDetent is high, and shows at low/medium', () => {
    expect(
      computeHomeButtonLayout({
        isDesktop: false,
        sheetDetent: 'high',
        detailCardHeight: 0,
        viewportHeight: 844,
        safeBottom: 34,
        safeTop: 59,
        needsPassportSelection: false,
      }).visible,
    ).toBe(false);

    expect(
      computeHomeButtonLayout({
        isDesktop: false,
        sheetDetent: 'low',
        detailCardHeight: 0,
        viewportHeight: 844,
        safeBottom: 34,
        safeTop: 59,
        needsPassportSelection: false,
      }),
    ).toEqual({
      visible: true,
      bottomPx: 104 + 34 + 12,
      rightPx: HOME_BUTTON_RIGHT_PX,
    });

    expect(
      computeHomeButtonLayout({
        isDesktop: false,
        sheetDetent: 'medium',
        detailCardHeight: 0,
        viewportHeight: 844,
        safeBottom: 34,
        safeTop: 59,
        needsPassportSelection: false,
      }),
    ).toEqual({
      visible: true,
      bottomPx: 286 + 34 + 12,
      rightPx: HOME_BUTTON_RIGHT_PX,
    });
  });

  it('shifts above CountryDetailCard on mobile when detailCardHeight > 0', () => {
    expect(
      computeHomeButtonLayout({
        isDesktop: false,
        sheetDetent: 'medium',
        detailCardHeight: 164,
        viewportHeight: 844,
        safeBottom: 34,
        safeTop: 59,
        needsPassportSelection: false,
      }),
    ).toEqual({
      visible: true,
      bottomPx: 286 + 34 + 12 + 164 + 12,
      rightPx: HOME_BUTTON_RIGHT_PX,
    });
  });

  it('clamps bottomPx on short viewports so the button stays at least safeTop + 60 below viewport top', () => {
    const viewportHeight = 600;
    const safeTop = 20;
    const layout = computeHomeButtonLayout({
      isDesktop: false,
      sheetDetent: 'medium',
      detailCardHeight: 350,
      viewportHeight,
      safeBottom: 0,
      safeTop,
      needsPassportSelection: false,
    });
    expect(layout.visible).toBe(true);
    const topEdgeFromViewportTop = viewportHeight - layout.bottomPx - HOME_BUTTON_SIZE_PX;
    expect(topEdgeFromViewportTop).toBeGreaterThanOrEqual(safeTop + 60);
    expect(layout.bottomPx).toBe(viewportHeight - safeTop - 60 - HOME_BUTTON_SIZE_PX);
  });

  it('handles degenerate or non-finite inputs without returning NaN or negative bottomPx', () => {
    const layout = computeHomeButtonLayout({
      isDesktop: false,
      sheetDetent: 'medium',
      detailCardHeight: Number.NaN,
      viewportHeight: 80,
      safeBottom: -10,
      safeTop: Number.POSITIVE_INFINITY,
      needsPassportSelection: false,
    });
    expect(Number.isFinite(layout.bottomPx)).toBe(true);
    expect(layout.bottomPx).toBeGreaterThanOrEqual(0);
    expect(layout.rightPx).toBe(HOME_BUTTON_RIGHT_PX);
  });
});
