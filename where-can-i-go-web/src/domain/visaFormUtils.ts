import { isValidYmd, SCHENGEN_COUNTRY_CODES } from './types';

export type VisaFormValidationResult =
  | { ok: true; countryCode: string; expiryDate: string }
  | { ok: false; error: 'country' | 'expiryDate' };

/**
 * Keeps the controlled `<select>` countryCode synchronized with visible filtered options.
 * Prevents stale state submission when filtering hides the previously selected country.
 */
export function syncSelectedCountryCode(
  filteredCodes: readonly string[],
  currentCode: string,
  preferredCode?: string,
): string {
  if (filteredCodes.length === 0) return '';
  const normalizedCurrent = currentCode.trim().toUpperCase();
  const normalizedPreferred = preferredCode ? preferredCode.trim().toUpperCase() : '';
  const normalizedList = filteredCodes.map((c) => c.trim().toUpperCase());
  if (normalizedCurrent && normalizedList.includes(normalizedCurrent)) {
    return normalizedCurrent;
  }
  if (normalizedPreferred && normalizedList.includes(normalizedPreferred)) {
    return normalizedPreferred;
  }
  return normalizedList[0] ?? '';
}

/**
 * Resolves the initial Schengen coverage checkbox value when opening AddVisaModal.
 * - New visa: auto-checked for Schengen issuing countries (including when launched from CountryDetailCard).
 * - Editing visa: preserves explicit user selection, clamped to false for non-Schengen countries.
 */
export function resolveInitialSchengen(
  countryCode: string,
  editingVisa?: { coverage?: string },
): boolean {
  const normalized = countryCode.trim().toUpperCase();
  if (!SCHENGEN_COUNTRY_CODES.has(normalized)) return false;
  if (editingVisa) {
    return editingVisa.coverage === 'schengen_area';
  }
  return true;
}

/**
 * Preserves a hidden `effectiveDate` when editing an imported visa only if it is a valid YMD
 * and on or before `expiryDate`; otherwise clears it to `null` so saved records stay consistent.
 */
export function sanitizeEffectiveDateOnSave(
  effectiveDate: string | null | undefined,
  expiryDate: string,
): string | null {
  if (!effectiveDate || !isValidYmd(effectiveDate) || !isValidYmd(expiryDate)) {
    return null;
  }
  return effectiveDate <= expiryDate ? effectiveDate : null;
}

/**
 * Validates AddVisaModal submission fields before persisting.
 */
export function validateVisaFormSubmission(params: {
  countryCode: string;
  expiryDate: string;
  validCountryCodes: ReadonlySet<string> | readonly string[];
}): VisaFormValidationResult {
  const normalizedCode = params.countryCode.trim().toUpperCase();
  const validSet =
    params.validCountryCodes instanceof Set
      ? params.validCountryCodes
      : new Set(Array.from(params.validCountryCodes, (c) => c.trim().toUpperCase()));

  if (!normalizedCode || !validSet.has(normalizedCode)) {
    return { ok: false, error: 'country' };
  }

  const expiry = params.expiryDate.trim();
  if (!isValidYmd(expiry)) {
    return { ok: false, error: 'expiryDate' };
  }

  return { ok: true, countryCode: normalizedCode, expiryDate: expiry };
}
