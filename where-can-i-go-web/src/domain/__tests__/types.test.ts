import { describe, expect, it } from 'vitest';
import {
  PASSPORT_FLAGS,
  SUPPORTED_PASSPORT_CODES,
  buildSearchUrl,
  diffDaysYmd,
  inclusiveDayCount,
  isValidYmd,
  todayLocalYmd,
} from '../types';
import { getContinentOf } from '../continents';
import { formatYmd } from '../../i18n/useI18n';

describe('domain/types date & helper utilities', () => {
  it('provides a flag for every supported passport code', () => {
    for (const code of SUPPORTED_PASSPORT_CODES) {
      expect(PASSPORT_FLAGS[code]).toBeTruthy();
    }
  });

  it('validates YYYY-MM-DD calendar dates strictly', () => {
    expect(isValidYmd('2024-02-29')).toBe(true); // leap year
    expect(isValidYmd('2026-12-31')).toBe(true);

    expect(isValidYmd('2027-02-29')).toBe(false); // non-leap year
    expect(isValidYmd('2027-02-30')).toBe(false);
    expect(isValidYmd('2026-13-01')).toBe(false);
    expect(isValidYmd('2026-00-10')).toBe(false);
    expect(isValidYmd('2026-04-31')).toBe(false);
    expect(isValidYmd('')).toBe(false);
    expect(isValidYmd('2026-4-1')).toBe(false);
    expect(isValidYmd(null)).toBe(false);
    expect(isValidYmd(undefined)).toBe(false);
    expect(isValidYmd(20260401)).toBe(false);
  });

  it('computes inclusiveDayCount accurately and returns 0 on invalid or inverted dates', () => {
    expect(inclusiveDayCount('2026-04-01', '2026-04-01')).toBe(1);
    expect(inclusiveDayCount('2026-04-01', '2026-04-07')).toBe(7);
    expect(inclusiveDayCount('2026-04-07', '2026-04-01')).toBe(0);
    expect(inclusiveDayCount('2027-02-30', '2027-03-01')).toBe(0);
    expect(inclusiveDayCount('', '2027-03-01')).toBe(0);
  });

  it('validates both inputs in diffDaysYmd and returns NaN for invalid dates', () => {
    expect(diffDaysYmd('2026-12-24', '2026-12-24')).toBe(0);
    expect(diffDaysYmd('2026-12-24', '2027-01-23')).toBe(30);
    expect(diffDaysYmd('2026-12-24', '2026-12-23')).toBe(-1);

    expect(Number.isNaN(diffDaysYmd('2026-12-24', '2027-02-30'))).toBe(true);
    expect(Number.isNaN(diffDaysYmd('invalid', '2026-12-24'))).toBe(true);
    expect(Number.isNaN(diffDaysYmd('2026-12-24', ''))).toBe(true);
  });

  it('formats local date without UTC drift', () => {
    expect(todayLocalYmd(new Date(2026, 0, 5, 23, 59, 0))).toBe('2026-01-05');
  });

  it('builds encoded search URLs for each supported engine', () => {
    expect(buildSearchUrl('google', 'Hong Kong & Japan')).toBe(
      'https://www.google.com/search?q=Hong%20Kong%20%26%20Japan',
    );
    expect(buildSearchUrl('duckduckgo', 'Japan')).toBe(
      'https://duckduckgo.com/?q=Japan',
    );
    expect(buildSearchUrl('bing', 'Japan')).toBe(
      'https://www.bing.com/search?q=Japan',
    );
  });

  it('maps ATF to a continent in continents.ts', () => {
    expect(getContinentOf('ATF')).toBe('Oceania');
    expect(getContinentOf('atf')).toBe('Oceania');
  });

  it('formatYmd validates calendar dates instead of rolling invalid dates forward', () => {
    expect(formatYmd('2027-02-30', 'en')).toBe('2027-02-30');
    expect(formatYmd('', 'en')).toBe('');
    expect(formatYmd('2026-12-24', 'en')).toContain('2026');
  });
});
