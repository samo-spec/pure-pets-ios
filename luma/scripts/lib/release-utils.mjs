import { createHash } from "node:crypto";
import {
  copyFile,
  lstat,
  mkdir,
  readFile,
  readdir,
  realpath,
  rename,
  stat,
  writeFile,
} from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";

export const PACKAGE_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../..");

export function toPosix(value) {
  return value.split(path.sep).join("/");
}

export function assertSafeRelative(value, label = "path") {
  if (typeof value !== "string" || value.length === 0 || /[\u0000-\u001f\u007f]/u.test(value)) {
    throw new Error(`${label} must be a non-empty string`);
  }
  if (value.includes("\\")) {
    throw new Error(`${label} must use POSIX separators: ${value}`);
  }
  if (path.isAbsolute(value) || /^[A-Za-z]:[\\/]/.test(value)) {
    throw new Error(`${label} must be relative: ${value}`);
  }
  if (value.startsWith("./") || value.endsWith("/") || value.includes("//")) {
    throw new Error(`${label} must be normalized: ${value}`);
  }
  const normalized = path.posix.normalize(value);
  if (normalized === "." || normalized === ".." || normalized.startsWith("../") || normalized.includes("/../")) {
    throw new Error(`${label} contains traversal: ${value}`);
  }
  if (normalized !== value) throw new Error(`${label} must be normalized: ${value}`);
  return normalized;
}

export function isWithin(rootPath, candidatePath) {
  const relative = path.relative(path.resolve(rootPath), path.resolve(candidatePath));
  return relative === "" || (!relative.startsWith(`..${path.sep}`) && relative !== ".." && !path.isAbsolute(relative));
}

export async function pathExists(targetPath) {
  try {
    await lstat(targetPath);
    return true;
  } catch (error) {
    if (error && error.code === "ENOENT") return false;
    throw error;
  }
}

export async function readJson(targetPath) {
  return JSON.parse(await readFile(targetPath, "utf8"));
}

export async function sha256File(targetPath) {
  return createHash("sha256").update(await readFile(targetPath)).digest("hex");
}

export function sha256Text(value) {
  return createHash("sha256").update(value).digest("hex");
}

export function canonicalize(value) {
  if (Array.isArray(value)) return value.map(canonicalize);
  if (value && typeof value === "object") {
    return Object.fromEntries(Object.keys(value).sort().map((key) => [key, canonicalize(value[key])]));
  }
  return value;
}

export function stableJson(value) {
  return `${JSON.stringify(canonicalize(value), null, 2)}\n`;
}

export async function atomicWrite(targetPath, contents, mode = 0o644) {
  const parent = path.dirname(targetPath);
  await mkdir(parent, { recursive: true });
  const temporary = path.join(parent, `.${path.basename(targetPath)}.${process.pid}.tmp`);
  await writeFile(temporary, contents, { mode });
  await rename(temporary, targetPath);
}

export async function walkFiles(rootPath, options = {}) {
  const ignoredTopLevel = new Set(options.ignoredTopLevel || []);
  const rootRealPath = await realpath(rootPath);
  const results = [];

  async function visit(currentPath, relativeDirectory) {
    const entries = (await readdir(currentPath, { withFileTypes: true })).sort((left, right) => left.name.localeCompare(right.name, "en"));
    for (const entry of entries) {
      const relative = toPosix(path.join(relativeDirectory, entry.name));
      const topLevel = relative.split("/")[0];
      if (!relativeDirectory && ignoredTopLevel.has(topLevel)) continue;
      assertSafeRelative(relative, "walk result");
      const absolute = path.join(rootPath, ...relative.split("/"));
      const metadata = await lstat(absolute);
      if (metadata.isSymbolicLink() || entry.isSymbolicLink()) {
        throw new Error(`Symbolic links are forbidden: ${relative}`);
      }
      if (metadata.isDirectory()) {
        await visit(absolute, relative);
      } else if (metadata.isFile()) {
        const resolved = await realpath(absolute);
        if (!isWithin(rootRealPath, resolved)) throw new Error(`Path escapes package root: ${relative}`);
        results.push(relative);
      } else {
        throw new Error(`Unsupported filesystem entry: ${relative}`);
      }
    }
  }

  await visit(rootPath, "");
  return results.sort((left, right) => left.localeCompare(right, "en"));
}

export async function inventory(rootPath, relativePaths) {
  const entries = [];
  for (const relativeValue of relativePaths) {
    const relative = assertSafeRelative(relativeValue, "inventory path");
    const absolute = path.join(rootPath, ...relative.split("/"));
    const metadata = await stat(absolute);
    entries.push({ path: relative, sha256: await sha256File(absolute), bytes: metadata.size });
  }
  return entries.sort((left, right) => left.path.localeCompare(right.path, "en"));
}

export function inventoryDigest(entries) {
  const material = entries.map((entry) => `${entry.path}\0${entry.sha256}\0${entry.bytes}\n`).join("");
  return sha256Text(material);
}

export async function copyFileTree(sourceRoot, destinationRoot, relativePaths) {
  for (const relativeValue of relativePaths) {
    const relative = assertSafeRelative(relativeValue, "copy path");
    const source = path.join(sourceRoot, ...relative.split("/"));
    const destination = path.join(destinationRoot, ...relative.split("/"));
    if (!isWithin(sourceRoot, source) || !isWithin(destinationRoot, destination)) {
      throw new Error(`Copy path escapes root: ${relative}`);
    }
    const metadata = await lstat(source);
    if (!metadata.isFile() || metadata.isSymbolicLink()) throw new Error(`Only regular files may be copied: ${relative}`);
    await mkdir(path.dirname(destination), { recursive: true });
    await copyFile(source, destination);
  }
}

export async function loadAllowlist(rootPath = PACKAGE_ROOT) {
  const config = await readJson(path.join(rootPath, "release-allowlist.json"));
  for (const key of ["requiredRootFiles", "allowedRootFiles", "allowedRootDirectories", "requiredRootDirectories", "localOnlyDirectories", "generatedReleaseFiles", "releaseExcludedTopLevel"]) {
    if (!Array.isArray(config[key])) throw new Error(`Allowlist field must be an array: ${key}`);
    for (const entry of config[key]) assertSafeRelative(entry, `allowlist ${key}`);
  }
  if (!Array.isArray(config.legacyIdentityAllowedPrefixes)) {
    throw new Error("Allowlist field must be an array: legacyIdentityAllowedPrefixes");
  }
  for (const entry of config.legacyIdentityAllowedPrefixes) {
    const candidate = typeof entry === "string" && entry.endsWith("/") ? entry.slice(0, -1) : entry;
    assertSafeRelative(candidate, "allowlist legacyIdentityAllowedPrefixes");
  }
  for (const key of ["forbiddenBasenames", "forbiddenExtensions"]) {
    if (!Array.isArray(config[key])) throw new Error(`Allowlist field must be an array: ${key}`);
    for (const entry of config[key]) {
      if (typeof entry !== "string" || entry.length === 0 || /[\u0000-\u001f\u007f/\\]/u.test(entry)) {
        throw new Error(`Allowlist ${key} entries must be bounded basenames or extensions`);
      }
    }
  }
  return config;
}
