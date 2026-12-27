// How risky each Flatpak finish-arg is, and which ones a package has to
// declare in policy.dangerous_permissions with a reason. The site colours a
// permission by `level` (warning = red) and shows the declared reason next to
// it; the descriptor audit requires the declaration. One table for both, so
// what the page marks red and what review asks to be argued can't drift apart.
// Dependency-free: the PR gate runs the audit before any `npm ci`.

// Map a single Flatpak finish-arg to a human label + risk level + group.
const NON_PERMISSION_FLAGS = new Set([
  'require-version', 'env', 'extra-languages', 'cwd', 'metadata', 'sdk', 'command', 'runtime', 'version',
]);

// Bus names that serve the host keyring. GNOME Keyring hands any client every
// item in an unlocked collection, other apps' included; KWallet's ACLs go by
// application name, which a sandboxed app picks itself. The Secret portal
// (org.freedesktop.portal.Secret) is the per-app alternative and needs no grant.
const SECRET_SERVICE_NAMES = new Set([
  'org.freedesktop.secrets', 'org.gnome.keyring',
  'org.kde.kwalletd', 'org.kde.kwalletd5', 'org.kde.kwalletd6',
]);

// Home-relative places that hold private keys, saved passwords or login
// sessions. A grant on one of them, or on anything inside it, can read them;
// :ro doesn't help, since reading is the risk. ~/.var/app is other Flatpak
// apps' data (`home` doesn't include it), browser profiles among it.
const SECRET_PATHS = [
  '.ssh', '.gnupg', '.password-store', '.pki', '.netrc', '.git-credentials',
  '.aws', '.kube', '.docker', '.config/gh',
  '.mozilla', '.config/mozilla', '.thunderbird', '.config/thunderbird', '.local/share/pki',
  '.config/google-chrome', '.config/chromium',
  '.config/BraveSoftware', '.config/microsoft-edge', '.config/vivaldi', '.config/opera',
  '.local/share/keyrings', '.local/share/kwalletd',
  '.var/app',
];

function homeRelative(path) {
  const p = path.replace(/\/+$/, '');
  for (const [prefix, to] of [['~/', ''], ['home/', ''], ['xdg-config/', '.config/'], ['xdg-data/', '.local/share/']]) {
    if (p.startsWith(prefix)) return to + p.slice(prefix.length);
  }
  return null;
}

function isSecretPath(path) {
  const rel = homeRelative(path);
  return rel !== null && SECRET_PATHS.some((s) => rel === s || rel.startsWith(s + '/'));
}

export function describePermission(arg) {
  const eq = arg.indexOf('=');
  const flag = (eq === -1 ? arg : arg.slice(0, eq)).replace(/^--/, '');
  const value = eq === -1 ? '' : arg.slice(eq + 1);
  // These are build/metadata directives, not sandbox holes — don't list them.
  if (NON_PERMISSION_FLAGS.has(flag)) return null;
  // `key` is what the site translates (`perm.<key>`, and `perm.<key>.detail`
  // where there is one); `label`/`detail` are the English rendering, kept in the
  // JSON so anything reading it directly still gets prose and so a locale
  // missing the key degrades to English rather than to a raw key. `value` is
  // already emitted, which is what fills the `{value}` placeholder in the
  // open-ended ones.
  const base = (key, label, level, group, detail) => ({
    flag, value, key, label, level, group, detail: detail || '',
  });

  switch (flag) {
    case 'share':
      if (value === 'network') return base('share.network', 'Network access', 'caution', 'Network', 'Can reach the internet and local network');
      if (value === 'ipc') return base('share.ipc', 'Inter-process communication', 'info', 'System', 'Shares the IPC namespace with the host');
      return base('share.other', `Share: ${value}`, 'info', 'System');
    case 'socket': {
      const map = {
        x11: ['socket.x11', 'X11 windowing system', 'caution', 'Display', 'Legacy display protocol; can observe input to other X11 windows'],
        'fallback-x11': ['socket.fallback_x11', 'X11 (fallback)', 'info', 'Display'],
        wayland: ['socket.wayland', 'Wayland display', 'safe', 'Display'],
        pulseaudio: ['socket.pulseaudio', 'Audio (PulseAudio)', 'info', 'Devices'],
        pipewire: ['socket.pipewire', 'Audio/video (PipeWire)', 'info', 'Devices'],
        'session-bus': ['socket.session_bus', 'Full session bus access', 'warning', 'Services'],
        'system-bus': ['socket.system_bus', 'Full system bus access', 'warning', 'Services'],
        // The agents don't hand out the keys, but sign and log in with them.
        'ssh-auth': ['socket.ssh_auth', 'SSH agent', 'caution', 'System', 'Can log in with the keys loaded in your SSH agent'],
        cups: ['socket.cups', 'Printing (CUPS)', 'info', 'System'],
        'gpg-agent': ['socket.gpg_agent', 'GPG agent', 'caution', 'System', 'Can sign and decrypt with your GPG keys through the agent'],
      };
      const m = map[value];
      return m ? base(m[0], m[1], m[2], m[3], m[4]) : base('socket.other', `Socket: ${value}`, 'info', 'System');
    }
    case 'device': {
      const map = {
        dri: ['device.dri', 'GPU acceleration', 'safe', 'Devices'],
        all: ['device.all', 'All devices (incl. cameras, USB)', 'warning', 'Devices'],
        kvm: ['device.kvm', 'Virtualization (KVM)', 'caution', 'Devices'],
        shm: ['device.shm', 'Shared memory', 'info', 'Devices'],
        input: ['device.input', 'Input devices', 'caution', 'Devices'],
        usb: ['device.usb', 'USB devices', 'caution', 'Devices'],
      };
      const m = map[value];
      return m ? base(m[0], m[1], m[2], m[3]) : base('device.other', `Device: ${value}`, 'info', 'Devices');
    }
    case 'filesystem': {
      const v = value.replace(/:(ro|rw|create)$/, '');
      const readOnly = value.endsWith(':ro');
      const map = {
        host: ['filesystem.host', 'All system files', 'warning', 'Filesystem'],
        'host-os': ['filesystem.host_os', 'Host OS files', 'warning', 'Filesystem'],
        'host-etc': ['filesystem.host_etc', 'Host /etc', 'warning', 'Filesystem'],
        'host-root': ['filesystem.root', 'The whole filesystem', 'warning', 'Filesystem'],
        home: ['filesystem.home', 'Home folder', 'caution', 'Filesystem'],
        // A grant on the path, but what it opens is the PipeWire daemon: every
        // camera and other apps' video streams, with no portal asking first.
        'xdg-run/pipewire-0': ['filesystem.pipewire', 'Direct PipeWire access', 'warning', 'Devices',
          'Can open any camera and other apps\' video streams, including screen shares, without asking'],
      };
      const m = map[v];
      // The read-only qualifier is a flag rather than part of the label: the
      // site wraps the translated label with it, since word order differs.
      // :ro doesn't restrict a socket, so the PipeWire grant takes no qualifier.
      if (m && m[0] === 'filesystem.pipewire') return base(m[0], m[1], m[2], m[3], m[4]);
      if (m) return { ...base(m[0], m[1] + (readOnly ? ' (read-only)' : ''), m[2], m[3]), readOnly };
      // The gpg-agent's socket directory is the same grant as --socket=gpg-agent.
      if (v === 'xdg-run/gnupg') {
        return base('socket.gpg_agent', 'GPG agent', 'caution', 'System', 'Can sign and decrypt with your GPG keys through the agent');
      }
      // The rest of the sandbox escapes are red too: the whole filesystem, and
      // write access to Flatpak's override files.
      if (v === '/') return base('filesystem.root', 'The whole filesystem', 'warning', 'Filesystem');
      if (isEscape(arg)) {
        return base('filesystem.flatpak_overrides', `Files: ${value}`, 'warning', 'Filesystem',
          'Can change any app\'s permissions, its own included');
      }
      if (isSecretPath(v)) {
        return base('filesystem.secrets', `Files: ${value}`, 'warning', 'Filesystem', 'Holds private keys, saved passwords or login sessions');
      }
      return base('filesystem.other', `Files: ${value}`, 'caution', 'Filesystem');
    }
    case 'talk-name':
      // Flatpak's own bus name lets the app run `flatpak-spawn --host`, i.e.
      // any command outside the sandbox: a sandbox escape (isEscape), so red.
      // Its sub-names (SystemHelper) aren't, but stay a step above 'info'.
      if (value === 'org.freedesktop.Flatpak') {
        return base('talk_name.flatpak', `Talk to ${value}`, 'warning', 'Services', 'Can run commands on the host via flatpak-spawn');
      }
      if (value.startsWith('org.freedesktop.Flatpak.')) {
        return base('talk_name.flatpak', `Talk to ${value}`, 'caution', 'Services', 'Can run commands on the host via flatpak-spawn');
      }
      if (SECRET_SERVICE_NAMES.has(value)) {
        return base('talk_name.secrets', `Talk to ${value}`, 'warning', 'Services',
          'Can read the host keyring; most keyrings also expose other apps\' saved passwords while unlocked');
      }
      return base('talk_name', `Talk to ${value}`, 'info', 'Services');
    case 'system-talk-name':
      return base('system_talk_name', `System service: ${value}`, 'caution', 'Services');
    case 'own-name':
      return base('own_name', `Owns service ${value}`, 'info', 'Services');
    case 'persist':
      return base('persist', `Persistent storage: ${value}`, 'info', 'Filesystem');
    default:
      return base(value ? 'other.valued' : 'other', value ? `${flag}: ${value}` : flag, 'info', 'System');
  }
}


// Keep optional grants separate from the package's default permissions.
// Clients get the same risk labels as the app page, with the filesystem mode
// explicit for the grants whose labels do not already describe it.
export function overridePermissions(args) {
  return args.map(describePermission).filter((permission) =>
    permission?.level === 'warning' || permission?.level === 'caution',
  ).map((permission) => {
    if (permission.key.startsWith('filesystem.') && permission.key !== 'filesystem.pipewire' &&
        !permission.value.endsWith(':ro')) {
      return { ...permission, writable: true };
    }
    return permission;
  });
}

// Grants that reach outside the sandbox. The audit refuses them unless they
// are declared, and a maintainer reviews the reason.
const ESCAPE = ['--talk-name=org.freedesktop.Flatpak', '--filesystem=host', '--filesystem=/'];
// Write access to flatpak's override files is an escape too: the app can grant
// itself (or any other app) any permission, the Flatpak talk-name included.
// Read-only access (a permission viewer) is not.
const OVERRIDES = [
  '--filesystem=xdg-data/flatpak', '--filesystem=xdg-data/flatpak/overrides',
  '--filesystem=~/.local/share/flatpak', '--filesystem=~/.local/share/flatpak/overrides',
  '--filesystem=/var/lib/flatpak', '--filesystem=/var/lib/flatpak/overrides',
];
// Declared although the site shows it in amber: the whole home folder.
const ALSO_DECLARED = ['--filesystem=home'];

// A --filesystem grant without its :ro / :rw / :create mode, so home:ro and
// host:ro match a declaration of home and host.
export const baseFs = (arg) => String(arg).replace(/^(--filesystem=[^:]+):(ro|rw|create)$/, '$1');

export function isEscape(arg) {
  const base = baseFs(arg);
  return ESCAPE.includes(base) || (OVERRIDES.includes(base) && !String(arg).endsWith(':ro'));
}

// Whether the finish-arg has to be declared in policy.dangerous_permissions:
// everything the site shows in red, the sandbox escapes, and ALSO_DECLARED.
export function needsDeclaration(arg) {
  return describePermission(arg)?.level === 'warning' || isEscape(arg) || ALSO_DECLARED.includes(baseFs(arg));
}
