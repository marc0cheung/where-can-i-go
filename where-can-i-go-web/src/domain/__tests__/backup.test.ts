import { describe, expect, it } from 'vitest';
import {
  BACKUP_FORMAT,
  BACKUP_SCHEMA_VERSION,
  BackupValidationError,
  applyBackupImport,
  exportBackupV1,
  parseAndValidateBackup,
} from '../backup';
import type { AppData } from '../types';

const sampleData: AppData = {
  passportCode: 'HKG',
  personalVisas: [
    {
      id: 'visa-1',
      countryCode: 'FRA',
      visaType: 'Schengen',
      duration: '90 days',
      expiryDate: '2028-05-01',
      effectiveDate: null,
      notes: 'Multi-entry',
      coverage: 'schengen_area',
    },
  ],
  visits: [
    {
      id: 'visit-1',
      countryCode: 'JPN',
      startDate: '2026-04-01',
      endDate: '2026-04-07',
      purpose: 'leisure',
      location: 'Tokyo',
      notes: null,
    },
  ],
  wishlist: [
    {
      id: 'wish-1',
      countryCode: 'ISL',
      createdAt: '2026-10-01T00:00:00.000Z',
      purpose: 'leisure',
      durationMode: 'estimatedDays',
      estimatedDays: 10,
    },
  ],
};

describe('backup v1 compatibility', () => {
  it('exports valid wherecanigo.backup v1 schema and round-trips cleanly', () => {
    const exported = exportBackupV1(sampleData);
    expect(exported.format).toBe(BACKUP_FORMAT);
    expect(exported.schemaVersion).toBe(BACKUP_SCHEMA_VERSION);
    expect(exported.kind).toBe('fullBackup');
    expect(exported.passport?.code).toBe('HKG');
    expect(exported.personalVisas[0].expiryDate).toBe('2028-05-01');
    expect(exported.visits[0].startDate).toBe('2026-04-01');

    const parsed = parseAndValidateBackup(JSON.stringify(exported));
    expect(parsed.preview.personalVisasCount).toBe(1);
    expect(parsed.preview.visitsCount).toBe(1);
    expect(parsed.preview.wishlistCount).toBe(1);
  });

  it('rejects invalid format or newer schemaVersion', () => {
    expect(() =>
      parseAndValidateBackup(JSON.stringify({ format: 'wrong', schemaVersion: 1 })),
    ).toThrow(BackupValidationError);

    expect(() =>
      parseAndValidateBackup(
        JSON.stringify({ format: BACKUP_FORMAT, schemaVersion: 99, kind: 'fullBackup' }),
      ),
    ).toThrow(BackupValidationError);
  });

  it('replace mode overwrites passport and removes completed wishlist items', () => {
    const incoming = exportBackupV1({
      passportCode: 'TWN',
      personalVisas: [],
      visits: [
        {
          id: 'wish-1',
          countryCode: 'ISL',
          purpose: 'leisure',
        },
      ],
      wishlist: [
        {
          id: 'wish-1',
          countryCode: 'ISL',
          createdAt: '2026-10-01T00:00:00.000Z',
          purpose: 'leisure',
          durationMode: 'notSet',
        },
      ],
    });

    const next = applyBackupImport(sampleData, incoming, 'replace');
    expect(next.passportCode).toBe('TWN');
    expect(next.personalVisas).toHaveLength(0);
    expect(next.visits).toHaveLength(1);
    expect(next.wishlist).toHaveLength(0);
  });

  it('merge mode keeps current passport and adds only unseen IDs', () => {
    const incoming = exportBackupV1({
      passportCode: 'CHN',
      personalVisas: [sampleData.personalVisas[0]],
      visits: [
        sampleData.visits[0],
        { id: 'visit-2', countryCode: 'KOR', purpose: 'leisure' },
      ],
      wishlist: [
        {
          id: 'visit-2', // already visited -> dropped
          countryCode: 'KOR',
          createdAt: '2026-10-02T00:00:00.000Z',
          purpose: 'leisure',
          durationMode: 'notSet',
        },
        {
          id: 'wish-2',
          countryCode: 'NZL',
          createdAt: '2026-10-03T00:00:00.000Z',
          purpose: 'leisure',
          durationMode: 'notSet',
        },
      ],
    });

    const next = applyBackupImport(sampleData, incoming, 'merge');
    expect(next.passportCode).toBe('HKG');
    expect(next.personalVisas).toHaveLength(1);
    expect(next.visits.map((v) => v.id)).toEqual(['visit-1', 'visit-2']);
    expect(next.wishlist.map((w) => w.id)).toEqual(['wish-1', 'wish-2']);
  });
});
