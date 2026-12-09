// Global 0ms instant-press engine (inspired by wenruo's instantPress):
// - Desktop mouse left-button triggers eligible buttons, tabs, summaries, and
//   in-site links immediately on `pointerdown` (0ms), removing the ~90ms wait
//   for `pointerup` + `click`.
// - Suppresses the browser's follow-up native `click` in capture phase so
//   nothing ever double-fires or accidentally closes a newly opened modal/menu.
// - Touch pointers & keyboard Enter/Space keep native `click` so mobile
//   scrolling, swiping, and accessibility stay 100% untouched.

const ELIGIBLE_SEL =
  'button:not(:disabled), a[href], summary, [role="button"], [role="tab"], [role="radio"], [role="option"]';

// Skip drag/swipe surfaces, form inputs, and download/new-tab links so drag
// gestures, text selection, and browser download/popup policies stay native.
const SKIP_ANCESTOR_SEL =
  '[data-fcarousel], [data-shot-viewport], [data-swipe], input, textarea, select, label';

export function initInstantPress() {
  if (window.__fpInstantPressBound) return;
  window.__fpInstantPressBound = true;

  let synthetic = false;
  let suppressNextClick = false;
  let clearTimer = 0;

  const armClear = () => {
    clearTimeout(clearTimer);
    clearTimer = window.setTimeout(() => {
      suppressNextClick = false;
    }, 80);
  };

  document.addEventListener(
    'pointerdown',
    (e) => {
      if (e.button !== 0 || e.pointerType !== 'mouse') return;
      if (e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
      if (!(e.target instanceof Element)) return;

      const target = e.target.closest(ELIGIBLE_SEL);
      if (!target) return;
      if (target.closest(SKIP_ANCESTOR_SEL)) return;

      // Keep downloads, external new-tab links, and opt-out controls on native click.
      if (target instanceof HTMLAnchorElement) {
        if (target.hasAttribute('download') || target.target === '_blank') return;
        const rawHref = target.getAttribute('href') || '';
        if (/^(?:mailto:|tel:|javascript:)/i.test(rawHref)) return;
      }
      if (target.hasAttribute('data-no-instant')) return;

      clearTimeout(clearTimer);
      suppressNextClick = true;
      synthetic = true;
      try {
        target.click();
      } finally {
        synthetic = false;
      }
    },
    true,
  );

  window.addEventListener(
    'pointerup',
    () => {
      if (suppressNextClick) armClear();
    },
    true,
  );

  window.addEventListener(
    'pointercancel',
    () => {
      suppressNextClick = false;
      clearTimeout(clearTimer);
    },
    true,
  );

  document.addEventListener(
    'click',
    (e) => {
      if (synthetic || !suppressNextClick) return;
      suppressNextClick = false;
      clearTimeout(clearTimer);
      e.preventDefault();
      e.stopImmediatePropagation();
    },
    true,
  );
}
