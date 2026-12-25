import { useEffect, useMemo, useRef, type MouseEvent, type PointerEvent, type RefObject } from 'react';

const FOCUSABLE_SELECTOR = [
  'a[href]',
  'button:not([disabled])',
  'input:not([disabled]):not([type="hidden"])',
  'select:not([disabled])',
  'textarea:not([disabled])',
  '[tabindex]:not([tabindex="-1"])',
].join(', ');

function getFocusableElements(container: HTMLElement): HTMLElement[] {
  const nodes = Array.from(container.querySelectorAll<HTMLElement>(FOCUSABLE_SELECTOR));
  return nodes.filter((el) => {
    if (el.getAttribute('aria-hidden') === 'true') return false;
    if (el.closest('[inert], [aria-hidden="true"]')) return false;
    return el.getClientRects().length > 0;
  });
}

export interface UseModalAccessibilityOptions {
  open: boolean;
  onClose?: () => void;
  containerRef: RefObject<HTMLElement | null>;
  closeOnEscape?: boolean;
  closeOnBackdropClick?: boolean;
}

export interface UseModalAccessibilityResult {
  backdropHandlers: {
    onPointerDown: (e: PointerEvent<HTMLElement>) => void;
    onClick: (e: MouseEvent<HTMLElement>) => void;
  };
}

/**
 * Shared accessibility hook for modal dialogs:
 * - Saves and restores focus across open/close lifecycles.
 * - Moves initial focus into the dialog container on open.
 * - Handles Escape dismissal and Tab / Shift+Tab focus trapping.
 * - Guards backdrop clicks so drag-out text selections do not dismiss forms.
 */
export function useModalAccessibility({
  open,
  onClose,
  containerRef,
  closeOnEscape = true,
  closeOnBackdropClick = true,
}: UseModalAccessibilityOptions): UseModalAccessibilityResult {
  const previousFocusRef = useRef<HTMLElement | null>(null);
  const pointerDownOnBackdropRef = useRef(false);
  const onCloseRef = useRef(onClose);
  onCloseRef.current = onClose;

  // Save/restore focus, toggle inert during exit transitions, and move focus into modal when opened
  useEffect(() => {
    pointerDownOnBackdropRef.current = false;

    if (!open) {
      if (containerRef.current) {
        containerRef.current.inert = true;
      }
      const prev = previousFocusRef.current;
      previousFocusRef.current = null;
      if (prev && prev.isConnected) {
        prev.focus({ preventScroll: true });
      }
      return;
    }

    if (containerRef.current) {
      containerRef.current.inert = false;
    }

    previousFocusRef.current =
      document.activeElement instanceof HTMLElement ? document.activeElement : null;

    const rafId = window.requestAnimationFrame(() => {
      const container = containerRef.current;
      if (!container) return;
      container.inert = false;
      if (container.contains(document.activeElement)) return;

      if (container.hasAttribute('tabindex')) {
        container.focus({ preventScroll: true });
        return;
      }

      const focusables = getFocusableElements(container);
      if (focusables.length > 0) {
        focusables[0].focus({ preventScroll: true });
      }
    });

    return () => {
      window.cancelAnimationFrame(rafId);
    };
  }, [open, containerRef]);

  // Restore focus if the modal unmounts while still open
  useEffect(() => {
    return () => {
      const prev = previousFocusRef.current;
      previousFocusRef.current = null;
      if (prev && prev.isConnected) {
        prev.focus({ preventScroll: true });
      }
    };
  }, []);

  // Keyboard Escape handling & Tab / Shift+Tab focus trap
  useEffect(() => {
    if (!open) return;

    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        if (e.isComposing || e.keyCode === 229) return;
        if (closeOnEscape && onCloseRef.current) {
          e.preventDefault();
          onCloseRef.current();
        }
        return;
      }

      if (e.key !== 'Tab') return;
      const container = containerRef.current;
      if (!container) return;

      const focusables = getFocusableElements(container);
      if (focusables.length === 0) {
        e.preventDefault();
        if (container.hasAttribute('tabindex')) {
          container.focus({ preventScroll: true });
        }
        return;
      }

      const first = focusables[0];
      const last = focusables[focusables.length - 1];
      const active = document.activeElement as HTMLElement | null;

      if (!active || !container.contains(active)) {
        e.preventDefault();
        (e.shiftKey ? last : first).focus();
        return;
      }

      if (e.shiftKey) {
        if (active === first || active === container) {
          e.preventDefault();
          last.focus();
        }
      } else if (active === last) {
        e.preventDefault();
        first.focus();
      }
    };

    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [open, closeOnEscape, containerRef]);

  const backdropHandlers = useMemo(
    () => ({
      onPointerDown: (e: PointerEvent<HTMLElement>) => {
        pointerDownOnBackdropRef.current = e.target === e.currentTarget;
      },
      onClick: (e: MouseEvent<HTMLElement>) => {
        const startedOnBackdrop = pointerDownOnBackdropRef.current;
        pointerDownOnBackdropRef.current = false;
        if (closeOnBackdropClick && startedOnBackdrop && e.target === e.currentTarget) {
          onCloseRef.current?.();
        }
      },
    }),
    [closeOnBackdropClick],
  );

  return { backdropHandlers };
}
