// The descriptor schema is shared by the audit and the site exporter.
export const detailFields = [
  'host_setup', 'web_ui', 'optional_overrides', 'known_limitations', 'known_bugs',
];

const record = (value) => value !== null && typeof value === 'object' && !Array.isArray(value);
const shape = (value, keys) => record(value) && Object.keys(value).every((key) => keys.includes(key));
const text = (value) => typeof value === 'string' && !!value.trim();
const localized = (value) => record(value) && text(value.en) &&
  Object.entries(value).every(([lang, entry]) => /^[a-z]{2,3}(?:-[A-Za-z0-9]{2,8})*$/.test(lang) && text(entry));
const list = (value, valid) => Array.isArray(value) && value.length > 0 && value.every(valid);
const unique = (values) => new Set(values).size === values.length;

function localUrl(value) {
  if (typeof value !== 'string' || !/^https?:\/\/[^\s\\]+$/.test(value)) return false;
  const url = URL.parse(value);
  return !!url && !url.username && !url.password &&
    ['localhost', '127.0.0.1', '[::1]'].includes(url.hostname);
}

// Each option is one argv element. Scope, target app and user consent belong
// to the consumer. Only context-setting flags are accepted here.
const overrideArg = (arg) => typeof arg === 'string' &&
  /^--(?:no(?:filesystem|socket|device|-talk-name)|system-no-talk-name|un(?:share|set-env)|disallow|filesystem|socket|device|talk-name|system-talk-name|own-name|system-own-name|share|env|allow|persist)=[^\x00-\x1f\x7f]+$/.test(arg);

export function catalogDetails(catalog) {
  const details = {};
  const checks = {
    host_setup: [value => list(value, localized), 'a list of localized host requirements'],
    web_ui: [value => shape(value, ['url', 'launch']) && localUrl(value.url) &&
      (value.launch === undefined || localized(value.launch)), 'a loopback HTTP(S) url with an optional localized launch note'],
    optional_overrides: [value => list(value, entry => shape(entry, ['id', 'detail', 'args']) &&
      typeof entry.id === 'string' && /^[a-z0-9]+(?:-[a-z0-9]+)*$/.test(entry.id) &&
      localized(entry.detail) && list(entry.args, overrideArg) && unique(entry.args)) &&
      unique(value.map(entry => entry.id)), 'a list of unique override IDs, localized details and Flatpak context arguments'],
    known_limitations: [value => list(value, localized), 'a list of localized limitations'],
    known_bugs: [value => list(value, number => Number.isSafeInteger(number) && number > 0) &&
      unique(value), 'a list of unique positive FlatPark issue numbers'],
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
