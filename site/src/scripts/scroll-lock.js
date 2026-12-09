// Ref-counted background scroll lock for modals & fullscreen lightboxes.
// Safe with nested/overlapping sheets and Astro View Transition aborts.
let lockCount = 0;
let savedHtmlOverflow = '';
let savedBodyOverflow = '';
let savedHtmlPaddingRight = '';

export function acquireScrollLock() {
  let released = false;
  if (lockCount === 0) {
    const gap = Math.max(0, window.innerWidth - document.documentElement.clientWidth);
    savedHtmlOverflow = document.documentElement.style.overflow;
    savedBodyOverflow = document.body.style.overflow;
    savedHtmlPaddingRight = document.documentElement.style.paddingRight;
    if (gap > 0) document.documentElement.style.paddingRight = `${gap}px`;
    document.documentElement.style.overflow = 'hidden';
    document.body.style.overflow = 'hidden';
  }
  lockCount += 1;

  return function release() {
    if (released) return;
    released = true;
    lockCount = Math.max(0, lockCount - 1);
    if (lockCount === 0) {
      document.documentElement.style.overflow = savedHtmlOverflow;
      document.documentElement.style.paddingRight = savedHtmlPaddingRight;
      document.body.style.overflow = savedBodyOverflow;
    }
  };
}
