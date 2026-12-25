import { describe, expect, it } from 'vitest';
import {
  resolveInitialSchengen,
  sanitizeEffectiveDateOnSave,
  syncSelectedCountryCode,
  validateVisaFormSubmission,
} from '../visaFormUtils';

describe('syncSelectedCountryCode', () => {
  it('keeps the current country code when still present in filtered options', () => {
    expect(syncSelectedCountryCode(['FRA', 'JPN', 'USA'], 'JPN')).toBe('JPN');
    expect(syncSelectedCountryCode(['FRA', 'JPN', 'USA'], 'jpn')).toBe('JPN');
  });

  it('switches to the first visible option when filtering removes the current selection', () => {
    // Regression: typing "France" left state at JPN while <select> showed FRA
    expect(syncSelectedCountryCode(['FRA'], 'JPN')).toBe('FRA');
    expect(syncSelectedCountryCode(['DEU', 'DNK'], 'JPN')).toBe('DEU');
  });

  it('normalizes lowercase filtered codes to uppercase', () => {
    expect(syncSelectedCountryCode(['fra', 'deu'], 'jpn')).toBe('FRA');
  });

  it('returns empty string when filter produces zero matching countries', () => {
    expect(syncSelectedCountryCode([], 'JPN')).toBe('');
    expect(syncSelectedCountryCode([], '')).toBe('');
  });

  it('selects the first filtered option when currentCode is empty and no preferredCode is provided', () => {
    expect(syncSelectedCountryCode(['GBR', 'USA'], '')).toBe('GBR');
  });

  it('restores preferredCode after a zero-match typo instead of jumping to AFG', () => {
    // Regression (#22-6): editing FRA, typing typo "Frx" (0 matches -> ''), then clearing search
    const afterTypo = syncSelectedCountryCode([], 'FRA', 'FRA');
    expect(afterTypo).toBe('');
    const afterClear = syncSelectedCountryCode(['AFG', 'FRA', 'JPN'], afterTypo, 'FRA');
    expect(afterClear).toBe('FRA');
  });

  it('falls back to first option when neither currentCode nor preferredCode is in filtered list', () => {
    expect(syncSelectedCountryCode(['AFG', 'JPN'], '', 'FRA')).toBe('AFG');
  });

  it('prefers currentCode over preferredCode when both are present', () => {
    expect(syncSelectedCountryCode(['AFG', 'FRA', 'JPN'], 'JPN', 'FRA')).toBe('JPN');
  });
});

describe('resolveInitialSchengen', () => {
  it('defaults to true for Schengen countries when creating a new visa', () => {
    expect(resolveInitialSchengen('FRA')).toBe(true);
    expect(resolveInitialSchengen('deu')).toBe(true);
    expect(resolveInitialSchengen('CHE')).toBe(true);
  });

  it('defaults to false for non-Schengen countries when creating a new visa', () => {
    expect(resolveInitialSchengen('JPN')).toBe(false);
    expect(resolveInitialSchengen('GBR')).toBe(false);
    expect(resolveInitialSchengen('')).toBe(false);
  });

  it('respects existing coverage when editing a Schengen country visa', () => {
    expect(resolveInitialSchengen('FRA', { coverage: 'schengen_area' })).toBe(true);
    expect(resolveInitialSchengen('FRA', { coverage: 'issuing_country' })).toBe(false);
  });

  it('returns false when editing a non-Schengen country even with stale schengen_area coverage', () => {
    expect(resolveInitialSchengen('JPN', { coverage: 'schengen_area' })).toBe(false);
  });
});

describe('sanitizeEffectiveDateOnSave', () => {
  it('preserves a valid effectiveDate that is earlier than or equal to expiryDate', () => {
    expect(sanitizeEffectiveDateOnSave('2026-01-01', '2027-01-01')).toBe('2026-01-01');
    expect(sanitizeEffectiveDateOnSave('2027-01-01', '2027-01-01')).toBe('2027-01-01');
  });

  it('clears effectiveDate to null when it is strictly after expiryDate', () => {
    expect(sanitizeEffectiveDateOnSave('2027-06-02', '2027-06-01')).toBeNull();
  });

  it('returns null for null, undefined, empty, or invalid YMD values', () => {
    expect(sanitizeEffectiveDateOnSave(null, '2027-06-01')).toBeNull();
    expect(sanitizeEffectiveDateOnSave(undefined, '2027-06-01')).toBeNull();
    expect(sanitizeEffectiveDateOnSave('', '2027-06-01')).toBeNull();
    expect(sanitizeEffectiveDateOnSave('2027-02-30', '2027-06-01')).toBeNull();
    expect(sanitizeEffectiveDateOnSave('not-a-date', '2027-06-01')).toBeNull();
    expect(sanitizeEffectiveDateOnSave('2026-01-01', '2027-02-30')).toBeNull();
  });
});

describe('validateVisaFormSubmission', () => {
  const validSet = new Set(['JPN', 'FRA', 'USA']);

  it('accepts valid known country code and valid YMD expiry date', () => {
    expect(
      validateVisaFormSubmission({
        countryCode: 'fra',
        expiryDate: '2027-12-25',
        validCountryCodes: validSet,
      }),
    ).toEqual({ ok: true, countryCode: 'FRA', expiryDate: '2027-12-25' });
  });

  it('accepts an array of validCountryCodes as well as a Set', () => {
    expect(
      validateVisaFormSubmission({
        countryCode: 'JPN',
        expiryDate: '2028-02-29', // leap year
        validCountryCodes: ['JPN', 'FRA'],
      }),
    ).toEqual({ ok: true, countryCode: 'JPN', expiryDate: '2028-02-29' });
  });

  it('rejects empty or unknown country codes including prototype keys', () => {
    expect(
      validateVisaFormSubmission({
        countryCode: '',
        expiryDate: '2027-12-25',
        validCountryCodes: validSet,
      }),
    ).toEqual({ ok: false, error: 'country' });

    expect(
      validateVisaFormSubmission({
        countryCode: 'ZZZ',
        expiryDate: '2027-12-25',
        validCountryCodes: validSet,
      }),
    ).toEqual({ ok: false, error: 'country' });

    expect(
      validateVisaFormSubmission({
        countryCode: '__proto__',
        expiryDate: '2027-12-25',
        validCountryCodes: validSet,
      }),
    ).toEqual({ ok: false, error: 'country' });
  });

  it('rejects empty or invalid calendar expiry dates', () => {
    expect(
      validateVisaFormSubmission({
        countryCode: 'JPN',
        expiryDate: '',
        validCountryCodes: validSet,
      }),
    ).toEqual({ ok: false, error: 'expiryDate' });

    expect(
      validateVisaFormSubmission({
        countryCode: 'JPN',
        expiryDate: '2027-02-29', // non-leap year
        validCountryCodes: validSet,
      }),
    ).toEqual({ ok: false, error: 'expiryDate' });

    expect(
      validateVisaFormSubmission({
        countryCode: 'JPN',
        expiryDate: '2027-02-30',
        validCountryCodes: validSet,
      }),
    ).toEqual({ ok: false, error: 'expiryDate' });

    expect(
      validateVisaFormSubmission({
        countryCode: 'JPN',
        expiryDate: '12/25/2027',
        validCountryCodes: validSet,
      }),
    ).toEqual({ ok: false, error: 'expiryDate' });
  });
});
