import { inflateSync } from "node:zlib";

/**
 * Dependency-free PNG decoding and perceptual measurement.
 *
 * This module exists so that NextGen V8 can compute design facts from real
 * pixels instead of accepting a claimant's assertion about them. Every export
 * is pure and synchronous; nothing here reads the filesystem, and nothing here
 * can certify a target on its own.
 */

export const IMAGE_METRICS_CLASSIFICATION = "COMPUTED_PIXEL_MEASUREMENT";

const PNG_SIGNATURE = Buffer.from("89504e470d0a1a0a", "hex");
const MAX_INFLATED_BYTES = 256 * 1024 * 1024;
const MAX_PIXELS = 40_000_000;

const CHANNELS_BY_COLOR_TYPE = Object.freeze({ 0: 1, 2: 3, 3: 1, 4: 2, 6: 4 });
const VALID_BIT_DEPTHS_BY_COLOR_TYPE = Object.freeze({
  0: [1, 2, 4, 8, 16],
  2: [8, 16],
  3: [1, 2, 4, 8],
  4: [8, 16],
  6: [8, 16],
});

function crc32(buffer) {
  let crc = 0xffffffff;
  for (const byte of buffer) {
    crc ^= byte;
    for (let bit = 0; bit < 8; bit += 1) crc = (crc >>> 1) ^ (crc & 1 ? 0xedb88320 : 0);
  }
  return (crc ^ 0xffffffff) >>> 0;
}

function paeth(a, b, c) {
  const p = a + b - c;
  const pa = Math.abs(p - a);
  const pb = Math.abs(p - b);
  const pc = Math.abs(p - c);
  if (pa <= pb && pa <= pc) return a;
  return pb <= pc ? b : c;
}

function unfilter(raw, height, bytesPerRow, bytesPerPixel) {
  const output = Buffer.alloc(height * bytesPerRow);
  let sourceOffset = 0;
  for (let row = 0; row < height; row += 1) {
    const filterType = raw[sourceOffset];
    sourceOffset += 1;
    const target = row * bytesPerRow;
    const previous = target - bytesPerRow;
    raw.copy(output, target, sourceOffset, sourceOffset + bytesPerRow);
    sourceOffset += bytesPerRow;
    for (let index = 0; index < bytesPerRow; index += 1) {
      const position = target + index;
      const left = index >= bytesPerPixel ? output[position - bytesPerPixel] : 0;
      const up = row > 0 ? output[previous + index] : 0;
      const upLeft = row > 0 && index >= bytesPerPixel ? output[previous + index - bytesPerPixel] : 0;
      switch (filterType) {
        case 0: break;
        case 1: output[position] = (output[position] + left) & 0xff; break;
        case 2: output[position] = (output[position] + up) & 0xff; break;
        case 3: output[position] = (output[position] + ((left + up) >> 1)) & 0xff; break;
        case 4: output[position] = (output[position] + paeth(left, up, upLeft)) & 0xff; break;
        default: throw new Error(`unsupported PNG filter type ${filterType} on row ${row}`);
      }
    }
  }
  return output;
}

function sampleReader(unfiltered, bytesPerRow, bitDepth, channels) {
  if (bitDepth === 8) {
    return (row, column, channel) => unfiltered[(row * bytesPerRow) + (column * channels) + channel];
  }
  if (bitDepth === 16) {
    return (row, column, channel) => unfiltered[(row * bytesPerRow) + (((column * channels) + channel) * 2)];
  }
  const scale = 255 / ((1 << bitDepth) - 1);
  return (row, column, channel) => {
    const bitPosition = ((column * channels) + channel) * bitDepth;
    const byte = unfiltered[(row * bytesPerRow) + (bitPosition >> 3)];
    const shift = 8 - bitDepth - (bitPosition & 7);
    return Math.round(((byte >> shift) & ((1 << bitDepth) - 1)) * scale);
  };
}

/**
 * Decodes a non-interlaced PNG into 8-bit RGBA. Interlaced images are rejected
 * rather than silently approximated, because a partial decode would produce
 * misleading measurements.
 */
export function decodePng(buffer) {
  if (!Buffer.isBuffer(buffer)) throw new TypeError("decodePng requires a Buffer");
  if (buffer.length < 45 || !buffer.subarray(0, 8).equals(PNG_SIGNATURE)) {
    throw new Error("buffer is not a PNG: signature mismatch");
  }
  let cursor = 8;
  let header = null;
  let palette = null;
  let paletteAlpha = null;
  let sawIend = false;
  const idat = [];
  while (cursor + 12 <= buffer.length) {
    const length = buffer.readUInt32BE(cursor);
    if (length > buffer.length) throw new Error("PNG chunk length exceeds file size");
    const chunkStart = cursor + 8;
    const chunkEnd = chunkStart + length;
    if (chunkEnd + 4 > buffer.length) throw new Error("truncated PNG chunk");
    const type = buffer.subarray(cursor + 4, cursor + 8).toString("ascii");
    if (buffer.readUInt32BE(chunkEnd) !== crc32(buffer.subarray(cursor + 4, chunkEnd))) {
      throw new Error(`PNG chunk ${type} failed its CRC-32 check`);
    }
    const data = buffer.subarray(chunkStart, chunkEnd);
    if (type === "IHDR") {
      if (header || length !== 13) throw new Error("PNG IHDR chunk is missing or malformed");
      header = {
        width: data.readUInt32BE(0),
        height: data.readUInt32BE(4),
        bitDepth: data[8],
        colorType: data[9],
        compression: data[10],
        filter: data[11],
        interlace: data[12],
      };
      if (header.width === 0 || header.height === 0) throw new Error("PNG dimensions must be non-zero");
      if (header.width * header.height > MAX_PIXELS) throw new Error("PNG exceeds the supported pixel budget");
      if (header.compression !== 0 || header.filter !== 0) throw new Error("unsupported PNG compression or filter method");
      if (header.interlace !== 0) throw new Error("interlaced PNG images are not supported for pixel measurement");
      const allowedDepths = VALID_BIT_DEPTHS_BY_COLOR_TYPE[header.colorType];
      if (!allowedDepths) throw new Error(`unsupported PNG color type ${header.colorType}`);
      if (!allowedDepths.includes(header.bitDepth)) {
        throw new Error(`unsupported PNG bit depth ${header.bitDepth} for color type ${header.colorType}`);
      }
    } else if (type === "PLTE") {
      if (!header) throw new Error("PNG PLTE precedes IHDR");
      if (length === 0 || length % 3 !== 0) throw new Error("PNG PLTE length must be a non-zero multiple of three");
      palette = data;
    } else if (type === "tRNS") {
      if (!header) throw new Error("PNG tRNS precedes IHDR");
      if (header.colorType === 3) paletteAlpha = data;
    } else if (type === "IDAT") {
      if (!header) throw new Error("PNG IDAT precedes IHDR");
      idat.push(data);
    } else if (type === "IEND") {
      if (!header || length !== 0 || sawIend) throw new Error("PNG IEND chunk is malformed");
      sawIend = true;
      cursor = chunkEnd + 4;
      break;
    }
    cursor = chunkEnd + 4;
  }
  if (!header) throw new Error("PNG is missing its IHDR chunk");
  if (!sawIend) throw new Error("PNG is missing its IEND chunk");
  if (idat.length === 0) throw new Error("PNG contains no IDAT image data");
  if (header.colorType === 3 && !palette) throw new Error("indexed PNG is missing its palette");

  const inflated = inflateSync(Buffer.concat(idat), { maxOutputLength: MAX_INFLATED_BYTES });
  const channels = CHANNELS_BY_COLOR_TYPE[header.colorType];
  const bytesPerRow = Math.ceil((header.width * channels * header.bitDepth) / 8);
  const bytesPerPixel = Math.max(1, Math.ceil((channels * header.bitDepth) / 8));
  const expected = header.height * (bytesPerRow + 1);
  if (inflated.length < expected) throw new Error("PNG image data is shorter than its declared dimensions");

  const unfiltered = unfilter(inflated, header.height, bytesPerRow, bytesPerPixel);
  const read = sampleReader(unfiltered, bytesPerRow, header.bitDepth, channels);
  const pixels = new Uint8Array(header.width * header.height * 4);
  const paletteEntries = palette ? palette.length / 3 : 0;

  for (let row = 0; row < header.height; row += 1) {
    for (let column = 0; column < header.width; column += 1) {
      const target = ((row * header.width) + column) * 4;
      let r = 0;
      let g = 0;
      let b = 0;
      let a = 255;
      if (header.colorType === 0) {
        r = read(row, column, 0);
        g = r;
        b = r;
      } else if (header.colorType === 4) {
        r = read(row, column, 0);
        g = r;
        b = r;
        a = read(row, column, 1);
      } else if (header.colorType === 2) {
        r = read(row, column, 0);
        g = read(row, column, 1);
        b = read(row, column, 2);
      } else if (header.colorType === 6) {
        r = read(row, column, 0);
        g = read(row, column, 1);
        b = read(row, column, 2);
        a = read(row, column, 3);
      } else {
        const index = read(row, column, 0);
        if (index >= paletteEntries) throw new Error("indexed PNG references a palette entry that does not exist");
        r = palette[index * 3];
        g = palette[(index * 3) + 1];
        b = palette[(index * 3) + 2];
        a = paletteAlpha && index < paletteAlpha.length ? paletteAlpha[index] : 255;
      }
      pixels[target] = r;
      pixels[target + 1] = g;
      pixels[target + 2] = b;
      pixels[target + 3] = a;
    }
  }

  return {
    width: header.width,
    height: header.height,
    colorType: header.colorType,
    bitDepth: header.bitDepth,
    pixels,
  };
}

function linearizeChannel(value) {
  const channel = value / 255;
  return channel <= 0.040_45 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4;
}

/** WCAG 2.2 relative luminance for an 8-bit sRGB triple. */
export function relativeLuminance(r, g, b) {
  return (0.2126 * linearizeChannel(r)) + (0.7152 * linearizeChannel(g)) + (0.0722 * linearizeChannel(b));
}

/** WCAG 2.2 contrast ratio between two relative luminance values. */
export function contrastRatio(first, second) {
  const lighter = Math.max(first, second);
  const darker = Math.min(first, second);
  return (lighter + 0.05) / (darker + 0.05);
}

function compositeOverWhite(pixels, offset) {
  const alpha = pixels[offset + 3] / 255;
  return [
    Math.round((pixels[offset] * alpha) + (255 * (1 - alpha))),
    Math.round((pixels[offset + 1] * alpha) + (255 * (1 - alpha))),
    Math.round((pixels[offset + 2] * alpha) + (255 * (1 - alpha))),
  ];
}

function percentile(sortedCounts, total, fraction) {
  const goal = total * fraction;
  let seen = 0;
  for (let bucket = 0; bucket < sortedCounts.length; bucket += 1) {
    seen += sortedCounts[bucket];
    if (seen >= goal) return bucket / (sortedCounts.length - 1);
  }
  return 1;
}

/**
 * Measures the appearance and legibility characteristics a reviewer claims to
 * have observed. `estimatedTextContrast` compares the dominant light and dark
 * luminance populations, which approximates foreground-on-background contrast
 * without needing glyph recognition.
 */
export function imageStatistics(image) {
  const { pixels, width, height } = image;
  const total = width * height;
  const buckets = new Float64Array(64);
  const counts = new Uint32Array(64);
  let luminanceSum = 0;
  let opaqueCount = 0;

  for (let index = 0; index < total; index += 1) {
    const offset = index * 4;
    const [r, g, b] = compositeOverWhite(pixels, offset);
    const luminance = relativeLuminance(r, g, b);
    luminanceSum += luminance;
    if (pixels[offset + 3] > 8) opaqueCount += 1;
    const bucket = Math.min(63, Math.max(0, Math.round(luminance * 63)));
    counts[bucket] += 1;
    buckets[bucket] += luminance;
  }

  let dominantBucket = 0;
  for (let bucket = 1; bucket < counts.length; bucket += 1) {
    if (counts[bucket] > counts[dominantBucket]) dominantBucket = bucket;
  }
  const dominantLuminance = counts[dominantBucket] > 0 ? buckets[dominantBucket] / counts[dominantBucket] : 0;

  // The most distant sufficiently-populated population approximates foreground
  // ink against the dominant background field.
  const significanceFloor = Math.max(1, Math.floor(total * 0.001));
  let contrastBucket = dominantBucket;
  let bestDistance = -1;
  for (let bucket = 0; bucket < counts.length; bucket += 1) {
    if (counts[bucket] < significanceFloor) continue;
    const distance = Math.abs(bucket - dominantBucket);
    if (distance > bestDistance) {
      bestDistance = distance;
      contrastBucket = bucket;
    }
  }
  const contrastLuminance = counts[contrastBucket] > 0 ? buckets[contrastBucket] / counts[contrastBucket] : dominantLuminance;
  const populatedBuckets = counts.reduce((accumulator, value) => accumulator + (value >= significanceFloor ? 1 : 0), 0);

  return {
    classification: IMAGE_METRICS_CLASSIFICATION,
    width,
    height,
    pixelCount: total,
    meanLuminance: luminanceSum / total,
    dominantLuminance,
    contrastLuminance,
    estimatedTextContrast: contrastRatio(dominantLuminance, contrastLuminance),
    p05Luminance: percentile(counts, total, 0.05),
    p95Luminance: percentile(counts, total, 0.95),
    populatedLuminanceBuckets: populatedBuckets,
    opaqueFraction: opaqueCount / total,
    uniform: populatedBuckets <= 1,
  };
}

function grayscaleGrid(image, columns, rows) {
  const grid = new Float64Array(columns * rows);
  const cellWidth = image.width / columns;
  const cellHeight = image.height / rows;
  for (let row = 0; row < rows; row += 1) {
    for (let column = 0; column < columns; column += 1) {
      const startX = Math.floor(column * cellWidth);
      const endX = Math.max(startX + 1, Math.floor((column + 1) * cellWidth));
      const startY = Math.floor(row * cellHeight);
      const endY = Math.max(startY + 1, Math.floor((row + 1) * cellHeight));
      let sum = 0;
      let samples = 0;
      for (let y = startY; y < Math.min(endY, image.height); y += 1) {
        for (let x = startX; x < Math.min(endX, image.width); x += 1) {
          const offset = ((y * image.width) + x) * 4;
          const [r, g, b] = compositeOverWhite(image.pixels, offset);
          sum += relativeLuminance(r, g, b);
          samples += 1;
        }
      }
      grid[(row * columns) + column] = samples > 0 ? sum / samples : 0;
    }
  }
  return grid;
}

/**
 * 128-bit perceptual hash rendered as 32 lowercase hex characters: 64 bits of
 * horizontal neighbour differences plus 64 bits of vertical ones.
 *
 * A single-axis difference hash is blind to purely vertical recomposition — two
 * layouts that stack the same blocks in a different order hash almost
 * identically. Measuring both axes makes the distinctness gate sensitive to real
 * layout change, which is what a redesign claim asserts.
 */
export function perceptualHash(image) {
  const horizontal = grayscaleGrid(image, 9, 8);
  const vertical = grayscaleGrid(image, 8, 9);
  let bits = "";
  for (let row = 0; row < 8; row += 1) {
    for (let column = 0; column < 8; column += 1) {
      bits += horizontal[(row * 9) + column] > horizontal[(row * 9) + column + 1] ? "1" : "0";
    }
  }
  for (let column = 0; column < 8; column += 1) {
    for (let row = 0; row < 8; row += 1) {
      bits += vertical[(row * 8) + column] > vertical[((row + 1) * 8) + column] ? "1" : "0";
    }
  }
  let hex = "";
  for (let index = 0; index < bits.length; index += 4) {
    hex += Number.parseInt(bits.slice(index, index + 4), 2).toString(16);
  }
  return hex;
}

/** Hamming distance between two perceptual hashes of equal length. */
export function hammingDistanceHex(left, right) {
  if (typeof left !== "string" || typeof right !== "string" || left.length !== right.length || left.length === 0) {
    throw new Error("perceptual hashes must be equal-length non-empty hex strings");
  }
  // Validate before any bitwise work: JavaScript coerces NaN to 0 in XOR, so a
  // non-hex character would otherwise be silently treated as a matching nibble.
  if (!/^[0-9a-f]+$/u.test(left) || !/^[0-9a-f]+$/u.test(right)) {
    throw new Error("perceptual hashes must be lowercase hexadecimal");
  }
  let distance = 0;
  for (let index = 0; index < left.length; index += 1) {
    const difference = Number.parseInt(left[index], 16) ^ Number.parseInt(right[index], 16);
    distance += ((difference >> 3) & 1) + ((difference >> 2) & 1) + ((difference >> 1) & 1) + (difference & 1);
  }
  return distance;
}

/**
 * Normalized horizontal ink distribution: per-column deviation from the dominant
 * background luminance. Used to test whether an RTL capture is a genuinely
 * mirrored composition rather than the same LTR layout relabeled.
 *
 * Ink density is deliberately used instead of a horizontal gradient. A
 * forward-difference profile is shifted by one bin under mirroring, so it is not
 * reversal-equivariant and produces false negatives on compositions whose
 * content sits near an edge. Column density maps exactly onto its reverse.
 */
export function columnEnergyProfile(image, bins = 24, options = {}) {
  if (!Number.isInteger(bins) || bins < 4 || bins > 256) throw new Error("bins must be an integer from 4 to 256");
  const rows = 32;
  const grid = grayscaleGrid(image, bins, rows);
  // Callers that already computed statistics pass the background in to avoid a
  // second full-image pass.
  const background = Number.isFinite(options.background)
    ? options.background
    : imageStatistics(image).dominantLuminance;
  const profile = new Float64Array(bins);
  for (let row = 0; row < rows; row += 1) {
    for (let column = 0; column < bins; column += 1) {
      profile[column] += Math.abs(grid[(row * bins) + column] - background);
    }
  }
  const total = profile.reduce((accumulator, value) => accumulator + value, 0);
  // Floating-point residue on a perfectly flat field would otherwise normalize
  // into a uniform profile, which is indistinguishable from real uniform ink.
  if (total < 1e-9) return new Array(bins).fill(0);
  return Array.from(profile, (value) => value / total);
}

/**
 * How asymmetric a horizontal profile is about its own centre line.
 *
 * A composition that is already symmetric cannot evidence layout direction: its
 * mirror is indistinguishable from itself. Callers must check this before
 * drawing any conclusion from `mirrorAdvantage`.
 */
export function profileAsymmetry(profile) {
  if (!Array.isArray(profile) || profile.length === 0) {
    throw new Error("profileAsymmetry requires a non-empty profile");
  }
  const reversed = [...profile].reverse();
  let distance = 0;
  for (let index = 0; index < profile.length; index += 1) {
    distance += Math.abs(profile[index] - reversed[index]);
  }
  return distance;
}

/**
 * Returns how much better `right` matches the horizontal mirror of `left` than
 * it matches `left` directly. Positive values indicate a mirrored composition.
 */
export function mirrorAdvantage(left, right) {
  if (!Array.isArray(left) || !Array.isArray(right) || left.length !== right.length || left.length === 0) {
    throw new Error("mirrorAdvantage requires two equal-length non-empty profiles");
  }
  const reversed = [...right].reverse();
  let directDistance = 0;
  let mirroredDistance = 0;
  for (let index = 0; index < left.length; index += 1) {
    directDistance += Math.abs(left[index] - right[index]);
    mirroredDistance += Math.abs(left[index] - reversed[index]);
  }
  return directDistance - mirroredDistance;
}

/** True when the inflated pixel payload carries no information at all. */
export function isUniformImage(image) {
  return imageStatistics(image).uniform;
}
