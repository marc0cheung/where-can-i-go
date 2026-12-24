import { useCallback, useEffect, useRef, useState, type ReactNode } from 'react';
import {
  ChevronDown,
  ChevronUp,
  CreditCard,
  Dices,
  Globe2,
  Plane,
  User,
} from 'lucide-react';
import type { AppTab, SheetDetent } from '../domain/types';
import { useAppStore } from '../store/useAppStore';
import { useI18n } from '../i18n/useI18n';

const PASSPORT_FLAGS: Record<string, string> = {
  HKG: '🇭🇰',
  MAC: '🇲🇴',
  CHN: '🇨🇳',
  TWN: '🇹🇼',
};

const LOW_VISIBLE_HEIGHT = 104;
const MEDIUM_VISIBLE_HEIGHT = 286;

function getSheetMetrics(vh: number) {
  const sheetHeight = Math.round(vh * 0.92);
  return {
    sheetHeight,
    high: 0,
    medium: Math.max(0, sheetHeight - MEDIUM_VISIBLE_HEIGHT),
    low: Math.max(0, sheetHeight - LOW_VISIBLE_HEIGHT),
  };
}

interface AdaptivePanelProps {
  children: ReactNode;
}

export function AdaptivePanel({ children }: AdaptivePanelProps) {
  const { t } = useI18n();
  const activeTab = useAppStore((s) => s.activeTab);
  const setActiveTab = useAppStore((s) => s.setActiveTab);
  const detent = useAppStore((s) => s.sheetDetent);
  const setDetent = useAppStore((s) => s.setSheetDetent);
  const passportCode = useAppStore((s) => s.data.passportCode);
  const setShowSettings = useAppStore((s) => s.setShowSettings);
  const setShowDiceFilters = useAppStore((s) => s.setShowDiceFilters);
  const rollDice = useAppStore((s) => s.rollDice);
  const diceFilters = useAppStore((s) => s.diceFilters);
  const showToast = useAppStore((s) => s.showToast);
  const desktopCollapsed = useAppStore((s) => s.desktopCollapsed);
  const setDesktopCollapsed = useAppStore((s) => s.setDesktopCollapsed);

  const [diceSpinning, setDiceSpinning] = useState(false);
  const [viewportH, setViewportH] = useState(() =>
    typeof window !== 'undefined' ? window.innerHeight : 844,
  );
  const [dragging, setDragging] = useState(false);
  const [dragOffsetY, setDragOffsetY] = useState<number | null>(null);

  const longPressTimerRef = useRef<number | null>(null);
  const didLongPressRef = useRef(false);

  const dragStateRef = useRef<{
    pointerId: number;
    startY: number;
    startTranslate: number;
  } | null>(null);

  useEffect(() => {
    const onResize = () => setViewportH(window.innerHeight);
    window.addEventListener('resize', onResize);
    return () => window.removeEventListener('resize', onResize);
  }, []);

  const hasDiceFilters =
    diceFilters.continents.length > 0 ||
    diceFilters.airlineIds.length > 0 ||
    diceFilters.includeAllCategories;

  const clearLongPress = () => {
    if (longPressTimerRef.current !== null) {
      window.clearTimeout(longPressTimerRef.current);
      longPressTimerRef.current = null;
    }
  };

  const handleDicePointerDown = () => {
    didLongPressRef.current = false;
    clearLongPress();
    longPressTimerRef.current = window.setTimeout(() => {
      didLongPressRef.current = true;
      setShowDiceFilters(true);
    }, 450);
  };

  const handleDiceRoll = () => {
    if (didLongPressRef.current) {
      didLongPressRef.current = false;
      return;
    }
    setDiceSpinning(true);
    window.setTimeout(() => setDiceSpinning(false), 550);
    const pick = rollDice();
    if (!pick) {
      showToast(t.diceEmptyError);
      return;
    }
    if (window.innerWidth < 768 && detent === 'high') {
      setDetent('medium');
    }
  };

  const handleTabSelect = (tab: AppTab) => {
    setActiveTab(tab);
    if (detent === 'low') {
      setDetent('medium');
    }
  };

  const metrics = getSheetMetrics(viewportH);

  const onPointerDownHandle = useCallback(
    (e: React.PointerEvent<HTMLDivElement>) => {
      if (e.button !== 0 && e.pointerType === 'mouse') return;
      (e.currentTarget as HTMLDivElement).setPointerCapture(e.pointerId);
      const startTranslate = metrics[detent];
      dragStateRef.current = {
        pointerId: e.pointerId,
        startY: e.clientY,
        startTranslate,
      };
      setDragging(true);
      setDragOffsetY(startTranslate);
    },
    [detent, metrics],
  );

  const onPointerMoveHandle = useCallback(
    (e: React.PointerEvent<HTMLDivElement>) => {
      const ds = dragStateRef.current;
      if (!ds || ds.pointerId !== e.pointerId) return;
      const next = Math.max(0, Math.min(metrics.low, ds.startTranslate + (e.clientY - ds.startY)));
      setDragOffsetY(next);
    },
    [metrics.low],
  );

  const onPointerUpHandle = useCallback(
    (e: React.PointerEvent<HTMLDivElement>) => {
      const ds = dragStateRef.current;
      if (!ds || ds.pointerId !== e.pointerId) return;
      dragStateRef.current = null;

      const delta = e.clientY - ds.startY;
      const currentTranslate = Math.max(0, Math.min(metrics.low, ds.startTranslate + delta));
      const order: SheetDetent[] = ['high', 'medium', 'low'];

      let next: SheetDetent = 'medium';
      if (Math.abs(delta) > viewportH * 0.28) {
        next = delta > 0 ? 'low' : 'high';
      } else if (Math.abs(delta) > 36) {
        const idx = order.indexOf(detent);
        next =
          delta > 0
            ? order[Math.min(order.length - 1, idx + 1)]
            : order[Math.max(0, idx - 1)];
      } else {
        let bestDist = Number.POSITIVE_INFINITY;
        for (const d of order) {
          const dist = Math.abs(metrics[d] - currentTranslate);
          if (dist < bestDist) {
            bestDist = dist;
            next = d;
          }
        }
      }

      setDragging(false);
      setDragOffsetY(null);
      setDetent(next);
    },
    [detent, metrics, setDetent, viewportH],
  );

  const tabs: Array<{ id: AppTab; label: string; icon: typeof Globe2 }> = [
    { id: 'overview', label: t.tabOverview, icon: Globe2 },
    { id: 'visas', label: t.tabVisas, icon: CreditCard },
    { id: 'travels', label: t.tabTravels, icon: Plane },
  ];

  const headerContent = (
    <div className="flex items-center justify-between gap-3">
      <div className="min-w-0">
        <h1 className="truncate text-[23px] font-bold tracking-tight text-[var(--wcig-text)] leading-tight">
          {t.appTitle}
        </h1>
        <div className="mt-0.5 inline-flex items-center gap-1.5 text-left text-[13px] font-medium text-[var(--wcig-text-secondary)]">
          <span className="text-[14px] leading-none">
            {PASSPORT_FLAGS[passportCode] ?? '🛂'}
          </span>
          <span className="truncate">
            {t.passportLabels[passportCode] ?? passportCode} {t.passportShort}
          </span>
        </div>
      </div>

      <div className="flex shrink-0 items-center gap-2.5">
        <button
          type="button"
          onClick={handleDiceRoll}
          onPointerDown={handleDicePointerDown}
          onPointerUp={clearLongPress}
          onPointerLeave={clearLongPress}
          onPointerCancel={clearLongPress}
          onContextMenu={(e) => {
            e.preventDefault();
            clearLongPress();
            setShowDiceFilters(true);
          }}
          title={t.diceLongPressHint}
          aria-label={t.diceRoll}
          className="ios-liquid-glass relative flex h-12 w-12 items-center justify-center rounded-full text-[var(--wcig-text)] transition hover:scale-[1.03] active:scale-95"
        >
          <Dices className={`h-[20px] w-[20px] ${diceSpinning ? 'animate-dice' : ''}`} />
          {hasDiceFilters && (
            <span className="absolute top-1.5 right-1.5 h-2.5 w-2.5 rounded-full bg-[var(--wcig-ios-blue)] ring-2 ring-[var(--wcig-surface-solid)]" />
          )}
        </button>

        <button
          type="button"
          onClick={() => setShowSettings(true)}
          title={t.settingsTitle}
          aria-label={t.settingsTitle}
          className="ios-liquid-glass flex h-12 w-12 items-center justify-center rounded-full text-[var(--wcig-text)] transition hover:scale-[1.03] active:scale-95"
        >
          <User className="h-[20px] w-[20px]" />
        </button>
      </div>
    </div>
  );

  const floatingTabBar = (
    <nav
      aria-label="Primary navigation"
      className="ios-liquid-glass flex w-[280px] select-none items-center rounded-full p-1.5"
    >
      {tabs.map(({ id, label, icon: Icon }) => {
        const active = activeTab === id;
        return (
          <button
            key={id}
            type="button"
            onClick={() => handleTabSelect(id)}
            className="flex flex-1 flex-col items-center justify-center gap-0.5 rounded-full px-2 py-1.5 transition active:scale-95"
            style={{
              backgroundColor: active ? 'var(--wcig-tab-active-bg)' : 'transparent',
              color: active ? 'var(--wcig-ios-blue)' : 'var(--wcig-text)',
            }}
          >
            <Icon className="h-[19px] w-[19px] stroke-[2.2]" />
            <span className="text-[10px] font-semibold leading-tight tracking-tight">
              {label}
            </span>
          </button>
        );
      })}
    </nav>
  );

  const translateY = dragOffsetY ?? metrics[detent];

  return (
    <>
      {/* Desktop: Floating left iOS panel (>= 768px), anchored bottom-left so collapse goes downward */}
      <aside
        className={`ios-sheet-surface fixed bottom-4 left-4 z-30 hidden w-[390px] flex-col overflow-hidden rounded-[34px] border border-[var(--wcig-border)] shadow-2xl transition-all duration-300 md:flex ${
          desktopCollapsed ? 'h-auto' : 'top-4'
        }`}
      >
        <div className={`shrink-0 px-5 ${desktopCollapsed ? 'py-4' : 'pt-4 pb-3'}`}>
          <div className="flex items-center gap-2">
            <div className="min-w-0 flex-1">{headerContent}</div>
            <button
              type="button"
              onClick={() => setDesktopCollapsed(!desktopCollapsed)}
              aria-label={desktopCollapsed ? 'Expand panel' : 'Collapse panel'}
              title={desktopCollapsed ? 'Expand panel' : 'Collapse panel'}
              className="flex h-8 w-8 shrink-0 items-center justify-center rounded-full bg-[var(--wcig-card)] text-[var(--wcig-text-secondary)] transition hover:bg-[var(--wcig-card-hover)] hover:text-[var(--wcig-text)]"
            >
              {desktopCollapsed ? (
                <ChevronUp className="h-4 w-4" />
              ) : (
                <ChevronDown className="h-4 w-4" />
              )}
            </button>
          </div>
        </div>

        {!desktopCollapsed && (
          <>
            <div className="panel-scroll min-h-0 flex-1 overflow-y-auto px-4 pb-24">
              {children}
            </div>

            {/* Subtle bottom fade + floating Liquid Glass tab capsule */}
            <div className="pointer-events-none absolute right-0 bottom-0 left-0 flex justify-center bg-gradient-to-t from-[var(--wcig-surface-solid)] via-[var(--wcig-surface-solid)]/65 to-transparent pt-6 pb-4">
              <div className="pointer-events-auto">{floatingTabBar}</div>
            </div>
          </>
        )}
      </aside>

      {/* Mobile: Native iOS 26 3-Detent Bottom Sheet (< 768px) */}
      <section
        className="ios-sheet-surface fixed right-0 bottom-0 left-0 z-30 flex flex-col overflow-hidden rounded-t-[42px] border-t border-[var(--wcig-border)] shadow-[0_-12px_48px_rgba(0,0,0,0.28)] will-change-transform md:hidden"
        style={{
          height: `${metrics.sheetHeight}px`,
          transform: `translate3d(0, ${translateY}px, 0)`,
          transition: dragging
            ? 'none'
            : 'transform 360ms cubic-bezier(0.22, 1, 0.36, 1)',
        }}
      >
        {/* Drag grabber + Header (hidden at low detent just like iOS) */}
        <div
          className="shrink-0 touch-none select-none px-5 pt-2.5 pb-2"
          onPointerDown={onPointerDownHandle}
          onPointerMove={onPointerMoveHandle}
          onPointerUp={onPointerUpHandle}
          onPointerCancel={onPointerUpHandle}
        >
          <div className="mx-auto mb-2.5 h-[5px] w-10 rounded-full bg-black/20 dark:bg-white/25" />
          <div
            className={`transition-opacity duration-200 ${
              detent === 'low' ? 'pointer-events-none h-0 overflow-hidden opacity-0' : 'opacity-100'
            }`}
            onPointerDown={(e) => e.stopPropagation()}
          >
            {headerContent}
          </div>
        </div>

        {/* Scrollable Content */}
        <div
          className={`panel-scroll min-h-0 flex-1 px-4 pt-1 pb-28 transition-opacity duration-200 ${
            detent === 'low'
              ? 'pointer-events-none overflow-hidden opacity-0'
              : detent === 'medium'
                ? 'overflow-hidden opacity-100'
                : 'overflow-y-auto opacity-100'
          }`}
        >
          {children}
        </div>
      </section>

      {/* Soft bottom fade behind mobile floating Liquid Glass tab capsule when sheet is open */}
      {detent !== 'low' && (
        <div className="pointer-events-none fixed right-0 bottom-0 left-0 z-[35] h-24 bg-gradient-to-t from-[var(--wcig-surface-solid)] via-[var(--wcig-surface-solid)]/85 to-transparent md:hidden" />
      )}

      {/* Mobile Floating Liquid Glass Bottom Tab Capsule (always anchored above home indicator) */}
      <div className="pointer-events-none fixed right-0 bottom-0 left-0 z-40 flex justify-center pb-[max(12px,env(safe-area-inset-bottom))] md:hidden">
        <div className="pointer-events-auto">{floatingTabBar}</div>
      </div>
    </>
  );
}
