#!/usr/bin/env node
import { PACKAGE_ROOT } from "./lib/release-utils.mjs";
import { buildDist } from "./lib/atomic-dist.mjs";

const metadata = await buildDist(PACKAGE_ROOT);
process.stdout.write(JSON.stringify(metadata, null, 2) + "\n");
