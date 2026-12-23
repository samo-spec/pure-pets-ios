import test from 'node:test';
import assert from 'node:assert/strict';
import {inventionRequest} from './helpers/invention-fixture.mjs';
import {planLumaMission} from '../src/core/luma.mjs';
import {planSupreme,supremeRequest,assessSupreme} from '../src/core/supreme-intelligence.mjs';
import {evaluateSupremeThreshold,SUPREME_EVIDENCE_REQUIREMENTS} from '../src/core/supreme-cycle.mjs';
import {complete} from './helpers/supreme-fixture.mjs';

const request=()=>inventionRequest({target:'Pet care schedule',platform:'android',profile:'OMEGA',kind:'invent',mode:'redesign',risk:'high',budgetMinutes:180});
const reviews=score=>Object.entries(SUPREME_EVIDENCE_REQUIREMENTS).map(([id,evidenceIds])=>({id,score,observation:'Independent observation concerning '+id+' and native task execution.',defects:[],evidenceIds}));
test('OMEGA is an explicit supported profile with deeper bounded exploration',()=>{
 const plan=planLumaMission(request());
 assert.equal(plan.valid,true,JSON.stringify(plan.errors));
 assert.equal(plan.mode,'OMEGA');
 assert.equal(plan.strategy.supremeRequired,true);
 assert.ok(plan.strategy.minimumConcepts>=6);
 assert.ok(plan.strategy.minimumRounds>=3);
 assert.equal(plan.qualityTarget.points,100000);
 assert.equal(plan.targetCertified,false);
});
test('OMEGA budget shortage blocks rather than downgrades',()=>{
 assert.equal(planLumaMission({...request(),budgetMinutes:20}).valid,false);
});
test('OMEGA is preserved in scope and rejects a MAX-only portfolio',()=>{
 const scope=supremeRequest(request());
 assert.equal(scope.profile,'OMEGA');
 const packet=complete();
 packet.request={...packet.request,profile:'OMEGA'};
 assert.equal(assessSupreme(packet).valid,false);
});
test('OMEGA needs a perfect independent dimension threshold, not 97',()=>{
 const r=evaluateSupremeThreshold(reviews(97),'OMEGA');
 assert.equal(r.requiredScore,100000);
 assert.equal(r.declaredThresholdMet,false);
 assert.equal(r.verifiedScore,null);
});
test('perfect declared scores never self-certify',()=>{
 const r=evaluateSupremeThreshold(reviews(100),'OMEGA');
 assert.equal(r.declaredThresholdMet,true);
 assert.equal(r.thresholdMet,false);
 assert.equal(r.targetCertified,false);
});
test('even a minor open defect vetoes OMEGA',()=>{
 const rows=reviews(100);
 rows[0].defects=[{severity:'minor',description:'An observed focus recovery defect remains unresolved.'}];
 assert.equal(evaluateSupremeThreshold(rows,'OMEGA').declaredThresholdMet,false);
});
test('OMEGA planning exposes ten dimensions at 100 without claiming autonomy',()=>{
 const r=planSupreme(supremeRequest(request()));
 assert.equal(r.valid,true);
 assert.ok(r.dimensions.every(d=>d.minimumTarget===100));
 assert.equal(r.automaticModelCall,false);
});
