import test from 'node:test';
import assert from 'node:assert/strict';
import { planInventionStrategy } from '../src/core/invention-strategy.mjs';
import { evaluateInventionPortfolio, planInventionImplementation } from '../src/core/invention-engine.mjs';
import { inventionPortfolio, inventionSynthesis, inventionRequest } from './helpers/invention-fixture.mjs';
import { planSupreme, assessSupreme } from '../src/core/supreme-intelligence.mjs';
import { completeMaxPortfolio } from './helpers/supreme-fixture.mjs';
import { supremePortfolioDigest, supremeScopeDigest } from '../src/core/supreme-intelligence.mjs';
import { createToolRegistry } from '../src/mcp/tool-registry.mjs';
import { mkdtemp,writeFile,rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';

test('MAX cannot silently execute inherited two-concept one-round workflow',()=>{
 const p=inventionPortfolio();p.request.profile='MAX';p.request.budgetMinutes=90;
 const r=evaluateInventionPortfolio(p);assert.equal(r.readyForImplementation,false);
 assert.equal(planInventionImplementation({portfolio:p,synthesis:inventionSynthesis()}).valid,false);
});
test('MAX uses its own adaptive limits in inherited planner',()=>{
 const p=planInventionStrategy(inventionRequest({profile:'MAX',kind:'invent',risk:'high',budgetMinutes:120}));
 assert.equal(p.valid,true);assert.ok(p.strategy.minimumConcepts>=4);assert.ok(p.strategy.minimumRounds>=2);
 assert.ok(p.strategy.maximumCorrectionPasses>=4);
});
test('invalid profile is not silently interpreted as standard',()=>{
 assert.equal(planInventionStrategy(inventionRequest({profile:'unknown'})).valid,false);
});
test('MAX insufficient budget fails rather than silently downgrading',()=>{
 assert.equal(planInventionStrategy(inventionRequest({profile:'MAX',budgetMinutes:5})).valid,false);
});
test('budget actually bounds maximum MAX exploration',()=>{
 const p=planSupreme({target:'Pet care schedule',mode:'redesign',risk:'high',budgetMinutes:42});
 assert.equal(p.maximumConcepts,4);assert.equal(p.maximumRounds,2);
});
test('unbound, cosmetically renumbered packet is rejected',()=>{
 const p={request:{target:'Pet care schedule',mode:'redesign',risk:'high',budgetMinutes:90},concepts:Array.from({length:4},(_,i)=>({id:'concept-'+i,hypothesis:'Same hypothesis for all',falsifier:'Same falsifier for all',signature:{taskModel:'Identical task',topology:'Identical layout variant '+i,interaction:'Identical interaction variant '+i,recovery:'Identical recovery'}})),rounds:[{number:1,conceptIds:['concept-0','concept-1'],discovery:'Same discovery',challenge:'Same challenge'},{number:2,conceptIds:['concept-2','concept-3'],discovery:'Same discovery',challenge:'Same challenge'}],selectedId:'concept-0',rejections:[1,2,3].map(i=>({id:'concept-'+i,reason:'Same rejection reason'})),findings:['invention','art','human-experience','native-engineering','correction','independent-proof'].map((division,i)=>({division,status:'pass',observation:'All good variant '+i,artifactSha256:'0'.repeat(64)})),comparisons:[{reference:'Same reference',artifactSha256:'a'.repeat(64),differentiator:'Same differentiator'},{reference:'Same reference',artifactSha256:'b'.repeat(64),differentiator:'Same differentiator'}],authorId:'same-person',reviewerId:'same-person-alias',openDefects:[]};
 assert.equal(assessSupreme(p).readyForReview,false);
});
test('MAX cannot masquerade as repair to skip exploration',()=>assert.equal(planInventionStrategy(inventionRequest({profile:'MAX',kind:'repair',mode:'redesign'})).valid,false));
test('valid inherited MAX synthesis cannot bypass LUMA semantic evidence gate',async()=>{
 const input=completeMaxPortfolio();const r=evaluateInventionPortfolio(input.portfolio);
 assert.equal(r.readyForImplementation,true,r.errors.join('; '));assert.equal(r.creativeQuality.readyForPrototype,true,r.creativeQuality.issues.join('; '));
 const planned=planInventionImplementation(input);assert.equal(planned.valid,true,planned.errors.join('; '));assert.equal(planned.executionPolicy.directImplementation,false);
 const dir=await mkdtemp(path.join(tmpdir(),'sov12-max-integration-'));
 try{
  const p=input.portfolio.supremePacket;
  for(const a of [...p.sourceSnapshot,...p.findings,...p.comparisons])await writeFile(path.join(dir,a.artifactPath),a.artifactPath.replace(/\.txt$/,''));
  const registry=createToolRegistry();
  const real=await registry.call('plan_invention_implementation',{...input,evidenceRoot:dir});
  assert.equal(real.executionPolicy.directImplementation,false,JSON.stringify(real.errors));assert.equal(real.valid,false);assert.equal(real.targetCertified,false);
  await writeFile(path.join(dir,'source.txt'),'stale');
  const stale=await registry.call('plan_invention_implementation',{...input,evidenceRoot:dir});
  assert.equal(stale.executionPolicy.directImplementation,false);assert.equal(stale.valid,false);
 }finally{await rm(dir,{recursive:true,force:true});}
});
test('rebinding a different selected concept or false signature cannot escape portfolio integrity',()=>{
 const input=completeMaxPortfolio(),p=input.portfolio;
 p.supremePacket.concepts[0].signature.interaction='Unrelated replacement interaction';p.supremePacket.binding.scopeSha256=supremeScopeDigest(p.supremePacket);p.supremePacket.binding.portfolioSha256=supremePortfolioDigest(p);
 assert.equal(evaluateInventionPortfolio(p).readyForImplementation,false);
});
