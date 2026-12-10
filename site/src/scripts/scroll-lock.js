// Ref-counted background scroll lock for modals & fullscreen lightboxes.
// Safe with nested/overlapping sheets and Astro View Transition aborts.
// Locks only <html> (never <body>): setting overflow:hidden on <body> turns it
// into a scroll container when <html> is also hidden, detaching the sticky
// topbar back to y=0 so it vanishes while scrolled down.
let lockCount = 0;
let savedHtmlOverflow = '';
let savedHtmlOverscroll = '';
let savedHtmlPaddingRight = '';

export function acquireScrollLock() {
  let released = false;
  if (lockCount === 0) {
    const gap = Math.max(0, window.innerWidth - document.documentElement.clientWidth);
    savedHtmlOverflow = document.documentElement.style.overflow;
    savedHtmlOverscroll = document.documentElement.style.overscrollBehavior;
    savedHtmlPaddingRight = document.documentElement.style.paddingRight;
    if (gap > 0) document.documentElement.style.paddingRight = `${gap}px`;
    document.documentElement.style.overflow = 'hidden';
    document.documentElement.style.overscrollBehavior = 'none';
  }
  lockCount += 1;

  return function release() {
    if (released) return;
    released = true;
    lockCount = Math.max(0, lockCount - 1);
    if (lockCount === 0) {
      document.documentElement.style.overflow = savedHtmlOverflow;
      document.documentElement.style.overscrollBehavior = savedHtmlOverscroll;
      document.documentElement.style.paddingRight = savedHtmlPaddingRight;
    }
  };
}
