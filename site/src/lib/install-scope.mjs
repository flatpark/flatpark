// Per-user vs system-wide install. Every Install pill copies the system-wide
// command; the reader can flip it to `--user` in the dialog that follows, and
// that choice is remembered so the next Install click copies it straight away.
export const INSTALL_SCOPE_KEY = 'fp-install-user';

/** The same command with every `flatpak install` made per-user. */
export function userScoped(cmd) {
  return String(cmd ?? '').replaceAll('flatpak install ', 'flatpak --user install ');
}

export function prefersUser() {
  try {
    return localStorage.getItem(INSTALL_SCOPE_KEY) === '1';
  } catch {
    return false;
  }
}

export function setPrefersUser(on) {
  try {
    if (on) localStorage.setItem(INSTALL_SCOPE_KEY, '1');
    else localStorage.removeItem(INSTALL_SCOPE_KEY);
  } catch {}
}
