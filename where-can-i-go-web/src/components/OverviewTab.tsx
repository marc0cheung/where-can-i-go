import { useEffect, useMemo, useRef, useState } from 'react';
import {
  Check,
  ChevronDown,
  FileText,
  Globe,
  MapPin,
  Search,
  X,
} from 'lucide-react';
import { ALL_CONTINENTS, getContinentOf } from '../domain/continents';
import {
  VISA_CATEGORY_COLORS,
  VISA_CATEGORY_ORDER,
  type Continent,
  type OverviewCategoryFilter,
  type VisaCategory,
} from '../domain/types';
import { useAppStore } from '../store/useAppStore';
import { useI18n } from '../i18n/useI18n';
import { useAnimatedPresence } from '../hooks/useAnimatedPresence';
import { useIsDesktop } from '../hooks/useIsDesktop';
import { NativeAppCallout } from './NativeAppCallout';

type VisitedFilter = 'all' | 'been' | 'not_yet';
type OpenMenu = 'entry' | 'continent' | 'visited' | null;

export function OverviewTab() {
  const { t, lang, countryName } = useI18n();
  const countries = useAppStore((s) => s.countries);
  const categoryByCode = useAppStore((s) => s.categoryByCode);
  const defaultVisaByCode = useAppStore((s) => s.defaultVisaByCode);
  const sourceVisaByCode = useAppStore((s) => s.sourceVisaByCode);
  const visitedCodeSet = useAppStore((s) => s.visitedCodeSet);
  const selectedCountryCode = useAppStore((s) => s.selectedCountryCode);
  const categoryFilter = useAppStore((s) => s.overviewCategoryFilter);
  const setCategoryFilter = useAppStore((s) => s.setOverviewCategoryFilter);
  const selectCountry = useAppStore((s) => s.selectCountry);
  const sheetDetent = useAppStore((s) => s.sheetDetent);
  const setSheetDetent = useAppStore((s) => s.setSheetDetent);
  const desktopDetent = useAppStore((s) => s.desktopDetent);
  const setDesktopDetent = useAppStore((s) => s.setDesktopDetent);
  const bundledUpdatedAt = useAppStore((s) => s.bundledUpdatedAt);
  const resolvedDark = useAppStore((s) => s.resolvedDark);

  const [query, setQuery] = useState('');
  const [continentFilter, setContinentFilter] = useState<Continent | null>(null);
  const [visitedFilter, setVisitedFilter] = useState<VisitedFilter>('all');
  const [openMenu, setOpenMenu] = useState<OpenMenu>(null);
  const [lastMenu, setLastMenu] = useState<OpenMenu>(null);
  const menuPresence = useAnimatedPresence(openMenu !== null, 200);
  useEffect(() => {
    if (openMenu) setLastMenu(openMenu);
  }, [openMenu]);
  const isDesktop = useIsDesktop();

  const filterBarRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    if (!openMenu) return;
    const onPointerDown = (e: PointerEvent) => {
      if (filterBarRef.current && !filterBarRef.current.contains(e.target as Node)) {
        setOpenMenu(null);
      }
    };
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.isComposing || e.keyCode === 229) return;
      if (e.key === 'Escape') setOpenMenu(null);
    };
    window.addEventListener('pointerdown', onPointerDown);
    window.addEventListener('keydown', onKeyDown);
    return () => {
      window.removeEventListener('pointerdown', onPointerDown);
      window.removeEventListener('keydown', onKeyDown);
    };
  }, [openMenu]);

  const counts = useMemo(() => {
    const map: Record<VisaCategory, number> = {
      visa_free: 0,
      visa_on_arrival: 0,
      eta: 0,
      my_visa: 0,
      visa_required: 0,
    };
    for (const c of countries) {
      const cat = categoryByCode[c.code.toUpperCase()] ?? 'visa_required';
      map[cat] += 1;
    }
    const totalAccessible =
      map.visa_free + map.visa_on_arrival + map.eta + map.my_visa;
    return { ...map, totalAccessible };
  }, [countries, categoryByCode]);

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    return countries
      .filter((c) => {
        const code = c.code.toUpperCase();
        const cat = categoryByCode[code] ?? 'visa_required';
        if (categoryFilter === 'accessible') {
          if (cat === 'visa_required') return false;
        } else if (categoryFilter && cat !== categoryFilter) {
          return false;
        }
        if (continentFilter && getContinentOf(code) !== continentFilter) return false;
        const isBeen = Boolean(visitedCodeSet[code]);
        if (visitedFilter === 'been' && !isBeen) return false;
        if (visitedFilter === 'not_yet' && isBeen) return false;
        if (q) {
          const loc = countryName(c).toLowerCase();
          const eng = c.name.toLowerCase();
          if (!loc.includes(q) && !eng.includes(q) && !code.toLowerCase().includes(q)) {
            return false;
          }
        }
        return true;
      })
      .sort((a, b) => countryName(a).localeCompare(countryName(b), lang));
  }, [
    countries,
    categoryByCode,
    categoryFilter,
    continentFilter,
    visitedFilter,
    visitedCodeSet,
    query,
    countryName,
    lang,
  ]);

  const hasFilters =
    Boolean(query.trim()) ||
    categoryFilter !== null ||
    continentFilter !== null ||
    visitedFilter !== 'all';

  const useCompactStrip =
    (!isDesktop && sheetDetent === 'medium') ||
    (isDesktop && desktopDetent === 'medium');

  const statBorderColor = (cat: OverviewCategoryFilter) => {
    if (cat === 'accessible') return resolvedDark ? '#FFFFFF' : '#111111';
    if (!cat || cat === 'visa_required') return resolvedDark ? '#636366' : '#AEAEB2';
    return VISA_CATEGORY_COLORS[cat].light;
  };

  const statTintBg = (cat: OverviewCategoryFilter, active: boolean) => {
    const color = statBorderColor(cat);
    if (active) return `${color}22`;
    if (cat === 'accessible') {
      return resolvedDark ? 'rgba(255,255,255,0.06)' : 'rgba(0,0,0,0.035)';
    }
    return `${color}0D`;
  };

  const statCards: Array<{
    id: OverviewCategoryFilter;
    value: number;
    label: string;
    row: 1 | 2;
  }> = [
    { id: 'visa_free', value: counts.visa_free, label: t.catVisaFree, row: 1 },
    { id: 'visa_on_arrival', value: counts.visa_on_arrival, label: t.catVOA, row: 1 },
    { id: 'eta', value: counts.eta, label: t.catETA, row: 1 },
    { id: 'my_visa', value: counts.my_visa, label: t.catMyVisa, row: 2 },
    { id: 'accessible', value: counts.totalAccessible, label: t.totalAccessible, row: 2 },
  ];

  const renderStatCard = (card: (typeof statCards)[number], compact = false) => {
    const active = categoryFilter === card.id;
    const borderColor = statBorderColor(card.id);
    return (
      <button
        key={card.id}
        type="button"
        aria-pressed={active}
        onClick={() => setCategoryFilter(active ? null : card.id)}
        className={`relative flex flex-col items-center justify-center rounded-[18px] px-2 py-2 text-center transition focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)] active:scale-[0.97] ${
          active ? 'border-[2px]' : 'border-[1.5px]'
        } ${compact ? 'min-h-[92px] min-w-[144px] shrink-0' : 'min-h-[86px] w-full'}`}
        style={{
          borderColor,
          backgroundColor: statTintBg(card.id, active),
        }}
      >
        {active && (
          <svg
            aria-hidden="true"
            viewBox="0 0 20 20"
            className="absolute top-1.5 right-1.5 h-4 w-4"
            style={{ color: borderColor }}
          >
            <circle cx="10" cy="10" r="9" fill="currentColor" />
            <path
              d="M6.2 10.2l2.5 2.5 5.1-5.4"
              fill="none"
              stroke={resolvedDark ? '#1C1C1E' : '#FFFFFF'}
              strokeWidth="2.1"
              strokeLinecap="round"
              strokeLinejoin="round"
            />
          </svg>
        )}
        <span className="text-[30px] font-bold leading-none tabular-nums text-[var(--wcig-text)]">
          {card.value}
        </span>
        <span className="mt-1.5 text-[10.5px] font-semibold tracking-wide text-[var(--wcig-text-secondary)] uppercase leading-tight">
          {card.label}
        </span>
      </button>
    );
  };

  const toggleMenu = (menu: Exclude<OpenMenu, null>) => {
    const next = openMenu === menu ? null : menu;
    setOpenMenu(next);
    if (next !== null) {
      if (!isDesktop && sheetDetent === 'medium') setSheetDetent('high');
      if (isDesktop && desktopDetent === 'medium') setDesktopDetent('high');
    }
  };

  const entryLabel =
    categoryFilter === 'accessible'
      ? t.totalAccessible
      : categoryFilter
        ? t.categoryLabels[categoryFilter]
        : t.entryFilter;

  const continentLabel = continentFilter
    ? t.continents[continentFilter]
    : t.continentFilter;

  const visitedLabel =
    visitedFilter === 'been'
      ? t.been
      : visitedFilter === 'not_yet'
        ? t.notYet
        : t.visitedFilter;

  return (
    <div className="space-y-3.5">
      {/* Stat Cards: horizontal preview strip on mobile medium detent, 3+2 grid when expanded / desktop */}
      {useCompactStrip ? (
        <div className="no-scrollbar -mx-1 flex gap-2.5 overflow-x-auto px-1 py-1">
          {statCards.map((card) => renderStatCard(card, true))}
        </div>
      ) : (
        <div className="space-y-2.5">
          <div className="grid grid-cols-3 gap-2.5">
            {statCards
              .filter((c) => c.row === 1)
              .map((card) => renderStatCard(card))}
          </div>
          <div className="grid grid-cols-2 gap-2.5">
            {statCards
              .filter((c) => c.row === 2)
              .map((card) => renderStatCard(card))}
          </div>
        </div>
      )}

      {/* Search bar (iOS rounded capsule fill) */}
      <div className="relative">
        <Search className="pointer-events-none absolute top-1/2 left-3.5 h-4 w-4 -translate-y-1/2 text-[var(--wcig-text-secondary)]" />
        <input
          type="text"
          value={query}
          onChange={(e) => setQuery(e.target.value)}
          onFocus={() => {
            if (!isDesktop && sheetDetent === 'medium') setSheetDetent('high');
            if (isDesktop && desktopDetent === 'medium') setDesktopDetent('high');
          }}
          placeholder={t.searchPlaceholder}
          className="h-11 w-full rounded-2xl bg-[var(--wcig-card)] pr-10 pl-10 text-[15px] text-[var(--wcig-text)] placeholder:text-[var(--wcig-text-secondary)] focus:ring-2 focus:ring-[var(--wcig-ios-blue)]/35 focus:outline-none"
        />
        {query && (
          <button
            type="button"
            onClick={() => setQuery('')}
            aria-label={t.clearSearch}
            className="absolute top-1/2 right-1 flex h-9 w-9 -translate-y-1/2 items-center justify-center rounded-full focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)]"
          >
            <span className="flex h-5 w-5 items-center justify-center rounded-full bg-[var(--wcig-text-secondary)]/25 text-[var(--wcig-text-secondary)]">
              <X className="h-3 w-3" />
            </span>
          </button>
        )}
      </div>

      {/* 3 iOS Dropdown Filter Controls (matching assets/Overview.png) */}
      <div ref={filterBarRef} className="relative grid grid-cols-3 gap-1">
        <button
          type="button"
          aria-expanded={openMenu === 'entry'}
          aria-haspopup="menu"
          onClick={() => toggleMenu('entry')}
          className={`inline-flex items-center justify-center gap-1 rounded-xl px-1.5 py-2 text-[13px] font-medium transition focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)] active:opacity-70 ${
            categoryFilter ? 'text-[var(--wcig-ios-blue)]' : 'text-[var(--wcig-text)]'
          }`}
        >
          <FileText className="h-3.5 w-3.5 shrink-0" />
          <span className="truncate">{entryLabel}</span>
          <ChevronDown
            className={`h-3.5 w-3.5 shrink-0 opacity-60 transition-transform duration-200 ${
              openMenu === 'entry' ? 'rotate-180' : ''
            }`}
          />
        </button>

        <button
          type="button"
          aria-expanded={openMenu === 'continent'}
          aria-haspopup="menu"
          onClick={() => toggleMenu('continent')}
          className={`inline-flex items-center justify-center gap-1 rounded-xl px-1.5 py-2 text-[13px] font-medium transition focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)] active:opacity-70 ${
            continentFilter ? 'text-[var(--wcig-ios-blue)]' : 'text-[var(--wcig-text)]'
          }`}
        >
          <Globe className="h-3.5 w-3.5 shrink-0" />
          <span className="truncate">{continentLabel}</span>
          <ChevronDown
            className={`h-3.5 w-3.5 shrink-0 opacity-60 transition-transform duration-200 ${
              openMenu === 'continent' ? 'rotate-180' : ''
            }`}
          />
        </button>

        <button
          type="button"
          aria-expanded={openMenu === 'visited'}
          aria-haspopup="menu"
          onClick={() => toggleMenu('visited')}
          className={`inline-flex items-center justify-center gap-1 rounded-xl px-1.5 py-2 text-[13px] font-medium transition focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)] active:opacity-70 ${
            visitedFilter !== 'all'
              ? 'text-[var(--wcig-ios-blue)]'
              : 'text-[var(--wcig-text)]'
          }`}
        >
          <MapPin className="h-3.5 w-3.5 shrink-0" />
          <span className="truncate">{visitedLabel}</span>
          <ChevronDown
            className={`h-3.5 w-3.5 shrink-0 opacity-60 transition-transform duration-200 ${
              openMenu === 'visited' ? 'rotate-180' : ''
            }`}
          />
        </button>

        {/* Entry dropdown menu */}
        {menuPresence.mounted && (openMenu ?? lastMenu) === 'entry' && (
          <div
            role="menu"
            className={`ios-liquid-glass absolute top-11 left-0 z-30 w-56 origin-top-left overflow-hidden rounded-2xl p-1.5 shadow-2xl transition-[opacity,transform] duration-200 ease-[cubic-bezier(0.32,0.72,0,1)] ${
              menuPresence.visible
                ? 'translate-y-0 scale-100 opacity-100'
                : 'pointer-events-none -translate-y-1.5 scale-95 opacity-0'
            }`}
          >
            <button
              type="button"
              onClick={() => {
                setCategoryFilter(null);
                setOpenMenu(null);
              }}
              className="flex w-full items-center justify-between rounded-xl px-3 py-2 text-left text-sm text-[var(--wcig-text)] hover:bg-[var(--wcig-card)]"
            >
              <span>{t.all}</span>
              {categoryFilter === null && (
                <Check className="h-4 w-4 text-[var(--wcig-ios-blue)]" />
              )}
            </button>
            <button
              type="button"
              onClick={() => {
                setCategoryFilter('accessible');
                setOpenMenu(null);
              }}
              className="flex w-full items-center justify-between rounded-xl px-3 py-2 text-left text-sm text-[var(--wcig-text)] hover:bg-[var(--wcig-card)]"
            >
              <span>{t.totalAccessible}</span>
              {categoryFilter === 'accessible' && (
                <Check className="h-4 w-4 text-[var(--wcig-ios-blue)]" />
              )}
            </button>
            <div className="my-1 h-px bg-[var(--wcig-border)]" />
            {VISA_CATEGORY_ORDER.map((cat) => (
              <button
                key={cat}
                type="button"
                onClick={() => {
                  setCategoryFilter(cat);
                  setOpenMenu(null);
                }}
                className="flex w-full items-center justify-between rounded-xl px-3 py-2 text-left text-sm text-[var(--wcig-text)] hover:bg-[var(--wcig-card)]"
              >
                <span className="flex items-center gap-2">
                  <span
                    className="h-2.5 w-2.5 rounded-full"
                    style={{
                      backgroundColor:
                        cat === 'visa_required'
                          ? resolvedDark
                            ? '#636366'
                            : '#C7C7CC'
                          : VISA_CATEGORY_COLORS[cat].light,
                    }}
                  />
                  {t.categoryLabels[cat]}
                </span>
                {categoryFilter === cat && (
                  <Check className="h-4 w-4 text-[var(--wcig-ios-blue)]" />
                )}
              </button>
            ))}
          </div>
        )}

        {/* Continent dropdown menu */}
        {menuPresence.mounted && (openMenu ?? lastMenu) === 'continent' && (
          <div
            role="menu"
            className={`ios-liquid-glass absolute top-11 left-1/2 z-30 w-48 origin-top -translate-x-1/2 overflow-hidden rounded-2xl p-1.5 shadow-2xl transition-[opacity,transform] duration-200 ease-[cubic-bezier(0.32,0.72,0,1)] ${
              menuPresence.visible
                ? 'translate-y-0 scale-100 opacity-100'
                : 'pointer-events-none -translate-y-1.5 scale-95 opacity-0'
            }`}
          >
            <button
              type="button"
              onClick={() => {
                setContinentFilter(null);
                setOpenMenu(null);
              }}
              className="flex w-full items-center justify-between rounded-xl px-3 py-2 text-left text-sm text-[var(--wcig-text)] hover:bg-[var(--wcig-card)]"
            >
              <span>{t.allContinents}</span>
              {continentFilter === null && (
                <Check className="h-4 w-4 text-[var(--wcig-ios-blue)]" />
              )}
            </button>
            <div className="my-1 h-px bg-[var(--wcig-border)]" />
            {ALL_CONTINENTS.map((continent) => (
              <button
                key={continent}
                type="button"
                onClick={() => {
                  setContinentFilter(continent);
                  setOpenMenu(null);
                }}
                className="flex w-full items-center justify-between rounded-xl px-3 py-2 text-left text-sm text-[var(--wcig-text)] hover:bg-[var(--wcig-card)]"
              >
                <span>{t.continents[continent]}</span>
                {continentFilter === continent && (
                  <Check className="h-4 w-4 text-[var(--wcig-ios-blue)]" />
                )}
              </button>
            ))}
          </div>
        )}

        {/* Visited dropdown menu */}
        {menuPresence.mounted && (openMenu ?? lastMenu) === 'visited' && (
          <div
            role="menu"
            className={`ios-liquid-glass absolute top-11 right-0 z-30 w-44 origin-top-right overflow-hidden rounded-2xl p-1.5 shadow-2xl transition-[opacity,transform] duration-200 ease-[cubic-bezier(0.32,0.72,0,1)] ${
              menuPresence.visible
                ? 'translate-y-0 scale-100 opacity-100'
                : 'pointer-events-none -translate-y-1.5 scale-95 opacity-0'
            }`}
          >
            {(['all', 'been', 'not_yet'] as VisitedFilter[]).map((vf) => (
              <button
                key={vf}
                type="button"
                onClick={() => {
                  setVisitedFilter(vf);
                  setOpenMenu(null);
                }}
                className="flex w-full items-center justify-between rounded-xl px-3 py-2 text-left text-sm text-[var(--wcig-text)] hover:bg-[var(--wcig-card)]"
              >
                <span>{vf === 'all' ? t.all : vf === 'been' ? t.been : t.notYet}</span>
                {visitedFilter === vf && (
                  <Check className="h-4 w-4 text-[var(--wcig-ios-blue)]" />
                )}
              </button>
            ))}
          </div>
        )}
      </div>

      {/* Filtered count helper */}
      {hasFilters && (
        <div className="flex items-center justify-between px-1 text-xs text-[var(--wcig-text-secondary)]">
          <span>
            {t.countriesHeading}: {filtered.length}
          </span>
          <button
            type="button"
            onClick={() => {
              setQuery('');
              setCategoryFilter(null);
              setContinentFilter(null);
              setVisitedFilter('all');
            }}
            className="font-semibold text-[var(--wcig-ios-blue)]"
          >
            {t.clearFilters}
          </button>
        </div>
      )}

      {/* Country list rows (matching assets/Overview.png) */}
      {filtered.length === 0 ? (
        <div className="rounded-2xl bg-[var(--wcig-card)] px-4 py-8 text-center">
          <p className="text-sm text-[var(--wcig-text-secondary)]">
            {t.noMatchingCountries}
          </p>
          {hasFilters && (
            <button
              type="button"
              onClick={() => {
                setQuery('');
                setCategoryFilter(null);
                setContinentFilter(null);
                setVisitedFilter('all');
              }}
              className="mt-3 rounded-full bg-[var(--wcig-ios-blue)] px-4 py-1.5 text-xs font-semibold text-white"
            >
              {t.clearFilters}
            </button>
          )}
        </div>
      ) : (
        <div className="space-y-2">
          {filtered.map((country) => {
            const code = country.code.toUpperCase();
            const cat = categoryByCode[code] ?? 'visa_required';
            const entry = defaultVisaByCode[code];
            const sourceVisa = sourceVisaByCode[code];
            const durationText =
              cat === 'my_visa'
                ? sourceVisa?.duration || entry?.duration
                : entry?.duration;
            const isBeen = Boolean(visitedCodeSet[code]);
            const isSelected = selectedCountryCode === code;
            const dotColor =
              cat === 'visa_required'
                ? resolvedDark
                  ? '#636366'
                  : '#D1D1D6'
                : VISA_CATEGORY_COLORS[cat].light;

            return (
              <button
                key={code}
                type="button"
                onClick={() => {
                  selectCountry(code, { fly: true, durationMs: 900 });
                  if (!isDesktop && sheetDetent === 'high') setSheetDetent('medium');
                }}
                className={`flex w-full items-center gap-3 rounded-2xl px-3.5 py-3 text-left transition active:scale-[0.99] ${
                  isSelected
                    ? 'bg-[var(--wcig-card-hover)] ring-1 ring-[var(--wcig-ios-blue)]/40'
                    : 'bg-[var(--wcig-card)] hover:bg-[var(--wcig-card-hover)]'
                }`}
              >
                <span className="w-7 shrink-0 text-center text-[24px] leading-none">
                  {country.flag}
                </span>

                <div className="min-w-0 flex-1">
                  <div className="flex items-center gap-1.5">
                    <span className="truncate text-[15px] font-semibold text-[var(--wcig-text)]">
                      {countryName(country)}
                    </span>
                    {isBeen && (
                      <span className="flex h-4 w-4 shrink-0 items-center justify-center rounded-full bg-amber-500 text-white">
                        <Check className="h-2.5 w-2.5 stroke-[3]" />
                      </span>
                    )}
                  </div>
                  <div className="mt-0.5 truncate text-[12.5px] text-[var(--wcig-text-secondary)]">
                    {t.categoryLabels[cat]}
                    {durationText ? ` – ${durationText}` : ''}
                  </div>
                </div>

                {/* Right-side category status dot (exact iOS Overview.png match) */}
                <span
                  className="mr-0.5 h-2.5 w-2.5 shrink-0 rounded-full"
                  style={{ backgroundColor: dotColor }}
                />
              </button>
            );
          })}
        </div>
      )}

      <NativeAppCallout text={t.nativeOverviewNote} />

      {/* Subtle footer matching iOS BundledPolicyUpdatedNote */}
      {bundledUpdatedAt && (
        <div className="pt-2 pb-2 text-center">
          <p className="text-[11px] text-[var(--wcig-text-secondary)]">
            {t.dataUpdated.replace('{date}', bundledUpdatedAt)}
          </p>
        </div>
      )}
    </div>
  );
}
