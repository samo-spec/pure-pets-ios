import assert from "node:assert/strict";
import { lstat, mkdir, mkdtemp, readFile, readdir, rm, symlink, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { buildDist } from "../scripts/lib/atomic-dist.mjs";
import { copyFileTree } from "../scripts/lib/release-utils.mjs";

async function setup(t) {
  const root = await mkdtemp(path.join(os.tmpdir(), "luma-build-"));
  t.after(() => rm(root, { recursive: true, force: true }));
  await mkdir(path.join(root, "src"));
  await writeFile(path.join(root, "package.json"), JSON.stringify({ name: "luma", version: "1.0.0" }));
  for (const name of ["cli", "server"]) await writeFile(path.join(root, "src", name + ".mjs"), "working");
  await buildDist(root);
  await writeFile(path.join(root, "src/server.mjs"), "replacement");
  return root;
}
for (const mode of ["ENOSPC","corrupt","drift","interrupt"]) {
  test("working build survives " + mode, async t => {
    const root = await setup(t);
    const before = await readFile(path.join(root, "dist/BUILD-METADATA.json"));
    const options = {
      async copy(src, stage, files) {
        if (mode === "ENOSPC") {
          await copyFileTree(src,stage,[files[0]]);
          throw new Error(mode);
        }
        await copyFileTree(src,stage,files);
        if (mode === "corrupt") await writeFile(path.join(stage,"cli.mjs"), "damaged");
        if (mode === "drift") await writeFile(path.join(src,"server.mjs"), "changed again");
      },
      async publish() { throw new Error("interrupt"); },
    };
    await assert.rejects(buildDist(root, options), { ENOSPC: /ENOSPC/u, corrupt: /Staged/u, drift: /changed during/u, interrupt: /interrupt/u }[mode]);
    assert.equal(await readFile(path.join(root,"dist/server.mjs"), "utf8"), "working");
    assert.deepEqual(await readFile(path.join(root,"dist/BUILD-METADATA.json")), before);
    assert.equal((await readdir(root)).some(x => x.startsWith(".luma-dist-")), false);
  });
}
test("new build exchanges complete trees, preserves mode and refuses symlink roots", async t => {
  const root = await setup(t);
  await buildDist(root);
  assert.equal(await readFile(path.join(root,"dist/server.mjs"), "utf8"), "replacement");
  assert.equal((await lstat(path.join(root,"dist/cli.mjs"))).mode & 0o777, 0o755);
  await rm(path.join(root,"dist"), { recursive: true });
  await symlink(path.join(root,"src"), path.join(root,"dist"));
  await assert.rejects(buildDist(root), /symlink/u);
  assert.equal(await readFile(path.join(root,"src/server.mjs"), "utf8"), "replacement");
});
