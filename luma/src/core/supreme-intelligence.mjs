import {LUMA_MINIMUM_DIMENSION} from './luma-craft.mjs';
import { hasSubstantiveText, hasText, isRecord, sha256Canonical, semanticTokens, assertSafeRelativePath, readRegularFile } from '../evidence/primitives.mjs';

// Planning, comparative judgment, file integrity and authenticated proof are separate.
export const DIVISIONS = Object.freeze(['invention','art','human-experience','native-engineering','correction','independent-proof']);
export const SUPREME_DIMENSIONS = Object.freeze([
 ['creative-intelligence','Challenge assumptions; record counterexamples, uncertainty, and reasoned convergence.'],
 ['idea-generation','Explore distinct causal mechanisms and reject cosmetic variants.'],
 ['category-invention','Compare real baseline and external references; falsify the claimed advantage.'],
 ['artistic-mastery','Inspect authored composition, iconography, materials and expressive restraint.'],
 ['composition-typography','Measure optical balance, typography, contrast, adaptive layout and Arabic shaping.'],
 ['native-engineering','Preserve contracts; profile actual rendering, memory, concurrency and image work.'],
 ['ux-engineering','Verify discoverability, recovery, focus, accessibility and user task outcomes.'],
 ['motion-craft','Verify causal transitions, interruption, cancellation, reduced motion and frame pacing.'],
 ['cross-screen-coherence','Compare source-owned tokens, components, flows and neighboring screens.'],
 ['independent-verification','Authenticate independent reviewers, current source, captured artifacts and runtime proof.'],
].map(([id,obligation])=>Object.freeze({id,obligation,minimumTarget:LUMA_MINIMUM_DIMENSION})));
const text = v => hasSubstantiveText(v,{minimumLength:8,minimumUniqueTokens:2});
const id = v => hasText(v,128);
const hash = v => typeof v === 'string' && /^[a-f0-9]{64}$/.test(v) && new Set(v).size>=4;
const norm = v => semanticTokens(v).filter(t=>!/^[\p{N}]+$/u.test(t)).join(' ');
const axes = ['taskModel','topology','interaction','recovery'];
const blocked = errors => ({valid:false,status:'BLOCKED/UNVERIFIED',errors,readyForReview:false,targetCertified:false});
const unique = values => new Set(values).size===values.length;
function comparable(a,b) {
 const x=new Set(norm(a).split(' ').filter(Boolean)),y=new Set(norm(b).split(' ').filter(Boolean));
 const union=new Set([...x,...y]);
 return union.size===0 || [...x].filter(t=>y.has(t)).length/union.size>=0.8;
}
function duplicate(value,prior) {return prior.some(other=>comparable(value,other));}
function safeDigest(value) {try{return sha256Canonical(value);}catch{return null;}}
function validArtifact(a) {
 if(!isRecord(a)||!hash(a.artifactSha256))return false;
 try{assertSafeRelativePath(a.artifactPath);return true;}catch{return false;}
}
export function planSupreme(request) {
 if (!isRecord(request) || !text(request.target) || !['repair','polish','redesign','invent'].includes(request.mode) || !['low','medium','high'].includes(request.risk) || !Number.isFinite(request.budgetMinutes) || request.budgetMinutes < 1 || request.budgetMinutes > 480) return blocked(['Invalid bounded request']);
 const omega = request.profile === 'OMEGA';
 if(request.profile!==undefined && !['MAX','OMEGA'].includes(request.profile))return blocked(['Invalid supreme profile']);
 const material = ['redesign','invent'].includes(request.mode);
 const minimumConcepts = material ? (omega ? 6 : request.risk === 'high' || request.mode === 'invent' ? 4 : 3) : 1;
 const minimumRounds = material ? (omega?3:2) : 1;
 const enough = request.budgetMinutes >= (material ? omega ? Math.max(minimumConcepts * 8 + 10,minimumRounds*20) : minimumConcepts * 8 + 10 : 1);
 const maximumConcepts=material?Math.max(minimumConcepts,Math.min(12,Math.floor((request.budgetMinutes-10)/8))):1;
 const maximumRounds=material?Math.min(omega?9:6,maximumConcepts,Math.max(minimumRounds,Math.floor(request.budgetMinutes/20))):1;
 return {valid:enough,status:enough?'PLAN_READY':'BLOCKED/UNVERIFIED',errors:enough?[]:['Insufficient MAX exploration budget; explicitly rescope or increase budget'],minimumConcepts,minimumRounds,maximumConcepts,maximumRounds,maximumCorrectionPasses:material?Math.min(omega?12:8,Math.max(2,Math.floor(request.budgetMinutes/25))):1,divisions:[...DIVISIONS],dimensions:omega?SUPREME_DIMENSIONS.map(d=>({...d,minimumTarget:100})):SUPREME_DIMENSIONS,workPackets:material?[
  {division:'invention',deliverables:['baseline task friction','distinct mechanism hypotheses','external comparison and falsification'],territories:['radical simplicity','information architecture','native interaction','contextual adaptation','accessibility-led invention','cross-domain mechanisms']},
  {division:'art',deliverables:['composition alternatives','optical type and Arabic layout','semantic material and iconography','pixel-level critique']},
  {division:'human-experience',deliverables:['task journeys','recovery paths','first-use and assistive task observations']},
  {division:'native-engineering',deliverables:['source-owned integration','behavior ledger','primary-task/navigation/stress performance profiles']},
  {division:'correction',deliverables:['baseline and candidate captures','defect ledger','revision-specific retest']},
  {division:'independent-proof',deliverables:['separate reviewer','host-bound artifact verification','ten signed dimension judgments']}
 ]:[],independentExecutionRequired:material,targetCertified:false,automaticModelCall:false};
}
export function supremeTargetDigest(packet) {
 return safeDigest({target:packet.request?.target,sourceSnapshot:packet.sourceSnapshot});
}
export function supremeScopeDigest(packet) {
 return safeDigest(Object.fromEntries(Object.entries(packet).filter(([key])=>key!=='binding')));
}
export function supremePortfolioDigest(portfolio) {
 return safeDigest({request:portfolio.request,concepts:portfolio.concepts,selection:portfolio.selection,explorationLog:portfolio.explorationLog,qualityPacket:portfolio.qualityPacket??null,lumaCraft:portfolio.lumaCraft??null,lumaComparisons:portfolio.lumaComparisons??null});
}
export function supremeRequest(request) {
 return {target:request.target,mode:request.kind,risk:request.risk,budgetMinutes:request.budgetMinutes,...(request.profile==="OMEGA"?{profile:"OMEGA"}:{})};
}
export function assessSupreme(packet) {
 if (!isRecord(packet)) return blocked(['Packet required']);
 const plan = planSupreme(packet.request);
 if (!plan.valid) return blocked(plan.errors);
 const errors = [];
 const material = plan.minimumConcepts > 1;
 const concepts = packet.concepts;
 const ids = new Set();
 const signatures = [], hypotheses=[], falsifiers=[];
 if (!Array.isArray(concepts) || concepts.length < plan.minimumConcepts || concepts.length > plan.maximumConcepts) errors.push('Concept count outside MAX bounds');
 else for (const c of concepts) {
  if (!isRecord(c) || !id(c.id) || ids.has(c.id) || !text(c.hypothesis) || !text(c.falsifier) || !isRecord(c.signature) || !axes.every(a=>text(c.signature[a]))) {errors.push('Invalid or duplicate concept');continue;}
  ids.add(c.id);
  const signature=axes.map(a=>c.signature[a]);
  if(signatures.some(s=>s.filter((v,i)=>!comparable(v,signature[i])).length<2)) errors.push('Insufficient mechanism divergence; numeric or cosmetic variants do not qualify');
  if(duplicate(c.hypothesis,hypotheses)||duplicate(c.falsifier,falsifiers))errors.push('Repeated hypotheses or falsification tests');
  signatures.push(signature);hypotheses.push(c.hypothesis);falsifiers.push(c.falsifier);
 }
 const rounds = packet.rounds;
 const seen = new Set(),discoveries=[],challenges=[];
 if (!Array.isArray(rounds) || rounds.length<plan.minimumRounds || rounds.length>plan.maximumRounds) errors.push('Exploration rounds outside bounds');
 else for(const [i,r] of rounds.entries()){
  if(!isRecord(r)||r.number!==i+1||!Array.isArray(r.conceptIds)||!r.conceptIds.length||r.conceptIds.length>plan.maximumConcepts||!text(r.discovery)||!text(r.challenge)) {errors.push('Invalid exploration round');continue;}
  if(duplicate(r.discovery,discoveries)||duplicate(r.challenge,challenges))errors.push('Exploration rounds must add distinct discoveries and challenges');
  discoveries.push(r.discovery);challenges.push(r.challenge);
  for(const cid of r.conceptIds){if(!ids.has(cid)||seen.has(cid))errors.push('Unknown or reused concept in rounds');seen.add(cid);}
 }
 if(seen.size!==ids.size)errors.push('Unaccounted concepts');
 if(!ids.has(packet.selectedId))errors.push('Selected concept not in portfolio');
 const rejected=packet.rejections;
 if(!Array.isArray(rejected)||rejected.length!==Math.max(0,ids.size-1)||!unique(rejected.map(r=>r?.id))||rejected.some(r=>!isRecord(r)||!ids.has(r.id)||r.id===packet.selectedId||!text(r.reason))) errors.push('Every rejected alternative needs a unique comparative reason');
 else if(rejected.some((r,i)=>duplicate(r.reason,rejected.slice(0,i).map(x=>x.reason))))errors.push('Repeated comparative rejection rationale');
 const findings=packet.findings;
 const roles=new Set(), observations=[];
 if(!Array.isArray(findings)||findings.length!==DIVISIONS.length) errors.push('Six division findings required');
 else for(const f of findings){
  if(!isRecord(f)||!DIVISIONS.includes(f.division)||roles.has(f.division)||f.status!=='pass'||!text(f.observation)||!validArtifact(f)||duplicate(f.observation,observations)) {errors.push('Missing, duplicate, failed or unbound division finding');continue;}
  roles.add(f.division);observations.push(f.observation);
 }
 const comparisons=packet.comparisons??[];
 if(material){
  if(!Array.isArray(comparisons)||comparisons.length<(packet.request.profile==="OMEGA"?3:2)||comparisons.length>20||comparisons.some(c=>!isRecord(c)||!text(c.reference)||!validArtifact(c)||!text(c.differentiator))) errors.push('Distinct external comparison artifacts required (MAX: two; OMEGA: three)');
  else if(comparisons.some((c,i)=>duplicate(c.reference,comparisons.slice(0,i).map(x=>x.reference))||duplicate(c.differentiator,comparisons.slice(0,i).map(x=>x.differentiator))))errors.push('Repeated comparison reference or differentiator');
 }else if(!Array.isArray(comparisons)||comparisons.length!==0)errors.push('Focused repair does not use the material comparison contract');
 const sources=packet.sourceSnapshot;
 if(!Array.isArray(sources)||sources.length<1||sources.length>64||sources.some(s=>!validArtifact(s)||!id(s.evidenceId))||!unique(sources.map(s=>s.evidenceId)))errors.push('Current source snapshot with unique evidence IDs required');
 const all=[...(Array.isArray(findings)?findings:[]),...(Array.isArray(comparisons)?comparisons:[]),...(Array.isArray(sources)?sources:[])];
 if(!unique(all.map(a=>a?.artifactPath))||!unique(all.map(a=>a?.artifactSha256)))errors.push('Repeated artifact path or digest across evidence roles');
 const scope=supremeScopeDigest(packet);
 if(!scope||!isRecord(packet.binding)||packet.binding.scopeSha256!==scope||packet.binding.targetScopeSha256!==supremeTargetDigest(packet))errors.push('Missing or stale target, scope, concept and source binding');
 if(!id(packet.authorId)||!id(packet.reviewerId)||!norm(packet.authorId)||!norm(packet.reviewerId)||comparable(packet.authorId,packet.reviewerId)) errors.push('Distinct author and reviewer declarations required');
 if(!Array.isArray(packet.openDefects)||packet.openDefects.length!==0) errors.push('Unresolved defects block convergence');
 return {valid:errors.length===0,status:errors.length?'BLOCKED/UNVERIFIED':'ADVISORY_REVIEW_READY',errors,readyForReview:errors.length===0,reviewerProvenanceVerified:false,artifactHashesVerified:false,marketNoveltyVerified:false,targetCertified:false};
}
export function assessSupremeForPortfolio(portfolio) {
 const packet=portfolio.supremePacket;
 const result=assessSupreme(packet);
 if(!result.valid)return result;
 const errors=[];
 if(safeDigest(packet.request)!==safeDigest(supremeRequest(portfolio.request))||packet.binding.portfolioSha256!==supremePortfolioDigest(portfolio))errors.push('MAX packet does not match current implementation portfolio');
 if(packet.selectedId!==portfolio.selection?.selectedConceptId||packet.authorId!==portfolio.selection?.creativeAuthorId||packet.reviewerId!==portfolio.selection?.assessmentReviewerId)errors.push('MAX selection or owner mismatch');
 if(!Array.isArray(portfolio.concepts)||packet.concepts.length!==portfolio.concepts.length||packet.concepts.some(c=>{
  const p=portfolio.concepts.find(x=>x?.id===c.id);
  const sig=p?.structuralSignature;
  return !sig||c.hypothesis!==p.invention?.hypothesis||c.falsifier!==p.invention?.falsificationTest||c.signature.taskModel!==sig.navigationFocusModel||c.signature.topology!==sig.informationTopology||c.signature.interaction!==sig.signatureInteraction||c.signature.recovery!==sig.stateRecoveryModel;
 }))errors.push('MAX concepts must be exact projections of the actual portfolio');
 if(!Array.isArray(portfolio.explorationLog)||packet.rounds.length!==portfolio.explorationLog.length||packet.rounds.some((r,i)=>safeDigest([...r.conceptIds].sort())!==safeDigest([...(portfolio.explorationLog[i]?.conceptIds??[])].sort())))errors.push('MAX rounds must match actual exploration');
 if(!Array.isArray(portfolio.request.sourceEvidenceIds)||safeDigest(packet.sourceSnapshot.map(s=>s.evidenceId).sort())!==safeDigest([...portfolio.request.sourceEvidenceIds].sort()))errors.push('MAX source snapshot must cover exact source IDs');
 if(!Array.isArray(portfolio.selection?.rejectedConcepts)||packet.rejections.some(r=>!portfolio.selection.rejectedConcepts.some(x=>x.conceptId===r.id&&x.rationale===r.reason)))errors.push('MAX rejections must match actual selection');
 return errors.length?blocked(errors):result;
}
// Read actual bytes with the established traversal/symlink/size protections.
// Valid bytes do not authenticate reviewer identity or prove artistic merit.
export async function verifySupremeArtifacts(packet,evidenceRoot) {
 const result=assessSupreme(packet);
 if(!result.valid)return result;
 const errors=[];
 for(const a of [...packet.sourceSnapshot,...packet.findings,...(packet.comparisons??[])]){
  try {
   const actual=await readRegularFile(evidenceRoot,a.artifactPath,{maximumBytes:16*1024*1024});
   if(!actual.bytes||actual.sha256!==a.artifactSha256)errors.push('Stale or empty artifact: '+a.artifactPath);
  }catch{errors.push('Unavailable or unsafe artifact: '+a.artifactPath);}
 }
 return {...result,valid:errors.length===0,readyForReview:errors.length===0,status:errors.length?'BLOCKED/UNVERIFIED':'ARTIFACT_BYTES_VERIFIED_ADVISORY',artifactHashesVerified:errors.length===0,errors};
}
