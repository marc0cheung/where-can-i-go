import { getContinentOf } from './continents';
import { inclusiveDayCount, type Continent, type Country, type Visit } from './types';

export interface TravelStats {
  countryCount: number;
  tripCount: number;
  continentCount: number;
  totalDays: number;
  firstTrip: string | null; // yyyy-MM-dd
  lastTrip: string | null; // yyyy-MM-dd
  flags: string[];
  visitedCodes: string[];
}

export function computeTravelStats(visits: Visit[], countries: Country[]): TravelStats {
  const visitedSet = new Set<string>();
  const continents = new Set<Continent>();
  let totalDays = 0;
  let firstTrip: string | null = null;
  let lastTrip: string | null = null;

  for (const visit of visits) {
    const code = visit.countryCode.toUpperCase();
    visitedSet.add(code);
    const continent = getContinentOf(code);
    if (continent) continents.add(continent);

    if (visit.startDate && visit.endDate) {
      totalDays += inclusiveDayCount(visit.startDate, visit.endDate);
    }

    const startCandidate = visit.startDate ?? visit.endDate ?? null;
    const endCandidate = visit.endDate ?? visit.startDate ?? null;
    if (startCandidate && (!firstTrip || startCandidate < firstTrip)) {
      firstTrip = startCandidate;
    }
    if (endCandidate && (!lastTrip || endCandidate > lastTrip)) {
      lastTrip = endCandidate;
    }
  }

  const visitedCodes = Array.from(visitedSet).sort();
  const flags = countries
    .filter((c) => visitedSet.has(c.code.toUpperCase()) && c.flag)
    .map((c) => c.flag)
    .sort();

  return {
    countryCount: visitedSet.size,
    tripCount: visits.length,
    continentCount: continents.size,
    totalDays,
    firstTrip,
    lastTrip,
    flags,
    visitedCodes,
  };
}
