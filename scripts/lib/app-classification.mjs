export const appClassifications = ['open-source', 'source-available', 'proprietary'];

// Recognized open licenses in the catalog. A custom or missing project license
// cannot be inferred from the absence of a proprietary flag.
const openLicenses = new Set([
  'AGPL-3.0', 'AGPL-3.0-only', 'AGPL-3.0-or-later', 'Apache-2.0',
  'BSD-2-Clause', 'BSD-3-Clause', 'CC-BY-SA-4.0', 'CPAL-1.0',
  'GPL-2.0', 'GPL-2.0-only', 'GPL-2.0-or-later', 'GPL-3.0', 'GPL-3.0-only', 'GPL-3.0-or-later',
  'GPL-3.0-with-OpenSSL-exception', 'LicenseRef-PyMOL-Open-Source',
  // BSD-3-Clause plus a clause on use of the EnergyPlus name.
  'LicenseRef-EnergyPlus',
  'ImageMagick', 'LGPL-2.1-only', 'LGPL-2.1-or-later', 'LGPL-3.0-only', 'LGPL-3.0-or-later',
  'MIT', 'MPL-2.0', 'OFL-1.1', 'Zlib',
]);

// Two facts decide the label: whether the licence is open source, derived
// from project_license, and whether the application source is public, the
// only thing a descriptor declares (catalog.source_public). Open Source comes
// from the licence alone, so it can never disagree with the License row.
//   open licence                      -> open-source
//   other licence, source_public      -> source-available
//   other licence, proprietary marker -> proprietary
//   anything else                     -> no label
export function appClassification(app) {
  const label = app.license?.label?.trim();
  const ids = (label || '').replace(/\s+WITH\s+[\w.-]+/g, '').split(/[\s()]+/)
    .filter((id) => id && id !== 'AND' && id !== 'OR');
  if (ids.length && ids.every((id) => openLicenses.has(id))) return 'open-source';
  if (app.sourcePublic) return 'source-available';
  if (app.proprietary || /(?:^|[\s(])(?:LicenseRef-)?Proprietary(?=$|[\s)])/i.test(label || '')) {
    return 'proprietary';
  }
}
