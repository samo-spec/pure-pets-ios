import {evaluateLumaCraft,LUMA_TARGET_POINTS,LUMA_MINIMUM_DIMENSION} from './luma-craft.mjs';
import {planInventionStrategy} from './invention-strategy.mjs';
import {evaluateInventionPortfolio} from './invention-engine.mjs';
import {verifySupremeArtifacts} from './supreme-intelligence.mjs';
import {readRegularJson, readRegularFile, isRecord, sha256Canonical} from '../evidence/primitives.mjs';

export const ENGINES=Object.freeze(['creative','invention','art','optical','typography','human','ios','android','motion','performance','brand','adaptive','accessibility','adversarial','evidence','evolution']);
const blocked=errors=>({valid:false,status:'BLOCKED/UNVERIFIED',targetCertified:false,implementationAuthorized:false,errors});
/** @param {any} request */
export function planLumaMission(request){
 if(!isRecord(request)||!['ios','ipados','android'].includes(request.platform))return blocked(['Explicit native platform required']);
 const material=['redesign','invent'].includes(request.kind)&&!['review','audit','animate'].includes(request.mode);
 if(request.mode==='redesign'&&!['redesign','invent'].includes(request.kind))return blocked(['Material redesign cannot use a repair or polish kind']);
 const normalized={...request,profile:request.profile??(material?'OMEGA':'STANDARD')};
 const result=planInventionStrategy(normalized);
 return {...result,request:normalized,engines:ENGINES,qualityTarget:{points:normalized.profile==="OMEGA"?100000:LUMA_TARGET_POINTS,perDimension:normalized.profile==="OMEGA"?100:LUMA_MINIMUM_DIMENSION,independentEvidenceRequired:true},
  craftDirectives:material?['Identify existing task and every source-owned action before layout exploration.','Challenge at least one radically simplified interaction and one alternative task architecture.','Use source-backed product identity, meaningful data and a falsifiable signature mechanism.','Reject duplicated controls, hidden primary actions and decorative chrome that crowds actual task content.','Inspect compact and large text layouts in Arabic RTL, English LTR, light and dark.','Use current native renders and an independent reviewer; never convert declared craft checks into an artistic score.']:[],mode:normalized.profile,extensionPolicy:'New capability modules require scoped tests and explicit versioned contracts; never self-install.',targetCertified:false};
}
// Collapse unbranched context/detail steps. A longer path alone is not a new task mechanism.
function journeyFingerprint(j){
 const roles=new Map(j.nodes.map(n=>[n.id,n.role]));
 const edges=j.edges.map(e=>({...e}));
 for(const [id,role] of roles){
  if(!['context','detail'].includes(role))continue;
  const incoming=edges.filter(e=>e.to===id),outgoing=edges.filter(e=>e.from===id);
  if(incoming.length!==1||outgoing.length!==1||incoming[0].type!=='progress'||outgoing[0].type!=='progress')continue;
  edges.splice(edges.indexOf(incoming[0]),1);edges.splice(edges.indexOf(outgoing[0]),1);
  edges.push({from:incoming[0].from,to:outgoing[0].to,type:'progress'});roles.delete(id);
 }
 return JSON.stringify([[...roles.values()].sort(),edges.map(e=>[roles.get(e.from),e.type,roles.get(e.to)].join(':')).sort()]);
}
/** @param {any} portfolio */
export function checkLumaPortfolio(portfolio){
 if(!isRecord(portfolio)||!isRecord(portfolio.request))return blocked(['Portfolio and request required']);
 const plan=planLumaMission(portfolio.request);
 if(!plan.valid||!("request" in plan)||!("strategy" in plan))return blocked(plan.errors);
 if(portfolio.request.profile!==plan.request.profile)return blocked(['Bind the explicit resolved profile before portfolio evaluation']);
 const result=evaluateInventionPortfolio(portfolio),errors=[...result.errors];
 if(!result.readyForImplementation||!result.creativeQuality?.readyForPrototype)errors.push('Inherited invention and composition gates must pass');
 let craftAssessment=null;
 if(plan.strategy?.profile==='adaptive-invention'){
  craftAssessment=evaluateLumaCraft(portfolio.lumaCraft,portfolio.request);
  if(!craftAssessment.valid)errors.push(...craftAssessment.errors);
  const journeys=portfolio.qualityPacket?.journeys;
  if(!Array.isArray(journeys))errors.push('Source-bound journeys required');
  else try{
   const keys=journeys.map(journeyFingerprint);
   if(new Set(keys).size!==keys.length)errors.push('Duplicate behavioral topology after collapsing decorative path steps');
  }catch{errors.push('Malformed behavioral topology');}
  const reviews=portfolio.lumaComparisons;
  const ids=Array.isArray(portfolio.concepts)?portfolio.concepts.filter(c=>isRecord(c)&&typeof c.id==="string").map(c=>c.id):[];
  const pairs=ids.flatMap((a,i)=>ids.slice(i+1).map(b=>JSON.stringify([a,b].sort())));
  const seen=new Set(),paths=new Set(),hashes=new Set();
  if(!Array.isArray(reviews)||reviews.length!==pairs.length)errors.push('Every pair requires a structured mechanism comparison');
  else for(const r of reviews){
   const key=Array.isArray(r?.conceptIds)?JSON.stringify([...r.conceptIds].sort()):'';
   if(!pairs.includes(key)||seen.has(key)||r.sameMechanism!==false||typeof r.taskDifference!=='string'||r.taskDifference.trim().length<24||typeof r.falsifier!=='string'||r.falsifier.trim().length<24||typeof r.artifactPath!=='string'||!/^[a-f0-9]{64}$/.test(r.artifactSha256??''))errors.push('Invalid or unresolved pairwise mechanism comparison: '+key);
   if(paths.has(r?.artifactPath)||hashes.has(r?.artifactSha256))errors.push("Reused pairwise artifact");
   seen.add(key);paths.add(r?.artifactPath);hashes.add(r?.artifactSha256);
  }
 }
 return {...result,craftAssessment,valid:errors.length===0,readyForImplementation:false,readyForEvidence:errors.length===0,status:errors.length?'BLOCKED/UNVERIFIED':'STRUCTURED_REVIEW_REQUIRED',targetCertified:false,implementationAuthorized:false,errors};
}
/** @param {any} portfolio @param {string} evidenceRoot */
export async function verifyLumaPortfolio(portfolio,evidenceRoot){
 const check=checkLumaPortfolio(portfolio);
 if(!check.valid)return check;
 const errors=[];
 if(!["MAX","OMEGA"].includes(portfolio.request.profile)&&portfolio.request.kind!=='repair'&&portfolio.request.kind!=='polish'){
  const snapshots=portfolio.lumaSourceSnapshot;
  if(!Array.isArray(snapshots)||snapshots.length!==portfolio.request.sourceEvidenceIds.length||new Set(snapshots.map(s=>s?.evidenceId)).size!==snapshots.length||new Set(snapshots.map(s=>s?.artifactPath)).size!==snapshots.length)errors.push('Exact source snapshot required for STANDARD material design');
  else for(const a of snapshots){
   try{
    const file=await readRegularFile(evidenceRoot,a.artifactPath,{maximumBytes:16*1024*1024});
    if(!portfolio.request.sourceEvidenceIds.includes(a.evidenceId)||!file.bytes||file.sha256!==a.artifactSha256)errors.push('Stale or unbound source: '+a.artifactPath);
   }catch{errors.push('Unreadable source snapshot');}
  }
 }
 if(["MAX","OMEGA"].includes(portfolio.request.profile)){
  const artifacts=await verifySupremeArtifacts(portfolio.supremePacket,evidenceRoot);
  if(!artifacts.valid)errors.push(...artifacts.errors);
  // A hash alone is not a finding. Require role-specific structured records.
  for(const a of [...portfolio.supremePacket.findings,...portfolio.supremePacket.comparisons]){
   try{
    const file=await readRegularJson(evidenceRoot,a.artifactPath);
    const d=file.value;
    if(file.sha256!==a.artifactSha256||!isRecord(d)||d.kind!==(a.division?'division':'comparison')||d.subject!==(a.division??a.reference)||typeof d.observation!=='string'||d.observation.trim().length<32||!Array.isArray(d.sourceEvidenceIds)||!d.sourceEvidenceIds.length||!d.sourceEvidenceIds.every(id=>portfolio.request.sourceEvidenceIds.includes(id)))errors.push('Invalid structured evidence: '+a.artifactPath);
   }catch{errors.push('Unreadable structured evidence: '+a.artifactPath);}
  }
 }
 for(const r of portfolio.lumaComparisons??[]){
  try{
   const file=await readRegularJson(evidenceRoot,r.artifactPath);
   const d=file.value;
   if(file.sha256!==r.artifactSha256||!isRecord(d)||d.kind!=='mechanism-comparison'||d.sameMechanism!==false||sha256Canonical(d.conceptIds)!==sha256Canonical(r.conceptIds)||d.taskDifference!==r.taskDifference||d.falsifier!==r.falsifier)errors.push('Unbound pairwise evidence: '+r.artifactPath);
  }catch{errors.push('Unreadable pairwise evidence: '+r.artifactPath);}
 }
 return {...check,valid:!errors.length,readyForEvidence:!errors.length,readyForImplementation:!errors.length,status:errors.length?'BLOCKED/UNVERIFIED':'ADVISORY_EVIDENCE_READY',implementationAuthorized:false,targetCertified:false,errors};
}
