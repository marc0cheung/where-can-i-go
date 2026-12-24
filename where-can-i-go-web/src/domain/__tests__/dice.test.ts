import { describe, expect, it } from 'vitest';
import { getEligibleDiceCountries } from '../dice';
import type { Airline, Country, VisaCategory } from '../types';

const countries: Country[] = [
  { code: 'HKG', iso2: 'HK', name: 'Hong Kong', flag: '🇭🇰' },
  { code: 'JPN', iso2: 'JP', name: 'Japan', flag: '🇯🇵' },
  { code: 'THA', iso2: 'TH', name: 'Thailand', flag: '🇹🇭' },
  { code: 'USA', iso2: 'US', name: 'United States', flag: '🇺🇸' },
  { code: 'AUS', iso2: 'AU', name: 'Australia', flag: '🇦🇺' },
  { code: 'FRA', iso2: 'FR', name: 'France', flag: '🇫🇷' },
];

const categoriesByCode: Record<string, VisaCategory> = {
  HKG: 'visa_free',
  JPN: 'visa_free',
  THA: 'visa_on_arrival',
  USA: 'visa_required',
  AUS: 'eta',
  FRA: 'my_visa',
};

const airlines: Airline[] = [
  { id: 'UO', name: 'HK Express', destinationCountryCodes: ['JPN', 'THA', 'HKG'] },
  { id: 'CX', name: 'Cathay Pacific', destinationCountryCodes: ['JPN', 'AUS', 'FRA'] },
];

describe('getEligibleDiceCountries', () => {
  it('excludes passport country and non-accessible categories by default', () => {
    const eligible = getEligibleDiceCountries({
      countries,
      passportCode: 'HKG',
      categoriesByCode,
      airlines,
      filters: { continents: [], airlineIds: [], includeAllCategories: false },
    });
    expect(eligible.map((c) => c.code)).toEqual(['JPN', 'THA', 'FRA']);
  });

  it('includes eta and visa_required when includeAllCategories is enabled', () => {
    const eligible = getEligibleDiceCountries({
      countries,
      passportCode: 'HKG',
      categoriesByCode,
      airlines,
      filters: { continents: [], airlineIds: [], includeAllCategories: true },
    });
    expect(eligible.map((c) => c.code)).toEqual(['JPN', 'THA', 'USA', 'AUS', 'FRA']);
  });

  it('filters by continent and airline together', () => {
    const eligible = getEligibleDiceCountries({
      countries,
      passportCode: 'HKG',
      categoriesByCode,
      airlines,
      filters: { continents: ['Asia'], airlineIds: ['CX'], includeAllCategories: false },
    });
    expect(eligible.map((c) => c.code)).toEqual(['JPN']);
  });
});
