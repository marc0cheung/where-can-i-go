import { useEffect, useMemo, useRef, useState } from 'react';
import { Copy, Download, Share2, X } from 'lucide-react';
import { computeTravelStats } from '../domain/travelStats';
import { loadWorldFlatShapes, type WorldFlatShapes } from '../services/dataLoader';
import {
  canvasToPngBlob,
  renderTravelPassportCanvas,
  type PassportBackdrop,
  type PassportLayout,
} from '../services/passportRenderer';
import { useAppStore } from '../store/useAppStore';
import { useI18n } from '../i18n/useI18n';
import { useAnimatedPresence } from '../hooks/useAnimatedPresence';

const BACKDROPS: Array<{ id: PassportBackdrop; swatch: string }> = [
  { id: 'night', swatch: 'linear-gradient(180deg, #331C61, #081A33)' },
  { id: 'sunset', swatch: 'linear-gradient(180deg, #FC9E54, #D64587)' },
  { id: 'sand', swatch: 'linear-gradient(180deg, #F7F0E0, #DED1BA)' },
  { id: 'black', swatch: '#000000' },
  { id: 'white', swatch: '#FFFFFF' },
];

interface TravelPassportModalProps {
  open: boolean;
}

export function TravelPassportModal({ open }: TravelPassportModalProps) {
  const { t, lang } = useI18n();
  const countries = useAppStore((s) => s.countries);
  const visits = useAppStore((s) => s.data.visits);
  const setShowTravelPassport = useAppStore((s) => s.setShowTravelPassport);
  const showToast = useAppStore((s) => s.showToast);

  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const [shapes, setShapes] = useState<WorldFlatShapes | null>(null);
  const [layout, setLayout] = useState<PassportLayout>('card');
  const [backdrop, setBackdrop] = useState<PassportBackdrop>('night');
  const [showsDates, setShowsDates] = useState(true);
  const [showsDays, setShowsDays] = useState(true);
  const [showsHandle, setShowsHandle] = useState(false);

  const stats = useMemo(() => computeTravelStats(visits, countries), [visits, countries]);

  const { mounted, visible } = useAnimatedPresence(open, 280);

  useEffect(() => {
    if (!open) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') setShowTravelPassport(false);
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [open, setShowTravelPassport]);

  useEffect(() => {
    if (!open) return;
    let active = true;
    void loadWorldFlatShapes().then((data) => {
      if (active) setShapes(data);
    });
    return () => {
      active = false;
    };
  }, [open]);

  useEffect(() => {
    if (!mounted || !canvasRef.current || !shapes) return;
    renderTravelPassportCanvas(canvasRef.current, stats, shapes, {
      layout,
      backdrop,
      showsDates,
      showsDays,
      showsHandle,
      lang,
    });
  }, [mounted, stats, shapes, layout, backdrop, showsDates, showsDays, showsHandle, lang]);

  const canShareFiles =
    typeof navigator !== 'undefined' &&
    typeof navigator.share === 'function' &&
    typeof navigator.canShare === 'function';

  const getBlob = async (): Promise<Blob | null> => {
    if (!canvasRef.current) return null;
    return canvasToPngBlob(canvasRef.current);
  };

  const handleDownload = async () => {
    const blob = await getBlob();
    if (!blob) return;
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `where-can-i-go-passport-${layout}.png`;
    document.body.appendChild(a);
    a.click();
    a.remove();
    URL.revokeObjectURL(url);
  };

  const handleShare = async () => {
    const blob = await getBlob();
    if (!blob) return;
    const file = new File([blob], `travel-passport-${layout}.png`, {
      type: 'image/png',
    });
    if (canShareFiles && navigator.canShare({ files: [file] })) {
      try {
        await navigator.share({
          files: [file],
          title: t.whereIveBeen,
        });
        return;
      } catch (err) {
        if ((err as DOMException)?.name === 'AbortError') return;
      }
    }
    await handleDownload();
  };

  const handleCopy = async () => {
    const blob = await getBlob();
    if (!blob) return;
    try {
      await navigator.clipboard.write([
        new ClipboardItem({ 'image/png': blob }),
      ]);
      showToast(t.copiedToast);
    } catch {
      await handleDownload();
    }
  };

  const backdropName = (id: PassportBackdrop) => {
    switch (id) {
      case 'night':
        return t.backdropNight;
      case 'sunset':
        return t.backdropSunset;
      case 'sand':
        return t.backdropSand;
      case 'black':
        return t.backdropBlack;
      case 'white':
        return t.backdropWhite;
    }
  };

  if (!mounted) return null;

  return (
    <div
      className={`fixed inset-0 z-50 flex items-end justify-center bg-black/65 backdrop-blur-md transition-opacity duration-[260ms] ease-out sm:items-center sm:p-4 ${
        visible ? 'opacity-100' : 'pointer-events-none opacity-0'
      }`}
      onClick={() => setShowTravelPassport(false)}
    >
      <div
        className={`ios-sheet-surface flex max-h-[90dvh] w-full max-w-lg flex-col overflow-hidden rounded-t-[28px] border border-[var(--wcig-border)] shadow-2xl transition-[opacity,transform] duration-[320ms] ease-[cubic-bezier(0.32,0.72,0,1)] will-change-transform sm:rounded-[28px] ${
          visible ? 'translate-y-0 scale-100 opacity-100' : 'translate-y-7 scale-[0.97] opacity-0'
        }`}
        onClick={(e) => e.stopPropagation()}
      >
        {/* Header */}
        <div className="flex shrink-0 items-center justify-between px-5 pt-4 pb-3">
          <h2 className="text-lg font-bold text-[var(--wcig-text)]">
            {t.passportModalTitle}
          </h2>
          <button
            type="button"
            onClick={() => setShowTravelPassport(false)}
            aria-label={t.close}
            className="flex h-8 w-8 items-center justify-center rounded-full bg-[var(--wcig-card)] text-[var(--wcig-text-secondary)]"
          >
            <X className="h-4 w-4" />
          </button>
        </div>

        {/* Scrollable Preview + Controls */}
        <div className="panel-scroll min-h-0 flex-1 overflow-y-auto px-5 pb-4">
          <div className="flex items-center justify-center rounded-2xl bg-slate-950/15 p-3 dark:bg-black/35">
            {!shapes ? (
              <div className="flex h-64 items-center justify-center text-xs text-[var(--wcig-text-secondary)]">
                {t.loading}
              </div>
            ) : (
              <canvas
                ref={canvasRef}
                className={`block rounded-xl shadow-xl ${
                  layout === 'story' ? 'max-h-[46dvh] w-auto' : 'max-h-[46dvh] w-auto max-w-full'
                }`}
              />
            )}
          </div>

          {/* Layout switch */}
          <div className="mt-4 flex rounded-full bg-[var(--wcig-card)] p-1">
            {(['card', 'story'] as PassportLayout[]).map((mode) => (
              <button
                key={mode}
                type="button"
                onClick={() => setLayout(mode)}
                className={`flex-1 rounded-full py-1.5 text-xs font-semibold transition ${
                  layout === mode
                    ? 'bg-[var(--wcig-surface-solid)] text-[var(--wcig-text)] shadow-sm'
                    : 'text-[var(--wcig-text-secondary)]'
                }`}
              >
                {mode === 'card' ? t.layoutCard : t.layoutStory}
              </button>
            ))}
          </div>

          {/* Story backdrops */}
          {layout === 'story' && (
            <div className="mt-3">
              <div className="text-xs font-semibold text-[var(--wcig-text-secondary)]">
                {t.backdrop}
              </div>
              <div className="mt-2 flex items-center gap-2.5">
                {BACKDROPS.map((b) => {
                  const active = backdrop === b.id;
                  return (
                    <button
                      key={b.id}
                      type="button"
                      onClick={() => setBackdrop(b.id)}
                      title={backdropName(b.id)}
                      className={`flex flex-col items-center gap-1`}
                    >
                      <span
                        className={`h-9 w-9 rounded-full border-2 transition ${
                          active
                            ? 'scale-110 border-[var(--wcig-ios-blue)] ring-2 ring-[var(--wcig-ios-blue)]/40'
                            : 'border-[var(--wcig-border)]'
                        }`}
                        style={{ background: b.swatch }}
                      />
                      <span className="text-[10px] text-[var(--wcig-text-secondary)]">
                        {backdropName(b.id)}
                      </span>
                    </button>
                  );
                })}
              </div>
            </div>
          )}

          {/* Content toggles */}
          <div className="mt-3 grid grid-cols-1 gap-1.5">
            {stats.firstTrip && (
              <label className="flex cursor-pointer items-center justify-between rounded-2xl bg-[var(--wcig-card)] px-3.5 py-2.5 text-xs font-medium text-[var(--wcig-text)]">
                <span>{t.showDates}</span>
                <input
                  type="checkbox"
                  checked={showsDates}
                  onChange={(e) => setShowsDates(e.target.checked)}
                  className="h-4 w-4 accent-[var(--wcig-ios-blue)]"
                />
              </label>
            )}
            <label className="flex cursor-pointer items-center justify-between rounded-2xl bg-[var(--wcig-card)] px-3.5 py-2.5 text-xs font-medium text-[var(--wcig-text)]">
              <span>{t.showDays}</span>
              <input
                type="checkbox"
                checked={showsDays}
                onChange={(e) => setShowsDays(e.target.checked)}
                className="h-4 w-4 accent-[var(--wcig-ios-blue)]"
              />
            </label>
            <label className="flex cursor-pointer items-center justify-between rounded-2xl bg-[var(--wcig-card)] px-3.5 py-2.5 text-xs font-medium text-[var(--wcig-text)]">
              <span>{t.showHandle}</span>
              <input
                type="checkbox"
                checked={showsHandle}
                onChange={(e) => setShowsHandle(e.target.checked)}
                className="h-4 w-4 accent-[var(--wcig-ios-blue)]"
              />
            </label>
          </div>
        </div>

        {/* Action buttons */}
        <div className="flex shrink-0 gap-2 border-t border-[var(--wcig-border)] px-5 pt-3.5 pb-[max(16px,env(safe-area-inset-bottom))]">
          <button
            type="button"
            disabled={!shapes}
            onClick={() => void handleShare()}
            className="flex flex-1 items-center justify-center gap-1.5 rounded-2xl bg-[var(--wcig-ios-blue)] px-3 py-2.5 text-xs font-semibold text-white transition hover:brightness-95 active:scale-95 disabled:opacity-40"
          >
            <Share2 className="h-4 w-4" />
            {t.shareBtn}
          </button>
          <button
            type="button"
            disabled={!shapes}
            onClick={() => void handleDownload()}
            className="flex items-center justify-center gap-1.5 rounded-2xl bg-[var(--wcig-card)] px-3.5 py-2.5 text-xs font-semibold text-[var(--wcig-text)] transition hover:bg-[var(--wcig-card-hover)] active:scale-95 disabled:opacity-40"
          >
            <Download className="h-4 w-4" />
            PNG
          </button>
          <button
            type="button"
            disabled={!shapes}
            onClick={() => void handleCopy()}
            title={t.copyBtn}
            aria-label={t.copyBtn}
            className="flex items-center justify-center rounded-2xl bg-[var(--wcig-card)] px-3.5 py-2.5 text-xs font-semibold text-[var(--wcig-text)] transition hover:bg-[var(--wcig-card-hover)] active:scale-95 disabled:opacity-40"
          >
            <Copy className="h-4 w-4" />
          </button>
        </div>
      </div>
    </div>
  );
}
