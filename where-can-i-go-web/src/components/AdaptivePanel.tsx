import { useCallback, useEffect, useRef, useState, type ReactNode } from 'react';
import {
  ChevronDown,
  ChevronUp,
  CreditCard,
  Dices,
  Globe2,
  Plane,
  Settings,
  SlidersHorizontal,
} from 'lucide-react';
import type { AppTab } from '../domain/types';
import { useAppStore } from '../store/useAppStore';
import { useI18n } from '../i18n/useI18n';

const PASSPORT_FLAGS: Record<string, string> = {
  HKG: '🇭🇰',
  MAC: '🇲🇴',
  CHN: '🇨🇳',
  TWN: '🇹🇼',
};

type Detent = 'collapsed' | 'medium' | 'expanded';

const COLLAPSED_HEIGHT = 136; // handle + header + bottom tab bar

function getDetentTranslateY(detent: Detent, vh: number): number {
  const sheetHeight = Math.round(vh * 0.88);
  const mediumHeight = Math.round(vh * 0.48);
  switch (detent) {
    case 'expanded':
      return 0;
    case 'medium':
      return Math.max(0, sheetHeight - mediumHeight);
    case 'collapsed':
      return Math.max(0, sheetHeight - COLLAPSED_HEIGHT);
  }
}

interface AdaptivePanelProps {
  children: ReactNode;
}

export function AdaptivePanel({ children }: AdaptivePanelProps) {
  const { t } = useI18n();
  const activeTab = useAppStore((s) => s.activeTab);
  const setActiveTab = useAppStore((s) => s.setActiveTab);
  const passportCode = useAppStore((s) => s.data.passportCode);
  const setShowPassportPicker = useAppStore((s) => s.setShowPassportPicker);
  const setShowSettings = useAppStore((s) => s.setShowSettings);
  const setShowDiceFilters = useAppStore((s) => s.setShowDiceFilters);
  const rollDice = useAppStore((s) => s.rollDice);
  const diceFilters = useAppStore((s) => s.diceFilters);
  const showToast = useAppStore((s) => s.showToast);

  const [detent, setDetent] = useState<Detent>('medium');
  const [desktopCollapsed, setDesktopCollapsed] = useState(false);
  const [diceSpinning, setDiceSpinning] = useState(false);
  const [viewportH, setViewportH] = useState(() =>
    typeof window !== 'undefined' ? window.innerHeight : 800,
  );
  const [dragging, setDragging] = useState(false);
  const [dragOffsetY, setDragOffsetY] = useState<number | null>(null);

  const dragStateRef = useRef<{
    pointerId: number;
    startY: number;
    startTranslate: number;
    lastY: number;
    lastTime: number;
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

  const handleDiceRoll = () => {
    setDiceSpinning(true);
    window.setTimeout(() => setDiceSpinning(false), 550);
    const pick = rollDice();
    if (!pick) {
      showToast(t.diceEmptyError);
      return;
    }
    // Keep mobile sheet low/medium so user can enjoy the globe spin & detail card
    if (window.innerWidth < 768) {
      setDetent('collapsed');
    }
  };

  const handleTabSelect = (tab: AppTab) => {
    setActiveTab(tab);
    if (detent === 'collapsed') {
      setDetent('medium');
    }
  };

  const onPointerDownHandle = useCallback(
    (e: React.PointerEvent<HTMLDivElement>) => {
      if (e.button !== 0 && e.pointerType === 'mouse') return;
      (e.currentTarget as HTMLDivElement).setPointerCapture(e.pointerId);
      const startTranslate = getDetentTranslateY(detent, viewportH);
      dragStateRef.current = {
        pointerId: e.pointerId,
        startY: e.clientY,
        startTranslate,
        lastY: e.clientY,
        lastTime: performance.now(),
      };
      setDragging(true);
      setDragOffsetY(startTranslate);
    },
    [detent, viewportH],
  );

  const onPointerMoveHandle = useCallback(
    (e: React.PointerEvent<HTMLDivElement>) => {
      const ds = dragStateRef.current;
      if (!ds || ds.pointerId !== e.pointerId) return;
      const maxTranslate = getDetentTranslateY('collapsed', viewportH);
      const next = Math.max(0, Math.min(maxTranslate, ds.startTranslate + (e.clientY - ds.startY)));
      ds.lastY = e.clientY;
      ds.lastTime = performance.now();
      setDragOffsetY(next);
    },
    [viewportH],
  );

  const onPointerUpHandle = useCallback(
    (e: React.PointerEvent<HTMLDivElement>) => {
      const ds = dragStateRef.current;
      if (!ds || ds.pointerId !== e.pointerId) return;
      dragStateRef.current = null;

      const currentTranslate = Math.max(
        0,
        Math.min(
          getDetentTranslateY('collapsed', viewportH),
          ds.startTranslate + (e.clientY - ds.startY),
        ),
      );
      const delta = e.clientY - ds.startY;
      const detents: Detent[] = ['expanded', 'medium', 'collapsed'];

      let next: Detent = 'medium';
      if (Math.abs(delta) > viewportH * 0.28) {
        // Large continuous swipe jumps straight to expanded / collapsed
        next = delta > 0 ? 'collapsed' : 'expanded';
      } else if (Math.abs(delta) > 36) {
        // Directional snap for crisp iOS-like feel
        const currentIdx = detents.indexOf(detent);
        if (delta > 0) {
          next = detents[Math.min(detents.length - 1, currentIdx + 1)];
        } else {
          next = detents[Math.max(0, currentIdx - 1)];
        }
      } else {
        // Snap to nearest detent
        let bestDist = Number.POSITIVE_INFINITY;
        for (const d of detents) {
          const dist = Math.abs(getDetentTranslateY(d, viewportH) - currentTranslate);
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
    [detent, viewportH],
  );

  const tabs: Array<{ id: AppTab; label: string; icon: typeof Globe2 }> = [
    { id: 'overview', label: t.tabOverview, icon: Globe2 },
    { id: 'visas', label: t.tabVisas, icon: CreditCard },
    { id: 'travels', label: t.tabTravels, icon: Plane },
  ];

  const headerContent = (
    <div className="flex items-center justify-between gap-2">
      <div className="min-w-0">
        <h1 className="truncate text-lg font-bold tracking-tight text-[var(--wcig-text)] md:text-xl">
          {t.appTitle}
        </h1>
        <button
          type="button"
          onClick={() => setShowPassportPicker(true)}
          className="mt-0.5 inline-flex items-center gap-1.5 rounded-full bg-[var(--wcig-card)] px-2.5 py-0.5 text-xs font-medium text-[var(--wcig-text-secondary)] transition hover:bg-[var(--wcig-card-hover)] hover:text-[var(--wcig-text)] active:scale-95"
        >
          <span className="text-sm leading-none">{PASSPORT_FLAGS[passportCode] ?? '🛂'}</span>
          <span className="truncate">
            {t.passportLabels[passportCode] ?? passportCode} {t.passportShort}
          </span>
        </button>
      </div>

      <div className="flex shrink-0 items-center gap-1.5">
        <div className="flex items-center overflow-hidden rounded-full bg-[var(--wcig-card)]">
          <button
            type="button"
            onClick={handleDiceRoll}
            title={t.diceRoll}
            aria-label={t.diceRoll}
            className="flex h-10 w-10 items-center justify-center text-[var(--wcig-text)] transition hover:bg-[var(--wcig-card-hover)] active:scale-95"
          >
            <Dices className={`h-[18px] w-[18px] ${diceSpinning ? 'animate-dice' : ''}`} />
          </button>
          <div className="h-5 w-px bg-[var(--wcig-border)]" />
          <button
            type="button"
            onClick={() => setShowDiceFilters(true)}
            title={t.diceFilterTitle}
            aria-label={t.diceFilterTitle}
            className={`flex h-10 w-8 items-center justify-center transition active:scale-95 ${
              hasDiceFilters
                ? 'bg-[#296B6B] text-white'
                : 'text-[var(--wcig-text-secondary)] hover:bg-[var(--wcig-card-hover)] hover:text-[var(--wcig-text)]'
            }`}
          >
            <SlidersHorizontal className="h-3.5 w-3.5" />
          </button>
        </div>

        <button
          type="button"
          onClick={() => setShowSettings(true)}
          title={t.settingsTitle}
          aria-label={t.settingsTitle}
          className="flex h-10 w-10 items-center justify-center rounded-full bg-[var(--wcig-card)] text-[var(--wcig-text)] transition hover:bg-[var(--wcig-card-hover)] active:scale-95"
        >
          <Settings className="h-[18px] w-[18px]" />
        </button>
      </div>
    </div>
  );

  const tabBarContent = (
    <nav className="flex select-none items-center gap-1 rounded-full bg-[var(--wcig-card)] p-1">
      {tabs.map(({ id, label, icon: Icon }) => {
        const active = activeTab === id;
        return (
          <button
            key={id}
            type="button"
            onClick={() => handleTabSelect(id)}
            className={`flex flex-1 items-center justify-center gap-1.5 rounded-full px-2.5 py-2 text-xs font-semibold transition active:scale-[0.98] ${
              active
                ? 'bg-[var(--wcig-surface-solid)] text-[#296B6B] shadow-sm dark:text-[#66b2b2]'
                : 'text-[var(--wcig-text-secondary)] hover:text-[var(--wcig-text)]'
            }`}
          >
            <Icon className="h-4 w-4 shrink-0" />
            <span className="truncate">{label}</span>
          </button>
        );
      })}
    </nav>
  );

  const translateY = dragOffsetY ?? getDetentTranslateY(detent, viewportH);

  return (
    <>
      {/* Desktop: Floating left panel (>= 768px) */}
      <aside
        className={`glass-panel safe-top fixed top-4 left-4 z-30 hidden w-[392px] flex-col overflow-hidden rounded-[28px] shadow-2xl transition-all duration-300 md:flex ${
          desktopCollapsed ? 'max-h-[104px]' : 'bottom-4'
        }`}
      >
        <div className="shrink-0 px-5 pt-4 pb-3">
          {headerContent}
          <div className="mt-3 flex items-center justify-between gap-2">
            <div className="flex-1">{tabBarContent}</div>
            <button
              type="button"
              onClick={() => setDesktopCollapsed((c) => !c)}
              aria-label={desktopCollapsed ? 'Expand panel' : 'Collapse panel'}
              className="flex h-9 w-9 shrink-0 items-center justify-center rounded-full bg-[var(--wcig-card)] text-[var(--wcig-text-secondary)] transition hover:bg-[var(--wcig-card-hover)] hover:text-[var(--wcig-text)]"
            >
              {desktopCollapsed ? (
                <ChevronDown className="h-4 w-4" />
              ) : (
                <ChevronUp className="h-4 w-4" />
              )}
            </button>
          </div>
        </div>

        {!desktopCollapsed && (
          <div className="panel-scroll min-h-0 flex-1 overflow-y-auto px-5 pb-5">
            {children}
          </div>
        )}
      </aside>

      {/* Mobile: GPU-accelerated 3-detent Bottom Sheet (< 768px) */}
      <section
        className="glass-panel safe-bottom fixed right-0 bottom-0 left-0 z-30 flex h-[88dvh] flex-col rounded-t-[32px] shadow-[0_-10px_40px_rgba(0,0,0,0.22)] will-change-transform md:hidden"
        style={{
          transform: `translate3d(0, ${translateY}px, 0)`,
          transition: dragging
            ? 'none'
            : 'transform 340ms cubic-bezier(0.22, 1, 0.36, 1)',
        }}
      >
        {/* Drag handle + Header */}
        <div
          className="shrink-0 touch-none select-none px-4 pt-2 pb-2"
          onPointerDown={onPointerDownHandle}
          onPointerMove={onPointerMoveHandle}
          onPointerUp={onPointerUpHandle}
          onPointerCancel={onPointerUpHandle}
        >
          <div className="mx-auto mb-2.5 h-1 w-10 rounded-full bg-[var(--wcig-text-secondary)]/40" />
          <div onPointerDown={(e) => e.stopPropagation()}>{headerContent}</div>
        </div>

        {/* Always-accessible tab bar right beneath header on mobile */}
        <div className="shrink-0 px-4 pb-2.5">{tabBarContent}</div>

        {/* Scrollable body (visible in medium & expanded) */}
        <div
          className={`panel-scroll min-h-0 flex-1 overflow-y-auto px-4 pb-6 transition-opacity duration-200 ${
            detent === 'collapsed' ? 'pointer-events-none opacity-0' : 'opacity-100'
          }`}
        >
          {children}
        </div>
      </section>
    </>
  );
}
