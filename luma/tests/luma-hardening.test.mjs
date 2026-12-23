import {craftFixture} from './helpers/luma-craft-fixture.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
import {planInventionStrategy} from '../src/core/invention-strategy.mjs';
import {evaluateCreativeQuality} from '../src/core/creative-quality.mjs';
import {analyzePairedStudy,validateRuntimeObservations,runtimeObservationIds} from '../src/core/supreme-observations.mjs';
import {inventionRequest} from './helpers/invention-fixture.mjs';
import {completeMaxPortfolio} from './helpers/supreme-fixture.mjs';
import {inventionPortfolio,inventionSynthesis} from './helpers/invention-fixture.mjs';
import {createHash} from 'node:crypto';
import {mkdtemp,writeFile,rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import path from 'node:path';
import {createToolRegistry} from '../src/mcp/tool-registry.mjs';
test('LUMA mission rejects missing platform and defaults material work to OMEGA',async()=>{
 const {planLumaMission}=await import('../src/core/luma.mjs');
 const r=inventionRequest({platform:'ios',budgetMinutes:90});
 assert.equal(planLumaMission(r).strategy.supremeRequired,true);
 assert.equal(planLumaMission(r).mode,"OMEGA");
 delete r.platform;assert.equal(planLumaMission(r).valid,false);
});
test('LUMA gate rejects tiny type falsely declared large',()=>{
 const {portfolio:p}=completeMaxPortfolio();p.request.platform='ios';
 p.qualityPacket.composition.textPairs=[{id:'tiny',foreground:'#777777',background:'#FFFFFF',large:true}];
 assert.equal(evaluateCreativeQuality(p.qualityPacket,p.request,planInventionStrategy(p.request).strategy,p.selection.selectedConceptId,p.concepts).readyForPrototype,false);
});
test('LUMA rejects contradictory pass observations',()=>{
 const checks=runtimeObservationIds('android','accessibility').map(id=>({id,passed:true,observation:'The '+id+' check failed and the user cannot complete the required task.'}));
 assert.equal(validateRuntimeObservations({checks},'android','accessibility').valid,false);
});
test('LUMA rejects catastrophic individual regression despite median benefit',()=>{
 const trials=Array.from({length:5},(_,i)=>({taskId:'checkout',participantId:'p'+i,order:i%2?'candidate-first':'baseline-first',baseline:{completed:true,durationMs:1000,errors:0},candidate:{completed:true,durationMs:i===4?60000:800,errors:0}}));
 assert.equal(analyzePairedStudy({taskIds:['checkout'],trials}).valid,false);
});
test('LUMA rejects padded duplicate journeys and requires structured review',async()=>{
 const {checkLumaPortfolio}=await import('../src/core/luma.mjs');
 const {portfolio:p}=completeMaxPortfolio();p.request.platform='ios';
 assert.equal(checkLumaPortfolio(p).valid,false);
});
const digest=v=>createHash('sha256').update(v).digest('hex');
test('LUMA accepts distinct behavioral topology with bound real JSON and source, rejects tampering',async()=>{
 const {verifyLumaPortfolio}=await import('../src/core/luma.mjs');
 const p=inventionPortfolio();p.request.profile='STANDARD';p.request.platform='ios';
 p.lumaCraft=JSON.parse(JSON.stringify(craftFixture('ios')).replaceAll('sales-source','care-source'));
 const roles=['entry','task','action','recovery','completion'];
 const make=(c,i)=>({conceptId:c.id,nodes:roles.map(role=>({id:role,role,evidenceIds:['care-source']})),edges:[{from:'entry',to:'task',type:'progress'},{from:'task',to:'action',type:'progress'},{from:'action',to:'recovery',type:'failure'},{from:'recovery',to:'action',type:'retry'},{from:'action',to:'completion',type:'success'},...(i?[{from:'task',to:'entry',type:'back'}]:[])]});
 p.qualityPacket={conceptId:p.selection.selectedConceptId,evidenceIds:['care-source'],journeys:p.concepts.map(make),lensFindings:Object.fromEntries(planInventionStrategy(p.request).strategy.creativeLenses.map(l=>[l,{status:'pass',observation:'Specific native task observation about '+l+' and its relationship to the primary action',evidenceIds:['care-source']}])),composition:{viewport:{width:390,height:844},controls:[{id:'primary',role:'primary',x:20,y:700,width:350,height:48}],textPairs:[{id:'label',foreground:'#FFFFFF',background:'#164D3A',large:false}]}};
 const record={kind:'mechanism-comparison',conceptIds:p.concepts.map(c=>c.id),sameMechanism:false,taskDifference:'Second task flow permits returning to context before committing a task.',falsifier:'Compare the actual number of recoverable premature task commitments.'};
 const json=JSON.stringify(record),source='Synthetic test source content, never actual device evidence.';
 p.lumaComparisons=[{...record,artifactPath:'pair.json',artifactSha256:digest(json)}];p.lumaSourceSnapshot=[{evidenceId:'care-source',artifactPath:'source.txt',artifactSha256:digest(source)}];
 const dir=await mkdtemp(path.join(tmpdir(),'luma-'));
 try{
 await writeFile(path.join(dir,'pair.json'),json);await writeFile(path.join(dir,'source.txt'),source);
 const result=await verifyLumaPortfolio(p,dir);assert.equal(result.valid,true,JSON.stringify(result.errors));assert.equal(result.targetCertified,false);assert.equal(result.implementationAuthorized,false);
 const plan=await createToolRegistry().call('plan_invention_implementation',{portfolio:p,synthesis:inventionSynthesis(),evidenceRoot:dir});assert.equal(plan.executionPolicy.directImplementation,true,JSON.stringify(plan.errors));
 await writeFile(path.join(dir,'pair.json'),'placeholder');
 assert.equal((await verifyLumaPortfolio(p,dir)).valid,false);
 const blocked=await createToolRegistry().call('plan_invention_implementation',{portfolio:p,synthesis:inventionSynthesis(),evidenceRoot:dir});assert.equal(blocked.executionPolicy.directImplementation,false);
 }finally{await rm(dir,{recursive:true,force:true});}
});
