import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import type { Country, CountryCenter, DefaultVisaEntry } from '../../domain/types';

vi.mock('../../services/dataLoader', () => ({
  loadCountries: vi.fn(),
  loadAirlines: vi.fn(),
  loadCountryCenters: vi.fn(),
  loadDefaultVisas: vi.fn(),
}));

vi.mock('../../services/storage', () => ({
  loadPersistedAppData: vi.fn(),
  loadPersistedPreferences: vi.fn(),
  savePersistedAppData: vi.fn(),
  savePersistedPreferences: vi.fn(),
  requestPersistentStorage: vi.fn(),
}));

import {
  loadAirlines,
  loadCountries,
  loadCountryCenters,
  loadDefaultVisas,
} from '../../services/dataLoader';
import {
  loadPersistedAppData,
  loadPersistedPreferences,
  requestPersistentStorage,
  savePersistedAppData,
  savePersistedPreferences,
} from '../../services/storage';
import { __resetStoreInternalsForTests, useAppStore } from '../useAppStore';

const mockCountries: Country[] = [
  { code: 'HKG', iso2: 'HK', name: 'Hong Kong', flag: '🇭🇰' },
  { code: 'CHN', iso2: 'CN', name: 'China', flag: '🇨🇳' },
  { code: 'TWN', iso2: 'TW', name: 'Taiwan', flag: '🇹🇼' },
  { code: 'JPN', iso2: 'JP', name: 'Japan', flag: '🇯🇵' },
  { code: 'USA', iso2: 'US', name: 'United States', flag: '🇺🇸' },
];

const mockCenters: Record<string, CountryCenter> = {
  HKG: { lon: 114.17, lat: 22.32, bbox: [113.8, 22.1, 114.4, 22.6] },
  JPN: { lon: 138.25, lat: 36.2, bbox: [129, 31, 146, 45] },
};

function deferred<T>() {
  let resolve!: (v: T) => void;
  let reject!: (e: unknown) => void;
  const promise = new Promise<T>((res, rej) => {
    resolve = res;
    reject = rej;
  });
  return { promise, resolve, reject };
}

describe('useAppStore concurrency, undo & home spin', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    __resetStoreInternalsForTests();

    vi.mocked(loadCountries).mockResolvedValue(mockCountries);
    vi.mocked(loadAirlines).mockResolvedValue([]);
    vi.mocked(loadCountryCenters).mockResolvedValue(mockCenters);
    vi.mocked(loadPersistedAppData).mockResolvedValue({
      passportCode: 'HKG',
      personalVisas: [],
      visits: [],
      wishlist: [],
    });
    vi.mocked(loadPersistedPreferences).mockResolvedValue(null);
    vi.mocked(savePersistedAppData).mockResolvedValue(true);
    vi.mocked(savePersistedPreferences).mockResolvedValue(true);
    vi.mocked(requestPersistentStorage).mockResolvedValue();
    vi.mocked(loadDefaultVisas).mockResolvedValue({
      updatedAt: '2026-12-01',
      entries: [{ countryCode: 'JPN', category: 'visa_free' }],
    });
  });

  afterEach(() => {
    vi.useRealTimers();
  });

  it('deduplicates concurrent bootstrap calls (StrictMode safe)', async () => {
    const p1 = useAppStore.getState().bootstrap();
    const p2 = useAppStore.getState().bootstrap();
    await Promise.all([p1, p2]);

    expect(loadCountries).toHaveBeenCalledTimes(1);
    expect(useAppStore.getState().initialized).toBe(true);
  });

  it('guards setPassport against out-of-order responses and preserves concurrent edits', async () => {
    await useAppStore.getState().bootstrap();

    const slowChn = deferred<{ updatedAt: string | null; entries: DefaultVisaEntry[] }>();
    const fastTwn = deferred<{ updatedAt: string | null; entries: DefaultVisaEntry[] }>();

    vi.mocked(loadDefaultVisas)
      .mockReturnValueOnce(slowChn.promise)
      .mockReturnValueOnce(fastTwn.promise);

    const pChn = useAppStore.getState().setPassport('CHN');
    // User adds a visit while passport switch is in flight
    useAppStore.getState().addVisitForCountry('JPN');
    const pTwn = useAppStore.getState().setPassport('TWN');

    // TWN resolves first, then stale CHN resolves second
    fastTwn.resolve({
      updatedAt: '2026-12-02',
      entries: [{ countryCode: 'USA', category: 'visa_free' }],
    });
    await pTwn;

    slowChn.resolve({
      updatedAt: '2026-12-01',
      entries: [{ countryCode: 'USA', category: 'visa_required' }],
    });
    await pChn;

    const state = useAppStore.getState();
    expect(state.data.passportCode).toBe('TWN');
    expect(state.categoryByCode.USA).toBe('visa_free');
    // Concurrent visit edit was NOT overwritten!
    expect(state.data.visits.some((v) => v.countryCode === 'JPN')).toBe(true);
  });

  it('keeps current passport and shows error toast when setPassport fetch fails', async () => {
    await useAppStore.getState().bootstrap();
    vi.mocked(loadDefaultVisas).mockRejectedValueOnce(new Error('offline'));

    const ok = await useAppStore.getState().setPassport('CHN');
    expect(ok).toBe(false);
    expect(useAppStore.getState().data.passportCode).toBe('HKG');
    expect(useAppStore.getState().toast?.message).toBeTruthy();
  });

  it('supports undo toast for deletePersonalVisa, removeAllVisitsForCountry, and removeWishlistItem', async () => {
    await useAppStore.getState().bootstrap();

    // 1. Delete visa + undo
    useAppStore.getState().upsertPersonalVisa({
      id: 'v-1',
      countryCode: 'USA',
      visaType: 'B1/B2',
      duration: '180d',
      expiryDate: '2028-01-01',
      effectiveDate: '2029-01-01', // invalid > expiry -> auto-cleared to null
      coverage: 'issuing_country',
    });
    expect(useAppStore.getState().data.personalVisas[0].effectiveDate).toBeNull();

    useAppStore.getState().deletePersonalVisa('v-1');
    expect(useAppStore.getState().data.personalVisas).toHaveLength(0);
    expect(useAppStore.getState().toast?.hasUndo).toBe(true);

    useAppStore.getState().triggerUndo();
    expect(useAppStore.getState().data.personalVisas).toHaveLength(1);
    expect(useAppStore.getState().data.personalVisas[0].id).toBe('v-1');
    expect(useAppStore.getState().toast).toBeNull();

    // 2. Remove visits + undo
    useAppStore.getState().addVisitForCountry('JPN');
    useAppStore.getState().removeAllVisitsForCountry('JPN');
    expect(useAppStore.getState().data.visits).toHaveLength(0);
    expect(useAppStore.getState().toast?.hasUndo).toBe(true);

    useAppStore.getState().triggerUndo();
    expect(useAppStore.getState().data.visits).toHaveLength(1);

    // 3. Remove wishlist + undo
    useAppStore.getState().toggleWishlistCountry('USA');
    const wishId = useAppStore.getState().data.wishlist[0].id;
    useAppStore.getState().removeWishlistItem(wishId);
    expect(useAppStore.getState().data.wishlist).toHaveLength(0);
    expect(useAppStore.getState().toast?.hasUndo).toBe(true);

    useAppStore.getState().triggerUndo();
    expect(useAppStore.getState().data.wishlist).toHaveLength(1);
  });

  it('clears pending undo when commitRestoredData runs', async () => {
    await useAppStore.getState().bootstrap();
    useAppStore.getState().addVisitForCountry('JPN');
    useAppStore.getState().removeAllVisitsForCountry('JPN');
    expect(useAppStore.getState().toast?.hasUndo).toBe(true);

    await useAppStore.getState().commitRestoredData({
      passportCode: 'TWN',
      personalVisas: [],
      visits: [],
      wishlist: [],
    });

    useAppStore.getState().triggerUndo();
    expect(useAppStore.getState().data.visits).toHaveLength(0);
  });

  it('manages Home spin lifecycle: collapse high->medium, lock during spin, complete/cancel', async () => {
    await useAppStore.getState().bootstrap();
    useAppStore.getState().setSheetDetent('high');
    useAppStore.getState().setDesktopDetent('high');
    useAppStore.getState().selectCountry('JPN');

    const started = useAppStore.getState().goToPassportCountry();
    expect(started).toBe(true);
    expect(useAppStore.getState().selectedCountryCode).toBeNull();
    expect(useAppStore.getState().sheetDetent).toBe('medium');
    expect(useAppStore.getState().desktopDetent).toBe('medium');
    expect(useAppStore.getState().isGlobeSpinning).toBe(true);
    expect(useAppStore.getState().homeSpinRequest?.code).toBe('HKG');

    // Second tap while spinning is ignored
    expect(useAppStore.getState().goToPassportCountry()).toBe(false);

    // Completing spin selects HKG and unlocks
    useAppStore.getState().completeHomeSpin('HKG');
    expect(useAppStore.getState().isGlobeSpinning).toBe(false);
    expect(useAppStore.getState().homeSpinRequest).toBeNull();
    expect(useAppStore.getState().selectedCountryCode).toBe('HKG');

    // Cancel clears spin without selecting
    expect(useAppStore.getState().goToPassportCountry()).toBe(true);
    useAppStore.getState().cancelHomeSpin();
    expect(useAppStore.getState().isGlobeSpinning).toBe(false);
    expect(useAppStore.getState().selectedCountryCode).toBeNull();
  });

  it('ignores selecting unlisted GeoJSON territory codes not present in countryByCode', async () => {
    await useAppStore.getState().bootstrap();
    useAppStore.getState().selectCountry('JPN');
    expect(useAppStore.getState().selectedCountryCode).toBe('JPN');

    useAppStore.getState().selectCountry('ATA');
    expect(useAppStore.getState().selectedCountryCode).toBeNull();
  });

  it('surfaces toast error when IndexedDB persistence returns false', async () => {
    await useAppStore.getState().bootstrap();
    vi.mocked(savePersistedAppData).mockResolvedValueOnce(false);

    useAppStore.getState().addVisitForCountry('JPN');
    await Promise.resolve();
    await Promise.resolve();

    expect(useAppStore.getState().toast?.message).toBeTruthy();
  });

  it('rejects stale Home spin completion by nonce or after passport switch/country select', async () => {
    await useAppStore.getState().bootstrap();

    expect(useAppStore.getState().goToPassportCountry()).toBe(true);
    const firstNonce = useAppStore.getState().homeSpinRequest!.nonce;

    // Stale nonce is ignored
    useAppStore.getState().completeHomeSpin('HKG', firstNonce + 999);
    expect(useAppStore.getState().isGlobeSpinning).toBe(true);
    expect(useAppStore.getState().selectedCountryCode).toBeNull();

    // Selecting another country cancels the spin; subsequent stale completion does NOT overwrite selection
    useAppStore.getState().selectCountry('JPN');
    expect(useAppStore.getState().isGlobeSpinning).toBe(false);
    useAppStore.getState().completeHomeSpin('HKG', firstNonce);
    expect(useAppStore.getState().selectedCountryCode).toBe('JPN');

    // Switching passport mid-spin cancels spin and prevents selecting old passport
    expect(useAppStore.getState().goToPassportCountry()).toBe(true);
    const secondNonce = useAppStore.getState().homeSpinRequest!.nonce;
    await useAppStore.getState().setPassport('TWN');
    expect(useAppStore.getState().isGlobeSpinning).toBe(false);
    useAppStore.getState().completeHomeSpin('HKG', secondNonce);
    expect(useAppStore.getState().selectedCountryCode).toBeNull();
  });

  it('clearUndo does not freeze an active non-undo toast timer', async () => {
    vi.useFakeTimers();
    await useAppStore.getState().bootstrap();

    useAppStore.getState().showToast('Backup file downloaded.');
    expect(useAppStore.getState().toast?.hasUndo).toBe(false);

    // Calling clearUndo (e.g. during setPassport) must leave non-undo toast timer alive
    useAppStore.getState().clearUndo();
    expect(useAppStore.getState().toast?.message).toBe('Backup file downloaded.');

    await vi.advanceTimersByTimeAsync(2700);
    expect(useAppStore.getState().toast).toBeNull();
  });

  it('commitRestoredData returns false when IndexedDB write fails', async () => {
    await useAppStore.getState().bootstrap();
    vi.mocked(savePersistedAppData).mockResolvedValueOnce(false);

    const ok = await useAppStore.getState().commitRestoredData({
      passportCode: 'TWN',
      personalVisas: [],
      visits: [],
      wishlist: [],
    });
    expect(ok).toBe(false);
    expect(useAppStore.getState().toast?.message).toBeTruthy();
  });

  it('bootstrap surfaces localized initError when loadDefaultVisas fails and recovers on retry', async () => {
    vi.mocked(loadDefaultVisas).mockRejectedValueOnce(new Error('raw network failure 500'));
    await useAppStore.getState().bootstrap();

    const failedState = useAppStore.getState();
    expect(failedState.initialized).toBe(true);
    expect(failedState.loadingError).toBeTruthy();
    expect(failedState.loadingError).not.toContain('raw network failure 500');

    // Retry succeeds cleanly
    vi.mocked(loadDefaultVisas).mockResolvedValueOnce({
      updatedAt: '2026-12-01',
      entries: [{ countryCode: 'JPN', category: 'visa_free' }],
    });
    await useAppStore.getState().bootstrap();

    const recoveredState = useAppStore.getState();
    expect(recoveredState.loadingError).toBeNull();
    expect(recoveredState.categoryByCode.JPN).toBe('visa_free');
  });
});
