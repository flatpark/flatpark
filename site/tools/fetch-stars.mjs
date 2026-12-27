// Count the upstream GitHub stars of every registry app, for the site's Stars
// order (src/lib/stars.mjs says which repository counts). Run daily by the
// site-stats workflow, which publishes the result as stats/stars.json next to
// the install counts; the site build reads it from there (STARS_URL in
// config/flatpark.conf), so no publish waits on the GitHub API.
//
//   GH_TOKEN=... node tools/fetch-stars.mjs <registry dir> <out file>
//
// Writes {"owner/name": {repo, count}} for each repository GitHub found, keyed
// by the lowercased name asked for (what the descriptor says) and carrying the
// name GitHub knows it by now, which differs after a rename. GraphQL takes
// no anonymous calls, hence the token. Any failed request fails the run and
// leaves <out file> alone, so the published file keeps yesterday's counts.
import { existsSync, readdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import YAML from 'yaml';
import { fetchStars, starsRepoOf } from '../src/lib/stars.mjs';

const [registryDir, outFile] = process.argv.slice(2);
if (!registryDir || !outFile) {
  console.error('usage: fetch-stars.mjs <registry dir> <out file>');
  process.exit(2);
}
const token = process.env.GH_TOKEN || process.env.GITHUB_TOKEN || '';
if (!token) {
  console.error('fetch-stars: GH_TOKEN (or GITHUB_TOKEN) is required');
  process.exit(2);
}

const repos = new Set();
for (const id of readdirSync(registryDir)) {
  const file = join(registryDir, id, 'flatpark.yml');
  if (!existsSync(file)) continue;
  try {
    const fy = YAML.parse(readFileSync(file, 'utf8'));
    const repo = starsRepoOf(fy, fy?.source_url);
    if (repo) repos.add(repo);
  } catch (e) {
    console.warn(`[stars] ${id}: ${e.message}`);
  }
}

const counts = await fetchStars([...repos], token);
const out = Object.fromEntries(Object.entries(counts).sort(([a], [b]) => a.localeCompare(b)));
writeFileSync(`${outFile}.tmp`, JSON.stringify(out, null, 2) + '\n');
renameSync(`${outFile}.tmp`, outFile);
console.log(`[stars] ${Object.keys(out).length} of ${repos.size} repositories counted -> ${outFile}`);
