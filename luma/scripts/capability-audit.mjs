#!/usr/bin/env node
import { run } from "node:test";
import path from "node:path";
import { PACKAGE_ROOT } from "./lib/release-utils.mjs";
import { executionPolicyFromEnvironment } from "../src/core/execution-policy.mjs";

// No self-assessed target quality. Only uniquely observed test passes earn credit.
const policy=executionPolicyFromEnvironment(process.env);
if(policy.skipTests) throw new Error("Unverified: "+policy.skipReason);
const files=["luma-capabilities","sovereign-quality","native-ux-contract","visual-review"]
  .map(file=>path.join(PACKAGE_ROOT,"tests",file+".test.mjs"));
const areas={B:"Brand",C:"Creative",M:"Motion",N:"Native UX",V:"Visual"};
const ids=Object.keys(areas).flatMap(k=>Array.from({length:10},(_,i)=>k+String(i+1).padStart(2,"0")));
const results=new Map(), failures=[];
const pattern=/^[BCMNV](0[1-9]|10) /u;
for await(const event of run({files,testNamePatterns:[pattern],concurrency:2})){
  if(event.type!=="test:pass" && event.type!=="test:fail")continue;
  const d=event.data, id=d.name.slice(0,3);
  if(event.type==="test:fail")failures.push(d.name);
  if(!pattern.test(d.name))continue;
  const pass=event.type==="test:pass" && !d.skip && !d.todo && !results.has(id);
  results.set(id,{id,check:d.name.slice(4),ios:Number(id.slice(1))>5,pass});
}
const checks=ids.map(id=>results.get(id)??{id,check:"Missing check",ios:Number(id.slice(1))>5,pass:false});
const passed=checks.filter(x=>x.pass);
const ios=passed.filter(x=>x.ios);
const summary={
  scope:"Selected package regressions only. Device behavior, Apple approval, human originality and product quality require separate evidence.",
  pass:passed.length===ids.length && !failures.length,
  targetCertified:false,
  overall:{passed:passed.length,total:ids.length,points:passed.length*20000,maximum:1000000},
  ios:{passed:ios.length,total:25,points:ios.length*40,maximum:1000},
  areas:Object.entries(areas).map(([id,area])=>({area,passed:passed.filter(c=>c.id.startsWith(id)).length,
    ios:ios.filter(c=>c.id.startsWith(id)).length})),
  failures,checks,
};
process.stdout.write(JSON.stringify(summary,null,2)+"\n");
if(!summary.pass)process.exitCode=1;
