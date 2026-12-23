import { deflateSync } from "node:zlib";

/**
 * Minimal PNG encoder plus a synthetic "rendered screen" generator.
 *
 * V5 fixtures used a 1x1 PNG, which is why its pixel gates could only ever
 * check magic bytes. V8 measures luminance, contrast, perceptual distinctness,
 * and RTL mirroring, so fixtures must produce images that actually carry those
 * properties. Everything here is deterministic for a given seed.
 */

function crc32(buffer) {
  let crc = 0xffffffff;
  for (const byte of buffer) {
    crc ^= byte;
    for (let bit = 0; bit < 8; bit += 1) crc = (crc >>> 1) ^ (crc & 1 ? 0xedb88320 : 0);
  }
  return (crc ^ 0xffffffff) >>> 0;
}

function chunk(type, data) {
  const length = Buffer.alloc(4);
  length.writeUInt32BE(data.length, 0);
  const body = Buffer.concat([Buffer.from(type, "ascii"), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body), 0);
  return Buffer.concat([length, body, crc]);
}

/** Encodes an 8-bit RGB buffer (width * height * 3) as a non-interlaced PNG. */
export function encodeRgbPng(width, height, rgb) {
  if (rgb.length !== width * height * 3) throw new Error("rgb buffer length does not match dimensions");
  const header = Buffer.alloc(13);
  header.writeUInt32BE(width, 0);
  header.writeUInt32BE(height, 4);
  header[8] = 8;
  header[9] = 2;
  header[10] = 0;
  header[11] = 0;
  header[12] = 0;
  const raw = Buffer.alloc(height * (1 + (width * 3)));
  for (let row = 0; row < height; row += 1) {
    const target = row * (1 + (width * 3));
    raw[target] = 0;
    rgb.copy(raw, target + 1, row * width * 3, (row + 1) * width * 3);
  }
  return Buffer.concat([
    Buffer.from("89504e470d0a1a0a", "hex"),
    chunk("IHDR", header),
    chunk("IDAT", deflateSync(raw, { level: 9 })),
    chunk("IEND", Buffer.alloc(0)),
  ]);
}

/** Encodes an 8-bit RGBA buffer (width * height * 4) as a non-interlaced PNG. */
export function encodeRgbaPng(width, height, rgba) {
  if (rgba.length !== width * height * 4) throw new Error("rgba buffer length does not match dimensions");
  const header = Buffer.alloc(13);
  header.writeUInt32BE(width, 0);
  header.writeUInt32BE(height, 4);
  header[8] = 8;
  header[9] = 6;
  const raw = Buffer.alloc(height * (1 + (width * 4)));
  for (let row = 0; row < height; row += 1) {
    const target = row * (1 + (width * 4));
    raw[target] = 0;
    rgba.copy(raw, target + 1, row * width * 4, (row + 1) * width * 4);
  }
  return Buffer.concat([
    Buffer.from("89504e470d0a1a0a", "hex"),
    chunk("IHDR", header),
    chunk("IDAT", deflateSync(raw, { level: 9 })),
    chunk("IEND", Buffer.alloc(0)),
  ]);
}

/**
 * A PNG whose inflated pixel payload is entirely zero bytes: fully transparent,
 * which is what a blank or failed capture actually produces.
 */
export function encodeZeroFilledPng(width, height) {
  return encodeRgbaPng(width, height, Buffer.alloc(width * height * 4, 0));
}

/** A PNG that is one flat colour, used to prove the uniform-field gate fires. */
export function encodeFlatPng(width, height, [r, g, b]) {
  const rgb = Buffer.alloc(width * height * 3);
  for (let index = 0; index < width * height; index += 1) {
    rgb[index * 3] = r;
    rgb[(index * 3) + 1] = g;
    rgb[(index * 3) + 2] = b;
  }
  return encodeRgbPng(width, height, rgb);
}

function mulberry32(seed) {
  let state = seed >>> 0;
  return () => {
    state = (state + 0x6d2b79f5) >>> 0;
    let value = state;
    value = Math.imul(value ^ (value >>> 15), value | 1);
    value ^= value + Math.imul(value ^ (value >>> 7), value | 61);
    return ((value ^ (value >>> 14)) >>> 0) / 4_294_967_296;
  };
}

const PALETTES = Object.freeze({
  light: Object.freeze({
    background: [247, 247, 249],
    ink: [22, 22, 26],
    secondary: [128, 128, 134],
    accent: [203, 38, 84],
    surface: [232, 232, 238],
  }),
  dark: Object.freeze({
    background: [14, 14, 18],
    ink: [238, 238, 244],
    secondary: [124, 124, 132],
    accent: [246, 118, 152],
    surface: [32, 32, 40],
  }),
});

/**
 * Renders a deterministic, screen-like composition: a title band, a content
 * surface, ragged text runs, and an accent action. Runs are anchored to the
 * leading edge, so `layoutDirection: "rtl"` produces a genuinely mirrored
 * horizontal ink distribution rather than the same arrangement relabeled.
 */
export function encodeSyntheticScreenPng({
  width = 390,
  height = 844,
  colorScheme = "light",
  layoutDirection = "ltr",
  seed = 1,
} = {}) {
  const palette = PALETTES[colorScheme];
  if (!palette) throw new Error("colorScheme must be light or dark");
  const rgb = Buffer.alloc(width * height * 3);
  const random = mulberry32(seed);

  const put = (x, y, [r, g, b]) => {
    if (x < 0 || y < 0 || x >= width || y >= height) return;
    const offset = ((y * width) + x) * 3;
    rgb[offset] = r;
    rgb[offset + 1] = g;
    rgb[offset + 2] = b;
  };
  const fillRect = (x, y, w, h, color) => {
    for (let row = y; row < y + h; row += 1) {
      for (let column = x; column < x + w; column += 1) put(column, row, color);
    }
  };

  fillRect(0, 0, width, height, palette.background);

  const margin = Math.round(width * 0.06);
  const contentWidth = width - (margin * 2);

  // Seed-driven structural variance so that two captures representing two
  // different states are perceptually distinguishable, not merely re-encoded.
  const titleFactor = 0.4 + (random() * 0.45);
  const titleTop = 0.05 + (random() * 0.06);
  const surfaceTopFactor = 0.15 + (random() * 0.08);
  const surfaceHeightFactor = 0.36 + (random() * 0.22);
  const cardCount = 1 + Math.floor(random() * 3);
  const accentTop = 0.78 + (random() * 0.1);
  const accentFactor = 0.45 + (random() * 0.45);

  // Title band: a wide high-contrast run anchored to the leading edge.
  fillRect(margin, Math.round(height * titleTop), Math.round(contentWidth * titleFactor), Math.round(height * 0.035), palette.ink);

  // Content surface with ragged secondary text runs.
  const surfaceTop = Math.round(height * surfaceTopFactor);
  const surfaceHeight = Math.round(height * surfaceHeightFactor);
  fillRect(margin, surfaceTop, contentWidth, surfaceHeight, palette.surface);

  const lineHeight = Math.max(6, Math.round(height * 0.022));
  const cardHeight = Math.floor(surfaceHeight / cardCount);
  for (let card = 0; card < cardCount; card += 1) {
    const cardTop = surfaceTop + (card * cardHeight);
    let cursorY = cardTop + lineHeight;
    const indent = margin + lineHeight + Math.round(random() * lineHeight * 2);
    while (cursorY + (lineHeight * 2) < cardTop + cardHeight) {
      const runWidth = Math.round(contentWidth * (0.28 + (random() * 0.58)));
      fillRect(indent, cursorY, runWidth, Math.round(lineHeight * 0.55), palette.ink);
      cursorY += lineHeight * 2;
    }
    if (card + 1 < cardCount) {
      fillRect(margin, cardTop + cardHeight - 2, contentWidth, 2, palette.secondary);
    }
  }

  // Secondary metadata column, deliberately narrow and leading-anchored.
  fillRect(
    margin + lineHeight,
    Math.round(height * (surfaceTopFactor + surfaceHeightFactor + 0.02)),
    Math.round(contentWidth * (0.2 + (random() * 0.25))),
    lineHeight,
    palette.secondary,
  );

  // Primary action: a wide accent bar near the bottom.
  fillRect(margin, Math.round(height * accentTop), Math.round(contentWidth * accentFactor), Math.round(height * 0.055), palette.accent);

  if (layoutDirection === "rtl") {
    const mirrored = Buffer.alloc(rgb.length);
    for (let row = 0; row < height; row += 1) {
      for (let column = 0; column < width; column += 1) {
        const source = ((row * width) + column) * 3;
        const target = ((row * width) + (width - 1 - column)) * 3;
        mirrored[target] = rgb[source];
        mirrored[target + 1] = rgb[source + 1];
        mirrored[target + 2] = rgb[source + 2];
      }
    }
    return encodeRgbPng(width, height, mirrored);
  }
  return encodeRgbPng(width, height, rgb);
}
