import { useMemo } from 'react';
import { Pencil, Plus, ShieldCheck, Trash2 } from 'lucide-react';
import { getVisaStatus, type VisaValidityStatus } from '../domain/visaEligibility';
import { SCHENGEN_COUNTRY_CODES, todayLocalYmd } from '../domain/types';
import { useAppStore } from '../store/useAppStore';
import { useI18n } from '../i18n/useI18n';
import { useIsDesktop } from '../hooks/useIsDesktop';
import { NativeAppCallout } from './NativeAppCallout';

const STATUS_RANK: Record<VisaValidityStatus, number> = {
  expiring_soon: 0,
  valid: 1,
  not_yet_valid: 2,
  expired: 3,
};

/** Matches latest iOS MyVisasTab.swift & VisaSummaryCard.swift */
export function MyVisasTab() {
  const { t, countryName, formatDate } = useI18n();
  const countries = useAppStore((s) => s.countries);
  const personalVisas = useAppStore((s) => s.data.personalVisas);
  const countryByCode = useAppStore((s) => s.countryByCode);
  const openAddVisaModal = useAppStore((s) => s.openAddVisaModal);
  const openEditVisaModal = useAppStore((s) => s.openEditVisaModal);
  const deletePersonalVisa = useAppStore((s) => s.deletePersonalVisa);
  const selectCountry = useAppStore((s) => s.selectCountry);
  const sheetDetent = useAppStore((s) => s.sheetDetent);
  const setSheetDetent = useAppStore((s) => s.setSheetDetent);
  const isDesktop = useIsDesktop();

  const today = todayLocalYmd();

  const summary = useMemo(() => {
    let activeCount = 0;
    let expiringSoonCount = 0;
    const coveredCodes = new Set<string>();
    const issuingCodes = new Set<string>();

    for (const visa of personalVisas) {
      const code = visa.countryCode.toUpperCase();
      issuingCodes.add(code);
      const status = getVisaStatus(visa, today);
      if (status === 'valid' || status === 'expiring_soon') {
        activeCount += 1;
        if (status === 'expiring_soon') {
          expiringSoonCount += 1;
        }
        if (visa.coverage === 'schengen_area') {
          for (const sc of SCHENGEN_COUNTRY_CODES) coveredCodes.add(sc);
        } else {
          coveredCodes.add(code);
        }
      }
    }

    const flags = countries
      .filter((c) => issuingCodes.has(c.code.toUpperCase()) && c.flag)
      .map((c) => c.flag)
      .sort();

    return {
      activeCount,
      coveredCountryCount: coveredCodes.size,
      expiringSoonCount,
      totalCount: personalVisas.length,
      flags,
    };
  }, [personalVisas, countries, today]);

  // Exact iOS VisaSummaryStats.sorted order: Expiring → Active → Upcoming → Expired
  const sortedVisas = useMemo(() => {
    return [...personalVisas]
      .map((visa) => ({ visa, status: getVisaStatus(visa, today) }))
      .sort((a, b) => {
        if (STATUS_RANK[a.status] !== STATUS_RANK[b.status]) {
          return STATUS_RANK[a.status] - STATUS_RANK[b.status];
        }
        if (a.visa.expiryDate !== b.visa.expiryDate) {
          return a.status === 'expired'
            ? b.visa.expiryDate.localeCompare(a.visa.expiryDate)
            : a.visa.expiryDate.localeCompare(b.visa.expiryDate);
        }
        if (a.visa.countryCode !== b.visa.countryCode) {
          return a.visa.countryCode.localeCompare(b.visa.countryCode);
        }
        return a.visa.id.localeCompare(b.visa.id);
      });
  }, [personalVisas, today]);

  const statusMeta: Record<VisaValidityStatus, { label: string; cls: string }> = {
    expiring_soon: {
      label: t.statusExpiring,
      cls: 'bg-orange-500/18 text-orange-600 dark:text-orange-300',
    },
    valid: {
      label: t.statusActive,
      cls: 'bg-emerald-500/15 text-emerald-700 dark:text-emerald-300',
    },
    not_yet_valid: {
      label: t.statusUpcoming,
      cls: 'bg-blue-500/15 text-blue-600 dark:text-blue-300',
    },
    expired: {
      label: t.statusExpired,
      cls: 'bg-rose-500/15 text-rose-600 dark:text-rose-300',
    },
  };

  return (
    <div className="space-y-4">
      <h2 className="text-[19px] font-bold tracking-tight text-[var(--wcig-text)]">
        {t.myVisasTitle}
      </h2>

      {/* Exact iOS VisaSummaryCard */}
      <div
        className="w-full rounded-[24px] p-5 text-left text-white shadow-lg"
        style={{
          background: 'linear-gradient(135deg, #1F3D75 0%, #296670 100%)',
        }}
      >
        <span className="text-[10.5px] font-bold tracking-widest text-white/70 uppercase">
          {t.myVisasTitle}
        </span>

        <div className="mt-1.5 grid grid-cols-2 gap-4">
          <div>
            <div className="text-[36px] font-bold leading-none tabular-nums">
              {summary.activeCount}
            </div>
            <div className="mt-1 text-[13px] font-medium text-white/80">
              {summary.activeCount === 1 ? t.activeVisa : t.activeVisas}
            </div>
          </div>
          <div>
            <div className="text-[36px] font-bold leading-none tabular-nums">
              {summary.coveredCountryCount}
            </div>
            <div className="mt-1 text-[13px] font-medium text-white/80">
              {summary.coveredCountryCount === 1 ? t.countryCovered : t.countriesCovered}
            </div>
          </div>
        </div>

        {summary.flags.length > 0 && (
          <div className="mt-3.5 flex flex-wrap gap-1 text-[20px] leading-none">
            {summary.flags.slice(0, 12).map((flag, idx) => (
              <span key={idx}>{flag}</span>
            ))}
            {summary.flags.length > 12 && (
              <span className="self-center text-xs font-semibold text-white/70">
                +{summary.flags.length - 12}
              </span>
            )}
          </div>
        )}

        <div className="mt-4 flex items-center border-t border-white/10 pt-3.5 text-center">
          <div className="flex-1">
            <div className="text-[18px] font-bold tabular-nums">
              {summary.expiringSoonCount}
            </div>
            <div className="text-[10px] font-semibold tracking-wider text-white/70 uppercase">
              {t.expiringSoonLabel}
            </div>
          </div>
          <div className="h-7 w-px bg-white/18" />
          <div className="flex-1">
            <div className="text-[18px] font-bold tabular-nums">
              {summary.totalCount}
            </div>
            <div className="text-[10px] font-semibold tracking-wider text-white/70 uppercase">
              {t.totalVisasLabel}
            </div>
          </div>
        </div>
      </div>

      {/* Soft iOS Add Visa button (identical to + Log a Visit & + Add to Wishlist) */}
      <button
        type="button"
        onClick={() => openAddVisaModal('')}
        className="flex w-full items-center justify-center gap-2.5 rounded-2xl bg-[var(--wcig-card)] py-3.5 text-[15px] font-semibold text-[var(--wcig-text)] transition hover:bg-[var(--wcig-card-hover)] active:scale-[0.99]"
      >
        <span className="flex h-5 w-5 items-center justify-center rounded-full bg-[var(--wcig-text)] text-[var(--wcig-surface-solid)]">
          <Plus className="h-3.5 w-3.5 stroke-[3]" />
        </span>
        {t.addVisaBtn}
      </button>

      {/* Saved Personal Visas */}
      {sortedVisas.length > 0 && (
        <h3 className="pt-1 text-[15px] font-semibold text-[var(--wcig-text-secondary)]">
          {t.savedPersonalVisas}
        </h3>
      )}

      {sortedVisas.length === 0 ? (
        <div className="rounded-2xl bg-[var(--wcig-card)] px-5 py-7 text-center">
          <h4 className="text-sm font-semibold text-[var(--wcig-text)]">
            {t.myVisasEmpty}
          </h4>
          <p className="mt-1 text-xs leading-relaxed text-[var(--wcig-text-secondary)]">
            {t.myVisasEmptyDesc}
          </p>
        </div>
      ) : (
        <div className="space-y-2">
          {sortedVisas.map(({ visa, status }) => {
            const code = visa.countryCode.toUpperCase();
            const country = countryByCode[code];
            const meta = statusMeta[status];

            return (
              <div
                key={visa.id}
                className="rounded-2xl bg-[var(--wcig-card)] p-4 transition hover:bg-[var(--wcig-card-hover)]"
              >
                <div className="flex items-start justify-between gap-2">
                  <button
                    type="button"
                    onClick={() => {
                      selectCountry(code, { fly: true, durationMs: 900 });
                      if (!isDesktop && sheetDetent === 'high') setSheetDetent('medium');
                    }}
                    className="min-w-0 flex-1 text-left"
                  >
                    <div className="flex items-center gap-2">
                      <span className="shrink-0 text-xl leading-none">{country?.flag ?? '🛂'}</span>
                      <span className="truncate text-[16px] font-bold text-[var(--wcig-text)]">
                        {country ? countryName(country) : code}
                      </span>
                    </div>
                    <div className="mt-1 truncate text-[13.5px] font-medium text-[var(--wcig-text)]">
                      {visa.visaType || t.catMyVisa}
                      {visa.duration ? ` · ${visa.duration}` : ''}
                    </div>
                    <div className="mt-0.5 truncate text-[12px] text-[var(--wcig-text-secondary)]">
                      {t.visaExpiry}: {formatDate(visa.expiryDate)}
                    </div>
                    {visa.notes && (
                      <p className="mt-1.5 line-clamp-2 break-words text-[12px] leading-relaxed text-[var(--wcig-text-secondary)]">
                        {visa.notes}
                      </p>
                    )}
                  </button>

                  <div className="flex shrink-0 items-center gap-1">
                    <button
                      type="button"
                      onClick={() => openEditVisaModal(visa.id)}
                      aria-label={t.editVisa}
                      className="flex h-9 w-9 items-center justify-center rounded-full text-[var(--wcig-text-secondary)] hover:bg-black/8 hover:text-[var(--wcig-text)] focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)] dark:hover:bg-white/10"
                    >
                      <Pencil className="h-4 w-4" />
                    </button>
                    <button
                      type="button"
                      onClick={() => deletePersonalVisa(visa.id)}
                      aria-label={t.deleteVisa}
                      className="flex h-9 w-9 items-center justify-center rounded-full text-[var(--wcig-text-secondary)] hover:bg-rose-500/15 hover:text-rose-500 focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)]"
                    >
                      <Trash2 className="h-4 w-4" />
                    </button>
                  </div>
                </div>

                <div className="mt-2.5 flex flex-wrap items-center gap-1.5 text-[11px] font-semibold">
                  <span className={`rounded-full px-2.5 py-0.5 ${meta.cls}`}>
                    {meta.label}
                  </span>
                  {visa.coverage === 'schengen_area' && (
                    <span className="inline-flex items-center gap-1 rounded-full bg-[var(--wcig-ios-blue)]/12 px-2.5 py-0.5 text-[var(--wcig-ios-blue)]">
                      <ShieldCheck className="h-3 w-3" />
                      {t.visaSchengenBadge}
                    </span>
                  )}
                </div>
              </div>
            );
          })}
        </div>
      )}

      {/* Subtle native-app note */}
      <NativeAppCallout text={t.nativeVisaNote} />
    </div>
  );
}
