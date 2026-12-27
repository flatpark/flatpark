// What the pipeline knows about org.flatpark.Mise, the shared extension that
// gives an app its own mise (docs/packagers/toolchains.md): how an app has to
// declare it. Dependency-free like the rest of the PR gate.

export const MISE_ID = 'org.flatpark.Mise';
// The extension point an app declares: `version` is the extension's branch.
export const MISE_DIRECTORY = 'lib/flatpark-mise';
export const MISE_VERSION = '1';
// The wrapper every tool call goes through, and the app's own shims
// (/var/data is ~/.var/app/<app-id>/data inside the sandbox).
export const MISE_BIN = `/app/${MISE_DIRECTORY}/bin`;
export const MISE_SHIMS = '/var/data/mise/shims';
export const MISE_PATH = `${MISE_BIN}:${MISE_SHIMS}:/app/bin:/usr/bin`;
export const MISE_DOCS = 'docs/packagers/toolchains.md';

// The PATH an app sets in finish-args, or null when it sets none.
export function pathArg(finishArgs) {
  let path = null;
  for (const fa of finishArgs) {
    const m = fa.match(/^--env=PATH=(.*)$/);
    if (m) path = m[1];
  }
  return path;
}

// Why that PATH doesn't give the app mise, or '' when it does: the wrapper
// first, so every mise and shim call runs it; the app's shims next; and the
// app's and the runtime's own commands still there.
export function misePathProblem(path) {
  if (path === null) return `finish-args need --env=PATH=${MISE_PATH} (or that PATH with the app's own entries added)`;
  const parts = path.split(':');
  if (parts[0] !== MISE_BIN) return `PATH has to start with ${MISE_BIN}, got: ${path}`;
  const shims = parts.indexOf(MISE_SHIMS);
  if (shims < 0) return `PATH has no ${MISE_SHIMS}, where mise puts the app's tools: ${path}`;
  for (const dir of ['/app/bin', '/usr/bin']) {
    const i = parts.indexOf(dir);
    if (i < 0) return `PATH dropped ${dir}: ${path}`;
    if (i < shims) return `PATH has ${dir} before ${MISE_SHIMS}, so the runtime's tools would hide the ones the user picked: ${path}`;
  }
  return '';
}
