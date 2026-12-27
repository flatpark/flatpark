// Instant-press helper scoped strictly to tabs and toggles:
// - Desktop mouse left-button triggers eligible tabs, filter pills, disclosure
//   summaries, and dropdown/theme toggles immediately on `pointerdown`.
// - Links (`<a>`) and standard action buttons keep native `click` so standard
//   mouse habits (press-and-drag-away to cancel, dragging links to the tab bar
//   or bookmarks) stay 100% intact.
// - Touch pointers & keyboard Enter/Space keep native `click` so mobile
//   scrolling, swiping, and accessibility stay untouched.

const ELIGIBLE_SEL = [
  'button:not(:disabled)[role="tab"]',
  'button:not(:disabled)[role="radio"]',
  'button:not(:disabled)[aria-expanded]',
  'button:not(:disabled)[aria-pressed]',
  'button:not(:disabled)[data-theme-toggle]',
  'button:not(:disabled)[data-section-filter]',
  'button:not(:disabled)[data-sub-filter]',
  'summary',
].join(', ');

// Skip drag/swipe surfaces and form inputs so drag gestures and text selection
// stay native.
const SKIP_ANCESTOR_SEL =
  'a[href], [data-fcarousel], [data-shot-viewport], [data-swipe], input, textarea, select, label';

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
      if (target instanceof HTMLAnchorElement) return;
      if (target.closest(SKIP_ANCESTOR_SEL)) return;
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
