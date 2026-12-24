import { useMemo } from 'react';
import { CreditCard, Pencil, Plus, ShieldCheck, Smartphone, Trash2 } from 'lucide-react';
import { getVisaStatus } from '../domain/visaEligibility';
import { todayLocalYmd } from '../domain/types';
import { useAppStore } from '../store/useAppStore';
import { useI18n } from '../i18n/useI18n';

export function MyVisasTab() {
  const { t, countryName, formatDate } = useI18n();
  const personalVisas = useAppStore((s) => s.data.personalVisas);
  const countryByCode = useAppStore((s) => s.countryByCode);
  const openAddVisaModal = useAppStore((s) => s.openAddVisaModal);
  const openEditVisaModal = useAppStore((s) => s.openEditVisaModal);
  const deletePersonalVisa = useAppStore((s) => s.deletePersonalVisa);
  const selectCountry = useAppStore((s) => s.selectCountry);

  const today = todayLocalYmd();
  const sortedVisas = useMemo(
    () => [...personalVisas].sort((a, b) => a.expiryDate.localeCompare(b.expiryDate)),
    [personalVisas],
  );

  const statusMeta = {
    valid: {
      label: t.statusValid,
      cls: 'bg-emerald-500/15 text-emerald-700 dark:text-emerald-300',
    },
    expiring_soon: {
      label: t.statusExpiringSoon,
      cls: 'bg-amber-500/18 text-amber-700 dark:text-amber-300',
    },
    expired: {
      label: t.statusExpired,
      cls: 'bg-rose-500/15 text-rose-700 dark:text-rose-300',
    },
    not_yet_valid: {
      label: t.statusNotYetValid,
      cls: 'bg-slate-500/15 text-slate-600 dark:text-slate-300',
    },
  };

  return (
    <div className="space-y-3">
      <button
        type="button"
        onClick={() => openAddVisaModal('')}
        className="flex w-full items-center justify-center gap-2 rounded-2xl bg-[#296B6B] px-4 py-2.5 text-sm font-semibold text-white shadow-sm transition hover:bg-[#215858] active:scale-[0.99]"
      >
        <Plus className="h-4 w-4" />
        {t.addVisaBtn}
      </button>

      {sortedVisas.length === 0 ? (
        <div className="rounded-2xl bg-[var(--wcig-card)] px-5 py-8 text-center">
          <div className="mx-auto flex h-12 w-12 items-center justify-center rounded-2xl bg-[#8CB894]/20 text-[#3f6f49] dark:text-[#a8d5b0]">
            <CreditCard className="h-6 w-6" />
          </div>
          <h3 className="mt-3 text-sm font-semibold text-[var(--wcig-text)]">
            {t.myVisasEmpty}
          </h3>
          <p className="mt-1 text-xs leading-relaxed text-[var(--wcig-text-secondary)]">
            {t.myVisasEmptyDesc}
          </p>
        </div>
      ) : (
        <div className="space-y-2">
          {sortedVisas.map((visa) => {
            const code = visa.countryCode.toUpperCase();
            const country = countryByCode[code];
            const status = getVisaStatus(visa, today);
            const meta = statusMeta[status];

            return (
              <div
                key={visa.id}
                className="rounded-2xl bg-[var(--wcig-card)] p-3.5 transition hover:bg-[var(--wcig-card-hover)]"
              >
                <div className="flex items-start justify-between gap-2">
                  <button
                    type="button"
                    onClick={() => selectCountry(code, { fly: true, durationMs: 900 })}
                    className="flex min-w-0 items-center gap-2.5 text-left"
                  >
                    <span className="text-2xl leading-none">{country?.flag ?? '🛂'}</span>
                    <div className="min-w-0">
                      <div className="truncate text-sm font-semibold text-[var(--wcig-text)]">
                        {country ? countryName(country) : code}
                      </div>
                      <div className="truncate text-xs text-[var(--wcig-text-secondary)]">
                        {visa.visaType || t.catMyVisa}
                        {visa.duration ? ` · ${visa.duration}` : ''}
                      </div>
                    </div>
                  </button>

                  <div className="flex shrink-0 items-center gap-1">
                    <button
                      type="button"
                      onClick={() => openEditVisaModal(visa.id)}
                      aria-label={t.editVisa}
                      className="flex h-7 w-7 items-center justify-center rounded-full text-[var(--wcig-text-secondary)] hover:bg-[var(--wcig-border)] hover:text-[var(--wcig-text)]"
                    >
                      <Pencil className="h-3.5 w-3.5" />
                    </button>
                    <button
                      type="button"
                      onClick={() => deletePersonalVisa(visa.id)}
                      aria-label={t.deleteVisa}
                      className="flex h-7 w-7 items-center justify-center rounded-full text-[var(--wcig-text-secondary)] hover:bg-rose-500/15 hover:text-rose-500"
                    >
                      <Trash2 className="h-3.5 w-3.5" />
                    </button>
                  </div>
                </div>

                <div className="mt-2.5 flex flex-wrap items-center gap-1.5 text-[11px] font-medium">
                  <span className={`rounded-full px-2 py-0.5 ${meta.cls}`}>{meta.label}</span>
                  <span className="rounded-full bg-[var(--wcig-border)] px-2 py-0.5 text-[var(--wcig-text-secondary)]">
                    {t.visaExpiry}: {formatDate(visa.expiryDate)}
                  </span>
                  {visa.coverage === 'schengen_area' && (
                    <span className="inline-flex items-center gap-1 rounded-full bg-[#8CB894]/22 px-2 py-0.5 text-[#3f6f49] dark:text-[#a8d5b0]">
                      <ShieldCheck className="h-3 w-3" />
                      {t.visaSchengenBadge}
                    </span>
                  )}
                </div>

                {visa.notes && (
                  <p className="mt-2 text-xs text-[var(--wcig-text-secondary)]">{visa.notes}</p>
                )}
              </div>
            );
          })}
        </div>
      )}

      {/* Subtle native-app note */}
      <div className="flex items-start gap-2.5 rounded-2xl border border-[var(--wcig-border)] bg-[var(--wcig-card)]/60 p-3 text-xs leading-relaxed text-[var(--wcig-text-secondary)]">
        <Smartphone className="mt-0.5 h-4 w-4 shrink-0 text-[#296B6B] dark:text-[#66b2b2]" />
        <span>{t.nativeVisaNote}</span>
      </div>
    </div>
  );
}
