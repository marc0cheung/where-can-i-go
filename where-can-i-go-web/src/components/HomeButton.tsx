import { useEffect, useState } from 'react';
import { Home } from 'lucide-react';
import {
  computeHomeButtonLayout,
  validateCenterCoordinates,
} from '../domain/globeSpin';
import { useAnimatedPresence } from '../hooks/useAnimatedPresence';
import { useIsDesktop } from '../hooks/useIsDesktop';
import { useI18n } from '../i18n/useI18n';
import { useAppStore } from '../store/useAppStore';

function readSafeAreaInsets(): { top: number; bottom: number } {
  if (typeof window === 'undefined' || typeof document === 'undefined') {
    return { top: 0, bottom: 0 };
  }
  const style = getComputedStyle(document.documentElement);
  const top = parseFloat(style.getPropertyValue('--wcig-sat')) || 0;
  const bottom = parseFloat(style.getPropertyValue('--wcig-sab')) || 0;
  return { top, bottom };
}

function readViewportHeight(): number {
  if (typeof window === 'undefined') return 844;
  return window.visualViewport?.height ?? window.innerHeight;
}

export function HomeButton() {
  const { t } = useI18n();
  const isDesktop = useIsDesktop();

  const initialized = useAppStore((s) => s.initialized);
  const needsPassportSelection = useAppStore((s) => s.needsPassportSelection);
  const sheetDetent = useAppStore((s) => s.sheetDetent);
  const detailCardHeight = useAppStore((s) => s.detailCardHeight);
  const isGlobeSpinning = useAppStore((s) => s.isGlobeSpinning);
  const passportCode = useAppStore((s) => s.data.passportCode);
  const countryByCode = useAppStore((s) => s.countryByCode);
  const centers = useAppStore((s) => s.centers);
  const goToPassportCountry = useAppStore((s) => s.goToPassportCountry);

  const [viewportHeight, setViewportHeight] = useState<number>(readViewportHeight);
  const [safeInsets, setSafeInsets] = useState(readSafeAreaInsets);

  useEffect(() => {
    const sync = () => {
      setViewportHeight(readViewportHeight());
      setSafeInsets(readSafeAreaInsets());
    };
    sync();
    window.addEventListener('resize', sync);
    window.addEventListener('orientationchange', sync);
    const vv = window.visualViewport;
    vv?.addEventListener('resize', sync);
    return () => {
      window.removeEventListener('resize', sync);
      window.removeEventListener('orientationchange', sync);
      vv?.removeEventListener('resize', sync);
    };
  }, []);

  const layout = computeHomeButtonLayout({
    isDesktop,
    sheetDetent,
    detailCardHeight,
    viewportHeight,
    safeBottom: safeInsets.bottom,
    safeTop: safeInsets.top,
    needsPassportSelection,
  });

  const { mounted, visible } = useAnimatedPresence(layout.visible, 220);

  if (!mounted) return null;

  const normalizedPassport = passportCode.trim().toUpperCase();
  const hasPassportCountry = Object.prototype.hasOwnProperty.call(
    countryByCode,
    normalizedPassport,
  );
  const hasValidCenter =
    Object.prototype.hasOwnProperty.call(centers, normalizedPassport) &&
    validateCenterCoordinates(centers[normalizedPassport]) !== null;

  const disabled = !initialized || isGlobeSpinning || !hasPassportCountry || !hasValidCenter;

  return (
    <button
      type="button"
      onClick={() => {
        if (!disabled) {
          goToPassportCountry();
        }
      }}
      disabled={disabled}
      aria-label={t.goToPassportCountry}
      title={t.goToPassportCountry}
      style={{
        bottom: `${layout.bottomPx}px`,
        right: `${layout.rightPx}px`,
      }}
      className={`ios-liquid-glass fixed z-[45] flex h-11 w-11 items-center justify-center rounded-full text-[var(--wcig-text)] transition-[bottom,opacity,transform] duration-[440ms] ease-[cubic-bezier(0.32,0.72,0,1)] hover:scale-[1.04] active:scale-95 focus-visible:ring-2 focus-visible:ring-[var(--wcig-ios-blue)] focus-visible:outline-none disabled:cursor-not-allowed disabled:opacity-45 disabled:hover:scale-100 disabled:active:scale-100 ${
        visible ? 'pointer-events-auto scale-100 opacity-100' : 'pointer-events-none scale-90 opacity-0'
      }`}
    >
      <Home className="h-[19px] w-[19px] stroke-[2.2]" aria-hidden="true" />
    </button>
  );
}
