import { describe, expect, it } from 'vitest';
import {
  evaluateVisaEligibility,
  getVisaStatus,
  isAccessibleCategory,
} from '../visaEligibility';
import type { PersonalVisa } from '../types';

const makeVisa = (overrides: Partial<PersonalVisa>): PersonalVisa => ({
  id: 'v1',
  countryCode: 'USA',
  visaType: 'B1/B2',
  duration: '180 days',
  expiryDate: '2027-06-01',
  effectiveDate: null,
  notes: null,
  coverage: 'issuing_country',
  ...overrides,
});

describe('evaluateVisaEligibility', () => {
  it('keeps visa_free even when a matching personal visa exists', () => {
    const res = evaluateVisaEligibility(
      'JPN',
      'visa_free',
      [makeVisa({ countryCode: 'JPN' })],
      '2026-12-24',
    );
    expect(res.category).toBe('visa_free');
    expect(res.sourceVisa).toBeNull();
  });

  it('upgrades visa_required and eta to my_visa with valid direct visa', () => {
    const visa = makeVisa({ countryCode: 'USA', expiryDate: '2027-01-01' });
    expect(
      evaluateVisaEligibility('USA', 'visa_required', [visa], '2026-12-24').category,
    ).toBe('my_visa');
    expect(
      evaluateVisaEligibility('USA', 'eta', [visa], '2026-12-24').category,
    ).toBe('my_visa');
  });

  it('ignores expired or not-yet-valid visas and keeps boundary days valid', () => {
    const expired = makeVisa({ id: 'exp', countryCode: 'USA', expiryDate: '2026-12-23' });
    expect(
      evaluateVisaEligibility('USA', 'visa_required', [expired], '2026-12-24').category,
    ).toBe('visa_required');

    const expiresToday = makeVisa({ id: 'today', countryCode: 'USA', expiryDate: '2026-12-24' });
    expect(
      evaluateVisaEligibility('USA', 'visa_required', [expiresToday], '2026-12-24').category,
    ).toBe('my_visa');

    const future = makeVisa({
      id: 'fut',
      countryCode: 'USA',
      effectiveDate: '2026-12-25',
      expiryDate: '2027-12-25',
    });
    expect(
      evaluateVisaEligibility('USA', 'visa_required', [future], '2026-12-24').category,
    ).toBe('visa_required');
  });

  it('applies Schengen coverage and prefers direct issuer over Schengen visa', () => {
    const schengen = makeVisa({
      id: 'sch',
      countryCode: 'FRA',
      coverage: 'schengen_area',
      expiryDate: '2029-01-01',
    });
    const directDeu = makeVisa({
      id: 'deu',
      countryCode: 'DEU',
      coverage: 'issuing_country',
      expiryDate: '2027-01-01',
    });

    // Non-issuer Schengen country uses Schengen visa
    expect(
      evaluateVisaEligibility('ITA', 'visa_required', [schengen], '2026-12-24').sourceVisa?.id,
    ).toBe('sch');

    // Non-Schengen country is not covered
    expect(
      evaluateVisaEligibility('GBR', 'visa_required', [schengen], '2026-12-24').category,
    ).toBe('visa_required');

    // Direct visa wins even with earlier expiry date
    expect(
      evaluateVisaEligibility('DEU', 'visa_required', [schengen, directDeu], '2026-12-24')
        .sourceVisa?.id,
    ).toBe('deu');
  });

  it('prefers later expiry date then smaller id when tied', () => {
    const earlier = makeVisa({ id: 'a', countryCode: 'USA', expiryDate: '2027-01-01' });
    const later = makeVisa({ id: 'z', countryCode: 'USA', expiryDate: '2028-01-01' });
    expect(
      evaluateVisaEligibility('USA', 'visa_required', [earlier, later], '2026-12-24')
        .sourceVisa?.id,
    ).toBe('z');

    const tieB = makeVisa({ id: 'b', countryCode: 'USA', expiryDate: '2028-01-01' });
    expect(
      evaluateVisaEligibility('USA', 'visa_required', [later, tieB], '2026-12-24')
        .sourceVisa?.id,
    ).toBe('b');
  });

  it('classifies expiring soon within 30 days', () => {
    expect(getVisaStatus(makeVisa({ expiryDate: '2026-12-23' }), '2026-12-24')).toBe('expired');
    expect(getVisaStatus(makeVisa({ expiryDate: '2027-01-23' }), '2026-12-24')).toBe('expiring_soon');
    expect(getVisaStatus(makeVisa({ expiryDate: '2027-01-24' }), '2026-12-24')).toBe('valid');
  });

  it('marks eta and visa_required as not accessible for dice', () => {
    expect(isAccessibleCategory('visa_free')).toBe(true);
    expect(isAccessibleCategory('visa_on_arrival')).toBe(true);
    expect(isAccessibleCategory('my_visa')).toBe(true);
    expect(isAccessibleCategory('eta')).toBe(false);
    expect(isAccessibleCategory('visa_required')).toBe(false);
  });
});
