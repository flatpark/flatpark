// What the pipeline knows about flatpark-spawn, the shared extension
// org.flatpark.Spawn that runs an app's commands on the host
// (docs/packagers/permissions.md#running-commands-on-the-host): how an app has
// to declare it. Since flatpark-spawn 0.3 the package never grants it: the
// app ships without --talk-name=org.freedesktop.Flatpak and the user switches
// it on per app, so there is no allow-list of apps either.
// Dependency-free like the rest of the PR gate.

export const SPAWN_ID = 'org.flatpark.Spawn';
// The extension point an app declares, as README.md of flatpark/flatpark-spawn
// gives it: `version` is the ABI major, the extension's branch.
export const SPAWN_DIRECTORY = 'lib/flatpark-spawn';
export const SPAWN_VERSION = '1';
// The permission flatpark-spawn needs. The user grants it; a package must not.
export const SPAWN_TALK_NAME = '--talk-name=org.freedesktop.Flatpak';
export const SPAWN_DOCS = 'docs/packagers/permissions.md#running-commands-on-the-host';

// Whether finish-args give the app org.freedesktop.Flatpak, and how: the
// talk-name itself, a talk/own name ending in .* that covers it, or the whole
// session bus. '' when they don't.
export function grantsSpawn(finishArgs) {
  const name = SPAWN_TALK_NAME.slice('--talk-name='.length);
  for (const fa of finishArgs) {
    if (fa === '--socket=session-bus') return fa;
    const m = fa.match(/^--(talk|own)-name=(.+)$/);
    if (!m) continue;
    const v = m[2];
    if (v === name) return fa;
    if (v.endsWith('.*') && name.startsWith(v.slice(0, -1))) return fa;
  }
  return '';
}

// Whether the package's code (comments stripped) links the command into the
// app's PATH, which `flatpak run --command=flatpark-spawn <app-id> ...`
// needs: a symbolic `ln` (-s, -sf, --symbolic, ...) from the extension's
// bin/flatpark-spawn, written absolute (/app/... or ${FLATPAK_DEST}/...) or
// relative to /app/bin (../lib/...), to /app/bin/flatpark-spawn or to the
// directory /app/bin. A copy can't work: the mount point is empty when the
// app is built.
export function linksCommand(code) {
  const dest = String.raw`(?:/app|\$\{?FLATPAK_DEST\}?)`;
  const src = String.raw`(?:${dest}|\.\.)/${SPAWN_DIRECTORY}/bin/flatpark-spawn`;
  const dst = String.raw`${dest}/bin(?:/flatpark-spawn)?/?`;
  const re = new RegExp(String.raw`(?:^|[\s;&|'"(])ln((?:\s+-[A-Za-z-]+)*)\s+['"]?${src}['"]?\s+['"]?${dst}['"]?(?=$|[\s;&|'")])`, 'gm');
  for (const m of code.matchAll(re)) {
    const opts = m[1].trim().split(/\s+/).filter(Boolean);
    if (opts.some((o) => o === '--symbolic' || /^-[A-Za-z]*s[A-Za-z]*$/.test(o))) return true;
  }
  return false;
}
