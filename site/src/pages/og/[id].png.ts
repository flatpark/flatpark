// Link-preview image (og:image) for each app page: its icon centred on a
// 1200x630 card, as PNG. WhatsApp, Telegram and Facebook drop SVG og:images,
// and most app icons are SVG, so the raw icon left those previews blank.
// The card size is repeated as og:image:width/height on the app page.
//
// Rendering all of them took ~70 s of every publish, so each card is cached in
// .cache/og/ (FLATPARK_OG_CACHE), named after its app and a hash of the icon
// bytes and of RENDER below: a new or changed icon renders, the rest are read
// back. The publish workflow keeps the directory between runs (actions/cache).
// Bump RENDER whenever the drawing code below changes.
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import sharp from 'sharp';
import { dataDir, loadApps } from '../../lib/data.mjs';

const ICON = 440;
const RENDER = 'v1 1200x630 icon440 palette';
const cacheDir = resolve(process.env.FLATPARK_OG_CACHE || '.cache/og');

export function getStaticPaths() {
  return loadApps()
    .filter((app) => app.icon)
    .map((app) => ({ params: { id: app.id }, props: { icon: app.icon } }));
}

export async function GET({ params, props }: { params: { id: string }; props: { icon: string } }) {
  const src = readFileSync(join(dataDir, props.icon));
  const hash = createHash('sha256').update(RENDER).update(src).digest('hex').slice(0, 16);
  const cached = join(cacheDir, `${params.id}.${hash}.png`);
  let card: Buffer;
  if (existsSync(cached)) {
    card = readFileSync(cached);
  } else {
    card = await render(src);
    mkdirSync(cacheDir, { recursive: true });
    // Drop this app's cards for an icon it no longer has.
    for (const f of readdirSync(cacheDir)) {
      if (f.startsWith(`${params.id}.`) && /^[0-9a-f]{16}\.png$/.test(f.slice(params.id.length + 1))) {
        rmSync(join(cacheDir, f));
      }
    }
    writeFileSync(cached, card);
  }
  return new Response(new Uint8Array(card), { headers: { 'Content-Type': 'image/png' } });
}

async function render(src: Buffer): Promise<Buffer> {
  const meta = await sharp(src).metadata();
  const native = Math.max(meta.width ?? ICON, meta.height ?? ICON);
  const svg = meta.format === 'svg';
  // An SVG is rasterised straight at ICON px (density is DPI, 72 = 1:1), so a
  // 64px viewBox is as sharp as a 512px one. A bitmap is enlarged at most 2x:
  // a 64-128px icon comes out smaller but not blurred.
  const size = svg ? ICON : Math.min(ICON, native * 2);
  const icon = await sharp(src, svg ? { density: (72 * ICON) / native } : {})
    .resize(size, size, { fit: 'contain', background: { r: 0, g: 0, b: 0, alpha: 0 } })
    .png()
    .toBuffer();
  return sharp({ create: { width: 1200, height: 630, channels: 3, background: '#ffffff' } })
    .composite([{ input: icon, gravity: 'centre' }])
    // WhatsApp skips preview images over ~300 KB; a palette keeps photo-like icons under it.
    .png({ palette: true, compressionLevel: 9 })
    .toBuffer();
}
