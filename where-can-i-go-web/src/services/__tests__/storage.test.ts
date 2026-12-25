import { describe, expect, it } from 'vitest';
import { MAX_BACKUP_RECORDS } from '../../domain/backup';
import {
  createSerializedWriteQueue,
  sanitizeLoadedAppData,
  sanitizeLoadedPreferences,
} from '../storage';

describe('storage sanitization & write serialization', () => {
  it('sanitizes corrupt preferences to safe defaults', () => {
    expect(sanitizeLoadedPreferences(null)).toBeNull();
    expect(sanitizeLoadedPreferences('bad')).toBeNull();
    expect(sanitizeLoadedPreferences([])).toBeNull();

    expect(
      sanitizeLoadedPreferences({
        language: 'fr',
        theme: 'neon',
        searchEngine: 'yahoo',
      }),
    ).toEqual({
      language: 'auto',
      theme: 'system',
      searchEngine: 'google',
    });

    expect(
      sanitizeLoadedPreferences({
        language: 'zh-Hant',
        theme: 'dark',
        searchEngine: 'duckduckgo',
      }),
    ).toEqual({
      language: 'zh-Hant',
      theme: 'dark',
      searchEngine: 'duckduckgo',
    });
  });

  it('sanitizes corrupt AppData records and drops invalid entries', () => {
    expect(sanitizeLoadedAppData(null)).toBeNull();
    expect(sanitizeLoadedAppData({ passportCode: 'USA' })).toBeNull();

    const cleaned = sanitizeLoadedAppData({
      passportCode: 'hkg',
      personalVisas: [
        null,
        { id: 'bad-code', countryCode: 'INVALID', expiryDate: '2028-01-01' },
        { id: '__proto__', countryCode: 'USA', expiryDate: '2028-01-01' },
        {
          id: 'ok-visa',
          countryCode: 'fra',
          visaType: 'Schengen',
          duration: '90d',
          expiryDate: '2028-05-01',
          effectiveDate: '2029-01-01', // inverted -> cleared to null
          coverage: 'schengen_area',
        },
      ],
      visits: [
        'corrupt',
        { id: 'v1', countryCode: 'jpn', purpose: 'unknown', startDate: '2026-04-01', endDate: '2026-04-05' },
        { id: 'v2', countryCode: '12', purpose: 'leisure' },
      ],
      wishlist: [
        {
          id: 'w1',
          countryCode: 'isl',
          createdAt: '2026-01-01T00:00:00.000Z',
          purpose: 'leisure',
          durationMode: 'estimatedDays',
          estimatedDays: 99999,
        },
        null,
      ],
    });

    expect(cleaned).not.toBeNull();
    expect(cleaned!.passportCode).toBe('HKG');
    expect(cleaned!.personalVisas).toHaveLength(1);
    expect(cleaned!.personalVisas[0]).toMatchObject({
      id: 'ok-visa',
      countryCode: 'FRA',
      effectiveDate: null,
      coverage: 'schengen_area',
    });
    expect(cleaned!.visits).toHaveLength(1);
    expect(cleaned!.visits[0]).toMatchObject({
      id: 'v1',
      countryCode: 'JPN',
      purpose: 'other',
    });
    expect(cleaned!.wishlist).toHaveLength(1);
    expect(cleaned!.wishlist[0].estimatedDays).toBe(3650);
  });

  it('serializes concurrent writes strictly in submission order', async () => {
    const queue = createSerializedWriteQueue();
    const order: number[] = [];

    const p1 = queue.enqueue(async () => {
      await new Promise((r) => setTimeout(r, 30));
      order.push(1);
      return true;
    });
    const p2 = queue.enqueue(async () => {
      await new Promise((r) => setTimeout(r, 5));
      order.push(2);
      return true;
    });
    const p3 = queue.enqueue(async () => {
      order.push(3);
      return false;
    });

    expect(await Promise.all([p1, p2, p3])).toEqual([true, true, false]);
    expect(order).toEqual([1, 2, 3]);
  });

  it('enforces record caps, attachment caps, strict plain objects, and nullifies non-positive estimatedDays', () => {
    expect(sanitizeLoadedPreferences(new Date())).toBeNull();
    expect(sanitizeLoadedAppData(new Date())).toBeNull();

    const manyVisits = Array.from({ length: MAX_BACKUP_RECORDS + 50 }, (_, i) => ({
      id: `v-${i}`,
      countryCode: 'JPN',
    }));
    const capped = sanitizeLoadedAppData({
      passportCode: 'HKG',
      personalVisas: [
        {
          id: 'visa-att',
          countryCode: 'USA',
          expiryDate: '2028-01-01',
          attachmentFileNames: Array.from({ length: 30 }, (_, i) => `file-${i}.pdf`),
        },
      ],
      visits: manyVisits,
      wishlist: [
        {
          id: 'w-zero',
          countryCode: 'FRA',
          durationMode: 'estimatedDays',
          estimatedDays: 0,
        },
        {
          id: 'w-neg',
          countryCode: 'ITA',
          durationMode: 'estimatedDays',
          estimatedDays: -3,
        },
      ],
    });

    expect(capped).not.toBeNull();
    expect(capped!.personalVisas[0].attachmentFileNames).toHaveLength(20);
    expect(
      capped!.personalVisas.length + capped!.visits.length + capped!.wishlist.length,
    ).toBe(MAX_BACKUP_RECORDS);

    const zeroEst = sanitizeLoadedAppData({
      passportCode: 'HKG',
      personalVisas: [],
      visits: [],
      wishlist: [
        { id: 'w1', countryCode: 'FRA', durationMode: 'estimatedDays', estimatedDays: 0 },
        { id: 'w2', countryCode: 'ITA', durationMode: 'estimatedDays', estimatedDays: -4 },
      ],
    });
    expect(zeroEst!.wishlist[0].estimatedDays).toBeNull();
    expect(zeroEst!.wishlist[1].estimatedDays).toBeNull();
  });
});
