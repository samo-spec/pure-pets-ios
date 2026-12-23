import test from 'node:test';
import assert from 'node:assert/strict';
import { analyzeExperiencePath } from '../src/core/experience-lab.mjs';
import { analyzeParadigmGenome } from '../src/core/paradigm-genome.mjs';
import { prepareBlindArena, evaluateBlindArena } from '../src/core/blind-arena.mjs';
import { reviewLivingArtDirection } from '../src/core/art-studio.mjs';
import { planPurposefulDelight } from '../src/core/delight-intelligence.mjs';
import { createToolRegistry } from '../src/mcp/tool-registry.mjs';

const SHA='a'.repeat(64);
const journey = () => ({ id:'order-flow', goal:'Finish pet food checkout with accurate address and clear recovery', steps:[
 {id:'browse',title:'Choose food',primaryActionVisible:true,accessible:true,recovery:'not-needed',nextId:'checkout'},
 {id:'checkout',title:'Confirm order',primaryActionVisible:true,accessible:true,recovery:'available',nextId:null}
]});
const genome = () => ({ domain:'Household pet care', concepts:[
 {id:'timeline',signature:{informationTopology:'temporal strip',dominantRegion:'due task',navigationFocusModel:'next due',disclosureStrategy:'progressive',signatureInteraction:'complete task',motionModel:'causal',stateRecoveryModel:'undo',adaptationModel:'stack'},mechanisms:['time-anchored task ownership']},
 {id:'map',signature:{informationTopology:'responsibility map',dominantRegion:'household roles',navigationFocusModel:'role selection',disclosureStrategy:'contextual',signatureInteraction:'handoff',motionModel:'spatial continuity',stateRecoveryModel:'history restore',adaptationModel:'two-panel'},mechanisms:['role-anchored task handoff']}
]});
const trial = (blindId, n, completed=true) => ({blindId,participantId:`user${n}`,completed,durationSeconds:30+n,errors:completed?0:1});
const review = (blindId) => ({blindId,reviewerId:'external-panel-1',preferred:true,rationale:'Clear affordances and memorable product-specific hierarchy'});

test('experience lab produces honest static findings and requires observed trials',()=>{
 const r=analyzeExperiencePath({journey:journey()});assert.equal(r.valid,true);assert.equal(r.targetCertified,false);assert.equal(r.status,'NEEDS_USER_OBSERVATIONS');assert.equal(r.observedCompletionRate,null);
});
test('experience lab detects missing recovery, invisible primary action, and duplicate ids',()=>{
 const j=journey();j.steps[1].recovery='missing';j.steps[0].primaryActionVisible=false;
 const r=analyzeExperiencePath({journey:j});assert(r.hazards.some(x=>x.kind==='recovery-gap'));assert(r.hazards.some(x=>x.kind==='hidden-primary-action'));
 j.steps.push({...j.steps[0]});assert.equal(analyzeExperiencePath({journey:j}).valid,false);
});
test('experience lab records actual supplied trials but does not certify provenance',()=>{
 const j=journey();j.observations=Array.from({length:6},(_,i)=>({participantId:`p${i}`,completed:i<5,durationSeconds:25+i,errors:i===5?1:0}));
 const r=analyzeExperiencePath({journey:j});assert.equal(r.sampleSize,6);assert.equal(r.observedCompletionRate,5/6);assert.equal(r.targetCertified,false);assert.equal(r.observationProvenanceVerified,false);
});
test('experience lab refuses unresolved navigation edges',()=>{
 const j=journey();j.steps[1].nextId='ghost';assert.equal(analyzeExperiencePath({journey:j}).valid,false);
});
test('genome detects near-duplicate topology regardless of cosmetic variation',()=>{
 const g=genome();g.concepts[1].signature={...g.concepts[0].signature};g.concepts[1].mechanisms=['time-anchored task ownership'];
 const r=analyzeParadigmGenome({genome:g});assert.equal(r.valid,true);assert.equal(r.pairs[0].distinct,false);assert.equal(r.pairs[0].reason,'STRUCTURAL_DUPLICATE');
});
test('genome recognizes genuinely divergent mechanisms but never claims global novelty',()=>{
 const r=analyzeParadigmGenome({genome:genome()});assert.equal(r.valid,true);assert.equal(r.pairs[0].distinct,true);assert.equal(r.marketNoveltyVerified,false);
});
test('genome rejects missing structural fields and repeated concept identities',()=>{
 const g=genome();delete g.concepts[0].signature.motionModel;assert.equal(analyzeParadigmGenome({genome:g}).valid,false);
});
test('blind arena produces deterministic anonymous packet and separate owner key',()=>{
 const brief={id:'checkout-brief',seed:'fixed-private-seed',candidates:[{id:'model-x',authorId:'engineer-alpha',artifactSha256:SHA},{id:'model-y',authorId:'engineer-beta',artifactSha256:'b'.repeat(64)}]};
 const x=prepareBlindArena({brief});const y=prepareBlindArena({brief});assert.deepEqual(x,y);assert.equal(x.valid,true);assert.equal(x.reviewPacket.candidates.length,2);assert(!JSON.stringify(x.reviewPacket).includes('engineer-alpha'));assert.equal(x.blindnessVerified,false);
});
test('blind arena rejects duplicate artifacts and identical candidates',()=>{
 const brief={id:'b',seed:'fixed-private-seed',candidates:[{id:'x',authorId:'a',artifactSha256:SHA},{id:'y',authorId:'b',artifactSha256:SHA}]};
 assert.equal(prepareBlindArena({brief}).valid,false);
});
test('blind arena aggregate does not turn ratings into artistic certification',()=>{
 const arena={briefId:'checkout',blindIds:['A','B'],trials:[...Array.from({length:6},(_,i)=>trial('A',i)),...Array.from({length:6},(_,i)=>trial('B',i+6,i<3))],critiques:[review('A'),review('B')]};
 const r=evaluateBlindArena({arena});assert.equal(r.valid,true);assert.equal(r.candidates.A.completionRate,1);assert.equal(r.candidates.B.completionRate,.5);assert.equal(r.targetCertified,false);assert.equal(r.reviewProvenanceVerified,false);
});
test('blind arena reports insufficient data rather than granting winner',()=>{
 const arena={briefId:'checkout',blindIds:['A','B'],trials:[trial('A',0),trial('B',1)],critiques:[]};
 const r=evaluateBlindArena({arena});assert.equal(r.valid,true);assert.equal(r.status,'INSUFFICIENT_EVIDENCE');assert.equal(r.comparativeWinner,null);
});
test('blind arena rejects participant duplicates and unblinded authored identities',()=>{
 const arena={briefId:'checkout',blindIds:['A','B'],trials:[trial('A',0),trial('A',0)],critiques:[]};
 assert.equal(evaluateBlindArena({arena}).valid,false);
 arena.trials=[{...trial('A',0),model:'GPT-A'}];assert.equal(evaluateBlindArena({arena}).valid,false);
});
test('living studio identifies missing theme/state/locale without pretending to see pixels',()=>{
 const trace={screenId:'cart',requiredStates:['ready','error'],requiredLocales:['ar','en'],requiredThemes:['light','dark'],captures:[{id:'r',state:'ready',locale:'ar',theme:'light',sha256:SHA}],mappings:[{elementId:'buy',ownerFile:'src/cart.swift',tokenSource:'design/colors.json',captureId:'r',sourceSha256:SHA,region:[0.1,0.1,0.5,0.3]}]};
 const r=reviewLivingArtDirection({trace});assert.equal(r.valid,true);assert(r.gaps.length>=3);assert.equal(r.pixelInspectionVerified,false);
});
test('living studio rejects fake regions and dangling capture references',()=>{
 const trace={screenId:'cart',requiredStates:['ready'],requiredLocales:['ar'],requiredThemes:['light'],captures:[{id:'r',state:'ready',locale:'ar',theme:'light',sha256:SHA}],mappings:[{elementId:'buy',ownerFile:'src/cart.swift',tokenSource:'design/colors.json',captureId:'fake',sourceSha256:SHA,region:[1,1,.5,.5]}]};
 assert.equal(reviewLivingArtDirection({trace}).valid,false);
});
test('delight plan refuses hidden motion without accessible equivalent',()=>{
 const interaction={id:'handoff',userOutcome:'Understand task ownership change',trigger:'tap',frequency:'frequent',motion:'spatial move',causalBenefit:'Shows who owns the task',reducedMotionEquivalent:'',nonMotionFeedback:'',interruptible:false,accessibleAlternative:''};
 const r=planPurposefulDelight({interaction});assert.equal(r.valid,true);assert.equal(r.decision,'REVISE_OR_REMOVE');assert(r.hazards.length>=3);assert.equal(r.targetCertified,false);
});
test('delight plan supports meaningful motion while preserving unknown usability',()=>{
 const interaction={id:'handoff',userOutcome:'Understand ownership',trigger:'tap',frequency:'occasional',motion:'spatial change',causalBenefit:'Connects past and new owner',reducedMotionEquivalent:'instant owner replacement',nonMotionFeedback:'Owner name and status announced',interruptible:true,accessibleAlternative:'VoiceOver action: change owner'};
 const r=planPurposefulDelight({interaction});assert.equal(r.valid,true);assert.equal(r.decision,'CANDIDATE_FOR_USER_TEST');assert.equal(r.usabilityVerified,false);
});
test('all six V8 tools are read-only and reachable through actual registry',async()=>{
 const registry=createToolRegistry();const names=['analyze_experience_path','analyze_paradigm_genome','prepare_blind_arena','evaluate_blind_arena','review_living_art_direction','plan_purposeful_delight'];
 for(const name of names){const definition=registry.definitions.find(d=>d.name===name);assert(definition,`missing ${name}`);assert.equal(definition.annotations.readOnlyHint,true);}
 assert.equal((await registry.call('analyze_experience_path',{journey:journey()})).valid,true);
});
test('experience lab detects a circular task journey rather than assuming a finish',()=>{
 const j=journey();j.steps[1].nextId='browse';
 const r=analyzeExperiencePath({journey:j});assert.equal(r.valid,true);assert(r.hazards.some(h=>h.kind==='cyclic-journey'));
});
test('experience lab detects disconnected task steps',()=>{
 const j=journey();j.steps.push({id:'orphan',title:'Unreachable support action',primaryActionVisible:true,accessible:true,recovery:'available',nextId:null});
 const r=analyzeExperiencePath({journey:j});assert(r.hazards.some(h=>h.kind==='unreachable-step'&&h.stepId==='orphan'));
});
test('studio requires every state-locale-theme combination rather than one capture per label',()=>{
 const trace={screenId:'cart',requiredStates:['ready','error'],requiredLocales:['ar','en'],requiredThemes:['light','dark'],
 captures:[{id:'r',state:'ready',locale:'ar',theme:'light',sha256:SHA},{id:'e',state:'error',locale:'en',theme:'dark',sha256:'b'.repeat(64)}],
 mappings:[{elementId:'buy',ownerFile:'src/cart.swift',tokenSource:'design/colors.json',captureId:'r',sourceSha256:SHA,region:[.1,.1,.3,.4]},
 {elementId:'retry',ownerFile:'src/cart.swift',tokenSource:'design/colors.json',captureId:'e',sourceSha256:SHA,region:[.1,.1,.3,.4]}]};
 const r=reviewLivingArtDirection({trace});assert.equal(r.valid,true);assert(r.gaps.some(g=>g.kind==='missing-coverage-cell'));
});
test('blind arena prevents claiming a winner from badly unbalanced samples',()=>{
 const a={briefId:'checkout',blindIds:['A','B'],trials:[...Array.from({length:25},(_,i)=>({blindId:'A',participantId:`a${i}`,completed:true,durationSeconds:15,errors:0})),...Array.from({length:5},(_,i)=>({blindId:'B',participantId:`b${i}`,completed:false,durationSeconds:20,errors:1}))],critiques:[]};
 const r=evaluateBlindArena({arena:a});assert.equal(r.valid,true);assert.equal(r.status,'INCOMPARABLE_SAMPLE_SIZES');assert.equal(r.comparativeWinner,null);
});
