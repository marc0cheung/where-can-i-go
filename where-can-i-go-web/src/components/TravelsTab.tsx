import { useMemo, useState } from 'react';
import {
  Check,
  Heart,
  Plane,
  Plus,
  Share2,
  Trash2,
} from 'lucide-react';
import { computeTravelStats } from '../domain/travelStats';
import { TRAVEL_CARD_GRADIENT } from '../domain/types';
import { useAppStore } from '../store/useAppStore';
import { useI18n } from '../i18n/useI18n';
import { CountryMultiPickerModal } from './CountryMultiPickerModal';

export function TravelsTab() {
  const { t, countryName } = useI18n();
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

  const [segment, setSegment] = useState<'been' | 'wishlist'>('been');
  const [pickerMode, setPickerMode] = useState<'been' | 'wishlist' | null>(null);

  const stats = useMemo(() => computeTravelStats(visits, countries), [visits, countries]);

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
        return na.localeCompare(nb);
      });
  }, [visits, countryByCode, countryName]);

  return (
    <div className="space-y-3">
      {/* Travel Passport Summary Card */}
      <div
        className="rounded-3xl p-4 text-white shadow-lg"
        style={{
          background: `linear-gradient(135deg, ${TRAVEL_CARD_GRADIENT[0]} 0%, ${TRAVEL_CARD_GRADIENT[1]} 100%)`,
        }}
      >
        <div className="flex items-start justify-between gap-2">
          <div>
            <div className="text-[10px] font-bold tracking-widest text-white/70 uppercase">
              {t.whereIveBeen}
            </div>
            <div className="mt-1 flex items-baseline gap-4">
              <div>
                <span className="text-3xl font-extrabold tabular-nums">
                  {stats.countryCount}
                </span>
                <span className="ml-1 text-xs font-medium text-white/80">
                  {stats.countryCount === 1 ? t.countryLabel : t.countriesLabel}
                </span>
              </div>
              <div>
                <span className="text-xl font-bold tabular-nums">{stats.continentCount}</span>
                <span className="ml-1 text-xs font-medium text-white/75">
                  {stats.continentCount === 1
                    ? t.continentLabel
                    : t.continentsLabel.toLowerCase()}
                </span>
              </div>
            </div>
          </div>
          {stats.tripCount > stats.countryCount && (
            <span className="rounded-full bg-white/15 px-2.5 py-0.5 text-[11px] font-semibold">
              {stats.tripCount} {t.tripsLabel}
            </span>
          )}
        </div>

        {stats.flags.length > 0 && (
          <div className="mt-2.5 flex flex-wrap gap-1 text-lg leading-none">
            {stats.flags.slice(0, 16).map((flag, idx) => (
              <span key={idx}>{flag}</span>
            ))}
            {stats.flags.length > 16 && (
              <span className="self-center text-xs font-semibold text-white/70">
                +{stats.flags.length - 16}
              </span>
            )}
          </div>
        )}

        <button
          type="button"
          onClick={() => setShowTravelPassport(true)}
          className="mt-3.5 flex w-full items-center justify-center gap-2 rounded-2xl bg-white/18 px-3 py-2 text-xs font-semibold text-white backdrop-blur-sm transition hover:bg-white/26 active:scale-[0.99]"
        >
          <Share2 className="h-3.5 w-3.5" />
          {t.sharePassport}
        </button>
      </div>

      {/* Segmented control */}
      <div className="flex rounded-full bg-[var(--wcig-card)] p-1">
        <button
          type="button"
          onClick={() => setSegment('been')}
          className={`flex-1 rounded-full py-1.5 text-xs font-semibold transition ${
            segment === 'been'
              ? 'bg-[var(--wcig-surface-solid)] text-[var(--wcig-text)] shadow-sm'
              : 'text-[var(--wcig-text-secondary)]'
          }`}
        >
          {t.travelsBeen} ({stats.countryCount})
        </button>
        <button
          type="button"
          onClick={() => setSegment('wishlist')}
          className={`flex-1 rounded-full py-1.5 text-xs font-semibold transition ${
            segment === 'wishlist'
              ? 'bg-[var(--wcig-surface-solid)] text-[var(--wcig-text)] shadow-sm'
              : 'text-[var(--wcig-text-secondary)]'
          }`}
        >
          {t.travelsWishlist} ({wishlist.length})
        </button>
      </div>

      {/* Add CTA */}
      <button
        type="button"
        onClick={() => setPickerMode(segment)}
        className="flex w-full items-center justify-center gap-2 rounded-2xl bg-[#296B6B] px-4 py-2.5 text-sm font-semibold text-white shadow-sm transition hover:bg-[#215858] active:scale-[0.99]"
      >
        <Plus className="h-4 w-4" />
        {segment === 'been' ? t.markCountriesBtn : t.addWishlistBtn}
      </button>

      {/* Lists */}
      {segment === 'been' ? (
        groupedVisits.length === 0 ? (
          <div className="rounded-2xl bg-[var(--wcig-card)] px-5 py-8 text-center">
            <Plane className="mx-auto h-7 w-7 text-[var(--wcig-text-secondary)]/60" />
            <h3 className="mt-2.5 text-sm font-semibold text-[var(--wcig-text)]">
              {t.noVisitsYet}
            </h3>
            <p className="mt-1 text-xs text-[var(--wcig-text-secondary)]">
              {t.noVisitsDesc}
            </p>
          </div>
        ) : (
          <div className="space-y-1.5">
            {groupedVisits.map(({ code, tripCount, country }) => (
              <div
                key={code}
                className="flex items-center justify-between rounded-2xl bg-[var(--wcig-card)] px-3 py-2.5 transition hover:bg-[var(--wcig-card-hover)]"
              >
                <button
                  type="button"
                  onClick={() => selectCountry(code, { fly: true, durationMs: 900 })}
                  className="flex min-w-0 flex-1 items-center gap-3 text-left"
                >
                  <span className="text-2xl leading-none">{country?.flag ?? '🌍'}</span>
                  <div className="min-w-0">
                    <div className="truncate text-sm font-semibold text-[var(--wcig-text)]">
                      {country ? countryName(country) : code}
                    </div>
                    <div className="text-xs text-[var(--wcig-text-secondary)]">
                      {tripCount} {tripCount === 1 ? t.tripLabel : t.tripsLabel}
                    </div>
                  </div>
                </button>
                <button
                  type="button"
                  onClick={() => removeAllVisitsForCountry(code)}
                  aria-label={t.remove}
                  className="flex h-8 w-8 shrink-0 items-center justify-center rounded-full text-[var(--wcig-text-secondary)] hover:bg-rose-500/15 hover:text-rose-500"
                >
                  <Trash2 className="h-3.5 w-3.5" />
                </button>
              </div>
            ))}
          </div>
        )
      ) : wishlist.length === 0 ? (
        <div className="rounded-2xl bg-[var(--wcig-card)] px-5 py-8 text-center">
          <Heart className="mx-auto h-7 w-7 text-[var(--wcig-text-secondary)]/60" />
          <h3 className="mt-2.5 text-sm font-semibold text-[var(--wcig-text)]">
            {t.noWishlistYet}
          </h3>
          <p className="mt-1 text-xs text-[var(--wcig-text-secondary)]">
            {t.noWishlistDesc}
          </p>
        </div>
      ) : (
        <div className="space-y-1.5">
          {wishlist.map((trip) => {
            const code = trip.countryCode.toUpperCase();
            const country = countryByCode[code];
            const alreadyBeen = Boolean(visitedCodeSet[code]);
            return (
              <div
                key={trip.id}
                className="flex items-center justify-between gap-2 rounded-2xl bg-[var(--wcig-card)] px-3 py-2.5 transition hover:bg-[var(--wcig-card-hover)]"
              >
                <button
                  type="button"
                  onClick={() => selectCountry(code, { fly: true, durationMs: 900 })}
                  className="flex min-w-0 flex-1 items-center gap-3 text-left"
                >
                  <span className="text-2xl leading-none">{country?.flag ?? '📍'}</span>
                  <div className="min-w-0">
                    <div className="flex items-center gap-1.5">
                      <span className="truncate text-sm font-semibold text-[var(--wcig-text)]">
                        {country ? countryName(country) : code}
                      </span>
                      {alreadyBeen && (
                        <Check className="h-3.5 w-3.5 shrink-0 text-emerald-500" />
                      )}
                    </div>
                    {trip.location && (
                      <div className="truncate text-xs text-[var(--wcig-text-secondary)]">
                        {trip.location}
                      </div>
                    )}
                  </div>
                </button>

                <div className="flex shrink-0 items-center gap-1">
                  <button
                    type="button"
                    onClick={() => completeWishlistItem(trip.id)}
                    className="inline-flex items-center gap-1 rounded-full bg-amber-500/18 px-2.5 py-1 text-[11px] font-semibold text-amber-700 transition hover:bg-amber-500 hover:text-white dark:text-amber-300 dark:hover:text-white"
                  >
                    <Check className="h-3 w-3" />
                    {t.markAsVisited}
                  </button>
                  <button
                    type="button"
                    onClick={() => removeWishlistItem(trip.id)}
                    aria-label={t.remove}
                    className="flex h-7 w-7 items-center justify-center rounded-full text-[var(--wcig-text-secondary)] hover:bg-rose-500/15 hover:text-rose-500"
                  >
                    <Trash2 className="h-3.5 w-3.5" />
                  </button>
                </div>
              </div>
            );
          })}
        </div>
      )}

      {pickerMode && (
        <CountryMultiPickerModal
          mode={pickerMode}
          onClose={() => setPickerMode(null)}
        />
      )}
    </div>
  );
}
