import {
  Check,
  CreditCard,
  ExternalLink,
  Heart,
  MapPinCheck,
  ShieldCheck,
  X,
} from 'lucide-react';
import { getContinentOf } from '../domain/continents';
import { buildSearchUrl, VISA_CATEGORY_COLORS } from '../domain/types';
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
          className="inline-flex items-center gap-0.5 text-[#296B6B] underline underline-offset-2 dark:text-[#66b2b2]"
        >
          {part.replace(/^https?:\/\//, '').slice(0, 36)}
          <ExternalLink className="inline h-3 w-3 shrink-0" />
        </a>
      );
    }
    return <span key={idx}>{part}</span>;
  });
}

export function CountryDetailCard() {
  const { t, lang, countryName, formatDate } = useI18n();
  const code = useAppStore((s) => s.selectedCountryCode);
  const countryByCode = useAppStore((s) => s.countryByCode);
  const defaultVisaByCode = useAppStore((s) => s.defaultVisaByCode);
  const categoryByCode = useAppStore((s) => s.categoryByCode);
  const sourceVisaByCode = useAppStore((s) => s.sourceVisaByCode);
  const visitedCodeSet = useAppStore((s) => s.visitedCodeSet);
  const wishlistCodeSet = useAppStore((s) => s.wishlistCodeSet);
  const searchEngine = useAppStore((s) => s.preferences.searchEngine);
  const passportCode = useAppStore((s) => s.data.passportCode);
  const resolvedDark = useAppStore((s) => s.resolvedDark);

  const selectCountry = useAppStore((s) => s.selectCountry);
  const toggleBeenCountry = useAppStore((s) => s.toggleBeenCountry);
  const toggleWishlistCountry = useAppStore((s) => s.toggleWishlistCountry);
  const openAddVisaModal = useAppStore((s) => s.openAddVisaModal);

  if (!code) return null;
  const country = countryByCode[code];
  if (!country) return null;

  const entry = defaultVisaByCode[code];
  const category = categoryByCode[code] ?? 'visa_required';
  const sourceVisa = sourceVisaByCode[code];
  const isBeen = Boolean(visitedCodeSet[code]);
  const isWish = Boolean(wishlistCodeSet[code]);
  const continent = getContinentOf(code);
  const localized = countryName(country);
  const showEnglishSub = lang !== 'en' && localized !== country.name;

  const catColor = resolvedDark
    ? VISA_CATEGORY_COLORS[category].dark
    : VISA_CATEGORY_COLORS[category].light;

  const searchQuery = `${t.passportLabels[passportCode] ?? passportCode} passport visa ${country.name}`;
  const searchUrl = buildSearchUrl(searchEngine, searchQuery);

  return (
    <div className="safe-top pointer-events-none fixed top-3 right-3 left-3 z-40 flex justify-center md:top-4 md:right-16 md:left-auto md:justify-end">
      <div className="glass-panel animate-fade-in-up pointer-events-auto w-full max-w-md rounded-3xl p-4 shadow-2xl md:w-[348px]">
        {/* Header */}
        <div className="flex items-start justify-between gap-3">
          <div className="flex min-w-0 items-center gap-3">
            <span className="text-4xl leading-none">{country.flag}</span>
            <div className="min-w-0">
              <h2 className="truncate text-lg font-bold leading-tight text-[var(--wcig-text)]">
                {localized}
              </h2>
              <div className="mt-0.5 flex flex-wrap items-center gap-1.5 text-xs text-[var(--wcig-text-secondary)]">
                {showEnglishSub && <span className="truncate">{country.name}</span>}
                {showEnglishSub && continent && <span>·</span>}
                {continent && <span>{t.continents[continent]}</span>}
              </div>
            </div>
          </div>

          <button
            type="button"
            onClick={() => selectCountry(null)}
            aria-label="Close"
            className="flex h-8 w-8 shrink-0 items-center justify-center rounded-full bg-[var(--wcig-card)] text-[var(--wcig-text-secondary)] transition hover:bg-[var(--wcig-card-hover)]"
          >
            <X className="h-4 w-4" />
          </button>
        </div>

        {/* Category pill & stay duration */}
        <div className="mt-3 flex flex-wrap items-center gap-2">
          <span
            className="inline-flex items-center gap-1.5 rounded-full px-3 py-1 text-xs font-semibold text-white"
            style={{
              backgroundColor: category === 'visa_required' && !resolvedDark ? '#64748b' : catColor,
            }}
          >
            {category === 'my_visa' && <ShieldCheck className="h-3.5 w-3.5" />}
            {t.categoryLabels[category]}
          </span>

          {entry?.duration && (
            <span className="rounded-full bg-[var(--wcig-card)] px-2.5 py-1 text-xs font-medium text-[var(--wcig-text)]">
              {entry.duration}
            </span>
          )}
        </div>

        {/* Active personal visa highlight */}
        {sourceVisa && (
          <div className="mt-2.5 rounded-2xl bg-[#8CB894]/18 px-3 py-2 text-xs text-[var(--wcig-text)]">
            <div className="font-semibold text-[#3f6f49] dark:text-[#a8d5b0]">
              {t.coveredByYourVisa}: {sourceVisa.visaType || t.catMyVisa}
              {sourceVisa.coverage === 'schengen_area' ? ` (${t.visaSchengenBadge})` : ''}
            </div>
            <div className="mt-0.5 text-[var(--wcig-text-secondary)]">
              {t.visaExpiry}: {formatDate(sourceVisa.expiryDate)}
            </div>
          </div>
        )}

        {/* Remark */}
        {entry?.remark ? (
          <p className="mt-2.5 max-h-20 overflow-y-auto text-xs leading-relaxed text-[var(--wcig-text-secondary)]">
            {renderTextWithLinks(entry.remark)}
          </p>
        ) : !entry ? (
          <p className="mt-2.5 text-xs leading-relaxed text-[var(--wcig-text-secondary)]">
            {t.noEntryData}
          </p>
        ) : null}

        {/* Action buttons */}
        <div className="mt-3.5 grid grid-cols-4 gap-1.5">
          <button
            type="button"
            onClick={() => toggleBeenCountry(code)}
            className={`flex flex-col items-center justify-center gap-1 rounded-2xl px-1.5 py-2 text-[11px] font-semibold transition active:scale-95 ${
              isBeen
                ? 'bg-amber-500 text-white shadow-sm'
                : 'bg-[var(--wcig-card)] text-[var(--wcig-text)] hover:bg-[var(--wcig-card-hover)]'
            }`}
          >
            {isBeen ? <Check className="h-4 w-4" /> : <MapPinCheck className="h-4 w-4" />}
            <span className="truncate">{isBeen ? t.beenActive : t.markBeen}</span>
          </button>

          <button
            type="button"
            onClick={() => toggleWishlistCountry(code)}
            className={`flex flex-col items-center justify-center gap-1 rounded-2xl px-1.5 py-2 text-[11px] font-semibold transition active:scale-95 ${
              isWish
                ? 'bg-rose-500 text-white shadow-sm'
                : 'bg-[var(--wcig-card)] text-[var(--wcig-text)] hover:bg-[var(--wcig-card-hover)]'
            }`}
          >
            <Heart className={`h-4 w-4 ${isWish ? 'fill-current' : ''}`} />
            <span className="truncate">{isWish ? t.inWishlist : t.addWishlist}</span>
          </button>

          <button
            type="button"
            onClick={() => openAddVisaModal(code)}
            className="flex flex-col items-center justify-center gap-1 rounded-2xl bg-[var(--wcig-card)] px-1.5 py-2 text-[11px] font-semibold text-[var(--wcig-text)] transition hover:bg-[var(--wcig-card-hover)] active:scale-95"
          >
            <CreditCard className="h-4 w-4" />
            <span className="truncate">{t.addVisa}</span>
          </button>

          <a
            href={searchUrl}
            target="_blank"
            rel="noopener noreferrer"
            className="flex flex-col items-center justify-center gap-1 rounded-2xl bg-[var(--wcig-card)] px-1.5 py-2 text-[11px] font-semibold text-[var(--wcig-text)] transition hover:bg-[var(--wcig-card-hover)] active:scale-95"
          >
            <ExternalLink className="h-4 w-4" />
            <span className="truncate">{t.searchWeb}</span>
          </a>
        </div>
      </div>
    </div>
  );
}
