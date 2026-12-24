import { create } from 'zustand';
import {
  createUuid,
  todayLocalYmd,
  type Airline,
  type AppData,
  type AppPreferences,
  type AppTab,
  type Country,
  type CountryCenter,
  type DefaultVisaEntry,
  type DiceFilters,
  type FlyToTarget,
  type OverviewCategoryFilter,
  type PersonalVisa,
  type PlannedTrip,
  type SheetDetent,
  type VisaCategory,
  type Visit,
} from '../domain/types';
import { evaluateVisaEligibility } from '../domain/visaEligibility';
import { getEligibleDiceCountries, pickRandomCountry } from '../domain/dice';
import {
  loadAirlines,
  loadCountries,
  loadCountryCenters,
  loadDefaultVisas,
} from '../services/dataLoader';
import {
  loadPersistedAppData,
  loadPersistedPreferences,
  requestPersistentStorage,
  savePersistedAppData,
  savePersistedPreferences,
} from '../services/storage';

const DEFAULT_PREFERENCES: AppPreferences = {
  language: 'auto',
  theme: 'system',
  searchEngine: 'google',
};

const DEFAULT_DATA: AppData = {
  passportCode: 'HKG',
  personalVisas: [],
  visits: [],
  wishlist: [],
};

const DEFAULT_DICE_FILTERS: DiceFilters = {
  continents: [],
  airlineIds: [],
  includeAllCategories: false,
};

interface AppStoreState {
  initialized: boolean;
  needsPassportSelection: boolean;
  loadingError: string | null;

  countries: Country[];
  countryByCode: Record<string, Country>;
  bundledVisas: DefaultVisaEntry[];
  bundledUpdatedAt: string | null;
  defaultVisaByCode: Record<string, DefaultVisaEntry>;
  airlines: Airline[];
  centers: Record<string, CountryCenter>;

  data: AppData;
  preferences: AppPreferences;
  resolvedDark: boolean;

  activeTab: AppTab;
  sheetDetent: SheetDetent;
  desktopDetent: SheetDetent;
  selectedCountryCode: string | null;
  flyToTarget: FlyToTarget | null;
  overviewCategoryFilter: OverviewCategoryFilter;
  diceFilters: DiceFilters;
  toastMessage: string | null;

  // Derived lookup caches (updated atomically whenever data/bundled changes)
  categoryByCode: Record<string, VisaCategory>;
  sourceVisaByCode: Record<string, PersonalVisa | null>;
  visitedCodeSet: Record<string, true>;
  wishlistCodeSet: Record<string, true>;

  // Modals
  showPassportPicker: boolean;
  showSettings: boolean;
  showDiceFilters: boolean;
  showTravelPassport: boolean;
  visaModalCountryCode: string | null; // null = closed, '' = open blank, 'JPN' = prefilled
  editingVisaId: string | null;

  // Actions
  bootstrap: () => Promise<void>;
  setResolvedDark: (isDark: boolean) => void;
  setActiveTab: (tab: AppTab) => void;
  setSheetDetent: (detent: SheetDetent) => void;
  setDesktopDetent: (detent: SheetDetent) => void;
  cycleDesktopDetent: () => void;
  selectCountry: (code: string | null, options?: { fly?: boolean; durationMs?: number }) => void;
  setOverviewCategoryFilter: (cat: OverviewCategoryFilter) => void;
  setPassport: (code: string, fromOnboarding?: boolean) => Promise<void>;
  updatePreferences: (patch: Partial<AppPreferences>) => void;
  setDiceFilters: (patch: Partial<DiceFilters>) => void;
  resetDiceFilters: () => void;
  rollDice: () => Country | null;
  showToast: (msg: string) => void;
  clearToast: () => void;

  // Visits (Been)
  toggleBeenCountry: (code: string) => void;
  addVisitForCountry: (code: string) => void;
  removeAllVisitsForCountry: (code: string) => void;

  // Wishlist
  toggleWishlistCountry: (code: string) => void;
  completeWishlistItem: (tripId: string) => void;
  removeWishlistItem: (tripId: string) => void;
  removeWishlistForCountry: (code: string) => void;

  // Personal Visas
  upsertPersonalVisa: (visa: Omit<PersonalVisa, 'id'> & { id?: string }) => void;
  deletePersonalVisa: (id: string) => void;

  // Backup import
  commitRestoredData: (nextData: AppData) => Promise<void>;

  // Modals
  setShowPassportPicker: (open: boolean) => void;
  setShowSettings: (open: boolean) => void;
  setShowDiceFilters: (open: boolean) => void;
  setShowTravelPassport: (open: boolean) => void;
  openAddVisaModal: (countryCode?: string) => void;
  openEditVisaModal: (visaId: string) => void;
  closeVisaModal: () => void;
}

function buildDerivedCaches(
  countries: Country[],
  defaultVisaByCode: Record<string, DefaultVisaEntry>,
  data: AppData,
) {
  const today = todayLocalYmd();
  const categoryByCode: Record<string, VisaCategory> = {};
  const sourceVisaByCode: Record<string, PersonalVisa | null> = {};

  for (const country of countries) {
    const code = country.code.toUpperCase();
    const defaultCat: VisaCategory = defaultVisaByCode[code]?.category ?? 'visa_required';
    const result = evaluateVisaEligibility(code, defaultCat, data.personalVisas, today);
    categoryByCode[code] = result.category;
    sourceVisaByCode[code] = result.sourceVisa;
  }

  const visitedCodeSet: Record<string, true> = {};
  for (const visit of data.visits) {
    visitedCodeSet[visit.countryCode.toUpperCase()] = true;
  }

  const wishlistCodeSet: Record<string, true> = {};
  for (const item of data.wishlist) {
    wishlistCodeSet[item.countryCode.toUpperCase()] = true;
  }

  return { categoryByCode, sourceVisaByCode, visitedCodeSet, wishlistCodeSet };
}

function indexDefaultVisas(entries: DefaultVisaEntry[]): Record<string, DefaultVisaEntry> {
  const map: Record<string, DefaultVisaEntry> = {};
  for (const entry of entries) {
    map[entry.countryCode.toUpperCase()] = entry;
  }
  return map;
}

let flyNonce = 0;
let toastTimer: number | null = null;

export const useAppStore = create<AppStoreState>((set, get) => ({
  initialized: false,
  needsPassportSelection: false,
  loadingError: null,

  countries: [],
  countryByCode: {},
  bundledVisas: [],
  bundledUpdatedAt: null,
  defaultVisaByCode: {},
  airlines: [],
  centers: {},

  data: DEFAULT_DATA,
  preferences: DEFAULT_PREFERENCES,
  resolvedDark: false,

  activeTab: 'overview',
  sheetDetent: 'medium',
  desktopDetent: 'high',
  selectedCountryCode: null,
  flyToTarget: null,
  overviewCategoryFilter: null,
  diceFilters: DEFAULT_DICE_FILTERS,
  toastMessage: null,

  categoryByCode: {},
  sourceVisaByCode: {},
  visitedCodeSet: {},
  wishlistCodeSet: {},

  showPassportPicker: false,
  showSettings: false,
  showDiceFilters: false,
  showTravelPassport: false,
  visaModalCountryCode: null,
  editingVisaId: null,

  bootstrap: async () => {
    try {
      const [countries, airlines, centers, savedData, savedPrefs] = await Promise.all([
        loadCountries(),
        loadAirlines().catch(() => [] as Airline[]),
        loadCountryCenters().catch(() => ({} as Record<string, CountryCenter>)),
        loadPersistedAppData(),
        loadPersistedPreferences(),
      ]);

      const countryByCode: Record<string, Country> = {};
      for (const c of countries) {
        countryByCode[c.code.toUpperCase()] = c;
      }

      const prefs = savedPrefs ? { ...DEFAULT_PREFERENCES, ...savedPrefs } : DEFAULT_PREFERENCES;
      const needsPassport = savedData === null;
      const data = savedData ?? DEFAULT_DATA;
      const { entries, updatedAt } = await loadDefaultVisas(data.passportCode);
      const defaultVisaByCode = indexDefaultVisas(entries);
      const derived = buildDerivedCaches(countries, defaultVisaByCode, data);

      set({
        initialized: true,
        needsPassportSelection: needsPassport,
        loadingError: null,
        countries,
        countryByCode,
        airlines,
        centers,
        bundledVisas: entries,
        bundledUpdatedAt: updatedAt,
        defaultVisaByCode,
        data,
        preferences: prefs,
        ...derived,
      });

      void requestPersistentStorage();
    } catch (err) {
      set({
        initialized: true,
        loadingError: err instanceof Error ? err.message : 'Failed to initialize app.',
      });
    }
  },

  setResolvedDark: (isDark) => set({ resolvedDark: isDark }),

  setActiveTab: (tab) => set({ activeTab: tab }),

  setSheetDetent: (detent) => set({ sheetDetent: detent }),

  setDesktopDetent: (detent) => set({ desktopDetent: detent }),

  cycleDesktopDetent: () => {
    const current = get().desktopDetent;
    const next: SheetDetent =
      current === 'high' ? 'medium' : current === 'medium' ? 'low' : 'high';
    set({ desktopDetent: next });
  },

  selectCountry: (code, options) => {
    const normalized = code ? code.toUpperCase() : null;
    if (!normalized) {
      set({ selectedCountryCode: null });
      return;
    }
    const fly = options?.fly ?? false;
    set({
      selectedCountryCode: normalized,
      ...(fly
        ? {
            flyToTarget: {
              code: normalized,
              durationMs: options?.durationMs ?? 900,
              nonce: ++flyNonce,
            },
          }
        : {}),
    });
  },

  setOverviewCategoryFilter: (cat) => set({ overviewCategoryFilter: cat }),

  setPassport: async (code, fromOnboarding = false) => {
    const normalized = code.toUpperCase();
    const { countries, data } = get();
    const { entries, updatedAt } = await loadDefaultVisas(normalized);
    const defaultVisaByCode = indexDefaultVisas(entries);
    const nextData: AppData = { ...data, passportCode: normalized };
    const derived = buildDerivedCaches(countries, defaultVisaByCode, nextData);

    set({
      bundledVisas: entries,
      bundledUpdatedAt: updatedAt,
      defaultVisaByCode,
      data: nextData,
      needsPassportSelection: fromOnboarding ? false : get().needsPassportSelection,
      showPassportPicker: false,
      overviewCategoryFilter: null,
      ...derived,
    });
    void savePersistedAppData(nextData);
  },

  updatePreferences: (patch) => {
    const next = { ...get().preferences, ...patch };
    set({ preferences: next });
    void savePersistedPreferences(next);
  },

  setDiceFilters: (patch) =>
    set({ diceFilters: { ...get().diceFilters, ...patch } }),

  resetDiceFilters: () => set({ diceFilters: DEFAULT_DICE_FILTERS }),

  rollDice: () => {
    const { countries, data, categoryByCode, airlines, diceFilters } = get();
    const eligible = getEligibleDiceCountries({
      countries,
      passportCode: data.passportCode,
      categoriesByCode: categoryByCode,
      airlines,
      filters: diceFilters,
    });
    const pick = pickRandomCountry(eligible);
    if (!pick) return null;
    const code = pick.code.toUpperCase();
    set({
      selectedCountryCode: code,
      flyToTarget: {
        code,
        durationMs: 1850,
        zoomOffset: -2,
        nonce: ++flyNonce,
      },
    });
    return pick;
  },

  showToast: (msg) => {
    if (toastTimer !== null) window.clearTimeout(toastTimer);
    set({ toastMessage: msg });
    toastTimer = window.setTimeout(() => {
      set({ toastMessage: null });
      toastTimer = null;
    }, 2800);
  },

  clearToast: () => {
    if (toastTimer !== null) {
      window.clearTimeout(toastTimer);
      toastTimer = null;
    }
    set({ toastMessage: null });
  },

  toggleBeenCountry: (code) => {
    const normalized = code.toUpperCase();
    const { visitedCodeSet } = get();
    if (visitedCodeSet[normalized]) {
      get().removeAllVisitsForCountry(normalized);
    } else {
      get().addVisitForCountry(normalized);
    }
  },

  addVisitForCountry: (code) => {
    const normalized = code.toUpperCase();
    const { countries, defaultVisaByCode, data } = get();
    const newVisit: Visit = {
      id: createUuid(),
      countryCode: normalized,
      startDate: null,
      endDate: null,
      purpose: 'leisure',
      location: null,
      notes: null,
    };
    const nextData: AppData = {
      ...data,
      visits: [newVisit, ...data.visits],
    };
    const derived = buildDerivedCaches(countries, defaultVisaByCode, nextData);
    set({ data: nextData, ...derived });
    void savePersistedAppData(nextData);
  },

  removeAllVisitsForCountry: (code) => {
    const normalized = code.toUpperCase();
    const { countries, defaultVisaByCode, data } = get();
    const nextData: AppData = {
      ...data,
      visits: data.visits.filter((v) => v.countryCode.toUpperCase() !== normalized),
    };
    const derived = buildDerivedCaches(countries, defaultVisaByCode, nextData);
    set({ data: nextData, ...derived });
    void savePersistedAppData(nextData);
  },

  toggleWishlistCountry: (code) => {
    const normalized = code.toUpperCase();
    const { countries, defaultVisaByCode, data, wishlistCodeSet } = get();
    let nextWishlist: PlannedTrip[];
    if (wishlistCodeSet[normalized]) {
      nextWishlist = data.wishlist.filter(
        (w) => w.countryCode.toUpperCase() !== normalized,
      );
    } else {
      const trip: PlannedTrip = {
        id: createUuid(),
        countryCode: normalized,
        createdAt: new Date().toISOString(),
        purpose: 'leisure',
        durationMode: 'notSet',
      };
      nextWishlist = [trip, ...data.wishlist];
    }
    const nextData: AppData = { ...data, wishlist: nextWishlist };
    const derived = buildDerivedCaches(countries, defaultVisaByCode, nextData);
    set({ data: nextData, ...derived });
    void savePersistedAppData(nextData);
  },

  completeWishlistItem: (tripId) => {
    const { countries, defaultVisaByCode, data } = get();
    const target = data.wishlist.find((w) => w.id === tripId);
    if (!target) return;

    // Exact iOS rule: completed visit reuses the planned trip ID so backup imports stay clean.
    const completedVisit: Visit = {
      id: target.id,
      countryCode: target.countryCode.toUpperCase(),
      startDate: target.durationMode === 'dates' ? (target.startDate ?? null) : null,
      endDate: target.durationMode === 'dates' ? (target.endDate ?? null) : null,
      purpose: target.purpose,
      location: target.location ?? null,
      notes: target.notes ?? null,
    };

    const nextData: AppData = {
      ...data,
      visits: [completedVisit, ...data.visits.filter((v) => v.id !== target.id)],
      wishlist: data.wishlist.filter((w) => w.id !== tripId),
    };
    const derived = buildDerivedCaches(countries, defaultVisaByCode, nextData);
    set({ data: nextData, ...derived });
    void savePersistedAppData(nextData);
  },

  removeWishlistItem: (tripId) => {
    const { countries, defaultVisaByCode, data } = get();
    const nextData: AppData = {
      ...data,
      wishlist: data.wishlist.filter((w) => w.id !== tripId),
    };
    const derived = buildDerivedCaches(countries, defaultVisaByCode, nextData);
    set({ data: nextData, ...derived });
    void savePersistedAppData(nextData);
  },

  removeWishlistForCountry: (code) => {
    const normalized = code.toUpperCase();
    const { countries, defaultVisaByCode, data } = get();
    const nextData: AppData = {
      ...data,
      wishlist: data.wishlist.filter(
        (w) => w.countryCode.toUpperCase() !== normalized,
      ),
    };
    const derived = buildDerivedCaches(countries, defaultVisaByCode, nextData);
    set({ data: nextData, ...derived });
    void savePersistedAppData(nextData);
  },

  upsertPersonalVisa: (input) => {
    const { countries, defaultVisaByCode, data } = get();
    const id = input.id ?? createUuid();
    const visa: PersonalVisa = {
      ...input,
      id,
      countryCode: input.countryCode.toUpperCase(),
    };
    const exists = data.personalVisas.some((v) => v.id === id);
    const nextVisas = exists
      ? data.personalVisas.map((v) => (v.id === id ? visa : v))
      : [visa, ...data.personalVisas];
    const nextData: AppData = { ...data, personalVisas: nextVisas };
    const derived = buildDerivedCaches(countries, defaultVisaByCode, nextData);
    set({
      data: nextData,
      visaModalCountryCode: null,
      editingVisaId: null,
      ...derived,
    });
    void savePersistedAppData(nextData);
  },

  deletePersonalVisa: (id) => {
    const { countries, defaultVisaByCode, data } = get();
    const nextData: AppData = {
      ...data,
      personalVisas: data.personalVisas.filter((v) => v.id !== id),
    };
    const derived = buildDerivedCaches(countries, defaultVisaByCode, nextData);
    set({ data: nextData, ...derived });
    void savePersistedAppData(nextData);
  },

  commitRestoredData: async (nextData) => {
    const { countries } = get();
    const passportCode = nextData.passportCode.toUpperCase();
    const { entries, updatedAt } = await loadDefaultVisas(passportCode);
    const defaultVisaByCode = indexDefaultVisas(entries);
    const normalized: AppData = { ...nextData, passportCode };
    const derived = buildDerivedCaches(countries, defaultVisaByCode, normalized);
    set({
      bundledVisas: entries,
      bundledUpdatedAt: updatedAt,
      defaultVisaByCode,
      data: normalized,
      needsPassportSelection: false,
      selectedCountryCode: null,
      overviewCategoryFilter: null,
      ...derived,
    });
    await savePersistedAppData(normalized);
  },

  setShowPassportPicker: (open) => set({ showPassportPicker: open }),
  setShowSettings: (open) => set({ showSettings: open }),
  setShowDiceFilters: (open) => set({ showDiceFilters: open }),
  setShowTravelPassport: (open) => set({ showTravelPassport: open }),
  openAddVisaModal: (countryCode = '') =>
    set({ visaModalCountryCode: countryCode.toUpperCase(), editingVisaId: null }),
  openEditVisaModal: (visaId) =>
    set({ editingVisaId: visaId, visaModalCountryCode: '' }),
  closeVisaModal: () =>
    set({ visaModalCountryCode: null, editingVisaId: null }),
}));
