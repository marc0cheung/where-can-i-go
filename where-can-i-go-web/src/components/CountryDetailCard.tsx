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
          className="inline-flex items-center gap-0.5 text-sky-300 underline underline-offset-2"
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
  const desktopCollapsed = useAppStore((s) => s.desktopCollapsed);

  const [expanded, setExpanded] = useState(false);
  const [isDesktop, setIsDesktop] = useState(() =>
    typeof window !== 'undefined' ? window.innerWidth >= 768 : true,
  );

  useEffect(() => {
    const onResize = () => setIsDesktop(window.innerWidth >= 768);
    window.addEventListener('resize', onResize);
    return () => window.removeEventListener('resize', onResize);
  }, []);

  useEffect(() => {
    setExpanded(false);
  }, [code]);

  if (!code) return null;
  // Match ContentView.swift: hide mobile detail card when sheet is fully expanded
  if (!isDesktop && sheetDetent === 'high') return null;

  const country = countryByCode[code];
  if (!country) return null;

  const entry = defaultVisaByCode[code];
  const category = categoryByCode[code] ?? 'visa_required';
  const sourceVisa = sourceVisaByCode[code];
  const isBeen = Boolean(visitedCodeSet[code]);
  const isWish = Boolean(wishlistCodeSet[code]);

  const searchQuery = countryName(country);
  const searchUrl = buildSearchUrl(searchEngine, searchQuery);

  const durationText = sourceVisa?.duration || entry?.duration || null;
  const schengenIssuer =
    sourceVisa?.coverage === 'schengen_area'
      ? countryByCode[sourceVisa.countryCode.toUpperCase()]
        ? countryName(countryByCode[sourceVisa.countryCode.toUpperCase()])
        : sourceVisa.countryCode
      : null;

  // Anchor right above bottom sheet on mobile (12px gap) and bottom-leading on desktop
  const mobileBottomPx = sheetDetent === 'low' ? 116 : 298;

  return (
    <div
      className={`pointer-events-none fixed z-40 transition-[bottom,left] duration-300 ease-[cubic-bezier(0.22,1,0.36,1)] ${
        isDesktop
          ? desktopCollapsed
            ? 'bottom-[108px] left-4'
            : 'bottom-4 left-[420px]'
          : 'right-3 left-3 flex justify-center'
      }`}
      style={!isDesktop ? { bottom: `${mobileBottomPx}px` } : undefined}
    >
      <div
        className={`animate-fade-in-up pointer-events-auto rounded-[26px] border border-white/15 bg-[#161820]/84 px-4 py-3.5 text-white shadow-[0_16px_48px_rgba(0,0,0,0.48)] backdrop-blur-2xl ${
          isDesktop ? (desktopCollapsed ? 'w-[390px]' : 'w-[356px]') : 'w-full max-w-md'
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
              <h2 className="truncate text-[18px] font-bold leading-tight text-white">
                {countryName(country)}
              </h2>
              <p className="mt-0.5 truncate text-[13px] text-white/80">
                {schengenIssuer
                  ? `${t.visaSchengenBadge} · ${schengenIssuer}`
                  : t.categoryLabels[category]}
              </p>
              {durationText && (
                <p className="truncate text-[13px] text-white/75">{durationText}</p>
              )}
              {sourceVisa && (
                <p className="text-[11px] text-white/65">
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
              className="flex h-8 w-8 items-center justify-center rounded-full bg-white/16 text-white transition hover:bg-white/24 active:scale-95"
            >
              <MoreHorizontal className="h-4 w-4" />
            </button>
            <button
              type="button"
              onClick={() => selectCountry(null)}
              aria-label={t.close}
              className="flex h-8 w-8 items-center justify-center rounded-full bg-white/16 text-white/80 transition hover:bg-white/24 active:scale-95"
            >
              <X className="h-4 w-4" />
            </button>
          </div>
        </div>

        {/* Compact smoked-glass action strip */}
        <div className="mt-3 grid grid-cols-4 gap-1.5">
          <button
            type="button"
            onClick={() => toggleBeenCountry(code)}
            className={`flex flex-col items-center justify-center gap-0.5 rounded-2xl px-1 py-2 text-[10.5px] font-semibold transition active:scale-95 ${
              isBeen
                ? 'bg-amber-500 text-white'
                : 'bg-white/12 text-white/90 hover:bg-white/20'
            }`}
          >
            {isBeen ? <Check className="h-3.5 w-3.5" /> : <MapPinCheck className="h-3.5 w-3.5" />}
            <span className="truncate">{isBeen ? t.beenActive : t.markBeen}</span>
          </button>

          <button
            type="button"
            onClick={() => toggleWishlistCountry(code)}
            className={`flex flex-col items-center justify-center gap-0.5 rounded-2xl px-1 py-2 text-[10.5px] font-semibold transition active:scale-95 ${
              isWish
                ? 'bg-rose-500 text-white'
                : 'bg-white/12 text-white/90 hover:bg-white/20'
            }`}
          >
            <Heart className={`h-3.5 w-3.5 ${isWish ? 'fill-current' : ''}`} />
            <span className="truncate">{isWish ? t.inWishlist : t.addWishlist}</span>
          </button>

          <button
            type="button"
            onClick={() => openAddVisaModal(code)}
            className="flex flex-col items-center justify-center gap-0.5 rounded-2xl bg-white/12 px-1 py-2 text-[10.5px] font-semibold text-white/90 transition hover:bg-white/20 active:scale-95"
          >
            <CreditCard className="h-3.5 w-3.5" />
            <span className="truncate">{t.addVisa}</span>
          </button>

          <a
            href={searchUrl}
            target="_blank"
            rel="noopener noreferrer"
            className="flex flex-col items-center justify-center gap-0.5 rounded-2xl bg-white/12 px-1 py-2 text-[10.5px] font-semibold text-white/90 transition hover:bg-white/20 active:scale-95"
          >
            <ExternalLink className="h-3.5 w-3.5" />
            <span className="truncate">{t.searchWeb}</span>
          </a>
        </div>

        {/* Expandable policy remark */}
        {expanded && (
          <div className="mt-2.5 border-t border-white/12 pt-2.5 text-xs leading-relaxed text-white/75">
            {entry?.remark ? renderTextWithLinks(entry.remark) : t.noEntryData}
          </div>
        )}
      </div>
    </div>
  );
}
