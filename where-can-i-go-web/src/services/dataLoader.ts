import type {
  Airline,
  BundledEntryPolicy,
  Country,
  CountryCenter,
  DefaultVisaEntry,
} from '../domain/types';

export type WorldFlatShapes = Record<string, number[][][][]>;

export interface CountriesGeoJSON {
  type: 'FeatureCollection';
  features: Array<{
    type: 'Feature';
    properties: { iso3: string };
    geometry: {
      type: 'Polygon' | 'MultiPolygon';
      coordinates: number[][][] | number[][][][];
    };
  }>;
}

const DATA_BASE = `${import.meta.env.BASE_URL}data/`;

const cache = new Map<string, Promise<unknown>>();

function fetchJson<T>(fileName: string): Promise<T> {
  const existing = cache.get(fileName);
  if (existing) return existing as Promise<T>;

  const promise = fetch(`${DATA_BASE}${fileName}`).then(async (res) => {
    if (!res.ok) {
      throw new Error(`Failed to load ${fileName}: ${res.status}`);
    }
    return (await res.json()) as T;
  });
  cache.set(fileName, promise);
  return promise;
}

export function loadCountries(): Promise<Country[]> {
  return fetchJson<Country[]>('countries.json');
}

export function loadAirlines(): Promise<Airline[]> {
  return fetchJson<Airline[]>('airline_destinations.json');
}

export function loadCountryCenters(): Promise<Record<string, CountryCenter>> {
  return fetchJson<Record<string, CountryCenter>>('country-centers.json');
}

export function loadWorldGeoJSON(): Promise<CountriesGeoJSON> {
  return fetchJson<CountriesGeoJSON>('world-countries.geojson');
}

export function loadWorldFlatShapes(): Promise<WorldFlatShapes> {
  return fetchJson<WorldFlatShapes>('world-flat.json');
}

export async function loadDefaultVisas(
  passportCode: string,
): Promise<{ updatedAt: string | null; entries: DefaultVisaEntry[] }> {
  const normalized = passportCode.toUpperCase();
  try {
    const policy = await fetchJson<BundledEntryPolicy | DefaultVisaEntry[]>(
      `default_visas_${normalized}.json`,
    );
    if (Array.isArray(policy)) {
      return { updatedAt: null, entries: policy };
    }
    return {
      updatedAt: policy.updatedAt ?? null,
      entries: Array.isArray(policy.entries) ? policy.entries : [],
    };
  } catch {
    return { updatedAt: null, entries: [] };
  }
}
