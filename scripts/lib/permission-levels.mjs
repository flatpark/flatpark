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

// Equivalent paths for the additional permission checks. A parent directory
// also exposes the sensitive path inside it; sibling names do not.
function permissionPath(path) {
  const p = path.replace(/\/+$/, '').replace(/^\/var\/run(?=\/|$)/, '/run');
  const aliases = [
    ['~', 'home'], ['xdg-config', 'home/.config'],
    ['xdg-data', 'home/.local/share'], ['xdg-cache', 'home/.cache'],
  ];
  for (const [from, to] of aliases) {
    if (p === from || p.startsWith(from + '/')) return to + p.slice(from.length);
  }
  return p.replace(/^\/run\/user\/\d+(?=\/|$)/, 'xdg-run');
}

function coversPath(path, target) {
  return path === target || path.startsWith(target + '/') || target.startsWith(path + '/');
}

// A Flatpak D-Bus wildcard grants the base name and its subnames.
// Owning a name also permits talking to it.
function coversName(value, name) {
  return value === name || (value.endsWith('.*') &&
    (name === value.slice(0, -2) || name.startsWith(value.slice(0, -1))));
}

const HOST_SOCKET_PATHS = [
  '/run/docker.sock', 'xdg-run/docker.sock', '/run/podman', 'xdg-run/podman',
  '/run/libvirt', 'xdg-run/libvirt',
];
const HOST_CODE_PATHS = [
  'home/.config/autostart', 'home/.config/systemd/user',
  'home/.local/share/gnome-shell/extensions', 'home/.local/share/gnome-shell/extension-updates',
  'home/.config/gtk-3.0', 'home/.config/gtk-4.0', 'home/.config/pkcs11',
  'home/.config/libreoffice', 'home/.local/share/tuna/extensions',
  'home/.local/share/applications',
  'home/.local/share/SculptForge/SculptForge/blender',
];
const EXTRA_SECRET_PATHS = ['home/.local/share/sequoia/keystore'];

// ~/snap/<app>/<revision|common|current>/ is a Snap app's home. The whole of
// it is that app's data, browser profiles included, so a grant on it (or on
// ~/snap) is red; a path inside it is judged like the same path in the real
// home, so a Steam library under ~/snap/steam isn't taken for a keystore.
function isSnapSecret(path) {
  const m = path.match(/^home\/snap(?:\/[^/]+(?:\/[^/]+(?:\/(.+))?)?)?$/);
  return !!m && (!m[1] || SECRET_PATHS.some((s) => coversPath(m[1], s)));
}
const HOST_CODE_NAMES = [
  'org.freedesktop.systemd1', 'org.kde.KWin', 'org.gnome.Shell',
  'org.gnome.Shell.Extensions', 'org.tuna.Shell.Extensions', 'ca.desrt.dconf',
];
const HOST_MANAGEMENT_NAMES = [
  'org.freedesktop.systemd1', 'org.freedesktop.PackageKit', 'org.rpm.dnf.v0',
  'org.projectatomic.rpmostree1', 'org.freedesktop.Flatpak.SystemHelper',
];
const PERMISSION_STORE = 'org.freedesktop.impl.portal.PermissionStore';
const ACCOUNT_NAMES = ['org.gnome.OnlineAccounts'];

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
        'session-bus': ['socket.session_bus', 'Full session bus access', 'warning', 'Services', 'Can reach any session service, including services that run host commands outside the sandbox'],
        'system-bus': ['socket.system_bus', 'Full system bus access', 'warning', 'Services', 'Can request privileged host operations, subject to system service authorization'],
        // The agents don't hand out the keys, but sign and log in with them.
        'ssh-auth': ['socket.ssh_auth', 'SSH agent', 'caution', 'System', 'Can log in with the keys loaded in your SSH agent'],
        pcsc: ['socket.pcsc', 'Smart card access', 'caution', 'Devices', 'Can use host smart cards, subject to token authorization'],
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
        input: ['device.input', 'Input devices', 'caution', 'Devices', 'Can read raw keyboard and other input events'],
        usb: ['device.usb', 'USB devices', 'caution', 'Devices'],
      };
      const m = map[value];
      return m ? base(m[0], m[1], m[2], m[3], m[4]) : base('device.other', `Device: ${value}`, 'info', 'Devices');
    }
    case 'filesystem': {
      const v = value.replace(/:(ro|rw|create)$/, '');
      const readOnly = value.endsWith(':ro');
      const path = permissionPath(v);
      const map = {
        host: ['filesystem.host', 'All system files', 'warning', 'Filesystem'],
        'host-os': ['filesystem.host_os', 'Host OS files', 'warning', 'Filesystem'],
        'host-etc': ['filesystem.host_etc', 'Host /etc', 'warning', 'Filesystem'],
        'host-root': ['filesystem.root', 'The whole filesystem', 'warning', 'Filesystem'],
        home: ['filesystem.home', 'Home folder', 'caution', 'Filesystem'],
        'home/.config': ['filesystem.xdg_config', 'Host configuration folder', 'caution', 'Filesystem', 'May access other apps\' settings and credentials; writable access can change host configuration, including startup files'],
        'home/.local/share': ['filesystem.xdg_data', 'Host data folder', 'caution', 'Filesystem', 'May access other apps\' data; writable access can change files loaded by host applications'],
        // A grant on the path, but what it opens is the PipeWire daemon: every
        // camera and other apps' video streams, with no portal asking first.
        'xdg-run/pipewire-0': ['filesystem.pipewire', 'Direct PipeWire access', 'warning', 'Devices',
          'Can open any camera and other apps\' video streams, including screen shares, without asking'],
      };
      const m = map[v] || map[path];
      // The read-only qualifier is a flag rather than part of the label: the
      // site wraps the translated label with it, since word order differs.
      // :ro doesn't restrict a socket, so the PipeWire grant takes no qualifier.
      if (m && m[0] === 'filesystem.pipewire') return base(m[0], m[1], m[2], m[3], m[4]);
      if (m) return { ...base(m[0], m[1] + (readOnly ? ' (read-only)' : ''), m[2], m[3], m[4]), readOnly };
      // The gpg-agent's socket directory is the same grant as --socket=gpg-agent.
      if (v === 'xdg-run/gnupg') {
        return base('socket.gpg_agent', 'GPG agent', 'caution', 'System', 'Can sign and decrypt with your GPG keys through the agent');
      }
      // The rest of the sandbox escapes are red too: the whole filesystem, and
      // write access to Flatpak's override files.
      if (v === '/') return base('filesystem.root', 'The whole filesystem', 'warning', 'Filesystem');
      if (isEscape(arg)) {
        return base('filesystem.flatpak_overrides', `Files: ${value}`, 'warning', 'Filesystem',
          'Can change any app\'s permissions, including granting itself the ability to run host commands outside the sandbox');
      }
      if (isSecretPath(v)) {
        return base('filesystem.secrets', `Files: ${value}`, 'warning', 'Filesystem', 'Holds private keys, saved passwords or login sessions');
      }
      const covers = (paths) => paths.some((target) => coversPath(path, target));
      const inside = (target) => path === target || path.startsWith(target + '/');
      // A read-only bind of a socket still permits connecting to it.
      if (covers(HOST_SOCKET_PATHS)) {
        return base('filesystem.container_service', `Container or virtualization service: ${value}`, 'warning', 'Services',
          'Can indirectly execute code outside the sandbox with the service\'s privileges, like running host commands; unrestricted access to a root-run service can be root-equivalent');
      }
      if (!readOnly && inside('home/.local/share/applications')) {
        return base('filesystem.launchers', `Desktop launchers: ${value}`, 'warning', 'Filesystem',
          'Can change host application launchers so that they execute other commands outside the sandbox when opened');
      }
      if (!readOnly && covers(HOST_CODE_PATHS)) {
        return base('filesystem.host_code', `Host startup or module files: ${value}`, 'warning', 'Filesystem',
          'Can indirectly execute host code by writing files that host applications or services load, including persistent startup code');
      }
      if (covers(EXTRA_SECRET_PATHS) || covers(SECRET_PATHS.map((s) => 'home/' + s)) || isSnapSecret(path)) {
        return base('filesystem.secrets', `Files: ${value}`, 'warning', 'Filesystem', 'Holds private keys, saved passwords or login sessions');
      }
      if (inside('xdg-run/p11-kit')) {
        return base('filesystem.pkcs11', `Cryptographic tokens: ${value}`, 'caution', 'Devices',
          'Can use host cryptographic tokens, subject to token authorization');
      }
      if (inside('xdg-run/gvfs') || inside('xdg-run/gvfsd')) {
        return base('filesystem.gvfs', `Host GVfs access: ${value}`, 'caution', 'Filesystem',
          'May access mounted devices, network shares and remote storage');
      }
      if (coversPath(path, 'xdg-run/dconf')) {
        return base('filesystem.dconf', `Host settings: ${value}`, 'warning', 'Filesystem',
          'Together with the dconf service, can change host configuration that may cause host commands or extensions to run');
      }
      if (coversPath(path, '/run/snapd.socket')) {
        return base('filesystem.snapd', `Snap management: ${value}`, 'warning', 'Services',
          'May install or manage software that runs outside this sandbox, subject to host authorization');
      }
      if (['home/.local/share/evolution', 'home/.cache/evolution', 'home/.config/evolution'].some(inside)) {
        return base('filesystem.evolution', `Mail data: ${value}`, 'caution', 'Filesystem',
          'May access host mail, account data and configuration');
      }
      if (inside('home/.omp/agent/sessions')) {
        return base('filesystem.agent_sessions', `Agent sessions: ${value}`, 'caution', 'Filesystem',
          'May read host agent conversations, source code and tool output, including sensitive data');
      }
      if (inside('/tmp') || inside('/var/tmp')) {
        return base('filesystem.temporary', `Host temporary files: ${value}`, 'caution', 'Filesystem',
          'May expose temporary files from other host applications');
      }
      if (inside('/run/log/journal') || inside('/var/log/journal')) {
        return base('filesystem.journal', `Host logs: ${value}`, 'caution', 'Filesystem',
          'May read host system and application logs, subject to file permissions');
      }
      return base('filesystem.other', `Files: ${value}`, 'caution', 'Filesystem');
    }
    case 'talk-name':
      // The Flatpak bus name, including a wildcard covering it, enables
      // flatpak-spawn --host. Its individual subnames do not grant that API.
      if (coversName(value, 'org.freedesktop.Flatpak')) {
        return base('talk_name.flatpak', `Talk to ${value}`, 'warning', 'Services', 'Can run commands on the host via flatpak-spawn');
      }
      if (value.startsWith('org.freedesktop.Flatpak.')) {
        return base('talk_name.flatpak_subservice', `Talk to ${value}`, 'caution', 'Services', 'May communicate with a Flatpak subservice on the session bus, if available');
      }
      if (SECRET_SERVICE_NAMES.has(value)) {
        return base('talk_name.secrets', `Talk to ${value}`, 'warning', 'Services',
          'Can read the host keyring; most keyrings also expose other apps\' saved passwords while unlocked');
      }
      if ([...SECRET_SERVICE_NAMES].some((name) => coversName(value, name))) {
        return base('talk_name.secrets', `Talk to ${value}`, 'warning', 'Services',
          'Can read the host keyring; most keyrings also expose other apps\' saved passwords while unlocked');
      }
      if (coversName(value, PERMISSION_STORE)) {
        return base('talk_name.permission_store', `Portal permission store: ${value}`, 'warning', 'Services',
          'Can change stored portal permissions for apps, potentially changing access to sensitive resources');
      }
      if (coversName(value, 'ca.desrt.dconf')) {
        return base('talk_name.dconf', `Host settings service: ${value}`, 'warning', 'Services',
          'Can change host desktop settings that may cause commands or extensions to run outside the sandbox');
      }
      if (HOST_CODE_NAMES.some((name) => coversName(value, name))) {
        return base('talk_name.host_code', `Host service: ${value}`, 'warning', 'Services',
          'May cause a host service to run scripts or commands outside the sandbox, equivalent to running host commands where the service permits it');
      }
      if (ACCOUNT_NAMES.some((name) => coversName(value, name))) {
        return base('talk_name.accounts', `Online accounts: ${value}`, 'warning', 'Services',
          'May access credentials and access tokens for host online accounts');
      }
      if (['org.gnome.Mutter.RemoteDesktop', 'org.gnome.Shell.Screencast', 'org.kde.KWin.ScreenShot2'].some((name) => coversName(value, name))) {
        return base('talk_name.capture', `Screen capture or remote desktop: ${value}`, 'caution', 'Services',
          'May capture the screen or send remote input, subject to desktop authorization');
      }
      if (value.startsWith('org.gtk.vfs.') || coversName(value, 'org.gtk.vfs.Daemon')) {
        return base('talk_name.gvfs', `Host GVfs service: ${value}`, 'caution', 'Services',
          'May access mounted devices, network shares and remote storage');
      }
      if (coversName(value, 'com.microsoft.identity.broker1')) {
        return base('talk_name.identity_broker', `Microsoft identity broker: ${value}`, 'caution', 'Services',
          'May request access tokens for host accounts, subject to broker authorization');
      }
      if (value.startsWith('org.gnome.evolution.dataserver.') || coversName(value, 'org.gnome.evolution.dataserver.Sources5')) {
        return base('talk_name.evolution', `Host address book and calendar: ${value}`, 'caution', 'Services',
          'May access host contacts, calendars and related data');
      }
      if (coversName(value, 'org.bluez.obex')) {
        return base('talk_name.bluetooth_transfer', `Bluetooth transfers: ${value}`, 'caution', 'Services',
          'Can initiate file transfers to connected Bluetooth devices, subject to device authorization');
      }
      if (coversName(value, 'org.pipewire.Telephony')) {
        return base('talk_name.telephony', `Telephony: ${value}`, 'caution', 'Services',
          'Can request call control on connected devices, including dialing or ending calls');
      }
      if (['org.kde.kdeconnect', 'org.gnome.Shell.Extensions.GSConnect'].some((name) => coversName(value, name))) {
        return base('talk_name.device_control', `Connected device control: ${value}`, 'caution', 'Services',
          'May send files or control paired devices, depending on enabled features and device authorization');
      }
      if (['org.gnome.SessionManager', 'org.kde.Shutdown', 'org.freedesktop.PowerManagement'].some((name) => coversName(value, name))) {
        return base('talk_name.session_control', `Session or power control: ${value}`, 'caution', 'Services',
          'May request logout, shutdown, suspend or inhibit normal session operations, depending on the service and host authorization');
      }
      if (coversName(value, 'org.gnome.Epiphany.WebAppProvider')) {
        return base('talk_name.webapp_provider', `Host web app management: ${value}`, 'caution', 'Services',
          'May install or remove web apps managed by the host browser');
      }
      return base('talk_name', `Talk to ${value}`, 'info', 'Services');
    case 'system-talk-name': {
      if (HOST_MANAGEMENT_NAMES.some((name) => coversName(value, name))) {
        return base('system_talk_name.host_code', `Host management service: ${value}`, 'warning', 'Services',
          'May indirectly execute code outside the sandbox through system services or software installation, subject to host authorization');
      }
      const management = [
        ['org.freedesktop.NetworkManager', 'network', 'Network management', 'Can request changes to host network connections'],
        ['org.freedesktop.ModemManager1', 'modem', 'Modem management', 'Can request access to and control of host modems'],
        ['org.freedesktop.UDisks2', 'disk', 'Disk management', 'Can request storage and mount operations'],
      ];
      const m = management.find(([name]) => coversName(value, name));
      if (m) {
        return base(`system_talk_name.${m[1]}`, `${m[2]}: ${value}`, 'caution', 'Services',
          m[3] + ', subject to host authorization');
      }
      return base('system_talk_name', `System service: ${value}`, 'caution', 'Services');
    }
    case 'own-name':
      if ([...SECRET_SERVICE_NAMES, ...HOST_CODE_NAMES, ...ACCOUNT_NAMES, 'org.freedesktop.Flatpak', PERMISSION_STORE].some((name) => coversName(value, name))) {
        return base('own_name.sensitive', `Owns sensitive service: ${value}`, 'warning', 'Services',
          'Can own and talk to sensitive host services, including those covered by a wildcard; depending on the service, may access credentials or indirectly execute host code');
      }
      return base('own_name', `Owns service ${value}`, 'info', 'Services');
    case 'allow':
      if (value === 'bluetooth') {
        return base('allow.bluetooth', 'Bluetooth access', 'caution', 'Devices',
          'Can open Bluetooth sockets and communicate with nearby devices, subject to host and device authorization');
      }
      if (value === 'devel') {
        return base('allow.devel', 'Relaxed syscall filtering', 'caution', 'System',
          'Allows additional debugging-related system calls');
      }
      return base(value ? 'other.valued' : 'other', value ? `${flag}: ${value}` : flag, 'info', 'System');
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
const ESCAPE = ['--filesystem=host', '--filesystem=/'];
// Write access to flatpak's override files is an escape too: the app can grant
// itself (or any other app) any permission, the Flatpak talk-name included.
// Read-only access (a permission viewer) is not.
const FLATPAK_DIRS = ['home/.local/share/flatpak', '/var/lib/flatpak'];
// Broad filesystem grants that are amber but still require a declaration.
const ALSO_DECLARED = ['--filesystem=home'];
const WRITE_DECLARED = ['--filesystem=xdg-config', '--filesystem=xdg-data'];

// A --filesystem grant without its :ro / :rw / :create mode, so home:ro and
// host:ro match a declaration of home and host.
export function baseFs(arg) {
  const base = String(arg).replace(/^(--filesystem=[^:]+):(ro|rw|create)$/, '$1');
  if (!base.startsWith('--filesystem=')) return base;
  const path = permissionPath(base.slice('--filesystem='.length));
  const broad = { home: 'home', 'home/.config': 'xdg-config', 'home/.local/share': 'xdg-data' };
  return broad[path] ? '--filesystem=' + broad[path] : base;
}

export function isEscape(arg) {
  const base = baseFs(arg);
  if (ESCAPE.includes(base)) return true;
  if (base.startsWith('--talk-name=')) return coversName(base.slice('--talk-name='.length), 'org.freedesktop.Flatpak');
  if (!base.startsWith('--filesystem=') || String(arg).endsWith(':ro')) return false;
  const path = permissionPath(base.slice('--filesystem='.length));
  return FLATPAK_DIRS.some((dir) =>
    path === dir || path === dir + '/overrides' || path.startsWith(dir + '/overrides/'));
}

// Whether the finish-arg has to be declared in policy.dangerous_permissions:
// everything the site shows in red, the sandbox escapes, and ALSO_DECLARED.
export function needsDeclaration(arg) {
  const base = baseFs(arg);
  return describePermission(arg)?.level === 'warning' || isEscape(arg) || ALSO_DECLARED.includes(base) ||
    (WRITE_DECLARED.includes(base) && !String(arg).endsWith(':ro'));
}
