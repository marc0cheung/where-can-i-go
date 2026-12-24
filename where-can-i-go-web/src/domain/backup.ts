import {
  SCHENGEN_COUNTRY_CODES,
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

export class BackupValidationError extends Error {
  constructor(
    public readonly code:
      | 'invalid_json'
      | 'invalid_format'
      | 'unsupported_version'
      | 'invalid_kind'
      | 'invalid_record',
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

function requireIso3(value: unknown, label: string): string {
  if (typeof value !== 'string') {
    throw new BackupValidationError('invalid_record', `${label} is missing.`);
  }
  const normalized = value.trim().toUpperCase();
  if (!ISO3_RE.test(normalized)) {
    throw new BackupValidationError('invalid_record', `Invalid country code: ${value}`);
  }
  return normalized;
}

function requireId(value: unknown, label: string): string {
  if (typeof value !== 'string' || value.trim().length === 0) {
    throw new BackupValidationError('invalid_record', `Invalid ID in ${label}.`);
  }
  return value.trim();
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
    throw new BackupValidationError('invalid_record', `Invalid date in ${label}: ${String(value)}`);
  }
  return value;
}

export function parseAndValidateBackup(rawText: string): BackupParseResult {
  let obj: unknown;
  try {
    obj = JSON.parse(rawText);
  } catch {
    throw new BackupValidationError('invalid_json', 'File is not valid JSON.');
  }

  if (!obj || typeof obj !== 'object') {
    throw new BackupValidationError('invalid_format', 'Invalid backup structure.');
  }

  const record = obj as Record<string, unknown>;
  if (record.format !== BACKUP_FORMAT) {
    throw new BackupValidationError(
      'invalid_format',
      `Unexpected backup format: ${String(record.format)}`,
    );
  }

  if (record.schemaVersion !== BACKUP_SCHEMA_VERSION) {
    throw new BackupValidationError(
      'unsupported_version',
      `Unsupported backup schema version: ${String(record.schemaVersion)}`,
    );
  }

  if (record.kind !== undefined && record.kind !== BACKUP_KIND_FULL) {
    throw new BackupValidationError(
      'invalid_kind',
      `Unsupported backup kind: ${String(record.kind)}`,
    );
  }

  const rawPassport = record.passport as { code?: unknown } | null | undefined;
  const passportCode = rawPassport?.code
    ? requireIso3(rawPassport.code, 'passport.code')
    : null;

  const rawVisas = Array.isArray(record.personalVisas) ? record.personalVisas : [];
  const rawVisits = Array.isArray(record.visits) ? record.visits : [];
  const rawWishlist = Array.isArray(record.wishlist) ? record.wishlist : [];

  const personalVisas: BackupPersonalVisaRecord[] = rawVisas.map((item, idx) => {
    const r = (item ?? {}) as Record<string, unknown>;
    const countryCode = requireIso3(r.countryCode, `personalVisas[${idx}].countryCode`);
    if (!isValidYmd(r.expiryDate)) {
      throw new BackupValidationError(
        'invalid_record',
        `Invalid expiryDate in personalVisas[${idx}].`,
      );
    }
    const effectiveDate = normalizeOptionalYmd(
      r.effectiveDate,
      `personalVisas[${idx}].effectiveDate`,
    );
    return {
      id: requireId(r.id, `personalVisas[${idx}]`),
      countryCode,
      visaType: typeof r.visaType === 'string' ? r.visaType.trim() : '',
      duration: typeof r.duration === 'string' ? r.duration.trim() : '',
      expiryDate: r.expiryDate,
      effectiveDate,
      notes: typeof r.notes === 'string' && r.notes.trim() ? r.notes.trim() : null,
      coverage: normalizeCoverage(r.coverage, countryCode),
    };
  });

  const visits: BackupVisitRecord[] = rawVisits.map((item, idx) => {
    const r = (item ?? {}) as Record<string, unknown>;
    return {
      id: requireId(r.id, `visits[${idx}]`),
      countryCode: requireIso3(r.countryCode, `visits[${idx}].countryCode`),
      startDate: normalizeOptionalYmd(r.startDate, `visits[${idx}].startDate`),
      endDate: normalizeOptionalYmd(r.endDate, `visits[${idx}].endDate`),
      purpose: normalizePurpose(r.purpose),
      location: typeof r.location === 'string' && r.location.trim() ? r.location.trim() : null,
      notes: typeof r.notes === 'string' && r.notes.trim() ? r.notes.trim() : null,
    };
  });

  const wishlist: BackupWishlistRecord[] = rawWishlist.map((item, idx) => {
    const r = (item ?? {}) as Record<string, unknown>;
    const durationMode: PlannedDurationMode =
      typeof r.durationMode === 'string' &&
      VALID_DURATION_MODES.has(r.durationMode as PlannedDurationMode)
        ? (r.durationMode as PlannedDurationMode)
        : 'notSet';
    return {
      id: requireId(r.id, `wishlist[${idx}]`),
      countryCode: requireIso3(r.countryCode, `wishlist[${idx}].countryCode`),
      createdAt:
        typeof r.createdAt === 'string' && r.createdAt.length > 0
          ? r.createdAt
          : new Date().toISOString(),
      location: typeof r.location === 'string' && r.location.trim() ? r.location.trim() : null,
      purpose: normalizePurpose(r.purpose),
      notes: typeof r.notes === 'string' && r.notes.trim() ? r.notes.trim() : null,
      durationMode,
      estimatedDays:
        typeof r.estimatedDays === 'number' && Number.isFinite(r.estimatedDays)
          ? Math.max(1, Math.round(r.estimatedDays))
          : null,
      startDate: normalizeOptionalYmd(r.startDate, `wishlist[${idx}].startDate`),
      endDate: normalizeOptionalYmd(r.endDate, `wishlist[${idx}].endDate`),
    };
  });

  const appInfo = (record.app ?? {}) as { version?: string; build?: string; platform?: string };

  const backup: UserDataBackupV1 = {
    format: BACKUP_FORMAT,
    schemaVersion: BACKUP_SCHEMA_VERSION,
    kind: BACKUP_KIND_FULL,
    exportedAt:
      typeof record.exportedAt === 'string' ? record.exportedAt : new Date().toISOString(),
    app: {
      version: typeof appInfo.version === 'string' ? appInfo.version : '1.0.0',
      build: typeof appInfo.build === 'string' ? appInfo.build : undefined,
      platform: typeof appInfo.platform === 'string' ? appInfo.platform : 'Unknown',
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
      exportedAt: typeof record.exportedAt === 'string' ? record.exportedAt : null,
      platform: typeof appInfo.platform === 'string' ? appInfo.platform : null,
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

export function applyBackupImport(
  current: AppData,
  backup: UserDataBackupV1,
  mode: BackupImportMode,
): AppData {
  const incomingVisas = backup.personalVisas.map(toPersonalVisa);
  const incomingVisits = backup.visits.map(toVisit);
  const incomingWishlist = backup.wishlist.map(toPlannedTrip);

  if (mode === 'replace') {
    const visitedIds = new Set(incomingVisits.map((v) => v.id));
    return {
      passportCode: backup.passport?.code?.toUpperCase() || current.passportCode,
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
