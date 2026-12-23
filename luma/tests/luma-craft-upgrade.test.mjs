import test from 'node:test';
import assert from 'node:assert/strict';
import {craftFixture,craftRequest} from './helpers/luma-craft-fixture.mjs';
import {evaluateSupremeThreshold,SUPREME_EVIDENCE_REQUIREMENTS} from '../src/core/supreme-cycle.mjs';
import {SUPREME_DIMENSIONS} from '../src/core/supreme-intelligence.mjs';
import {planLumaMission} from '../src/core/luma.mjs';
import {inventionRequest} from './helpers/invention-fixture.mjs';
const evaluate=async(p,platform='android')=>(await import('../src/core/luma-craft.mjs')).evaluateLumaCraft(p,craftRequest(platform));
const reviewRows=score=>SUPREME_DIMENSIONS.map(({id,obligation})=>({id,score,observation:'Independent fixture observation about '+obligation,defects:[],evidenceIds:SUPREME_EVIDENCE_REQUIREMENTS[id]}));
test('97 is enforced on each dimension and overall points are exposed as declared only',()=>{
 const low=evaluateSupremeThreshold(reviewRows(96));assert.equal(low.declaredThresholdMet,false);
 const high=evaluateSupremeThreshold(reviewRows(97));assert.equal(high.declaredThresholdMet,true);assert.equal(high.declaredScore,97000);assert.equal(high.verifiedScore,null);
});
test('material redesign cannot be disguised as a STANDARD repair',()=>{
 assert.equal(planLumaMission(inventionRequest({platform:'android',profile:'STANDARD',mode:'redesign',kind:'repair'})).valid,false);
});
for(const platform of ['android','ios','ipados']){
 test(platform+' accepts coherent declared layout but never certifies it',async()=>{
  const r=await evaluate(craftFixture(platform),platform);assert.equal(r.valid,true,JSON.stringify(r.errors));assert.equal(r.targetCertified,false);assert.equal(r.renderedQualityVerified,false);
 });
 test(platform+' rejects duplicate semantic controls',async()=>{
  const p=craftFixture(platform);p.variants[0].controls.push({id:'date2',actionId:'date',x:180,y:150,width:100,height:48});
  const r=await evaluate(p,platform);assert.equal(r.valid,false);assert.ok(r.errors.some(e=>e.includes('Duplicate action')));
 });
 test(platform+' rejects missing original action',async()=>{
  const p=craftFixture(platform);p.variants[0].controls.pop();
  const r=await evaluate(p,platform);assert.equal(r.valid,false);assert.ok(r.errors.some(e=>e.includes('Missing action')));
 });
 test(platform+' rejects undersized touch target',async()=>{
  const p=craftFixture(platform);p.variants[0].controls[1].height=38;
  assert.equal((await evaluate(p,platform)).valid,false);
 });
}
const attacks=[
 ['missing theme/RTL/font-scale variant',p=>p.variants.pop()],
 ['duplicate variant',p=>p.variants[1]=structuredClone(p.variants[0])],
 ['filter chrome consumes ledger',p=>p.variants[0].content={x:16,y:640,width:328,height:60}],
 ['semantic alias for duplicate action',p=>p.actions.push({...p.actions[1],id:'date-copy'})],
 ['invented data binding',p=>p.variants[0].data[0].sourceEvidenceIds=['made-up']],
 ['overlap',p=>p.variants[0].controls[2]={...p.variants[0].controls[2],x:20,y:160}],
 ['control outside safe area',p=>p.variants[0].controls[2].y=0],
 ['low contrast',p=>p.variants[0].text[0].foreground=p.variants[0].text[0].background],
 ['cramped line height',p=>p.variants[0].text[0].lineHeight=12],
 ['non-finite geometry',p=>p.variants[0].content.width=NaN],
 ['unbound signature',p=>p.signature.sourceEvidenceIds=[]],
 ['placeholder signature',p=>p.signature.mechanism='nice'],
 ['unbound action',p=>p.actions[0].sourceEvidenceIds=[]],
 ['unknown action',p=>p.variants[0].controls[0].actionId='fake'],
 ['primary hidden',p=>p.variants[0].controls[0].menuId='date'],
 ['non-array variants',p=>p.variants=null]
];
for(const [name,mutate] of attacks)test('craft rejects '+name,async()=>{const p=craftFixture();mutate(p);assert.equal((await evaluate(p)).valid,false);});
test('malformed input fails closed rather than throwing',async()=>{assert.equal((await evaluate(null)).valid,false);});
test('ledger requires optical row samples rather than a generic card claim',async()=>{
 const p=craftFixture();delete p.variants[0].ledgerRows;
 assert.equal((await evaluate(p)).valid,false);
});
test('ledger detects misaligned amounts between comparable rows',async()=>{
 const p=craftFixture();p.variants[0].ledgerRows[1].amount.x+=10;
 assert.equal((await evaluate(p)).valid,false);
});
test('ledger detects amount and identity overlap',async()=>{
 const p=craftFixture();p.variants[0].ledgerRows[0].amount.width=250;
 assert.equal((await evaluate(p)).valid,false);
});
test('ledger requires stable LTR amount direction in RTL context',async()=>{
 const p=craftFixture();p.variants[0].ledgerRows[0].amount.direction='rtl';
 assert.equal((await evaluate(p)).valid,false);
});
test('ledger detects mismatched inline optical baselines',async()=>{
 const p=craftFixture();p.variants[0].ledgerRows[0].amount.baseline+=8;
 assert.equal((await evaluate(p)).valid,false);
});
test('ledger permits compact stacked large-text layout',async()=>{
 const p=craftFixture();
 assert.equal((await evaluate(p)).valid,true);
});
