import { describe, expect, it } from 'vitest';
import { computeTravelStats, computeWishlistPlannedDays } from '../travelStats';
import type { Country, PlannedTrip, Visit } from '../types';

const countries: Country[] = [
  { code: 'JPN', iso2: 'JP', name: 'Japan', flag: '🇯🇵' },
  { code: 'FRA', iso2: 'FR', name: 'France', flag: '🇫🇷' },
  { code: 'ATF', iso2: 'TF', name: 'French Southern Territories', flag: '🇹🇫' },
];

describe('computeTravelStats', () => {
  it('handles empty visits', () => {
    expect(computeTravelStats([], countries)).toEqual({
      countryCount: 0,
      tripCount: 0,
      continentCount: 0,
      totalDays: 0,
      firstTrip: null,
      lastTrip: null,
      flags: [],
      visitedCodes: [],
    });
  });

  it('aggregates unique countries, trips, continents, days, and ignores invalid dates for firstTrip/lastTrip', () => {
    const visits: Visit[] = [
      {
        id: '1',
        countryCode: 'JPN',
        startDate: '2026-04-01',
        endDate: '2026-04-05',
        purpose: 'leisure',
      },
      {
        id: '2',
        countryCode: 'jpn',
        startDate: '2026-06-10',
        endDate: '2026-06-12',
        purpose: 'business',
      },
      {
        id: '3',
        countryCode: 'FRA',
        startDate: '2027-02-30', // invalid date ignored
        endDate: '2026-05-01',
        purpose: 'leisure',
      },
    ];

    const stats = computeTravelStats(visits, countries);
    expect(stats.countryCount).toBe(2);
    expect(stats.tripCount).toBe(3);
    expect(stats.continentCount).toBe(2);
    expect(stats.totalDays).toBe(5 + 3);
    expect(stats.firstTrip).toBe('2026-04-01');
    expect(stats.lastTrip).toBe('2026-06-12');
    expect(stats.visitedCodes).toEqual(['FRA', 'JPN']);
  });
});

describe('computeWishlistPlannedDays', () => {
  it('sums both estimatedDays and dates-mode trips while ignoring invalid or notSet items', () => {
    const items: PlannedTrip[] = [
      {
        id: 'w1',
        countryCode: 'JPN',
        createdAt: '2026-01-01T00:00:00.000Z',
        purpose: 'leisure',
        durationMode: 'estimatedDays',
        estimatedDays: 7,
      },
      {
        id: 'w2',
        countryCode: 'FRA',
        createdAt: '2026-01-02T00:00:00.000Z',
        purpose: 'leisure',
        durationMode: 'dates',
        startDate: '2027-05-01',
        endDate: '2027-05-10',
      },
      {
        id: 'w3',
        countryCode: 'ISL',
        createdAt: '2026-01-03T00:00:00.000Z',
        purpose: 'leisure',
        durationMode: 'notSet',
        estimatedDays: 99,
      },
      {
        id: 'w4',
        countryCode: 'ITA',
        createdAt: '2026-01-04T00:00:00.000Z',
        purpose: 'leisure',
        durationMode: 'dates',
        startDate: '2027-05-10',
        endDate: '2027-05-01', // inverted -> 0
      },
      {
        id: 'w5',
        countryCode: 'ESP',
        createdAt: '2026-01-05T00:00:00.000Z',
        purpose: 'leisure',
        durationMode: 'estimatedDays',
        estimatedDays: -5,
      },
    ];

    expect(computeWishlistPlannedDays(items)).toBe(7 + 10);
  });
});
