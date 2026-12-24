import { useMemo, useState } from 'react';
import { ShieldCheck, X } from 'lucide-react';
import { SCHENGEN_COUNTRY_CODES, todayLocalYmd } from '../domain/types';
import { useAppStore } from '../store/useAppStore';
import { useI18n } from '../i18n/useI18n';

function defaultExpiryOneYear(): string {
  const d = new Date();
  d.setFullYear(d.getFullYear() + 1);
  return todayLocalYmd(d);
}

export function AddVisaModal() {
  const { t, countryName } = useI18n();
  const countries = useAppStore((s) => s.countries);
  const personalVisas = useAppStore((s) => s.data.personalVisas);
  const visaModalCountryCode = useAppStore((s) => s.visaModalCountryCode);
  const editingVisaId = useAppStore((s) => s.editingVisaId);
  const closeVisaModal = useAppStore((s) => s.closeVisaModal);
  const upsertPersonalVisa = useAppStore((s) => s.upsertPersonalVisa);

  const editingVisa = useMemo(
    () => (editingVisaId ? personalVisas.find((v) => v.id === editingVisaId) : undefined),
    [editingVisaId, personalVisas],
  );

  const [countryCode, setCountryCode] = useState(
    editingVisa?.countryCode ?? (visaModalCountryCode || 'JPN'),
  );
  const [countryQuery, setCountryQuery] = useState('');
  const [visaType, setVisaType] = useState(editingVisa?.visaType ?? '');
  const [duration, setDuration] = useState(editingVisa?.duration ?? '');
  const [expiryDate, setExpiryDate] = useState(
    editingVisa?.expiryDate ?? defaultExpiryOneYear(),
  );
  const [notes, setNotes] = useState(editingVisa?.notes ?? '');
  const [schengen, setSchengen] = useState(
    editingVisa?.coverage === 'schengen_area',
  );

  const isSchengenCountry = SCHENGEN_COUNTRY_CODES.has(countryCode.toUpperCase());

  const sortedCountries = useMemo(() => {
    const q = countryQuery.trim().toLowerCase();
    return [...countries]
      .filter((c) => {
        if (!q) return true;
        return (
          countryName(c).toLowerCase().includes(q) ||
          c.name.toLowerCase().includes(q) ||
          c.code.toLowerCase().includes(q)
        );
      })
      .sort((a, b) => countryName(a).localeCompare(countryName(b)));
  }, [countries, countryQuery, countryName]);

  const handleSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    if (!countryCode || !expiryDate) return;
    upsertPersonalVisa({
      id: editingVisa?.id,
      countryCode: countryCode.toUpperCase(),
      visaType: visaType.trim() || t.catMyVisa,
      duration: duration.trim(),
      expiryDate,
      effectiveDate: editingVisa?.effectiveDate ?? null,
      notes: notes.trim() || null,
      coverage: isSchengenCountry && schengen ? 'schengen_area' : 'issuing_country',
      attachmentFileNames: editingVisa?.attachmentFileNames,
    });
  };

  return (
    <div
      className="fixed inset-0 z-50 flex items-end justify-center bg-slate-950/60 p-0 backdrop-blur-sm sm:items-center sm:p-4"
      onClick={closeVisaModal}
    >
      <form
        onSubmit={handleSubmit}
        className="glass-panel animate-fade-in-up max-h-[90dvh] w-full max-w-md overflow-y-auto rounded-t-3xl p-5 shadow-2xl sm:rounded-3xl"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between">
          <h2 className="text-lg font-bold text-[var(--wcig-text)]">
            {editingVisa ? t.editVisa : t.addVisaBtn}
          </h2>
          <button
            type="button"
            onClick={closeVisaModal}
            aria-label={t.cancel}
            className="flex h-8 w-8 items-center justify-center rounded-full bg-[var(--wcig-card)] text-[var(--wcig-text-secondary)]"
          >
            <X className="h-4 w-4" />
          </button>
        </div>

        <div className="mt-4 space-y-3.5">
          {/* Country selector */}
          <div>
            <label className="text-xs font-semibold text-[var(--wcig-text-secondary)]">
              {t.visaCountry}
            </label>
            <input
              type="text"
              value={countryQuery}
              onChange={(e) => setCountryQuery(e.target.value)}
              placeholder={t.searchPlaceholder}
              className="mt-1.5 w-full rounded-xl bg-[var(--wcig-card)] px-3 py-2 text-xs text-[var(--wcig-text)] placeholder:text-[var(--wcig-text-secondary)] focus:ring-2 focus:ring-[var(--wcig-ios-blue)]/40 focus:outline-none"
            />
            <select
              value={countryCode}
              onChange={(e) => {
                const next = e.target.value.toUpperCase();
                setCountryCode(next);
                if (SCHENGEN_COUNTRY_CODES.has(next) && !editingVisa) {
                  setSchengen(true);
                }
              }}
              className="mt-1.5 w-full rounded-xl border border-[var(--wcig-border)] bg-[var(--wcig-surface-solid)] px-3 py-2.5 text-sm text-[var(--wcig-text)] focus:ring-2 focus:ring-[var(--wcig-ios-blue)]/40 focus:outline-none"
            >
              {sortedCountries.map((c) => (
                <option key={c.code} value={c.code}>
                  {c.flag} {countryName(c)} ({c.code})
                </option>
              ))}
            </select>
          </div>

          {/* Schengen coverage toggle */}
          {isSchengenCountry && (
            <label className="flex cursor-pointer items-center justify-between gap-3 rounded-2xl bg-[#8CB894]/18 px-3.5 py-2.5">
              <span className="inline-flex items-center gap-2 text-xs font-semibold text-[#3f6f49] dark:text-[#a8d5b0]">
                <ShieldCheck className="h-4 w-4 shrink-0" />
                {t.visaSchengenToggle}
              </span>
              <input
                type="checkbox"
                checked={schengen}
                onChange={(e) => setSchengen(e.target.checked)}
                className="h-4 w-4 accent-[var(--wcig-ios-blue)]"
              />
            </label>
          )}

          {/* Visa type + quick chips */}
          <div>
            <label className="text-xs font-semibold text-[var(--wcig-text-secondary)]">
              {t.visaType}
            </label>
            <input
              type="text"
              value={visaType}
              onChange={(e) => setVisaType(e.target.value)}
              placeholder={t.visaTypePlaceholder}
              className="mt-1.5 w-full rounded-xl bg-[var(--wcig-card)] px-3 py-2.5 text-sm text-[var(--wcig-text)] placeholder:text-[var(--wcig-text-secondary)] focus:ring-2 focus:ring-[var(--wcig-ios-blue)]/40 focus:outline-none"
            />
            <div className="mt-2 flex flex-wrap gap-1.5">
              {t.visaTypeChips.map((chip) => (
                <button
                  key={chip}
                  type="button"
                  onClick={() => setVisaType(chip)}
                  className={`rounded-full px-2.5 py-1 text-[11px] font-medium transition ${
                    visaType === chip
                      ? 'bg-[var(--wcig-ios-blue)] text-white'
                      : 'bg-[var(--wcig-card)] text-[var(--wcig-text-secondary)] hover:bg-[var(--wcig-card-hover)]'
                  }`}
                >
                  {chip}
                </button>
              ))}
            </div>
          </div>

          {/* Expiry & duration */}
          <div className="grid grid-cols-2 gap-3">
            <div>
              <label className="text-xs font-semibold text-[var(--wcig-text-secondary)]">
                {t.visaExpiry} *
              </label>
              <input
                type="date"
                required
                value={expiryDate}
                onChange={(e) => setExpiryDate(e.target.value)}
                className="mt-1.5 w-full rounded-xl bg-[var(--wcig-card)] px-3 py-2.5 text-sm text-[var(--wcig-text)] focus:ring-2 focus:ring-[var(--wcig-ios-blue)]/40 focus:outline-none"
              />
            </div>
            <div>
              <label className="text-xs font-semibold text-[var(--wcig-text-secondary)]">
                {t.visaDuration}
              </label>
              <input
                type="text"
                value={duration}
                onChange={(e) => setDuration(e.target.value)}
                placeholder={t.visaDurationPlaceholder}
                className="mt-1.5 w-full rounded-xl bg-[var(--wcig-card)] px-3 py-2.5 text-sm text-[var(--wcig-text)] placeholder:text-[var(--wcig-text-secondary)] focus:ring-2 focus:ring-[var(--wcig-ios-blue)]/40 focus:outline-none"
              />
            </div>
          </div>

          {/* Notes */}
          <div>
            <label className="text-xs font-semibold text-[var(--wcig-text-secondary)]">
              {t.visaNotes}
            </label>
            <textarea
              rows={2}
              value={notes}
              onChange={(e) => setNotes(e.target.value)}
              className="mt-1.5 w-full resize-none rounded-xl bg-[var(--wcig-card)] px-3 py-2 text-sm text-[var(--wcig-text)] focus:ring-2 focus:ring-[var(--wcig-ios-blue)]/40 focus:outline-none"
            />
          </div>
        </div>

        <div className="mt-5 flex gap-2.5">
          <button
            type="button"
            onClick={closeVisaModal}
            className="flex-1 rounded-2xl bg-[var(--wcig-card)] px-4 py-3 text-sm font-semibold text-[var(--wcig-text)] transition hover:bg-[var(--wcig-card-hover)]"
          >
            {t.cancel}
          </button>
          <button
            type="submit"
            className="flex-1 rounded-2xl bg-[var(--wcig-ios-blue)] px-4 py-3 text-sm font-semibold text-white shadow-sm transition hover:brightness-95"
          >
            {t.save}
          </button>
        </div>
      </form>
    </div>
  );
}
