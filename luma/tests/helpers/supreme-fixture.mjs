import {createHash} from 'node:crypto';
import {supremeScopeDigest,supremeTargetDigest,supremePortfolioDigest} from '../../src/core/supreme-intelligence.mjs';
import {planInventionStrategy} from '../../src/core/invention-strategy.mjs';
import {inventionRequest,inventionConcept,inventionSelection} from './invention-fixture.mjs';
const request={target:'Pet care schedule',mode:'redesign',risk:'high',budgetMinutes:90};
export const digest=s=>createHash('sha256').update(s).digest('hex');
export const complete=()=>{const p={
 request,
 concepts:[
 {id:'concept-0',hypothesis:'Timeline reveals urgent appointments',falsifier:'Measure missed scheduled vaccinations',signature:{taskModel:'Chronological commitment queue',topology:'Linear temporal horizon',interaction:'Advance next scheduled task',recovery:'Restore canceled commitment'}},
 {id:'concept-1',hypothesis:'Caregiver map clarifies responsibility',falsifier:'Observe duplicate household completions',signature:{taskModel:'Household responsibility map',topology:'Grouped caregiver dossiers',interaction:'Inspect assigned duties',recovery:'Reassign disputed ownership'}},
 {id:'concept-2',hypothesis:'Pet passport surfaces medical prerequisites',falsifier:'Count overlooked clinical contraindications',signature:{taskModel:'Pet health history',topology:'Linked clinical records',interaction:'Open verification details',recovery:'Request veterinary confirmation'}},
 {id:'concept-3',hypothesis:'Contextual reminder minimizes interruptions',falsifier:'Compare ignored alert frequency',signature:{taskModel:'Adaptive reminder triage',topology:'Priority based action inbox',interaction:'Snooze contextual alert',recovery:'Reschedule notification timing'}}
 ],
 rounds:[{number:1,conceptIds:['concept-0','concept-1'],discovery:'Discover actual care friction',challenge:'Challenge the task model'},{number:2,conceptIds:['concept-2','concept-3'],discovery:'Discover recovery opportunity',challenge:'Challenge the alternatives'}],
 selectedId:'concept-0',rejections:[{id:'concept-1',reason:'Role selection delays urgent actions'},{id:'concept-2',reason:'Clinical records require unavailable verification'},{id:'concept-3',reason:'Contextual notifications lack offline recovery'}],
 findings:['invention','art','human-experience','native-engineering','correction','independent-proof'].map((division,i)=>({division,status:'pass',observation:['Temporal structure exposes urgency','Optical contrast distinguishes ownership','Undo provides accessible recovery','Native identity avoids reload churn','Correction resolves clipping defect','Independent proof remains pending'][i],artifactSha256:digest('finding-'+i),artifactPath:'finding-'+i+'.txt'})),
 comparisons:[{reference:'Reference one',artifactSha256:digest('comparison-one'),artifactPath:'comparison-one.txt',differentiator:'Distinct navigation approach'},{reference:'Reference two',artifactSha256:digest('comparison-two'),artifactPath:'comparison-two.txt',differentiator:'Distinct recovery approach'}],
 authorId:'author-one',reviewerId:'reviewer-two',openDefects:[],sourceSnapshot:[{evidenceId:'care-source',artifactPath:'source.txt',artifactSha256:digest('source')}],binding:{}
};p.binding.scopeSha256=supremeScopeDigest(p);p.binding.targetScopeSha256=supremeTargetDigest(p);return p;};

export function completeMaxPortfolio(){
 const packet=complete();
 const request=inventionRequest({...packet.request,profile:'MAX'});
 const concepts=packet.concepts.map((c,i)=>{
  const base=inventionConcept(c.id,i%2);
  Object.assign(base.structuralSignature,{informationTopology:c.signature.topology,navigationFocusModel:c.signature.taskModel,signatureInteraction:c.signature.interaction,stateRecoveryModel:c.signature.recovery});
  base.invention.hypothesis=c.hypothesis;base.invention.falsificationTest=c.falsifier;
  return base;
 });
 const selection=inventionSelection(concepts);
 selection.creativeAuthorId=packet.authorId;selection.assessmentReviewerId=packet.reviewerId;
 selection.rejectedConcepts=packet.rejections.map(r=>({conceptId:r.id,rationale:r.reason}));
 const explorationLog=packet.rounds.map(r=>({round:r.number,conceptIds:r.conceptIds,marginalValue:r.number===1?'high':'low',unresolvedQuestions:[],rationale:r.number===1?'Distinct task mechanisms require comparative observation before selection.':'Further variants do not resolve any additional task uncertainty.'}));
 const journeys=concepts.map((c,i)=>{
  const roles=['entry',...Array.from({length:i},()=> 'context'),'task','action','recovery','completion'];
  const nodes=roles.map((role,j)=>({id:'node-'+j,role,evidenceIds:['care-source']}));
  const action=nodes.find(n=>n.role==='action').id,recovery=nodes.find(n=>n.role==='recovery').id,completion=nodes.find(n=>n.role==='completion').id;
  const normal=nodes.filter(n=>!['recovery','completion'].includes(n.role));
  return {conceptId:c.id,nodes,edges:[...normal.slice(1).map((n,j)=>({from:normal[j].id,to:n.id,type:'progress'})),{from:action,to:recovery,type:'failure'},{from:recovery,to:action,type:'retry'},{from:action,to:completion,type:'success'}]};
 });
 const qualityPacket={conceptId:selection.selectedConceptId,evidenceIds:['care-source'],journeys,lensFindings:Object.fromEntries(planInventionStrategy(request).strategy.creativeLenses.map(l=>[l,{status:'pass',observation:'Synthetic comparative finding for '+l+' with distinct task evidence',evidenceIds:['care-source']}])),composition:{viewport:{width:390,height:844},controls:[{id:'primary',role:'primary',x:20,y:700,width:350,height:48}],textPairs:[{id:'label',foreground:'#FFFFFF',background:'#164D3A',large:false}]}};
 const portfolio={request,concepts,selection,explorationLog,qualityPacket,supremePacket:packet};
 packet.binding.portfolioSha256=supremePortfolioDigest(portfolio);
 const synthesis={baseConceptId:packet.selectedId,contributions:[{conceptId:packet.selectedId,mechanismId:packet.selectedId+'-handoff',compatibilityRationale:'Preserve the selected task model and its actual single source owner.'}],coherenceReview:{reviewerId:packet.reviewerId,status:'pass',observation:'The existing store and route remain the sole owners of task behavior.'}};
 return {portfolio,synthesis};
}
