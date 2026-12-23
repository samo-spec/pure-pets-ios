import { createHash } from "node:crypto";
import { lstat, open, realpath } from "node:fs/promises";
import path from "node:path";

const SHA256_PATTERN = /^[a-f0-9]{64}$/;
const CONTROL_CHARACTER_PATTERN = /[\u0000-\u001f\u007f]/u;
const PLACEHOLDER_PATTERN = /^(?:x+|n\/?a|na|none|unknown|todo|tbd|placeholder|test|dummy|sample|lorem(?: ipsum)?|fill(?:ed)?(?: text)?|generic(?: prose)?)[.!]?$/iu;

export function isRecord(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

export function hasText(value, maximumLength = 1024) {
  return typeof value === "string"
    && value.length > 0
    && value.length <= maximumLength
    && value.trim() === value
    && !CONTROL_CHARACTER_PATTERN.test(value);
}

export function semanticTokens(value) {
  return String(value ?? "")
    .normalize("NFKC")
    .toLocaleLowerCase("en")
    .replace(/[^\p{L}\p{N}]+/gu, " ")
    .trim()
    .split(/\s+/u)
    .filter((token) => token.length >= 2);
}

export function hasSubstantiveText(value, options = {}) {
  const minimumLength = options.minimumLength ?? 24;
  const maximumLength = options.maximumLength ?? 4096;
  const minimumUniqueTokens = options.minimumUniqueTokens ?? 4;
  if (!hasText(value, maximumLength) || value.length < minimumLength || PLACEHOLDER_PATTERN.test(value)) return false;
  return new Set(semanticTokens(value)).size >= minimumUniqueTokens;
}

export function textSimilarity(left, right) {
  const a = new Set(semanticTokens(left));
  const b = new Set(semanticTokens(right));
  const union = new Set([...a, ...b]);
  if (union.size === 0) return 1;
  let intersection = 0;
  for (const token of a) if (b.has(token)) intersection += 1;
  return intersection / union.size;
}

export function isSha256(value) {
  return typeof value === "string" && SHA256_PATTERN.test(value);
}

export function isStrictIsoTimestamp(value) {
  if (typeof value !== "string") return false;
  const milliseconds = Date.parse(value);
  return Number.isFinite(milliseconds) && new Date(milliseconds).toISOString() === value;
}

export function canonicalize(value) {
  if (Array.isArray(value)) return value.map(canonicalize);
  if (isRecord(value)) {
    return Object.fromEntries(
      Object.keys(value)
        .sort((left, right) => left.localeCompare(right, "en"))
        .map((key) => [key, canonicalize(value[key])]),
    );
  }
  if ([null, "string", "number", "boolean"].includes(value === null ? null : typeof value)) {
    if (typeof value === "number" && !Number.isFinite(value)) {
      throw new TypeError("Canonical JSON cannot contain non-finite numbers");
    }
    return value;
  }
  throw new TypeError(`Canonical JSON cannot contain ${typeof value}`);
}

export function canonicalJson(value) {
  return JSON.stringify(canonicalize(value));
}

export function sha256Bytes(value) {
  return createHash("sha256").update(value).digest("hex");
}

export function sha256Canonical(value) {
  return sha256Bytes(Buffer.from(canonicalJson(value), "utf8"));
}

export function assertSafeRelativePath(value, label = "evidence path") {
  if (!hasText(value, 1024)) throw new Error(`${label} must be a non-empty bounded string`);
  if (value.includes("\\")) throw new Error(`${label} must use POSIX separators`);
  if (path.posix.isAbsolute(value) || /^[A-Za-z]:\//u.test(value)) {
    throw new Error(`${label} must be relative`);
  }
  if (value.startsWith("./") || value.endsWith("/") || value.includes("//")) {
    throw new Error(`${label} must be normalized`);
  }
  const segments = value.split("/");
  if (segments.some((segment) => segment === "" || segment === "." || segment === "..")) {
    throw new Error(`${label} contains traversal or an empty segment`);
  }
  if (path.posix.normalize(value) !== value) throw new Error(`${label} must be normalized`);
  return value;
}

export function isWithin(rootPath, candidatePath) {
  const relative = path.relative(path.resolve(rootPath), path.resolve(candidatePath));
  return relative === ""
    || (relative !== ".." && !relative.startsWith(`..${path.sep}`) && !path.isAbsolute(relative));
}

export async function resolveRegularFile(rootPath, relativeValue) {
  if (!hasText(rootPath, 8192)) throw new Error("evidence root must be a path string");
  const relativePath = assertSafeRelativePath(relativeValue);
  const rootAbsolute = path.resolve(rootPath);
  const rootMetadata = await lstat(rootAbsolute);
  if (!rootMetadata.isDirectory() || rootMetadata.isSymbolicLink()) {
    throw new Error("evidence root must be a real directory, not a symbolic link");
  }
  const rootRealPath = await realpath(rootAbsolute);
  let cursor = rootAbsolute;
  const segments = relativePath.split("/");
  for (const [index, segment] of segments.entries()) {
    cursor = path.join(cursor, segment);
    const metadata = await lstat(cursor);
    if (metadata.isSymbolicLink()) throw new Error(`symbolic links are forbidden: ${relativePath}`);
    const last = index === segments.length - 1;
    if (!last && !metadata.isDirectory()) throw new Error(`non-directory path segment: ${relativePath}`);
    if (last && !metadata.isFile()) throw new Error(`evidence path is not a regular file: ${relativePath}`);
  }
  const absolutePath = await realpath(cursor);
  if (!isWithin(rootRealPath, absolutePath)) throw new Error(`evidence path escapes its root: ${relativePath}`);
  return { rootRealPath, relativePath, absolutePath };
}

export async function readRegularFile(rootPath, relativeValue, options = {}) {
  const maximumBytes = options.maximumBytes ?? 64 * 1024 * 1024;
  if (!Number.isSafeInteger(maximumBytes) || maximumBytes < 1) {
    throw new Error("maximumBytes must be a positive safe integer");
  }
  const resolved = await resolveRegularFile(rootPath, relativeValue);
  const handle = await open(resolved.absolutePath, "r");
  try {
    const before = await handle.stat();
    if (!before.isFile()) throw new Error(`evidence path is not a regular file: ${resolved.relativePath}`);
    if (before.size > maximumBytes) throw new Error(`evidence file exceeds ${maximumBytes} bytes: ${resolved.relativePath}`);
    const buffer = await handle.readFile();
    const after = await handle.stat();
    if (before.dev !== after.dev || before.ino !== after.ino || before.size !== after.size || buffer.length !== after.size) {
      throw new Error(`evidence file changed while reading: ${resolved.relativePath}`);
    }
    return {
      ...resolved,
      buffer,
      bytes: buffer.length,
      sha256: sha256Bytes(buffer),
    };
  } finally {
    await handle.close();
  }
}

export async function readRegularJson(rootPath, relativeValue, options = {}) {
  const file = await readRegularFile(rootPath, relativeValue, {
    maximumBytes: options.maximumBytes ?? 2 * 1024 * 1024,
  });
  let value;
  try {
    value = JSON.parse(file.buffer.toString("utf8"));
  } catch (error) {
    throw new Error(`invalid JSON in ${file.relativePath}: ${error instanceof Error ? error.message : String(error)}`);
  }
  if (!isRecord(value)) throw new Error(`JSON root must be an object: ${file.relativePath}`);
  return { ...file, value };
}

export function sameStringSet(actual, expected) {
  if (!Array.isArray(actual) || !Array.isArray(expected)) return false;
  if (actual.some((item) => typeof item !== "string") || expected.some((item) => typeof item !== "string")) return false;
  return actual.length === expected.length
    && new Set(actual).size === actual.length
    && [...actual].sort().every((item, index) => item === [...expected].sort()[index]);
}

export function errorMessage(error) {
  return error instanceof Error ? error.message : String(error);
}
