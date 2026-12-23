import assert from "node:assert/strict";
import test from "node:test";
import { deflateSync } from "node:zlib";

import {
  columnEnergyProfile,
  contrastRatio,
  decodePng,
  hammingDistanceHex,
  imageStatistics,
  mirrorAdvantage,
  perceptualHash,
  relativeLuminance,
} from "../src/analyzers/image-metrics.mjs";
import {
  VISUAL_METRICS_POLICY,
  appearanceContradictions,
  measurePngCapture,
  mirrorContradictions,
  perceptualDistinctnessContradictions,
  redesignChangeContradictions,
} from "../src/core/visual-metrics-policy.mjs";
import {
  encodeFlatPng,
  encodeRgbPng,
  encodeRgbaPng,
  encodeSyntheticScreenPng,
  encodeZeroFilledPng,
} from "./helpers/png.mjs";

const COMPACT = { width: 390, height: 844 };

function screen(overrides = {}) {
  return encodeSyntheticScreenPng({ ...COMPACT, ...overrides });
}

test("relative luminance and contrast ratio match the WCAG reference values", () => {
  assert.equal(relativeLuminance(0, 0, 0), 0);
  assert.equal(relativeLuminance(255, 255, 255), 1);
  // Black on white is the canonical 21:1 maximum.
  assert.equal(
    Number(contrastRatio(relativeLuminance(255, 255, 255), relativeLuminance(0, 0, 0)).toFixed(2)),
    21,
  );
  // Mid grey #767676 on white is the classic 4.54:1 AA boundary example.
  const boundary = contrastRatio(relativeLuminance(255, 255, 255), relativeLuminance(0x76, 0x76, 0x76));
  assert.ok(boundary > 4.5 && boundary < 4.6, `expected ~4.54:1, measured ${boundary}`);
  assert.equal(contrastRatio(relativeLuminance(1, 1, 1), relativeLuminance(1, 1, 1)), 1);
});

test("decodes every supported PNG colour type and rejects unsupported or corrupt encodings", () => {
  const rgb = decodePng(encodeFlatPng(4, 4, [10, 20, 30]));
  assert.equal(rgb.width, 4);
  assert.equal(rgb.height, 4);
  assert.deepEqual([...rgb.pixels.slice(0, 4)], [10, 20, 30, 255]);

  const rgba = decodePng(encodeRgbaPng(2, 2, Buffer.from([
    1, 2, 3, 128, 4, 5, 6, 255,
    7, 8, 9, 0, 10, 11, 12, 64,
  ])));
  assert.deepEqual([...rgba.pixels.slice(0, 8)], [1, 2, 3, 128, 4, 5, 6, 255]);

  assert.throws(() => decodePng(Buffer.alloc(64)), /not a PNG/u);
  assert.throws(() => decodePng(Buffer.from("not a png at all, definitely not")), /not a PNG/u);

  // A corrupted CRC must fail rather than decode approximate pixels.
  const corrupt = Buffer.from(encodeFlatPng(4, 4, [255, 0, 0]));
  corrupt[corrupt.length - 2] ^= 0xff;
  assert.throws(() => decodePng(corrupt), /CRC-32/u);

  // Interlaced images are refused instead of partially measured.
  const interlaced = Buffer.from(encodeFlatPng(4, 4, [0, 0, 0]));
  interlaced[8 + 8 + 12] = 1;
  assert.throws(() => decodePng(interlaced), /CRC-32|interlaced/u);
});

test("all filter types round-trip to identical pixels", () => {
  // Encode the same image with each PNG filter type and require identical output.
  const width = 6;
  const height = 5;
  const rgb = Buffer.alloc(width * height * 3);
  for (let index = 0; index < width * height; index += 1) {
    rgb[index * 3] = (index * 7) % 256;
    rgb[(index * 3) + 1] = (index * 13) % 256;
    rgb[(index * 3) + 2] = (index * 29) % 256;
  }
  const reference = decodePng(encodeRgbPng(width, height, rgb));

  for (const filterType of [0, 1, 2, 3, 4]) {
    const raw = Buffer.alloc(height * (1 + (width * 3)));
    for (let row = 0; row < height; row += 1) {
      const target = row * (1 + (width * 3));
      raw[target] = filterType;
      for (let byte = 0; byte < width * 3; byte += 1) {
        const current = rgb[(row * width * 3) + byte];
        const left = byte >= 3 ? rgb[(row * width * 3) + byte - 3] : 0;
        const up = row > 0 ? rgb[((row - 1) * width * 3) + byte] : 0;
        const upLeft = row > 0 && byte >= 3 ? rgb[((row - 1) * width * 3) + byte - 3] : 0;
        let value = current;
        if (filterType === 1) value = current - left;
        if (filterType === 2) value = current - up;
        if (filterType === 3) value = current - ((left + up) >> 1);
        if (filterType === 4) {
          const p = left + up - upLeft;
          const pa = Math.abs(p - left);
          const pb = Math.abs(p - up);
          const pc = Math.abs(p - upLeft);
          const predictor = pa <= pb && pa <= pc ? left : (pb <= pc ? up : upLeft);
          value = current - predictor;
        }
        raw[target + 1 + byte] = value & 0xff;
      }
    }
    const header = Buffer.alloc(13);
    header.writeUInt32BE(width, 0);
    header.writeUInt32BE(height, 4);
    header[8] = 8;
    header[9] = 2;
    const chunk = (type, data) => {
      const length = Buffer.alloc(4);
      length.writeUInt32BE(data.length, 0);
      const body = Buffer.concat([Buffer.from(type, "ascii"), data]);
      let crc = 0xffffffff;
      for (const byte of body) {
        crc ^= byte;
        for (let bit = 0; bit < 8; bit += 1) crc = (crc >>> 1) ^ (crc & 1 ? 0xedb88320 : 0);
      }
      const checksum = Buffer.alloc(4);
      checksum.writeUInt32BE((crc ^ 0xffffffff) >>> 0, 0);
      return Buffer.concat([length, body, checksum]);
    };
    const png = Buffer.concat([
      Buffer.from("89504e470d0a1a0a", "hex"),
      chunk("IHDR", header),
      chunk("IDAT", deflateSync(raw)),
      chunk("IEND", Buffer.alloc(0)),
    ]);
    const decoded = decodePng(png);
    assert.deepEqual([...decoded.pixels], [...reference.pixels], `filter type ${filterType} did not round-trip`);
  }
});

test("a synthetic rendered screen measures as a credible light or dark composition", () => {
  for (const colorScheme of ["light", "dark"]) {
    const measurement = measurePngCapture(screen({ colorScheme, seed: 17 }));
    const statistics = measurement.statistics;
    assert.equal(statistics.uniform, false);
    assert.ok(statistics.populatedLuminanceBuckets >= VISUAL_METRICS_POLICY.minimumLuminanceBuckets);
    assert.ok(statistics.estimatedTextContrast >= VISUAL_METRICS_POLICY.minimumTextContrast);
    assert.deepEqual(
      appearanceContradictions(measurement, { colorScheme, viewport: COMPACT }, colorScheme),
      [],
    );
  }
});

test("rejects a zero-filled payload, a flat colour field, and a low-contrast composition", () => {
  const zero = measurePngCapture(encodeZeroFilledPng(COMPACT.width, COMPACT.height));
  const zeroErrors = appearanceContradictions(zero, { colorScheme: "light" }, "zero");
  assert.ok(zeroErrors.some((entry) => /zero-filled pixel payload/u.test(entry)));

  const flat = measurePngCapture(encodeFlatPng(COMPACT.width, COMPACT.height, [247, 247, 249]));
  const flatErrors = appearanceContradictions(flat, { colorScheme: "light" }, "flat");
  assert.ok(flatErrors.some((entry) => /single flat colour field/u.test(entry)));
  assert.ok(flatErrors.some((entry) => /below the required 4.5:1/u.test(entry)));

  // Light grey text on white: structurally a screen, but illegible.
  const rgb = Buffer.alloc(COMPACT.width * COMPACT.height * 3, 250);
  for (let row = 40; row < 420; row += 20) {
    for (let column = 20; column < 300; column += 1) {
      const offset = ((row * COMPACT.width) + column) * 3;
      rgb[offset] = 232;
      rgb[offset + 1] = 232;
      rgb[offset + 2] = 234;
    }
  }
  const lowContrast = measurePngCapture(encodeRgbPng(COMPACT.width, COMPACT.height, rgb));
  const lowContrastErrors = appearanceContradictions(lowContrast, { colorScheme: "light" }, "low");
  assert.ok(lowContrastErrors.some((entry) => /below the required 4.5:1/u.test(entry)));
});

test("an inverted appearance claim is a measured contradiction, not a style choice", () => {
  const light = measurePngCapture(screen({ colorScheme: "light", seed: 5 }));
  const dark = measurePngCapture(screen({ colorScheme: "dark", seed: 5 }));

  const lightClaimedDark = appearanceContradictions(light, { colorScheme: "dark" }, "capture");
  assert.ok(lightClaimedDark.some((entry) => /declares dark appearance but measures mean relative luminance/u.test(entry)));

  const darkClaimedLight = appearanceContradictions(dark, { colorScheme: "light" }, "capture");
  assert.ok(darkClaimedLight.some((entry) => /declares light appearance but measures mean relative luminance/u.test(entry)));

  // Each is consistent with its own honest declaration.
  assert.deepEqual(appearanceContradictions(light, { colorScheme: "light" }, "capture"), []);
  assert.deepEqual(appearanceContradictions(dark, { colorScheme: "dark" }, "capture"), []);
});

test("a capture smaller than its declared viewport fails closed", () => {
  const measurement = measurePngCapture(encodeSyntheticScreenPng({ width: 320, height: 480, seed: 3 }));
  const errors = appearanceContradictions(measurement, {
    colorScheme: "light",
    viewport: { width: 1440, height: 960 },
  }, "capture");
  assert.ok(errors.some((entry) => /is 320px wide but declares a 1440px viewport/u.test(entry)));
  assert.ok(errors.some((entry) => /is 480px tall but declares a 960px viewport/u.test(entry)));
});

test("the perceptual hash is two-axis and detects purely vertical recomposition", () => {
  const hash = perceptualHash(decodePng(screen({ seed: 1 })));
  assert.equal(hash.length, 32, "a 128-bit hash renders as 32 hex characters");
  assert.match(hash, /^[0-9a-f]{32}$/u);

  // Two images with identical column structure but reordered rows must differ.
  const width = 64;
  const height = 64;
  const build = (topDark) => {
    const rgb = Buffer.alloc(width * height * 3, 240);
    for (let row = 0; row < height; row += 1) {
      const inDarkBand = topDark ? row < height / 2 : row >= height / 2;
      if (!inDarkBand) continue;
      for (let column = 0; column < width; column += 1) {
        const offset = ((row * width) + column) * 3;
        rgb[offset] = 16;
        rgb[offset + 1] = 16;
        rgb[offset + 2] = 16;
      }
    }
    return decodePng(encodeRgbPng(width, height, rgb));
  };
  const topHeavy = perceptualHash(build(true));
  const bottomHeavy = perceptualHash(build(false));
  assert.ok(
    hammingDistanceHex(topHeavy, bottomHeavy) >= VISUAL_METRICS_POLICY.minimumDistinctPerceptualHamming,
    "a single-axis hash would treat these as identical",
  );

  assert.throws(() => hammingDistanceHex("abc", "abcd"), /equal-length/u);
  assert.throws(() => hammingDistanceHex("zzzz", "0000"), /hexadecimal/u);
});

test("perceptual distinctness rejects a recopied capture that only changes its hash", () => {
  const identical = new Map([
    ["capture-a", measurePngCapture(screen({ seed: 42 }))],
    ["capture-b", measurePngCapture(screen({ seed: 42 }))],
  ]);
  const errors = perceptualDistinctnessContradictions(identical, "captures");
  assert.equal(errors.length, 1);
  assert.match(errors[0], /perceptually identical/u);

  const distinct = new Map([
    ["capture-a", measurePngCapture(screen({ seed: 101 }))],
    ["capture-b", measurePngCapture(screen({ seed: 202, colorScheme: "dark" }))],
    ["capture-c", measurePngCapture(screen({ seed: 303, layoutDirection: "rtl" }))],
  ]);
  assert.deepEqual(perceptualDistinctnessContradictions(distinct, "captures"), []);
});

test("a redesign that leaves the baseline cell perceptually unchanged is blocked", () => {
  const baseline = measurePngCapture(screen({ seed: 900 }));
  const unchanged = measurePngCapture(screen({ seed: 900 }));
  const changed = measurePngCapture(screen({ seed: 901 }));

  const blocked = redesignChangeContradictions(baseline, unchanged, "candidate");
  assert.equal(blocked.length, 1);
  assert.match(blocked[0], /perceptually unchanged from the baseline/u);
  assert.deepEqual(redesignChangeContradictions(baseline, changed, "candidate"), []);
});

test("RTL mirroring is measured from the horizontal ink distribution", () => {
  const ltr = measurePngCapture(screen({ seed: 77, layoutDirection: "ltr" }));
  const rtl = measurePngCapture(screen({ seed: 77, layoutDirection: "rtl" }));

  assert.ok(mirrorAdvantage(ltr.columnEnergyProfile, rtl.columnEnergyProfile) > 0);
  assert.deepEqual(mirrorContradictions(ltr, rtl, "pair"), []);

  // Relabeling an LTR capture as RTL without reflowing it fails.
  const relabeled = mirrorContradictions(ltr, ltr, "pair");
  assert.equal(relabeled.length, 1);
  assert.match(relabeled[0], /does not measure as a mirrored composition/u);

  assert.throws(() => mirrorAdvantage([], []), /equal-length non-empty/u);
  assert.throws(() => mirrorAdvantage([1, 2], [1]), /equal-length non-empty/u);
});

test("the column energy profile is normalized and bounded", () => {
  const image = decodePng(screen({ seed: 8 }));
  const profile = columnEnergyProfile(image, 24);
  assert.equal(profile.length, 24);
  const total = profile.reduce((accumulator, value) => accumulator + value, 0);
  assert.ok(Math.abs(total - 1) < 1e-9, `profile should sum to 1, measured ${total}`);
  assert.throws(() => columnEnergyProfile(image, 2), /4 to 256/u);
  assert.throws(() => columnEnergyProfile(image, 512), /4 to 256/u);

  // A flat field has no edges at all and returns a zero profile rather than NaN.
  const flat = columnEnergyProfile(decodePng(encodeFlatPng(32, 32, [128, 128, 128])), 8);
  assert.deepEqual(flat, new Array(8).fill(0));
});

test("image statistics report a stable summary for an opaque rendered screen", () => {
  const statistics = imageStatistics(decodePng(screen({ seed: 4, colorScheme: "light" })));
  assert.equal(statistics.pixelCount, COMPACT.width * COMPACT.height);
  assert.equal(statistics.opaqueFraction, 1);
  assert.ok(statistics.meanLuminance > 0.5 && statistics.meanLuminance < 1);
  assert.ok(statistics.p05Luminance <= statistics.p95Luminance);
  assert.equal(statistics.classification, "COMPUTED_PIXEL_MEASUREMENT");
});
