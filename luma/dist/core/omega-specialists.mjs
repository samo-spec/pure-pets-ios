import { isRecord,hasSubstantiveText,sha256Canonical,readRegularJson } from '../evidence/primitives.mjs';
import path from 'node:path';
export const SPECIALISTS=Object.freeze([
 {id:'luma',title:'Orchestration',criteria:['scope-ownership','source-baseline','omega-plan','defect-convergence','handoff']},
 {id:'luma-brand-steward',title:'Brand Steward',criteria:['token-provenance','contrast-states','type-locale','asset-authority','cross-screen-identity']},
 {id:'luma-creative-director',title:'Creative Director',criteria:['product-dna','mechanism-divergence','comparative-falsification','rendered-critique','concept-synthesis']},
 {id:'luma-motion-director',title:'Motion Director',criteria:['causal-transition','interrupt-reversal','reduce-motion','frame-profile','lifecycle-cancellation']},
 {id:'luma-native-ux-intelligence',title:'Native UX Intelligence',criteria:['task-navigation','async-recovery','focus-ime','assistive-technology','adaptive-rtl']},
 {id:'luma-parity',title:'Parity',criteria:['behavior-ledger','contract-preservation','action-coverage','state-owner','regression-diff']},
 {id:'luma-proof',title:'Independent Proof',criteria:['artifact-integrity','target-binding','attester-independence','freshness','zero-open-defects']},
 {id:'luma-studio',title:'Native Studio',criteria:['native-source','component-integration','state-coverage','build-test','performance']},
 {id:'luma-visual-lab',title:'Visual Lab',criteria:['actual-render','appearance-pair','locale-size-matrix','pixel-regions','capture-provenance']}
].map(s=>Object.freeze({...s,criteria:Object.freeze(s.criteria),target:100})));
/** @param {any} v */
const meaningful=v=>hasSubstantiveText(v,{minimumLength:12,minimumUniqueTokens:3});
/** @param {string[]} errors */
const locked=errors=>({valid:false,status:'BLOCKED/UNVERIFIED',verifiedScore:null,targetCertified:false,errors});
/** @param {any} request */
export function planSpecialists(request){
 if(!isRecord(request)||!['ios','ipados','android'].includes(request.platform)||!meaningful(request.target)||!Array.isArray(request.sourceEvidenceIds)||request.sourceEvidenceIds.length<1||request.sourceEvidenceIds.length>64||new Set(request.sourceEvidenceIds).size!==request.sourceEvidenceIds.length||request.sourceEvidenceIds.some(x=>typeof x!=='string'||!x.trim()))return locked(['Explicit target, native platform and unique source evidence IDs required']);
 return {valid:true,status:'PLAN_READY',requestSha256:sha256Canonical(request),specialists:SPECIALISTS,targetCertified:false,verifiedScore:null,errors:[]};
}
/** @param {any} request @param {any} records @param {any} evidenceRoot */
export async function reviewSpecialists(request,records,evidenceRoot){
 const plan=planSpecialists(request);
 if(!plan.valid||!('requestSha256' in plan))return plan;
 if(!Array.isArray(records)||records.length!==SPECIALISTS.length||typeof evidenceRoot!=='string'||!path.isAbsolute(evidenceRoot))return locked(['Nine specialist records and absolute evidence root required']);
 const errors=[],seen=new Set(),paths=new Set(),hashes=new Set();
 for(const r of records){
  const specialist=SPECIALISTS.find(s=>s.id===r?.id);
  if(!specialist||seen.has(r.id)||typeof r.artifactPath!=='string'||typeof r.artifactSha256!=='string'||paths.has(r.artifactPath)||hashes.has(r.artifactSha256)){errors.push('Unknown, duplicate or reused specialist evidence');continue;}
  seen.add(r.id);paths.add(r.artifactPath);hashes.add(r.artifactSha256);
  try{
   const file=await readRegularJson(evidenceRoot,r.artifactPath),d=file.value;
   if(file.sha256!==r.artifactSha256||!isRecord(d)||d.specialistId!==r.id||d.requestSha256!==plan.requestSha256||!Array.isArray(d.criteria)||d.criteria.length!==specialist.criteria.length||!Array.isArray(d.openDefects)||d.openDefects.length!==0){errors.push('Stale, incomplete or defective specialist record: '+r.id);continue;}
   const ids=new Set(),observations=new Set();
   for(const c of d.criteria){
    if(!isRecord(c)||!specialist.criteria.includes(c.id)||ids.has(c.id)||c.passed!==true||!meaningful(c.observation)||observations.has(c.observation)||!Array.isArray(c.sourceEvidenceIds)||!c.sourceEvidenceIds.length||!c.sourceEvidenceIds.every(x=>request.sourceEvidenceIds.includes(x))){errors.push('Unresolved or unbound criterion: '+r.id);continue;}
    ids.add(c.id);observations.add(c.observation);
   }
  }catch{errors.push('Unavailable or unsafe evidence: '+r.id);}
 }
 return errors.length?locked(errors):{valid:true,status:'ADVISORY_SPECIALIST_EVIDENCE_READY',verifiedScore:null,targetCertified:false,independentReviewRequired:true,errors:[]};
}
