import { useEffect, useMemo, useState } from 'react';
import { createPortal } from 'react-dom';
import { Check, Search, X } from 'lucide-react';
import { useAppStore } from '../store/useAppStore';
import { useI18n } from '../i18n/useI18n';

import { useAnimatedPresence } from '../hooks/useAnimatedPresence';

interface CountryPickerModalProps {
  mode: 'been' | 'wishlist' | null;
  onClose: () => void;
}

/** Single-select country picker rendered in a document.body portal above the tab bar (matches CountryPickerSheet.swift). */
export function CountryPickerModal({ mode, onClose }: CountryPickerModalProps) {
  const { t, countryName } = useI18n();
  const countries = useAppStore((s) => s.countries);
  const visitedCodeSet = useAppStore((s) => s.visitedCodeSet);
  const wishlistCodeSet = useAppStore((s) => s.wishlistCodeSet);
  const addVisitForCountry = useAppStore((s) => s.addVisitForCountry);
  const toggleWishlistCountry = useAppStore((s) => s.toggleWishlistCountry);

  const [query, setQuery] = useState('');
  const [lastMode, setLastMode] = useState<'been' | 'wishlist'>(mode ?? 'been');

  useEffect(() => {
    if (mode) {
      setLastMode(mode);
      setQuery('');
    }
  }, [mode]);

  const { mounted, visible } = useAnimatedPresence(mode !== null, 280);

  useEffect(() => {
    if (!mode) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') onClose();
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [mode, onClose]);

  const activeMode = mode ?? lastMode;
  const markedSet = activeMode === 'been' ? visitedCodeSet : wishlistCodeSet;

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    return [...countries]
      .filter((c) => {
        if (!q) return true;
        return (
          countryName(c).toLowerCase().includes(q) ||
          c.name.toLowerCase().includes(q) ||
          c.code.toLowerCase().includes(q) ||
          c.iso2.toLowerCase().includes(q)
        );
      })
      .sort((a, b) => countryName(a).localeCompare(countryName(b)));
  }, [countries, query, countryName]);

  const handleSelect = (code: string) => {
    const normalized = code.toUpperCase();
    if (activeMode === 'been') {
      addVisitForCountry(normalized);
    } else if (!wishlistCodeSet[normalized]) {
      toggleWishlistCountry(normalized);
    }
    onClose();
  };

  if (!mounted) return null;

  return createPortal(
    <div
      className={`fixed inset-0 z-[70] flex items-end justify-center bg-black/50 backdrop-blur-sm transition-opacity duration-[260ms] ease-out sm:items-center sm:p-4 ${
        visible ? 'opacity-100' : 'pointer-events-none opacity-0'
      }`}
      onClick={onClose}
    >
      <div
        className={`ios-sheet-surface flex h-[86dvh] w-full max-w-md flex-col overflow-hidden rounded-t-[28px] border border-[var(--wcig-border)] shadow-2xl transition-[opacity,transform] duration-[320ms] ease-[cubic-bezier(0.32,0.72,0,1)] will-change-transform sm:h-[74dvh] sm:rounded-[28px] ${
          visible ? 'translate-y-0 scale-100 opacity-100' : 'translate-y-7 scale-[0.97] opacity-0'
        }`}
        onClick={(e) => e.stopPropagation()}
      >
        <div className="shrink-0 px-5 pt-4 pb-3">
          <div className="flex items-center justify-between">
            <h2 className="text-[19px] font-bold text-[var(--wcig-text)]">
              {activeMode === 'been' ? t.logAVisit : t.addWishlistBtn}
            </h2>
            <button
              type="button"
              onClick={onClose}
              aria-label={t.close}
              className="flex h-8 w-8 items-center justify-center rounded-full bg-[var(--wcig-card)] text-[var(--wcig-text-secondary)] hover:bg-[var(--wcig-card-hover)] focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)]"
            >
              <X className="h-4 w-4" />
            </button>
          </div>

          <div className="relative mt-3">
            <Search className="pointer-events-none absolute top-1/2 left-3.5 h-4 w-4 -translate-y-1/2 text-[var(--wcig-text-secondary)]" />
            <input
              type="text"
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              placeholder={t.searchPlaceholder}
              enterKeyHint="search"
              className="h-11 w-full rounded-2xl bg-[var(--wcig-card)] pr-4 pl-10 text-[15px] text-[var(--wcig-text)] placeholder:text-[var(--wcig-text-secondary)] focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)]/40"
            />
          </div>
        </div>

        <div
          className="panel-scroll min-h-0 flex-1 touch-pan-y space-y-1 overflow-y-auto px-4 pb-[max(20px,env(safe-area-inset-bottom))]"
          style={{ WebkitOverflowScrolling: 'touch' }}
          onTouchMove={() => {
            if (document.activeElement instanceof HTMLInputElement) {
              document.activeElement.blur();
            }
          }}
        >
          {filtered.length === 0 ? (
            <div className="py-12 text-center text-sm text-[var(--wcig-text-secondary)]">
              {t.noMatchingCountries}
            </div>
          ) : (
            filtered.map((c) => {
              const code = c.code.toUpperCase();
              const alreadyMarked = Boolean(markedSet[code]);
              return (
                <button
                  key={code}
                  type="button"
                  onClick={() => handleSelect(code)}
                  className="flex w-full items-center justify-between rounded-2xl bg-[var(--wcig-card)] px-3.5 py-3 text-left transition hover:bg-[var(--wcig-card-hover)] focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)] active:scale-[0.99]"
                >
                  <div className="flex min-w-0 items-center gap-3">
                    <span className="text-[24px] leading-none">{c.flag}</span>
                    <span className="truncate text-[15px] font-semibold text-[var(--wcig-text)]">
                      {countryName(c)}
                    </span>
                  </div>
                  {alreadyMarked && (
                    <Check className="h-4 w-4 shrink-0 text-[var(--wcig-ios-blue)] stroke-[2.5]" />
                  )}
                </button>
              );
            })
          )}
        </div>
      </div>
    </div>,
    document.body,
  );
}
