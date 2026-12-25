import { useEffect, useRef, useState } from 'react';
import {
  Check,
  CreditCard,
  ExternalLink,
  Heart,
  MapPinCheck,
  MoreHorizontal,
  X,
} from 'lucide-react';
import { buildSearchUrl } from '../domain/types';
import { tokenizeTextWithSafeLinks } from '../domain/urlUtils';
import { useAnimatedPresence } from '../hooks/useAnimatedPresence';
import { useIsDesktop } from '../hooks/useIsDesktop';
import { useI18n } from '../i18n/useI18n';
import { useAppStore } from '../store/useAppStore';
import { getDesktopPanelHeight } from './AdaptivePanel';

function renderTextWithLinks(text: string) {
  const tokens = tokenizeTextWithSafeLinks(text);
  return tokens.map((token, idx) => {
    if (token.type === 'link' && token.href) {
      return (
        <a
          key={idx}
          href={token.href}
          target="_blank"
          rel="noopener noreferrer"
          className="inline-flex max-w-full items-center gap-0.5 break-all text-[var(--wcig-ios-blue)] underline underline-offset-2"
        >
          <span>{token.value.replace(/^https?:\/\//i, '').slice(0, 34)}</span>
          <ExternalLink className="inline h-3 w-3 shrink-0" aria-hidden="true" />
        </a>
      );
    }
    return <span key={idx}>{token.value}</span>;
  });
}

/** Dark smoked Liquid Glass floating card matching CountryDetailCard.swift */
export function CountryDetailCard() {
  const { t, countryName, formatDate } = useI18n();
  const isDesktop = useIsDesktop();

  const code = useAppStore((s) => s.selectedCountryCode);
  const countryByCode = useAppStore((s) => s.countryByCode);
  const defaultVisaByCode = useAppStore((s) => s.defaultVisaByCode);
  const categoryByCode = useAppStore((s) => s.categoryByCode);
  const sourceVisaByCode = useAppStore((s) => s.sourceVisaByCode);
  const visitedCodeSet = useAppStore((s) => s.visitedCodeSet);
  const wishlistCodeSet = useAppStore((s) => s.wishlistCodeSet);
  const searchEngine = useAppStore((s) => s.preferences.searchEngine);

  const selectCountry = useAppStore((s) => s.selectCountry);
  const toggleBeenCountry = useAppStore((s) => s.toggleBeenCountry);
  const toggleWishlistCountry = useAppStore((s) => s.toggleWishlistCountry);
  const openAddVisaModal = useAppStore((s) => s.openAddVisaModal);
  const sheetDetent = useAppStore((s) => s.sheetDetent);
  const desktopDetent = useAppStore((s) => s.desktopDetent);
  const setDetailCardHeight = useAppStore((s) => s.setDetailCardHeight);

  const [expanded, setExpanded] = useState(false);
  const [lastCode, setLastCode] = useState<string | null>(code);
  const [safeBottom, setSafeBottom] = useState(0);
  const [viewportH, setViewportH] = useState(() =>
    typeof window !== 'undefined' ? window.innerHeight : 800,
  );

  const cardRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    if (code) setLastCode(code);
  }, [code]);

  useEffect(() => {
    const sync = () => {
      setViewportH(window.innerHeight);
      const sab =
        parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--wcig-sab')) || 0;
      setSafeBottom(sab);
    };
    sync();
    window.addEventListener('resize', sync);
    window.addEventListener('orientationchange', sync);
    return () => {
      window.removeEventListener('resize', sync);
      window.removeEventListener('orientationchange', sync);
    };
  }, []);

  useEffect(() => {
    setExpanded(false);
  }, [code]);

  const isOpen = Boolean(code) && (isDesktop || sheetDetent !== 'high');
  const { mounted, visible } = useAnimatedPresence(isOpen, 300);

  const displayCode = code ?? lastCode;
  const country = displayCode ? countryByCode[displayCode] : undefined;

  // Report measured card height to store so HomeButton tracks above it without collision
  useEffect(() => {
    if (!isOpen || !mounted || !country) {
      setDetailCardHeight(0);
      return;
    }

    const node = cardRef.current;
    if (!node) return;

    const reportHeight = () => {
      const rect = node.getBoundingClientRect();
      setDetailCardHeight(rect.height);
    };

    reportHeight();

    if (typeof ResizeObserver === 'undefined') {
      return () => setDetailCardHeight(0);
    }

    const observer = new ResizeObserver((entries) => {
      const entry = entries[0];
      if (!entry) return;
      const boxHeight = entry.borderBoxSize?.[0]?.blockSize ?? node.getBoundingClientRect().height;
      setDetailCardHeight(boxHeight);
    });
    observer.observe(node);

    return () => {
      observer.disconnect();
      setDetailCardHeight(0);
    };
  }, [isOpen, mounted, country, displayCode, setDetailCardHeight]);

  if (!mounted || !displayCode || !country) return null;

  const entry = defaultVisaByCode[displayCode];
  const category = categoryByCode[displayCode] ?? 'visa_required';
  const sourceVisa = sourceVisaByCode[displayCode];
  const isBeen = Boolean(visitedCodeSet[displayCode]);
  const isWish = Boolean(wishlistCodeSet[displayCode]);

  const searchQuery = countryName(country);
  const searchUrl = buildSearchUrl(searchEngine, searchQuery);

  const durationText = sourceVisa?.duration || entry?.duration || null;
  const schengenIssuer =
    sourceVisa?.coverage === 'schengen_area'
      ? countryByCode[sourceVisa.countryCode.toUpperCase()]
        ? countryName(countryByCode[sourceVisa.countryCode.toUpperCase()])
        : sourceVisa.countryCode
      : null;

  // Anchor right above bottom sheet on mobile (12px gap, accounting for iPhone Home Indicator)
  const mobileBottomPx = (sheetDetent === 'low' ? 104 : 286) + safeBottom + 12;
  const desktopStackedAbove = desktopDetent !== 'high';
  const desktopBottomPx = desktopStackedAbove
    ? 16 + getDesktopPanelHeight(desktopDetent, viewportH) + 12
    : 16;

  return (
    <div
      className={`pointer-events-none fixed z-40 transition-[bottom,left,width] duration-[440ms] ease-[cubic-bezier(0.32,0.72,0,1)] ${
        isDesktop
          ? desktopStackedAbove
            ? 'left-4'
            : 'left-[420px]'
          : 'right-3 left-3 flex justify-center'
      }`}
      style={{ bottom: `${isDesktop ? desktopBottomPx : mobileBottomPx}px` }}
    >
      <div
        ref={cardRef}
        className={`rounded-[26px] border border-black/10 bg-white/90 px-4 py-3.5 text-black shadow-[0_16px_44px_rgba(0,0,0,0.22)] backdrop-blur-2xl transition-[opacity,transform] duration-[300ms] ease-[cubic-bezier(0.32,0.72,0,1)] will-change-transform dark:border-white/15 dark:bg-[#1C1C1E]/88 dark:text-white dark:shadow-[0_16px_48px_rgba(0,0,0,0.5)] ${
          visible
            ? 'pointer-events-auto translate-y-0 scale-100 opacity-100'
            : 'pointer-events-none translate-y-4 scale-[0.96] opacity-0'
        } ${
          isDesktop
            ? desktopStackedAbove
              ? 'w-[390px]'
              : 'w-[min(356px,calc(100vw-488px))]'
            : 'w-full max-w-md'
        }`}
      >
        {/* Main summary row matching CountryDetailCard.swift */}
        <div className="flex items-center gap-3.5">
          <button
            type="button"
            onClick={() => setExpanded((e) => !e)}
            aria-expanded={expanded}
            className="flex min-w-0 flex-1 items-center gap-3.5 text-left"
          >
            <span className="shrink-0 text-[42px] leading-none">{country.flag}</span>
            <div className="min-w-0">
              <h2 className="truncate text-[18px] font-bold leading-tight text-black dark:text-white">
                {countryName(country)}
              </h2>
              <p className="mt-0.5 truncate text-[13px] text-black/65 dark:text-white/80">
                {schengenIssuer
                  ? `${t.visaSchengenBadge} · ${schengenIssuer}`
                  : t.categoryLabels[category]}
              </p>
              {durationText && (
                <p className="truncate text-[13px] text-black/60 dark:text-white/75">
                  {durationText}
                </p>
              )}
              {sourceVisa && (
                <p className="text-[11px] text-black/50 dark:text-white/65">
                  {t.visaExpiry}: {formatDate(sourceVisa.expiryDate)}
                </p>
              )}
            </div>
          </button>

          <div className="flex shrink-0 items-center gap-1.5">
            <button
              type="button"
              onClick={() => setExpanded((e) => !e)}
              aria-label={t.countryActions}
              aria-expanded={expanded}
              className={`flex h-9 w-9 items-center justify-center rounded-full transition-[background-color,transform,color] duration-200 active:scale-95 ${
                expanded
                  ? 'scale-105 bg-[var(--wcig-ios-blue)] text-white'
                  : 'bg-black/[0.07] text-black/80 hover:bg-black/[0.12] dark:bg-white/16 dark:text-white dark:hover:bg-white/24'
              }`}
            >
              <MoreHorizontal className="h-4 w-4" aria-hidden="true" />
            </button>
            <button
              type="button"
              onClick={() => selectCountry(null)}
              aria-label={t.close}
              className="flex h-9 w-9 items-center justify-center rounded-full bg-black/[0.07] text-black/65 transition hover:bg-black/[0.12] active:scale-95 dark:bg-white/16 dark:text-white/80 dark:hover:bg-white/24"
            >
              <X className="h-4 w-4" aria-hidden="true" />
            </button>
          </div>
        </div>

        {/* Compact glass action strip */}
        <div className="mt-3 grid grid-cols-4 gap-1.5">
          <button
            type="button"
            onClick={() => toggleBeenCountry(displayCode)}
            className={`flex min-h-[44px] min-w-0 flex-col items-center justify-center gap-0.5 rounded-2xl px-1.5 py-2 text-[10.5px] font-semibold transition active:scale-95 ${
              isBeen
                ? 'bg-amber-500 text-white'
                : 'bg-black/[0.06] text-black/85 hover:bg-black/[0.11] dark:bg-white/12 dark:text-white/90 dark:hover:bg-white/20'
            }`}
          >
            {isBeen ? (
              <Check className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
            ) : (
              <MapPinCheck className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
            )}
            <span className="w-full max-w-full truncate text-center">
              {isBeen ? t.beenActive : t.markBeen}
            </span>
          </button>

          <button
            type="button"
            onClick={() => toggleWishlistCountry(displayCode)}
            className={`flex min-h-[44px] min-w-0 flex-col items-center justify-center gap-0.5 rounded-2xl px-1.5 py-2 text-[10.5px] font-semibold transition active:scale-95 ${
              isWish
                ? 'bg-rose-500 text-white'
                : 'bg-black/[0.06] text-black/85 hover:bg-black/[0.11] dark:bg-white/12 dark:text-white/90 dark:hover:bg-white/20'
            }`}
          >
            <Heart
              className={`h-3.5 w-3.5 shrink-0 ${isWish ? 'fill-current' : ''}`}
              aria-hidden="true"
            />
            <span className="w-full max-w-full truncate text-center">
              {isWish ? t.inWishlist : t.addWishlist}
            </span>
          </button>

          <button
            type="button"
            onClick={() => openAddVisaModal(displayCode)}
            className="flex min-h-[44px] min-w-0 flex-col items-center justify-center gap-0.5 rounded-2xl bg-black/[0.06] px-1.5 py-2 text-[10.5px] font-semibold text-black/85 transition hover:bg-black/[0.11] active:scale-95 dark:bg-white/12 dark:text-white/90 dark:hover:bg-white/20"
          >
            <CreditCard className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
            <span className="w-full max-w-full truncate text-center">{t.addVisa}</span>
          </button>

          <a
            href={searchUrl}
            target="_blank"
            rel="noopener noreferrer"
            className="flex min-h-[44px] min-w-0 flex-col items-center justify-center gap-0.5 rounded-2xl bg-black/[0.06] px-1.5 py-2 text-[10.5px] font-semibold text-black/85 transition hover:bg-black/[0.11] active:scale-95 dark:bg-white/12 dark:text-white/90 dark:hover:bg-white/20"
          >
            <ExternalLink className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
            <span className="w-full max-w-full truncate text-center">{t.searchWeb}</span>
          </a>
        </div>

        {/* Smooth accordion policy remark & personal visa notes drawer */}
        <div
          className={`grid transition-[grid-template-rows,opacity,margin] duration-[320ms] ease-[cubic-bezier(0.32,0.72,0,1)] ${
            expanded ? 'mt-2.5 grid-rows-[1fr] opacity-100' : 'mt-0 grid-rows-[0fr] opacity-0'
          }`}
          aria-hidden={!expanded}
          inert={!expanded}
        >
          <div className="overflow-hidden">
            <div className="panel-scroll max-h-[38dvh] space-y-2 overflow-y-auto border-t border-black/10 pt-2.5 text-xs leading-relaxed break-words text-black/65 dark:border-white/12 dark:text-white/75">
              {sourceVisa?.notes && (
                <div className="rounded-xl bg-black/[0.04] px-2.5 py-2 dark:bg-white/[0.06]">
                  <span className="font-semibold text-black/80 dark:text-white/90">
                    {t.notesLabel}:{' '}
                  </span>
                  <span className="break-words">{renderTextWithLinks(sourceVisa.notes)}</span>
                </div>
              )}
              <div className="break-words">
                {entry?.remark ? renderTextWithLinks(entry.remark) : t.noEntryData}
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
