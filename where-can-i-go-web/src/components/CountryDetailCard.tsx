import { useEffect, useState } from 'react';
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
import { useAppStore } from '../store/useAppStore';
import { useI18n } from '../i18n/useI18n';
import { useAnimatedPresence } from '../hooks/useAnimatedPresence';
import { getDesktopPanelHeight } from './AdaptivePanel';

function renderTextWithLinks(text: string) {
  const parts = text.split(/(https?:\/\/[^\s]+)/g);
  return parts.map((part, idx) => {
    if (/^https?:\/\//.test(part)) {
      return (
        <a
          key={idx}
          href={part}
          target="_blank"
          rel="noopener noreferrer"
          className="inline-flex items-center gap-0.5 text-[var(--wcig-ios-blue)] underline underline-offset-2"
        >
          {part.replace(/^https?:\/\//, '').slice(0, 34)}
          <ExternalLink className="inline h-3 w-3 shrink-0" />
        </a>
      );
    }
    return <span key={idx}>{part}</span>;
  });
}

/** Dark smoked Liquid Glass floating card matching CountryDetailCard.swift */
export function CountryDetailCard() {
  const { t, countryName, formatDate } = useI18n();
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

  const [expanded, setExpanded] = useState(false);
  const [lastCode, setLastCode] = useState<string | null>(code);
  const [safeBottom, setSafeBottom] = useState(0);
  const [viewportH, setViewportH] = useState(() =>
    typeof window !== 'undefined' ? window.innerHeight : 800,
  );
  const [isDesktop, setIsDesktop] = useState(() =>
    typeof window !== 'undefined' ? window.innerWidth >= 768 : true,
  );

  useEffect(() => {
    if (code) setLastCode(code);
  }, [code]);

  useEffect(() => {
    const sync = () => {
      setIsDesktop(window.innerWidth >= 768);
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
  if (!mounted || !displayCode) return null;

  const country = countryByCode[displayCode];
  if (!country) return null;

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
        className={`rounded-[26px] border border-black/10 bg-white/90 px-4 py-3.5 text-black shadow-[0_16px_44px_rgba(0,0,0,0.22)] backdrop-blur-2xl transition-[opacity,transform] duration-[300ms] ease-[cubic-bezier(0.32,0.72,0,1)] will-change-transform dark:border-white/15 dark:bg-[#1C1C1E]/88 dark:text-white dark:shadow-[0_16px_48px_rgba(0,0,0,0.5)] ${
          visible
            ? 'pointer-events-auto translate-y-0 scale-100 opacity-100'
            : 'pointer-events-none translate-y-4 scale-[0.96] opacity-0'
        } ${
          isDesktop ? (desktopStackedAbove ? 'w-[390px]' : 'w-[356px]') : 'w-full max-w-md'
        }`}
      >
        {/* Main summary row matching CountryDetailCard.swift */}
        <div className="flex items-center gap-3.5">
          <button
            type="button"
            onClick={() => setExpanded((e) => !e)}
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
                <p className="truncate text-[13px] text-black/60 dark:text-white/75">{durationText}</p>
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
              aria-label="Country actions"
              aria-expanded={expanded}
              className={`flex h-8 w-8 items-center justify-center rounded-full transition-[background-color,transform,color] duration-200 active:scale-95 ${
                expanded
                  ? 'scale-105 bg-[var(--wcig-ios-blue)] text-white'
                  : 'bg-black/[0.07] text-black/80 hover:bg-black/[0.12] dark:bg-white/16 dark:text-white dark:hover:bg-white/24'
              }`}
            >
              <MoreHorizontal className="h-4 w-4" />
            </button>
            <button
              type="button"
              onClick={() => selectCountry(null)}
              aria-label={t.close}
              className="flex h-8 w-8 items-center justify-center rounded-full bg-black/[0.07] text-black/65 transition hover:bg-black/[0.12] active:scale-95 dark:bg-white/16 dark:text-white/80 dark:hover:bg-white/24"
            >
              <X className="h-4 w-4" />
            </button>
          </div>
        </div>

        {/* Compact glass action strip */}
        <div className="mt-3 grid grid-cols-4 gap-1.5">
          <button
            type="button"
            onClick={() => toggleBeenCountry(displayCode)}
            className={`flex flex-col items-center justify-center gap-0.5 rounded-2xl px-1 py-2 text-[10.5px] font-semibold transition active:scale-95 ${
              isBeen
                ? 'bg-amber-500 text-white'
                : 'bg-black/[0.06] text-black/85 hover:bg-black/[0.11] dark:bg-white/12 dark:text-white/90 dark:hover:bg-white/20'
            }`}
          >
            {isBeen ? <Check className="h-3.5 w-3.5" /> : <MapPinCheck className="h-3.5 w-3.5" />}
            <span className="truncate">{isBeen ? t.beenActive : t.markBeen}</span>
          </button>

          <button
            type="button"
            onClick={() => toggleWishlistCountry(displayCode)}
            className={`flex flex-col items-center justify-center gap-0.5 rounded-2xl px-1 py-2 text-[10.5px] font-semibold transition active:scale-95 ${
              isWish
                ? 'bg-rose-500 text-white'
                : 'bg-black/[0.06] text-black/85 hover:bg-black/[0.11] dark:bg-white/12 dark:text-white/90 dark:hover:bg-white/20'
            }`}
          >
            <Heart className={`h-3.5 w-3.5 ${isWish ? 'fill-current' : ''}`} />
            <span className="truncate">{isWish ? t.inWishlist : t.addWishlist}</span>
          </button>

          <button
            type="button"
            onClick={() => openAddVisaModal(displayCode)}
            className="flex flex-col items-center justify-center gap-0.5 rounded-2xl bg-black/[0.06] px-1 py-2 text-[10.5px] font-semibold text-black/85 transition hover:bg-black/[0.11] active:scale-95 dark:bg-white/12 dark:text-white/90 dark:hover:bg-white/20"
          >
            <CreditCard className="h-3.5 w-3.5" />
            <span className="truncate">{t.addVisa}</span>
          </button>

          <a
            href={searchUrl}
            target="_blank"
            rel="noopener noreferrer"
            className="flex flex-col items-center justify-center gap-0.5 rounded-2xl bg-black/[0.06] px-1 py-2 text-[10.5px] font-semibold text-black/85 transition hover:bg-black/[0.11] active:scale-95 dark:bg-white/12 dark:text-white/90 dark:hover:bg-white/20"
          >
            <ExternalLink className="h-3.5 w-3.5" />
            <span className="truncate">{t.searchWeb}</span>
          </a>
        </div>

        {/* Smooth accordion policy remark drawer */}
        <div
          className={`grid transition-[grid-template-rows,opacity,margin] duration-[320ms] ease-[cubic-bezier(0.32,0.72,0,1)] ${
            expanded ? 'mt-2.5 grid-rows-[1fr] opacity-100' : 'mt-0 grid-rows-[0fr] opacity-0'
          }`}
          aria-hidden={!expanded}
        >
          <div className="overflow-hidden">
            <div className="border-t border-black/10 pt-2.5 text-xs leading-relaxed text-black/65 dark:border-white/12 dark:text-white/75">
              {entry?.remark ? renderTextWithLinks(entry.remark) : t.noEntryData}
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
