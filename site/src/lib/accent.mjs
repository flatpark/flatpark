// Build-time brand palette extraction from an app's icon (PNG/WebP/SVG).
// Generates harmonious light & dark card gradients and detects all-white icons
// so every hero banner and spotlight tile looks crisp without relying on
// unpredictable upstream screenshots.
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import sharp from 'sharp';
import { dataDir } from './data.mjs';

// Curated editorial hue fallbacks (forest green, slate blue, teal, amber, indigo, terracotta)
// used deterministically when an icon is purely monochrome.
const FALLBACK_HUES = [152, 212, 178, 30, 248, 12];
const cache = new Map();

function hashHue(seed = '') {
  let h = 0;
  for (let i = 0; i < seed.length; i++) h = (h * 31 + seed.charCodeAt(i)) >>> 0;
  return FALLBACK_HUES[h % FALLBACK_HUES.length];
}

function rgbToHsl(r, g, b) {
  r /= 255;
  g /= 255;
  b /= 255;
  const max = Math.max(r, g, b);
  const min = Math.min(r, g, b);
  const l = (max + min) / 2;
  if (max === min) return [0, 0, l];
  const d = max - min;
  const s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
  let h = 0;
  if (max === r) h = (g - b) / d + (g < b ? 6 : 0);
  else if (max === g) h = (b - r) / d + 2;
  else h = (r - g) / d + 4;
  return [h * 60, s, l];
}

function hslToCss(h, s, l) {
  const hh = ((h % 360) + 360) % 360;
  return `hsl(${Math.round(hh)} ${Math.round(s * 100)}% ${Math.round(l * 100)}%)`;
}

function fallbackFromSvgText(filePath) {
  try {
    const text = readFileSync(filePath, 'utf8');
    const hexes = text.match(/#[0-9a-fA-F]{6}\b/g) || [];
    let best = null;
    let bestScore = 0;
    for (const hex of hexes) {
      const r = parseInt(hex.slice(1, 3), 16);
      const g = parseInt(hex.slice(3, 5), 16);
      const b = parseInt(hex.slice(5, 7), 16);
      const [h, s, l] = rgbToHsl(r, g, b);
      if (s < 0.2 || l < 0.08 || l > 0.92) continue;
      const score = s * (1 - Math.abs(l - 0.5));
      if (score > bestScore) {
        bestScore = score;
        best = { h, s };
      }
    }
    return best;
  } catch {
    return null;
  }
}

function buildPalette(h, s, isLightIcon) {
  const sat = Math.min(0.68, Math.max(0.36, s));
  const h2 = (h + 18) % 360;

  // Dark surface palette (used in dark mode, and also in light mode when the
  // icon itself is white/very light so it never vanishes on a pastel backdrop).
  const darkBg1 = hslToCss(h, Math.min(0.52, sat * 0.85), 0.19);
  const darkBg2 = hslToCss(h2, Math.min(0.46, sat * 0.72), 0.13);
  const darkOrb = hslToCss(h, Math.min(0.72, sat * 1.05), 0.42);

  // Flathub-inspired soft editorial pastel gradient for light mode.
  const lightBg1 = isLightIcon ? darkBg1 : hslToCss(h, Math.min(0.55, sat * 0.82), 0.92);
  const lightBg2 = isLightIcon ? darkBg2 : hslToCss(h2, Math.min(0.45, sat * 0.68), 0.87);
  const lightOrb = isLightIcon ? darkOrb : hslToCss(h, Math.min(0.68, sat * 0.95), 0.72);

  // Luminous accent for Google Play-style glowing showcase frames.
  const glow = hslToCss(h, Math.min(0.88, Math.max(0.62, sat * 1.15)), 0.64);

  return {
    lightBg1,
    lightBg2,
    lightOrb,
    darkBg1,
    darkBg2,
    darkOrb,
    glow,
    forceDark: isLightIcon,
  };
}

export async function extractIconPalette(iconUrl, seed = '') {
  const key = `${iconUrl || ''}::${seed}`;
  if (cache.has(key)) return cache.get(key);

  const fallback = buildPalette(hashHue(seed || iconUrl || ''), 0.48, false);
  if (!iconUrl) {
    cache.set(key, fallback);
    return fallback;
  }

  const filePath = join(dataDir, iconUrl.replace(/^\//, ''));
  if (!existsSync(filePath)) {
    cache.set(key, fallback);
    return fallback;
  }

  try {
    const { data, info } = await sharp(filePath)
      .resize(28, 28, { fit: 'inside' })
      .ensureAlpha()
      .raw()
      .toBuffer({ resolveWithObject: true });

    const buckets = Array.from({ length: 18 }, () => ({ w: 0, hSin: 0, hCos: 0, s: 0 }));
    let opaqueCount = 0;
    let veryLightCount = 0;

    for (let i = 0; i < data.length; i += info.channels) {
      const a = data[i + 3] / 255;
      if (a < 0.4) continue;
      opaqueCount++;
      const [h, s, l] = rgbToHsl(data[i], data[i + 1], data[i + 2]);
      if (l > 0.84 && s < 0.25) veryLightCount++;
      if (s < 0.2 || l < 0.08 || l > 0.9) continue;
      const weight = a * s * s * (1 - Math.abs(l - 0.5) * 0.85);
      const idx = Math.floor(h / 20) % 18;
      const rad = (h * Math.PI) / 180;
      buckets[idx].w += weight;
      buckets[idx].hSin += Math.sin(rad) * weight;
      buckets[idx].hCos += Math.cos(rad) * weight;
      buckets[idx].s += s * weight;
    }

    const isLightIcon = opaqueCount > 0 && veryLightCount / opaqueCount > 0.7;

    let winner = null;
    for (const b of buckets) {
      if (b.w > 0 && (!winner || b.w > winner.w)) winner = b;
    }

    let result;
    if (winner) {
      const meanH = ((Math.atan2(winner.hSin, winner.hCos) * 180) / Math.PI + 360) % 360;
      const meanS = winner.s / winner.w;
      result = buildPalette(meanH, meanS, isLightIcon);
    } else {
      const svgFallback = filePath.endsWith('.svg') ? fallbackFromSvgText(filePath) : null;
      result = svgFallback
        ? buildPalette(svgFallback.h, svgFallback.s, isLightIcon)
        : buildPalette(hashHue(seed || iconUrl), 0.48, isLightIcon);
    }

    cache.set(key, result);
    return result;
  } catch {
    const svgFallback = filePath.endsWith('.svg') ? fallbackFromSvgText(filePath) : null;
    const result = svgFallback
      ? buildPalette(svgFallback.h, svgFallback.s, false)
      : fallback;
    cache.set(key, result);
    return result;
  }
}

export function brandBannerStyle(palette) {
  return [
    `--fp-l1:${palette.lightBg1}`,
    `--fp-l2:${palette.lightBg2}`,
    `--fp-lo:${palette.lightOrb}`,
    `--fp-d1:${palette.darkBg1}`,
    `--fp-d2:${palette.darkBg2}`,
    `--fp-do:${palette.darkOrb}`,
    `--fp-glow:${palette.glow}`,
  ].join(';');
}
