// The descriptor schema is shared by the audit and the site exporter.
export const detailFields = [
  'host_setup', 'web_ui', 'optional_overrides', 'known_limitations', 'known_bugs',
  'tested', 'upstream_stance', 'flathub_overlap',
];

// catalog.tested: what a maintainer checked by hand, and how it went.
export const testResults = ['works', 'partial', 'broken'];
// catalog.upstream_stance: what upstream has said about this package or Flatpak.
export const upstreamStances = ['welcomed', 'neutral', 'unsupported', 'declined'];
// catalog.flathub_overlap: Flathub carries this app too. dedupe_recommend is
// what FlatPark suggests to a store that shows both remotes; published as-is
// in /flathub-overlap.json, and the app page's "vs Flathub" row says the same.
export const dedupeRecommends = ['hide-flathub', 'hide-flatpark', 'keep-both'];
// catalog.optional_overrides[].input: a value the user supplies when turning
// the entry on. `folders`: one --filesystem=<folder> per folder they pick,
// added after `args`. The site shows a placeholder, Parkland a folder picker.
export const overrideInputs = ['folders'];
// Entries the catalog adds for shared components (component-overrides.mjs);
// a package's own entry cannot take their IDs.
export const reservedOverrideIds = ['mise-off', 'sdk-extensions'];

const record = (value) => value !== null && typeof value === 'object' && !Array.isArray(value);
const shape = (value, keys) => record(value) && Object.keys(value).every((key) => keys.includes(key));
const text = (value) => typeof value === 'string' && !!value.trim();
const localized = (value) => record(value) && text(value.en) &&
  Object.entries(value).every(([lang, entry]) => /^[a-z]{2,3}(?:-[A-Za-z0-9]{2,8})*$/.test(lang) && text(entry));
const list = (value, valid) => Array.isArray(value) && value.length > 0 && value.every(valid);
const unique = (values) => new Set(values).size === values.length;

// The same probe is used for individual audits and the PR's dependency setup.
export const hasCatalogDetails = (source) => detailFields.some((field) => source.includes(field));

const appId = (value) => typeof value === 'string' &&
  /^[A-Za-z_][A-Za-z0-9_-]*(?:\.[A-Za-z_][A-Za-z0-9_-]*)+$/.test(value) && value.length <= 255;

const isoDate = (value) => typeof value === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(value) &&
  !Number.isNaN(Date.parse(`${value}T00:00:00Z`));

function httpsUrl(value) {
  if (typeof value !== 'string' || !/^https:\/\/[^\s\\]+$/.test(value)) return false;
  try {
    const url = new URL(value);
    return !url.username && !url.password;
  } catch {
    return false;
  }
}

function localUrl(value) {
  if (typeof value !== 'string' || !/^https?:\/\/[^\s\\]+$/.test(value)) return false;
  try {
    const url = new URL(value);
    return !url.username && !url.password &&
      ['localhost', '127.0.0.1', '[::1]'].includes(url.hostname);
  } catch {
    return false;
  }
}

// Values accepted by Flatpak for the corresponding context switches. The
// structured format takes one literal argv element and leaves scope and the
// application ID to the consumer.
const shares = ['ipc', 'network'];
const sockets = [
  'x11', 'wayland', 'fallback-x11', 'pulseaudio', 'system-bus', 'session-bus',
  'ssh-auth', 'pcsc', 'cups', 'gpg-agent', 'inherit-wayland-socket',
];
const devices = ['dri', 'input', 'usb', 'kvm', 'shm', 'all'];
const features = ['devel', 'multiarch', 'bluetooth', 'canbus', 'per-app-dev-shm'];
const enums = {
  share: shares, unshare: shares,
  socket: sockets, nosocket: sockets,
  device: devices, nodevice: devices,
  allow: features, disallow: features,
};
const envName = /^[A-Za-z_][A-Za-z0-9_]*$/;
const busName = /^(?:[A-Za-z_-][A-Za-z0-9_-]*\.)+(?:[A-Za-z_-][A-Za-z0-9_-]*|\*)$/;
const filesystem = /^(?:host(?:-os|-etc|-root)?|home|(?:\/|~\/)[^:]*|xdg-(?:desktop|documents|download|music|pictures|public-share|videos|templates|config|cache|data)(?:\/[^:]+)?|xdg-run\/[^:]+)$/;
const filesystemPath = (value) => filesystem.test(value) && !value.split('/').includes('..');

function overrideArg(arg) {
  const match = typeof arg === 'string' && /^--([a-z-]+)=([^\x00-\x1f\x7f]+)$/.exec(arg);
  if (!match) return false;
  const [, flag, value] = match;
  if (Object.hasOwn(enums, flag)) return enums[flag].includes(value);
  switch (flag) {
    case 'env': {
      const separator = value.indexOf('=');
      return separator > 0 && envName.test(value.slice(0, separator));
    }
    case 'unset-env':
      return envName.test(value);
    case 'talk-name':
    case 'no-talk-name':
    case 'system-talk-name':
    case 'system-no-talk-name':
    case 'own-name':
    case 'system-own-name':
      return value.length <= 255 && busName.test(value);
    case 'filesystem':
      return filesystemPath(value.replace(/:(?:ro|rw|create)$/, ''));
    case 'nofilesystem':
      return filesystemPath(value);
    case 'persist':
      return !value.startsWith('/') && !value.includes(':') && !value.split('/').includes('..');
    default:
      return false;
  }
}

export function catalogDetails(catalog) {
  const details = {};
  const checks = {
    host_setup: [value => list(value, localized), 'a list of localized host requirements'],
    web_ui: [value => shape(value, ['url', 'launch']) && localUrl(value.url) &&
      (value.launch === undefined || localized(value.launch)), 'a loopback HTTP(S) url with an optional localized launch note'],
    optional_overrides: [value => list(value, entry => shape(entry, ['id', 'title', 'detail', 'args', 'input']) &&
      typeof entry.id === 'string' && /^[a-z0-9]+(?:-[a-z0-9]+)*$/.test(entry.id) &&
      !reservedOverrideIds.includes(entry.id) &&
      (entry.title === undefined || localized(entry.title)) &&
      localized(entry.detail) && (entry.input === undefined || overrideInputs.includes(entry.input)) &&
      (entry.input !== undefined && entry.args === undefined ? true : list(entry.args, overrideArg) && unique(entry.args))) &&
      unique(value.map(entry => entry.id)),
    'a list of unique override IDs (not ' + reservedOverrideIds.join(', ') + '), an optional localized title, ' +
      'localized details, Flatpak context arguments and an optional input (' + overrideInputs.join(', ') + ')'],
    known_limitations: [value => list(value, localized), 'a list of localized limitations'],
    known_bugs: [value => list(value, number => Number.isSafeInteger(number) && number > 0) &&
      unique(value), 'a list of unique positive FlatPark issue numbers'],
    tested: [value => shape(value, ['version', 'date', 'on', 'results']) &&
      (value.version === undefined || text(value.version)) &&
      (value.date === undefined || isoDate(value.date)) &&
      (value.on === undefined || (list(value.on, text) && unique(value.on))) &&
      list(value.results, entry => shape(entry, ['feature', 'result', 'note']) &&
        localized(entry.feature) && testResults.includes(entry.result) &&
        (entry.note === undefined || localized(entry.note))),
    'a map with an optional quoted version, YYYY-MM-DD date and list of systems, and results: ' +
      `localized features with a result (${testResults.join(', ')}) and an optional localized note`],
    upstream_stance: [value => shape(value, ['stance', 'url', 'note']) &&
      upstreamStances.includes(value.stance) &&
      (value.url === undefined || httpsUrl(value.url)) &&
      (value.note === undefined || localized(value.note)),
    `a stance (${upstreamStances.join(', ')}) with an optional https url and localized note`],
    flathub_overlap: [value => shape(value, ['flathub_id', 'dedupe_recommend', 'reason']) &&
      (value.flathub_id === undefined || appId(value.flathub_id)) &&
      dedupeRecommends.includes(value.dedupe_recommend) && localized(value.reason),
    `a dedupe_recommend (${dedupeRecommends.join(', ')}), a localized reason and an optional flathub_id ` +
      'when Flathub uses a different app ID'],
  };
  for (const field of detailFields) {
    if (!Object.hasOwn(catalog ?? {}, field)) continue;
    const [valid, expected] = checks[field];
    const value = catalog[field];
    if (!valid(value)) throw new Error(`catalog.${field} must be ${expected}`);
    details[field] = value;
  }
  return details;
}

// catalog.upstream_issues: the one link to upstream's own tracker, shown as
// the app page's "Upstream issues" row next to FlatPark's prefilled bug form.
// A scalar rather than a structured detail, but the audit and the site
// exporter share its check here: https only, and never FlatPark's own tracker.
export function upstreamIssuesProblem(value) {
  if (typeof value !== 'string' || !/^https:\/\/[^\s\\]+$/.test(value)) return 'must be an https URL';
  let url;
  try {
    url = new URL(value);
  } catch {
    return 'must be an https URL';
  }
  if (url.protocol !== 'https:' || url.username || url.password) return 'must be an https URL';
  if (url.hostname.toLowerCase() === 'github.com' && /^\/flatpark\/flatpark(?:\/|$)/i.test(url.pathname)) {
    return "must not point at FlatPark's own tracker";
  }
  return null;
}
