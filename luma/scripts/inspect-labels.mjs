#!/usr/bin/env node
import {lstat,readFile} from "node:fs/promises";
import {basename} from "node:path";
import {measurePngCapture} from "../src/core/visual-metrics-policy.mjs";

const files=process.argv.slice(2);
if(!files.length||files.length>12)throw new Error("Pass one to twelve PNG screenshots.");
const captures=[];
for(const file of files){
  const st=await lstat(file);
  if(!st.isFile()||st.size>32*1024*1024)throw new Error("Use a regular PNG file up to 32 MiB.");
  const capture=measurePngCapture(await readFile(file));
  captures.push({file:basename(file),size:[capture.width,capture.height],imageEstimate:capture.statistics.estimatedTextContrast,
    ...capture.localContrast});
}
process.stdout.write(JSON.stringify({scope:"Candidate labels on tinted surfaces. Inspect the reported bounds and source colors before drawing conclusions.",
  targetCertified:false,captures},null,2)+"\n");
