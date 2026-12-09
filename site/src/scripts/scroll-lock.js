// Ref-counted background scroll lock for modals & fullscreen lightboxes.
// Safe with nested/overlapping sheets and Astro View Transition aborts.
let lockCount = 0;
let savedHtmlOverflow = '';
let savedBodyOverflow = '';

export function acquireScrollLock() {
  let released = false;
  if (lockCount === 0) {
    savedHtmlOverflow = document.documentElement.style.overflow;
    savedBodyOverflow = document.body.style.overflow;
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
      document.body.style.overflow = savedBodyOverflow;
    }
  };
}
