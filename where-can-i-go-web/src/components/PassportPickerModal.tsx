import { useEffect, useId, useRef, useState } from 'react';
import { Check, Globe2 } from 'lucide-react';
import { PASSPORT_FLAGS, SUPPORTED_PASSPORT_CODES } from '../domain/types';
import { useAppStore } from '../store/useAppStore';
import { useI18n } from '../i18n/useI18n';
import { useAnimatedPresence } from '../hooks/useAnimatedPresence';
import { useModalAccessibility } from '../hooks/useModalAccessibility';

interface PassportPickerModalProps {
  open: boolean;
}

export function PassportPickerModal({ open }: PassportPickerModalProps) {
  const { t } = useI18n();
  const titleId = useId();
  const currentCode = useAppStore((s) => s.data.passportCode);
  const setPassport = useAppStore((s) => s.setPassport);
  const dialogRef = useRef<HTMLDivElement | null>(null);
  const [selected, setSelected] = useState(currentCode);
  const [saving, setSaving] = useState(false);

  const { mounted, visible } = useAnimatedPresence(open, 280);
  const { backdropHandlers } = useModalAccessibility({
    open,
    containerRef: dialogRef,
    closeOnEscape: false,
    closeOnBackdropClick: false,
  });

  useEffect(() => {
    if (open) setSelected(currentCode);
  }, [open, currentCode]);

  const handleConfirm = async () => {
    if (saving) return;
    setSaving(true);
    try {
      await setPassport(selected, true);
    } finally {
      setSaving(false);
    }
  };

  if (!mounted) return null;

  return (
    <div
      className={`fixed inset-0 z-50 flex items-center justify-center bg-black/65 p-4 backdrop-blur-md transition-opacity duration-[260ms] ease-out ${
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
        className={`ios-sheet-surface panel-scroll max-h-[90dvh] w-full max-w-md overflow-y-auto rounded-[28px] border border-[var(--wcig-border)] px-6 pt-6 pb-[calc(1.5rem+var(--wcig-sab))] shadow-2xl transition-[opacity,transform] duration-[320ms] ease-[cubic-bezier(0.32,0.72,0,1)] will-change-transform focus:outline-none sm:pb-6 ${
          visible ? 'translate-y-0 scale-100 opacity-100' : 'translate-y-5 scale-[0.96] opacity-0'
        }`}
      >
        <div className="flex items-start justify-between gap-3">
          <div className="flex items-center gap-3">
            <div className="flex h-11 w-11 shrink-0 items-center justify-center rounded-2xl bg-[var(--wcig-ios-blue)] text-white shadow-sm">
              <Globe2 className="h-5 w-5" />
            </div>
            <div>
              <h2
                id={titleId}
                className="text-xl font-bold tracking-tight text-[var(--wcig-text)]"
              >
                {t.choosePassport}
              </h2>
              <p className="text-xs text-[var(--wcig-text-secondary)]">
                {t.appTitle}
              </p>
            </div>
          </div>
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
          {t.continue}
        </button>
      </div>
    </div>
  );
}
