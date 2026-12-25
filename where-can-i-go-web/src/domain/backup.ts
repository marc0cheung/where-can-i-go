import {
  SCHENGEN_COUNTRY_CODES,
  isSupportedPassportCode,
  isValidYmd,
  type AppData,
  type PersonalVisa,
  type PlannedDurationMode,
  type PlannedTrip,
  type VisaCoverage,
  type Visit,
  type VisitPurpose,
} from './types';

export const BACKUP_FORMAT = 'wherecanigo.backup';
export const BACKUP_SCHEMA_VERSION = 1;
export const BACKUP_KIND_FULL = 'fullBackup';

export const MAX_BACKUP_BYTES = 5 * 1024 * 1024;
export const MAX_BACKUP_RECORDS = 5000;
export const MAX_TEXT_LENGTH = 500;
export const MAX_ESTIMATED_DAYS = 3650;
export const MAX_JSON_DEPTH = 16;
export const MAX_JSON_NODES = 100_000;
const MAX_ID_LENGTH = 128;

const FORBIDDEN_KEYS = new Set(['__proto__', 'constructor', 'prototype']);

const VALID_PURPOSES = new Set<VisitPurpose>([
  'leisure',
  'business',
  'family',
  'transit',
  'study',
  'other',
]);

const VALID_DURATION_MODES = new Set<PlannedDurationMode>([
  'notSet',
  'estimatedDays',
  'dates',
]);

const ISO3_RE = /^[A-Z]{3}$/;

export interface BackupPersonalVisaRecord {
  id: string;
  countryCode: string;
  visaType: string;
  duration: string;
  expiryDate: string;
  effectiveDate?: string | null;
  notes?: string | null;
  coverage?: string | null;
}

export interface BackupVisitRecord {
  id: string;
  countryCode: string;
  startDate?: string | null;
  endDate?: string | null;
  purpose?: string | null;
  location?: string | null;
  notes?: string | null;
}

export interface BackupWishlistRecord {
  id: string;
  countryCode: string;
  createdAt: string;
  location?: string | null;
  purpose?: string | null;
  notes?: string | null;
  durationMode?: string | null;
  estimatedDays?: number | null;
  startDate?: string | null;
  endDate?: string | null;
}

export interface UserDataBackupV1 {
  format: typeof BACKUP_FORMAT;
  schemaVersion: typeof BACKUP_SCHEMA_VERSION;
  kind: typeof BACKUP_KIND_FULL;
  exportedAt: string;
  app: {
    version: string;
    build?: string;
    platform: string;
  };
  passport?: {
    code: string;
  } | null;
  personalVisas: BackupPersonalVisaRecord[];
  visits: BackupVisitRecord[];
  wishlist: BackupWishlistRecord[];
}

export type BackupImportMode = 'replace' | 'merge';

export interface BackupPreview {
  passportCode: string | null;
  exportedAt: string | null;
  platform: string | null;
  personalVisasCount: number;
  visitsCount: number;
  wishlistCount: number;
}

export interface BackupParseResult {
  backup: UserDataBackupV1;
  preview: BackupPreview;
}

export type BackupValidationErrorCode =
  | 'payload_too_large'
  | 'too_many_records'
  | 'invalid_json'
  | 'invalid_format'
  | 'unsupported_version'
  | 'invalid_kind'
  | 'unsupported_passport'
  | 'invalid_record';

export class BackupValidationError extends Error {
  constructor(
    public readonly code: BackupValidationErrorCode,
    message: string,
  ) {
    super(message);
    this.name = 'BackupValidationError';
  }
}

export function exportBackupV1(data: AppData, version = '1.0.0'): UserDataBackupV1 {
  return {
    format: BACKUP_FORMAT,
    schemaVersion: BACKUP_SCHEMA_VERSION,
    kind: BACKUP_KIND_FULL,
    exportedAt: new Date().toISOString(),
    app: {
      version,
      build: '1',
      platform: 'Web',
    },
    passport: {
      code: data.passportCode.toUpperCase(),
    },
    personalVisas: data.personalVisas.map((v) => ({
      id: v.id,
      countryCode: v.countryCode.toUpperCase(),
      visaType: v.visaType,
      duration: v.duration,
      expiryDate: v.expiryDate,
      ...(v.effectiveDate ? { effectiveDate: v.effectiveDate } : {}),
      ...(v.notes ? { notes: v.notes } : {}),
      coverage: v.coverage,
    })),
    visits: data.visits.map((v) => ({
      id: v.id,
      countryCode: v.countryCode.toUpperCase(),
      ...(v.startDate ? { startDate: v.startDate } : {}),
      ...(v.endDate ? { endDate: v.endDate } : {}),
      purpose: v.purpose,
      ...(v.location ? { location: v.location } : {}),
      ...(v.notes ? { notes: v.notes } : {}),
    })),
    wishlist: data.wishlist.map((w) => ({
      id: w.id,
      countryCode: w.countryCode.toUpperCase(),
      createdAt: w.createdAt,
      ...(w.location ? { location: w.location } : {}),
      purpose: w.purpose,
      ...(w.notes ? { notes: w.notes } : {}),
      durationMode: w.durationMode,
      ...(w.estimatedDays != null ? { estimatedDays: w.estimatedDays } : {}),
      ...(w.startDate ? { startDate: w.startDate } : {}),
      ...(w.endDate ? { endDate: w.endDate } : {}),
    })),
  };
}

function isPlainObject(value: unknown): value is Record<string, unknown> {
  if (value === null || typeof value !== 'object' || Array.isArray(value)) {
    return false;
  }
  const proto = Object.getPrototypeOf(value);
  return proto === Object.prototype || proto === null;
}

function assertNoForbiddenKeys(root: unknown): void {
  const stack: Array<{ value: unknown; depth: number }> = [{ value: root, depth: 0 }];
  let visited = 0;

  while (stack.length > 0) {
    const current = stack.pop()!;
    visited += 1;
    if (visited > MAX_JSON_NODES) {
      throw new BackupValidationError('invalid_format', 'Backup JSON is too complex.');
    }
    if (current.depth > MAX_JSON_DEPTH) {
      throw new BackupValidationError(
        'invalid_format',
        'Backup JSON nesting exceeds maximum depth.',
      );
    }

    const { value, depth } = current;
    if (Array.isArray(value)) {
      for (let i = 0; i < value.length; i += 1) {
        const item = value[i];
        if (item !== null && typeof item === 'object') {
          stack.push({ value: item, depth: depth + 1 });
        }
      }
    } else if (value !== null && typeof value === 'object') {
      const keys = Object.keys(value as Record<string, unknown>);
      for (let i = 0; i < keys.length; i += 1) {
        const key = keys[i];
        if (FORBIDDEN_KEYS.has(key)) {
          throw new BackupValidationError(
            'invalid_format',
            'Backup contains a forbidden property key.',
          );
        }
        const child = (value as Record<string, unknown>)[key];
        if (child !== null && typeof child === 'object') {
          stack.push({ value: child, depth: depth + 1 });
        }
      }
    }
  }
}

function requireIso3(value: unknown, label: string): string {
  if (typeof value !== 'string') {
    throw new BackupValidationError('invalid_record', `Missing country code in ${label}.`);
  }
  const normalized = value.trim().toUpperCase();
  if (!ISO3_RE.test(normalized)) {
    throw new BackupValidationError('invalid_record', `Invalid country code in ${label}.`);
  }
  return normalized;
}

function requireId(value: unknown, label: string): string {
  if (typeof value !== 'string') {
    throw new BackupValidationError('invalid_record', `Invalid ID in ${label}.`);
  }
  const trimmed = value.trim();
  if (
    trimmed.length === 0 ||
    trimmed.length > MAX_ID_LENGTH ||
    FORBIDDEN_KEYS.has(trimmed)
  ) {
    throw new BackupValidationError('invalid_record', `Invalid ID in ${label}.`);
  }
  return trimmed;
}

function clampText(value: unknown, maxLen = MAX_TEXT_LENGTH): string {
  if (typeof value !== 'string') return '';
  return value.trim().slice(0, maxLen);
}

function clampOptionalText(value: unknown, maxLen = MAX_TEXT_LENGTH): string | null {
  const text = clampText(value, maxLen);
  return text.length > 0 ? text : null;
}

function normalizePurpose(value: unknown): VisitPurpose {
  if (typeof value === 'string' && VALID_PURPOSES.has(value as VisitPurpose)) {
    return value as VisitPurpose;
  }
  return typeof value === 'string' ? 'other' : 'leisure';
}

function normalizeCoverage(value: unknown, countryCode: string): VisaCoverage {
  if (
    value === 'schengen_area' &&
    SCHENGEN_COUNTRY_CODES.has(countryCode.toUpperCase())
  ) {
    return 'schengen_area';
  }
  return 'issuing_country';
}

function normalizeOptionalYmd(value: unknown, label: string): string | null {
  if (value == null || value === '') return null;
  if (!isValidYmd(value)) {
    throw new BackupValidationError('invalid_record', `Invalid date in ${label}.`);
  }
  return value;
}

function normalizeCreatedAt(value: unknown, label: string): string {
  if (value == null || value === '') {
    return new Date().toISOString();
  }
  if (typeof value !== 'string' || value.length > 64 || Number.isNaN(Date.parse(value))) {
    throw new BackupValidationError('invalid_record', `Invalid createdAt in ${label}.`);
  }
  return value;
}

function requireRecordArray(value: unknown, label: string): unknown[] {
  if (value === undefined) return [];
  if (!Array.isArray(value)) {
    throw new BackupValidationError('invalid_format', `Invalid ${label} list.`);
  }
  return value;
}

export function parseAndValidateBackup(rawText: string): BackupParseResult {
  if (
    typeof rawText !== 'string' ||
    rawText.length > MAX_BACKUP_BYTES ||
    new TextEncoder().encode(rawText).byteLength > MAX_BACKUP_BYTES
  ) {
    throw new BackupValidationError(
      'payload_too_large',
      'Backup file exceeds the maximum supported size.',
    );
  }

  let obj: unknown;
  try {
    obj = JSON.parse(rawText);
  } catch {
    throw new BackupValidationError('invalid_json', 'File is not valid JSON.');
  }

  assertNoForbiddenKeys(obj);

  if (!isPlainObject(obj)) {
    throw new BackupValidationError('invalid_format', 'Invalid backup structure.');
  }

  const record = obj;
  if (record.format !== BACKUP_FORMAT) {
    throw new BackupValidationError('invalid_format', 'Unexpected backup format.');
  }

  if (record.schemaVersion !== BACKUP_SCHEMA_VERSION) {
    throw new BackupValidationError(
      'unsupported_version',
      'Unsupported backup schema version.',
    );
  }

  if (record.kind !== undefined && record.kind !== BACKUP_KIND_FULL) {
    throw new BackupValidationError('invalid_kind', 'Unsupported backup kind.');
  }

  let passportCode: string | null = null;
  if (record.passport !== undefined && record.passport !== null) {
    if (!isPlainObject(record.passport)) {
      throw new BackupValidationError('invalid_format', 'Invalid passport section.');
    }
    if (record.passport.code !== undefined && record.passport.code !== null) {
      const code = requireIso3(record.passport.code, 'passport.code');
      if (!isSupportedPassportCode(code)) {
        throw new BackupValidationError(
          'unsupported_passport',
          'Unsupported passport code. Supported passports: HKG, MAC, CHN, TWN.',
        );
      }
      passportCode = code;
    }
  }

  const rawVisas = requireRecordArray(record.personalVisas, 'personalVisas');
  const rawVisits = requireRecordArray(record.visits, 'visits');
  const rawWishlist = requireRecordArray(record.wishlist, 'wishlist');

  const totalRecords = rawVisas.length + rawVisits.length + rawWishlist.length;
  if (totalRecords > MAX_BACKUP_RECORDS) {
    throw new BackupValidationError(
      'too_many_records',
      'Backup exceeds the maximum number of records.',
    );
  }

  const personalVisas: BackupPersonalVisaRecord[] = rawVisas.map((item, idx) => {
    if (!isPlainObject(item)) {
      throw new BackupValidationError(
        'invalid_record',
        `Invalid record in personalVisas[${idx}].`,
      );
    }
    const countryCode = requireIso3(item.countryCode, `personalVisas[${idx}].countryCode`);
    if (!isValidYmd(item.expiryDate)) {
      throw new BackupValidationError(
        'invalid_record',
        `Invalid expiryDate in personalVisas[${idx}].`,
      );
    }
    const effectiveDate = normalizeOptionalYmd(
      item.effectiveDate,
      `personalVisas[${idx}].effectiveDate`,
    );
    if (effectiveDate && effectiveDate > item.expiryDate) {
      throw new BackupValidationError(
        'invalid_record',
        `Invalid date range in personalVisas[${idx}].`,
      );
    }
    return {
      id: requireId(item.id, `personalVisas[${idx}]`),
      countryCode,
      visaType: clampText(item.visaType),
      duration: clampText(item.duration),
      expiryDate: item.expiryDate,
      effectiveDate,
      notes: clampOptionalText(item.notes),
      coverage: normalizeCoverage(item.coverage, countryCode),
    };
  });

  const visits: BackupVisitRecord[] = rawVisits.map((item, idx) => {
    if (!isPlainObject(item)) {
      throw new BackupValidationError('invalid_record', `Invalid record in visits[${idx}].`);
    }
    const startDate = normalizeOptionalYmd(item.startDate, `visits[${idx}].startDate`);
    const endDate = normalizeOptionalYmd(item.endDate, `visits[${idx}].endDate`);
    if (startDate && endDate && endDate < startDate) {
      throw new BackupValidationError(
        'invalid_record',
        `Invalid date range in visits[${idx}].`,
      );
    }
    return {
      id: requireId(item.id, `visits[${idx}]`),
      countryCode: requireIso3(item.countryCode, `visits[${idx}].countryCode`),
      startDate,
      endDate,
      purpose: normalizePurpose(item.purpose),
      location: clampOptionalText(item.location),
      notes: clampOptionalText(item.notes),
    };
  });

  const wishlist: BackupWishlistRecord[] = rawWishlist.map((item, idx) => {
    if (!isPlainObject(item)) {
      throw new BackupValidationError(
        'invalid_record',
        `Invalid record in wishlist[${idx}].`,
      );
    }
    const durationMode: PlannedDurationMode =
      typeof item.durationMode === 'string' &&
      VALID_DURATION_MODES.has(item.durationMode as PlannedDurationMode)
        ? (item.durationMode as PlannedDurationMode)
        : 'notSet';
    const startDate = normalizeOptionalYmd(item.startDate, `wishlist[${idx}].startDate`);
    const endDate = normalizeOptionalYmd(item.endDate, `wishlist[${idx}].endDate`);
    if (startDate && endDate && endDate < startDate) {
      throw new BackupValidationError(
        'invalid_record',
        `Invalid date range in wishlist[${idx}].`,
      );
    }
    return {
      id: requireId(item.id, `wishlist[${idx}]`),
      countryCode: requireIso3(item.countryCode, `wishlist[${idx}].countryCode`),
      createdAt: normalizeCreatedAt(item.createdAt, `wishlist[${idx}]`),
      location: clampOptionalText(item.location),
      purpose: normalizePurpose(item.purpose),
      notes: clampOptionalText(item.notes),
      durationMode,
      estimatedDays:
        typeof item.estimatedDays === 'number' &&
        Number.isFinite(item.estimatedDays) &&
        item.estimatedDays > 0
          ? Math.min(MAX_ESTIMATED_DAYS, Math.max(1, Math.round(item.estimatedDays)))
          : null,
      startDate,
      endDate,
    };
  });

  const appInfo = isPlainObject(record.app) ? record.app : {};
  const exportedAt =
    typeof record.exportedAt === 'string' &&
    record.exportedAt.length <= 64 &&
    !Number.isNaN(Date.parse(record.exportedAt))
      ? record.exportedAt
      : null;

  const backup: UserDataBackupV1 = {
    format: BACKUP_FORMAT,
    schemaVersion: BACKUP_SCHEMA_VERSION,
    kind: BACKUP_KIND_FULL,
    exportedAt: exportedAt ?? new Date().toISOString(),
    app: {
      version: clampText(appInfo.version, 32) || '1.0.0',
      build: clampOptionalText(appInfo.build, 32) ?? undefined,
      platform: clampText(appInfo.platform, 32) || 'Unknown',
    },
    passport: passportCode ? { code: passportCode } : null,
    personalVisas,
    visits,
    wishlist,
  };

  return {
    backup,
    preview: {
      passportCode,
      exportedAt,
      platform: clampOptionalText(appInfo.platform, 32),
      personalVisasCount: personalVisas.length,
      visitsCount: visits.length,
      wishlistCount: wishlist.length,
    },
  };
}

function toPersonalVisa(r: BackupPersonalVisaRecord): PersonalVisa {
  const countryCode = r.countryCode.toUpperCase();
  return {
    id: r.id,
    countryCode,
    visaType: r.visaType,
    duration: r.duration,
    expiryDate: r.expiryDate,
    effectiveDate: r.effectiveDate ?? null,
    notes: r.notes ?? null,
    coverage: normalizeCoverage(r.coverage, countryCode),
  };
}

function toVisit(r: BackupVisitRecord): Visit {
  return {
    id: r.id,
    countryCode: r.countryCode.toUpperCase(),
    startDate: r.startDate ?? null,
    endDate: r.endDate ?? null,
    purpose: normalizePurpose(r.purpose),
    location: r.location ?? null,
    notes: r.notes ?? null,
  };
}

function toPlannedTrip(r: BackupWishlistRecord): PlannedTrip {
  const durationMode: PlannedDurationMode =
    typeof r.durationMode === 'string' &&
    VALID_DURATION_MODES.has(r.durationMode as PlannedDurationMode)
      ? (r.durationMode as PlannedDurationMode)
      : 'notSet';
  return {
    id: r.id,
    countryCode: r.countryCode.toUpperCase(),
    createdAt: r.createdAt,
    location: r.location ?? null,
    purpose: normalizePurpose(r.purpose),
    notes: r.notes ?? null,
    durationMode,
    estimatedDays: durationMode === 'estimatedDays' ? (r.estimatedDays ?? null) : null,
    startDate: durationMode === 'dates' ? (r.startDate ?? null) : null,
    endDate: durationMode === 'dates' ? (r.endDate ?? null) : null,
  };
}

function deduplicateById<T extends { id: string }>(items: T[]): T[] {
  const seen = new Set<string>();
  const result: T[] = [];
  for (const item of items) {
    if (!seen.has(item.id)) {
      seen.add(item.id);
      result.push(item);
    }
  }
  return result;
}

export function applyBackupImport(
  current: AppData,
  backup: UserDataBackupV1,
  mode: BackupImportMode,
): AppData {
  const incomingVisas = deduplicateById(backup.personalVisas.map(toPersonalVisa));
  const incomingVisits = deduplicateById(backup.visits.map(toVisit));
  const incomingWishlist = deduplicateById(backup.wishlist.map(toPlannedTrip));

  if (mode === 'replace') {
    const visitedIds = new Set(incomingVisits.map((v) => v.id));
    const candidatePassport = backup.passport?.code?.toUpperCase();
    return {
      passportCode:
        candidatePassport && isSupportedPassportCode(candidatePassport)
          ? candidatePassport
          : current.passportCode,
      personalVisas: incomingVisas,
      visits: incomingVisits,
      // A wishlist item whose ID also exists as a visit counts as completed.
      wishlist: incomingWishlist.filter((w) => !visitedIds.has(w.id)),
    };
  }

  // Merge: current device wins; only unseen IDs are added.
  const visaIds = new Set(current.personalVisas.map((v) => v.id));
  const mergedVisas = [...current.personalVisas];
  for (const v of incomingVisas) {
    if (!visaIds.has(v.id)) {
      visaIds.add(v.id);
      mergedVisas.push(v);
    }
  }

  const visitIds = new Set(current.visits.map((v) => v.id));
  const mergedVisits = [...current.visits];
  for (const v of incomingVisits) {
    if (!visitIds.has(v.id)) {
      visitIds.add(v.id);
      mergedVisits.push(v);
    }
  }

  const wishlistIds = new Set(current.wishlist.map((w) => w.id));
  const mergedWishlist = [...current.wishlist.filter((w) => !visitIds.has(w.id))];
  for (const w of incomingWishlist) {
    if (!wishlistIds.has(w.id) && !visitIds.has(w.id)) {
      wishlistIds.add(w.id);
      mergedWishlist.push(w);
    }
  }

  return {
    passportCode: current.passportCode,
    personalVisas: mergedVisas,
    visits: mergedVisits,
    wishlist: mergedWishlist,
  };
}
