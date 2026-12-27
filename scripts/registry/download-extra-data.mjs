import { createReadStream, createWriteStream } from 'node:fs';
import { pipeline } from 'node:stream/promises';
import { setTimeout } from 'node:timers/promises';
import { fileURLToPath } from 'node:url';
import { fetchPublic } from '../lib/public-http.mjs';

const [url, destination] = process.argv.slice(2);
const local = url.startsWith('file:///') && process.env.FLATPARK_ALLOW_FILE_PINS === '1';
for (let attempt = 0; ; attempt++) {
  try {
    let body;
    if (local) {
      body = createReadStream(fileURLToPath(url));
    } else {
      const response = await fetchPublic(url, { signal: AbortSignal.timeout(900_000) });
      if (!response.ok || !response.body) {
        await response.body?.cancel();
        throw new Error(`HTTP ${response.status}`);
      }
      body = response.body;
    }
    await pipeline(body, createWriteStream(destination));
    break;
  } catch (error) {
    if (local || attempt === 3 || error.code === 'ERR_NON_PUBLIC_URL' || error instanceof TypeError) {
      console.error(error.message);
      process.exitCode = 1;
      break;
    }
    await setTimeout(1000 * 2 ** attempt);
  }
}
