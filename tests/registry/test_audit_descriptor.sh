#!/usr/bin/env bash
# Tests for scripts/audit-descriptor.mjs — the review-bar guardrails.
set -u
. "$(dirname "${BASH_SOURCE[0]}")/../lib/setup.sh"
AUDIT="node $ROOT/scripts/audit-descriptor.mjs"
F="$ROOT/tests/fixtures/audit"

# G1: a fully-pinned descriptor passes (exit 0)
$AUDIT "$F/good/flatpark.yml" >/dev/null 2>&1
assert_eq "$?" "0"

# G1: extra-data without sha256 hard-fails (exit 1, FAIL line)
out="$($AUDIT "$F/bad-unpinned/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF "FAIL:" || { echo "FAIL: expected FAIL line for unpinned"; exit 1; }

# G2(a): escape permission hard-fails and names the perm
out="$($AUDIT "$F/bad-escape/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF "filesystem=host" || { echo "FAIL: escape perm not reported"; exit 1; }

# G2(a): writable flatpak overrides are an escape (the app can grant itself
# anything); read-only ones are not; declaring downgrades it to a warning.
ov="$(mktemp -d)"
cp "$F/good/flatpark.yml" "$F/good/manifest.yml" "$F/good/com.example.App.svg" "$ov/"
sed -i 's|^  - --socket=wayland|&\n  - --filesystem=xdg-data/flatpak/overrides:create|' "$ov/manifest.yml"
out="$($AUDIT "$ov/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF "sandbox-escape permission: --filesystem=xdg-data/flatpak/overrides:create" || { echo "FAIL: writable overrides not reported"; exit 1; }
sed -i 's|  dangerous_permissions: \[\]|  dangerous_permissions:\n    - permission: --filesystem=xdg-data/flatpak/overrides\n      reason: Edits other apps'"'"' permissions.|' "$ov/flatpark.yml"
$AUDIT "$ov/flatpark.yml" >/dev/null 2>&1
assert_eq "$?" "0"
sed -i 's|overrides:create|overrides:ro|' "$ov/manifest.yml"
sed -i '/^  dangerous_permissions:/,$d' "$ov/flatpark.yml"; echo '  dangerous_permissions: []' >> "$ov/flatpark.yml"
out="$($AUDIT "$ov/flatpark.yml" 2>&1)"; rc=$?
rm -rf "$ov"
assert_eq "$rc" "0"
printf '%s' "$out" | grep -qF "sandbox-escape" && { echo "FAIL: read-only overrides reported as escape"; exit 1; }

# update.command must be a simple relative script path
out="$($AUDIT "$F/bad-updatecmd/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qiF "update.command" || { echo "FAIL: update.command not reported"; exit 1; }

# update.review needs a reason; update.major_review is true or false.
rv="$(mktemp -d)"
cp "$F/good/flatpark.yml" "$F/good/manifest.yml" "$F/good/com.example.App.svg" "$rv/"
sed -i 's|^  command: ./resolve-update.sh|&\n  review: "bundles Debian libraries"\n  major_review: false|' "$rv/flatpark.yml"
$AUDIT "$rv/flatpark.yml" >/dev/null 2>&1
assert_eq "$?" "0"
sed -i 's|^  review: .*|  review: ""|; s|^  major_review: .*|  major_review: no|' "$rv/flatpark.yml"
out="$($AUDIT "$rv/flatpark.yml" 2>&1)"; rc=$?
rm -rf "$rv"
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF "update.review needs the reason" || { echo "FAIL: empty update.review not reported: $out"; exit 1; }
printf '%s' "$out" | grep -qF "update.major_review must be true or false" || { echo "FAIL: bad update.major_review not reported: $out"; exit 1; }

# Catalog icon: the site only picks up <id>.svg|png, so a differently named
# icon file is a hard fail (it would ship a card with initials instead).
noicon="$(mktemp -d)"
cp "$F/good/flatpark.yml" "$F/good/manifest.yml" "$noicon/"
cp "$F/good/com.example.App.svg" "$noicon/lion.svg"
out="$($AUDIT "$noicon/flatpark.yml" 2>&1)"; rc=$?
rm -rf "$noicon"
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF "catalog icon" || { echo "FAIL: missing icon not reported"; exit 1; }

# catalog.subcategories: slugs from SUBSECTIONS only, each once; none on an
# extension; all of them in another section than the category is a warning.
sc="$(mktemp -d)"
cp "$F/good/flatpark.yml" "$F/good/manifest.yml" "$F/good/com.example.App.svg" "$sc/"
printf 'catalog:\n  category: Development\n  subcategories: [databases, coding-agents]\n' >> "$sc/flatpark.yml"
out="$($AUDIT "$sc/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "0"
printf '%s' "$out" | grep -qF "subcategories" && { echo "FAIL: valid subcategories reported: $out"; exit 1; }
sed -i 's|\[databases, coding-agents\]|[databases, database, databases]|' "$sc/flatpark.yml"
out="$($AUDIT "$sc/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF "catalog.subcategories database not in the list" || { echo "FAIL: unknown subcategory not reported"; exit 1; }
printf '%s' "$out" | grep -qF "lists databases more than once" || { echo "FAIL: duplicate subcategory not reported"; exit 1; }
sed -i 's|\[databases, database, databases\]|[terminals]|' "$sc/flatpark.yml"
out="$($AUDIT "$sc/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "0"
printf '%s' "$out" | grep -qF "WARN: every catalog.subcategories entry belongs to another section" || { echo "FAIL: off-section subcategories not warned"; exit 1; }
sed -i 's|\[terminals\]|[api-clients]|' "$sc/flatpark.yml"
# The .desktop's Categories= hints at the subcategory, and goes quiet once one
# it points at is listed.
printf '[Desktop Entry]\nType=Application\nName=Example\nExec=example\nCategories=Development;Database;\n' > "$sc/com.example.App.desktop"
out="$($AUDIT "$sc/flatpark.yml" 2>&1)"
printf '%s' "$out" | grep -qF "com.example.App.desktop has Categories=Database: catalog.subcategories probably wants databases" || { echo "FAIL: Database hint missing: $out"; exit 1; }
sed -i 's|\[api-clients\]|[api-clients, databases]|' "$sc/flatpark.yml"
out="$($AUDIT "$sc/flatpark.yml" 2>&1)"
printf '%s' "$out" | grep -qF "probably wants" && { echo "FAIL: Database hint despite databases: $out"; exit 1; }
rm "$sc/com.example.App.desktop"
sed -i 's|^  manifest: manifest.yml|&\n  extends: com.example.Parent|' "$sc/flatpark.yml"
out="$($AUDIT "$sc/flatpark.yml" 2>&1)"
rm -rf "$sc"
printf '%s' "$out" | grep -qF "catalog.subcategories on an extension" || { echo "FAIL: extension subcategories not reported"; exit 1; }

# G3: runtime npm install warns but does NOT fail (exit 0, WARN line)
out="$($AUDIT "$F/warn-runtimefetch/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "0"
printf '%s' "$out" | grep -qF "WARN:" || { echo "FAIL: expected WARN line for runtime fetch"; exit 1; }

# G6: packaging transparency. An LD_PRELOAD in a wrapper must be declared as
# injected-code; an open-source app may not declare it at all; kinds are a
# closed set.
pk="$(mktemp -d)"
cp "$F/good/flatpark.yml" "$F/good/manifest.yml" "$F/good/com.example.App.svg" "$pk/"
printf '#!/bin/sh\nexport LD_PRELOAD=/app/lib/shim.so\nexec /app/extra/app "$@"\n' > "$pk/app-wrapper"
out="$($AUDIT "$pk/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF '"injected-code"' || { echo "FAIL: undeclared LD_PRELOAD not reported"; exit 1; }
printf 'catalog:\n  source_public: true # https://example.org/LICENSE\npackaging:\n  - kind: injected-code\n    detail: Reports a fixed PID to the tray code.\n' >> "$pk/flatpark.yml"
$AUDIT "$pk/flatpark.yml" >/dev/null 2>&1
assert_eq "$?" "0"
sed -i 's|source_public: true # https://example.org/LICENSE|source_public: false|' "$pk/flatpark.yml"
out="$($AUDIT "$pk/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF "catalog.source_public must be true" || { echo "FAIL: source_public: false not rejected"; exit 1; }
sed -i 's|source_public: false|source_public: true # upstream licence|' "$pk/flatpark.yml"
out="$($AUDIT "$pk/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF "needs a comment linking the evidence" || { echo "FAIL: source_public without evidence not rejected"; exit 1; }
sed -i 's|source_public: true # upstream licence|source_public: true # https://example.org/LICENSE|' "$pk/flatpark.yml"
sed -i 's/proprietary: true/proprietary: false/' "$pk/flatpark.yml"
out="$($AUDIT "$pk/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF "not allowed for an open-source app" || { echo "FAIL: OSS injected-code not rejected"; exit 1; }
sed -i 's/proprietary: false/proprietary: true/; s/kind: injected-code/kind: magic/' "$pk/flatpark.yml"
out="$($AUDIT "$pk/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF 'unknown kind "magic"' || { echo "FAIL: unknown packaging kind not reported"; exit 1; }
rm -rf "$pk"

# G2(b): the PipeWire socket fails until declared, with or without :ro
pw="$(mktemp -d)"
cp "$F/good/flatpark.yml" "$F/good/manifest.yml" "$F/good/com.example.App.svg" "$pw/"
sed -i 's|  - --socket=wayland|  - --socket=wayland\n  - --filesystem=xdg-run/pipewire-0:ro|' "$pw/manifest.yml"
out="$($AUDIT "$pw/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF "xdg-run/pipewire-0:ro not declared" || { echo "FAIL: undeclared PipeWire socket not reported"; exit 1; }
sed -i 's|  dangerous_permissions: \[\]|  dangerous_permissions:\n    - permission: --filesystem=xdg-run/pipewire-0\n      reason: Records the screen.|' "$pw/flatpark.yml"
out="$($AUDIT "$pw/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "0"
printf '%s' "$out" | grep -qF "pipewire-0" && { echo "FAIL: declared PipeWire socket still reported"; exit 1; }
rm -rf "$pw"

# Every sandbox escape is red on the site; read-only Flatpak dirs are not escapes.
node --input-type=module -e '
const m = await import(process.argv[1]);
const want = { "--talk-name=org.freedesktop.Flatpak": "warning", "--filesystem=/": "warning",
  "--filesystem=xdg-data/flatpak/overrides:create": "warning", "--filesystem=/var/lib/flatpak": "warning",
  "--filesystem=xdg-data/flatpak:ro": "caution", "--talk-name=org.freedesktop.Flatpak.SystemHelper": "caution" };
for (const [a, l] of Object.entries(want)) if (m.describePermission(a).level !== l) throw new Error(a + " is " + m.describePermission(a).level);
' "$ROOT/scripts/lib/permission-levels.mjs" || { echo "FAIL: escape permission levels"; exit 1; }

# Additional high- and medium-risk permissions (flatpark#2461, flatpark#2462).
node --input-type=module -e '
const m = await import(process.argv[1]);
const groups = {
  warning: [
    "--filesystem=/run/docker.sock:ro", "--filesystem=/var/run/docker.sock",
    "--filesystem=xdg-run/podman", "--filesystem=/run/user/1000/libvirt:ro",
    "--filesystem=/run/libvirt", "--filesystem=xdg-run",
    "--filesystem=xdg-config/autostart:create", "--filesystem=~/.config/systemd/user",
    "--filesystem=xdg-data/gnome-shell/extensions/scribe:create",
    "--filesystem=home/.local/share/gnome-shell/extension-updates",
    "--filesystem=xdg-data/gnome-shell", "--filesystem=xdg-config/gtk-3.0",
    "--filesystem=xdg-config/pkcs11:create",
    "--filesystem=xdg-data/sequoia:ro", "--filesystem=~/snap:ro",
    "--talk-name=org.gnome.OnlineAccounts", "--talk-name=org.kde.KWin",
    "--talk-name=org.freedesktop.systemd1", "--talk-name=org.kde.*",
    "--own-name=org.kde.*", "--own-name=org.freedesktop.secrets",
    "--talk-name=org.freedesktop.impl.portal.PermissionStore",
    "--own-name=org.freedesktop.impl.portal.PermissionStore",
    "--talk-name=org.gnome.Shell", "--talk-name=org.gnome.Shell.Extensions",
    "--talk-name=org.tuna.Shell.Extensions", "--talk-name=ca.desrt.dconf",
    "--filesystem=xdg-run/dconf", "--filesystem=xdg-data/tuna/extensions:create",
    "--filesystem=xdg-data/applications:create", "--filesystem=xdg-config/libreoffice",
    "--filesystem=xdg-config/gtk-4.0", "--filesystem=/run/snapd.socket:ro",
    "--filesystem=xdg-data/SculptForge/SculptForge/blender:create",
    "--system-talk-name=org.freedesktop.systemd1",
    "--system-talk-name=org.freedesktop.PackageKit",
    "--system-talk-name=org.rpm.dnf.v0", "--system-talk-name=org.projectatomic.rpmostree1",
    "--system-talk-name=org.freedesktop.Flatpak.SystemHelper",
    "--talk-name=org.freedesktop.Flatpak.*", "--talk-name=org.gnome.Shell.Extensions.*",
    "--talk-name=org.freedesktop.impl.portal.PermissionStore.*",
    "--own-name=org.freedesktop.secrets.*", "--system-talk-name=org.freedesktop.systemd1.*",
    "--filesystem=/run/user/1000/pipewire-0:ro",
    "--filesystem=xdg-data/flatpak/overrides/org.example.App",
    "--filesystem=/var/lib/flatpak/overrides/org.example.App",
  ],
  caution: [
    "--talk-name=org.gnome.Mutter.RemoteDesktop", "--talk-name=org.gnome.Shell.Screencast",
    "--talk-name=org.kde.KWin.ScreenShot2", "--talk-name=org.gtk.vfs.*",
    "--talk-name=org.gnome.evolution.dataserver.*",
    "--talk-name=org.gnome.evolution.dataserver.AddressBook10",
    "--socket=pcsc", "--allow=devel", "--device=input",
    "--socket=x11",
    "--talk-name=com.microsoft.identity.broker1", "--filesystem=~/.omp/agent/sessions:ro",
    "--socket=ssh-auth", "--socket=gpg-agent",
    "--filesystem=xdg-run/p11-kit/pkcs11", "--filesystem=xdg-run/gvfs",
    "--filesystem=xdg-run/gvfsd",
    "--system-talk-name=org.freedesktop.NetworkManager",
    "--system-talk-name=org.freedesktop.ModemManager1", "--system-talk-name=org.freedesktop.UDisks2",
    "--filesystem=xdg-data/evolution:ro", "--filesystem=xdg-cache/evolution:ro",
    "--filesystem=xdg-config/evolution:ro", "--filesystem=/tmp",
    "--filesystem=/var/tmp", "--filesystem=/run/log/journal:ro", "--filesystem=/var/log/journal:ro",
    "--allow=bluetooth", "--talk-name=org.bluez.obex",
    "--talk-name=org.pipewire.Telephony", "--talk-name=org.kde.kdeconnect",
    "--talk-name=org.gnome.Shell.Extensions.GSConnect",
    "--talk-name=org.gnome.SessionManager", "--talk-name=org.kde.Shutdown",
    "--talk-name=org.freedesktop.PowerManagement",
    "--talk-name=org.gnome.Epiphany.WebAppProvider",
    "--talk-name=org.gnome.SessionManager.*",
  ],
};
for (const [level, args] of Object.entries(groups)) {
  for (const arg of args) {
    const p = m.describePermission(arg);
    if (p.level !== level || !p.detail || m.needsDeclaration(arg) !== (level === "warning"))
      throw new Error(arg + " has unexpected risk: " + JSON.stringify(p));
  }
}
// Neither read-only startup files nor similarly named paths/services are red.
for (const arg of ["--filesystem=xdg-config/autostart:ro", "--filesystem=xdg-config/gtk-3.0:ro",
  "--filesystem=xdg-config/autostart-backup", "--filesystem=xdg-run/podman-backup",
  "--filesystem=xdg-config/gtk-4.0:ro", "--filesystem=xdg-config/libreoffice:ro",
  "--filesystem=xdg-data/applications:ro", "--filesystem=xdg-data/tuna/extensions:ro",
  "--talk-name=org.gnome.Shell.Screencast", "--talk-name=org.freedesktop.impl.portal.PermissionStoreBackup",
  "--filesystem=~/snapshots", "--own-name=org.kde.StatusNotifierItem-2-1",
  "--talk-name=org.kde.StatusNotifierWatcher", "--allow=multiarch",
  "--filesystem=xdg-data/flatpak/overrides/org.example.App:ro",
  "--filesystem=xdg-data/flatpak/overrides-backup/org.example.App",
  "--talk-name=org.freedesktop.Flatpak.SystemHelper"]) {
  if (m.needsDeclaration(arg)) throw new Error(arg + " incorrectly requires a declaration");
}
for (const arg of ["--share=ipc", "--talk-name=org.freedesktop.Notifications",
  "--socket=fallback-x11", "--socket=pulseaudio", "--socket=cups",
  "--talk-name=org.freedesktop.ScreenSaver", "--talk-name=org.gnome.ScreenSaver",
  "--talk-name=org.freedesktop.impl.portal.PermissionStoreBackup.*"]) {
  if (m.describePermission(arg).level !== "info" || m.needsDeclaration(arg))
    throw new Error(arg + " rule changed");
}
for (const arg of ["--talk-name=org.freedesktop.Flatpak.*",
  "--filesystem=xdg-data/flatpak/overrides/org.example.App"]) {
  if (!m.isEscape(arg)) throw new Error(arg + " incorrectly not an escape");
}
if (m.describePermission("--talk-name=org.freedesktop.Flatpak.SystemHelper").detail.includes("flatpak-spawn"))
  throw new Error("session subservice incorrectly claims host command access");
for (const [arg, declared] of [
  ["--filesystem=home", true], ["--filesystem=~:ro", true],
  ["--filesystem=xdg-config", true], ["--filesystem=xdg-data:create", true],
  ["--filesystem=xdg-config:ro", false], ["--filesystem=xdg-data:ro", false],
  ["--filesystem=~/.config", true], ["--filesystem=~/.local/share:ro", false],
]) {
  if (m.describePermission(arg).level !== "caution" || m.needsDeclaration(arg) !== declared)
    throw new Error(arg + " has incorrect broad filesystem policy");
}
if (m.baseFs("--filesystem=~:ro") !== m.baseFs("--filesystem=home") ||
    m.baseFs("--filesystem=~/.config") !== m.baseFs("--filesystem=xdg-config"))
  throw new Error("filesystem declaration aliases differ");
const management = ["NetworkManager", "ModemManager1", "UDisks2"].map(n =>
  m.describePermission("--system-talk-name=org.freedesktop." + n).key);
if (new Set(management).size !== management.length) throw new Error("management translation keys overlap");
' "$ROOT/scripts/lib/permission-levels.mjs" || { echo "FAIL: expanded permission levels"; exit 1; }

# G2: every red permission on the site is declared with a reason. An undeclared
# one, a bare string (no reason to show), an entry without a reason and a stale
# entry fail; a reason may span lines and doesn't swallow the policy keys after it.
dr="$(mktemp -d)"
cp "$F/good/flatpark.yml" "$F/good/manifest.yml" "$F/good/com.example.App.svg" "$dr/"
sed -i 's|  - --socket=wayland|  - --socket=wayland\n  - --talk-name=org.freedesktop.secrets\n  - --device=all   # USB keys|' "$dr/manifest.yml"
out="$($AUDIT "$dr/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF "org.freedesktop.secrets not declared" || { echo "FAIL: undeclared keyring not reported"; exit 1; }
printf '%s' "$out" | grep -qF -- "--device=all not declared" || { echo "FAIL: commented finish-arg not checked"; exit 1; }
cat > "$dr/policy.yml" <<'Y'
policy:
  dangerous_permissions:
    - permission: --talk-name=org.freedesktop.secrets
      reason: Keeps the login token in the
        system keyring: like other apps.
    - --device=all
  proprietary: false
Y
sed -i '/^policy:/,$d' "$dr/flatpark.yml"; cat "$dr/policy.yml" >> "$dr/flatpark.yml"
out="$($AUDIT "$dr/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF "secrets" && { echo "FAIL: declared keyring still reported"; exit 1; }
printf '%s' "$out" | grep -qF -- "--device=all has no reason" || { echo "FAIL: bare-string entry not reported"; exit 1; }
sed -i 's|^    - --device=all$|    - permission: --device=all|' "$dr/flatpark.yml"
out="$($AUDIT "$dr/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF "FAIL: policy.dangerous_permissions: --device=all has no reason" || { echo "FAIL: entry without reason not failed"; exit 1; }
sed -i 's|^    - permission: --device=all$|&\n      reason: >-\n        Talks to USB security keys.|; s|^  proprietary: false|  proprietary: true|' "$dr/flatpark.yml"
$AUDIT "$dr/flatpark.yml" >/dev/null 2>&1
assert_eq "$?" "0"
# Declared but not granted.
sed -i 's|^  - --device=all.*$||' "$dr/manifest.yml"
out="$($AUDIT "$dr/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF -- "--device=all is not in the manifest's finish-args" || { echo "FAIL: stale declaration not reported"; exit 1; }
rm -rf "$dr"

# catalog.stars_repo: a build/packaging-repo source_url warns until it says
# which repository's stars count; a malformed value is a hard failure.
st="$(mktemp -d)"
cp "$F/good/flatpark.yml" "$F/good/manifest.yml" "$F/good/com.example.App.svg" "$st/"
sed -i 's|^name: Example App|name: Example App\nsource_url: https://github.com/someone/app-release|' "$st/flatpark.yml"
out="$($AUDIT "$st/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "0"
printf '%s' "$out" | grep -qF "looks like a build/packaging repo" || { echo "FAIL: build-repo source_url without stars_repo not reported"; exit 1; }
printf 'catalog:\n  stars_repo: upstream/app\n' >> "$st/flatpark.yml"
out="$($AUDIT "$st/flatpark.yml" 2>&1)"
printf '%s' "$out" | grep -qF "build/packaging repo" && { echo "FAIL: declared stars_repo still reported"; exit 1; }
sed -i 's|  stars_repo: upstream/app|  stars_repo: none|' "$st/flatpark.yml"
$AUDIT "$st/flatpark.yml" >/dev/null 2>&1 || { echo "FAIL: stars_repo: none rejected"; exit 1; }
sed -i 's|  stars_repo: none|  stars_repo: https://github.com/upstream/app|' "$st/flatpark.yml"
if $AUDIT "$st/flatpark.yml" >/dev/null 2>&1; then echo "FAIL: malformed stars_repo accepted"; exit 1; fi
rm -rf "$st"

# catalog.interface: gui (default) | cli | web. A Terminal=true launcher must
# say cli or web, cli needs Terminal=true, and nothing else is a value.
ti="$(mktemp -d)"
cp "$F/good/flatpark.yml" "$F/good/manifest.yml" "$F/good/com.example.App.svg" "$ti/"
printf '[Desktop Entry]\nType=Application\nName=Example\nExec=app\nTerminal=true\n' > "$ti/com.example.App.desktop"
out="$($AUDIT "$ti/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF "set catalog.interface" || { echo "FAIL: Terminal=true without catalog.interface not reported"; exit 1; }
printf 'catalog:\n  interface: gui\n' >> "$ti/flatpark.yml"
if $AUDIT "$ti/flatpark.yml" >/dev/null 2>&1; then echo "FAIL: interface: gui with Terminal=true accepted"; exit 1; fi
sed -i 's|  interface: gui|  interface: cli|' "$ti/flatpark.yml"
$AUDIT "$ti/flatpark.yml" >/dev/null 2>&1 || { echo "FAIL: interface: cli with Terminal=true rejected"; exit 1; }
sed -i 's|  interface: cli|  interface: web|' "$ti/flatpark.yml"
$AUDIT "$ti/flatpark.yml" >/dev/null 2>&1 || { echo "FAIL: interface: web with Terminal=true rejected"; exit 1; }
sed -i 's|  interface: web|  interface: cmd|' "$ti/flatpark.yml"
if $AUDIT "$ti/flatpark.yml" >/dev/null 2>&1; then echo "FAIL: interface: cmd accepted"; exit 1; fi
sed -i 's|  interface: cmd|  interface: cli|; s|^Terminal=true$|Terminal=false|' "$ti/flatpark.yml" "$ti/com.example.App.desktop"
out="$($AUDIT "$ti/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF "needs Terminal=true" || { echo "FAIL: interface: cli without Terminal=true not reported"; exit 1; }
sed -i 's|  interface: cli|  interface: gui|' "$ti/flatpark.yml"
$AUDIT "$ti/flatpark.yml" >/dev/null 2>&1 || { echo "FAIL: interface: gui rejected"; exit 1; }
rm -rf "$ti"

# Support links: every app's metainfo bugtracker is FlatPark's prefilled bug
# form for its id, whatever licence, approval or build repository it has.
bt="$(mktemp -d)"
mkdir "$bt/com.example.App"; reg="$bt/com.example.App"
cp "$F/good/flatpark.yml" "$F/good/manifest.yml" "$F/good/com.example.App.svg" "$reg/"
mi() { printf '<component>\n  <url type="homepage">https://example.com</url>\n%s</component>\n' "$1" > "$reg/com.example.App.metainfo.xml"; }
BT='https://github.com/flatpark/flatpark/issues/new?template=1-bug.yml&amp;title=%5BBug%5D+com.example.App%3A+&amp;app=com.example.App'
mi "  <url type=\"bugtracker\">$BT</url>
"
$AUDIT "$reg/flatpark.yml" >/dev/null 2>&1 || { echo "FAIL: prefilled FlatPark bugtracker rejected"; exit 1; }
mi ''
out="$($AUDIT "$reg/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF 'no <url type="bugtracker">' || { echo "FAIL: missing bugtracker not reported"; exit 1; }
printf '%s' "$out" | grep -qF 'issues/new?template=1-bug.yml' || { echo "FAIL: expected bugtracker URL not in error"; exit 1; }
# any other tracker fails, even for an approved open-source package or a build repo
mi '  <url type="bugtracker">https://github.com/example/app/issues</url>
'
sed -i 's/proprietary: true/proprietary: false/' "$reg/flatpark.yml"
out="$($AUDIT "$reg/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF 'issues/new?template=1-bug.yml' || { echo "FAIL: expected bugtracker URL not in error"; exit 1; }
printf 'catalog:\n  upstream_approved: true\n' >> "$reg/flatpark.yml"
if $AUDIT "$reg/flatpark.yml" >/dev/null 2>&1; then echo "FAIL: approved upstream bugtracker accepted"; exit 1; fi
mi '  <url type="bugtracker">https://github.com/example/app-release/issues</url>
'
if $AUDIT "$reg/flatpark.yml" >/dev/null 2>&1; then echo "FAIL: build-repo bugtracker accepted"; exit 1; fi
# prefilled for another app id is not this app's link
mi '  <url type="bugtracker">https://github.com/flatpark/flatpark/issues/new?template=1-bug.yml&amp;title=%5BBug%5D+com.example.Other%3A+&amp;app=com.example.Other</url>
'
if $AUDIT "$reg/flatpark.yml" >/dev/null 2>&1; then echo "FAIL: wrong-app bugtracker accepted"; exit 1; fi
rm -rf "$bt"

# catalog.upstream_issues: https URL, never FlatPark's own tracker.
ui="$(mktemp -d)"
cp "$F/good/flatpark.yml" "$F/good/manifest.yml" "$F/good/com.example.App.svg" "$ui/"
printf 'catalog:\n  upstream_issues: https://github.com/example/app/issues\n' >> "$ui/flatpark.yml"
$AUDIT "$ui/flatpark.yml" >/dev/null 2>&1 || { echo "FAIL: catalog.upstream_issues rejected"; exit 1; }
sed -i 's|upstream_issues: https://github.com/example/app/issues|upstream_issues: http://github.com/example/app/issues|' "$ui/flatpark.yml"
out="$($AUDIT "$ui/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF 'catalog.upstream_issues' || { echo "FAIL: http upstream_issues not reported"; exit 1; }
sed -i 's|upstream_issues: http://github.com/example/app/issues|upstream_issues: https://github.com/flatpark/flatpark/issues|' "$ui/flatpark.yml"
out="$($AUDIT "$ui/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF "FlatPark's own tracker" || { echo "FAIL: FlatPark tracker as upstream_issues not reported"; exit 1; }
rm -rf "$ui"

# G6b: a fixed value exported by a launcher script belongs in finish-args;
# values built from other variables, list variables and nested ones stay.
ev="$(mktemp -d)"
cp "$F/good/flatpark.yml" "$F/good/manifest.yml" "$F/good/com.example.App.svg" "$ev/"
printf '#!/bin/sh\nexport TMPDIR="$XDG_RUNTIME_DIR/app/$FLATPAK_ID"\nexport PATH="/app/extra/bin:/usr/bin"\nif [ -n "${WAYLAND_DISPLAY:-}" ]; then\n    export QT_QPA_PLATFORM=wayland\nfi\nexec /app/extra/app "$@"\n' > "$ev/app-wrapper"
$AUDIT "$ev/flatpark.yml" >/dev/null 2>&1 || { echo "FAIL: dynamic/list/nested wrapper exports rejected"; $AUDIT "$ev/flatpark.yml"; exit 1; }
sed -i '2a export WEBKIT_DISABLE_DMABUF_RENDERER=1' "$ev/app-wrapper"
out="$($AUDIT "$ev/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF -- "--env=WEBKIT_DISABLE_DMABUF_RENDERER=1" || { echo "FAIL: fixed wrapper export not reported"; exit 1; }
sed -i 's/^export WEBKIT_DISABLE_DMABUF_RENDERER=1$/export FOO="${FOO:-bar}"/' "$ev/app-wrapper"
out="$($AUDIT "$ev/flatpark.yml" 2>&1)"; rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF -- "--env=FOO=bar" || { echo "FAIL: \${VAR:-default} wrapper export not reported"; exit 1; }
rm -rf "$ev"

# Structured catalog fields are checked by the same schema the site exports.
assert_eq "$($AUDIT --needs-site-deps "$F/good/flatpark.yml")" "false"
assert_eq "$($AUDIT --needs-site-deps "$F/good/flatpark.yml" "$ROOT/registry/today.vial.Vial/flatpark.yml")" "true"
if [ -d "$ROOT/site/node_modules/yaml" ]; then
  details="$(mktemp -d)"
  cp "$F/good/flatpark.yml" "$F/good/manifest.yml" "$F/good/com.example.App.svg" "$details/"
  descriptor="$details/flatpark.yml"
  cat >> "$descriptor" <<'EOF'
catalog:
  web_ui: {url: "http://127.0.0.1:8080/ui"}
  known_bugs: [42]
  optional_overrides:
    - id: valid
      args: ["--env=EMPTY=", "--env=ALSO_VALID=a=b", "--filesystem=~/Steam Library:ro", "--socket=wayland"]
      detail: {en: Test valid context options.}
    - id: folders
      title: {en: Only some folders, zh-Hans: 只开放部分文件夹}
      detail: {en: Keeps the folders you pick.}
      args: ["--nofilesystem=home"]
      input: folders
    - id: folders-only
      detail: {en: Gives the folders you pick.}
      input: folders
  upstream_stance: {stance: neutral, url: "https://example.org/discussion/1", note: {en: No reply yet.}}
  flathub_overlap: {flathub_id: org.example.Other, dedupe_recommend: keep-both, reason: {en: Runs alongside., zh-Hans: 可以并存。}}
  tested:
    version: "1.2"
    date: 2026-12-30
    on: [Fedora 43 GNOME]
    results:
      - {feature: {en: Sign-in, zh-Hans: 登录}, result: works}
      - {feature: {en: Tray icon}, result: partial, note: {en: Left click only.}}
EOF
  $AUDIT "$descriptor" || exit 1
  for invalid in \
    'host_setup: true' \
    'web_ui: {url: "https://example.test/"}' \
    'web_ui: {url: "http://127.0.0.1:8080", launch: {fr: Démarrer}}' \
    'optional_overrides: [{id: bad, args: ["--reset"], detail: {en: Reset}}]' \
    'optional_overrides: [{id: bad, args: ["--socket=nonexistent-socket"], detail: {en: Invalid}}]' \
    'optional_overrides: [{id: bad, args: ["--device=does-not-exist"], detail: {en: Invalid}}]' \
    'optional_overrides: [{id: bad, args: ["--share=internet"], detail: {en: Invalid}}]' \
    'optional_overrides: [{id: bad, args: ["--allow=no-such-feature"], detail: {en: Invalid}}]' \
    'optional_overrides: [{id: bad, args: ["--env=MISSING_EQUALS"], detail: {en: Invalid}}]' \
    'optional_overrides: [{id: bad, args: ["--env==missing_name"], detail: {en: Invalid}}]' \
    'optional_overrides: [{id: bad, args: ["--unset-env=NAME=value"], detail: {en: Invalid}}]' \
    'optional_overrides: [{id: bad, args: ["--talk-name=not-a-bus-name"], detail: {en: Invalid}}]' \
    'optional_overrides: [{id: bad, args: ["--filesystem=unknown-directory"], detail: {en: Invalid}}]' \
    'optional_overrides: [{id: bad, args: ["--filesystem=xdg-run"], detail: {en: Invalid}}]' \
    'optional_overrides: [{id: bad, args: ["--filesystem=host-dev"], detail: {en: Invalid}}]' \
    'optional_overrides: [{id: bad, args: ["--filesystem=xdg-config/../other"], detail: {en: Invalid}}]' \
    'optional_overrides: [{id: bad, args: ["--filesystem=xdg-download:typo"], detail: {en: Invalid}}]' \
    'optional_overrides: [{id: bad, args: ["--nofilesystem=host:reset"], detail: {en: Invalid}}]' \
    'optional_overrides: [{id: mise-off, args: ["--env=FLATPARK_MISE=off"], detail: {en: Reserved}}]' \
    'optional_overrides: [{id: bad, args: ["--device=all"], detail: {en: Invalid}, input: sdk-extensions}]' \
    'optional_overrides: [{id: bad, args: ["--device=all"], detail: {en: Invalid}, title: Plain}]' \
    'optional_overrides: [{id: bad, detail: {en: No args and no input}}]' \
    'known_limitations: [{en: ""}]' \
    'known_bugs: [1, 1]' \
    'known_bugs: ["1"]' \
    'tested: {results: []}' \
    'tested: {version: 1.2, results: [{feature: {en: Run}, result: works}]}' \
    'tested: {date: 2026-13-01, results: [{feature: {en: Run}, result: works}]}' \
    'tested: {results: [{feature: {en: Run}, result: fine}]}' \
    'tested: {results: [{feature: Run, result: works}]}' \
    'upstream_stance: {stance: hostile}' \
    'upstream_stance: {stance: neutral, url: "http://example.org/"}' \
    'flathub_overlap: {dedupe_recommend: prefer-flatpark, reason: {en: Old name.}}' \
    'flathub_overlap: {dedupe_recommend: keep-both}' \
    'flathub_overlap: {dedupe_recommend: keep-both, reason: Plain string.}' \
    'flathub_overlap: {flathub_id: "not an id", dedupe_recommend: keep-both, reason: {en: Bad id.}}' \
    'flathub_overlap: {dedupe_recommend: keep-both, reason: {en: Extra key.}, kind: listed-over}'; do
    field="${invalid%%:*}"
    sed '/^  optional_overrides:/,$d' "$descriptor" \
      | sed "/^  $field:/d; /^catalog:/a\  $invalid" > "$details/invalid.yml"
    out="$($AUDIT "$details/invalid.yml" 2>&1)"; rc=$?
    assert_eq "$rc" "1"
    printf '%s' "$out" | grep -qF "FAIL: catalog.$field" || exit 1
  done
  rm -rf "$details"
fi

# Developer identity: person/organization need a GitHub username, company an
# https site, any url must be https, and only the four keys are known.
dv="$(mktemp -d)"
cp "$F/good/flatpark.yml" "$F/good/manifest.yml" "$F/good/com.example.App.svg" "$dv/"
dev_run() {
  cp "$F/good/flatpark.yml" "$dv/flatpark.yml"
  printf 'developer:\n%s\n' "$1" >> "$dv/flatpark.yml"
  out="$($AUDIT "$dv/flatpark.yml" 2>&1)"; rc=$?
}
dev_run '  type: person
  github: arabianq'
assert_eq "$rc" "0"
printf '%s' "$out" | grep -qF "developer" && { echo "FAIL: valid developer reported: $out"; exit 1; }
dev_run '  type: person
  github: arabianq
  url: https://example.org/
  name: Example Dev'
assert_eq "$rc" "0"
dev_run '  type: organization
  github: flatpark'
assert_eq "$rc" "0"
dev_run '  type: company
  url: https://www.wps.cn
  name: Kingsoft Office'
assert_eq "$rc" "0"
dev_run '  type: person'
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF "developer.github is required" || { echo "FAIL: person without github not reported"; exit 1; }
dev_run '  type: person
  github: -bad-'
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF "developer.github must be a GitHub username" || { echo "FAIL: bad github not reported"; exit 1; }
dev_run '  type: company
  name: No Site'
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF "developer.url is required for a company" || { echo "FAIL: company without url not reported"; exit 1; }
dev_run '  type: person
  github: arabianq
  url: http://example.org/'
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF "developer.url must be an https URL" || { echo "FAIL: non-https developer url not reported"; exit 1; }
dev_run '  type: studio
  github: arabianq'
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF "developer.type must be person, organization or company" || { echo "FAIL: bad developer type not reported"; exit 1; }
dev_run '  type: person
  github: arabianq
  founder: someone'
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF "developer: unknown key founder" || { echo "FAIL: unknown developer key not reported"; exit 1; }
rm -rf "$dv"

# Regression: every shipping registry app must pass (no hard fail). pr-checks
# sets FLATPARK_CATALOG_AUDITED after its own audit step has swept the catalog.
# One node per app, as many at once as there are CPUs.
if [ "${FLATPARK_CATALOG_AUDITED:-}" != "1" ]; then
  printf '%s\n' "$ROOT"/registry/*/flatpark.yml | xargs -P "$(nproc 2>/dev/null || echo 4)" -I{} \
    sh -c 'node "$1" "$2" >/dev/null 2>&1 || { echo "FAIL: audit hard-failed on shipping app $2"; node "$1" "$2"; exit 1; }' \
    _ "$ROOT/scripts/audit-descriptor.mjs" {} \
    || exit 1
fi

echo "ok test_audit_descriptor"
