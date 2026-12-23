import test from 'node:test';
import assert from 'node:assert/strict';
import {createToolRegistry} from '../src/mcp/tool-registry.mjs';
const call=(name,args)=>createToolRegistry().call(name,args);
const req={platform:'android',target:'Checkout order confirmation',sourceEvidenceIds:['checkout-source']};
test('all nine LUMA skills have individually testable Omega contracts',async()=>{
 const r=await call('luma_specialist_plan',{request:req});
 assert.equal(r.valid,true);
 assert.equal(r.specialists.length,9);
 assert.equal(new Set(r.specialists.map(s=>s.id)).size,9);
 assert.ok(r.specialists.every(s=>s.criteria.length===5&&s.target===100));
 assert.equal(r.targetCertified,false);
});
test('specialist planning fails without platform or source evidence',async()=>{
 for(const request of [{...req,platform:'web'},{...req,sourceEvidenceIds:[]}])
 assert.equal((await call('luma_specialist_plan',{request})).valid,false);
});
test('missing specialist records cannot pass the review gate',async()=>{
 const r=await call('luma_specialist_review',{request:req,records:[]});
 assert.equal(r.valid,false);assert.equal(r.verifiedScore,null);
});
test('all nine display labels have independent Omega branding',async()=>{
 const {readFile}=await import('node:fs/promises');
 const plan=await call('luma_specialist_plan',{request:req});
 for(const s of plan.specialists){
  const yaml=await readFile(new URL('../skills/'+s.id+'/agents/openai.yaml',import.meta.url),'utf8');
  assert.match(yaml,/display_name: "LUMA /);assert.doesNotMatch(yaml,/SwiftyMax|NextGen|V8/);
 }
});
test('complete distinct records are advisory and tampering blocks',async()=>{
 const {mkdtemp,writeFile,rm}=await import('node:fs/promises');
 const {tmpdir}=await import('node:os');
 const {join}=await import('node:path');
 const {createHash}=await import('node:crypto');
 const evidenceRoot=await mkdtemp(join(tmpdir(),'luma-specialists-'));
 try{
  const plan=await call('luma_specialist_plan',{request:req});
  const records=[];
  for(const s of plan.specialists){
   const artifactPath=s.id+'.json';
   const body=JSON.stringify({specialistId:s.id,requestSha256:plan.requestSha256,criteria:s.criteria.map(id=>({id,passed:true,observation:'Synthetic observation for criterion '+id+' on checkout.',sourceEvidenceIds:req.sourceEvidenceIds})),openDefects:[]});
   await writeFile(join(evidenceRoot,artifactPath),body);
   records.push({id:s.id,artifactPath,artifactSha256:createHash('sha256').update(body).digest('hex')});
  }
  const r=await call('luma_specialist_review',{request:req,records,evidenceRoot});
  assert.equal(r.valid,true,JSON.stringify(r.errors));assert.equal(r.targetCertified,false);assert.equal(r.verifiedScore,null);
  await writeFile(join(evidenceRoot,records[0].artifactPath),'{}');
  assert.equal((await call('luma_specialist_review',{request:req,records,evidenceRoot})).valid,false);
  assert.equal((await call('luma_specialist_review',{request:{...req,target:'Different native target'},records,evidenceRoot})).valid,false);
 }finally{await rm(evidenceRoot,{recursive:true,force:true});}
});
