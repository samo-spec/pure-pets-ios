#!/usr/bin/env node
import path from "node:path";
import { loadProductionHostTrustContext } from "../src/mcp/host-trust.mjs";
import { UI_CRITERIA, UI_SCHEMA, compareUiRuns, inspectUiRecord } from "../src/evidence/ui-intelligence.mjs";
import { readRegularJson } from "../src/evidence/primitives.mjs";

const [mode,dir,filename] = process.argv.slice(2);
const root = path.resolve(dir || ".");
try {
  let result;
  if (mode === "rubric") result = { schema:UI_SCHEMA, criteria:UI_CRITERIA, anchors:[0,5,10,15,20], maximum:1000 };
  else if (mode === "check" && dir && filename) result = await inspectUiRecord(root,(await readRegularJson(root,filename)).value);
  else if (mode === "compare" && dir) result = await compareUiRuns(root, await loadProductionHostTrustContext(root,["benchmark"]));
  else throw new Error("Use rubric, check <root> <record.json> or compare <root>");
  process.stdout.write(JSON.stringify(result,null,2) + "\n");
  if (result.valid === false || ("complete" in result && !result.complete) || result.status === "OBSERVED_WITH_VETOES") process.exitCode = 1;
} catch (error) {
  process.stderr.write(JSON.stringify({status:"BLOCKED/UNVERIFIED",error:error.message}) + "\n");
  process.exitCode = 1;
}
