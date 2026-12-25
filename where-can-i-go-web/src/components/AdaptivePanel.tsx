import { useCallback, useEffect, useRef, useState, type ReactNode } from 'react';
import {
  ChevronDown,
  CreditCard,
  Dices,
  Globe2,
  Plane,
  User,
} from 'lucide-react';
import {
  isSupportedPassportCode,
  PASSPORT_FLAGS,
  type AppTab,
  type SheetDetent,
} from '../domain/types';
import { useAppStore } from '../store/useAppStore';
import { useI18n } from '../i18n/useI18n';
import { useIsDesktop } from '../hooks/useIsDesktop';

const LOW_VISIBLE_HEIGHT = 104;
const MEDIUM_VISIBLE_HEIGHT = 286;
const BOTTOM_BLEED = 64;
const DRAG_CLICK_THRESHOLD_PX = 6;
const DICE_HINT_STORAGE_KEY = 'wcig_dice_hint_dismissed_v1';

function readDiceHintDismissed(): boolean {
  if (typeof window === 'undefined') return true;
  try {
    return window.localStorage.getItem(DICE_HINT_STORAGE_KEY) === '1';
  } catch {
    return false;
  }
}

function writeDiceHintDismissed(): void {
  if (typeof window === 'undefined') return;
  try {
    window.localStorage.setItem(DICE_HINT_STORAGE_KEY, '1');
  } catch {
    // ignore storage quota / private mode failures
  }
}

function readSafeAreaInsets(): { top: number; bottom: number; isStandaloneIOS: boolean } {
  if (typeof window === 'undefined' || typeof document === 'undefined') {
    return { top: 0, bottom: 0, isStandaloneIOS: false };
  }
  const style = getComputedStyle(document.documentElement);
  const top = parseFloat(style.getPropertyValue('--wcig-sat')) || 0;
  const bottom = parseFloat(style.getPropertyValue('--wcig-sab')) || 0;
  const isIOS = /iPhone|iPad|iPod/i.test(navigator.userAgent);
  const isStandalone =
    Boolean((navigator as { standalone?: boolean }).standalone) ||
    window.matchMedia('(display-mode: standalone)').matches;
  return { top, bottom, isStandaloneIOS: isIOS && isStandalone };
}

function getSheetMetrics(
  vh: number,
  safeTop: number,
  safeBottom: number,
  isStandaloneIOS: boolean,
) {
  // Always keep the sheet rounded edge + grabber comfortably below the iPhone status bar / Dynamic Island
  const topClearance = Math.max(safeTop + 14, isStandaloneIOS ? 68 : 16);
  const visibleHighHeight = Math.max(360, vh - topClearance);
  const sheetHeight = visibleHighHeight + BOTTOM_BLEED;
  return {
    sheetHeight,
    high: 0,
    medium: Math.max(0, visibleHighHeight - (MEDIUM_VISIBLE_HEIGHT + safeBottom)),
    low: Math.max(0, visibleHighHeight - (LOW_VISIBLE_HEIGHT + safeBottom)),
  };
}

export function getDesktopPanelHeight(detent: SheetDetent, vh: number): number {
  switch (detent) {
    case 'high':
      return Math.max(240, vh - 32);
    case 'medium':
      return Math.min(316, Math.max(280, Math.round(vh * 0.44)));
    case 'low':
      return 102;
  }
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
  const initialized = useAppStore((s) => s.initialized);
  const needsPassportSelection = useAppStore((s) => s.needsPassportSelection);
  const showSettings = useAppStore((s) => s.showSettings);
  const showDiceFilters = useAppStore((s) => s.showDiceFilters);
  const showTravelPassport = useAppStore((s) => s.showTravelPassport);
  const visaModalCountryCode = useAppStore((s) => s.visaModalCountryCode);
  const editingVisaId = useAppStore((s) => s.editingVisaId);
  const desktopDetent = useAppStore((s) => s.desktopDetent);
  const setDesktopDetent = useAppStore((s) => s.setDesktopDetent);
  const cycleDesktopDetent = useAppStore((s) => s.cycleDesktopDetent);

  const isDesktop = useIsDesktop();
  const [diceSpinning, setDiceSpinning] = useState(false);
  const [diceHintDismissed, setDiceHintDismissed] = useState<boolean>(() =>
    readDiceHintDismissed(),
  );
  const [viewportH, setViewportH] = useState(() =>
    typeof window !== 'undefined' ? window.innerHeight : 844,
  );
  const [safeInsets, setSafeInsets] = useState(() => readSafeAreaInsets());
  const [dragging, setDragging] = useState(false);
  const [dragOffsetY, setDragOffsetY] = useState<number | null>(null);
  const [desktopDragging, setDesktopDragging] = useState(false);
  const [desktopDragHeight, setDesktopDragHeight] = useState<number | null>(null);

  const longPressTimerRef = useRef<number | null>(null);
  const diceSpinTimerRef = useRef<number | null>(null);
  const resetGestureTimerRef = useRef<number | null>(null);
  const didLongPressRef = useRef(false);
  const didMobileDragRef = useRef(false);

  const dragStateRef = useRef<{
    pointerId: number;
    startY: number;
    startTranslate: number;
    lastY: number;
    lastTime: number;
    velocityY: number;
    moved: boolean;
    captured: boolean;
  } | null>(null);

  const desktopDragRef = useRef<{
    pointerId: number;
    startY: number;
    startHeight: number;
    lastY: number;
    lastTime: number;
    velocityY: number;
    moved: boolean;
    captured: boolean;
  } | null>(null);

  useEffect(() => {
    return () => {
      if (longPressTimerRef.current !== null) {
        window.clearTimeout(longPressTimerRef.current);
        longPressTimerRef.current = null;
      }
      if (diceSpinTimerRef.current !== null) {
        window.clearTimeout(diceSpinTimerRef.current);
        diceSpinTimerRef.current = null;
      }
      if (resetGestureTimerRef.current !== null) {
        window.clearTimeout(resetGestureTimerRef.current);
        resetGestureTimerRef.current = null;
      }
    };
  }, []);

  const scheduleGestureFlagsReset = useCallback(() => {
    if (resetGestureTimerRef.current !== null) {
      window.clearTimeout(resetGestureTimerRef.current);
    }
    resetGestureTimerRef.current = window.setTimeout(() => {
      didLongPressRef.current = false;
      didMobileDragRef.current = false;
      resetGestureTimerRef.current = null;
    }, 0);
  }, []);

  useEffect(() => {
    const syncViewport = () => {
      setViewportH(window.innerHeight);
      setSafeInsets(readSafeAreaInsets());
    };
    syncViewport();
    window.addEventListener('resize', syncViewport);
    window.addEventListener('orientationchange', syncViewport);
    return () => {
      window.removeEventListener('resize', syncViewport);
      window.removeEventListener('orientationchange', syncViewport);
    };
  }, []);

  const dismissDiceHint = useCallback(() => {
    setDiceHintDismissed(true);
    writeDiceHintDismissed();
  }, []);

  const hasDiceFilters =
    diceFilters.continents.length > 0 ||
    diceFilters.airlineIds.length > 0 ||
    diceFilters.includeAllCategories;

  const anyModalOpen =
    needsPassportSelection ||
    showSettings ||
    showDiceFilters ||
    showTravelPassport ||
    visaModalCountryCode !== null ||
    editingVisaId !== null;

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
      dismissDiceHint();
      setShowDiceFilters(true);
    }, 450);
  };

  const handleDicePointerEnd = () => {
    clearLongPress();
    if (didLongPressRef.current) {
      scheduleGestureFlagsReset();
    }
  };

  const handleDiceRoll = (e: React.MouseEvent<HTMLButtonElement>) => {
    if (e.detail !== 0 && didLongPressRef.current) {
      didLongPressRef.current = false;
      return;
    }
    didLongPressRef.current = false;
    if (diceSpinTimerRef.current !== null) {
      window.clearTimeout(diceSpinTimerRef.current);
    }
    setDiceSpinning(true);
    diceSpinTimerRef.current = window.setTimeout(() => {
      setDiceSpinning(false);
      diceSpinTimerRef.current = null;
    }, 550);
    const pick = rollDice();
    if (!pick) {
      showToast(t.diceEmptyError);
      return;
    }
    if (!isDesktop && detent === 'high') {
      setDetent('medium');
    }
  };

  const handleTabSelect = (tab: AppTab) => {
    setActiveTab(tab);
    if (isDesktop) {
      if (desktopDetent === 'low') setDesktopDetent('medium');
    } else if (detent === 'low') {
      setDetent('medium');
    }
  };

  const metrics = getSheetMetrics(
    viewportH,
    safeInsets.top,
    safeInsets.bottom,
    safeInsets.isStandaloneIOS,
  );

  const onPointerDownHandle = useCallback(
    (e: React.PointerEvent<HTMLDivElement>) => {
      if (e.button !== 0 && e.pointerType === 'mouse') return;
      didMobileDragRef.current = false;
      const startTranslate = metrics[detent];
      dragStateRef.current = {
        pointerId: e.pointerId,
        startY: e.clientY,
        startTranslate,
        lastY: e.clientY,
        lastTime: performance.now(),
        velocityY: 0,
        moved: false,
        captured: false,
      };
    },
    [detent, metrics],
  );

  const onPointerMoveHandle = useCallback(
    (e: React.PointerEvent<HTMLDivElement>) => {
      const ds = dragStateRef.current;
      if (!ds || ds.pointerId !== e.pointerId) return;

      const deltaFromStart = e.clientY - ds.startY;
      if (!ds.moved) {
        if (Math.abs(deltaFromStart) < DRAG_CLICK_THRESHOLD_PX) return;
        ds.moved = true;
        didMobileDragRef.current = true;
        if (!ds.captured) {
          try {
            (e.currentTarget as HTMLDivElement).setPointerCapture(e.pointerId);
            ds.captured = true;
          } catch {
            // ignore if pointer capture is unavailable
          }
        }
        setDragging(true);
      }

      const now = performance.now();
      const dt = Math.max(8, now - ds.lastTime);
      ds.velocityY = (e.clientY - ds.lastY) / dt;
      ds.lastY = e.clientY;
      ds.lastTime = now;

      const raw = ds.startTranslate + deltaFromStart;
      // Subtle iOS rubber-band resistance beyond top (high) and bottom (low) bounds
      let next = raw;
      if (raw < 0) {
        next = raw * 0.22;
      } else if (raw > metrics.low) {
        next = metrics.low + (raw - metrics.low) * 0.22;
      }
      setDragOffsetY(next);
    },
    [metrics.low],
  );

  const onPointerUpHandle = useCallback(
    (e: React.PointerEvent<HTMLDivElement>) => {
      const ds = dragStateRef.current;
      if (!ds || ds.pointerId !== e.pointerId) return;
      dragStateRef.current = null;

      if (!ds.moved) {
        setDragging(false);
        setDragOffsetY(null);
        return;
      }

      const delta = e.clientY - ds.startY;
      const vy = ds.velocityY; // px/ms
      const currentTranslate = Math.max(0, Math.min(metrics.low, ds.startTranslate + delta));
      const order: SheetDetent[] = ['high', 'medium', 'low'];

      let next: SheetDetent = 'medium';
      if (Math.abs(vy) > 0.45 || Math.abs(delta) > 36) {
        // Quick flick or large swipe snaps naturally with momentum
        if (Math.abs(delta) > viewportH * 0.28 || Math.abs(vy) > 1.25) {
          next = (vy !== 0 ? vy : delta) > 0 ? 'low' : 'high';
        } else {
          const idx = order.indexOf(detent);
          const dir = (Math.abs(vy) > 0.45 ? vy : delta) > 0 ? 1 : -1;
          next = order[Math.max(0, Math.min(order.length - 1, idx + dir))];
        }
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
      scheduleGestureFlagsReset();
    },
    [detent, metrics, scheduleGestureFlagsReset, setDetent, viewportH],
  );

  const tabs: Array<{ id: AppTab; label: string; icon: typeof Globe2 }> = [
    { id: 'overview', label: t.tabOverview, icon: Globe2 },
    { id: 'visas', label: t.tabVisas, icon: CreditCard },
    { id: 'travels', label: t.tabTravels, icon: Plane },
  ];

  const passportFlag = isSupportedPassportCode(passportCode)
    ? PASSPORT_FLAGS[passportCode]
    : '🛂';

  const renderHeaderContent = (showCoachmark: boolean) => (
    <div className="flex items-center justify-between gap-2.5">
      <div className="min-w-0">
        <h1 className="truncate text-[21px] font-bold tracking-tight text-[var(--wcig-text)] leading-tight sm:text-[22px]">
          {t.appTitle}
        </h1>
        <div className="mt-0.5 inline-flex max-w-full items-center gap-1.5 text-left text-[13px] font-medium text-[var(--wcig-text-secondary)]">
          <span className="shrink-0 text-[14px] leading-none">{passportFlag}</span>
          <span className="truncate">
            {t.passportLabels[passportCode] ?? passportCode} {t.passportShort}
          </span>
        </div>
      </div>

      <div className="flex shrink-0 items-center gap-2" onPointerDown={(e) => e.stopPropagation()}>
        <div className="relative">
          <button
            type="button"
            onClick={handleDiceRoll}
            onPointerDown={handleDicePointerDown}
            onPointerUp={handleDicePointerEnd}
            onPointerLeave={handleDicePointerEnd}
            onPointerCancel={handleDicePointerEnd}
            onContextMenu={(e) => {
              e.preventDefault();
              didLongPressRef.current = true;
              clearLongPress();
              scheduleGestureFlagsReset();
              dismissDiceHint();
              setShowDiceFilters(true);
            }}
            title={t.diceLongPressHint}
            aria-label={t.diceRoll}
            className="ios-liquid-glass relative flex h-11 w-11 items-center justify-center rounded-full text-[var(--wcig-text)] transition hover:scale-[1.03] focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)] active:scale-95"
          >
            <Dices className={`h-[19px] w-[19px] ${diceSpinning ? 'animate-dice' : ''}`} />
            {hasDiceFilters && (
              <span className="absolute top-1.5 right-1.5 h-2.5 w-2.5 rounded-full bg-[var(--wcig-ios-blue)] ring-2 ring-[var(--wcig-surface-solid)]" />
            )}
          </button>

          {showCoachmark && (
            <div
              role="status"
              aria-live="polite"
              className="absolute top-full right-[-2.75rem] z-50 mt-2.5 w-56 rounded-2xl border border-white/15 bg-slate-900/95 px-3.5 py-2.5 text-left text-xs text-white shadow-xl backdrop-blur-md dark:border-black/10 dark:bg-white/95 dark:text-slate-900"
            >
              <span
                aria-hidden="true"
                className="absolute -top-1.5 right-[3.75rem] h-3 w-3 rotate-45 border-t border-l border-white/15 bg-slate-900/95 dark:border-black/10 dark:bg-white/95"
              />
              <p className="leading-snug font-medium">{t.diceCoachmarkText}</p>
              <div className="mt-2 flex justify-end">
                <button
                  type="button"
                  onClick={dismissDiceHint}
                  className="rounded-full bg-[var(--wcig-ios-blue)] px-3 py-1 text-[11px] font-semibold text-white transition hover:brightness-110 focus:outline-none focus-visible:ring-2 focus-visible:ring-white/70 active:scale-95"
                >
                  {t.gotIt}
                </button>
              </div>
            </div>
          )}
        </div>

        <button
          type="button"
          onClick={() => setShowSettings(true)}
          title={t.settingsTitle}
          aria-label={t.settingsTitle}
          className="ios-liquid-glass flex h-11 w-11 items-center justify-center rounded-full text-[var(--wcig-text)] transition hover:scale-[1.03] focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)] active:scale-95"
        >
          <User className="h-[19px] w-[19px]" />
        </button>
      </div>
    </div>
  );

  const activeTabIndex = Math.max(
    0,
    tabs.findIndex((tab) => tab.id === activeTab),
  );

  const floatingTabBar = (
    <nav
      aria-label={t.primaryNav}
      role="tablist"
      className="ios-liquid-glass relative flex w-[280px] select-none items-center rounded-full p-1.5"
    >
      {/* Smooth sliding iOS Liquid Glass selection pill */}
      <span
        aria-hidden="true"
        className="pointer-events-none absolute top-1.5 bottom-1.5 left-1.5 rounded-full will-change-transform"
        style={{
          width: 'calc((100% - 12px) / 3)',
          backgroundColor: 'var(--wcig-tab-active-bg)',
          transform: `translate3d(${activeTabIndex * 100}%, 0, 0)`,
          transition: 'transform 360ms cubic-bezier(0.32, 0.72, 0, 1)',
        }}
      />

      {tabs.map(({ id, label, icon: Icon }) => {
        const active = activeTab === id;
        return (
          <button
            key={id}
            type="button"
            role="tab"
            aria-selected={active}
            onClick={() => handleTabSelect(id)}
            className="relative z-10 flex flex-1 flex-col items-center justify-center gap-0.5 rounded-full px-2 py-1.5 transition-[color,transform] duration-250 ease-[cubic-bezier(0.32,0.72,0,1)] focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)] active:scale-95"
            style={{
              color: active ? 'var(--wcig-ios-blue)' : 'var(--wcig-text)',
            }}
          >
            <Icon
              className={`h-[19px] w-[19px] stroke-[2.2] transition-transform duration-300 ease-[cubic-bezier(0.32,0.72,0,1)] ${
                active ? 'scale-105' : 'scale-100'
              }`}
            />
            <span className="text-[10px] font-semibold leading-tight tracking-tight">
              {label}
            </span>
          </button>
        );
      })}
    </nav>
  );

  const translateY = dragOffsetY ?? metrics[detent];

  const onDesktopPointerDown = useCallback(
    (e: React.PointerEvent<HTMLDivElement>) => {
      if (e.button !== 0 && e.pointerType === 'mouse') return;
      const startHeight = getDesktopPanelHeight(desktopDetent, viewportH);
      desktopDragRef.current = {
        pointerId: e.pointerId,
        startY: e.clientY,
        startHeight,
        lastY: e.clientY,
        lastTime: performance.now(),
        velocityY: 0,
        moved: false,
        captured: false,
      };
    },
    [desktopDetent, viewportH],
  );

  const onDesktopPointerMove = useCallback(
    (e: React.PointerEvent<HTMLDivElement>) => {
      const ds = desktopDragRef.current;
      if (!ds || ds.pointerId !== e.pointerId) return;

      const deltaFromStart = e.clientY - ds.startY;
      if (!ds.moved) {
        if (Math.abs(deltaFromStart) < DRAG_CLICK_THRESHOLD_PX) return;
        ds.moved = true;
        if (!ds.captured) {
          try {
            (e.currentTarget as HTMLDivElement).setPointerCapture(e.pointerId);
            ds.captured = true;
          } catch {
            // ignore if pointer capture is unavailable
          }
        }
        setDesktopDragging(true);
      }

      const now = performance.now();
      const dt = Math.max(8, now - ds.lastTime);
      ds.velocityY = (e.clientY - ds.lastY) / dt;
      ds.lastY = e.clientY;
      ds.lastTime = now;

      const minH = getDesktopPanelHeight('low', viewportH);
      const maxH = getDesktopPanelHeight('high', viewportH);
      const raw = ds.startHeight - deltaFromStart;
      let next = raw;
      if (raw < minH) {
        next = minH - (minH - raw) * 0.22;
      } else if (raw > maxH) {
        next = maxH + (raw - maxH) * 0.22;
      }
      setDesktopDragHeight(next);
    },
    [viewportH],
  );

  const onDesktopPointerUp = useCallback(
    (e: React.PointerEvent<HTMLDivElement>) => {
      const ds = desktopDragRef.current;
      if (!ds || ds.pointerId !== e.pointerId) return;
      desktopDragRef.current = null;

      if (!ds.moved) {
        setDesktopDragging(false);
        setDesktopDragHeight(null);
        return;
      }

      const delta = e.clientY - ds.startY; // positive = dragged down (shrink)
      const vy = ds.velocityY;
      const minH = getDesktopPanelHeight('low', viewportH);
      const maxH = getDesktopPanelHeight('high', viewportH);
      const currentH = Math.max(minH, Math.min(maxH, ds.startHeight - delta));
      const order: SheetDetent[] = ['high', 'medium', 'low'];

      let next: SheetDetent = 'medium';
      if (Math.abs(vy) > 0.45 || Math.abs(delta) > 36) {
        if (Math.abs(delta) > viewportH * 0.28 || Math.abs(vy) > 1.25) {
          next = (vy !== 0 ? vy : delta) > 0 ? 'low' : 'high';
        } else {
          const idx = order.indexOf(desktopDetent);
          const dir = (Math.abs(vy) > 0.45 ? vy : delta) > 0 ? 1 : -1;
          next = order[Math.max(0, Math.min(order.length - 1, idx + dir))];
        }
      } else {
        let bestDist = Number.POSITIVE_INFINITY;
        for (const d of order) {
          const dist = Math.abs(getDesktopPanelHeight(d, viewportH) - currentH);
          if (dist < bestDist) {
            bestDist = dist;
            next = d;
          }
        }
      }

      setDesktopDragging(false);
      setDesktopDragHeight(null);
      setDesktopDetent(next);
    },
    [desktopDetent, setDesktopDetent, viewportH],
  );

  const desktopHeight =
    desktopDragHeight ?? getDesktopPanelHeight(desktopDetent, viewportH);
  const desktopIsLow = desktopDetent === 'low' && !desktopDragging;
  const mobileIsLow = detent === 'low' && !dragging;
  const canShowDiceCoachmark = initialized && !diceHintDismissed && !anyModalOpen;
  const showDesktopCoachmark = canShowDiceCoachmark && isDesktop && !desktopIsLow;
  const showMobileCoachmark = canShowDiceCoachmark && !isDesktop && !mobileIsLow;
  const desktopNextLabel =
    desktopDetent === 'high'
      ? t.halfHeight
      : desktopDetent === 'medium'
        ? t.collapsePanel
        : t.expandPanel;

  return (
    <>
      {/* Desktop / iPad: 3-detent draggable floating left iOS panel (>= 768px) */}
      <aside
        className="ios-sheet-surface fixed bottom-4 left-4 z-30 hidden w-[390px] flex-col overflow-hidden rounded-[34px] border border-[var(--wcig-border)] shadow-2xl md:flex"
        style={{
          height: `${desktopHeight}px`,
          backgroundColor:
            desktopDetent === 'high' && !desktopDragging
              ? 'var(--wcig-surface-solid)'
              : undefined,
          transition: desktopDragging
            ? 'background-color 240ms ease'
            : 'height 440ms cubic-bezier(0.32, 0.72, 0, 1), background-color 280ms ease',
        }}
      >
        <div
          className="shrink-0 touch-none select-none cursor-grab active:cursor-grabbing px-5 pt-2 pb-3"
          onPointerDown={onDesktopPointerDown}
          onPointerMove={onDesktopPointerMove}
          onPointerUp={onDesktopPointerUp}
          onPointerCancel={onDesktopPointerUp}
        >
          <div className="mx-auto mb-2 h-[4.5px] w-9 rounded-full bg-black/18 dark:bg-white/22" />
          <div className="flex items-center gap-2">
            <div className="min-w-0 flex-1">{renderHeaderContent(showDesktopCoachmark)}</div>
            <button
              type="button"
              onPointerDown={(e) => e.stopPropagation()}
              onClick={cycleDesktopDetent}
              aria-label={desktopNextLabel}
              title={desktopNextLabel}
              className="flex h-9 w-9 shrink-0 items-center justify-center rounded-full bg-[var(--wcig-card)] text-[var(--wcig-text-secondary)] transition hover:bg-[var(--wcig-card-hover)] hover:text-[var(--wcig-text)] focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)] active:scale-95"
            >
              <ChevronDown
                className="h-4 w-4 transition-transform duration-300 ease-[cubic-bezier(0.32,0.72,0,1)]"
                style={{
                  transform: desktopDetent === 'low' ? 'rotate(180deg)' : 'rotate(0deg)',
                }}
              />
            </button>
          </div>
        </div>

        <div
          className={`panel-scroll min-h-0 flex-1 px-4 pb-24 transition-opacity duration-250 ${
            desktopIsLow
              ? 'pointer-events-none overflow-hidden opacity-0'
              : 'overflow-y-auto opacity-100'
          }`}
          aria-hidden={desktopIsLow}
          inert={desktopIsLow}
        >
          {children}
        </div>

        {/* Subtle bottom fade + floating Liquid Glass tab capsule */}
        <div
          className={`pointer-events-none absolute right-0 bottom-0 left-0 flex justify-center bg-gradient-to-t from-[var(--wcig-surface-solid)] via-[var(--wcig-surface-solid)]/80 to-transparent pt-6 pb-4 transition-opacity duration-200 ${
            desktopIsLow ? 'opacity-0' : 'opacity-100'
          }`}
          aria-hidden={desktopIsLow}
          inert={desktopIsLow}
        >
          <div className={desktopIsLow ? 'pointer-events-none' : 'pointer-events-auto'}>
            {floatingTabBar}
          </div>
        </div>
      </aside>

      {/* Mobile: Native iOS 26 3-Detent Bottom Sheet (< 768px) */}
      <section
        className="ios-sheet-surface fixed right-0 left-0 z-30 flex flex-col overflow-hidden rounded-t-[42px] border-t border-[var(--wcig-border)] shadow-[0_-12px_48px_rgba(0,0,0,0.28)] will-change-transform md:hidden"
        style={{
          bottom: `-${BOTTOM_BLEED}px`,
          paddingBottom: `${BOTTOM_BLEED}px`,
          height: `${metrics.sheetHeight}px`,
          backgroundColor: detent === 'high' && !dragging ? 'var(--wcig-surface-solid)' : undefined,
          transform: `translate3d(0, ${translateY}px, 0)`,
          transition: dragging
            ? 'background-color 240ms ease'
            : 'transform 440ms cubic-bezier(0.32, 0.72, 0, 1), background-color 280ms ease',
        }}
      >
        {/* Drag grabber + Header (drag anywhere on grabber or title; buttons stop propagation) */}
        <div
          className="shrink-0 touch-none select-none px-5 pt-2.5 pb-2"
          onPointerDown={onPointerDownHandle}
          onPointerMove={onPointerMoveHandle}
          onPointerUp={onPointerUpHandle}
          onPointerCancel={onPointerUpHandle}
        >
          <button
            type="button"
            aria-label={t.togglePanelHeight}
            onClick={(e) => {
              if (e.detail !== 0 && didMobileDragRef.current) {
                didMobileDragRef.current = false;
                return;
              }
              didMobileDragRef.current = false;
              setDetent(detent === 'high' ? 'medium' : detent === 'low' ? 'medium' : 'high');
            }}
            className="mx-auto mb-2.5 flex w-20 items-center justify-center rounded-full py-1.5 focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)]"
          >
            <span className="h-[5px] w-10 rounded-full bg-black/20 dark:bg-white/25" />
          </button>
          <div
            className={`transition-opacity duration-200 ${
              mobileIsLow ? 'pointer-events-none h-0 overflow-hidden opacity-0' : 'opacity-100'
            }`}
            aria-hidden={mobileIsLow}
            inert={mobileIsLow}
          >
            {renderHeaderContent(showMobileCoachmark)}
          </div>
        </div>

        {/* Scrollable Content */}
        <div
          className={`panel-scroll min-h-0 flex-1 px-4 pt-1 transition-opacity duration-200 ${
            mobileIsLow
              ? 'pointer-events-none overflow-hidden opacity-0'
              : 'overflow-y-auto opacity-100'
          }`}
          style={{ paddingBottom: `${Math.max(112, safeInsets.bottom + 96)}px` }}
          aria-hidden={mobileIsLow}
          inert={mobileIsLow}
        >
          {children}
        </div>
      </section>

      {/* Soft bottom fade behind mobile floating Liquid Glass tab capsule extending to physical bottom edge */}
      {detent !== 'low' && (
        <div
          className="pointer-events-none fixed right-0 left-0 z-[35] bg-gradient-to-t from-[var(--wcig-surface-solid)] via-[var(--wcig-surface-solid)]/90 to-transparent md:hidden"
          style={{
            bottom: `-${BOTTOM_BLEED}px`,
            height: `calc(6.5rem + ${BOTTOM_BLEED}px + var(--wcig-sab))`,
          }}
        />
      )}

      {/* Mobile Floating Liquid Glass Bottom Tab Capsule (always anchored above home indicator) */}
      <div className="pointer-events-none fixed right-0 bottom-0 left-0 z-40 flex justify-center pb-[max(14px,env(safe-area-inset-bottom))] md:hidden">
        <div className="pointer-events-auto">{floatingTabBar}</div>
      </div>
    </>
  );
}
