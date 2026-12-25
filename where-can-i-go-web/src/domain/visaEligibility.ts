import {
  SCHENGEN_COUNTRY_CODES,
  diffDaysYmd,
  isValidYmd,
  todayLocalYmd,
  type PersonalVisa,
  type VisaCategory,
} from './types';

export interface VisaEligibilityResult {
  category: VisaCategory;
  sourceVisa: PersonalVisa | null;
}

export function visaCoversCountry(visa: PersonalVisa, countryCode: string): boolean {
  const target = countryCode.toUpperCase();
  const issuer = visa.countryCode.toUpperCase();
  return (
    issuer === target ||
    (visa.coverage === 'schengen_area' && SCHENGEN_COUNTRY_CODES.has(target))
  );
}

export function isVisaValidOn(visa: PersonalVisa, dayYmd: string): boolean {
  if (!isValidYmd(visa.expiryDate) || !isValidYmd(dayYmd)) return false;
  if (visa.expiryDate < dayYmd) return false;
  if (visa.effectiveDate) {
    if (!isValidYmd(visa.effectiveDate) || visa.effectiveDate > dayYmd) return false;
  }
  return true;
}

export type VisaValidityStatus = 'valid' | 'expiring_soon' | 'expired' | 'not_yet_valid';

export function getVisaStatus(
  visa: PersonalVisa,
  todayYmd: string = todayLocalYmd(),
): VisaValidityStatus {
  if (!isValidYmd(visa.expiryDate) || !isValidYmd(todayYmd)) return 'expired';
  if (visa.expiryDate < todayYmd) return 'expired';
  if (visa.effectiveDate) {
    if (!isValidYmd(visa.effectiveDate)) return 'expired';
    if (visa.effectiveDate > todayYmd) return 'not_yet_valid';
  }
  const daysLeft = diffDaysYmd(todayYmd, visa.expiryDate);
  if (!Number.isFinite(daysLeft)) return 'expired';
  if (daysLeft <= 30) return 'expiring_soon';
  return 'valid';
}

/**
 * Exact parity with VisaEligibility.swift:
 * 1. If defaultCategory === 'visa_free', return visa_free (no source visa).
 * 2. Otherwise find valid personal visas covering countryCode on todayYmd.
 *    Preference: direct issuer > Schengen area > later expiryDate > smaller id.
 * 3. Return my_visa if found, else defaultCategory.
 */
export function evaluateVisaEligibility(
  countryCode: string,
  defaultCategory: VisaCategory,
  personalVisas: PersonalVisa[],
  todayYmd: string = todayLocalYmd(),
): VisaEligibilityResult {
  if (defaultCategory === 'visa_free') {
    return { category: 'visa_free', sourceVisa: null };
  }

  const normalized = countryCode.toUpperCase();
  const matching = personalVisas.filter(
    (v) => visaCoversCountry(v, normalized) && isVisaValidOn(v, todayYmd),
  );

  if (matching.length === 0) {
    return { category: defaultCategory, sourceVisa: null };
  }

  matching.sort((a, b) => {
    const aDirect = a.countryCode.toUpperCase() === normalized;
    const bDirect = b.countryCode.toUpperCase() === normalized;
    if (aDirect !== bDirect) return aDirect ? -1 : 1;
    if (a.expiryDate !== b.expiryDate) return a.expiryDate > b.expiryDate ? -1 : 1;
    return a.id < b.id ? -1 : a.id > b.id ? 1 : 0;
  });

  return { category: 'my_visa', sourceVisa: matching[0] };
}

/** ETA counts as not accessible for the dice filter (matches iOS VisaEligibility.isAccessible). */
export function isAccessibleCategory(category: VisaCategory): boolean {
  return (
    category === 'visa_free' ||
    category === 'visa_on_arrival' ||
    category === 'my_visa'
  );
}
