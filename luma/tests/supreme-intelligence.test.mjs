import test from 'node:test';
import assert from 'node:assert/strict';
import { planSupreme, assessSupreme, supremeScopeDigest, supremeTargetDigest, verifySupremeArtifacts } from '../src/core/supreme-intelligence.mjs';
import { complete } from './helpers/supreme-fixture.mjs';
import { mkdtemp, writeFile, rm, symlink } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';

const request = {target:'Pet care schedule',mode:'redesign',risk:'high',budgetMinutes:90};
test('MAX design requires six independent lenses and multiple rounds',()=>{
 const p=planSupreme(request); assert.equal(p.valid,true); assert.equal(p.divisions.length,6); assert.ok(p.minimumConcepts>=4); assert.ok(p.minimumRounds>=2);
});
test('repair stays narrow',()=>{const p=planSupreme({...request,mode:'repair'});assert.equal(p.minimumConcepts,1);assert.equal(p.minimumRounds,1)});
test('short budget cannot quietly downgrade MAX',()=>{assert.equal(planSupreme({...request,budgetMinutes:1}).status,'BLOCKED/UNVERIFIED')});
test('empty or malformed evidence fails closed',()=>{for(const input of [null,{},[],{request}]) assert.equal(assessSupreme(input).readyForReview,false)});
test('invalid requests fail closed',()=>{for(const r of [null,{},[],{...request,budgetMinutes:Infinity},{...request,mode:'magic'}]) assert.equal(planSupreme(r).valid,false)});
test('complete portfolio is advisory only',()=>{const r=assessSupreme(complete());assert.equal(r.readyForReview,true);for(const k of ['targetCertified','artifactHashesVerified','marketNoveltyVerified','reviewerProvenanceVerified'])assert.equal(r[k],false)});
for(const [name,mutate] of [
 ['duplicate signature',p=>{p.concepts[1].signature={...p.concepts[0].signature}}],
 ['cosmetic variant',p=>{p.concepts[1].signature={...p.concepts[0].signature,interaction:'Only color change'}}],
 ['missing rounds',p=>{p.rounds.pop()}],
 ['unknown concept',p=>{p.rounds[0].conceptIds[1]='missing-id'}],
 ['reused concept',p=>{p.rounds[1].conceptIds.push('concept-0')}],
 ['invalid selection',p=>{p.selectedId='missing-id'}],
 ['missing rejection',p=>{p.rejections.pop()}],
 ['missing lens',p=>{p.findings.pop()}],
 ['failed lens',p=>{p.findings[0].status='fail'}],
 ['duplicate lens',p=>{p.findings[1].division=p.findings[0].division}],
 ['duplicated observation',p=>{p.findings[1].observation=p.findings[0].observation}],
 ['invalid hash',p=>{p.findings[0].artifactSha256='fake'}],
 ['duplicate market reference',p=>{p.comparisons[1].artifactSha256=p.comparisons[0].artifactSha256}],
 ['same reviewer',p=>{p.reviewerId=' AUTHOR-ONE '}],
 ['unresolved issue',p=>{p.openDefects.push('Scroll hitch')}],
 ['missing artifacts',p=>{delete p.comparisons}],
 ['malformed concept',p=>{p.concepts[0]=null}],
 ['malformed round',p=>{p.rounds[0]=null}],
 ['malformed rejection',p=>{p.rejections[0]=null}],
 ['malformed finding',p=>{p.findings[0]=null}],
 ['malformed comparison',p=>{p.comparisons[0]=null}]
])test('rejects '+name,()=>{const p=complete();mutate(p);p.binding.scopeSha256=supremeScopeDigest(p);p.binding.targetScopeSha256=supremeTargetDigest(p);assert.equal(assessSupreme(p).readyForReview,false)});
test('native repair can use one concept without market study',()=>{const p=complete();p.request={...request,mode:'repair',budgetMinutes:1};p.concepts=p.concepts.slice(0,1);p.rounds=[{...p.rounds[0],conceptIds:['concept-0']}];p.rejections=[];delete p.comparisons;p.binding.scopeSha256=supremeScopeDigest(p);p.binding.targetScopeSha256=supremeTargetDigest(p);assert.equal(assessSupreme(p).readyForReview,true)});
test('MAX budget and risk change minimum exploration',()=>{assert.equal(planSupreme({...request,risk:'low'}).minimumConcepts,3);assert.equal(planSupreme({...request,mode:'invent',risk:'low'}).minimumConcepts,4);assert.equal(planSupreme({...request,budgetMinutes:481}).valid,false)});

test('changing the target invalidates the previous scope digest',()=>{const p=complete();p.request.target='Unrelated stock management';assert.equal(assessSupreme(p).readyForReview,false)});
test('identical source and finding artifact cannot be recycled across roles',()=>{const p=complete();p.findings[0].artifactSha256=p.sourceSnapshot[0].artifactSha256;assert.equal(assessSupreme(p).readyForReview,false)});
test('numeric variations cannot manufacture structural diversity even with rebound scope',()=>{const p=complete();p.concepts[0].signature={...p.concepts[1].signature,topology:'Grouped caregiver dossiers 99',interaction:'Inspect assigned duties 42'};p.binding.scopeSha256=supremeScopeDigest(p);p.binding.targetScopeSha256=supremeTargetDigest(p);assert.equal(assessSupreme(p).readyForReview,false)});
test('verified bytes are checked against real files and invalidate after edit',async()=>{const p=complete(),dir=await mkdtemp(path.join(tmpdir(),'sov12-max-'));try{
 for(const a of [...p.sourceSnapshot,...p.findings,...p.comparisons]){const contents=a.artifactPath.replace(/\.txt$/,'');await writeFile(path.join(dir,a.artifactPath),contents);}
 const good=await verifySupremeArtifacts(p,dir);assert.equal(good.artifactHashesVerified,true);assert.equal(good.targetCertified,false);
 await writeFile(path.join(dir,'source.txt'),'changed');const stale=await verifySupremeArtifacts(p,dir);assert.equal(stale.readyForReview,false);
 await rm(path.join(dir,'source.txt'));await symlink(path.join(dir,'finding-0.txt'),path.join(dir,'source.txt'));assert.equal((await verifySupremeArtifacts(p,dir)).artifactHashesVerified,false);
 }finally{await rm(dir,{recursive:true,force:true})}});
test('traversal is rejected even with a rebound source digest',()=>{const p=complete();p.sourceSnapshot[0].artifactPath='../outside.txt';p.binding.scopeSha256=supremeScopeDigest(p);p.binding.targetScopeSha256=supremeTargetDigest(p);assert.equal(assessSupreme(p).readyForReview,false)});
