import {LUMA_TARGET_POINTS,LUMA_MINIMUM_DIMENSION} from './luma-craft.mjs';
import {verifyLumaPortfolio} from './luma.mjs';
import { analyzePairedStudy, validateRuntimeObservations, analyzeDesignDNA, validatePixelCritique } from "./supreme-observations.mjs";
import { evaluateInventionPortfolio } from "./invention-engine.mjs";
import { SUPREME_DIMENSIONS, verifySupremeArtifacts } from './supreme-intelligence.mjs';
import { isRecord, hasText, hasSubstantiveText, isSha256, readRegularFile, readRegularJson, sha256Canonical, sameStringSet } from '../evidence/primitives.mjs';
import { assertHostTrustContext, loadAnchoredTrustPolicy, validateFreshTimestamp, verifyRoleAttestations } from '../evidence/trust.mjs';
import { decodePng, isUniformImage } from '../analyzers/image-metrics.mjs';
import { verifyPerformanceMetrics } from './performance-policy.mjs';

export const SUPREME_EVIDENCE_REQUIREMENTS = Object.freeze({
 'creative-intelligence':['design-portfolio','review-record'],
 'idea-generation':['design-portfolio','comparative-study'],
 'category-invention':['originality-comparison','comparative-study','baseline-render','candidate-render'],
 'artistic-mastery':['candidate-render','review-record'],
 'composition-typography':['candidate-render','accessibility-runtime','review-record'],
 'native-engineering':['native-build','native-tests','engineering-profile'],
 'ux-engineering':['comparative-study','accessibility-runtime','native-tests'],
 'motion-craft':['motion-runtime','engineering-profile'],
 'cross-screen-coherence':['cross-screen','candidate-render','native-tests'],
 'independent-verification':['review-record','native-build','native-tests','engineering-profile']
});
const requiredKinds=Object.freeze([...new Set(Object.values(SUPREME_EVIDENCE_REQUIREMENTS).flat())]);
const meaningful=v=>hasSubstantiveText(v,{minimumLength:20,minimumUniqueTokens:4});
const exact=(v,keys)=>isRecord(v)&&sameStringSet(Object.keys(v),keys);
const locked=errors=>({valid:false,status:'BLOCKED/UNVERIFIED',thresholdMet:false,targetCertified:false,declaredThresholdMet:false,nextAction:'COLLECT_OR_REPAIR_EVIDENCE',errors});
export function evaluateSupremeThreshold(rows,profile="MAX") {
 if(!["MAX","OMEGA"].includes(profile))return locked(["Invalid review profile"]);
 const minimum=profile==="OMEGA"?100:LUMA_MINIMUM_DIMENSION;
 const requiredScore=profile==="OMEGA"?100000:LUMA_TARGET_POINTS;
 if(!Array.isArray(rows)||rows.length!==SUPREME_DIMENSIONS.length)return locked(['Exactly ten dimension reviews required']);
 const errors=[], dimensions=[];
 const seen=new Set(),observations=new Set();
 for(const row of rows){
  if(!exact(row,['id','score','observation','defects','evidenceIds'])||!Object.hasOwn(SUPREME_EVIDENCE_REQUIREMENTS,row.id)||seen.has(row.id)||!Number.isInteger(row.score)||row.score<0||row.score>100||!meaningful(row.observation)||!Array.isArray(row.defects)||row.defects.length>64||row.defects.some(d=>!exact(d,['severity','description'])||!['critical','major','minor'].includes(d.severity)||!meaningful(d.description))||!Array.isArray(row.evidenceIds)||!sameStringSet(row.evidenceIds,SUPREME_EVIDENCE_REQUIREMENTS[row.id])){
   errors.push('Invalid or missing dimension review: '+String(row?.id??'unknown'));continue;
  }
  seen.add(row.id);
  if(observations.has(row.observation.trim().toLowerCase()))errors.push("Repeated dimension review observation");
  observations.add(row.observation.trim().toLowerCase());
  const veto=row.defects.some(d=>profile==='OMEGA'||d.severity==='critical'||d.severity==='major');
  dimensions.push({id:row.id,score:row.score,minimum,deficit:Math.max(0,minimum-row.score),veto,requiresUpgrade:row.score<minimum||veto,defects:row.defects});
 }
 if(errors.length)return locked(errors);
 const deficits=dimensions.filter(d=>d.requiresUpgrade);
 const declaredScore=dimensions.reduce((sum,d)=>sum+d.score*100,0);
 const declaredThresholdMet=deficits.length===0&&declaredScore>=requiredScore;
 return {valid:true,status:'DECLARED_REVIEW_ONLY',declaredScore,verifiedScore:null,requiredScore,declaredThresholdMet,thresholdMet:false,targetCertified:false,dimensions,deficits,nextAction:declaredThresholdMet?'VERIFY_INDEPENDENT_EVIDENCE':'UPGRADE_REVIEW_TEST_EVALUATE_AGAIN',errors:[]};
}

export function supremeCycleStatement(report){
 return {type:'luma-supreme-cycle',report:Object.fromEntries(Object.entries(report).filter(([k])=>k!=='attestations'))};
}
const REPORT_KEYS=['schemaVersion','synthetic','policyPath','generatedAt','target','packetSha256','iteration','previousCycle','implementationOwnerId','nativeRunnerId','reviewerId','dimensions','artifacts','attestations'];
async function verifyDeliveryArtifact(root,a,target,packet,artifactMap,errors,production){
 try{
  const file=await readRegularFile(root,a.path,{maximumBytes:32*1024*1024});
  if(!file.bytes||file.sha256!==a.sha256){errors.push('Changed or empty delivery artifact: '+a.id);return;}
  if(['baseline-render','candidate-render'].includes(a.id)){
   if(isUniformImage(decodePng(file.buffer)))errors.push('Uniform or blank render: '+a.id);
  }
  if(a.id==='design-portfolio'){
   const portfolio=JSON.parse(file.buffer.toString('utf8'));
   const reviewed=evaluateInventionPortfolio(portfolio);
   if(!["MAX","OMEGA"].includes(portfolio.request?.profile)||(packet.request.profile==="OMEGA"&&portfolio.request?.profile!=="OMEGA")||!reviewed.readyForImplementation||reviewed.creativeQuality?.readyForPrototype!==true||sha256Canonical(portfolio.supremePacket)!==sha256Canonical(packet))errors.push('Final review requires exact eligible MAX portfolio');
   if(production){const gate=await verifyLumaPortfolio(portfolio,root);if(!gate.valid||!gate.readyForImplementation)errors.push('Final review requires current LUMA craft and structured evidence gate',...gate.errors);}
  }
  if(a.id==='engineering-profile'){
   const metrics=JSON.parse(file.buffer.toString('utf8'));
   const result=verifyPerformanceMetrics(metrics,target.device);
   if(!result.valid)errors.push(...result.errors);
   if(!Array.isArray(metrics.scenarios)||metrics.scenarios.length<3||!['primary-task','navigation','stress'].every(id=>metrics.scenarios.some(s=>s?.id===id)))errors.push('Performance profile requires primary-task, navigation and stress scenarios');
  }
  if(['comparative-study','originality-comparison','review-record','accessibility-runtime','motion-runtime','cross-screen'].includes(a.id)){
   const doc=JSON.parse(file.buffer.toString('utf8'));
   if(!isRecord(doc)||doc.candidateSha256!==target.repository.worktreeSha256)errors.push('Evidence must bind current candidate: '+a.id);
   else if(a.id==='comparative-study'){
    const study=analyzePairedStudy(doc);
    if(!study.valid||!study.improved||doc.baselineRenderSha256!==artifactMap['baseline-render']?.sha256||doc.candidateRenderSha256!==artifactMap['candidate-render']?.sha256)errors.push('Comparative study must show a nonregressing, meaningful paired advantage linked to both renders',...study.errors);
   }else if(a.id==='originality-comparison'){
    if(!Array.isArray(doc.references)||!sameStringSet(doc.references.map(r=>r?.sha256),(packet.comparisons??[]).map(r=>r.artifactSha256))||!doc.references.every(r=>meaningful(r.differentiator))||!meaningful(doc.transplantTest)||!meaningful(doc.falsifier))errors.push('Originality comparison must bind real reference artifacts and falsifiable mechanisms');
   }else if(a.id==='review-record'){
    const review=validatePixelCritique(doc);
    if(!review.valid||!review.allPassed||doc.candidateRenderSha256!==artifactMap['candidate-render']?.sha256||doc.baselineRenderSha256!==artifactMap['baseline-render']?.sha256)errors.push('Rendered critique must cite current baseline and candidate, distinct lens findings and visible regions',...review.errors);
   }else if(['accessibility-runtime','motion-runtime'].includes(a.id)){
    const observation=validateRuntimeObservations(doc,target.device.platform,a.id==='accessibility-runtime'?'accessibility':'motion');
    if(doc.deviceId!==target.device.id||doc.platform!==target.device.platform||!observation.valid)errors.push('Unbound or failing native observation: '+a.id,...observation.errors);
   }else if(a.id==='cross-screen'){
    const coherence=analyzeDesignDNA(doc);
    if(!coherence.valid)errors.push(...coherence.errors);
    else for(const screen of doc.screens){
     const source=await readRegularFile(root,screen.sourcePath,{maximumBytes:2*1024*1024});
     if(source.sha256!==screen.sourceSha256||Object.values(screen.tokens).some(token=>!source.buffer.toString('utf8').includes(String(token))))errors.push('Screen token evidence does not match source bytes: '+screen.id);
    }
   }
  }
  if(a.id==='native-build'||a.id==='native-tests'){
   const run=JSON.parse(file.buffer.toString('utf8'));
   const tool=target.device.platform==='android'?'gradle':'xcodebuild';
   if(!isRecord(run)||run.tool!==tool||run.platform!==target.device.platform||run.deviceId!==target.device.id||run.candidateSha256!==target.repository.worktreeSha256||run.exitCode!==0)errors.push('Unbound or failed native '+a.id);
   if(a.id==='native-tests'&&(!Number.isSafeInteger(run.passed)||run.passed<1||run.failed!==0||run.skipped!==0))errors.push('Native tests must include passing tests and zero failed/skipped tests');
  }
 }catch{errors.push('Unreadable or invalid delivery artifact: '+a.id);}
}
export async function verifySupremeCycle({packet,evidenceRoot,cyclePath},hostContext){
 const errors=[];
 let context, reportFile, policy;
 try{
  context=assertHostTrustContext(hostContext,['supreme-target','synthetic-test']);
  if(!context.expectedTarget||!['ios','ipados','android'].includes(context.expectedTarget.device.platform))return locked(['Physical native target binding required']);
  reportFile=await readRegularJson(evidenceRoot,cyclePath);
  if(!exact(reportFile.value,REPORT_KEYS))return locked(['Unexpected or missing cycle report fields']);
  policy=await loadAnchoredTrustPolicy(evidenceRoot,reportFile.value.policyPath,context);
 }catch(e){return locked([e instanceof Error?e.message:String(e)]);}
 const report=reportFile.value,target=context.expectedTarget;
 const threshold=evaluateSupremeThreshold(report.dimensions,packet?.request?.profile??"MAX");
 if(!threshold.valid)return threshold;
 if(report.schemaVersion!=='12.0'||report.synthetic!==(context.purpose==='synthetic-test'))errors.push('Invalid cycle schema or synthetic scope');
 validateFreshTimestamp(report.generatedAt,policy,context,'Cycle generatedAt',errors);
 const packetCheck=await verifySupremeArtifacts(packet,evidenceRoot);
 if(!packetCheck.valid)errors.push(...packetCheck.errors);
 if(!packetCheck.valid)return locked(errors);
 if(sha256Canonical(report.target)!==sha256Canonical(target)||target.subjectSha256!==packet.binding.targetScopeSha256||target.promptSha256!==sha256Canonical(packet.request)||report.packetSha256!==sha256Canonical(packet))errors.push('Cycle is not bound to the exact host target, request and MAX packet');
 if(!Number.isSafeInteger(report.iteration)||report.iteration<1||report.iteration>1000)errors.push('Invalid correction iteration');
 if(!hasText(report.implementationOwnerId,256)||!hasText(report.nativeRunnerId,256)||!hasText(report.reviewerId,256)||report.reviewerId!==packet.reviewerId||new Set([report.implementationOwnerId,report.nativeRunnerId,report.reviewerId,packet.authorId]).size<3||[report.implementationOwnerId,report.nativeRunnerId,packet.authorId].includes(report.reviewerId))errors.push('Independent proof reviewer and native runner identities required');
 if(report.iteration===1){
  if(report.previousCycle!==null)errors.push('First cycle must not cite previous cycle');
 }else if(!exact(report.previousCycle,['path','sha256'])||!isSha256(report.previousCycle.sha256))errors.push('Correction requires previous cycle hash');
 else{
  try{
   const prior=await readRegularJson(evidenceRoot,report.previousCycle.path);
   if(prior.sha256!==report.previousCycle.sha256||!exact(prior.value,REPORT_KEYS)||prior.value.iteration!==report.iteration-1||prior.value.target?.subjectSha256!==target.subjectSha256||prior.value.target?.repository?.worktreeSha256===target.repository.worktreeSha256||Date.parse(prior.value.generatedAt)>=Date.parse(report.generatedAt))errors.push('Previous cycle must be earlier, same scope and different candidate revision');
   else{
    const checked=verifyRoleAttestations({attestations:prior.value.attestations,requiredRoles:['implementation','native-runner','proof'],domain:'luma/supreme-cycle',statement:supremeCycleStatement(prior.value),policyRecord:policy,hostContext:context,requiredPrincipalByRole:{implementation:prior.value.implementationOwnerId,'native-runner':prior.value.nativeRunnerId,proof:prior.value.reviewerId},forbiddenPrincipalsByRole:{proof:[prior.value.implementationOwnerId,prior.value.nativeRunnerId,packet.authorId]}});
    if(!checked.valid)errors.push(...checked.errors);
   }
  }catch{errors.push('Previous cycle artifact unavailable');}
 }
 const artifacts=report.artifacts;
 if(!Array.isArray(artifacts)||!sameStringSet(artifacts.map(a=>a?.id),requiredKinds)||artifacts.some(a=>!exact(a,['id','path','sha256'])||!hasText(a.path,1024)||!isSha256(a.sha256))||new Set(artifacts.map(a=>a.path)).size!==artifacts.length||new Set(artifacts.map(a=>a.sha256)).size!==artifacts.length)errors.push('One distinct real artifact for every required evidence kind');
 else{
  const artifactMap=Object.fromEntries(artifacts.map(a=>[a.id,a]));
  for(const a of artifacts)await verifyDeliveryArtifact(evidenceRoot,a,target,packet,artifactMap,errors,context.purpose==="supreme-target");
 }
 const auth=verifyRoleAttestations({attestations:report.attestations,requiredRoles:['implementation','native-runner','proof'],domain:'luma/supreme-cycle',statement:supremeCycleStatement(report),policyRecord:policy,hostContext:context,requiredPrincipalByRole:{implementation:report.implementationOwnerId,'native-runner':report.nativeRunnerId,proof:report.reviewerId},forbiddenPrincipalsByRole:{proof:[report.implementationOwnerId,report.nativeRunnerId,packet.authorId]}});
 errors.push(...auth.errors);
 if(!Array.isArray(report.attestations)||report.attestations.some(a=>Date.parse(a?.signedAt)<Date.parse(report.generatedAt)))errors.push('Review signature predates the cycle');
 if(errors.length)return {...locked(errors),dimensions:threshold.dimensions,deficits:threshold.deficits};
 const authenticated=context.purpose==='supreme-target'&&!report.synthetic;
 const thresholdMet=authenticated&&threshold.declaredThresholdMet;
 return {...threshold,thresholdMet,verifiedScore:authenticated?threshold.declaredScore:null,targetCertified:false,independentReviewAuthenticated:authenticated,artifactHashesVerified:true,cycleSha256:reportFile.sha256,status:authenticated?(thresholdMet?'INDEPENDENT_THRESHOLD_MET':'INDEPENDENT_THRESHOLD_NOT_MET'):'SYNTHETIC_ONLY',nextAction:authenticated?(thresholdMet?'STOP_THRESHOLD_MET':'UPGRADE_REVIEW_TEST_EVALUATE_AGAIN'):'SYNTHETIC_NOT_PRODUCTION',proofBoundary:'Authenticates independent target-specific grades and actual artifacts; does not prove universal artistic superiority or replace inherited category certification.'};
}
