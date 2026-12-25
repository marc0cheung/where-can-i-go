import { useMemo } from 'react';
import {
  isValidYmd,
  type Country,
  type LanguagePreference,
  type ResolvedLanguage,
} from '../domain/types';
import { useAppStore } from '../store/useAppStore';
import { TRANSLATIONS, type TranslationDict } from './translations';

export function resolveLanguage(pref: LanguagePreference): ResolvedLanguage {
  if (pref !== 'auto') return pref;
  if (typeof navigator === 'undefined') return 'en';
  const langs = navigator.languages?.length ? navigator.languages : [navigator.language];
  for (const raw of langs) {
    const lower = raw.toLowerCase();
    if (
      lower.includes('zh-hant') ||
      lower.includes('zh-tw') ||
      lower.includes('zh-hk') ||
      lower.includes('zh-mo')
    ) {
      return 'zh-Hant';
    }
    if (lower.startsWith('zh')) {
      return 'zh-Hans';
    }
    if (lower.startsWith('en')) {
      return 'en';
    }
  }
  return 'en';
}

const displayNamesCache = new Map<ResolvedLanguage, Intl.DisplayNames | null>();

function getDisplayNames(lang: ResolvedLanguage): Intl.DisplayNames | null {
  if (displayNamesCache.has(lang)) return displayNamesCache.get(lang) ?? null;
  try {
    const dn = new Intl.DisplayNames([lang], { type: 'region' });
    displayNamesCache.set(lang, dn);
    return dn;
  } catch {
    displayNamesCache.set(lang, null);
    return null;
  }
}

/** Matches Localization.swift CHN override for consistent display across languages. */
export function getCountryDisplayName(
  country: Pick<Country, 'code' | 'iso2' | 'name'>,
  lang: ResolvedLanguage,
): string {
  const code = country.code.toUpperCase();
  if (code === 'CHN') {
    if (lang === 'zh-Hant') return '中國';
    if (lang === 'zh-Hans') return '中国';
    return 'China';
  }
  if (code === 'HKG') {
    if (lang === 'zh-Hant') return '香港';
    if (lang === 'zh-Hans') return '中国香港';
    return 'Hong Kong';
  }
  if (code === 'MAC') {
    if (lang === 'zh-Hant') return '澳門';
    if (lang === 'zh-Hans') return '中国澳门';
    return 'Macao';
  }
  if (code === 'TWN') {
    if (lang === 'zh-Hant') return '台灣';
    if (lang === 'zh-Hans') return '台湾';
    return 'Taiwan';
  }

  const dn = getDisplayNames(lang);
  if (dn && country.iso2 && country.iso2.length === 2) {
    try {
      const localized = dn.of(country.iso2.toUpperCase());
      if (localized) return localized;
    } catch {
      // fall through
    }
  }
  return country.name;
}

export function formatYmd(ymd: string, lang: ResolvedLanguage): string {
  if (!ymd || !isValidYmd(ymd)) return ymd || '';
  const [y, m, d] = ymd.split('-').map(Number);
  const date = new Date(y, m - 1, d);
  try {
    return new Intl.DateTimeFormat(lang, {
      year: 'numeric',
      month: 'short',
      day: 'numeric',
    }).format(date);
  } catch {
    return ymd;
  }
}

export function useI18n(): {
  lang: ResolvedLanguage;
  t: TranslationDict;
  countryName: (country: Pick<Country, 'code' | 'iso2' | 'name'>) => string;
  formatDate: (ymd: string) => string;
} {
  const pref = useAppStore((s) => s.preferences.language);
  const lang = useMemo(() => resolveLanguage(pref), [pref]);
  const t = TRANSLATIONS[lang];

  return useMemo(
    () => ({
      lang,
      t,
      countryName: (c: Pick<Country, 'code' | 'iso2' | 'name'>) =>
        getCountryDisplayName(c, lang),
      formatDate: (ymd: string) => formatYmd(ymd, lang),
    }),
    [lang, t],
  );
}
