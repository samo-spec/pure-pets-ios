import test from 'node:test';
import {planOrchestration} from '../src/core/luma-orchestration.mjs';
import {sha256Bytes} from '../src/evidence/primitives.mjs';
import {encodeSyntheticScreenPng} from './helpers/png.mjs';
import assert from 'node:assert/strict';
import path from 'node:path';
import {tmpdir} from 'node:os';
import {mkdtemp,writeFile,rm} from 'node:fs/promises';
import {completeMaxPortfolio,digest} from './helpers/supreme-fixture.mjs';
import {craftFixture} from './helpers/luma-craft-fixture.mjs';
import {supremePortfolioDigest,supremeScopeDigest,supremeTargetDigest} from '../src/core/supreme-intelligence.mjs';
import {verifyLumaPortfolio,checkLumaPortfolio} from '../src/core/luma.mjs';
import {createToolRegistry} from '../src/mcp/tool-registry.mjs';
async function fixture(platform){
 const root=await mkdtemp(path.join(tmpdir(),'luma-max-craft-'));
 const {portfolio:p,synthesis}=completeMaxPortfolio(),packet=p.supremePacket;
 p.request.platform=platform;
 if(platform==='android'){
  for(const c of p.concepts)for(const m of c.invention.mechanisms){
   m.nativePrimitive='Native Jetpack Compose LazyColumn with accessible anchored task actions.';
   m.availability='Preserve existing Compose runtime and Android API availability fallback.';
   m.validation='Exercise duplicate taps, denied ownership, offline retry, TalkBack and RTL reflow.';
  }
  for(const a of p.selection.assessments){
   a.dimensions.nativeAndroidBehavior={...a.dimensions.nativeAppleBehavior,observation:'Synthetic native Android task behavior observation with accessible Compose controls.'};
   delete a.dimensions.nativeAppleBehavior;
  }
 }
 p.lumaCraft=JSON.parse(JSON.stringify(craftFixture(platform)).replaceAll('sales-source','care-source'));
 p.lumaCraft.screenType='task';
 // Distinct fixture graphs: focused progression, context return, alternate recovery, and preview return.
 for(const [i,j] of p.qualityPacket.journeys.entries()){
  const node=role=>j.nodes.find(n=>n.role===role).id;
  if(i===1)j.edges.push({from:node('task'),to:node('entry'),type:'back'});
  if(i===2)j.edges.push({from:node('recovery'),to:node('entry'),type:'back'});
  if(i===3)j.edges.push({from:node('task'),to:node('context'),type:'back'},{from:node('recovery'),to:node('task'),type:'back'});
 }
 const record=async(name,doc)=>{
  const body=JSON.stringify(doc);
  await writeFile(path.join(root,name),body);
  return digest(body);
 };
 for(const a of packet.sourceSnapshot)await writeFile(path.join(root,a.artifactPath),'source');
 for(const a of [...packet.findings,...packet.comparisons]){
  a.artifactSha256=await record(a.artifactPath,{kind:a.division?'division':'comparison',subject:a.division??a.reference,
   observation:'Synthetic structured observation for '+(a.division??a.reference)+' with current source context.',
   sourceEvidenceIds:['care-source']});
 }
 p.lumaComparisons=[];
 for(let i=0;i<p.concepts.length;i++)for(let j=i+1;j<p.concepts.length;j++){
  const doc={kind:'mechanism-comparison',conceptIds:[p.concepts[i].id,p.concepts[j].id],sameMechanism:false,
   taskDifference:'Synthetic mechanism comparison for '+p.concepts[i].id+' and '+p.concepts[j].id+' with distinct return behavior.',
   falsifier:'Compare completion and context restoration across these two synthetic task routes.'};
  const artifactPath='pair-'+i+'-'+j+'.json';
  p.lumaComparisons.push({...doc,artifactPath,artifactSha256:await record(artifactPath,doc)});
 }
 const rebind=()=>{
  packet.binding.scopeSha256=supremeScopeDigest(packet);
  packet.binding.targetScopeSha256=supremeTargetDigest(packet);
  packet.binding.portfolioSha256=supremePortfolioDigest(p);
 };
 rebind();
 return {root,p,synthesis,rebind};
}
for(const platform of ['ios','ipados','android'])test('LUMA MAX '+platform+' supports complete structured synthetic evidence but cannot certify target',async()=>{
 const {root,p,synthesis}=await fixture(platform);
 try{
  const result=await verifyLumaPortfolio(p,root);
  assert.equal(result.valid,true,JSON.stringify(result.errors));
  assert.equal(result.targetCertified,false);
  assert.equal(result.implementationAuthorized,false);
  const plan=await createToolRegistry().call('plan_invention_implementation',{portfolio:p,synthesis,evidenceRoot:root});
  assert.equal(plan.executionPolicy.directImplementation,true,JSON.stringify(plan.errors));
 }finally{await rm(root,{recursive:true,force:true});}
});
test('MAX binding rejects changes to craft contract after the comparison packet was formed',async()=>{
 const {root,p}=await fixture('ios');
 try{
  p.lumaCraft.signature.mechanism+=' Changed after review.';
  const r=checkLumaPortfolio(p);assert.equal(r.valid,false);assert.ok(r.errors.some(e=>e.includes('does not match current implementation portfolio')));
 }finally{await rm(root,{recursive:true,force:true});}
});
test('MAX rejects correctly rehashed opaque evidence bytes',async()=>{
 const {root,p,rebind}=await fixture('android');
 try{
  const a=p.supremePacket.findings[0],body='Placeholder text with no actual structured evidence.';
  await writeFile(path.join(root,a.artifactPath),body);a.artifactSha256=digest(body);rebind();
  const r=await verifyLumaPortfolio(p,root);assert.equal(r.valid,false);assert.ok(r.errors.some(e=>e.includes('Unreadable structured evidence')));
 }finally{await rm(root,{recursive:true,force:true});}
});

test('LUMA combined implementation gate preserves an eligible inherited MAX portfolio but never certifies or authorizes it',async()=>{
 const {root,p,synthesis}=await fixture('ios');
 try{
  const host={independentAgents:false},plan=planOrchestration(p.request,host);
  assert.equal(plan.valid,true,JSON.stringify(plan.errors));
  const records=[];
  const phases=plan.phases.slice(0,plan.phases.findIndex(phase=>phase.id==='implementation'));
  for(const phase of phases){
   const artifacts=[];
   for(const [role,minimum] of Object.entries(phase.required)){
    const count=['concept','prototype'].includes(role)?p.concepts.length:minimum;
    for(let i=0;i<count;i++){
     const candidate=p.concepts[i];
     const filePath='luma-workflow-'+phase.id+'-'+role+'-'+i+(role==='prototype'?'.png':'.json');
     const bytes=role==='prototype'?encodeSyntheticScreenPng({width:180,height:320,seed:i+1}):Buffer.from(JSON.stringify(role==='concept'?candidate:{fixture:true,phase:phase.id,role,index:i}));
     await writeFile(path.join(root,filePath),bytes);
     artifacts.push({role,path:filePath,sha256:sha256Bytes(bytes),...(['concept','prototype'].includes(role)?{candidateId:candidate.id}:{})});
    }
   }
   records.push({phase:phase.id,planDigest:plan.planDigest,modelTier:phase.tier,modelConfirmedByUser:true,artifacts,...(phase.agent?{agentMode:'sequential',fallbackReason:'Synthetic test has no independent agents.'}:{})});
  }
  const checkpoint={request:plan.request,host,planDigest:plan.planDigest,evidenceRoot:root,records,currentModelTier:'highest',modelConfirmedByUser:true};
  const result=await createToolRegistry().call('luma_implementation_gate',{portfolio:p,synthesis,checkpoint});
  assert.equal(result.valid,true,JSON.stringify(result.errors));
  assert.equal(result.executionPolicy.directImplementation,true);
  assert.equal(result.implementationAuthorized,false);
  assert.equal(result.targetCertified,false);
 }finally{await rm(root,{recursive:true,force:true});}
});
