import { openDB, type IDBPDatabase } from 'idb';
import type { AppData, AppPreferences } from '../domain/types';

const DB_NAME = 'where-can-i-go';
const DB_VERSION = 1;
const STORE_NAME = 'kv';
const APP_DATA_KEY = 'app_data';
const PREFS_KEY = 'preferences';

let dbPromise: Promise<IDBPDatabase> | null = null;

function getDb(): Promise<IDBPDatabase> {
  if (!dbPromise) {
    dbPromise = openDB(DB_NAME, DB_VERSION, {
      upgrade(db) {
        if (!db.objectStoreNames.contains(STORE_NAME)) {
          db.createObjectStore(STORE_NAME);
        }
      },
    });
  }
  return dbPromise;
}

export async function loadPersistedAppData(): Promise<AppData | null> {
  try {
    const db = await getDb();
    const raw = (await db.get(STORE_NAME, APP_DATA_KEY)) as AppData | undefined;
    if (!raw || typeof raw.passportCode !== 'string') return null;
    return {
      passportCode: raw.passportCode.toUpperCase(),
      personalVisas: Array.isArray(raw.personalVisas) ? raw.personalVisas : [],
      visits: Array.isArray(raw.visits) ? raw.visits : [],
      wishlist: Array.isArray(raw.wishlist) ? raw.wishlist : [],
    };
  } catch {
    return null;
  }
}

export async function savePersistedAppData(data: AppData): Promise<void> {
  try {
    const db = await getDb();
    await db.put(STORE_NAME, data, APP_DATA_KEY);
  } catch (err) {
    console.warn('Failed to persist app data:', err);
  }
}

export async function loadPersistedPreferences(): Promise<AppPreferences | null> {
  try {
    const db = await getDb();
    const raw = (await db.get(STORE_NAME, PREFS_KEY)) as AppPreferences | undefined;
    return raw ?? null;
  } catch {
    return null;
  }
}

export async function savePersistedPreferences(prefs: AppPreferences): Promise<void> {
  try {
    const db = await getDb();
    await db.put(STORE_NAME, prefs, PREFS_KEY);
  } catch (err) {
    console.warn('Failed to persist preferences:', err);
  }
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
