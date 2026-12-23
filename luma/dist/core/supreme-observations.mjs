import { hasText, hasSubstantiveText, isRecord, isSha256, sameStringSet, semanticTokens } from '../evidence/primitives.mjs';
const failure=errors=>({valid:false,errors,targetCertified:false});
const meaningful=v=>hasSubstantiveText(v,{minimumLength:20,minimumUniqueTokens:4});
const unique=values=>new Set(values).size===values.length;
const median=values=>{
 const sorted=[...values].sort((a,b)=>a-b),mid=Math.floor(sorted.length/2);
 return sorted.length===0?null:sorted.length%2?sorted[mid]:(sorted[mid-1]+sorted[mid])/2;
};
const validTrial=v=>isRecord(v)&&typeof v.completed==='boolean'&&Number.isFinite(v.durationMs)&&v.durationMs>0&&v.durationMs<=86400000&&Number.isSafeInteger(v.errors)&&v.errors>=0&&v.errors<=1000;
// Paired descriptive results, not statistical significance, participant provenance or causality.
export function analyzePairedStudy(study){
 if(!isRecord(study)||!Array.isArray(study.taskIds)||study.taskIds.length<1||study.taskIds.length>32||study.taskIds.some(t=>!hasText(t,128))||!unique(study.taskIds)||!Array.isArray(study.trials)||study.trials.length<5||study.trials.length>2500)return failure(['Bounded paired study required']);
 const errors=[],tasks=[],seen=new Set();
 for(const row of study.trials){
  if(!isRecord(row)||!study.taskIds.includes(row.taskId)||!hasText(row.participantId,128)||!['baseline-first','candidate-first'].includes(row.order)||!validTrial(row.baseline)||!validTrial(row.candidate)){
   errors.push('Invalid paired participant/task observation');continue;
  }
  const key=JSON.stringify([row.taskId,row.participantId]);
  if(seen.has(key))errors.push('Duplicate paired participant/task observation');
  seen.add(key);
 }
 if(errors.length)return failure(errors);
 for(const taskId of study.taskIds){
  const rows=study.trials.filter(t=>t.taskId===taskId),n=rows.length;
  const first=rows.filter(r=>r.order==='baseline-first').length;
  if(n<5||Math.abs(first-(n-first))>1){errors.push('Insufficient or unbalanced paired trials: '+taskId);continue;}
  const bCompleted=rows.filter(r=>r.baseline.completed).length,cCompleted=rows.filter(r=>r.candidate.completed).length;
  const bErrors=rows.reduce((sum,r)=>sum+r.baseline.errors,0)/n,cErrors=rows.reduce((sum,r)=>sum+r.candidate.errors,0)/n;
  const matched=rows.filter(r=>r.baseline.completed&&r.candidate.completed);
  const bMedian=median(matched.map(r=>r.baseline.durationMs)),cMedian=median(matched.map(r=>r.candidate.durationMs));
  if(cCompleted<bCompleted||cErrors>bErrors||(bMedian!==null&&cMedian!==null&&cMedian>bMedian*1.1))errors.push('Candidate regresses completion, errors or paired duration: '+taskId);
  if(rows.some(r=>r.baseline.completed&&(!r.candidate.completed||r.candidate.durationMs>r.baseline.durationMs*2||r.candidate.errors>r.baseline.errors+1)))errors.push('Severe individual task regression: '+taskId);
  const improved=(cCompleted-bCompleted)/n>=0.1||bErrors-cErrors>=0.2||(bMedian!==null&&cMedian!==null&&cMedian<=bMedian*0.9);
  tasks.push({taskId,participants:n,baselineCompletionRate:bCompleted/n,candidateCompletionRate:cCompleted/n,baselineMeanErrors:bErrors,candidateMeanErrors:cErrors,baselineMedianMs:bMedian,candidateMedianMs:cMedian,matchedCompletions:matched.length,improved});
 }
 return {valid:errors.length===0,errors,tasks,improved:errors.length===0&&tasks.some(t=>t.improved),causalSuperiorityVerified:false,participantProvenanceVerified:false,targetCertified:false};
}
export const ARTISTIC_LENSES=Object.freeze(['originality','product-relevance','composition','typography','color-material','legibility','affordances','brand','adaptation','fidelity']);
export function runtimeObservationIds(platform,kind){
 if(!['ios','ipados','android'].includes(platform))return [];
 if(kind==='accessibility')return [platform==='android'?'talkback':'voiceover','font-scale','rtl-ltr','mixed-script','keyboard-focus','contrast-targets','non-color','reduce-motion'];
 if(kind==='motion')return ['causality','interruption','cancellation','reduced-motion','frame-pacing'];
 return [];
}
export function validateRuntimeObservations(input,platform,kind){
 const required=runtimeObservationIds(platform,kind);
 if(!required.length||!isRecord(input)||!Array.isArray(input.checks)||!sameStringSet(input.checks.map(c=>c?.id),required))return failure(['Complete platform-specific runtime checks required']);
 const invalid=input.checks.some(c=>!isRecord(c)||c.passed!==true||!meaningful(c.observation)||/\b(?:failed|cannot complete|not working|unusable)\b/i.test(c.observation));
 if(invalid)return failure(['Runtime check failed or is unsubstantiated']);
 if(!unique(input.checks.map(c=>semanticTokens(c.observation).join(' '))))return failure(['Repeated runtime observations']);
 return {valid:true,errors:[],verifiedChecks:required,nativeExecutionVerified:false,targetCertified:false};
}
export function analyzeDesignDNA(input){
 if(!isRecord(input)||!isRecord(input.roles)||Object.keys(input.roles).length<2||Object.keys(input.roles).length>64||Object.values(input.roles).some(t=>!hasText(t,256))||!Array.isArray(input.screens)||input.screens.length<2||input.screens.length>32)return failure(['At least two source-backed screens and semantic roles required']);
 const errors=[];
 if(!unique(input.screens.map(s=>s?.id))||!unique(input.screens.map(s=>s?.sourcePath))||!unique(input.screens.map(s=>s?.sourceSha256)))errors.push('Duplicate screens or source evidence');
 for(const screen of input.screens){
  if(!isRecord(screen)||!hasText(screen.id,128)||!hasText(screen.sourcePath,1024)||!isSha256(screen.sourceSha256)||!isRecord(screen.tokens)||!sameStringSet(Object.keys(screen.tokens),Object.keys(input.roles))){errors.push('Incomplete screen token mapping');continue;}
  for(const role of Object.keys(input.roles))if(screen.tokens[role]!==input.roles[role])errors.push('Semantic token drift: '+screen.id+'/'+role);
 }
 return {valid:errors.length===0,errors,screensAnalyzed:input.screens.length,sourceResolved:false,targetCertified:false};
}
export function validatePixelCritique(input){
 if(!isRecord(input)||!Array.isArray(input.findings)||!sameStringSet(input.findings.map(f=>f?.id),ARTISTIC_LENSES))return failure(['Ten distinct pixel critique lenses required']);
 const errors=[],observations=[];
 for(const f of input.findings){
  const region=f?.region;
  if(!isRecord(f)||!['pass','fail'].includes(f.status)||!meaningful(f.observation)||!meaningful(f.correction)||!isRecord(region)||![region.x,region.y,region.width,region.height].every(Number.isFinite)||region.x<0||region.y<0||region.width<=0||region.height<=0||region.x+region.width>1||region.y+region.height>1){errors.push('Missing or invalid bound pixel critique: '+String(f?.id));continue;}
  observations.push(semanticTokens(f.observation).join(' '));
 }
 if(!unique(observations))errors.push('Repeated pixel review observations');
 return {valid:errors.length===0,errors,allPassed:errors.length===0&&input.findings.every(f=>f.status==='pass'),subjectiveJudgmentAuthenticated:false,targetCertified:false};
}
