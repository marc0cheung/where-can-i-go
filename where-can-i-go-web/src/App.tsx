import { useEffect } from 'react';
import { Globe2 } from 'lucide-react';
import { useAppStore } from './store/useAppStore';
import { useI18n } from './i18n/useI18n';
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
        {activeTab === 'overview' && <OverviewTab />}
        {activeTab === 'visas' && <MyVisasTab />}
        {activeTab === 'travels' && <TravelsTab />}
      </AdaptivePanel>

      {(needsPassportSelection || showPassportPicker) && (
        <PassportPickerModal onboarding={needsPassportSelection} />
      )}
      {showDiceFilters && <DiceFilterModal />}
      {(visaModalCountryCode !== null || editingVisaId !== null) && <AddVisaModal />}
      {showTravelPassport && <TravelPassportModal />}
      {showSettings && <SettingsModal />}

      {toastMessage && (
        <div className="safe-top pointer-events-none fixed top-5 left-1/2 z-[60] -translate-x-1/2">
          <div className="animate-fade-in-up rounded-full bg-slate-900/90 px-4 py-2 text-xs font-semibold text-white shadow-xl backdrop-blur-md dark:bg-white/92 dark:text-slate-900">
            {toastMessage}
          </div>
        </div>
      )}
    </div>
  );
}
export default App;
