import { useEffect, useId, useRef, useState } from 'react';
import {
  AlertTriangle,
  Check,
  Download,
  Info,
  Smartphone,
  Upload,
  X,
} from 'lucide-react';
import {
  BackupValidationError,
  MAX_BACKUP_BYTES,
  applyBackupImport,
  exportBackupV1,
  parseAndValidateBackup,
  type BackupImportMode,
  type BackupParseResult,
} from '../domain/backup';
import {
  PASSPORT_FLAGS,
  SUPPORTED_PASSPORT_CODES,
  todayLocalYmd,
  type LanguagePreference,
  type SearchEngine,
  type ThemePreference,
} from '../domain/types';
import { useAppStore } from '../store/useAppStore';
import { useI18n } from '../i18n/useI18n';
import { useAnimatedPresence } from '../hooks/useAnimatedPresence';
import { useModalAccessibility } from '../hooks/useModalAccessibility';

interface SettingsModalProps {
  open: boolean;
}

export function SettingsModal({ open }: SettingsModalProps) {
  const { t } = useI18n();
  const titleId = useId();
  const data = useAppStore((s) => s.data);
  const preferences = useAppStore((s) => s.preferences);
  const bundledUpdatedAt = useAppStore((s) => s.bundledUpdatedAt);
  const updatePreferences = useAppStore((s) => s.updatePreferences);
  const setPassport = useAppStore((s) => s.setPassport);
  const commitRestoredData = useAppStore((s) => s.commitRestoredData);
  const setShowSettings = useAppStore((s) => s.setShowSettings);
  const showToast = useAppStore((s) => s.showToast);

  const dialogRef = useRef<HTMLDivElement | null>(null);
  const fileInputRef = useRef<HTMLInputElement | null>(null);
  const fileReadSessionRef = useRef(0);
  const [pendingImport, setPendingImport] = useState<BackupParseResult | null>(null);
  const [importError, setImportError] = useState<string | null>(null);
  const [switchingPassport, setSwitchingPassport] = useState(false);
  const [restoring, setRestoring] = useState(false);

  const { mounted, visible } = useAnimatedPresence(open, 280);
  const { backdropHandlers } = useModalAccessibility({
    open,
    onClose: () => setShowSettings(false),
    containerRef: dialogRef,
  });

  useEffect(() => {
    fileReadSessionRef.current += 1;
    if (!open) {
      setPendingImport(null);
      setImportError(null);
    }
  }, [open]);

  const handlePassportChange = async (code: string) => {
    if (code === data.passportCode || switchingPassport) return;
    setSwitchingPassport(true);
    try {
      await setPassport(code, false);
    } finally {
      setSwitchingPassport(false);
    }
  };

  const handleExport = () => {
    const backup = exportBackupV1(data);
    const blob = new Blob([JSON.stringify(backup, null, 2)], {
      type: 'application/json',
    });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `where-can-i-go-backup-${todayLocalYmd()}.json`;
    document.body.appendChild(a);
    a.click();
    a.remove();
    window.setTimeout(() => URL.revokeObjectURL(url), 1000);
    showToast(t.exportSuccess);
  };

  const handleFileChange = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    e.target.value = '';
    if (!file) return;
    setImportError(null);

    if (file.size > MAX_BACKUP_BYTES) {
      setPendingImport(null);
      setImportError(t.backupTooLargeError);
      return;
    }

    const sessionId = ++fileReadSessionRef.current;
    try {
      const text = await file.text();
      if (sessionId !== fileReadSessionRef.current) return;
      const parsed = parseAndValidateBackup(text);
      setPendingImport(parsed);
    } catch (err) {
      if (sessionId !== fileReadSessionRef.current) return;
      setPendingImport(null);
      if (err instanceof BackupValidationError) {
        if (err.code === 'unsupported_passport') {
          setImportError(t.unsupportedPassportError);
        } else if (err.code === 'payload_too_large' || err.code === 'too_many_records') {
          setImportError(t.backupTooLargeError);
        } else {
          setImportError(t.backupInvalidError);
        }
      } else {
        setImportError(t.backupInvalidError);
      }
    }
  };

  const confirmImport = async (mode: BackupImportMode) => {
    if (!pendingImport || restoring) return;
    setRestoring(true);
    setImportError(null);
    try {
      const nextData = applyBackupImport(data, pendingImport.backup, mode);
      const ok = await commitRestoredData(nextData);
      if (ok) {
        setPendingImport(null);
        showToast(t.importSuccess);
      } else {
        setImportError(t.storageSaveError);
      }
    } finally {
      setRestoring(false);
    }
  };

  const languageOptions: Array<{ value: LanguagePreference; label: string }> = [
    { value: 'auto', label: t.languageAuto },
    { value: 'en', label: 'English' },
    { value: 'zh-Hant', label: '繁體中文' },
    { value: 'zh-Hans', label: '简体中文' },
  ];

  const themeOptions: Array<{ value: ThemePreference; label: string }> = [
    { value: 'system', label: t.themeSystem },
    { value: 'light', label: t.themeLight },
    { value: 'dark', label: t.themeDark },
  ];

  const engineOptions: Array<{ value: SearchEngine; label: string }> = [
    { value: 'google', label: 'Google' },
    { value: 'duckduckgo', label: 'DuckDuckGo' },
    { value: 'bing', label: 'Bing' },
  ];

  if (!mounted) return null;

  return (
    <div
      className={`fixed inset-0 z-50 flex items-end justify-center bg-black/55 backdrop-blur-sm transition-opacity duration-[260ms] ease-out sm:items-center sm:p-4 ${
        visible ? 'opacity-100' : 'pointer-events-none opacity-0'
      }`}
      {...backdropHandlers}
    >
      <div
        ref={dialogRef}
        role="dialog"
        aria-modal="true"
        aria-labelledby={titleId}
        tabIndex={-1}
        className={`ios-sheet-surface flex max-h-[90dvh] w-full max-w-lg flex-col overflow-hidden rounded-t-[28px] border border-[var(--wcig-border)] shadow-2xl transition-[opacity,transform] duration-[320ms] ease-[cubic-bezier(0.32,0.72,0,1)] will-change-transform focus:outline-none sm:rounded-[28px] ${
          visible ? 'translate-y-0 scale-100 opacity-100' : 'translate-y-7 scale-[0.97] opacity-0'
        }`}
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex shrink-0 items-center justify-between px-5 pt-4 pb-3">
          <h2 id={titleId} className="text-[19px] font-bold text-[var(--wcig-text)]">
            {t.settingsTitle}
          </h2>
          <button
            type="button"
            onClick={() => setShowSettings(false)}
            aria-label={t.close}
            className="flex h-10 w-10 items-center justify-center rounded-full bg-[var(--wcig-card)] text-[var(--wcig-text-secondary)] hover:bg-[var(--wcig-card-hover)]"
          >
            <X className="h-4 w-4" />
          </button>
        </div>

        <div className="panel-scroll min-h-0 flex-1 space-y-5 overflow-y-auto px-5 pb-[calc(1.5rem+var(--wcig-sab))] sm:pb-6">
          {/* Passport selector (moved here per iOS design preference) */}
          <div>
            <h3 className="text-xs font-semibold tracking-wider text-[var(--wcig-text-secondary)] uppercase">
              {t.passportLabel}
            </h3>
            <div className="mt-2 grid grid-cols-1 gap-1.5 sm:grid-cols-2">
              {SUPPORTED_PASSPORT_CODES.map((code) => {
                const active = data.passportCode === code;
                return (
                  <button
                    key={code}
                    type="button"
                    disabled={switchingPassport}
                    onClick={() => void handlePassportChange(code)}
                    className={`flex items-center justify-between rounded-2xl border px-3.5 py-2.5 text-left transition active:scale-[0.99] disabled:opacity-60 ${
                      active
                        ? 'border-[var(--wcig-ios-blue)] bg-[var(--wcig-ios-blue)]/10'
                        : 'border-transparent bg-[var(--wcig-card)] hover:bg-[var(--wcig-card-hover)]'
                    }`}
                  >
                    <div className="flex min-w-0 items-center gap-2.5">
                      <span className="text-2xl leading-none">{PASSPORT_FLAGS[code]}</span>
                      <div className="min-w-0">
                        <div className="truncate text-[13.5px] font-semibold text-[var(--wcig-text)]">
                          {t.passportLabels[code]}
                        </div>
                        <div className="text-[11px] font-medium text-[var(--wcig-text-secondary)]">
                          {code}
                        </div>
                      </div>
                    </div>
                    {active && (
                      <Check className="h-4 w-4 shrink-0 text-[var(--wcig-ios-blue)] stroke-[2.5]" />
                    )}
                  </button>
                );
              })}
            </div>
          </div>

          {/* Language */}
          <div>
            <h3 className="text-xs font-semibold tracking-wider text-[var(--wcig-text-secondary)] uppercase">
              {t.languageLabel}
            </h3>
            <div className="mt-2 grid grid-cols-2 gap-1.5 sm:grid-cols-4">
              {languageOptions.map((opt) => (
                <button
                  key={opt.value}
                  type="button"
                  onClick={() => updatePreferences({ language: opt.value })}
                  className={`rounded-xl px-2.5 py-2 text-xs font-semibold transition ${
                    preferences.language === opt.value
                      ? 'bg-[var(--wcig-ios-blue)] text-white'
                      : 'bg-[var(--wcig-card)] text-[var(--wcig-text)] hover:bg-[var(--wcig-card-hover)]'
                  }`}
                >
                  {opt.label}
                </button>
              ))}
            </div>
          </div>

          {/* Theme */}
          <div>
            <h3 className="text-xs font-semibold tracking-wider text-[var(--wcig-text-secondary)] uppercase">
              {t.themeLabel}
            </h3>
            <div className="mt-2 grid grid-cols-3 gap-1.5">
              {themeOptions.map((opt) => (
                <button
                  key={opt.value}
                  type="button"
                  onClick={() => updatePreferences({ theme: opt.value })}
                  className={`rounded-xl px-2.5 py-2 text-xs font-semibold transition ${
                    preferences.theme === opt.value
                      ? 'bg-[var(--wcig-ios-blue)] text-white'
                      : 'bg-[var(--wcig-card)] text-[var(--wcig-text)] hover:bg-[var(--wcig-card-hover)]'
                  }`}
                >
                  {opt.label}
                </button>
              ))}
            </div>
          </div>

          {/* Search engine */}
          <div>
            <h3 className="text-xs font-semibold tracking-wider text-[var(--wcig-text-secondary)] uppercase">
              {t.searchEngineLabel}
            </h3>
            <div className="mt-2 grid grid-cols-3 gap-1.5">
              {engineOptions.map((opt) => (
                <button
                  key={opt.value}
                  type="button"
                  onClick={() => updatePreferences({ searchEngine: opt.value })}
                  className={`rounded-xl px-2.5 py-2 text-xs font-semibold transition ${
                    preferences.searchEngine === opt.value
                      ? 'bg-[var(--wcig-ios-blue)] text-white'
                      : 'bg-[var(--wcig-card)] text-[var(--wcig-text)] hover:bg-[var(--wcig-card-hover)]'
                  }`}
                >
                  {opt.label}
                </button>
              ))}
            </div>
          </div>

          {/* Backup & Transfer */}
          <div>
            <h3 className="text-xs font-semibold tracking-wider text-[var(--wcig-text-secondary)] uppercase">
              {t.backupSection}
            </h3>
            <div className="mt-2 space-y-2">
              <button
                type="button"
                onClick={handleExport}
                className="flex w-full items-center gap-3 rounded-2xl bg-[var(--wcig-card)] p-3.5 text-left transition hover:bg-[var(--wcig-card-hover)]"
              >
                <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-[var(--wcig-ios-blue)]/12 text-[var(--wcig-ios-blue)]">
                  <Download className="h-4 w-4" />
                </div>
                <div>
                  <div className="text-sm font-semibold text-[var(--wcig-text)]">
                    {t.exportBackup}
                  </div>
                  <div className="text-xs text-[var(--wcig-text-secondary)]">
                    {t.exportBackupDesc}
                  </div>
                </div>
              </button>

              <button
                type="button"
                disabled={restoring}
                onClick={() => fileInputRef.current?.click()}
                className="flex w-full items-center gap-3 rounded-2xl bg-[var(--wcig-card)] p-3.5 text-left transition hover:bg-[var(--wcig-card-hover)] disabled:opacity-60"
              >
                <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-[var(--wcig-ios-blue)]/12 text-[var(--wcig-ios-blue)]">
                  <Upload className="h-4 w-4" />
                </div>
                <div>
                  <div className="text-sm font-semibold text-[var(--wcig-text)]">
                    {t.importBackup}
                  </div>
                  <div className="text-xs text-[var(--wcig-text-secondary)]">
                    {t.importBackupDesc}
                  </div>
                </div>
              </button>
              <input
                ref={fileInputRef}
                type="file"
                accept=".json,application/json"
                onChange={(e) => void handleFileChange(e)}
                className="hidden"
              />

              {importError && (
                <div
                  role="alert"
                  className="rounded-2xl bg-rose-500/12 px-3.5 py-2.5 text-xs text-rose-700 dark:text-rose-300"
                >
                  {importError}
                </div>
              )}

              {pendingImport && (
                <div className="space-y-2.5 rounded-2xl border border-[var(--wcig-ios-blue)]/35 bg-[var(--wcig-ios-blue)]/8 p-3.5">
                  <div className="flex items-center justify-between">
                    <span className="text-sm font-bold text-[var(--wcig-text)]">
                      {t.importPreviewTitle}
                    </span>
                    <button
                      type="button"
                      disabled={restoring}
                      onClick={() => setPendingImport(null)}
                      className="text-xs font-medium text-[var(--wcig-text-secondary)] disabled:opacity-50"
                    >
                      {t.cancel}
                    </button>
                  </div>
                  <div className="flex flex-wrap gap-2 text-xs text-[var(--wcig-text)]">
                    {pendingImport.preview.passportCode && (
                      <span className="rounded-full bg-[var(--wcig-surface-solid)] px-2.5 py-0.5 font-semibold">
                        {pendingImport.preview.passportCode}
                      </span>
                    )}
                    <span className="rounded-full bg-[var(--wcig-surface-solid)] px-2.5 py-0.5">
                      {t.tabVisas}: {pendingImport.preview.personalVisasCount}
                    </span>
                    <span className="rounded-full bg-[var(--wcig-surface-solid)] px-2.5 py-0.5">
                      {t.travelsBeen}: {pendingImport.preview.visitsCount}
                    </span>
                    <span className="rounded-full bg-[var(--wcig-surface-solid)] px-2.5 py-0.5">
                      {t.travelsWishlist}: {pendingImport.preview.wishlistCount}
                    </span>
                  </div>
                  <div className="grid grid-cols-1 gap-2 sm:grid-cols-2">
                    <button
                      type="button"
                      disabled={restoring}
                      onClick={() => void confirmImport('merge')}
                      className="rounded-xl bg-[var(--wcig-ios-blue)] px-3 py-2 text-left text-white transition hover:brightness-95 disabled:opacity-60"
                    >
                      <div className="text-xs font-bold">{t.importModeMerge}</div>
                      <div className="mt-0.5 text-[10px] text-white/85">
                        {t.importMergeDesc}
                      </div>
                    </button>
                    <button
                      type="button"
                      disabled={restoring}
                      onClick={() => void confirmImport('replace')}
                      className="rounded-xl bg-amber-500 px-3 py-2 text-left text-slate-950 transition hover:bg-amber-400 disabled:opacity-60"
                    >
                      <div className="text-xs font-bold">{t.importModeReplace}</div>
                      <div className="mt-0.5 text-[10px] text-slate-950/80">
                        {t.importReplaceDesc}
                      </div>
                    </button>
                  </div>
                </div>
              )}
            </div>
          </div>

          {/* PWA Persistence Tip */}
          <div className="flex items-start gap-2.5 rounded-2xl bg-[var(--wcig-card)] p-3.5 text-xs leading-relaxed text-[var(--wcig-text)]">
            <Info className="mt-0.5 h-4 w-4 shrink-0 text-[var(--wcig-ios-blue)]" />
            <div>
              <div className="font-semibold">{t.pwaTipTitle}</div>
              <p className="mt-0.5 text-[var(--wcig-text-secondary)]">{t.pwaTipBody}</p>
            </div>
          </div>

          {/* Native App Preview Card */}
          <div className="rounded-2xl border border-[var(--wcig-border)] bg-[var(--wcig-card)] p-4">
            <div className="flex items-center gap-2 text-sm font-bold text-[var(--wcig-text)]">
              <Smartphone className="h-4 w-4 text-[var(--wcig-ios-blue)]" />
              {t.nativeAppTitle}
            </div>
            <p className="mt-1.5 text-xs leading-relaxed text-[var(--wcig-text-secondary)]">
              {t.nativeAppBody}
            </p>
            <ul className="mt-2.5 space-y-1.5 text-xs text-[var(--wcig-text)]">
              {t.nativeAppFeatures.map((feat, idx) => (
                <li key={idx} className="flex items-center gap-2">
                  <span className="h-1.5 w-1.5 shrink-0 rounded-full bg-[var(--wcig-ios-blue)]" />
                  <span>{feat}</span>
                </li>
              ))}
            </ul>
          </div>

          {/* Disclaimer & Credits */}
          <div className="space-y-2 rounded-2xl bg-[var(--wcig-card)] p-3.5 text-xs leading-relaxed text-[var(--wcig-text-secondary)]">
            <div className="flex items-center gap-1.5 font-semibold text-[var(--wcig-text)]">
              <AlertTriangle className="h-3.5 w-3.5 text-amber-500" />
              {t.disclaimerTitle}
            </div>
            <p>{t.disclaimerBody}</p>
            {bundledUpdatedAt && (
              <p className="font-medium text-[var(--wcig-text)]">
                {t.dataUpdated.replace('{date}', bundledUpdatedAt)}
              </p>
            )}
            <div className="pt-1 font-semibold text-[var(--wcig-text)]">
              {t.creditsTitle}
            </div>
            <p>{t.creditsBody}</p>
          </div>
        </div>
      </div>
    </div>
  );
}
