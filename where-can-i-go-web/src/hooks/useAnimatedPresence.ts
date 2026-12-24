import { useEffect, useState } from 'react';

/**
 * Keeps a component mounted briefly after `isOpen` turns `false` so CSS enter & exit
 * transitions play smoothly before unmounting.
 */
export function useAnimatedPresence(
  isOpen: boolean,
  durationMs = 280,
): { mounted: boolean; visible: boolean } {
  const [mounted, setMounted] = useState(isOpen);
  const [visible, setVisible] = useState(false);

  useEffect(() => {
    let raf1 = 0;
    let raf2 = 0;
    let timer: number | undefined;

    if (isOpen) {
      setMounted(true);
      raf1 = window.requestAnimationFrame(() => {
        raf2 = window.requestAnimationFrame(() => {
          setVisible(true);
        });
      });
    } else {
      setVisible(false);
      timer = window.setTimeout(() => {
        setMounted(false);
      }, durationMs);
    }

    return () => {
      if (raf1) window.cancelAnimationFrame(raf1);
      if (raf2) window.cancelAnimationFrame(raf2);
      if (timer !== undefined) window.clearTimeout(timer);
    };
  }, [isOpen, durationMs]);

  return { mounted, visible };
}
