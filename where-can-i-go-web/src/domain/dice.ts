import { getContinentOf } from './continents';
import type { Airline, Country, DiceFilters, VisaCategory } from './types';
import { isAccessibleCategory } from './visaEligibility';

export function getEligibleDiceCountries(params: {
  countries: Country[];
  passportCode: string;
  categoriesByCode: Record<string, VisaCategory>;
  airlines: Airline[];
  filters: DiceFilters;
}): Country[] {
  const { countries, passportCode, categoriesByCode, airlines, filters } = params;
  const passport = passportCode.toUpperCase();
  const continentSet = new Set(filters.continents);

  let airlineCodeSet: Set<string> | null = null;
  if (filters.airlineIds.length > 0) {
    airlineCodeSet = new Set<string>();
    const selectedIds = new Set(filters.airlineIds);
    for (const airline of airlines) {
      if (selectedIds.has(airline.id)) {
        for (const code of airline.destinationCountryCodes) {
          airlineCodeSet.add(code.toUpperCase());
        }
      }
    }
  }

  return countries.filter((country) => {
    const code = country.code.toUpperCase();
    if (code === passport) return false;

    if (continentSet.size > 0) {
      const continent = getContinentOf(code);
      if (!continent || !continentSet.has(continent)) return false;
    }

    if (airlineCodeSet && !airlineCodeSet.has(code)) {
      return false;
    }

    if (!filters.includeAllCategories) {
      const category = categoriesByCode[code] ?? 'visa_required';
      if (!isAccessibleCategory(category)) return false;
    }

    return true;
  });
}

export function pickRandomCountry(eligible: Country[]): Country | null {
  if (eligible.length === 0) return null;
  const idx = Math.floor(Math.random() * eligible.length);
  return eligible[idx] ?? null;
}
