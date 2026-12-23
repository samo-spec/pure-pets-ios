import { ARTISTIC_LENSES, runtimeObservationIds } from '../src/core/supreme-observations.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
import { evaluateSupremeThreshold, SUPREME_EVIDENCE_REQUIREMENTS } from '../src/core/supreme-cycle.mjs';
import { SUPREME_DIMENSIONS } from '../src/core/supreme-intelligence.mjs';
import { verifySupremeCycle, supremeCycleStatement } from '../src/core/supreme-cycle.mjs';
import { completeMaxPortfolio,digest } from './helpers/supreme-fixture.mjs';
import { generateKeyPairSync } from 'node:crypto';
import { createHostTrustContext } from '../src/evidence/trust.mjs';
import { signRoleStatement } from '../src/evidence/signing.mjs';
import { IDENTITY } from '../src/core/identity.mjs';
import { sha256Canonical } from '../src/evidence/primitives.mjs';
import { mkdtemp,writeFile,rm,readFile } from 'node:fs/promises';
import path from 'node:path';
import { tmpdir } from 'node:os';
import { encodeSyntheticScreenPng } from './helpers/png.mjs';

const rows=()=>SUPREME_DIMENSIONS.map(({id,obligation})=>({id,score:97,observation:'Synthetic independent reviewer: '+obligation,defects:[],evidenceIds:SUPREME_EVIDENCE_REQUIREMENTS[id]}));
test('97 is per dimension, not an average',()=>{const r=rows();r[0].score=96;for(const x of r.slice(1))x.score=100;const e=evaluateSupremeThreshold(r);assert.equal(e.declaredThresholdMet,false);assert.equal(e.nextAction,'UPGRADE_REVIEW_TEST_EVALUATE_AGAIN');assert.equal(e.dimensions[0].score,96);});
test('all 97 still cannot become authenticated proof from declarations',()=>{const e=evaluateSupremeThreshold(rows());assert.equal(e.declaredThresholdMet,true);assert.equal(e.thresholdMet,false);assert.equal(e.targetCertified,false)});
test('critical failure vetoes every numerical mark',()=>{const r=rows();r[0].defects=[{severity:'critical',description:'Action loses user data after dismissal'}];assert.equal(evaluateSupremeThreshold(r).declaredThresholdMet,false)});
test('duplicate and missing dimension cannot count as progress',()=>{const r=rows();r[1].id=r[0].id;assert.equal(evaluateSupremeThreshold(r).valid,false)});
test('no passing grade without evidence coverage for that dimension',()=>{const r=rows();r[0].evidenceIds=[];assert.equal(evaluateSupremeThreshold(r).valid,false)});
test('out of range, noninteger and missing scores fail closed',()=>{for(const s of [101,-1,95.5,null,'95']){const r=rows();r[0].score=s;assert.equal(evaluateSupremeThreshold(r).valid,false)}});
async function cycleFixture(platform='ios'){
 const root=await mkdtemp(path.join(tmpdir(),'sov12-synthetic-cycle-'));
 const {portfolio}=completeMaxPortfolio(),packet=portfolio.supremePacket;
 for(const a of [...packet.sourceSnapshot,...packet.findings,...packet.comparisons])await writeFile(path.join(root,a.artifactPath),a.artifactPath.replace(/\.txt$/,''));
 const now=Date.now(),at=new Date(now-1000).toISOString();
 const target={runId:'synthetic-run',promptSha256:sha256Canonical(packet.request),subjectSha256:packet.binding.targetScopeSha256,repository:{commit:'fixture',worktreeSha256:digest('candidate')},device:{id:'synthetic-device',model:'Synthetic physical device',kind:'physical',platform,osVersion:'test',connection:'connected'}};
 const owners={implementation:'implementation-fixture','native-runner':'runner-fixture',proof:packet.reviewerId};
 const keys=Object.entries(owners).map(([role,principalId])=>({role,principalId,keyId:'key-'+role,...generateKeyPairSync('ed25519')}));
 const policy={schemaVersion:'8.0',identity:{internal:IDENTITY.internal,visible:IDENTITY.visible,version:IDENTITY.version},policyId:'synthetic-policy',issuedAt:new Date(now-60000).toISOString(),maxEvidenceAgeSeconds:3600,maxFutureSkewSeconds:5,synthetic:true,claimScope:'unit-test-only',allowedTools:[{name:'fixture',version:'1'}],keys:keys.map(k=>({keyId:k.keyId,principalId:k.principalId,role:k.role,publicKeyPem:k.publicKey.export({type:'spki',format:'pem'}).toString()}))};
 const policyBody=JSON.stringify(policy);await writeFile(path.join(root,'policy.json'),policyBody);
 const policySha256=digest(policyBody);
 const context=createHostTrustContext({purpose:'synthetic-test',expectedTarget:target,expectedPolicySha256:policySha256,currentTimeMs:now,expectedSigners:keys.map(k=>({keyId:k.keyId,role:k.role,principalId:k.principalId,publicKeySha256:digest(k.publicKey.export({type:'spki',format:'der'}))}))});
 const artifacts=[];
 const baseline=encodeSyntheticScreenPng({width:180,height:360,seed:1});
 const candidate=encodeSyntheticScreenPng({width:180,height:360,seed:7});
 const candidateSha256=target.repository.worktreeSha256;
 const screens=await Promise.all(['target','neighbor'].map(async id=>{const sourcePath=id+'.swift',source='// Synthetic '+id+' fixture using PP.surface and PP.action';await writeFile(path.join(root,sourcePath),source);return {id,sourcePath,sourceSha256:digest(source),tokens:{surface:'PP.surface',primaryAction:'PP.action'}}}));
 const reviewBinding={candidateSha256,baselineRenderSha256:digest(baseline),candidateRenderSha256:digest(candidate)};

 for(const id of new Set(Object.values(SUPREME_EVIDENCE_REQUIREMENTS).flat())){
  let body='Synthetic test fixture only: '+id;
  if(id==='design-portfolio')body=JSON.stringify(portfolio);
  if(id==='baseline-render'||id==='candidate-render')body=id==='baseline-render'?baseline:candidate;
  if(id==='comparative-study')body=JSON.stringify({...reviewBinding,taskIds:['care'],trials:Array.from({length:6},(_,i)=>({taskId:'care',participantId:'synthetic-'+i,order:i%2?'candidate-first':'baseline-first',baseline:{completed:true,durationMs:10000,errors:1},candidate:{completed:true,durationMs:7000,errors:0}}))});
  if(id==='review-record')body=JSON.stringify({...reviewBinding,findings:ARTISTIC_LENSES.map(id=>({id,status:'pass',observation:'Synthetic region observation for '+id+' on this captured design',correction:'Retain this synthetic fixture decision for testing only',region:{x:0.1,y:0.1,width:0.8,height:0.8}}))});
  if(id==='originality-comparison')body=JSON.stringify({candidateSha256,references:packet.comparisons.map(r=>({sha256:r.artifactSha256,differentiator:'Synthetic comparative mechanism for '+r.reference})),transplantTest:'Synthetic domain specific transfer test for fixture',falsifier:'Synthetic falsification criterion for the fixture'});
  if(id==='accessibility-runtime'||id==='motion-runtime')body=JSON.stringify({candidateSha256,deviceId:target.device.id,platform,checks:runtimeObservationIds(platform,id==='accessibility-runtime'?'accessibility':'motion').map(id=>({id,passed:true,observation:'Synthetic runtime observation of '+id+' against required scenario'}))});
  if(id==='cross-screen')body=JSON.stringify({candidateSha256,roles:{surface:'PP.surface',primaryAction:'PP.action'},screens});

  if(id==='engineering-profile')body=JSON.stringify({schemaVersion:'8.0',device:{id:target.device.id,model:target.device.model,osVersion:target.device.osVersion,refreshRateHz:60},scenarios:['primary-task','navigation','stress'].map(id=>({id,description:'Synthetic performance scenario for '+id,sampledFrames:900,p50FrameMs:5,p99FrameMs:12,droppedFrames:0,hitchTimeRatioPerSecond:0,launchToFirstFrameMs:null}))});
  if(id==='native-build'||id==='native-tests')body=JSON.stringify({tool:platform==='android'?'gradle':'xcodebuild',platform,deviceId:target.device.id,candidateSha256:target.repository.worktreeSha256,exitCode:0,...(id==='native-tests'?{passed:30,failed:0,skipped:0}:{})});
  const name=id+'.artifact';await writeFile(path.join(root,name),body);artifacts.push({id,path:name,sha256:digest(body)});
 }
 const report={schemaVersion:'12.0',synthetic:true,policyPath:'policy.json',generatedAt:at,target,packetSha256:sha256Canonical(packet),iteration:1,previousCycle:null,implementationOwnerId:owners.implementation,nativeRunnerId:owners['native-runner'],reviewerId:owners.proof,dimensions:rows(),artifacts,attestations:[]};
 const save=async(sign=true)=>{if(sign)report.attestations=keys.map(k=>({keyId:k.keyId,role:k.role,signedAt:at,signature:signRoleStatement({domain:'luma/supreme-cycle',policySha256,keyId:k.keyId,role:k.role,signedAt:at,statement:supremeCycleStatement(report),privateKey:k.privateKey})}));await writeFile(path.join(root,'cycle.json'),JSON.stringify(report));};
 await save();
 const run=()=>verifySupremeCycle({packet,evidenceRoot:root,cyclePath:'cycle.json'},context);
 return {root,report,save,run,packet,context};
}
for(const platform of ['ios','android'])test('signed synthetic '+platform+' cycle validates evidence but never certifies or meets production threshold',async()=>{
 const f=await cycleFixture(platform);try{const r=await f.run();assert.equal(r.valid,true,r.errors.join('; '));assert.equal(r.status,'SYNTHETIC_ONLY');assert.equal(r.thresholdMet,false);assert.equal(r.artifactHashesVerified,true);assert.equal(r.targetCertified,false);}finally{await rm(f.root,{recursive:true,force:true})}
});
test('signed grades cannot be changed after review',async()=>{
 const f=await cycleFixture();try{f.report.dimensions[0].score=100;await f.save(false);assert.equal((await f.run()).valid,false);}finally{await rm(f.root,{recursive:true,force:true})}
});
test('native build and performance evidence cannot be replaced after signing',async()=>{
 const f=await cycleFixture('android');try{await writeFile(path.join(f.root,'native-build.artifact'),'fake');assert.equal((await f.run()).valid,false);}finally{await rm(f.root,{recursive:true,force:true})}
});
test('a second review must reference an earlier signed and distinct revision',async()=>{
 const f=await cycleFixture();try{const prior=await readFile(path.join(f.root,'cycle.json'));await writeFile(path.join(f.root,'prior.json'),prior);f.report.iteration=2;f.report.previousCycle={path:'prior.json',sha256:digest(prior)};await f.save();assert.equal((await f.run()).valid,false);}finally{await rm(f.root,{recursive:true,force:true})}
});
test('opaque text or replaced source cannot satisfy signed cross-screen evidence',async()=>{
 const f=await cycleFixture();try{
  await writeFile(path.join(f.root,'neighbor.swift'),'// new unrelated token');
  assert.equal((await f.run()).valid,false);
 }finally{await rm(f.root,{recursive:true,force:true})}
});
test('a freshly signed but opaque comparison artifact is not a measured study',async()=>{
 const f=await cycleFixture();try{
  const body='Everything is excellent according to the report';await writeFile(path.join(f.root,'comparative-study.artifact'),body);
  f.report.artifacts.find(a=>a.id==='comparative-study').sha256=digest(body);await f.save();
  assert.equal((await f.run()).valid,false);
 }finally{await rm(f.root,{recursive:true,force:true})}
});
test('repeated boilerplate cannot count as ten independent observations',()=>{
 const r=rows();r[1].observation=r[0].observation;assert.equal(evaluateSupremeThreshold(r).valid,false);
});
