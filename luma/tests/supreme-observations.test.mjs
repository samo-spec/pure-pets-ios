import test from 'node:test';
import assert from 'node:assert/strict';
import { analyzePairedStudy, validateRuntimeObservations, analyzeDesignDNA, validatePixelCritique } from '../src/core/supreme-observations.mjs';
const study=()=>({taskIds:['checkout'],trials:Array.from({length:6},(_,i)=>({taskId:'checkout',participantId:'person-'+i,order:i%2?'candidate-first':'baseline-first',baseline:{completed:true,durationMs:10000,errors:1},candidate:{completed:true,durationMs:7000,errors:0}}))});
test('paired counterbalanced study measures improvement instead of counting arbitrary reviews',()=>{const r=analyzePairedStudy(study());assert.equal(r.valid,true);assert.equal(r.improved,true);assert.equal(r.tasks[0].candidateMedianMs,7000);assert.equal(r.tasks[0].baselineMedianMs,10000);assert.equal(r.causalSuperiorityVerified,false)});
test('a candidate that loses completions cannot pass with a faster successful subset',()=>{const p=study();p.trials[0].candidate.completed=false;p.trials[0].candidate.durationMs=500;assert.equal(analyzePairedStudy(p).valid,false)});
test('unbalanced or duplicated participants cannot claim comparative improvement',()=>{const p=study();p.trials.forEach(t=>t.order='baseline-first');assert.equal(analyzePairedStudy(p).valid,false);p.trials[1].participantId=p.trials[0].participantId;assert.equal(analyzePairedStudy(p).valid,false)});
test('insufficient or unchanged trial evidence cannot pass the material advantage gate',()=>{const p=study();p.trials=p.trials.slice(0,4);assert.equal(analyzePairedStudy(p).valid,false);const q=study();q.trials.forEach(t=>t.candidate={...t.baseline});assert.equal(analyzePairedStudy(q).improved,false)});
test('runtime checks require actual platform-specific accessibility and motion scenarios',()=>{assert.equal(validateRuntimeObservations({checks:[]},'android','accessibility').valid,false);assert.equal(validateRuntimeObservations({checks:[]},'ios','motion').valid,false)});
const dna=()=>({roles:{surface:'PP.surface',primaryAction:'PP.action'},screens:[{id:'target',sourcePath:'target.swift',sourceSha256:'a'.repeat(64),tokens:{surface:'PP.surface',primaryAction:'PP.action'}},{id:'neighbor',sourcePath:'neighbor.swift',sourceSha256:'b'.repeat(64),tokens:{surface:'PP.surface',primaryAction:'PP.action'}}]});
test('design DNA rejects token drift, missing neighbors and recycled source evidence',()=>{const p=dna();assert.equal(analyzeDesignDNA(p).valid,true);p.screens[1].tokens.surface='PP.random';assert.equal(analyzeDesignDNA(p).valid,false);p.screens[1].tokens.surface='PP.surface';p.screens[1].sourceSha256=p.screens[0].sourceSha256;assert.equal(analyzeDesignDNA(p).valid,false)});
test('a generic pixel review without bound regions is insufficient',()=>{assert.equal(validatePixelCritique({findings:[]}).valid,false)});
test('positive runtime observations still do not prove execution',()=>{
 const ids=['talkback','font-scale','rtl-ltr','mixed-script','keyboard-focus','contrast-targets','non-color','reduce-motion'];
 const report={checks:ids.map(id=>({id,passed:true,observation:'Synthetic distinct runtime observation for '+id}))};
 const r=validateRuntimeObservations(report,'android','accessibility');assert.equal(r.valid,true);assert.equal(r.nativeExecutionVerified,false);
 report.checks[0].id='voiceover';assert.equal(validateRuntimeObservations(report,'android','accessibility').valid,false);
});
