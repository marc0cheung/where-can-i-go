import { useEffect, useRef, useState } from 'react';
import maplibregl, { type Map as MapLibreMap, type StyleSpecification } from 'maplibre-gl';
import 'maplibre-gl/dist/maplibre-gl.css';
import { Globe, Map as MapIcon, Minus, Plus } from 'lucide-react';
import { VISA_CATEGORY_COLORS, type CountryCenter } from '../domain/types';
import { loadWorldGeoJSON, type CountriesGeoJSON } from '../services/dataLoader';
import { useAppStore } from '../store/useAppStore';
import { useI18n } from '../i18n/useI18n';

const LIGHT_STYLE_URL = 'https://tiles.openfreemap.org/styles/positron';
const DARK_STYLE_URL = 'https://basemaps.cartocdn.com/gl/dark-matter-gl-style/style.json';

function createOfflineStyle(isDark: boolean): StyleSpecification {
  return {
    version: 8,
    name: isDark ? 'offline-dark' : 'offline-light',
    sources: {},
    layers: [
      {
        id: 'background',
        type: 'background',
        paint: {
          'background-color': isDark ? '#0b1628' : '#d8e6f2',
        },
      },
    ],
  };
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

  // Soft shadow
  ctx.save();
  ctx.shadowColor = 'rgba(0, 0, 0, 0.32)';
  ctx.shadowBlur = 8;
  ctx.shadowOffsetY = 2;
  ctx.beginPath();
  ctx.arc(cx, cy, r, 0, Math.PI * 2);
  ctx.fillStyle = '#F59E0B';
  ctx.fill();
  ctx.restore();

  // Crisp white border
  ctx.beginPath();
  ctx.arc(cx, cy, r, 0, Math.PI * 2);
  ctx.lineWidth = 4.5;
  ctx.strokeStyle = '#FFFFFF';
  ctx.stroke();

  // White checkmark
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
  if (span > 90) return 2.1;
  if (span > 50) return 2.8;
  if (span > 25) return 3.5;
  if (span > 12) return 4.3;
  if (span > 5) return 5.2;
  if (span > 2) return 6.1;
  if (span > 0.6) return 7.1;
  return 8.0;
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
  const lastStyleDarkRef = useRef<boolean | null>(null);
  const offlineFallbackTimerRef = useRef<number | null>(null);

  const [isGlobe, setIsGlobe] = useState(true);
  const [styleVersion, setStyleVersion] = useState(0);

  const resolvedDark = useAppStore((s) => s.resolvedDark);
  const categoryByCode = useAppStore((s) => s.categoryByCode);
  const visitedCodeSet = useAppStore((s) => s.visitedCodeSet);
  const selectedCountryCode = useAppStore((s) => s.selectedCountryCode);
  const flyToTarget = useAppStore((s) => s.flyToTarget);
  const centers = useAppStore((s) => s.centers);

  // Latest refs for callbacks inside MapLibre listeners
  const centersRef = useRef(centers);
  centersRef.current = centers;
  const categoryByCodeRef = useRef(categoryByCode);
  categoryByCodeRef.current = categoryByCode;
  const visitedCodeSetRef = useRef(visitedCodeSet);
  visitedCodeSetRef.current = visitedCodeSet;
  const selectedRef = useRef(selectedCountryCode);
  selectedRef.current = selectedCountryCode;
  const darkRef = useRef(resolvedDark);
  darkRef.current = resolvedDark;
  const globeRef = useRef(isGlobe);
  globeRef.current = isGlobe;

  const installDataLayers = (map: MapLibreMap) => {
    const geo = geoDataRef.current;
    if (!geo) return;

    const isDark = darkRef.current;
    try {
      map.setProjection({ type: globeRef.current ? 'globe' : 'mercator' });
    } catch {
      // ignore if unsupported
    }

    const beforeId = findFirstSymbolLayerId(map);

    if (!map.getSource('countries')) {
      map.addSource('countries', {
        type: 'geojson',
        data: geo as unknown as Parameters<maplibregl.GeoJSONSource['setData']>[0],
        promoteId: 'iso3',
      });
    }

    const requiredColor = isDark
      ? VISA_CATEGORY_COLORS.visa_required.dark
      : VISA_CATEGORY_COLORS.visa_required.light;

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
              requiredColor,
            ],
            'fill-opacity': [
              'case',
              ['boolean', ['feature-state', 'selected'], false],
              0.9,
              isDark ? 0.72 : 0.78,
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
            'line-color': isDark ? 'rgba(255,255,255,0.22)' : 'rgba(255,255,255,0.72)',
            'line-width': [
              'interpolate',
              ['linear'],
              ['zoom'],
              1,
              0.5,
              5,
              1.1,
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
              0.38,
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

    // Apply all current feature states cleanly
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
  };

  // Initialize MapLibre once
  useEffect(() => {
    if (!containerRef.current || mapRef.current) return;

    const initialDark = useAppStore.getState().resolvedDark;
    lastStyleDarkRef.current = initialDark;

    const map = new maplibregl.Map({
      container: containerRef.current,
      style: initialDark ? DARK_STYLE_URL : LIGHT_STYLE_URL,
      center: [108, 22],
      zoom: 1.9,
      minZoom: 0.9,
      maxZoom: 11,
      attributionControl: { compact: true },
    });
    mapRef.current = map;

    const handleOfflineFallback = () => {
      if (styleReadyRef.current) return;
      map.setStyle(createOfflineStyle(darkRef.current));
    };

    // If remote basemap is blocked/offline, fall back quickly so polygons still appear.
    offlineFallbackTimerRef.current = window.setTimeout(() => {
      if (!styleReadyRef.current && !map.isStyleLoaded()) {
        handleOfflineFallback();
      }
    }, 4500);

    map.on('error', (evt) => {
      // If initial style fetch failed completely, switch to offline style.
      if (!styleReadyRef.current && evt.error) {
        const msg = String(evt.error.message ?? '').toLowerCase();
        if (msg.includes('failed to fetch') || msg.includes('network') || msg.includes('style')) {
          handleOfflineFallback();
        }
      }
    });

    map.on('style.load', () => {
      if (offlineFallbackTimerRef.current !== null) {
        window.clearTimeout(offlineFallbackTimerRef.current);
        offlineFallbackTimerRef.current = null;
      }
      if (geoDataRef.current) {
        installDataLayers(map);
      }
    });

    map.on('click', (e) => {
      if (!map.getLayer('countries-fill')) return;
      const features = map.queryRenderedFeatures(e.point, {
        layers: ['countries-fill'],
      });
      if (!features || features.length === 0) {
        useAppStore.getState().selectCountry(null);
        return;
      }

      // Enclave-aware hit testing: choose feature with smallest bbox area.
      let bestCode: string | null = null;
      let bestArea = Number.POSITIVE_INFINITY;
      for (const ft of features) {
        const code = String(ft.properties?.iso3 ?? ft.id ?? '').toUpperCase();
        if (!code) continue;
        const area = bboxArea(centersRef.current[code]);
        if (area < bestArea) {
          bestArea = area;
          bestCode = code;
        }
      }
      if (bestCode) {
        useAppStore.getState().selectCountry(bestCode, { fly: false });
      }
    });

    map.on('mousemove', 'countries-fill', () => {
      map.getCanvas().style.cursor = 'pointer';
    });
    map.on('mouseleave', 'countries-fill', () => {
      map.getCanvas().style.cursor = '';
    });

    void loadWorldGeoJSON().then((geo) => {
      geoDataRef.current = geo;
      if (mapRef.current && mapRef.current.isStyleLoaded()) {
        installDataLayers(mapRef.current);
      }
    });

    return () => {
      if (offlineFallbackTimerRef.current !== null) {
        window.clearTimeout(offlineFallbackTimerRef.current);
        offlineFallbackTimerRef.current = null;
      }
      map.remove();
      mapRef.current = null;
      styleReadyRef.current = false;
    };
  }, []);

  // Swap basemap when light/dark mode changes
  useEffect(() => {
    const map = mapRef.current;
    if (!map) return;
    if (lastStyleDarkRef.current === resolvedDark) return;
    lastStyleDarkRef.current = resolvedDark;
    styleReadyRef.current = false;
    map.setStyle(resolvedDark ? DARK_STYLE_URL : LIGHT_STYLE_URL);
  }, [resolvedDark]);

  // Toggle 3D globe / flat mercator projection
  useEffect(() => {
    const map = mapRef.current;
    if (!map || !styleReadyRef.current) return;
    try {
      map.setProjection({ type: isGlobe ? 'globe' : 'mercator' });
    } catch {
      // ignore if unsupported
    }
  }, [isGlobe, styleVersion]);

  // Update category feature states (zero GeoJSON re-upload!)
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

  // Handle flyTo requests (dice roll & overview click)
  useEffect(() => {
    const map = mapRef.current;
    if (!map || !flyToTarget) return;
    const center = centers[flyToTarget.code];
    if (!center) return;

    const isMobile = window.innerWidth < 768;
    const padding = isMobile
      ? { top: 80, bottom: Math.round(window.innerHeight * 0.42), left: 20, right: 20 }
      : { top: 80, bottom: 80, left: 420, right: 60 };

    map.flyTo({
      center: [center.lon, center.lat],
      zoom: zoomForCenter(center),
      duration: flyToTarget.durationMs,
      essential: true,
      padding,
    });
  }, [flyToTarget, centers]);

  return (
    <div
      className="fixed inset-0 h-[100dvh] w-full overflow-hidden"
      style={{
        background: resolvedDark
          ? 'radial-gradient(circle at 50% 42%, #132038 0%, #070b14 68%, #03050a 100%)'
          : 'linear-gradient(180deg, #b8d3eb 0%, #dceaf6 55%, #eef4fa 100%)',
      }}
    >
      <div ref={containerRef} className="h-full w-full" />

      {/* Top-right floating map controls */}
      <div className="safe-top pointer-events-none fixed top-3 right-3 z-20 flex flex-col gap-2">
        <div className="glass-panel pointer-events-auto flex flex-col overflow-hidden rounded-2xl shadow-lg">
          <button
            type="button"
            onClick={() => setIsGlobe((g) => !g)}
            title={isGlobe ? t.flatView : t.globeView}
            aria-label={isGlobe ? t.flatView : t.globeView}
            className="flex h-10 w-10 items-center justify-center text-[var(--wcig-text)] transition hover:bg-[var(--wcig-card-hover)] active:scale-95"
          >
            {isGlobe ? <MapIcon className="h-4 w-4" /> : <Globe className="h-4 w-4" />}
          </button>
          <div className="h-px bg-[var(--wcig-border)]" />
          <button
            type="button"
            onClick={() => mapRef.current?.zoomIn({ duration: 250 })}
            aria-label="Zoom in"
            className="hidden h-9 w-10 items-center justify-center text-[var(--wcig-text)] transition hover:bg-[var(--wcig-card-hover)] active:scale-95 md:flex"
          >
            <Plus className="h-4 w-4" />
          </button>
          <div className="hidden h-px bg-[var(--wcig-border)] md:block" />
          <button
            type="button"
            onClick={() => mapRef.current?.zoomOut({ duration: 250 })}
            aria-label="Zoom out"
            className="hidden h-9 w-10 items-center justify-center text-[var(--wcig-text)] transition hover:bg-[var(--wcig-card-hover)] active:scale-95 md:flex"
          >
            <Minus className="h-4 w-4" />
          </button>
        </div>
      </div>
    </div>
  );
}
