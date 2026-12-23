// V8 Paradigm Genome: compare functional/topological differences, never claim market novelty.
import { isRecord } from '../evidence/primitives.mjs';
const FIELDS=['informationTopology','dominantRegion','navigationFocusModel','disclosureStrategy','signatureInteraction','motionModel','stateRecoveryModel','adaptationModel'];
const text = v => typeof v==='string'&&v.trim().length>=3&&v.length<=512;
const canonical = v => v.normalize('NFKC').toLocaleLowerCase('en').replace(/[^\p{L}\p{N}]+/gu,' ').trim();
/** @param {{genome?: any}} options */
export function analyzeParadigmGenome({genome}={}){
 const errors=[];
 if(!isRecord(genome))return {valid:false,targetCertified:false,errors:['genome is required']};
 if(!text(genome.domain))errors.push('domain must be supplied');
 if(!Array.isArray(genome.concepts)||genome.concepts.length<2||genome.concepts.length>12)errors.push('provide 2..12 concepts');
 const concepts=Array.isArray(genome.concepts)?genome.concepts.slice(0,12):[];
 const ids=concepts.map(c=>c?.id);
 if(new Set(ids).size!==ids.length)errors.push('concept ids must be unique');
 for(const [i,c] of concepts.entries()){
  if(!isRecord(c)||!text(c.id)||!isRecord(c.signature)) {errors.push(`concept ${i} needs id and structural signature`);continue;}
  for(const f of FIELDS)if(!text(c.signature[f]))errors.push(`concept ${c.id} missing structural signature ${f}`);
  if(!Array.isArray(c.mechanisms)||c.mechanisms.length<1||c.mechanisms.length>12||c.mechanisms.some(m=>!text(m)))errors.push(`concept ${c.id} needs useful mechanisms`);
 }
 if(errors.length)return {valid:false,status:'BLOCKED/UNVERIFIED',targetCertified:false,errors};
 const pairs=[];
 for(let i=0;i<concepts.length;i++)for(let j=i+1;j<concepts.length;j++){
  const a=concepts[i],b=concepts[j];
  const changedFields=FIELDS.filter(f=>canonical(a.signature[f])!==canonical(b.signature[f]));
  const sharedMechanisms=a.mechanisms.filter(m=>b.mechanisms.map(canonical).includes(canonical(m)));
  const distinct=changedFields.length>=2 && sharedMechanisms.length<Math.min(a.mechanisms.length,b.mechanisms.length);
  pairs.push({conceptA:a.id,conceptB:b.id,changedFields,sharedMechanisms,distinct,
   reason:distinct?'STRUCTURALLY_DIVERGENT':changedFields.length===0?'STRUCTURAL_DUPLICATE':'INSUFFICIENT_MECHANISM_DIVERGENCE'});
 }
 return {valid:true,domain:genome.domain,pairs,structuralDiversitySatisfied:pairs.every(p=>p.distinct),marketNoveltyVerified:false,
  limitations:['Comparisons are between supplied concepts, not against market products or art history.','Synonymic or paraphrased descriptions can evade textual matching; independent semantic and rendered review is required.'],targetCertified:false,errors:[]};
}
