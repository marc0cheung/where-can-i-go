import { useId, useMemo, useRef } from 'react';
import { Dices, RotateCcw, X } from 'lucide-react';
import { ALL_CONTINENTS } from '../domain/continents';
import { getEligibleDiceCountries } from '../domain/dice';
import type { Continent } from '../domain/types';
import { useAppStore } from '../store/useAppStore';
import { useI18n } from '../i18n/useI18n';
import { useAnimatedPresence } from '../hooks/useAnimatedPresence';
import { useModalAccessibility } from '../hooks/useModalAccessibility';

interface DiceFilterModalProps {
  open: boolean;
}

export function DiceFilterModal({ open }: DiceFilterModalProps) {
  const { t } = useI18n();
  const titleId = useId();
  const dialogRef = useRef<HTMLDivElement | null>(null);
  const countries = useAppStore((s) => s.countries);
  const passportCode = useAppStore((s) => s.data.passportCode);
  const categoryByCode = useAppStore((s) => s.categoryByCode);
  const airlines = useAppStore((s) => s.airlines);
  const diceFilters = useAppStore((s) => s.diceFilters);
  const setDiceFilters = useAppStore((s) => s.setDiceFilters);
  const resetDiceFilters = useAppStore((s) => s.resetDiceFilters);
  const setShowDiceFilters = useAppStore((s) => s.setShowDiceFilters);
  const rollDice = useAppStore((s) => s.rollDice);
  const showToast = useAppStore((s) => s.showToast);

  const eligibleCount = useMemo(
    () =>
      getEligibleDiceCountries({
        countries,
        passportCode,
        categoriesByCode: categoryByCode,
        airlines,
        filters: diceFilters,
      }).length,
    [countries, passportCode, categoryByCode, airlines, diceFilters],
  );

  const { mounted, visible } = useAnimatedPresence(open, 280);
  const { backdropHandlers } = useModalAccessibility({
    open,
    onClose: () => setShowDiceFilters(false),
    containerRef: dialogRef,
  });

  const toggleContinent = (continent: Continent) => {
    const exists = diceFilters.continents.includes(continent);
    setDiceFilters({
      continents: exists
        ? diceFilters.continents.filter((c) => c !== continent)
        : [...diceFilters.continents, continent],
    });
  };

  const toggleAirline = (id: string) => {
    const exists = diceFilters.airlineIds.includes(id);
    setDiceFilters({
      airlineIds: exists
        ? diceFilters.airlineIds.filter((a) => a !== id)
        : [...diceFilters.airlineIds, id],
    });
  };

  const handleRoll = () => {
    const pick = rollDice();
    if (!pick) {
      showToast(t.diceEmptyError);
      return;
    }
    setShowDiceFilters(false);
  };

  if (!mounted) return null;

  return (
    <div
      className={`fixed inset-0 z-50 flex items-end justify-center bg-black/55 p-0 backdrop-blur-sm transition-opacity duration-[260ms] ease-out sm:items-center sm:p-4 ${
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
        className={`ios-sheet-surface panel-scroll max-h-[90dvh] w-full max-w-md overflow-y-auto rounded-t-[28px] border border-[var(--wcig-border)] px-5 pt-5 pb-[calc(1.25rem+var(--wcig-sab))] shadow-2xl transition-[opacity,transform] duration-[320ms] ease-[cubic-bezier(0.32,0.72,0,1)] will-change-transform focus:outline-none sm:rounded-[28px] sm:pb-5 ${
          visible ? 'translate-y-0 scale-100 opacity-100' : 'translate-y-7 scale-[0.97] opacity-0'
        }`}
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between">
          <h2 id={titleId} className="text-lg font-bold text-[var(--wcig-text)]">
            {t.diceFilterTitle}
          </h2>
          <div className="flex items-center gap-1.5">
            <button
              type="button"
              onClick={resetDiceFilters}
              className="inline-flex min-h-[36px] items-center gap-1 rounded-full bg-[var(--wcig-card)] px-3 py-1.5 text-xs font-medium text-[var(--wcig-text-secondary)] hover:bg-[var(--wcig-card-hover)]"
            >
              <RotateCcw className="h-3.5 w-3.5" />
              {t.reset}
            </button>
            <button
              type="button"
              onClick={() => setShowDiceFilters(false)}
              aria-label={t.close}
              className="flex h-10 w-10 items-center justify-center rounded-full bg-[var(--wcig-card)] text-[var(--wcig-text-secondary)] hover:bg-[var(--wcig-card-hover)]"
            >
              <X className="h-4 w-4" />
            </button>
          </div>
        </div>

        {/* Continents */}
        <div className="mt-4">
          <h3 className="text-xs font-semibold tracking-wider text-[var(--wcig-text-secondary)] uppercase">
            {t.diceContinents}
          </h3>
          <div className="mt-2 flex flex-wrap gap-2">
            {ALL_CONTINENTS.map((continent) => {
              const active = diceFilters.continents.includes(continent);
              return (
                <button
                  key={continent}
                  type="button"
                  onClick={() => toggleContinent(continent)}
                  className={`min-h-[36px] rounded-full px-3.5 py-1.5 text-xs font-semibold transition active:scale-95 ${
                    active
                      ? 'bg-[var(--wcig-ios-blue)] text-white'
                      : 'bg-[var(--wcig-card)] text-[var(--wcig-text)] hover:bg-[var(--wcig-card-hover)]'
                  }`}
                >
                  {t.continents[continent]}
                </button>
              );
            })}
          </div>
        </div>

        {/* Airlines */}
        {airlines.length > 0 && (
          <div className="mt-4">
            <h3 className="text-xs font-semibold tracking-wider text-[var(--wcig-text-secondary)] uppercase">
              {t.diceAirlines}
            </h3>
            <div className="mt-2 flex flex-wrap gap-2">
              {airlines.map((airline) => {
                const active = diceFilters.airlineIds.includes(airline.id);
                return (
                  <button
                    key={airline.id}
                    type="button"
                    onClick={() => toggleAirline(airline.id)}
                    className={`min-h-[36px] rounded-full px-3.5 py-1.5 text-xs font-semibold transition active:scale-95 ${
                      active
                        ? 'bg-[var(--wcig-ios-blue)] text-white'
                        : 'bg-[var(--wcig-card)] text-[var(--wcig-text)] hover:bg-[var(--wcig-card-hover)]'
                    }`}
                  >
                    {t.airlineLabels[airline.id] ?? airline.name}
                  </button>
                );
              })}
            </div>
          </div>
        )}

        {/* Include all toggle */}
        <label className="mt-4 flex cursor-pointer items-center justify-between gap-3 rounded-2xl bg-[var(--wcig-card)] p-3.5">
          <div>
            <div className="text-sm font-semibold text-[var(--wcig-text)]">
              {t.diceIncludeAll}
            </div>
            <div className="text-xs text-[var(--wcig-text-secondary)]">
              {t.diceIncludeAllDesc}
            </div>
          </div>
          <input
            type="checkbox"
            checked={diceFilters.includeAllCategories}
            onChange={(e) => setDiceFilters({ includeAllCategories: e.target.checked })}
            className="h-5 w-5 accent-[var(--wcig-ios-blue)]"
          />
        </label>

        {/* Footer CTA */}
        <div className="mt-5 flex items-center justify-between gap-3">
          <span className="text-xs font-medium text-[var(--wcig-text-secondary)]">
            {t.diceEligibleCount.replace('{count}', String(eligibleCount))}
          </span>
          <button
            type="button"
            disabled={eligibleCount === 0}
            onClick={handleRoll}
            className="inline-flex min-h-[40px] items-center gap-2 rounded-2xl bg-[var(--wcig-ios-blue)] px-5 py-2.5 text-sm font-semibold text-white shadow-md transition hover:brightness-95 active:scale-95 disabled:opacity-40"
          >
            <Dices className="h-4 w-4" />
            {t.diceRoll}
          </button>
        </div>
      </div>
    </div>
  );
}
