import { getContinentOf } from './continents';
import {
  inclusiveDayCount,
  isValidYmd,
  type Continent,
  type Country,
  type PlannedTrip,
  type Visit,
} from './types';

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

    const validStart = isValidYmd(visit.startDate) ? visit.startDate : null;
    const validEnd = isValidYmd(visit.endDate) ? visit.endDate : null;

    if (validStart && validEnd) {
      totalDays += inclusiveDayCount(validStart, validEnd);
    }

    const startCandidate = validStart ?? validEnd;
    const endCandidate = validEnd ?? validStart;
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

export function computeWishlistPlannedDays(items: PlannedTrip[]): number {
  let total = 0;
  for (const item of items) {
    if (item.durationMode === 'dates' && item.startDate && item.endDate) {
      total += inclusiveDayCount(item.startDate, item.endDate);
    } else if (
      item.durationMode === 'estimatedDays' &&
      typeof item.estimatedDays === 'number' &&
      Number.isFinite(item.estimatedDays) &&
      item.estimatedDays > 0
    ) {
      total += Math.round(item.estimatedDays);
    }
  }
  return total;
}
