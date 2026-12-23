import { spawnSync } from "node:child_process";
import { chmod, lstat, mkdtemp, rename, rm } from "node:fs/promises";
import path from "node:path";
import { atomicWrite, copyFileTree, inventory, inventoryDigest, pathExists, readJson, walkFiles } from "./release-utils.mjs";

// Node's ordinary rename cannot replace a populated directory. Use one native
// exchange, never a remove-then-rename sequence. Python is build-only.
const exchange = [
  "import ctypes as c, os, sys",
  "lib = c.CDLL(None, use_errno=True)",
  "a,b = [os.fsencode(x) for x in sys.argv[1:]]",
  "if sys.platform == 'darwin':",
  "    result = lib.renamex_np(a,b,2)",
  "elif sys.platform == 'linux':",
  "    result = lib.renameat2(-100,a,-100,b,2)",
  "else: raise RuntimeError('No supported atomic exchange on this host')",
  "if result: raise OSError(c.get_errno(),os.strerror(c.get_errno()))",
].join("\n");

export async function publishDist(stage, active) {
  if (!(await pathExists(active))) return rename(stage, active);
  if (!(await lstat(active)).isDirectory()) throw new Error("Refusing a symlink or non-directory dist");
  const call = spawnSync("/usr/bin/python3", ["-I", "-S", "-c", exchange, stage, active], { encoding: "utf8" });
  if (call.status !== 0 || call.error) throw new Error("Atomic dist exchange failed: " + (call.error?.message ?? call.stderr));
}

export async function buildDist(root, { copy = copyFileTree, publish = publishDist } = {}) {
  const manifest = await readJson(path.join(root, "package.json"));
  const src = path.join(root, "src");
  const dist = path.join(root, "dist");
  if (!(await lstat(src)).isDirectory() || manifest.name !== "luma") throw new Error("Expected LUMA package and real src directory");
  const files = await walkFiles(src);
  if (!files.includes("cli.mjs") || !files.includes("server.mjs") || files.includes("BUILD-METADATA.json")) throw new Error("Invalid build inputs");
  const digest = inventoryDigest(await inventory(src, files));
  const metadata = {
    generated: true, generator: "scripts/build.mjs", identity: "luma", version: manifest.version,
    sourceFileCount: files.length, sourceTreeSha256: digest,
  };
  const stage = await mkdtemp(path.join(root, ".luma-dist-"));
  try {
    await copy(src, stage, files);
    await chmod(stage, 0o755);
    for (const file of files) await chmod(path.join(stage, file), file === "cli.mjs" ? 0o755 : 0o644);
    const meta = path.join(stage, "BUILD-METADATA.json");
    await atomicWrite(meta, JSON.stringify(metadata, null, 2) + "\n");
    const outputs = (await walkFiles(stage)).filter(name => name !== "BUILD-METADATA.json");
    if (inventoryDigest(await inventory(stage, outputs)) !== digest
        || JSON.stringify(await readJson(meta)) !== JSON.stringify(metadata)) throw new Error("Staged distribution differs from the source snapshot");
    if (inventoryDigest(await inventory(src, await walkFiles(src))) !== digest
        || (await readJson(path.join(root, "package.json"))).version !== manifest.version) throw new Error("Source changed during build");
    await publish(stage, dist);
    return metadata;
  } finally {
    // This temporary path is always private. After exchange it contains the previous dist.
    await rm(stage, { recursive: true, force: true }).catch(error => process.stderr.write("Staging cleanup pending: " + error.message + "\n"));
  }
}
