import { useMemo, useState } from 'react';
import { Check, Search, X } from 'lucide-react';
import { useAppStore } from '../store/useAppStore';
import { useI18n } from '../i18n/useI18n';

interface CountryMultiPickerModalProps {
  mode: 'been' | 'wishlist';
  onClose: () => void;
}

export function CountryMultiPickerModal({ mode, onClose }: CountryMultiPickerModalProps) {
  const { t, countryName } = useI18n();
  const countries = useAppStore((s) => s.countries);
  const visitedCodeSet = useAppStore((s) => s.visitedCodeSet);
  const wishlistCodeSet = useAppStore((s) => s.wishlistCodeSet);
  const toggleBeenCountry = useAppStore((s) => s.toggleBeenCountry);
  const toggleWishlistCountry = useAppStore((s) => s.toggleWishlistCountry);

  const [query, setQuery] = useState('');

  const activeSet = mode === 'been' ? visitedCodeSet : wishlistCodeSet;
  const toggleFn = mode === 'been' ? toggleBeenCountry : toggleWishlistCountry;

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    return [...countries]
      .filter((c) => {
        if (!q) return true;
        return (
          countryName(c).toLowerCase().includes(q) ||
          c.name.toLowerCase().includes(q) ||
          c.code.toLowerCase().includes(q)
        );
      })
      .sort((a, b) => {
        const aOn = activeSet[a.code.toUpperCase()] ? 0 : 1;
        const bOn = activeSet[b.code.toUpperCase()] ? 0 : 1;
        if (aOn !== bOn) return aOn - bOn;
        return countryName(a).localeCompare(countryName(b));
      });
  }, [countries, query, activeSet, countryName]);

  return (
    <div
      className="fixed inset-0 z-50 flex items-end justify-center bg-slate-950/60 backdrop-blur-sm sm:items-center sm:p-4"
      onClick={onClose}
    >
      <div
        className="glass-panel animate-fade-in-up flex h-[82dvh] w-full max-w-md flex-col overflow-hidden rounded-t-3xl shadow-2xl sm:h-[72dvh] sm:rounded-3xl"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="shrink-0 p-4 pb-3">
          <div className="flex items-center justify-between">
            <h2 className="text-lg font-bold text-[var(--wcig-text)]">
              {mode === 'been' ? t.pickerBeenTitle : t.pickerWishlistTitle}
            </h2>
            <button
              type="button"
              onClick={onClose}
              aria-label={t.done}
              className="flex h-8 w-8 items-center justify-center rounded-full bg-[var(--wcig-card)] text-[var(--wcig-text-secondary)]"
            >
              <X className="h-4 w-4" />
            </button>
          </div>

          <div className="relative mt-3">
            <Search className="pointer-events-none absolute top-1/2 left-3 h-4 w-4 -translate-y-1/2 text-[var(--wcig-text-secondary)]" />
            <input
              type="text"
              autoFocus
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              placeholder={t.searchPlaceholder}
              className="w-full rounded-2xl bg-[var(--wcig-card)] py-2.5 pr-4 pl-9 text-sm text-[var(--wcig-text)] placeholder:text-[var(--wcig-text-secondary)] focus:ring-2 focus:ring-[#296B6B]/40 focus:outline-none"
            />
          </div>
        </div>

        <div className="panel-scroll min-h-0 flex-1 space-y-1 overflow-y-auto px-4 pb-4">
          {filtered.map((c) => {
            const code = c.code.toUpperCase();
            const checked = Boolean(activeSet[code]);
            return (
              <button
                key={code}
                type="button"
                onClick={() => toggleFn(code)}
                className={`flex w-full items-center justify-between rounded-2xl px-3 py-2.5 text-left transition active:scale-[0.99] ${
                  checked
                    ? mode === 'been'
                      ? 'bg-amber-500/16'
                      : 'bg-rose-500/14'
                    : 'bg-[var(--wcig-card)] hover:bg-[var(--wcig-card-hover)]'
                }`}
              >
                <div className="flex min-w-0 items-center gap-3">
                  <span className="text-2xl leading-none">{c.flag}</span>
                  <span className="truncate text-sm font-semibold text-[var(--wcig-text)]">
                    {countryName(c)}
                  </span>
                </div>
                <span
                  className={`flex h-6 w-6 shrink-0 items-center justify-center rounded-full border transition ${
                    checked
                      ? mode === 'been'
                        ? 'border-amber-500 bg-amber-500 text-white'
                        : 'border-rose-500 bg-rose-500 text-white'
                      : 'border-[var(--wcig-border)] bg-transparent'
                  }`}
                >
                  {checked && <Check className="h-3.5 w-3.5 stroke-[3]" />}
                </span>
              </button>
            );
          })}
        </div>

        <div className="safe-bottom shrink-0 border-t border-[var(--wcig-border)] p-4">
          <button
            type="button"
            onClick={onClose}
            className="w-full rounded-2xl bg-[#296B6B] px-4 py-3 text-sm font-semibold text-white transition hover:bg-[#215858]"
          >
            {t.done} ({Object.keys(activeSet).length})
          </button>
        </div>
      </div>
    </div>
  );
}
