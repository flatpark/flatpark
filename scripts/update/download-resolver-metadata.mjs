import { writeFileSync } from 'node:fs';
import { fetchPublic } from '../lib/public-http.mjs';

// Download a small metadata file or a bounded prefix of an installer.
const [url, maxBytes, rangeBytes, responsePath] = process.argv.slice(2);
const limit = Number(maxBytes);
if (!Number.isSafeInteger(limit) || limit < 1) throw new RangeError('invalid download limit');
const response = await fetchPublic(url, {
  httpsOnly: true,
  signal: AbortSignal.timeout(60_000),
  rangeEnd: rangeBytes === undefined ? undefined : Number(rangeBytes) - 1,
});
if (!response.ok || !response.body) {
  await response.body?.cancel();
  throw new Error(`HTTP ${response.status} for resolver metadata`);
}
const chunks = [];
let size = 0;
for await (const chunk of response.body) {
  size += chunk.length;
  if (size > limit) throw new Error(`resolver metadata exceeds ${limit} bytes`);
  chunks.push(chunk);
}
if (responsePath) {
  writeFileSync(responsePath, JSON.stringify({
    status: response.status, headers: Object.fromEntries(response.headers),
  }));
}
writeFileSync(1, Buffer.concat(chunks, size));
