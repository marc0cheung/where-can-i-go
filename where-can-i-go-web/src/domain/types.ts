export type VisaCategory =
  | 'visa_free'
  | 'visa_on_arrival'
  | 'eta'
  | 'my_visa'
  | 'visa_required';

export type VisaCoverage = 'issuing_country' | 'schengen_area';

export type Continent =
  | 'Africa'
  | 'Asia'
  | 'Europe'
  | 'North America'
  | 'South America'
  | 'Oceania';

export type SupportedPassportCode = 'HKG' | 'MAC' | 'CHN' | 'TWN';

export const SUPPORTED_PASSPORT_CODES: SupportedPassportCode[] = [
  'HKG',
  'MAC',
  'CHN',
  'TWN',
];

export const PASSPORT_FLAGS: Record<SupportedPassportCode, string> = {
  HKG: '🇭🇰',
  MAC: '🇲🇴',
  CHN: '🇨🇳',
  TWN: '🇹🇼',
};

const SUPPORTED_PASSPORT_SET = new Set<string>(SUPPORTED_PASSPORT_CODES);

export function isSupportedPassportCode(code: string): code is SupportedPassportCode {
  return SUPPORTED_PASSPORT_SET.has(code.toUpperCase());
}

export const VISA_CATEGORY_ORDER: VisaCategory[] = [
  'visa_free',
  'visa_on_arrival',
  'eta',
  'my_visa',
  'visa_required',
];

/** Exact iOS palette from VisaCategory.swift */
export const VISA_CATEGORY_COLORS: Record<VisaCategory, { light: string }> = {
  visa_free: { light: '#296B6B' },
  visa_on_arrival: { light: '#478C8C' },
  eta: { light: '#619EAD' },
  my_visa: { light: '#8CB894' },
  visa_required: { light: '#D1D1D6' },
};

/** Exact 29 Schengen country codes from PersonalVisa.swift */
export const SCHENGEN_COUNTRY_CODES = new Set<string>([
  'AUT', 'BEL', 'BGR', 'HRV', 'CZE', 'DNK', 'EST', 'FIN', 'FRA', 'DEU',
  'GRC', 'HUN', 'ISL', 'ITA', 'LVA', 'LIE', 'LTU', 'LUX', 'MLT', 'NLD',
  'NOR', 'POL', 'PRT', 'ROU', 'SVK', 'SVN', 'ESP', 'SWE', 'CHE',
]);

export const TRAVEL_CARD_GRADIENT = ['#4D2E8C', '#14406B'] as const;

export interface Country {
  code: string; // ISO3
  iso2: string; // ISO2
  name: string; // English fallback name
  flag: string;
}

export interface DefaultVisaEntry {
  countryCode: string;
  category: VisaCategory;
  duration?: string | null;
  remark?: string | null;
}

export interface BundledEntryPolicy {
  updatedAt?: string;
  entries: DefaultVisaEntry[];
}

export interface Airline {
  id: string;
  name: string;
  destinationCountryCodes: string[];
}

export interface CountryCenter {
  lon: number;
  lat: number;
  bbox: [number, number, number, number]; // [minLon, minLat, maxLon, maxLat]
}

export interface PersonalVisa {
  id: string;
  countryCode: string;
  visaType: string;
  duration: string;
  expiryDate: string; // yyyy-MM-dd
  effectiveDate?: string | null; // yyyy-MM-dd
  notes?: string | null;
  coverage: VisaCoverage;
  attachmentFileNames?: string[];
}

export type VisitPurpose =
  | 'leisure'
  | 'business'
  | 'family'
  | 'transit'
  | 'study'
  | 'other';

export interface Visit {
  id: string;
  countryCode: string;
  startDate?: string | null; // yyyy-MM-dd
  endDate?: string | null; // yyyy-MM-dd
  purpose: VisitPurpose;
  location?: string | null;
  notes?: string | null;
}

export type PlannedDurationMode = 'notSet' | 'estimatedDays' | 'dates';

export interface PlannedTrip {
  id: string;
  countryCode: string;
  createdAt: string; // ISO timestamp
  location?: string | null;
  purpose: VisitPurpose;
  notes?: string | null;
  durationMode: PlannedDurationMode;
  estimatedDays?: number | null;
  startDate?: string | null; // yyyy-MM-dd
  endDate?: string | null; // yyyy-MM-dd
}

export interface AppData {
  passportCode: string;
  personalVisas: PersonalVisa[];
  visits: Visit[];
  wishlist: PlannedTrip[];
}

export type LanguagePreference = 'auto' | 'en' | 'zh-Hant' | 'zh-Hans';
export type ResolvedLanguage = 'en' | 'zh-Hant' | 'zh-Hans';
export type ThemePreference = 'system' | 'light' | 'dark';
export type SearchEngine = 'google' | 'duckduckgo' | 'bing';

export interface AppPreferences {
  language: LanguagePreference;
  theme: ThemePreference;
  searchEngine: SearchEngine;
}

export interface DiceFilters {
  continents: Continent[];
  airlineIds: string[];
  includeAllCategories: boolean;
}

export type AppTab = 'overview' | 'visas' | 'travels';
export type OverviewCategoryFilter = VisaCategory | 'accessible' | null;
export type SheetDetent = 'low' | 'medium' | 'high';

export interface FlyToTarget {
  code: string;
  durationMs: number;
  zoomOffset?: number;
  nonce: number;
}

/** Local calendar day string in YYYY-MM-DD format (no UTC timezone drift). */
export function todayLocalYmd(date: Date = new Date()): string {
  const y = date.getFullYear();
  const m = String(date.getMonth() + 1).padStart(2, '0');
  const d = String(date.getDate()).padStart(2, '0');
  return `${y}-${m}-${d}`;
}

export function isValidYmd(value: unknown): value is string {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value)) {
    return false;
  }
  const [y, m, d] = value.split('-').map(Number);
  const dt = new Date(Date.UTC(y, m - 1, d));
  return (
    dt.getUTCFullYear() === y &&
    dt.getUTCMonth() === m - 1 &&
    dt.getUTCDate() === d
  );
}

/** Inclusive day count between two YYYY-MM-DD strings. Returns 0 if invalid or end < start. */
export function inclusiveDayCount(startYmd: string, endYmd: string): number {
  if (!isValidYmd(startYmd) || !isValidYmd(endYmd)) return 0;
  const [sy, sm, sd] = startYmd.split('-').map(Number);
  const [ey, em, ed] = endYmd.split('-').map(Number);
  const startMs = Date.UTC(sy, sm - 1, sd);
  const endMs = Date.UTC(ey, em - 1, ed);
  if (endMs < startMs) return 0;
  return Math.round((endMs - startMs) / 86_400_000) + 1;
}

export function diffDaysYmd(fromYmd: string, toYmd: string): number {
  if (!isValidYmd(fromYmd) || !isValidYmd(toYmd)) return Number.NaN;
  const [fy, fm, fd] = fromYmd.split('-').map(Number);
  const [ty, tm, td] = toYmd.split('-').map(Number);
  return Math.round((Date.UTC(ty, tm - 1, td) - Date.UTC(fy, fm - 1, fd)) / 86_400_000);
}

export function createUuid(): string {
  if (typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function') {
    return crypto.randomUUID();
  }
  return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (c) => {
    const r = (Math.random() * 16) | 0;
    const v = c === 'x' ? r : (r & 0x3) | 0x8;
    return v.toString(16);
  });
}

export function buildSearchUrl(engine: SearchEngine, query: string): string {
  const encoded = encodeURIComponent(query);
  switch (engine) {
    case 'duckduckgo':
      return `https://duckduckgo.com/?q=${encoded}`;
    case 'bing':
      return `https://www.bing.com/search?q=${encoded}`;
    case 'google':
    default:
      return `https://www.google.com/search?q=${encoded}`;
  }
}
