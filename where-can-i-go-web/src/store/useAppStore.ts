import { create } from 'zustand';
import { MAX_TEXT_LENGTH } from '../domain/backup';
import {
  SCHENGEN_COUNTRY_CODES,
  createUuid,
  isSupportedPassportCode,
  isValidYmd,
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
import { TRANSLATIONS } from '../i18n/translations';
import { resolveLanguage } from '../i18n/useI18n';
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

export interface ToastState {
  message: string;
  undoLabel?: string;
  hasUndo: boolean;
}

export interface HomeSpinRequest {
  code: string;
  nonce: number;
}

interface AppStoreState {
  initialized: boolean;
  needsPassportSelection: boolean;
  loadingError: string | null;

  countries: Country[];
  countryByCode: Record<string, Country>;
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
  homeSpinRequest: HomeSpinRequest | null;
  isGlobeSpinning: boolean;
  detailCardHeight: number;
  overviewCategoryFilter: OverviewCategoryFilter;
  diceFilters: DiceFilters;
  toast: ToastState | null;

  // Derived lookup caches (updated atomically whenever data/bundled changes)
  categoryByCode: Record<string, VisaCategory>;
  sourceVisaByCode: Record<string, PersonalVisa | null>;
  visitedCodeSet: Record<string, true>;
  wishlistCodeSet: Record<string, true>;

  // Modals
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
  setDetailCardHeight: (height: number) => void;
  selectCountry: (code: string | null, options?: { fly?: boolean; durationMs?: number }) => void;
  setOverviewCategoryFilter: (cat: OverviewCategoryFilter) => void;
  setPassport: (code: string, fromOnboarding?: boolean) => Promise<boolean>;
  updatePreferences: (patch: Partial<AppPreferences>) => void;
  setDiceFilters: (patch: Partial<DiceFilters>) => void;
  resetDiceFilters: () => void;
  rollDice: () => Country | null;
  goToPassportCountry: () => boolean;
  completeHomeSpin: (code: string, nonce?: number) => void;
  cancelHomeSpin: () => void;
  showToast: (
    msg: string,
    options?: { undo?: () => void; undoLabel?: string },
  ) => void;
  triggerUndo: () => void;
  clearUndo: () => void;

  // Visits (Been)
  toggleBeenCountry: (code: string) => void;
  addVisitForCountry: (code: string) => void;
  removeAllVisitsForCountry: (code: string) => void;

  // Wishlist
  toggleWishlistCountry: (code: string) => void;
  completeWishlistItem: (tripId: string) => void;
  removeWishlistItem: (tripId: string) => void;

  // Personal Visas
  upsertPersonalVisa: (visa: Omit<PersonalVisa, 'id'> & { id?: string }) => boolean;
  deletePersonalVisa: (id: string) => void;

  // Backup import
  commitRestoredData: (nextData: AppData) => Promise<boolean>;

  // Modals
  setShowSettings: (open: boolean) => void;
  setShowDiceFilters: (open: boolean) => void;
  setShowTravelPassport: (open: boolean) => void;
  openAddVisaModal: (countryCode?: string) => void;
  openEditVisaModal: (visaId: string) => void;
  closeVisaModal: () => void;
}

function hasOwn(obj: Record<string, unknown>, key: string): boolean {
  return Object.prototype.hasOwnProperty.call(obj, key);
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
let homeSpinNonce = 0;
let toastTimer: ReturnType<typeof globalThis.setTimeout> | null = null;
let pendingUndoAction: (() => void) | null = null;
let bootstrapPromise: Promise<void> | null = null;
let passportRequestSeq = 0;
let isRestoringBackup = false;

function getTranslations(prefs: AppPreferences) {
  return TRANSLATIONS[resolveLanguage(prefs.language)];
}

export function __resetStoreInternalsForTests(): void {
  if (toastTimer !== null) {
    globalThis.clearTimeout(toastTimer);
    toastTimer = null;
  }
  flyNonce = 0;
  homeSpinNonce = 0;
  pendingUndoAction = null;
  bootstrapPromise = null;
  passportRequestSeq = 0;
  isRestoringBackup = false;

  useAppStore.setState({
    initialized: false,
    needsPassportSelection: false,
    loadingError: null,
    countries: [],
    countryByCode: {},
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
    homeSpinRequest: null,
    isGlobeSpinning: false,
    detailCardHeight: 0,
    overviewCategoryFilter: null,
    diceFilters: DEFAULT_DICE_FILTERS,
    toast: null,
    categoryByCode: {},
    sourceVisaByCode: {},
    visitedCodeSet: {},
    wishlistCodeSet: {},
    showSettings: false,
    showDiceFilters: false,
    showTravelPassport: false,
    visaModalCountryCode: null,
    editingVisaId: null,
  });
}

export const useAppStore = create<AppStoreState>((set, get) => {
  const persistAppData = (nextData: AppData): Promise<boolean> => {
    return savePersistedAppData(nextData).then((ok) => {
      if (!ok) {
        const t = getTranslations(get().preferences);
        get().showToast(t.storageSaveError);
      }
      return ok;
    });
  };

  const persistPreferences = (nextPrefs: AppPreferences): Promise<boolean> => {
    return savePersistedPreferences(nextPrefs).then((ok) => {
      if (!ok) {
        const t = getTranslations(get().preferences);
        get().showToast(t.storageSaveError);
      }
      return ok;
    });
  };

  const commitDataMutation = (nextData: AppData) => {
    const { countries, defaultVisaByCode } = get();
    const derived = buildDerivedCaches(countries, defaultVisaByCode, nextData);
    set({ data: nextData, ...derived });
    void persistAppData(nextData);
  };

  return {
    initialized: false,
    needsPassportSelection: false,
    loadingError: null,

    countries: [],
    countryByCode: {},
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
    homeSpinRequest: null,
    isGlobeSpinning: false,
    detailCardHeight: 0,
    overviewCategoryFilter: null,
    diceFilters: DEFAULT_DICE_FILTERS,
    toast: null,

    categoryByCode: {},
    sourceVisaByCode: {},
    visitedCodeSet: {},
    wishlistCodeSet: {},

    showSettings: false,
    showDiceFilters: false,
    showTravelPassport: false,
    visaModalCountryCode: null,
    editingVisaId: null,

    bootstrap: () => {
      if (get().initialized && !get().loadingError) {
        return Promise.resolve();
      }
      if (bootstrapPromise) {
        return bootstrapPromise;
      }

      bootstrapPromise = (async () => {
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

          const prefs = savedPrefs
            ? { ...DEFAULT_PREFERENCES, ...savedPrefs }
            : DEFAULT_PREFERENCES;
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
            bundledUpdatedAt: updatedAt,
            defaultVisaByCode,
            data,
            preferences: prefs,
            ...derived,
          });

          void requestPersistentStorage();
        } catch {
          set({
            initialized: true,
            loadingError: getTranslations(get().preferences).initError,
          });
        } finally {
          bootstrapPromise = null;
        }
      })();

      return bootstrapPromise;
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

    setDetailCardHeight: (height) => {
      const safeHeight = Number.isFinite(height) && height > 0 ? Math.round(height) : 0;
      if (get().detailCardHeight !== safeHeight) {
        set({ detailCardHeight: safeHeight });
      }
    },

    selectCountry: (code, options) => {
      const normalized = code ? code.toUpperCase() : null;
      if (!normalized || !hasOwn(get().countryByCode, normalized)) {
        set({ selectedCountryCode: null });
        return;
      }
      const fly = options?.fly ?? false;
      set({
        selectedCountryCode: normalized,
        isGlobeSpinning: false,
        homeSpinRequest: null,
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
      const normalized = code.trim().toUpperCase();
      if (!isSupportedPassportCode(normalized)) {
        return false;
      }

      const reqId = ++passportRequestSeq;
      try {
        const { entries, updatedAt } = await loadDefaultVisas(normalized);
        if (reqId !== passportRequestSeq) {
          return false;
        }

        get().clearUndo();
        const { countries, data, needsPassportSelection } = get();
        const defaultVisaByCode = indexDefaultVisas(entries);
        const nextData: AppData = { ...data, passportCode: normalized };
        const derived = buildDerivedCaches(countries, defaultVisaByCode, nextData);

        set({
          bundledUpdatedAt: updatedAt,
          defaultVisaByCode,
          data: nextData,
          needsPassportSelection: fromOnboarding ? false : needsPassportSelection,
          overviewCategoryFilter: null,
          isGlobeSpinning: false,
          homeSpinRequest: null,
          ...derived,
        });
        void persistAppData(nextData);
        return true;
      } catch {
        if (reqId === passportRequestSeq) {
          const t = getTranslations(get().preferences);
          get().showToast(t.loadErrorRetry);
        }
        return false;
      }
    },

    updatePreferences: (patch) => {
      const next = { ...get().preferences, ...patch };
      set({ preferences: next });
      void persistPreferences(next);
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
        isGlobeSpinning: false,
        homeSpinRequest: null,
        flyToTarget: {
          code,
          durationMs: 1850,
          zoomOffset: -2,
          nonce: ++flyNonce,
        },
      });
      return pick;
    },

    goToPassportCountry: () => {
      const {
        initialized,
        isGlobeSpinning,
        data,
        countryByCode,
        centers,
        sheetDetent,
        desktopDetent,
      } = get();
      const code = data.passportCode.toUpperCase();
      if (
        !initialized ||
        isGlobeSpinning ||
        !hasOwn(countryByCode, code) ||
        !hasOwn(centers, code)
      ) {
        return false;
      }

      set({
        selectedCountryCode: null,
        sheetDetent: sheetDetent === 'high' ? 'medium' : sheetDetent,
        desktopDetent: desktopDetent === 'high' ? 'medium' : desktopDetent,
        isGlobeSpinning: true,
        homeSpinRequest: { code, nonce: ++homeSpinNonce },
      });
      return true;
    },

    completeHomeSpin: (code, nonce) => {
      const { isGlobeSpinning, homeSpinRequest, data, countryByCode } = get();
      if (!isGlobeSpinning) return;
      if (nonce !== undefined && homeSpinRequest?.nonce !== nonce) return;

      const normalized = code.toUpperCase();
      const matchesCurrentPassport = normalized === data.passportCode.toUpperCase();
      const canSelect = matchesCurrentPassport && hasOwn(countryByCode, normalized);
      set({
        isGlobeSpinning: false,
        homeSpinRequest: null,
        ...(canSelect ? { selectedCountryCode: normalized } : {}),
      });
    },

    cancelHomeSpin: () => {
      set({
        isGlobeSpinning: false,
        homeSpinRequest: null,
      });
    },

    showToast: (msg, options) => {
      if (toastTimer !== null) {
        globalThis.clearTimeout(toastTimer);
        toastTimer = null;
      }
      pendingUndoAction = options?.undo ?? null;
      const hasUndo = Boolean(options?.undo);
      const t = getTranslations(get().preferences);
      set({
        toast: {
          message: msg,
          undoLabel: hasUndo ? (options?.undoLabel ?? t.undo) : undefined,
          hasUndo,
        },
      });
      toastTimer = globalThis.setTimeout(
        () => {
          pendingUndoAction = null;
          set({ toast: null });
          toastTimer = null;
        },
        hasUndo ? 5000 : 2600,
      );
    },

    triggerUndo: () => {
      const action = pendingUndoAction;
      get().clearUndo();
      if (action) {
        action();
      }
    },

    clearUndo: () => {
      pendingUndoAction = null;
      if (get().toast?.hasUndo) {
        if (toastTimer !== null) {
          globalThis.clearTimeout(toastTimer);
          toastTimer = null;
        }
        set({ toast: null });
      }
    },

    toggleBeenCountry: (code) => {
      const normalized = code.toUpperCase();
      if (get().visitedCodeSet[normalized]) {
        get().removeAllVisitsForCountry(normalized);
      } else {
        get().addVisitForCountry(normalized);
      }
    },

    addVisitForCountry: (code) => {
      const normalized = code.toUpperCase();
      const { data } = get();
      const newVisit: Visit = {
        id: createUuid(),
        countryCode: normalized,
        startDate: null,
        endDate: null,
        purpose: 'leisure',
        location: null,
        notes: null,
      };
      commitDataMutation({
        ...data,
        visits: [newVisit, ...data.visits],
      });
    },

    removeAllVisitsForCountry: (code) => {
      const normalized = code.toUpperCase();
      const { data } = get();
      const removed = data.visits.filter((v) => v.countryCode.toUpperCase() === normalized);
      if (removed.length === 0) return;

      commitDataMutation({
        ...data,
        visits: data.visits.filter((v) => v.countryCode.toUpperCase() !== normalized),
      });

      const t = getTranslations(get().preferences);
      get().showToast(t.visitsRemoved, {
        undoLabel: t.undo,
        undo: () => {
          const current = get().data;
          const existingIds = new Set(current.visits.map((v) => v.id));
          const toRestore = removed.filter((v) => !existingIds.has(v.id));
          if (toRestore.length === 0) return;
          commitDataMutation({
            ...current,
            visits: [...toRestore, ...current.visits],
          });
        },
      });
    },

    toggleWishlistCountry: (code) => {
      const normalized = code.toUpperCase();
      const { data, wishlistCodeSet } = get();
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
      commitDataMutation({ ...data, wishlist: nextWishlist });
    },

    completeWishlistItem: (tripId) => {
      const { data } = get();
      const target = data.wishlist.find((w) => w.id === tripId);
      if (!target) return;

      const completedVisit: Visit = {
        id: target.id,
        countryCode: target.countryCode.toUpperCase(),
        startDate: target.durationMode === 'dates' ? (target.startDate ?? null) : null,
        endDate: target.durationMode === 'dates' ? (target.endDate ?? null) : null,
        purpose: target.purpose,
        location: target.location ?? null,
        notes: target.notes ?? null,
      };

      commitDataMutation({
        ...data,
        visits: [completedVisit, ...data.visits.filter((v) => v.id !== target.id)],
        wishlist: data.wishlist.filter((w) => w.id !== tripId),
      });
    },

    removeWishlistItem: (tripId) => {
      const { data } = get();
      const idx = data.wishlist.findIndex((w) => w.id === tripId);
      if (idx === -1) return;
      const removed = data.wishlist[idx];

      commitDataMutation({
        ...data,
        wishlist: data.wishlist.filter((w) => w.id !== tripId),
      });

      const t = getTranslations(get().preferences);
      get().showToast(t.wishlistRemoved, {
        undoLabel: t.undo,
        undo: () => {
          const current = get().data;
          const alreadyExists =
            current.wishlist.some((w) => w.id === removed.id) ||
            current.visits.some((v) => v.id === removed.id);
          if (alreadyExists) return;
          const next = [...current.wishlist];
          next.splice(Math.min(idx, next.length), 0, removed);
          commitDataMutation({ ...current, wishlist: next });
        },
      });
    },

    upsertPersonalVisa: (input) => {
      const { countries, defaultVisaByCode, data } = get();
      const countryCode = input.countryCode.trim().toUpperCase();
      if (!/^[A-Z]{3}$/.test(countryCode) || !isValidYmd(input.expiryDate)) {
        const t = getTranslations(get().preferences);
        get().showToast(t.invalidExpiryDate);
        return false;
      }

      const id = input.id ?? createUuid();
      const effectiveDate =
        input.effectiveDate &&
        isValidYmd(input.effectiveDate) &&
        input.effectiveDate <= input.expiryDate
          ? input.effectiveDate
          : null;
      const coverage =
        input.coverage === 'schengen_area' && SCHENGEN_COUNTRY_CODES.has(countryCode)
          ? 'schengen_area'
          : 'issuing_country';
      const trimmedNotes = input.notes ? input.notes.trim().slice(0, MAX_TEXT_LENGTH) : '';

      const visa: PersonalVisa = {
        ...input,
        id,
        countryCode,
        visaType: input.visaType.trim().slice(0, MAX_TEXT_LENGTH),
        duration: input.duration.trim().slice(0, MAX_TEXT_LENGTH),
        expiryDate: input.expiryDate,
        effectiveDate,
        notes: trimmedNotes.length > 0 ? trimmedNotes : null,
        coverage,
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
      void persistAppData(nextData);
      return true;
    },

    deletePersonalVisa: (id) => {
      const { data } = get();
      const idx = data.personalVisas.findIndex((v) => v.id === id);
      if (idx === -1) return;
      const removed = data.personalVisas[idx];

      commitDataMutation({
        ...data,
        personalVisas: data.personalVisas.filter((v) => v.id !== id),
      });

      const t = getTranslations(get().preferences);
      get().showToast(t.visaDeleted, {
        undoLabel: t.undo,
        undo: () => {
          const current = get().data;
          if (current.personalVisas.some((v) => v.id === removed.id)) return;
          const next = [...current.personalVisas];
          next.splice(Math.min(idx, next.length), 0, removed);
          commitDataMutation({ ...current, personalVisas: next });
        },
      });
    },

    commitRestoredData: async (nextData) => {
      if (isRestoringBackup) return false;
      const passportCode = nextData.passportCode.trim().toUpperCase();
      if (!isSupportedPassportCode(passportCode)) {
        const t = getTranslations(get().preferences);
        get().showToast(t.unsupportedPassportError);
        return false;
      }

      isRestoringBackup = true;
      const reqId = ++passportRequestSeq;
      try {
        const { entries, updatedAt } = await loadDefaultVisas(passportCode);
        if (reqId !== passportRequestSeq) {
          return false;
        }
        get().clearUndo();
        const { countries } = get();
        const defaultVisaByCode = indexDefaultVisas(entries);
        const normalized: AppData = { ...nextData, passportCode };
        const derived = buildDerivedCaches(countries, defaultVisaByCode, normalized);
        set({
          bundledUpdatedAt: updatedAt,
          defaultVisaByCode,
          data: normalized,
          needsPassportSelection: false,
          selectedCountryCode: null,
          overviewCategoryFilter: null,
          isGlobeSpinning: false,
          homeSpinRequest: null,
          ...derived,
        });
        const saved = await persistAppData(normalized);
        return saved;
      } catch {
        const t = getTranslations(get().preferences);
        get().showToast(t.loadErrorRetry);
        return false;
      } finally {
        isRestoringBackup = false;
      }
    },

    setShowSettings: (open) => set({ showSettings: open }),
    setShowDiceFilters: (open) => set({ showDiceFilters: open }),
    setShowTravelPassport: (open) => set({ showTravelPassport: open }),
    openAddVisaModal: (countryCode = '') =>
      set({ visaModalCountryCode: countryCode.toUpperCase(), editingVisaId: null }),
    openEditVisaModal: (visaId) =>
      set({ editingVisaId: visaId, visaModalCountryCode: '' }),
    closeVisaModal: () =>
      set({ visaModalCountryCode: null, editingVisaId: null }),
  };
});
