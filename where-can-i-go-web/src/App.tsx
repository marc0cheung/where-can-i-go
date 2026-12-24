import { useEffect, useState } from 'react';
import { Globe2 } from 'lucide-react';
import { useAppStore } from './store/useAppStore';
import { useI18n } from './i18n/useI18n';
import { useAnimatedPresence } from './hooks/useAnimatedPresence';
import { MapGlobe } from './components/MapGlobe';
import { AdaptivePanel } from './components/AdaptivePanel';
import { OverviewTab } from './components/OverviewTab';
import { MyVisasTab } from './components/MyVisasTab';
import { TravelsTab } from './components/TravelsTab';
import { CountryDetailCard } from './components/CountryDetailCard';
import { PassportPickerModal } from './components/PassportPickerModal';
import { DiceFilterModal } from './components/DiceFilterModal';
import { AddVisaModal } from './components/AddVisaModal';
import { TravelPassportModal } from './components/TravelPassportModal';
import { SettingsModal } from './components/SettingsModal';

export function App() {
  const { t, lang } = useI18n();
  const initialized = useAppStore((s) => s.initialized);
  const loadingError = useAppStore((s) => s.loadingError);
  const needsPassportSelection = useAppStore((s) => s.needsPassportSelection);
  const activeTab = useAppStore((s) => s.activeTab);
  const themePref = useAppStore((s) => s.preferences.theme);
  const toastMessage = useAppStore((s) => s.toastMessage);

  const showPassportPicker = useAppStore((s) => s.showPassportPicker);
  const showSettings = useAppStore((s) => s.showSettings);
  const showDiceFilters = useAppStore((s) => s.showDiceFilters);
  const showTravelPassport = useAppStore((s) => s.showTravelPassport);
  const visaModalCountryCode = useAppStore((s) => s.visaModalCountryCode);
  const editingVisaId = useAppStore((s) => s.editingVisaId);

  const bootstrap = useAppStore((s) => s.bootstrap);
  const setResolvedDark = useAppStore((s) => s.setResolvedDark);

  const [lastToast, setLastToast] = useState<string | null>(toastMessage);
  useEffect(() => {
    if (toastMessage) setLastToast(toastMessage);
  }, [toastMessage]);
  const toastPresence = useAnimatedPresence(Boolean(toastMessage), 240);

  useEffect(() => {
    void bootstrap();
  }, [bootstrap]);

  useEffect(() => {
    document.documentElement.lang = lang;
  }, [lang]);

  useEffect(() => {
    const mq = window.matchMedia('(prefers-color-scheme: dark)');
    const apply = () => {
      const isDark =
        themePref === 'dark' ? true : themePref === 'light' ? false : mq.matches;
      document.documentElement.classList.toggle('dark', isDark);
      setResolvedDark(isDark);
    };
    apply();
    mq.addEventListener('change', apply);
    return () => mq.removeEventListener('change', apply);
  }, [themePref, setResolvedDark]);

  if (!initialized) {
    return (
      <div className="space-stars fixed inset-0 flex flex-col items-center justify-center bg-black text-white">
        <div className="flex h-16 w-16 items-center justify-center rounded-3xl bg-[#0A84FF] shadow-xl">
          <Globe2 className="h-8 w-8 animate-pulse" />
        </div>
        <p className="mt-4 text-sm font-medium text-white/70">{t.loading}</p>
      </div>
    );
  }

  if (loadingError) {
    return (
      <div className="space-stars fixed inset-0 flex flex-col items-center justify-center bg-black p-6 text-center text-white">
        <h1 className="text-lg font-bold">{t.appTitle}</h1>
        <p className="mt-2 max-w-sm text-sm text-rose-300">{loadingError}</p>
        <button
          type="button"
          onClick={() => window.location.reload()}
          className="mt-4 rounded-2xl bg-[#0A84FF] px-5 py-2.5 text-sm font-semibold"
        >
          Reload
        </button>
      </div>
    );
  }

  return (
    <div className="fixed inset-0 overflow-hidden bg-black">
      <MapGlobe />

      <CountryDetailCard />

      <AdaptivePanel>
        <div key={activeTab} className="animate-tab-in">
          {activeTab === 'overview' && <OverviewTab />}
          {activeTab === 'visas' && <MyVisasTab />}
          {activeTab === 'travels' && <TravelsTab />}
        </div>
      </AdaptivePanel>

      <PassportPickerModal
        open={needsPassportSelection || showPassportPicker}
        onboarding={needsPassportSelection}
      />
      <DiceFilterModal open={showDiceFilters} />
      <AddVisaModal open={visaModalCountryCode !== null || editingVisaId !== null} />
      <TravelPassportModal open={showTravelPassport} />
      <SettingsModal open={showSettings} />

      {toastPresence.mounted && lastToast && (
        <div className="safe-top pointer-events-none fixed top-5 left-1/2 z-[60] -translate-x-1/2">
          <div
            className={`rounded-full bg-slate-900/90 px-4 py-2 text-xs font-semibold text-white shadow-xl backdrop-blur-md transition-[opacity,transform] duration-[240ms] ease-[cubic-bezier(0.32,0.72,0,1)] dark:bg-white/92 dark:text-slate-900 ${
              toastPresence.visible
                ? 'translate-y-0 scale-100 opacity-100'
                : '-translate-y-2 scale-95 opacity-0'
            }`}
          >
            {lastToast}
          </div>
        </div>
      )}
    </div>
  );
}
export default App;
