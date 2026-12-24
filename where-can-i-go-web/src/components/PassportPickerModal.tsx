import { useEffect, useState } from 'react';
import { Check, Globe2, X } from 'lucide-react';
import { SUPPORTED_PASSPORT_CODES } from '../domain/types';
import { useAppStore } from '../store/useAppStore';
import { useI18n } from '../i18n/useI18n';
import { useAnimatedPresence } from '../hooks/useAnimatedPresence';

const PASSPORT_FLAGS: Record<string, string> = {
  HKG: '🇭🇰',
  MAC: '🇲🇴',
  CHN: '🇨🇳',
  TWN: '🇹🇼',
};

interface PassportPickerModalProps {
  open: boolean;
  onboarding?: boolean;
}

export function PassportPickerModal({
  open,
  onboarding = false,
}: PassportPickerModalProps) {
  const { t } = useI18n();
  const currentCode = useAppStore((s) => s.data.passportCode);
  const setPassport = useAppStore((s) => s.setPassport);
  const setShowPassportPicker = useAppStore((s) => s.setShowPassportPicker);
  const [selected, setSelected] = useState(currentCode);
  const [saving, setSaving] = useState(false);

  const { mounted, visible } = useAnimatedPresence(open, 280);

  useEffect(() => {
    if (open) setSelected(currentCode);
  }, [open, currentCode]);

  const handleConfirm = async () => {
    setSaving(true);
    await setPassport(selected, onboarding);
    setSaving(false);
  };

  if (!mounted) return null;

  return (
    <div
      className={`fixed inset-0 z-50 flex items-center justify-center bg-black/65 p-4 backdrop-blur-md transition-opacity duration-[260ms] ease-out ${
        visible ? 'opacity-100' : 'pointer-events-none opacity-0'
      }`}
    >
      <div
        className={`ios-sheet-surface w-full max-w-md rounded-[28px] border border-[var(--wcig-border)] p-6 shadow-2xl transition-[opacity,transform] duration-[320ms] ease-[cubic-bezier(0.32,0.72,0,1)] will-change-transform ${
          visible ? 'translate-y-0 scale-100 opacity-100' : 'translate-y-5 scale-[0.96] opacity-0'
        }`}
      >
        <div className="flex items-start justify-between gap-3">
          <div className="flex items-center gap-3">
            <div className="flex h-11 w-11 items-center justify-center rounded-2xl bg-[var(--wcig-ios-blue)] text-white shadow-sm">
              <Globe2 className="h-5 w-5" />
            </div>
            <div>
              <h2 className="text-xl font-bold tracking-tight text-[var(--wcig-text)]">
                {t.choosePassport}
              </h2>
              <p className="text-xs text-[var(--wcig-text-secondary)]">
                {t.appTitle}
              </p>
            </div>
          </div>
          {!onboarding && (
            <button
              type="button"
              onClick={() => setShowPassportPicker(false)}
              aria-label={t.cancel}
              className="flex h-8 w-8 items-center justify-center rounded-full bg-[var(--wcig-card)] text-[var(--wcig-text-secondary)] transition hover:bg-[var(--wcig-card-hover)]"
            >
              <X className="h-4 w-4" />
            </button>
          )}
        </div>

        <p className="mt-3 text-sm leading-relaxed text-[var(--wcig-text-secondary)]">
          {t.choosePassportSubtitle}
        </p>

        <div className="mt-5 grid grid-cols-1 gap-2.5">
          {SUPPORTED_PASSPORT_CODES.map((code) => {
            const active = selected === code;
            return (
              <button
                key={code}
                type="button"
                onClick={() => setSelected(code)}
                className={`flex items-center justify-between rounded-2xl border px-4 py-3.5 text-left transition active:scale-[0.99] ${
                  active
                    ? 'border-[var(--wcig-ios-blue)] bg-[var(--wcig-ios-blue)]/10'
                    : 'border-[var(--wcig-border)] bg-[var(--wcig-card)] hover:bg-[var(--wcig-card-hover)]'
                }`}
              >
                <div className="flex items-center gap-3.5">
                  <span className="text-3xl leading-none">{PASSPORT_FLAGS[code]}</span>
                  <div>
                    <div className="text-sm font-semibold text-[var(--wcig-text)]">
                      {t.passportLabels[code]}
                    </div>
                    <div className="text-xs font-medium tracking-wider text-[var(--wcig-text-secondary)]">
                      {code}
                    </div>
                  </div>
                </div>
                {active && (
                  <span className="flex h-6 w-6 items-center justify-center rounded-full bg-[var(--wcig-ios-blue)] text-white">
                    <Check className="h-3.5 w-3.5 stroke-[3]" />
                  </span>
                )}
              </button>
            );
          })}
        </div>

        <button
          type="button"
          disabled={saving}
          onClick={() => void handleConfirm()}
          className="mt-5 flex w-full items-center justify-center rounded-2xl bg-[var(--wcig-ios-blue)] px-4 py-3.5 text-sm font-semibold text-white shadow-md transition hover:brightness-95 active:scale-[0.99] disabled:opacity-60"
        >
          {onboarding ? t.continue : t.save}
        </button>
      </div>
    </div>
  );
}
