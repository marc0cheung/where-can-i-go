import { useMemo, useState } from 'react';
import {
  Check,
  CheckCircle2,
  ChevronRight,
  Plus,
  Trash2,
} from 'lucide-react';
import { getContinentOf } from '../domain/continents';
import { computeTravelStats, computeWishlistPlannedDays } from '../domain/travelStats';
import { TRAVEL_CARD_GRADIENT, type Continent } from '../domain/types';
import { useAppStore } from '../store/useAppStore';
import { useI18n } from '../i18n/useI18n';
import { useIsDesktop } from '../hooks/useIsDesktop';
import { CountryPickerModal } from './CountryPickerModal';
import { NativeAppCallout } from './NativeAppCallout';

/** Matches assets/Travels.png & assets/Wishlist.png */
export function TravelsTab() {
  const { t, lang, countryName } = useI18n();
  const countries = useAppStore((s) => s.countries);
  const countryByCode = useAppStore((s) => s.countryByCode);
  const visits = useAppStore((s) => s.data.visits);
  const wishlist = useAppStore((s) => s.data.wishlist);
  const selectCountry = useAppStore((s) => s.selectCountry);
  const removeAllVisitsForCountry = useAppStore((s) => s.removeAllVisitsForCountry);
  const completeWishlistItem = useAppStore((s) => s.completeWishlistItem);
  const removeWishlistItem = useAppStore((s) => s.removeWishlistItem);
  const setShowTravelPassport = useAppStore((s) => s.setShowTravelPassport);
  const visitedCodeSet = useAppStore((s) => s.visitedCodeSet);
  const sheetDetent = useAppStore((s) => s.sheetDetent);
  const setSheetDetent = useAppStore((s) => s.setSheetDetent);
  const isDesktop = useIsDesktop();

  const [segment, setSegment] = useState<'been' | 'wishlist'>('been');
  const [pickerMode, setPickerMode] = useState<'been' | 'wishlist' | null>(null);

  const stats = useMemo(() => computeTravelStats(visits, countries), [visits, countries]);

  const wishlistStats = useMemo(() => {
    const codeSet = new Set<string>();
    const continents = new Set<Continent>();
    for (const w of wishlist) {
      const code = w.countryCode.toUpperCase();
      codeSet.add(code);
      const cont = getContinentOf(code);
      if (cont) continents.add(cont);
    }
    const plannedDays = computeWishlistPlannedDays(wishlist);
    const flags = countries
      .filter((c) => codeSet.has(c.code.toUpperCase()) && c.flag)
      .map((c) => c.flag)
      .sort();
    return {
      countryCount: codeSet.size,
      tripCount: wishlist.length,
      continentCount: continents.size,
      plannedDays,
      flags,
    };
  }, [wishlist, countries]);

  const groupedVisits = useMemo(() => {
    const map = new Map<string, number>();
    for (const v of visits) {
      const code = v.countryCode.toUpperCase();
      map.set(code, (map.get(code) ?? 0) + 1);
    }
    return Array.from(map.entries())
      .map(([code, tripCount]) => ({
        code,
        tripCount,
        country: countryByCode[code],
      }))
      .sort((a, b) => {
        const na = a.country ? countryName(a.country) : a.code;
        const nb = b.country ? countryName(b.country) : b.code;
        return na.localeCompare(nb, lang);
      });
  }, [visits, countryByCode, countryName, lang]);

  const isBeen = segment === 'been';

  const handleSelectCountry = (code: string) => {
    selectCountry(code, { fly: true, durationMs: 900 });
    if (!isDesktop && sheetDetent === 'high') setSheetDetent('medium');
  };

  return (
    <div className="space-y-4">
      {/* iOS Segmented Control with smooth sliding indicator */}
      <div
        role="tablist"
        className="relative flex select-none rounded-full bg-[var(--wcig-card)] p-1"
      >
        <span
          aria-hidden="true"
          className="pointer-events-none absolute top-1 bottom-1 left-1 rounded-full bg-[var(--wcig-surface-solid)] shadow-sm will-change-transform"
          style={{
            width: 'calc((100% - 8px) / 2)',
            transform: `translate3d(${isBeen ? 0 : 100}%, 0, 0)`,
            transition: 'transform 340ms cubic-bezier(0.32, 0.72, 0, 1)',
          }}
        />
        <button
          type="button"
          role="tab"
          aria-selected={isBeen}
          onClick={() => setSegment('been')}
          className={`relative z-10 flex-1 rounded-full py-1.5 text-[13px] font-semibold transition-colors duration-250 focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)] ${
            isBeen ? 'text-[var(--wcig-text)]' : 'text-[var(--wcig-text-secondary)]'
          }`}
        >
          {t.travelsBeen}
        </button>
        <button
          type="button"
          role="tab"
          aria-selected={!isBeen}
          onClick={() => setSegment('wishlist')}
          className={`relative z-10 flex-1 rounded-full py-1.5 text-[13px] font-semibold transition-colors duration-250 focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)] ${
            !isBeen ? 'text-[var(--wcig-text)]' : 'text-[var(--wcig-text-secondary)]'
          }`}
        >
          {t.travelsWishlist}
        </button>
      </div>

      {/* Section Title */}
      <h2 className="text-[19px] font-bold tracking-tight text-[var(--wcig-text)]">
        {isBeen ? t.whereIveBeen : t.whereIWantToGo}
      </h2>

      {/* Summary Gradient Card */}
      {isBeen ? (
        <button
          type="button"
          aria-label={t.passportModalTitle}
          onClick={() => setShowTravelPassport(true)}
          className="w-full rounded-[24px] p-5 text-left text-white shadow-lg transition focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)] active:scale-[0.99]"
          style={{
            background: `linear-gradient(135deg, ${TRAVEL_CARD_GRADIENT[0]} 0%, ${TRAVEL_CARD_GRADIENT[1]} 100%)`,
          }}
        >
          <div className="flex items-center justify-between">
            <span className="text-[10.5px] font-bold tracking-widest text-white/70 uppercase">
              {t.allTimeTravels}
            </span>
            <ChevronRight className="h-4 w-4 text-white/65" />
          </div>

          <div className="mt-1.5 grid grid-cols-2 gap-4">
            <div>
              <div className="text-[36px] font-bold leading-none tabular-nums">
                {stats.countryCount}
              </div>
              <div className="mt-1 text-[13px] font-medium text-white/80">
                {stats.countryCount === 1 ? t.countryVisited : t.countriesVisited}
              </div>
            </div>
            <div>
              <div className="text-[36px] font-bold leading-none tabular-nums">
                {stats.tripCount}
              </div>
              <div className="mt-1 text-[13px] font-medium text-white/80">
                {stats.tripCount === 1 ? t.tripLabel : t.tripsLabel}
              </div>
            </div>
          </div>

          {stats.flags.length > 0 && (
            <div className="mt-3.5 flex flex-wrap gap-1 text-[20px] leading-none">
              {stats.flags.slice(0, 12).map((flag, idx) => (
                <span key={idx}>{flag}</span>
              ))}
              {stats.flags.length > 12 && (
                <span className="self-center text-xs font-semibold text-white/70">
                  +{stats.flags.length - 12}
                </span>
              )}
            </div>
          )}

          <div className="mt-4 flex items-center border-t border-white/10 pt-3.5 text-center">
            <div className="flex-1">
              <div className="text-[18px] font-bold tabular-nums">
                {stats.continentCount}
              </div>
              <div className="text-[10px] font-semibold tracking-wider text-white/70 uppercase">
                {stats.continentCount === 1 ? t.continentLabel : t.continentsLabel}
              </div>
            </div>
            <div className="h-7 w-px bg-white/18" />
            <div className="flex-1">
              <div className="text-[18px] font-bold tabular-nums">{stats.totalDays}</div>
              <div className="text-[10px] font-semibold tracking-wider text-white/70 uppercase">
                {t.daysLabel}
              </div>
            </div>
          </div>
        </button>
      ) : (
        <div
          className="w-full rounded-[24px] p-5 text-left text-white shadow-lg"
          style={{
            background: 'linear-gradient(135deg, #14574D 0%, #144057 100%)',
          }}
        >
          <span className="text-[10.5px] font-bold tracking-widest text-white/70 uppercase">
            {t.wishlistEyebrow}
          </span>

          <div className="mt-1.5 grid grid-cols-2 gap-4">
            <div>
              <div className="text-[36px] font-bold leading-none tabular-nums">
                {wishlistStats.countryCount}
              </div>
              <div className="mt-1 text-[13px] font-medium text-white/80">
                {wishlistStats.countryCount === 1
                  ? t.countryAdded
                  : t.countriesAdded}
              </div>
            </div>
            <div>
              <div className="text-[36px] font-bold leading-none tabular-nums">
                {wishlistStats.tripCount}
              </div>
              <div className="mt-1 text-[13px] font-medium text-white/80">
                {wishlistStats.tripCount === 1 ? t.tripPlanned : t.tripsPlanned}
              </div>
            </div>
          </div>

          {wishlistStats.flags.length > 0 && (
            <div className="mt-3.5 flex flex-wrap gap-1 text-[20px] leading-none">
              {wishlistStats.flags.slice(0, 12).map((flag, idx) => (
                <span key={idx}>{flag}</span>
              ))}
              {wishlistStats.flags.length > 12 && (
                <span className="self-center text-xs font-semibold text-white/70">
                  +{wishlistStats.flags.length - 12}
                </span>
              )}
            </div>
          )}

          <div className="mt-4 flex items-center border-t border-white/10 pt-3.5 text-center">
            <div className="flex-1">
              <div className="text-[18px] font-bold tabular-nums">
                {wishlistStats.continentCount}
              </div>
              <div className="text-[10px] font-semibold tracking-wider text-white/70 uppercase">
                {wishlistStats.continentCount === 1
                  ? t.continentLabel
                  : t.continentsLabel}
              </div>
            </div>
            <div className="h-7 w-px bg-white/18" />
            <div className="flex-1">
              <div className="text-[18px] font-bold tabular-nums">
                {wishlistStats.plannedDays > 0 ? wishlistStats.plannedDays : '-'}
              </div>
              <div className="text-[10px] font-semibold tracking-wider text-white/70 uppercase">
                {t.daysPlanned}
              </div>
            </div>
          </div>
        </div>
      )}

      {/* iOS soft rounded Log a Visit / Add to Wishlist button */}
      <button
        type="button"
        onClick={() => setPickerMode(segment)}
        className="flex w-full items-center justify-center gap-2.5 rounded-2xl bg-[var(--wcig-card)] py-3.5 text-[15px] font-semibold text-[var(--wcig-text)] transition hover:bg-[var(--wcig-card-hover)] active:scale-[0.99]"
      >
        <span className="flex h-5 w-5 items-center justify-center rounded-full bg-[var(--wcig-text)] text-[var(--wcig-surface-solid)]">
          <Plus className="h-3.5 w-3.5 stroke-[3]" />
        </span>
        {isBeen ? t.logAVisit : t.addWishlistBtn}
      </button>

      <NativeAppCallout text={isBeen ? t.nativeBeenNote : t.nativeWishlistNote} />

      {/* Countries heading */}
      <h3 className="pt-1 text-[15px] font-semibold text-[var(--wcig-text-secondary)]">
        {t.countriesHeading}
      </h3>

      {/* Lists */}
      {isBeen ? (
        groupedVisits.length === 0 ? (
          <div className="rounded-2xl bg-[var(--wcig-card)] px-5 py-7 text-center">
            <h4 className="text-sm font-semibold text-[var(--wcig-text)]">
              {t.noVisitsYet}
            </h4>
            <p className="mt-1 text-xs text-[var(--wcig-text-secondary)]">
              {t.noVisitsDesc}
            </p>
          </div>
        ) : (
          <div className="space-y-2">
            {groupedVisits.map(({ code, tripCount, country }) => (
              <div
                key={code}
                className="flex items-center justify-between gap-2 rounded-2xl bg-[var(--wcig-card)] px-3.5 py-3 transition hover:bg-[var(--wcig-card-hover)]"
              >
                <button
                  type="button"
                  onClick={() => handleSelectCountry(code)}
                  className="flex min-w-0 flex-1 items-center gap-3 text-left"
                >
                  <span className="shrink-0 text-[24px] leading-none">{country?.flag ?? '🌍'}</span>
                  <div className="min-w-0 flex-1">
                    <div className="truncate text-[15px] font-semibold text-[var(--wcig-text)]">
                      {country ? countryName(country) : code}
                    </div>
                    <div className="truncate text-[12.5px] text-[var(--wcig-text-secondary)]">
                      {tripCount} {tripCount === 1 ? t.tripLabel : t.tripsLabel}
                    </div>
                  </div>
                </button>
                <button
                  type="button"
                  onClick={() => removeAllVisitsForCountry(code)}
                  aria-label={t.remove}
                  className="flex h-9 w-9 shrink-0 items-center justify-center rounded-full text-[var(--wcig-text-secondary)] transition hover:bg-rose-500/15 hover:text-rose-500 focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)]"
                >
                  <Trash2 className="h-4 w-4" />
                </button>
              </div>
            ))}
          </div>
        )
      ) : wishlist.length === 0 ? (
        <div className="rounded-2xl bg-[var(--wcig-card)] px-5 py-7 text-center">
          <h4 className="text-sm font-semibold text-[var(--wcig-text)]">
            {t.noWishlistYet}
          </h4>
          <p className="mt-1 text-xs text-[var(--wcig-text-secondary)]">
            {t.noWishlistDesc}
          </p>
        </div>
      ) : (
        <div className="space-y-2">
          {wishlist.map((trip) => {
            const code = trip.countryCode.toUpperCase();
            const country = countryByCode[code];
            const alreadyBeen = Boolean(visitedCodeSet[code]);
            return (
              <div
                key={trip.id}
                className="flex items-center justify-between gap-2 rounded-2xl bg-[var(--wcig-card)] px-3.5 py-3 transition hover:bg-[var(--wcig-card-hover)]"
              >
                <button
                  type="button"
                  onClick={() => handleSelectCountry(code)}
                  className="flex min-w-0 flex-1 items-center gap-3 text-left"
                >
                  <span className="shrink-0 text-[24px] leading-none">{country?.flag ?? '📍'}</span>
                  <div className="min-w-0 flex-1">
                    <div className="flex min-w-0 items-center gap-1.5">
                      <span className="truncate text-[15px] font-semibold text-[var(--wcig-text)]">
                        {country ? countryName(country) : code}
                      </span>
                      {alreadyBeen && (
                        <span
                          title={t.visitedBefore}
                          aria-label={t.visitedBefore}
                          className="inline-flex h-4 w-4 shrink-0 items-center justify-center rounded-full bg-emerald-500 text-white"
                        >
                          <Check className="h-2.5 w-2.5 stroke-[3]" />
                        </span>
                      )}
                    </div>
                    <div className="truncate text-[12.5px] text-[var(--wcig-text-secondary)]">
                      {trip.location || `1 ${t.tripLabel}`}
                    </div>
                  </div>
                </button>

                <div className="flex shrink-0 items-center gap-1">
                  <button
                    type="button"
                    onClick={() => completeWishlistItem(trip.id)}
                    className="inline-flex min-h-[34px] items-center gap-1 rounded-full bg-[var(--wcig-ios-blue)]/12 px-2.5 py-1.5 text-[11.5px] font-semibold text-[var(--wcig-ios-blue)] transition hover:bg-[var(--wcig-ios-blue)] hover:text-white focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)] active:scale-95"
                  >
                    <CheckCircle2 className="h-3.5 w-3.5 shrink-0" />
                    <span className="whitespace-nowrap">{t.moveToBeen}</span>
                  </button>
                  <button
                    type="button"
                    onClick={() => removeWishlistItem(trip.id)}
                    aria-label={t.remove}
                    className="flex h-9 w-9 shrink-0 items-center justify-center rounded-full text-[var(--wcig-text-secondary)] transition hover:bg-rose-500/15 hover:text-rose-500 focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)]"
                  >
                    <Trash2 className="h-4 w-4" />
                  </button>
                </div>
              </div>
            );
          })}
        </div>
      )}

      <CountryPickerModal
        mode={pickerMode}
        onClose={() => setPickerMode(null)}
      />
    </div>
  );
}
