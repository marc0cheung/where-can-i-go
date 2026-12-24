import { useMemo, useState } from 'react';
import { Check, Search, X } from 'lucide-react';
import { ALL_CONTINENTS, getContinentOf } from '../domain/continents';
import {
  VISA_CATEGORY_COLORS,
  VISA_CATEGORY_ORDER,
  type Continent,
  type VisaCategory,
} from '../domain/types';
import { useAppStore } from '../store/useAppStore';
import { useI18n } from '../i18n/useI18n';

type VisitedFilter = 'all' | 'been' | 'not_yet';

export function OverviewTab() {
  const { t, countryName } = useI18n();
  const countries = useAppStore((s) => s.countries);
  const categoryByCode = useAppStore((s) => s.categoryByCode);
  const defaultVisaByCode = useAppStore((s) => s.defaultVisaByCode);
  const visitedCodeSet = useAppStore((s) => s.visitedCodeSet);
  const selectedCountryCode = useAppStore((s) => s.selectedCountryCode);
  const categoryFilter = useAppStore((s) => s.overviewCategoryFilter);
  const setCategoryFilter = useAppStore((s) => s.setOverviewCategoryFilter);
  const selectCountry = useAppStore((s) => s.selectCountry);
  const resolvedDark = useAppStore((s) => s.resolvedDark);

  const [query, setQuery] = useState('');
  const [continentFilter, setContinentFilter] = useState<Continent | null>(null);
  const [visitedFilter, setVisitedFilter] = useState<VisitedFilter>('all');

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
    return map;
  }, [countries, categoryByCode]);

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    return countries
      .filter((c) => {
        const code = c.code.toUpperCase();
        const cat = categoryByCode[code] ?? 'visa_required';
        if (categoryFilter && cat !== categoryFilter) return false;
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
      .sort((a, b) => countryName(a).localeCompare(countryName(b)));
  }, [
    countries,
    categoryByCode,
    categoryFilter,
    continentFilter,
    visitedFilter,
    visitedCodeSet,
    query,
    countryName,
  ]);

  const hasFilters =
    Boolean(query.trim()) ||
    categoryFilter !== null ||
    continentFilter !== null ||
    visitedFilter !== 'all';

  return (
    <div className="space-y-3">
      {/* Stat cards strip */}
      <div className="no-scrollbar -mx-1 flex gap-2 overflow-x-auto px-1 pb-0.5">
        {VISA_CATEGORY_ORDER.map((cat) => {
          const active = categoryFilter === cat;
          const color = resolvedDark
            ? VISA_CATEGORY_COLORS[cat].dark
            : VISA_CATEGORY_COLORS[cat].light;
          const borderColor =
            cat === 'visa_required' && !resolvedDark ? '#94a3b8' : color;
          return (
            <button
              key={cat}
              type="button"
              onClick={() => setCategoryFilter(active ? null : cat)}
              className={`flex min-w-[92px] shrink-0 flex-col items-start rounded-2xl border px-3 py-2.5 text-left transition active:scale-[0.97] ${
                active
                  ? 'shadow-sm ring-1 ring-current'
                  : 'bg-[var(--wcig-card)] hover:bg-[var(--wcig-card-hover)]'
              }`}
              style={{
                borderColor: active ? borderColor : 'transparent',
                backgroundColor: active ? `${borderColor}22` : undefined,
              }}
            >
              <span className="text-2xl font-bold leading-none tabular-nums text-[var(--wcig-text)]">
                {counts[cat]}
              </span>
              <span className="mt-1.5 flex items-center gap-1.5 text-[10px] font-semibold tracking-wide text-[var(--wcig-text-secondary)] uppercase">
                <span
                  className="h-2 w-2 shrink-0 rounded-full"
                  style={{ backgroundColor: borderColor }}
                />
                <span className="whitespace-nowrap">{t.categoryLabels[cat]}</span>
              </span>
            </button>
          );
        })}
      </div>

      {/* Search input */}
      <div className="relative">
        <Search className="pointer-events-none absolute top-1/2 left-3 h-4 w-4 -translate-y-1/2 text-[var(--wcig-text-secondary)]" />
        <input
          type="text"
          value={query}
          onChange={(e) => setQuery(e.target.value)}
          placeholder={t.searchPlaceholder}
          className="w-full rounded-2xl bg-[var(--wcig-card)] py-2.5 pr-9 pl-9 text-sm text-[var(--wcig-text)] placeholder:text-[var(--wcig-text-secondary)] focus:ring-2 focus:ring-[#296B6B]/50 focus:outline-none"
        />
        {query && (
          <button
            type="button"
            onClick={() => setQuery('')}
            aria-label="Clear search"
            className="absolute top-1/2 right-2.5 flex h-5 w-5 -translate-y-1/2 items-center justify-center rounded-full bg-[var(--wcig-text-secondary)]/20 text-[var(--wcig-text-secondary)]"
          >
            <X className="h-3 w-3" />
          </button>
        )}
      </div>

      {/* Filter pills */}
      <div className="no-scrollbar -mx-1 flex items-center gap-1.5 overflow-x-auto px-1">
        {(['all', 'been', 'not_yet'] as VisitedFilter[]).map((vf) => {
          const active = visitedFilter === vf;
          const label = vf === 'all' ? t.all : vf === 'been' ? t.been : t.notYet;
          return (
            <button
              key={vf}
              type="button"
              onClick={() => setVisitedFilter(vf)}
              className={`shrink-0 rounded-full px-3 py-1 text-xs font-medium transition ${
                active
                  ? 'bg-[#296B6B] text-white'
                  : 'bg-[var(--wcig-card)] text-[var(--wcig-text-secondary)] hover:bg-[var(--wcig-card-hover)]'
              }`}
            >
              {label}
            </button>
          );
        })}

        <div className="h-4 w-px shrink-0 bg-[var(--wcig-border)]" />

        {ALL_CONTINENTS.map((continent) => {
          const active = continentFilter === continent;
          return (
            <button
              key={continent}
              type="button"
              onClick={() => setContinentFilter(active ? null : continent)}
              className={`shrink-0 rounded-full px-3 py-1 text-xs font-medium transition ${
                active
                  ? 'bg-[#296B6B] text-white'
                  : 'bg-[var(--wcig-card)] text-[var(--wcig-text-secondary)] hover:bg-[var(--wcig-card-hover)]'
              }`}
            >
              {t.continents[continent]}
            </button>
          );
        })}
      </div>

      {/* Country list */}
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
              className="mt-3 rounded-full bg-[#296B6B] px-4 py-1.5 text-xs font-semibold text-white"
            >
              {t.clearFilters}
            </button>
          )}
        </div>
      ) : (
        <div className="space-y-1.5">
          {filtered.map((country) => {
            const code = country.code.toUpperCase();
            const cat = categoryByCode[code] ?? 'visa_required';
            const entry = defaultVisaByCode[code];
            const isBeen = Boolean(visitedCodeSet[code]);
            const isSelected = selectedCountryCode === code;
            const dotColor =
              cat === 'visa_required' && !resolvedDark
                ? '#94a3b8'
                : resolvedDark
                  ? VISA_CATEGORY_COLORS[cat].dark
                  : VISA_CATEGORY_COLORS[cat].light;

            return (
              <button
                key={code}
                type="button"
                onClick={() => selectCountry(code, { fly: true, durationMs: 900 })}
                className={`flex w-full items-center gap-3 rounded-2xl px-3 py-2.5 text-left transition active:scale-[0.99] ${
                  isSelected
                    ? 'bg-[#296B6B]/14 ring-1 ring-[#296B6B]/40 dark:bg-[#296B6B]/28'
                    : 'bg-[var(--wcig-card)] hover:bg-[var(--wcig-card-hover)]'
                }`}
              >
                <span className="w-7 shrink-0 text-center text-2xl leading-none">
                  {country.flag}
                </span>

                <div className="min-w-0 flex-1">
                  <div className="flex items-center gap-1.5">
                    <span className="truncate text-sm font-semibold text-[var(--wcig-text)]">
                      {countryName(country)}
                    </span>
                    {isBeen && (
                      <span className="flex h-4 w-4 shrink-0 items-center justify-center rounded-full bg-amber-500 text-white">
                        <Check className="h-2.5 w-2.5 stroke-[3]" />
                      </span>
                    )}
                  </div>
                  <div className="mt-0.5 flex items-center gap-1.5 text-xs text-[var(--wcig-text-secondary)]">
                    <span
                      className="h-2 w-2 shrink-0 rounded-full"
                      style={{ backgroundColor: dotColor }}
                    />
                    <span className="truncate">
                      {t.categoryLabels[cat]}
                      {entry?.duration ? ` · ${entry.duration}` : ''}
                    </span>
                  </div>
                </div>
              </button>
            );
          })}
        </div>
      )}
    </div>
  );
}
