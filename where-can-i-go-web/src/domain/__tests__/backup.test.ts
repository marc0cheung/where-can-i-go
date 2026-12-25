import { describe, expect, it } from 'vitest';
import {
  BACKUP_FORMAT,
  BACKUP_SCHEMA_VERSION,
  BackupValidationError,
  MAX_BACKUP_BYTES,
  MAX_BACKUP_RECORDS,
  MAX_ESTIMATED_DAYS,
  MAX_TEXT_LENGTH,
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

function makeMinimalBackup(overrides: Record<string, unknown> = {}) {
  return {
    format: BACKUP_FORMAT,
    schemaVersion: BACKUP_SCHEMA_VERSION,
    kind: 'fullBackup',
    exportedAt: '2026-12-24T00:00:00.000Z',
    app: { version: '1.0.0', platform: 'Web' },
    passport: { code: 'HKG' },
    personalVisas: [],
    visits: [],
    wishlist: [],
    ...overrides,
  };
}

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

  it('rejects invalid format, non-object root, or newer schemaVersion', () => {
    expect(() =>
      parseAndValidateBackup(JSON.stringify({ format: 'wrong', schemaVersion: 1 })),
    ).toThrow(BackupValidationError);

    expect(() => parseAndValidateBackup('[]')).toThrow(BackupValidationError);
    expect(() => parseAndValidateBackup('"hello"')).toThrow(BackupValidationError);

    expect(() =>
      parseAndValidateBackup(
        JSON.stringify({ format: BACKUP_FORMAT, schemaVersion: 99, kind: 'fullBackup' }),
      ),
    ).toThrow(BackupValidationError);
  });

  it('replace mode overwrites passport, removes completed wishlist items, and deduplicates duplicate IDs', () => {
    const incoming = exportBackupV1({
      passportCode: 'TWN',
      personalVisas: [
        {
          id: 'dup-visa',
          countryCode: 'USA',
          visaType: 'First',
          duration: '90d',
          expiryDate: '2028-01-01',
          coverage: 'issuing_country',
        },
        {
          id: 'dup-visa',
          countryCode: 'GBR',
          visaType: 'Second',
          duration: '180d',
          expiryDate: '2029-01-01',
          coverage: 'issuing_country',
        },
      ],
      visits: [
        { id: 'wish-1', countryCode: 'ISL', purpose: 'leisure' },
        { id: 'wish-1', countryCode: 'JPN', purpose: 'business' },
      ],
      wishlist: [
        {
          id: 'wish-1',
          countryCode: 'ISL',
          createdAt: '2026-10-01T00:00:00.000Z',
          purpose: 'leisure',
          durationMode: 'notSet',
        },
        {
          id: 'dup-wish',
          countryCode: 'NZL',
          createdAt: '2026-10-01T00:00:00.000Z',
          purpose: 'leisure',
          durationMode: 'notSet',
        },
        {
          id: 'dup-wish',
          countryCode: 'AUS',
          createdAt: '2026-10-02T00:00:00.000Z',
          purpose: 'leisure',
          durationMode: 'notSet',
        },
      ],
    });

    const next = applyBackupImport(sampleData, incoming, 'replace');
    expect(next.passportCode).toBe('TWN');
    expect(next.personalVisas).toHaveLength(1);
    expect(next.personalVisas[0].visaType).toBe('First');
    expect(next.visits).toHaveLength(1);
    expect(next.visits[0].countryCode).toBe('ISL');
    expect(next.wishlist.map((w) => w.id)).toEqual(['dup-wish']);
    expect(next.wishlist[0].countryCode).toBe('NZL');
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
          id: 'visit-2',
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

describe('backup security & boundary hardening', () => {
  it('rejects oversized payloads before parsing', () => {
    const oversized = ' '.repeat(MAX_BACKUP_BYTES + 1);
    try {
      parseAndValidateBackup(oversized);
      expect.fail('Expected BackupValidationError');
    } catch (err) {
      expect(err).toBeInstanceOf(BackupValidationError);
      expect((err as BackupValidationError).code).toBe('payload_too_large');
    }
  });

  it('rejects backups exceeding MAX_BACKUP_RECORDS', () => {
    const visits = Array.from({ length: MAX_BACKUP_RECORDS + 1 }, (_, i) => ({
      id: `v-${i}`,
      countryCode: 'JPN',
    }));
    try {
      parseAndValidateBackup(JSON.stringify(makeMinimalBackup({ visits })));
      expect.fail('Expected BackupValidationError');
    } catch (err) {
      expect(err).toBeInstanceOf(BackupValidationError);
      expect((err as BackupValidationError).code).toBe('too_many_records');
    }
  });

  it('rejects prototype pollution keys and dangerous IDs', () => {
    const protoPayload = `{"format":"${BACKUP_FORMAT}","schemaVersion":1,"kind":"fullBackup","__proto__":{"polluted":true},"personalVisas":[],"visits":[],"wishlist":[]}`;
    expect(() => parseAndValidateBackup(protoPayload)).toThrow(BackupValidationError);

    const ctorPayload = JSON.stringify(
      makeMinimalBackup({
        visits: [{ id: 'constructor', countryCode: 'JPN' }],
      }),
    );
    expect(() => parseAndValidateBackup(ctorPayload)).toThrow(BackupValidationError);

    const protoIdPayload = JSON.stringify(
      makeMinimalBackup({
        visits: [{ id: '__proto__', countryCode: 'JPN' }],
      }),
    );
    expect(() => parseAndValidateBackup(protoIdPayload)).toThrow(BackupValidationError);
  });

  it('rejects unsupported passport codes with unsupported_passport code', () => {
    const raw = JSON.stringify(makeMinimalBackup({ passport: { code: 'USA' } }));
    try {
      parseAndValidateBackup(raw);
      expect.fail('Expected BackupValidationError');
    } catch (err) {
      expect(err).toBeInstanceOf(BackupValidationError);
      expect((err as BackupValidationError).code).toBe('unsupported_passport');
    }
  });

  it('rejects invalid calendar dates and inverted date ranges', () => {
    const badVisaDate = JSON.stringify(
      makeMinimalBackup({
        personalVisas: [
          { id: 'v1', countryCode: 'USA', expiryDate: '2027-02-30' },
        ],
      }),
    );
    expect(() => parseAndValidateBackup(badVisaDate)).toThrow(BackupValidationError);

    const invertedVisa = JSON.stringify(
      makeMinimalBackup({
        personalVisas: [
          {
            id: 'v1',
            countryCode: 'USA',
            effectiveDate: '2028-05-02',
            expiryDate: '2028-05-01',
          },
        ],
      }),
    );
    expect(() => parseAndValidateBackup(invertedVisa)).toThrow(BackupValidationError);

    const invertedVisit = JSON.stringify(
      makeMinimalBackup({
        visits: [
          {
            id: 't1',
            countryCode: 'JPN',
            startDate: '2026-05-10',
            endDate: '2026-05-01',
          },
        ],
      }),
    );
    expect(() => parseAndValidateBackup(invertedVisit)).toThrow(BackupValidationError);

    const invertedWishlist = JSON.stringify(
      makeMinimalBackup({
        wishlist: [
          {
            id: 'w1',
            countryCode: 'JPN',
            createdAt: '2026-01-01T00:00:00.000Z',
            durationMode: 'dates',
            startDate: '2026-08-10',
            endDate: '2026-08-01',
          },
        ],
      }),
    );
    expect(() => parseAndValidateBackup(invertedWishlist)).toThrow(BackupValidationError);
  });

  it('validates createdAt, caps estimatedDays, and caps text lengths without echoing untrusted values in errors', () => {
    const badCreatedAt = JSON.stringify(
      makeMinimalBackup({
        wishlist: [{ id: 'w1', countryCode: 'JPN', createdAt: 'not-a-date' }],
      }),
    );
    expect(() => parseAndValidateBackup(badCreatedAt)).toThrow(BackupValidationError);

    const longText = 'x'.repeat(MAX_TEXT_LENGTH + 200);
    const parsed = parseAndValidateBackup(
      JSON.stringify(
        makeMinimalBackup({
          personalVisas: [
            {
              id: 'v1',
              countryCode: 'USA',
              visaType: longText,
              duration: longText,
              notes: longText,
              expiryDate: '2028-01-01',
            },
          ],
          wishlist: [
            {
              id: 'w1',
              countryCode: 'JPN',
              createdAt: '2026-01-01T00:00:00.000Z',
              location: longText,
              notes: longText,
              durationMode: 'estimatedDays',
              estimatedDays: 999_999_999,
            },
          ],
        }),
      ),
    );

    expect(parsed.backup.personalVisas[0].visaType.length).toBe(MAX_TEXT_LENGTH);
    expect(parsed.backup.personalVisas[0].duration.length).toBe(MAX_TEXT_LENGTH);
    expect(parsed.backup.personalVisas[0].notes?.length).toBe(MAX_TEXT_LENGTH);
    expect(parsed.backup.wishlist[0].location?.length).toBe(MAX_TEXT_LENGTH);
    expect(parsed.backup.wishlist[0].estimatedDays).toBe(MAX_ESTIMATED_DAYS);

    // Error messages must not echo raw untrusted payloads
    const secretPayload = '<script>alert("xss")</script>';
    try {
      parseAndValidateBackup(
        JSON.stringify(
          makeMinimalBackup({
            visits: [{ id: 't1', countryCode: secretPayload }],
          }),
        ),
      );
      expect.fail('Expected BackupValidationError');
    } catch (err) {
      expect((err as Error).message).not.toContain(secretPayload);
    }
  });

  it('rejects non-plain-object items inside record arrays', () => {
    const raw = JSON.stringify(makeMinimalBackup({ visits: [null] }));
    expect(() => parseAndValidateBackup(raw)).toThrow(BackupValidationError);

    const rawArr = JSON.stringify(makeMinimalBackup({ visits: [[]] }));
    expect(() => parseAndValidateBackup(rawArr)).toThrow(BackupValidationError);

    const rawNotArray = JSON.stringify(makeMinimalBackup({ visits: 'bad' }));
    expect(() => parseAndValidateBackup(rawNotArray)).toThrow(BackupValidationError);
  });

  it('rejects deeply nested JSON (15,000 levels) with BackupValidationError instead of RangeError', () => {
    const deeplyNested = '['.repeat(15_000) + ']'.repeat(15_000);
    try {
      parseAndValidateBackup(deeplyNested);
      expect.fail('Expected BackupValidationError');
    } catch (err) {
      expect(err).toBeInstanceOf(BackupValidationError);
      expect((err as BackupValidationError).code).toBe('invalid_format');
    }
  });

  it('normalizes zero and negative estimatedDays to null instead of 1', () => {
    const parsed = parseAndValidateBackup(
      JSON.stringify(
        makeMinimalBackup({
          wishlist: [
            {
              id: 'w-zero',
              countryCode: 'JPN',
              createdAt: '2026-01-01T00:00:00.000Z',
              durationMode: 'estimatedDays',
              estimatedDays: 0,
            },
            {
              id: 'w-neg',
              countryCode: 'FRA',
              createdAt: '2026-01-01T00:00:00.000Z',
              durationMode: 'estimatedDays',
              estimatedDays: -5,
            },
          ],
        }),
      ),
    );
    expect(parsed.backup.wishlist[0].estimatedDays).toBeNull();
    expect(parsed.backup.wishlist[1].estimatedDays).toBeNull();
  });
});
