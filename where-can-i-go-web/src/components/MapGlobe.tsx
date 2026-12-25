import { useCallback, useEffect, useRef, useState } from 'react';
import maplibregl, {
  type Map as MapLibreMap,
  type PaddingOptions,
  type StyleSpecification,
} from 'maplibre-gl';
import 'maplibre-gl/dist/maplibre-gl.css';
import { Globe, Map as MapIcon, Minus, Plus, RotateCw } from 'lucide-react';
import {
  HOME_SPIN_DURATION_MS,
  computeHomeSpinFrame,
  computeHomeTargetZoom,
  validateCenterCoordinates,
} from '../domain/globeSpin';
import {
  VISA_CATEGORY_COLORS,
  type CountryCenter,
  type SheetDetent,
} from '../domain/types';
import { loadWorldGeoJSON, type CountriesGeoJSON } from '../services/dataLoader';
import { useAppStore } from '../store/useAppStore';
import { useI18n } from '../i18n/useI18n';

const DARK_STYLE_URL = 'https://basemaps.cartocdn.com/gl/dark-matter-gl-style/style.json';

function prefersReducedMotion(): boolean {
  if (typeof window === 'undefined' || typeof window.matchMedia !== 'function') {
    return false;
  }
  return window.matchMedia('(prefers-reduced-motion: reduce)').matches;
}

function readSafeBottom(): number {
  if (typeof window === 'undefined' || typeof document === 'undefined') return 0;
  return parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--wcig-sab')) || 0;
}

function computeCameraPadding(
  sheetDetent: SheetDetent,
  desktopDetent: SheetDetent,
): PaddingOptions {
  const isMobile = typeof window !== 'undefined' ? window.innerWidth < 768 : false;
  if (isMobile) {
    const vh = typeof window !== 'undefined' ? window.innerHeight : 844;
    const safeBottom = readSafeBottom();
    const bottom =
      sheetDetent === 'low'
        ? 104 + safeBottom + 20
        : Math.min(Math.round(vh * 0.48), 286 + safeBottom + 24);
    return { top: 72, bottom, left: 20, right: 20 };
  }
  if (desktopDetent === 'low') {
    return { top: 48, bottom: 132, left: 48, right: 48 };
  }
  return { top: 64, bottom: 64, left: 420, right: 60 };
}

function createOfflineStyle(): StyleSpecification {
  return {
    version: 8,
    name: 'offline-dark',
    projection: { type: 'globe' },
    sources: {},
    layers: [
      {
        id: 'background',
        type: 'background',
        paint: {
          'background-color': '#0E2740',
        },
      },
    ],
  };
}

function applyGlobeAndSky(map: MapLibreMap, isGlobe: boolean) {
  try {
    map.setProjection({ type: isGlobe ? 'globe' : 'mercator' });
  } catch {
    // ignore if unsupported
  }

  try {
    map.setSky({
      'sky-color': '#000000',
      'horizon-color': '#4A8FE7',
      'sky-horizon-blend': 0.5,
      'atmosphere-blend': [
        'interpolate',
        ['linear'],
        ['zoom'],
        0,
        0.85,
        5,
        0.8,
        7,
        0,
      ],
    });
  } catch {
    // ignore if unsupported by style
  }
}

function createVisitedCheckImage(): HTMLCanvasElement {
  const size = 64;
  const canvas = document.createElement('canvas');
  canvas.width = size;
  canvas.height = size;
  const ctx = canvas.getContext('2d');
  if (!ctx) return canvas;

  const cx = size / 2;
  const cy = size / 2;
  const r = 24;

  ctx.save();
  ctx.shadowColor = 'rgba(0, 0, 0, 0.35)';
  ctx.shadowBlur = 8;
  ctx.shadowOffsetY = 2;
  ctx.beginPath();
  ctx.arc(cx, cy, r, 0, Math.PI * 2);
  ctx.fillStyle = '#F59E0B';
  ctx.fill();
  ctx.restore();

  ctx.beginPath();
  ctx.arc(cx, cy, r, 0, Math.PI * 2);
  ctx.lineWidth = 4.5;
  ctx.strokeStyle = '#FFFFFF';
  ctx.stroke();

  ctx.beginPath();
  ctx.moveTo(cx - 10, cy + 1);
  ctx.lineTo(cx - 3, cy + 8.5);
  ctx.lineTo(cx + 11, cy - 8);
  ctx.lineWidth = 5.5;
  ctx.lineCap = 'round';
  ctx.lineJoin = 'round';
  ctx.strokeStyle = '#FFFFFF';
  ctx.stroke();

  return canvas;
}

function bboxArea(center?: CountryCenter): number {
  if (!center) return Number.POSITIVE_INFINITY;
  const [minLon, minLat, maxLon, maxLat] = center.bbox;
  return Math.max(0.0001, (maxLon - minLon) * (maxLat - minLat));
}

function zoomForCenter(center: CountryCenter): number {
  const [minLon, minLat, maxLon, maxLat] = center.bbox;
  const lonSpan = Math.abs(maxLon - minLon);
  const latSpan = Math.abs(maxLat - minLat);
  const span = Math.max(lonSpan, latSpan);
  if (span > 90) return 1.85;
  if (span > 50) return 2.6;
  if (span > 25) return 3.4;
  if (span > 12) return 4.2;
  if (span > 5) return 5.1;
  if (span > 2) return 6.0;
  if (span > 0.6) return 7.0;
  return 7.8;
}

function buildVisitedGeoJSON(
  visitedCodeSet: Record<string, true>,
  centers: Record<string, CountryCenter>,
) {
  const features = [];
  for (const code of Object.keys(visitedCodeSet)) {
    const center = centers[code];
    if (!center) continue;
    features.push({
      type: 'Feature' as const,
      properties: { iso3: code },
      geometry: {
        type: 'Point' as const,
        coordinates: [center.lon, center.lat],
      },
    });
  }
  return { type: 'FeatureCollection' as const, features };
}

function findFirstSymbolLayerId(map: MapLibreMap): string | undefined {
  const layers = map.getStyle()?.layers ?? [];
  for (const layer of layers) {
    if (layer.type === 'symbol') return layer.id;
  }
  return undefined;
}

export function MapGlobe() {
  const { t } = useI18n();
  const containerRef = useRef<HTMLDivElement | null>(null);
  const mapRef = useRef<MapLibreMap | null>(null);
  const geoDataRef = useRef<CountriesGeoJSON | null>(null);
  const prevSelectedRef = useRef<string | null>(null);
  const styleReadyRef = useRef(false);
  const hasBaseStyleRef = useRef(false);
  const offlineFallbackAppliedRef = useRef(false);
  const offlineFallbackTimerRef = useRef<number | null>(null);
  const isMapRemovedRef = useRef(false);

  const spinRafRef = useRef<number | null>(null);
  const spinTimeoutRef = useRef<number | null>(null);
  const spinActiveRef = useRef(false);
  const spinCleanupListenersRef = useRef<(() => void) | null>(null);

  const [isGlobe, setIsGlobe] = useState(true);
  const [styleVersion, setStyleVersion] = useState(0);
  const [geoLoadError, setGeoLoadError] = useState(false);

  const categoryByCode = useAppStore((s) => s.categoryByCode);
  const visitedCodeSet = useAppStore((s) => s.visitedCodeSet);
  const selectedCountryCode = useAppStore((s) => s.selectedCountryCode);
  const flyToTarget = useAppStore((s) => s.flyToTarget);
  const homeSpinRequest = useAppStore((s) => s.homeSpinRequest);
  const centers = useAppStore((s) => s.centers);
  const countryByCode = useAppStore((s) => s.countryByCode);
  const sheetDetent = useAppStore((s) => s.sheetDetent);
  const desktopDetent = useAppStore((s) => s.desktopDetent);

  const centersRef = useRef(centers);
  centersRef.current = centers;
  const countryByCodeRef = useRef(countryByCode);
  countryByCodeRef.current = countryByCode;
  const categoryByCodeRef = useRef(categoryByCode);
  categoryByCodeRef.current = categoryByCode;
  const visitedCodeSetRef = useRef(visitedCodeSet);
  visitedCodeSetRef.current = visitedCodeSet;
  const selectedRef = useRef(selectedCountryCode);
  selectedRef.current = selectedCountryCode;
  const globeRef = useRef(isGlobe);
  globeRef.current = isGlobe;
  const sheetDetentRef = useRef(sheetDetent);
  sheetDetentRef.current = sheetDetent;
  const desktopDetentRef = useRef(desktopDetent);
  desktopDetentRef.current = desktopDetent;

  const stopActiveHomeSpin = useCallback((notifyCancel: boolean) => {
    if (spinRafRef.current !== null) {
      window.cancelAnimationFrame(spinRafRef.current);
      spinRafRef.current = null;
    }
    if (spinTimeoutRef.current !== null) {
      window.clearTimeout(spinTimeoutRef.current);
      spinTimeoutRef.current = null;
    }
    if (spinCleanupListenersRef.current) {
      spinCleanupListenersRef.current();
      spinCleanupListenersRef.current = null;
    }
    const wasSpinning = spinActiveRef.current;
    spinActiveRef.current = false;
    if (notifyCancel && wasSpinning) {
      useAppStore.getState().cancelHomeSpin();
    }
  }, []);

  const installDataLayers = useCallback((map: MapLibreMap) => {
    const geo = geoDataRef.current;
    if (!geo || isMapRemovedRef.current) return;

    applyGlobeAndSky(map, globeRef.current);

    const beforeId = findFirstSymbolLayerId(map);

    if (!map.getSource('countries')) {
      map.addSource('countries', {
        type: 'geojson',
        data: geo as unknown as Parameters<maplibregl.GeoJSONSource['setData']>[0],
        promoteId: 'iso3',
      });
    }

    if (!map.getLayer('countries-fill')) {
      map.addLayer(
        {
          id: 'countries-fill',
          type: 'fill',
          source: 'countries',
          paint: {
            'fill-color': [
              'match',
              ['feature-state', 'category'],
              'visa_free',
              VISA_CATEGORY_COLORS.visa_free.light,
              'visa_on_arrival',
              VISA_CATEGORY_COLORS.visa_on_arrival.light,
              'eta',
              VISA_CATEGORY_COLORS.eta.light,
              'my_visa',
              VISA_CATEGORY_COLORS.my_visa.light,
              '#525258',
            ],
            'fill-opacity': [
              'case',
              ['boolean', ['feature-state', 'selected'], false],
              0.9,
              0.78,
            ],
          },
        },
        beforeId,
      );
    }

    if (!map.getLayer('countries-border')) {
      map.addLayer(
        {
          id: 'countries-border',
          type: 'line',
          source: 'countries',
          paint: {
            'line-color': 'rgba(255,255,255,0.34)',
            'line-width': [
              'interpolate',
              ['linear'],
              ['zoom'],
              0,
              0.45,
              4,
              0.9,
              7,
              1.3,
            ],
          },
        },
        beforeId,
      );
    }

    if (!map.getLayer('countries-selected-glow')) {
      map.addLayer(
        {
          id: 'countries-selected-glow',
          type: 'line',
          source: 'countries',
          paint: {
            'line-color': '#F59E0B',
            'line-width': [
              'case',
              ['boolean', ['feature-state', 'selected'], false],
              7,
              0,
            ],
            'line-opacity': [
              'case',
              ['boolean', ['feature-state', 'selected'], false],
              0.42,
              0,
            ],
            'line-blur': 4,
          },
        },
        beforeId,
      );
    }

    if (!map.getLayer('countries-selected-line')) {
      map.addLayer(
        {
          id: 'countries-selected-line',
          type: 'line',
          source: 'countries',
          paint: {
            'line-color': '#FFFFFF',
            'line-width': [
              'case',
              ['boolean', ['feature-state', 'selected'], false],
              2.2,
              0,
            ],
            'line-opacity': [
              'case',
              ['boolean', ['feature-state', 'selected'], false],
              0.96,
              0,
            ],
          },
        },
        beforeId,
      );
    }

    if (!map.hasImage('visited-check')) {
      const iconCanvas = createVisitedCheckImage();
      const ctx = iconCanvas.getContext('2d');
      if (ctx) {
        map.addImage(
          'visited-check',
          {
            width: iconCanvas.width,
            height: iconCanvas.height,
            data: ctx.getImageData(0, 0, iconCanvas.width, iconCanvas.height).data,
          },
          { pixelRatio: 2 },
        );
      }
    }

    if (!map.getSource('visited-pins')) {
      map.addSource('visited-pins', {
        type: 'geojson',
        data: buildVisitedGeoJSON(visitedCodeSetRef.current, centersRef.current),
      });
    }

    if (!map.getLayer('visited-pins-layer')) {
      map.addLayer({
        id: 'visited-pins-layer',
        type: 'symbol',
        source: 'visited-pins',
        layout: {
          'icon-image': 'visited-check',
          'icon-size': 0.78,
          'icon-allow-overlap': true,
          'icon-ignore-placement': true,
        },
      });
    }

    const seen = new Set<string>();
    for (const ft of geo.features) {
      const iso = ft.properties.iso3;
      if (!iso || seen.has(iso)) continue;
      seen.add(iso);
      map.setFeatureState(
        { source: 'countries', id: iso },
        {
          category: categoryByCodeRef.current[iso] ?? 'visa_required',
          selected: selectedRef.current === iso,
        },
      );
    }
    prevSelectedRef.current = selectedRef.current;

    styleReadyRef.current = true;
    setStyleVersion((v) => v + 1);
  }, []);

  const fetchGeoJSON = useCallback(() => {
    setGeoLoadError(false);
    void loadWorldGeoJSON()
      .then((geo) => {
        if (isMapRemovedRef.current) return;
        geoDataRef.current = geo;
        setGeoLoadError(false);
        if (mapRef.current && hasBaseStyleRef.current && !styleReadyRef.current) {
          installDataLayers(mapRef.current);
        }
      })
      .catch(() => {
        if (isMapRemovedRef.current) return;
        setGeoLoadError(true);
      });
  }, [installDataLayers]);

  useEffect(() => {
    if (!containerRef.current || mapRef.current) return;

    isMapRemovedRef.current = false;
    offlineFallbackAppliedRef.current = false;
    const isMobile = window.innerWidth < 768;

    const map = new maplibregl.Map({
      container: containerRef.current,
      style: DARK_STYLE_URL,
      center: isMobile ? [104, 18] : [25, 22],
      zoom: isMobile ? 1.12 : 1.75,
      minZoom: 0,
      maxZoom: 11,
      attributionControl: { compact: true },
      canvasContextAttributes: { alpha: true, antialias: true },
    });
    mapRef.current = map;

    map.setPadding(
      isMobile
        ? { top: 36, bottom: 286, left: 0, right: 0 }
        : { top: 20, bottom: 20, left: 390, right: 20 },
    );

    const handleOfflineFallback = () => {
      if (hasBaseStyleRef.current || offlineFallbackAppliedRef.current || isMapRemovedRef.current) {
        return;
      }
      offlineFallbackAppliedRef.current = true;
      try {
        map.setStyle(createOfflineStyle());
      } catch {
        // ignore if map is torn down
      }
    };

    offlineFallbackTimerRef.current = window.setTimeout(() => {
      if (!hasBaseStyleRef.current) {
        handleOfflineFallback();
      }
    }, 4500);

    map.on('error', (evt) => {
      if (!hasBaseStyleRef.current && !offlineFallbackAppliedRef.current && evt.error) {
        const msg = String(evt.error.message ?? '').toLowerCase();
        if (msg.includes('failed to fetch') || msg.includes('network') || msg.includes('style')) {
          handleOfflineFallback();
        }
      }
    });

    map.on('style.load', () => {
      if (isMapRemovedRef.current) return;
      hasBaseStyleRef.current = true;
      if (offlineFallbackTimerRef.current !== null) {
        window.clearTimeout(offlineFallbackTimerRef.current);
        offlineFallbackTimerRef.current = null;
      }
      applyGlobeAndSky(map, globeRef.current);
      if (geoDataRef.current) {
        installDataLayers(map);
      }
    });

    const canvas = map.getCanvas();
    const handleWebGLContextLost = () => {
      stopActiveHomeSpin(true);
    };
    canvas.addEventListener('webglcontextlost', handleWebGLContextLost);

    map.on('click', (e) => {
      if (spinActiveRef.current) {
        stopActiveHomeSpin(true);
      }
      if (!map.getLayer('countries-fill')) return;
      const features = map.queryRenderedFeatures(e.point, {
        layers: ['countries-fill'],
      });
      if (!features || features.length === 0) {
        useAppStore.getState().selectCountry(null);
        return;
      }

      let bestCode: string | null = null;
      let bestArea = Number.POSITIVE_INFINITY;
      const knownCountries = countryByCodeRef.current;
      for (const ft of features) {
        const code = String(ft.properties?.iso3 ?? ft.id ?? '').toUpperCase();
        if (!code || !Object.prototype.hasOwnProperty.call(knownCountries, code)) {
          continue;
        }
        const area = bboxArea(centersRef.current[code]);
        if (area < bestArea) {
          bestArea = area;
          bestCode = code;
        }
      }
      if (bestCode) {
        const store = useAppStore.getState();
        store.selectCountry(bestCode, { fly: false });
        if (window.innerWidth < 768 && store.sheetDetent === 'high') {
          store.setSheetDetent('medium');
        }
      } else {
        useAppStore.getState().selectCountry(null);
      }
    });

    map.on('mousemove', 'countries-fill', () => {
      map.getCanvas().style.cursor = 'pointer';
    });
    map.on('mouseleave', 'countries-fill', () => {
      map.getCanvas().style.cursor = '';
    });

    const handleResize = () => {
      map.setPadding(computeCameraPadding(sheetDetentRef.current, desktopDetentRef.current));
    };
    window.addEventListener('resize', handleResize);

    fetchGeoJSON();

    return () => {
      isMapRemovedRef.current = true;
      stopActiveHomeSpin(true);
      if (offlineFallbackTimerRef.current !== null) {
        window.clearTimeout(offlineFallbackTimerRef.current);
        offlineFallbackTimerRef.current = null;
      }
      canvas.removeEventListener('webglcontextlost', handleWebGLContextLost);
      window.removeEventListener('resize', handleResize);
      map.remove();
      mapRef.current = null;
      hasBaseStyleRef.current = false;
      styleReadyRef.current = false;
      offlineFallbackAppliedRef.current = false;
    };
  }, [fetchGeoJSON, installDataLayers, stopActiveHomeSpin]);

  // Toggle 3D globe / flat mercator projection
  useEffect(() => {
    const map = mapRef.current;
    if (!map || !styleReadyRef.current) return;
    applyGlobeAndSky(map, isGlobe);
  }, [isGlobe, styleVersion]);

  // Update category feature states (zero GeoJSON re-upload)
  useEffect(() => {
    const map = mapRef.current;
    const geo = geoDataRef.current;
    if (!map || !geo || !styleReadyRef.current || !map.getSource('countries')) return;

    const seen = new Set<string>();
    for (const ft of geo.features) {
      const iso = ft.properties.iso3;
      if (!iso || seen.has(iso)) continue;
      seen.add(iso);
      map.setFeatureState(
        { source: 'countries', id: iso },
        { category: categoryByCode[iso] ?? 'visa_required' },
      );
    }
  }, [categoryByCode, styleVersion]);

  // Update selection highlight feature state
  useEffect(() => {
    const map = mapRef.current;
    if (!map || !styleReadyRef.current || !map.getSource('countries')) return;

    const prev = prevSelectedRef.current;
    if (prev && prev !== selectedCountryCode) {
      map.setFeatureState({ source: 'countries', id: prev }, { selected: false });
    }
    if (selectedCountryCode) {
      map.setFeatureState(
        { source: 'countries', id: selectedCountryCode },
        { selected: true },
      );
    }
    prevSelectedRef.current = selectedCountryCode;
  }, [selectedCountryCode, styleVersion]);

  // Update visited checkmark pins
  useEffect(() => {
    const map = mapRef.current;
    if (!map || !styleReadyRef.current) return;
    const source = map.getSource('visited-pins') as maplibregl.GeoJSONSource | undefined;
    if (!source) return;
    source.setData(buildVisitedGeoJSON(visitedCodeSet, centers));
  }, [visitedCodeSet, centers, styleVersion]);

  // Handle iOS-matched 2-revolution Home spin to passport country
  useEffect(() => {
    if (!homeSpinRequest) {
      if (spinActiveRef.current) {
        stopActiveHomeSpin(false);
      }
      return;
    }
    const map = mapRef.current;
    stopActiveHomeSpin(false);

    if (!map || isMapRemovedRef.current) {
      useAppStore.getState().cancelHomeSpin();
      return;
    }

    try {
      map.stop();
    } catch {
      // ignore if map is not ready
    }

    const requestNonce = homeSpinRequest.nonce;
    const code = homeSpinRequest.code.toUpperCase();
    const rawCenter = Object.prototype.hasOwnProperty.call(centersRef.current, code)
      ? centersRef.current[code]
      : undefined;
    const validCoords = validateCenterCoordinates(rawCenter);
    if (!validCoords) {
      useAppStore.getState().cancelHomeSpin();
      return;
    }

    const targetZoom = computeHomeTargetZoom(rawCenter);
    const padding = computeCameraPadding(sheetDetentRef.current, desktopDetentRef.current);

    if (prefersReducedMotion()) {
      try {
        map.jumpTo({
          center: [validCoords.lon, validCoords.lat],
          zoom: targetZoom,
          pitch: 0,
          bearing: 0,
          padding,
        });
      } catch {
        useAppStore.getState().cancelHomeSpin();
        return;
      }
      useAppStore.getState().completeHomeSpin(code, requestNonce);
      return;
    }

    let start;
    try {
      const currentCenter = map.getCenter();
      start = {
        lon: currentCenter.lng,
        lat: currentCenter.lat,
        zoom: map.getZoom(),
        pitch: map.getPitch(),
        bearing: map.getBearing(),
      };
    } catch {
      useAppStore.getState().cancelHomeSpin();
      return;
    }

    const target = {
      lon: validCoords.lon,
      lat: validCoords.lat,
      zoom: targetZoom,
    };

    const startTime = performance.now();
    spinActiveRef.current = true;

    const handleMapUserInterrupt = (evt: { originalEvent?: Event }) => {
      if (!evt.originalEvent || !spinActiveRef.current) return;
      stopActiveHomeSpin(true);
    };

    const handleCanvasUserInterrupt = () => {
      if (!spinActiveRef.current) return;
      stopActiveHomeSpin(true);
    };

    const canvas = map.getCanvas();
    map.on('dragstart', handleMapUserInterrupt);
    map.on('zoomstart', handleMapUserInterrupt);
    map.on('rotatestart', handleMapUserInterrupt);
    map.on('pitchstart', handleMapUserInterrupt);
    canvas.addEventListener('wheel', handleCanvasUserInterrupt, { passive: true });
    canvas.addEventListener('touchstart', handleCanvasUserInterrupt, { passive: true });
    canvas.addEventListener('pointerdown', handleCanvasUserInterrupt, { passive: true });

    spinCleanupListenersRef.current = () => {
      map.off('dragstart', handleMapUserInterrupt);
      map.off('zoomstart', handleMapUserInterrupt);
      map.off('rotatestart', handleMapUserInterrupt);
      map.off('pitchstart', handleMapUserInterrupt);
      canvas.removeEventListener('wheel', handleCanvasUserInterrupt);
      canvas.removeEventListener('touchstart', handleCanvasUserInterrupt);
      canvas.removeEventListener('pointerdown', handleCanvasUserInterrupt);
    };

    // Safety fallback so isGlobeSpinning can never wedge (e.g. backgrounded tab pauses RAF)
    spinTimeoutRef.current = window.setTimeout(() => {
      if (!spinActiveRef.current) return;
      stopActiveHomeSpin(false);
      const store = useAppStore.getState();
      if (
        !mapRef.current ||
        isMapRemovedRef.current ||
        !store.isGlobeSpinning ||
        store.homeSpinRequest?.nonce !== requestNonce
      ) {
        return;
      }
      try {
        mapRef.current.jumpTo({
          center: [target.lon, target.lat],
          zoom: target.zoom,
          pitch: 0,
          bearing: 0,
          padding,
        });
        store.completeHomeSpin(code, requestNonce);
      } catch {
        store.cancelHomeSpin();
      }
    }, HOME_SPIN_DURATION_MS + 500);

    const tick = (now: number) => {
      if (!spinActiveRef.current || isMapRemovedRef.current || !mapRef.current) {
        return;
      }

      const progress = Math.min(1, Math.max(0, (now - startTime) / HOME_SPIN_DURATION_MS));
      const frame = computeHomeSpinFrame(start, target, progress);

      try {
        mapRef.current.jumpTo({
          center: [frame.lon, frame.lat],
          zoom: frame.zoom,
          pitch: frame.pitch,
          bearing: frame.bearing,
          padding,
        });
      } catch {
        stopActiveHomeSpin(true);
        return;
      }

      if (progress >= 1) {
        stopActiveHomeSpin(false);
        useAppStore.getState().completeHomeSpin(code, requestNonce);
        return;
      }

      spinRafRef.current = window.requestAnimationFrame(tick);
    };

    spinRafRef.current = window.requestAnimationFrame(tick);
  }, [homeSpinRequest, stopActiveHomeSpin]);

  // Handle regular flyTo requests (dice roll & overview locate)
  useEffect(() => {
    const map = mapRef.current;
    if (!map || isMapRemovedRef.current || !flyToTarget) return;

    if (spinActiveRef.current) {
      stopActiveHomeSpin(true);
    }

    const code = flyToTarget.code.toUpperCase();
    const rawCenter = Object.prototype.hasOwnProperty.call(centers, code)
      ? centers[code]
      : undefined;
    const validCoords = validateCenterCoordinates(rawCenter);
    if (!rawCenter || !validCoords) return;

    const padding = computeCameraPadding(sheetDetentRef.current, desktopDetentRef.current);
    const targetZoom = Math.max(1.1, zoomForCenter(rawCenter) + (flyToTarget.zoomOffset ?? 0));

    try {
      map.stop();
      if (prefersReducedMotion()) {
        map.jumpTo({
          center: [validCoords.lon, validCoords.lat],
          zoom: targetZoom,
          pitch: 0,
          bearing: 0,
          padding,
        });
      } else {
        map.flyTo({
          center: [validCoords.lon, validCoords.lat],
          zoom: targetZoom,
          pitch: 0,
          bearing: 0,
          duration: flyToTarget.durationMs,
          essential: false,
          padding,
        });
      }
    } catch {
      // ignore if WebGL context is unavailable
    }
  }, [flyToTarget, centers, stopActiveHomeSpin]);

  return (
    <div className="space-stars fixed inset-0 overflow-hidden">
      <div ref={containerRef} className="h-full w-full" />

      {/* GeoJSON load failure recovery overlay */}
      {geoLoadError && (
        <div className="safe-top pointer-events-none fixed top-16 left-1/2 z-20 -translate-x-1/2">
          <div className="ios-liquid-glass pointer-events-auto flex items-center gap-2.5 rounded-full px-4 py-2 text-xs font-medium text-[var(--wcig-text)] shadow-xl">
            <span>{t.loadErrorRetry}</span>
            <button
              type="button"
              onClick={fetchGeoJSON}
              className="inline-flex items-center gap-1 rounded-full bg-[var(--wcig-ios-blue)] px-3 py-1 text-xs font-semibold text-white transition hover:brightness-95 active:scale-95"
            >
              <RotateCw className="h-3 w-3" aria-hidden="true" />
              {t.retry}
            </button>
          </div>
        </div>
      )}

      {/* Subtle frosted dark space controls */}
      <div className="safe-top pointer-events-none fixed top-3 right-3 z-20 flex flex-col gap-2">
        <div className="pointer-events-auto flex flex-col overflow-hidden rounded-full border border-white/15 bg-black/45 shadow-lg backdrop-blur-xl">
          <button
            type="button"
            onClick={() => setIsGlobe((g) => !g)}
            title={isGlobe ? t.flatView : t.globeView}
            aria-label={isGlobe ? t.flatView : t.globeView}
            className="flex h-10 w-10 items-center justify-center text-white/90 transition hover:bg-white/15 active:scale-95"
          >
            {isGlobe ? <MapIcon className="h-4 w-4" /> : <Globe className="h-4 w-4" />}
          </button>
          <div className="hidden h-px bg-white/15 md:block" />
          <button
            type="button"
            onClick={() => {
              if (spinActiveRef.current) {
                stopActiveHomeSpin(true);
              }
              mapRef.current?.zoomIn({ duration: prefersReducedMotion() ? 0 : 250 });
            }}
            title={t.zoomIn}
            aria-label={t.zoomIn}
            className="hidden h-9 w-10 items-center justify-center text-white/90 transition hover:bg-white/15 active:scale-95 md:flex"
          >
            <Plus className="h-4 w-4" />
          </button>
          <div className="hidden h-px bg-white/15 md:block" />
          <button
            type="button"
            onClick={() => {
              if (spinActiveRef.current) {
                stopActiveHomeSpin(true);
              }
              mapRef.current?.zoomOut({ duration: prefersReducedMotion() ? 0 : 250 });
            }}
            title={t.zoomOut}
            aria-label={t.zoomOut}
            className="hidden h-9 w-10 items-center justify-center text-white/90 transition hover:bg-white/15 active:scale-95 md:flex"
          >
            <Minus className="h-4 w-4" />
          </button>
        </div>
      </div>
    </div>
  );
}
