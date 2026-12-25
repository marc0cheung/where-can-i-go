import { openDB, type IDBPDatabase } from 'idb';
import {
  MAX_BACKUP_RECORDS,
  MAX_ESTIMATED_DAYS,
  MAX_TEXT_LENGTH,
} from '../domain/backup';
import {
  SCHENGEN_COUNTRY_CODES,
  isSupportedPassportCode,
  isValidYmd,
  type AppData,
  type AppPreferences,
  type LanguagePreference,
  type PersonalVisa,
  type PlannedDurationMode,
  type PlannedTrip,
  type SearchEngine,
  type ThemePreference,
  type Visit,
  type VisitPurpose,
} from '../domain/types';

const DB_NAME = 'where-can-i-go';
const DB_VERSION = 1;
const STORE_NAME = 'kv';
const APP_DATA_KEY = 'app_data';
const PREFS_KEY = 'preferences';

const ISO3_RE = /^[A-Z]{3}$/;
const FORBIDDEN_IDS = new Set(['__proto__', 'constructor', 'prototype']);
const VALID_LANGUAGES = new Set<LanguagePreference>(['auto', 'en', 'zh-Hant', 'zh-Hans']);
const VALID_THEMES = new Set<ThemePreference>(['system', 'light', 'dark']);
const VALID_SEARCH_ENGINES = new Set<SearchEngine>(['google', 'duckduckgo', 'bing']);
const VALID_PURPOSES = new Set<VisitPurpose>([
  'leisure',
  'business',
  'family',
  'transit',
  'study',
  'other',
]);
const VALID_DURATION_MODES = new Set<PlannedDurationMode>([
  'notSet',
  'estimatedDays',
  'dates',
]);

let dbPromise: Promise<IDBPDatabase> | null = null;

function getDb(): Promise<IDBPDatabase> {
  if (!dbPromise) {
    const pending = openDB(DB_NAME, DB_VERSION, {
      upgrade(db) {
        if (!db.objectStoreNames.contains(STORE_NAME)) {
          db.createObjectStore(STORE_NAME);
        }
      },
      terminated() {
        if (dbPromise === pending) {
          dbPromise = null;
        }
      },
    }).catch((err) => {
      if (dbPromise === pending) {
        dbPromise = null;
      }
      throw err;
    });
    dbPromise = pending;
  }
  return dbPromise;
}

export function createSerializedWriteQueue() {
  let tail: Promise<void> = Promise.resolve();

  return {
    enqueue(task: () => Promise<boolean>): Promise<boolean> {
      const run = tail.then(task, task);
      tail = run.then(
        () => undefined,
        () => undefined,
      );
      return run;
    },
  };
}

const appDataWriteQueue = createSerializedWriteQueue();
const prefsWriteQueue = createSerializedWriteQueue();

const MAX_ATTACHMENTS = 20;

function isPlainObject(value: unknown): value is Record<string, unknown> {
  if (value === null || typeof value !== 'object' || Array.isArray(value)) {
    return false;
  }
  const proto = Object.getPrototypeOf(value);
  return proto === Object.prototype || proto === null;
}

function cleanId(value: unknown): string | null {
  if (typeof value !== 'string') return null;
  const trimmed = value.trim();
  if (!trimmed || trimmed.length > 128 || FORBIDDEN_IDS.has(trimmed)) return null;
  return trimmed;
}

function cleanIso3(value: unknown): string | null {
  if (typeof value !== 'string') return null;
  const code = value.trim().toUpperCase();
  return ISO3_RE.test(code) ? code : null;
}

function cleanText(value: unknown): string {
  return typeof value === 'string' ? value.trim().slice(0, MAX_TEXT_LENGTH) : '';
}

function cleanOptionalText(value: unknown): string | null {
  const s = cleanText(value);
  return s.length > 0 ? s : null;
}

function cleanPurpose(value: unknown): VisitPurpose {
  if (typeof value === 'string' && VALID_PURPOSES.has(value as VisitPurpose)) {
    return value as VisitPurpose;
  }
  return typeof value === 'string' ? 'other' : 'leisure';
}

export function sanitizeLoadedPreferences(raw: unknown): AppPreferences | null {
  if (!isPlainObject(raw)) return null;
  return {
    language:
      typeof raw.language === 'string' && VALID_LANGUAGES.has(raw.language as LanguagePreference)
        ? (raw.language as LanguagePreference)
        : 'auto',
    theme:
      typeof raw.theme === 'string' && VALID_THEMES.has(raw.theme as ThemePreference)
        ? (raw.theme as ThemePreference)
        : 'system',
    searchEngine:
      typeof raw.searchEngine === 'string' &&
      VALID_SEARCH_ENGINES.has(raw.searchEngine as SearchEngine)
        ? (raw.searchEngine as SearchEngine)
        : 'google',
  };
}

export function sanitizeLoadedAppData(raw: unknown): AppData | null {
  if (!isPlainObject(raw) || typeof raw.passportCode !== 'string') return null;
  const passportCode = raw.passportCode.trim().toUpperCase();
  if (!isSupportedPassportCode(passportCode)) return null;

  let totalRecords = 0;

  const personalVisas: PersonalVisa[] = [];
  if (Array.isArray(raw.personalVisas)) {
    const seenVisaIds = new Set<string>();
    for (const item of raw.personalVisas) {
      if (totalRecords >= MAX_BACKUP_RECORDS) break;
      if (!isPlainObject(item)) continue;
      const id = cleanId(item.id);
      const countryCode = cleanIso3(item.countryCode);
      if (!id || !countryCode || seenVisaIds.has(id) || !isValidYmd(item.expiryDate)) {
        continue;
      }
      seenVisaIds.add(id);
      const effectiveDate =
        isValidYmd(item.effectiveDate) && item.effectiveDate <= item.expiryDate
          ? item.effectiveDate
          : null;
      const coverage =
        item.coverage === 'schengen_area' && SCHENGEN_COUNTRY_CODES.has(countryCode)
          ? 'schengen_area'
          : 'issuing_country';
      const attachmentFileNames = Array.isArray(item.attachmentFileNames)
        ? item.attachmentFileNames
            .filter((x): x is string => typeof x === 'string')
            .map((x) => x.trim().slice(0, MAX_TEXT_LENGTH))
            .filter((x) => x.length > 0)
            .slice(0, MAX_ATTACHMENTS)
        : undefined;
      personalVisas.push({
        id,
        countryCode,
        visaType: cleanText(item.visaType),
        duration: cleanText(item.duration),
        expiryDate: item.expiryDate,
        effectiveDate,
        notes: cleanOptionalText(item.notes),
        coverage,
        ...(attachmentFileNames ? { attachmentFileNames } : {}),
      });
      totalRecords += 1;
    }
  }

  const visits: Visit[] = [];
  if (Array.isArray(raw.visits)) {
    const seenVisitIds = new Set<string>();
    for (const item of raw.visits) {
      if (totalRecords >= MAX_BACKUP_RECORDS) break;
      if (!isPlainObject(item)) continue;
      const id = cleanId(item.id);
      const countryCode = cleanIso3(item.countryCode);
      if (!id || !countryCode || seenVisitIds.has(id)) continue;
      seenVisitIds.add(id);
      const startDate = isValidYmd(item.startDate) ? item.startDate : null;
      const endDate = isValidYmd(item.endDate) ? item.endDate : null;
      const validRange = !startDate || !endDate || endDate >= startDate;
      visits.push({
        id,
        countryCode,
        startDate: validRange ? startDate : null,
        endDate: validRange ? endDate : null,
        purpose: cleanPurpose(item.purpose),
        location: cleanOptionalText(item.location),
        notes: cleanOptionalText(item.notes),
      });
      totalRecords += 1;
    }
  }

  const wishlist: PlannedTrip[] = [];
  if (Array.isArray(raw.wishlist)) {
    const seenWishIds = new Set<string>();
    for (const item of raw.wishlist) {
      if (totalRecords >= MAX_BACKUP_RECORDS) break;
      if (!isPlainObject(item)) continue;
      const id = cleanId(item.id);
      const countryCode = cleanIso3(item.countryCode);
      if (!id || !countryCode || seenWishIds.has(id)) continue;
      seenWishIds.add(id);
      const durationMode: PlannedDurationMode =
        typeof item.durationMode === 'string' &&
        VALID_DURATION_MODES.has(item.durationMode as PlannedDurationMode)
          ? (item.durationMode as PlannedDurationMode)
          : 'notSet';
      const createdAt =
        typeof item.createdAt === 'string' &&
        item.createdAt.length <= 64 &&
        !Number.isNaN(Date.parse(item.createdAt))
          ? item.createdAt
          : new Date().toISOString();
      const startDate = isValidYmd(item.startDate) ? item.startDate : null;
      const endDate = isValidYmd(item.endDate) ? item.endDate : null;
      const validRange = !startDate || !endDate || endDate >= startDate;
      wishlist.push({
        id,
        countryCode,
        createdAt,
        location: cleanOptionalText(item.location),
        purpose: cleanPurpose(item.purpose),
        notes: cleanOptionalText(item.notes),
        durationMode,
        estimatedDays:
          durationMode === 'estimatedDays' &&
          typeof item.estimatedDays === 'number' &&
          Number.isFinite(item.estimatedDays) &&
          item.estimatedDays > 0
            ? Math.min(MAX_ESTIMATED_DAYS, Math.max(1, Math.round(item.estimatedDays)))
            : null,
        startDate: durationMode === 'dates' && validRange ? startDate : null,
        endDate: durationMode === 'dates' && validRange ? endDate : null,
      });
      totalRecords += 1;
    }
  }

  return { passportCode, personalVisas, visits, wishlist };
}

export async function loadPersistedAppData(): Promise<AppData | null> {
  try {
    const db = await getDb();
    const raw = await db.get(STORE_NAME, APP_DATA_KEY);
    return sanitizeLoadedAppData(raw);
  } catch {
    return null;
  }
}

export function savePersistedAppData(data: AppData): Promise<boolean> {
  return appDataWriteQueue.enqueue(async () => {
    try {
      const db = await getDb();
      await db.put(STORE_NAME, data, APP_DATA_KEY);
      return true;
    } catch (err) {
      console.warn('Failed to persist app data:', err);
      return false;
    }
  });
}

export async function loadPersistedPreferences(): Promise<AppPreferences | null> {
  try {
    const db = await getDb();
    const raw = await db.get(STORE_NAME, PREFS_KEY);
    return sanitizeLoadedPreferences(raw);
  } catch {
    return null;
  }
}

export function savePersistedPreferences(prefs: AppPreferences): Promise<boolean> {
  return prefsWriteQueue.enqueue(async () => {
    try {
      const db = await getDb();
      await db.put(STORE_NAME, prefs, PREFS_KEY);
      return true;
    } catch (err) {
      console.warn('Failed to persist preferences:', err);
      return false;
    }
  });
}

export async function requestPersistentStorage(): Promise<void> {
  try {
    const isStandalone =
      typeof window !== 'undefined' &&
      (window.matchMedia('(display-mode: standalone)').matches ||
        Boolean((navigator as { standalone?: boolean }).standalone));
    if (isStandalone && navigator.storage?.persist) {
      await navigator.storage.persist();
    }
  } catch {
    // Ignore unsupported or denied storage persistence requests.
  }
}
