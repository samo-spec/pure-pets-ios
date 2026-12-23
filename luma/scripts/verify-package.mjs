#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { lstat, readFile, readdir } from "node:fs/promises";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

import {
  PACKAGE_ROOT,
  inventory,
  loadAllowlist,
  pathExists,
  readJson,
  stableJson,
  walkFiles,
} from "./lib/release-utils.mjs";

// The package surface is declared once in src/core/manifest.mjs. Importing it
// here means verify-package, verify-routing, mcp-smoke, and the release
// allowlist can no longer drift apart.
const { MCP_TOOL_NAMES, SKILL_IDS, PACKAGE_MANIFEST } = await import(
  pathToFileURL(path.join(PACKAGE_ROOT, "src", "core", "manifest.mjs")).href
);
const EXPECTED = Object.freeze({
  internal: PACKAGE_MANIFEST.internal,
  visible: PACKAGE_MANIFEST.visible,
  mcpServer: PACKAGE_MANIFEST.mcpServer,
  version: PACKAGE_MANIFEST.version,
  skills: [...SKILL_IDS].sort(),
  tools: [...MCP_TOOL_NAMES].sort(),
});

function observedNpmVersion() {
  const result = spawnSync("npm", ["--version"], { encoding: "utf8" });
  if (result.error || result.status !== 0) return null;
  return result.stdout.trim();
}

function parseVersion(value) {
  const match = /^(\d+)\.(\d+)\.(\d+)(?:[-+].*)?$/u.exec(value || "");
  return match ? match.slice(1, 4).map(Number) : null;
}

function supportsNode(value) {
  const parts = parseVersion(value);
  return Boolean(parts && (parts[0] > 22 || (parts[0] === 22 && parts[1] >= 16)));
}

function supportsNpm(value) {
  const parts = parseVersion(value);
  return Boolean(parts && parts[0] >= 10);
}

function parseArgs(argv) {
  let rootPath = PACKAGE_ROOT;
  let requireHashes = false;
  for (let index = 0; index < argv.length; index += 1) {
    if (argv[index] === "--root") {
      const value = argv[++index];
      if (!value) throw new Error("--root requires a directory path");
      rootPath = path.resolve(value);
    }
    else if (argv[index] === "--require-hashes") requireHashes = true;
    else throw new Error(`Unknown argument: ${argv[index]}`);
  }
  return { rootPath, requireHashes };
}

function parseFrontmatter(text) {
  const normalized = text.replaceAll("\r\n", "\n");
  const match = /^---\n([\s\S]*?)\n---(?:\n|$)/.exec(normalized);
  if (!match) return { error: "missing YAML frontmatter", data: {}, keys: [] };
  const data = {};
  const keys = [];
  for (const rawLine of match[1].split("\n")) {
    if (!rawLine.trim()) continue;
    const separator = rawLine.indexOf(":");
    if (separator < 1) return { error: `invalid frontmatter line: ${rawLine}`, data, keys };
    const key = rawLine.slice(0, separator).trim();
    const value = rawLine.slice(separator + 1).trim().replace(/^["']|["']$/g, "");
    keys.push(key);
    data[key] = value;
  }
  return { error: null, data, keys };
}

function legacyIdentityAllowed(relative, config) {
  return config.legacyIdentityAllowedPrefixes.some((prefix) => relative === prefix || relative.startsWith(prefix));
}

function isTextFile(relative) {
  return /(?:^|\/)(?:LICENSE|README\.md|SKILL\.md)$|\.(?:c|cc|cpp|css|h|html|js|json|jsx|m|md|mjs|mm|sh|swift|ts|tsx|txt|yaml|yml)$/i.test(relative);
}

const SECRET_PATTERNS = Object.freeze([
  { label: "private-key block", pattern: /-----BEGIN (?:[A-Z0-9 ]+ )?PRIVATE KEY-----/u },
  { label: "Google service-account private key", pattern: /"private_key"\s*:\s*"-----BEGIN/u },
  { label: "GitHub token", pattern: /\b(?:gh[opusr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,})\b/u },
  { label: "npm access token", pattern: /\bnpm_[A-Za-z0-9]{30,}\b/u },
  { label: "AWS access key", pattern: /\bAKIA[0-9A-Z]{16}\b/u },
]);
const LEGACY_INTERNAL_PATTERN = /\bswiftymax-(?:(?:nextgen-)?(?:category-defining|creative-director|studio|parity|proof|visual-lab|brand-steward)|category-tools)-v[3456]\b/i;
const LEGACY_VISIBLE_PATTERN = /SwiftyMax(?:-|‑| )(?:NextGen(?:-|‑| ))?Category(?:-|‑| )Defining(?:-|‑| )V[3456]/i;

function secretFindings(text) {
  return SECRET_PATTERNS.filter(({ pattern }) => pattern.test(text)).map(({ label }) => label);
}

export async function verifyPackage(rootPath = PACKAGE_ROOT, options = {}) {
  const checks = [];
  const add = (id, pass, detail) => checks.push({ id, pass: Boolean(pass), detail });
  const config = await loadAllowlist(rootPath);
  const directoryBasename = path.basename(rootPath);
  const sourceDirectoryIdentity = directoryBasename === EXPECTED.internal;
  const installedCacheIdentity = directoryBasename === EXPECTED.version
    && path.basename(path.dirname(rootPath)) === EXPECTED.internal;
  add("directory-identity", sourceDirectoryIdentity || installedCacheIdentity,
    `directory identity is ${sourceDirectoryIdentity ? "source" : installedCacheIdentity ? "installed-cache" : "invalid"}: ${rootPath}`);
  add("allowlist-identity", JSON.stringify(config.identity) === JSON.stringify({
    internal: EXPECTED.internal,
    visible: EXPECTED.visible,
    mcpServer: EXPECTED.mcpServer,
    version: EXPECTED.version,
  }), "allowlist identity is exact");

  const rootEntries = (await readdir(rootPath, { withFileTypes: true })).sort((left, right) => left.name.localeCompare(right.name, "en"));
  const allowedFiles = new Set([...config.allowedRootFiles, ...config.generatedReleaseFiles]);
  const allowedDirectories = new Set([...config.allowedRootDirectories, ...config.localOnlyDirectories]);
  for (const entry of rootEntries) {
    const metadata = await lstat(path.join(rootPath, entry.name));
    add(`root-entry-${entry.name}`, !metadata.isSymbolicLink() && ((entry.isFile() && allowedFiles.has(entry.name)) || (entry.isDirectory() && allowedDirectories.has(entry.name))), "root entry is explicitly allowlisted and is not a symlink");
  }
  for (const relative of config.requiredRootFiles) add(`required-${relative}`, await pathExists(path.join(rootPath, ...relative.split("/"))), `${relative} exists`);
  for (const relative of config.requiredRootDirectories) add(`required-dir-${relative}`, await pathExists(path.join(rootPath, relative)), `${relative}/ exists`);

  let manifest = {};
  let packageJson = {};
  let packageLock = {};
  let mcp = {};
  for (const { name, relative, assign } of [
    { name: "manifest", relative: ".codex-plugin/plugin.json", assign: (value) => { manifest = value; } },
    { name: "package", relative: "package.json", assign: (value) => { packageJson = value; } },
    { name: "lockfile", relative: "package-lock.json", assign: (value) => { packageLock = value; } },
    { name: "mcp", relative: ".mcp.json", assign: (value) => { mcp = value; } },
  ]) {
    try {
      assign(await readJson(path.join(rootPath, ...relative.split("/"))));
      add(`${name}-json`, true, `${relative} parses`);
    } catch (error) {
      add(`${name}-json`, false, error instanceof Error ? error.message : String(error));
    }
  }

  add("manifest-identity", manifest.name === EXPECTED.internal && manifest.version === EXPECTED.version, "manifest backend identity and version are exact");
  add("manifest-visible", manifest.interface?.displayName === EXPECTED.visible, "visible identity is exact");
  add("manifest-license", manifest.license === "MIT", "manifest license is MIT");
  add("manifest-surface", manifest.skills === "./skills/" && manifest.mcpServers === "./.mcp.json", "manifest component paths are package-relative");
  const prompts = manifest.interface?.defaultPrompt;
  add("manifest-prompts", Array.isArray(prompts) && prompts.length >= 1 && prompts.length <= 3 && prompts.every((value) => typeof value === "string" && value.length <= 128 && /\$luma(?:-(?:creative-director|motion-director|native-ux-intelligence|parity|proof|studio|visual-lab|brand-steward))?/.test(value)), "default prompts are bounded and invoke LUMA skills explicitly");
  for (const asset of [manifest.interface?.composerIcon, manifest.interface?.logo]) {
    const relative = typeof asset === "string" ? asset.replace(/^\.\//, "") : "";
    add(`manifest-asset-${relative || "missing"}`, Boolean(relative) && await pathExists(path.join(rootPath, ...relative.split("/"))), `manifest asset resolves: ${relative || "missing"}`);
  }

  add("package-identity", packageJson.name === EXPECTED.internal && packageJson.version === EXPECTED.version, "package backend identity and version are exact");
  add("package-private", packageJson.private === true, "package is not accidentally publishable");
  add("package-toolchain", Boolean(packageJson.engines?.node?.startsWith(">=22.16.0") && packageJson.engines?.npm?.startsWith(">=10")), "Node and npm compatibility ranges are explicit");
  const npmVersion = observedNpmVersion();
  add("observed-toolchain", supportsNode(process.versions.node) && supportsNpm(npmVersion),
    `observed Node ${process.versions.node} and npm ${npmVersion ?? "unavailable"}; supported Node >=22.16.0 and npm >=10`);
  add("package-no-dependencies", !packageJson.dependencies && !packageJson.devDependencies && !packageJson.optionalDependencies && !packageJson.peerDependencies, "runtime/build are dependency-free");
  add("package-bin", packageJson.bin?.[EXPECTED.internal] === "./dist/cli.mjs", "CLI identity and derived path are exact");
  for (const script of ["build", "test", "coverage", "verify", "mcp:smoke", "routing", "evidence", "release"]) {
    add(`package-script-${script}`, typeof packageJson.scripts?.[script] === "string" && packageJson.scripts[script].length > 0, `package script exists: ${script}`);
  }
  const lockedRoot = packageLock.packages?.[""] || {};
  add("lockfile-identity", packageLock.name === EXPECTED.internal && packageLock.version === EXPECTED.version && lockedRoot.name === EXPECTED.internal && lockedRoot.version === EXPECTED.version, "lockfile root identity is exact");
  add("lockfile-version", packageLock.lockfileVersion === 3, "lockfile format is pinned");
  const lockedDependencyPaths = Object.keys(packageLock.packages || {}).filter((entry) => entry !== "");
  add("lockfile-no-dependencies", lockedDependencyPaths.length === 0 && !lockedRoot.dependencies && !lockedRoot.devDependencies && !lockedRoot.optionalDependencies,
    `lockfile dependency count is ${lockedDependencyPaths.length}`);

  const mcpKeys = Object.keys(mcp);
  const serverKeys = Object.keys(mcp.mcpServers || {});
  const server = mcp.mcpServers?.[EXPECTED.mcpServer];
  add("mcp-schema", JSON.stringify(mcpKeys) === JSON.stringify(["mcpServers"]), "MCP companion uses the current camelCase root only");
  add("mcp-server-identity", JSON.stringify(serverKeys) === JSON.stringify([EXPECTED.mcpServer]), "MCP companion declares one exact LUMA server");
  add("mcp-command", server?.command === "node" && JSON.stringify(server?.args) === JSON.stringify(["./dist/server.mjs"]) && server?.cwd === ".", "MCP command is deterministic and package-relative");
  try {
    const registryPath = path.join(rootPath, "dist", "mcp", "tool-registry.mjs");
    const registry = await import(`${pathToFileURL(registryPath).href}?verify=${Date.now()}`);
    const toolNames = (registry.TOOL_DEFINITIONS || []).map((tool) => tool?.name).sort();
    add("mcp-tool-inventory", JSON.stringify(toolNames) === JSON.stringify([...EXPECTED.tools].sort()), `exact read-only tool inventory: ${toolNames.join(", ")}`);
    add("mcp-tool-annotations", registry.TOOL_DEFINITIONS?.every((tool) => (
      tool.annotations?.readOnlyHint === true
        && tool.annotations?.destructiveHint === false
        && tool.annotations?.idempotentHint === true
        && tool.annotations?.openWorldHint === false
    )), "every MCP tool declares an exact read-only, non-destructive annotation contract");
  } catch (error) {
    add("mcp-tool-inventory", false, error instanceof Error ? error.message : String(error));
  }

  const skillsRoot = path.join(rootPath, "skills");
  if (await pathExists(skillsRoot)) {
    const skillDirectories = (await readdir(skillsRoot, { withFileTypes: true })).filter((entry) => entry.isDirectory()).map((entry) => entry.name).sort();
    add("skill-inventory", JSON.stringify(skillDirectories) === JSON.stringify(EXPECTED.skills), `exact LUMA skills: ${skillDirectories.join(", ")}`);
    // The two supported manifest formats must resolve the same local plugin.
    try {
      const [rootManifest, pluginManifest] = await Promise.all([
        readFile(path.join(rootPath, "plugin.json"), "utf8"),
        readFile(path.join(rootPath, ".codex-plugin", "plugin.json"), "utf8"),
      ]);
      const parsed = JSON.parse(rootManifest);
      const { $schema, extensions, ...meta } = parsed;
      const portable = JSON.parse(await readFile(path.join(rootPath,"mcp.json"),"utf8"));
      const expectedSchema = "https://agent-plugins.org/schemas/1.0.0/";
      const normalized = {...meta, skills:"./skills/", mcpServers:"./.mcp.json", interface:extensions?.["com.openai"]?.interface};
      add("plugin-manifest-parity", $schema === expectedSchema + "plugin.schema.json"
        && JSON.stringify(normalized) === JSON.stringify(JSON.parse(pluginManifest))
        && portable.$schema === expectedSchema + "mcp.schema.json"
        && JSON.stringify(portable.mcpServers) === JSON.stringify({[EXPECTED.mcpServer]:{type:"stdio",command:"node",args:["$"+"{PLUGIN_ROOT}/dist/server.mjs"],cwd:"$"+"{PLUGIN_ROOT}"}}),
        "Portable manifest and compatibility overlay agree on identity, metadata, server and surface");
      add("plugin-manifest-identity",
        parsed.name === EXPECTED.internal && parsed.version === EXPECTED.version,
        `plugin manifest declares ${parsed.name} ${parsed.version}`);
      // The manifest may promote a subset of skills; what it must never do is
      // advertise a skill that does not exist on disk.
      const referenced = [...rootManifest.matchAll(/\$(luma[\w-]*)/gu)].map((match) => match[1]);
      const undeclared = referenced.filter((skill) => !EXPECTED.skills.includes(skill));
      add("plugin-manifest-skill-references", undeclared.length === 0,
        undeclared.length === 0
          ? `plugin manifest references only declared skills (${new Set(referenced).size} referenced)`
          : `plugin manifest advertises undeclared skills: ${[...new Set(undeclared)].join(", ")}`);
    } catch (error) {
      add("plugin-manifest-parity", false, error instanceof Error ? error.message : String(error));
    }
    for (const skillName of EXPECTED.skills) {
      const skillPath = path.join(skillsRoot, skillName, "SKILL.md");
      if (!(await pathExists(skillPath))) {
        add(`skill-${skillName}`, false, "SKILL.md is missing");
        continue;
      }
      const frontmatter = parseFrontmatter(await readFile(skillPath, "utf8"));
      add(`skill-${skillName}-frontmatter`, !frontmatter.error && frontmatter.data.name === skillName && frontmatter.keys.every((key) => ["name", "description"].includes(key)), frontmatter.error || "frontmatter name and keys are exact");
      add(`skill-${skillName}-description`, typeof frontmatter.data.description === "string" && frontmatter.data.description.length > 0 && frontmatter.data.description.length <= 1024, "skill has a bounded trigger description");
    }
  } else {
    add("skill-inventory", false, "skills/ is missing");
  }

  let files = [];
  try {
    files = await walkFiles(rootPath, { ignoredTopLevel: config.localOnlyDirectories });
    add("walk", true, `walked ${files.length} package files without symlinks or traversal`);
  } catch (error) {
    add("walk", false, error instanceof Error ? error.message : String(error));
  }
  for (const relative of files) {
    const topLevel = relative.split("/")[0];
    const allowlisted = allowedFiles.has(relative) || allowedDirectories.has(topLevel);
    add(`allowlist-${relative}`, allowlisted, `${relative} is covered by the package allowlist`);
    const basename = path.posix.basename(relative);
    const extension = path.posix.extname(relative).toLowerCase();
    add(`hygiene-${relative}`, !config.forbiddenBasenames.includes(basename) && !config.forbiddenExtensions.includes(extension) && !relative.includes("__MACOSX"), `${relative} is not forbidden metadata, a secret-like key, or an archive`);
    if (isTextFile(relative) && !legacyIdentityAllowed(relative, config)) {
      const text = await readFile(path.join(rootPath, ...relative.split("/")), "utf8");
      const staleInternal = LEGACY_INTERNAL_PATTERN.test(text);
      const staleVisible = LEGACY_VISIBLE_PATTERN.test(text);
      add(`legacy-identity-${relative}`, !staleInternal && !staleVisible, `${relative} has no active old identity`);
      const secrets = secretFindings(text);
      add(`secret-content-${relative}`, secrets.length === 0, secrets.length === 0
        ? `${relative} has no recognized embedded secret material`
        : `${relative} contains recognized secret material: ${secrets.join(", ")}`);
    } else if (isTextFile(relative)) {
      const text = await readFile(path.join(rootPath, ...relative.split("/")), "utf8");
      const secrets = secretFindings(text);
      add(`secret-content-${relative}`, secrets.length === 0, secrets.length === 0
        ? `${relative} has no recognized embedded secret material`
        : `${relative} contains recognized secret material: ${secrets.join(", ")}`);
    }
  }

  const hashesPath = path.join(rootPath, "HASHES.json");
  if (options.requireHashes || await pathExists(hashesPath)) {
    try {
      const hashManifest = await readJson(hashesPath);
      const payloadFiles = files.filter((relative) => relative !== "HASHES.json");
      const actual = await inventory(rootPath, payloadFiles);
      add("hash-manifest-header", hashManifest.schemaVersion === 1 && hashManifest.subject === EXPECTED.internal && hashManifest.version === EXPECTED.version && hashManifest.algorithm === "sha256" && hashManifest.selfExcluded === "HASHES.json", "hash manifest header is exact and documents the unavoidable self-exclusion");
      add("hash-manifest-files", stableJson(hashManifest.files) === stableJson(actual), "every other distributed file has an exact size and SHA-256 entry");
    } catch (error) {
      add("hash-manifest", false, error instanceof Error ? error.message : String(error));
    }
  }

  const failures = checks.filter((check) => !check.pass);
  return {
    pass: failures.length === 0,
    scope: "Exact LUMA identity, strict package allowlist, secret/archive/symlink/traversal rejection, plugin/MCP conventions, and optional distributed hash verification",
    summary: { total: checks.length, passed: checks.length - failures.length, failed: failures.length },
    failures,
    checks,
  };
}

if (path.resolve(process.argv[1] || "") === fileURLToPath(import.meta.url)) {
  const args = parseArgs(process.argv.slice(2));
  const result = await verifyPackage(args.rootPath, { requireHashes: args.requireHashes });
  process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
  if (!result.pass) process.exitCode = 1;
}
