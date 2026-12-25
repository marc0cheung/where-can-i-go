import { useEffect, useMemo, useRef, useState } from 'react';
import { ShieldCheck, X } from 'lucide-react';
import { SCHENGEN_COUNTRY_CODES, todayLocalYmd } from '../domain/types';
import {
  resolveInitialSchengen,
  sanitizeEffectiveDateOnSave,
  syncSelectedCountryCode,
  validateVisaFormSubmission,
} from '../domain/visaFormUtils';
import { useAppStore } from '../store/useAppStore';
import { useI18n } from '../i18n/useI18n';
import { useAnimatedPresence } from '../hooks/useAnimatedPresence';
import { useModalAccessibility } from '../hooks/useModalAccessibility';

function defaultExpiryOneYear(): string {
  const d = new Date();
  d.setFullYear(d.getFullYear() + 1);
  return todayLocalYmd(d);
}

interface AddVisaModalProps {
  open: boolean;
}

export function AddVisaModal({ open }: AddVisaModalProps) {
  const { t, lang, countryName } = useI18n();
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

  const initialCountryCode = (
    editingVisa?.countryCode ?? (visaModalCountryCode || 'JPN')
  ).toUpperCase();

  const [countryCode, setCountryCode] = useState(initialCountryCode);
  const [countryQuery, setCountryQuery] = useState('');
  const [visaType, setVisaType] = useState(editingVisa?.visaType ?? '');
  const [duration, setDuration] = useState(editingVisa?.duration ?? '');
  const [expiryDate, setExpiryDate] = useState(
    editingVisa?.expiryDate ?? defaultExpiryOneYear(),
  );
  const [notes, setNotes] = useState(editingVisa?.notes ?? '');
  const [schengen, setSchengen] = useState(() =>
    resolveInitialSchengen(initialCountryCode, editingVisa),
  );
  const [expiryError, setExpiryError] = useState(false);

  const dialogRef = useRef<HTMLFormElement | null>(null);
  const expiryInputRef = useRef<HTMLInputElement | null>(null);
  const submittingRef = useRef(false);
  const lastValidCountryCodeRef = useRef(initialCountryCode);

  const { mounted, visible } = useAnimatedPresence(open, 280);
  const { backdropHandlers } = useModalAccessibility({
    open,
    onClose: closeVisaModal,
    containerRef: dialogRef,
  });

  // Reset form fields whenever the modal opens for a new add/edit target
  useEffect(() => {
    if (!open) return;
    const nextCode = (
      editingVisa?.countryCode ?? (visaModalCountryCode || 'JPN')
    ).toUpperCase();
    setCountryCode(nextCode);
    lastValidCountryCodeRef.current = nextCode;
    setCountryQuery('');
    setVisaType(editingVisa?.visaType ?? '');
    setDuration(editingVisa?.duration ?? '');
    setExpiryDate(editingVisa?.expiryDate ?? defaultExpiryOneYear());
    setNotes(editingVisa?.notes ?? '');
    setSchengen(resolveInitialSchengen(nextCode, editingVisa));
    setExpiryError(false);
    submittingRef.current = false;
  }, [open, editingVisa, visaModalCountryCode]);

  const validCountryCodes = useMemo(
    () => new Set(countries.map((c) => c.code.toUpperCase())),
    [countries],
  );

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
      .sort((a, b) => countryName(a).localeCompare(countryName(b), lang));
  }, [countries, countryQuery, countryName, lang]);

  // Keep controlled countryCode synchronized whenever search query filters the <select> options
  useEffect(() => {
    if (!open) return;
    const filteredCodes = sortedCountries.map((c) => c.code);
    const synced = syncSelectedCountryCode(
      filteredCodes,
      countryCode,
      lastValidCountryCodeRef.current,
    );
    if (synced !== countryCode) {
      setCountryCode(synced);
      if (!editingVisa) {
        setSchengen(resolveInitialSchengen(synced));
      } else if (!SCHENGEN_COUNTRY_CODES.has(synced)) {
        setSchengen(false);
      }
    }
  }, [open, sortedCountries, countryCode, editingVisa]);

  const isSchengenCountry = SCHENGEN_COUNTRY_CODES.has(countryCode.toUpperCase());

  const handleSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    if (submittingRef.current) return;

    const validation = validateVisaFormSubmission({
      countryCode,
      expiryDate,
      validCountryCodes,
    });

    if (!validation.ok) {
      if (validation.error === 'expiryDate') {
        setExpiryError(true);
        expiryInputRef.current?.focus();
      }
      return;
    }

    submittingRef.current = true;
    const effectiveDate = sanitizeEffectiveDateOnSave(
      editingVisa?.effectiveDate,
      validation.expiryDate,
    );

    const saved = upsertPersonalVisa({
      id: editingVisa?.id,
      countryCode: validation.countryCode,
      visaType: visaType.trim() || t.catMyVisa,
      duration: duration.trim(),
      expiryDate: validation.expiryDate,
      effectiveDate,
      notes: notes.trim() || null,
      coverage:
        SCHENGEN_COUNTRY_CODES.has(validation.countryCode) && schengen
          ? 'schengen_area'
          : 'issuing_country',
      attachmentFileNames: editingVisa?.attachmentFileNames,
    });

    if (!saved) {
      submittingRef.current = false;
      setExpiryError(true);
    }
  };

  if (!mounted) return null;

  return (
    <div
      className={`fixed inset-0 z-50 flex items-end justify-center bg-black/55 p-0 backdrop-blur-sm transition-opacity duration-[260ms] ease-out sm:items-center sm:p-4 ${
        visible ? 'opacity-100' : 'pointer-events-none opacity-0'
      }`}
      {...backdropHandlers}
    >
      <form
        ref={dialogRef}
        role="dialog"
        aria-modal="true"
        aria-labelledby="add-visa-modal-title"
        tabIndex={-1}
        noValidate
        onSubmit={handleSubmit}
        className={`ios-sheet-surface max-h-[90dvh] w-full max-w-md overflow-y-auto rounded-t-[28px] border border-[var(--wcig-border)] px-5 pt-5 pb-[calc(1.25rem+var(--wcig-sab))] shadow-2xl transition-[opacity,transform] duration-[320ms] ease-[cubic-bezier(0.32,0.72,0,1)] will-change-transform focus:outline-none sm:rounded-[28px] sm:pb-5 ${
          visible ? 'translate-y-0 scale-100 opacity-100' : 'translate-y-7 scale-[0.97] opacity-0'
        }`}
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between">
          <h2 id="add-visa-modal-title" className="text-lg font-bold text-[var(--wcig-text)]">
            {editingVisa ? t.editVisa : t.addVisaBtn}
          </h2>
          <button
            type="button"
            onClick={closeVisaModal}
            aria-label={t.cancel}
            className="flex h-10 w-10 items-center justify-center rounded-full bg-[var(--wcig-card)] text-[var(--wcig-text-secondary)] transition hover:bg-[var(--wcig-card-hover)] focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)]"
          >
            <X className="h-4 w-4" />
          </button>
        </div>

        <div className="mt-4 space-y-3.5">
          {/* Country selector */}
          <div>
            <label
              htmlFor="visa-country-select"
              className="text-xs font-semibold text-[var(--wcig-text-secondary)]"
            >
              {t.visaCountry}
            </label>
            <input
              id="visa-country-search"
              type="text"
              value={countryQuery}
              onChange={(e) => setCountryQuery(e.target.value)}
              placeholder={t.searchPlaceholder}
              aria-label={t.searchPlaceholder}
              className="mt-1.5 w-full rounded-xl bg-[var(--wcig-card)] px-3 py-2 text-xs text-[var(--wcig-text)] placeholder:text-[var(--wcig-text-secondary)] focus:ring-2 focus:ring-[var(--wcig-ios-blue)]/40 focus:outline-none"
            />
            {sortedCountries.length === 0 ? (
              <div className="mt-1.5 rounded-xl border border-[var(--wcig-border)] bg-[var(--wcig-surface-solid)] px-3 py-2.5 text-sm text-[var(--wcig-text-secondary)]">
                {t.noMatchingCountries}
              </div>
            ) : (
              <select
                id="visa-country-select"
                value={countryCode}
                onChange={(e) => {
                  const next = e.target.value.toUpperCase();
                  setCountryCode(next);
                  if (next) lastValidCountryCodeRef.current = next;
                  if (!editingVisa) {
                    setSchengen(resolveInitialSchengen(next));
                  } else if (!SCHENGEN_COUNTRY_CODES.has(next)) {
                    setSchengen(false);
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
            )}
          </div>

          {/* Schengen coverage toggle */}
          {isSchengenCountry && (
            <label
              htmlFor="visa-schengen-toggle"
              className="flex cursor-pointer items-center justify-between gap-3 rounded-2xl bg-[#8CB894]/18 px-3.5 py-2.5"
            >
              <span className="inline-flex items-center gap-2 text-xs font-semibold text-[#3f6f49] dark:text-[#a8d5b0]">
                <ShieldCheck className="h-4 w-4 shrink-0" />
                {t.visaSchengenToggle}
              </span>
              <input
                id="visa-schengen-toggle"
                type="checkbox"
                checked={schengen}
                onChange={(e) => setSchengen(e.target.checked)}
                className="h-4 w-4 accent-[var(--wcig-ios-blue)]"
              />
            </label>
          )}

          {/* Visa type + quick chips */}
          <div>
            <label
              htmlFor="visa-type-input"
              className="text-xs font-semibold text-[var(--wcig-text-secondary)]"
            >
              {t.visaType}
            </label>
            <input
              id="visa-type-input"
              type="text"
              maxLength={100}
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
                  aria-pressed={visaType === chip}
                  onClick={() => setVisaType(chip)}
                  className={`min-h-[34px] rounded-full px-3 py-1.5 text-xs font-medium transition focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)] ${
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
          <div className="grid grid-cols-1 gap-3 min-[380px]:grid-cols-2">
            <div className="min-w-0">
              <label
                htmlFor="visa-expiry-input"
                className="text-xs font-semibold text-[var(--wcig-text-secondary)]"
              >
                {t.visaExpiry} *
              </label>
              <input
                ref={expiryInputRef}
                id="visa-expiry-input"
                type="date"
                required
                value={expiryDate}
                aria-invalid={expiryError}
                aria-describedby={expiryError ? 'visa-expiry-error' : undefined}
                onChange={(e) => {
                  setExpiryDate(e.target.value);
                  if (expiryError) setExpiryError(false);
                }}
                className={`mt-1.5 box-border h-11 w-full min-w-0 max-w-full overflow-hidden rounded-xl bg-[var(--wcig-card)] px-3 text-sm text-[var(--wcig-text)] focus:ring-2 focus:outline-none ${
                  expiryError
                    ? 'ring-2 ring-rose-500 focus:ring-rose-500'
                    : 'focus:ring-[var(--wcig-ios-blue)]/40'
                }`}
              />
              {expiryError && (
                <p
                  id="visa-expiry-error"
                  role="alert"
                  className="mt-1 text-xs font-medium text-rose-500"
                >
                  {t.invalidExpiryDate}
                </p>
              )}
            </div>
            <div className="min-w-0">
              <label
                htmlFor="visa-duration-input"
                className="text-xs font-semibold text-[var(--wcig-text-secondary)]"
              >
                {t.visaDuration}
              </label>
              <input
                id="visa-duration-input"
                type="text"
                maxLength={60}
                value={duration}
                onChange={(e) => setDuration(e.target.value)}
                placeholder={t.visaDurationPlaceholder}
                className="mt-1.5 box-border h-11 w-full min-w-0 max-w-full rounded-xl bg-[var(--wcig-card)] px-3 text-sm text-[var(--wcig-text)] placeholder:text-[var(--wcig-text-secondary)] focus:ring-2 focus:ring-[var(--wcig-ios-blue)]/40 focus:outline-none"
              />
            </div>
          </div>

          {/* Notes */}
          <div>
            <label
              htmlFor="visa-notes-input"
              className="text-xs font-semibold text-[var(--wcig-text-secondary)]"
            >
              {t.visaNotes}
            </label>
            <textarea
              id="visa-notes-input"
              rows={2}
              maxLength={500}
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
            className="flex-1 rounded-2xl bg-[var(--wcig-card)] px-4 py-3 text-sm font-semibold text-[var(--wcig-text)] transition hover:bg-[var(--wcig-card-hover)] focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)]"
          >
            {t.cancel}
          </button>
          <button
            type="submit"
            disabled={!countryCode}
            className="flex-1 rounded-2xl bg-[var(--wcig-ios-blue)] px-4 py-3 text-sm font-semibold text-white shadow-sm transition hover:brightness-95 focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)] focus-visible:ring-offset-2 disabled:opacity-45"
          >
            {t.save}
          </button>
        </div>
      </form>
    </div>
  );
}
