// The app page's optional overrides as `flatpak override` commands: the one
// that turns an entry on and the one that restores the default. Shared by the
// server render (AppNotes.astro) and the script that rebuilds them as the user
// types a folder or an extension name, so both say the same thing.

import { SDK_EXT_ENV } from '../../../scripts/lib/component-overrides.mjs';

// A grant taken away: --nofilesystem, --nodevice, --nosocket, --unshare,
// --no-talk-name, --unset-env and the rest.
const NEGATING = /^--(?:no|unshare|unset-env|disallow|system-no-)/;
export const isNegating = (arg) => NEGATING.test(arg);

/** narrow (takes a default grant away), enable (grants more) or tool (a shared component's). */
export function overrideKind(entry) {
  if (entry.source) return 'tool';
  return (entry.args ?? []).some(isNegating) ? 'narrow' : 'enable';
}

const OPPOSITE = {
  share: 'unshare', unshare: 'share',
  socket: 'nosocket', nosocket: 'socket',
  device: 'nodevice', nodevice: 'device',
  allow: 'disallow', disallow: 'allow',
  'talk-name': 'no-talk-name', 'no-talk-name': 'talk-name',
  'system-talk-name': 'system-no-talk-name', 'system-no-talk-name': 'system-talk-name',
  nofilesystem: 'filesystem',
};

export function invert(arg) {
  const m = /^--([a-z-]+)=(.*)$/.exec(arg);
  if (!m) return arg;
  const [, flag, value] = m;
  if (flag === 'filesystem') return `--nofilesystem=${value.replace(/:(?:ro|rw|create)$/, '')}`;
  if (flag === 'env') return `--unset-env=${value.slice(0, value.indexOf('='))}`;
  return OPPOSITE[flag] ? `--${OPPOSITE[flag]}=${value}` : arg;
}

/** The entry's args with what the user typed for its input. */
export function entryArgs(entry, value = '', placeholder = '') {
  const args = [...(entry.args ?? [])];
  const typed = String(value).trim();
  if (entry.input === 'folders') {
    const folders = typed ? typed.split(/[\s,]+/).filter(Boolean) : [placeholder];
    return [...args, ...folders.map((folder) => `--filesystem=${folder}`)];
  }
  if (entry.input === 'sdk-extensions') return [...args, `--env=${SDK_EXT_ENV}=${typed || placeholder}`];
  return args;
}

// Restoring the default undoes what the entry took away or granted. An entry
// that narrows only gives back what it took (--nofilesystem=home becomes
// --filesystem=home): the folders it kept are inside that grant, and denying
// them now would hide them from an app that had them by default.
// A variable the package itself sets goes back to the package's value
// (`restoreEnv`, from its finish-args): --unset-env would remove it outright.
export function undoArgs(args, restoreEnv = {}) {
  const back = (arg) => {
    const name = /^--env=([A-Za-z_][A-Za-z0-9_]*)=/.exec(arg)?.[1];
    return name && Object.hasOwn(restoreEnv, name) ? `--env=${name}=${restoreEnv[name]}` : invert(arg);
  };
  return args.some(isNegating) ? args.filter(isNegating).map(back) : args.map(back);
}

const SAFE = /^[-\w./:=@,+~*]+$/;
export const shellArg = (arg) => (SAFE.test(arg) ? arg : `'${arg.replaceAll("'", "'\\''")}'`);

export function overrideCommand(args, appId, { wrap = false } = {}) {
  return ['flatpak override --user', ...args.map(shellArg), appId].join(wrap ? ' \\\n  ' : ' ');
}

/**
 * The default grants a narrowing entry takes away, as `<flag>=<value>` keys
 * that match a permission's `flag` and `value` (mode stripped): the
 * permissions row links them to the entry.
 */
export function narrowedKeys(entry) {
  return (entry.args ?? []).filter(isNegating).map((arg) => {
    const granted = invert(arg);
    const m = /^--([a-z-]+)=(.*)$/.exec(granted);
    return m ? `${m[1]}=${m[2]}` : '';
  }).filter(Boolean);
}

export const permissionKey = (permission) =>
  `${permission.flag}=${String(permission.value ?? '').replace(/:(?:ro|rw|create)$/, '')}`;
