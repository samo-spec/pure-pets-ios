import assert from "node:assert/strict";
import test from "node:test";
import { mkdtemp, readFile, writeFile, rm, symlink } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { planOrchestration, verifyOrchestrationCheckpoint } from "../src/core/luma-orchestration.mjs";
import { createToolRegistry } from "../src/mcp/tool-registry.mjs";
import { sha256Bytes } from "../src/evidence/primitives.mjs";
import { encodeSyntheticScreenPng, encodeFlatPng } from "./helpers/png.mjs";

const request = {...JSON.parse(await readFile(new URL("../fixtures/invention/request.json",import.meta.url),"utf8")),platform:"ios",budgetMinutes:90,profile:"OMEGA"};
const host={independentAgents:true};
const buildPlan=(overrides={},h=host)=>planOrchestration({...request,...overrides},h);

async function fixture(t, options={}) {
  const root=await mkdtemp(path.join(os.tmpdir(),"luma-orchestration-test-"));
  t.after(()=>rm(root,{recursive:true,force:true}));
  const plan=buildPlan(options.request,options.host??host);
  assert.equal(plan.valid,true,plan.errors?.join("; "));
  const records=[];
  let index=0;
  for(const phase of plan.phases){
    const artifacts=[];
    for(const [role,count] of Object.entries(phase.required)){
      for(let n=0;n<count;n++){
        const candidateId="candidate-"+n;
        const filePath=phase.id+"-"+role+"-"+n+(role==="prototype"?".png":".json");
        const content=role==="prototype"?encodeSyntheticScreenPng({width:180,height:320,seed:n+1}):Buffer.from(JSON.stringify({fixture:true,index:index++,role,candidateId,...(role==="concept"?{id:candidateId}:{})}));
        await writeFile(path.join(root,filePath),content);
        artifacts.push({role,path:filePath,sha256:sha256Bytes(content),...(["concept","prototype"].includes(role)?{candidateId}:{})});
      }
    }
    records.push({phase:phase.id,planDigest:plan.planDigest,modelTier:phase.tier,modelConfirmedByUser:true,artifacts,...(phase.agent?plan.host.independentAgents?{agentMode:"independent",agentIds:phase.id==="explore"?["creator-a","creator-b"]:[phase.id+"-critic"]}:{agentMode:"sequential",fallbackReason:"No separate host agent dispatch was available."}:{})});
  }
  const input={request:plan.request,host:plan.host,planDigest:plan.planDigest,evidenceRoot:root,records,currentModelTier:"highest",modelConfirmedByUser:true};
  return {plan,input,root};
}

test("LUMA keeps material OMEGA counts, bounded modes and explicit discovery capabilities",()=>{
  const plan=buildPlan();
  assert.equal(plan.valid,true);
  assert.equal(plan.material,true);
  assert.equal(plan.bounds.minimumConcepts,6);
  assert.equal(plan.bounds.minimumRounds,3);
  assert.equal(plan.phases[0].tier,"inspection");
  assert.equal(plan.phases.find(p=>p.id==="execute").tier,"inspection");
  assert.ok(plan.phases.filter(p=>!["inspect","execute"].includes(p.id)).every(p=>p.tier==="highest"));
  assert.equal(plan.targetCertified,false);
  assert.equal(planOrchestration(request,{}).valid,false);
  assert.equal(buildPlan({budgetMinutes:1}).valid,false);
  assert.notEqual(buildPlan({target:"Changed source target"}).planDigest,plan.planDigest);
  const narrow=buildPlan({mode:"refactor",kind:"repair",profile:"STANDARD"});
  assert.equal(narrow.material,false);
  assert.ok(!narrow.phases.some(p=>p.id==="prototype"));
  const audit=buildPlan({mode:"audit",kind:"repair",profile:"STANDARD"});
  assert.equal(audit.readOnlyMission,true);
  assert.ok(!audit.phases.some(p=>p.id==="implementation"));
});

test("LUMA phase gate checks model handoffs and valid contiguous material workflow",async t=>{
  const {plan,input}=await fixture(t);
  const prefix=plan.phases.findIndex(p=>p.id==="implementation");
  const empty=await verifyOrchestrationCheckpoint({...input,records:[]});
  assert.equal(empty.status,"AWAIT_MODEL_SWITCH");
  assert.equal(empty.nextPhase.id,"inspect");
  const first=await verifyOrchestrationCheckpoint({...input,records:[],currentModelTier:"inspection"});
  assert.equal(first.status,"NEXT_PHASE_READY");
  const next=await verifyOrchestrationCheckpoint({...input,records:input.records.slice(0,prefix)});
  assert.equal(next.readyForImplementationReview,true,next.errors?.join("; "));
  assert.equal(next.implementationAuthorized,false);
  assert.equal(next.targetCertified,false);
  assert.equal(next.agentIndependenceVerified,false);
  assert.equal(next.modelIdentityVerified,false);
  const done=await verifyOrchestrationCheckpoint(input);
  assert.equal(done.status,"WORKFLOW_RECORD_COMPLETE",done.errors?.join("; "));
  assert.equal(done.targetCertified,false);
});

test("LUMA rejects stale, skipped, wrong-model, reused and tampered records",async t=>{
  const {input,root}=await fixture(t);
  const badInputs=[
    {...input,planDigest:"stale"},
    {...input,evidenceRoot:"relative"},
    {...input,records:[input.records[1]]},
    {...input,records:[{...input.records[0],modelTier:"highest"}]},
    {...input,records:[{...input.records[0],modelConfirmedByUser:false}]},
    {...input,records:[{...input.records[0],artifacts:[]}]},
    {...input,records:[{...input.records[0],artifacts:[input.records[0].artifacts[0],input.records[0].artifacts[0]]}]},
    {...input,records:[{...input.records[0],artifacts:[{...input.records[0].artifacts[0],role:"unsupported"}]}]},
  ];
  for(const bad of badInputs) assert.equal((await verifyOrchestrationCheckpoint(bad)).valid,false);
  const artifact=input.records[0].artifacts[0];
  await writeFile(path.join(root,artifact.path),"tampered bytes");
  assert.equal((await verifyOrchestrationCheckpoint(input)).valid,false);
  await symlink(path.join(root,artifact.path),path.join(root,"actual-link"));
  assert.equal((await verifyOrchestrationCheckpoint({...input,records:[{...input.records[0],artifacts:[{...artifact,path:"actual-link"},input.records[0].artifacts[1]]}]})).valid,false);
});

test("LUMA refuses uniform, orphan and missing prototypes; critics cannot be creators",async t=>{
  const {input,root}=await fixture(t);
  const phase=input.records.find(r=>r.phase==="prototype");
  const old=phase.artifacts[0];
  const flat=encodeFlatPng(180,320,[255,255,255]);
  await writeFile(path.join(root,"flat.png"),flat);
  for(const replacement of [{...old,path:"flat.png",sha256:sha256Bytes(flat)},{...old,candidateId:"orphan"},{...old,candidateId:phase.artifacts[1].candidateId}]){
    const records=input.records.map(r=>r.phase==="prototype"?{...r,artifacts:[replacement,...r.artifacts.slice(1)]}:r);
    assert.equal((await verifyOrchestrationCheckpoint({...input,records})).valid,false);
  }
  const missing=input.records.map(r=>r.phase==="prototype"?{...r,artifacts:r.artifacts.slice(1)}:r);
  assert.equal((await verifyOrchestrationCheckpoint({...input,records:missing})).valid,false);
  const critic=input.records.map(r=>r.phase==="competition"?{...r,agentIds:["creator-a"]}:r);
  assert.equal((await verifyOrchestrationCheckpoint({...input,records:critic})).valid,false);
});

test("LUMA sequential fallback is explicit, never independent certification",async t=>{
  const {input}=await fixture(t,{host:{independentAgents:false},request:{mode:"audit",kind:"repair",profile:"STANDARD"}});
  const done=await verifyOrchestrationCheckpoint(input);
  assert.equal(done.valid,true);
  assert.equal(done.declaredAgentMode,"sequential");
  assert.equal(done.agentIndependenceVerified,false);
  const missing=input.records.map(r=>r.phase==="evaluate"?{...r,fallbackReason:""}:r);
  assert.equal((await verifyOrchestrationCheckpoint({...input,records:missing})).valid,false);
});

test("LUMA MCP exposes three functional read-only orchestration tools; wrapper cannot bypass inherited gates",async t=>{
  const {plan,input}=await fixture(t);
  const registry=createToolRegistry();
  const generated=await registry.call("luma_orchestration_plan",{request,host});
  assert.equal(generated.planDigest,plan.planDigest);
  const partial=await registry.call("luma_orchestration_checkpoint",{checkpoint:{...input,records:[]}});
  assert.equal(partial.status,"AWAIT_MODEL_SWITCH");
  const blocked=await registry.call("luma_implementation_gate",{checkpoint:{...input,records:[]},portfolio:{},synthesis:{}});
  assert.equal(blocked.valid,false);
  const readyPrefix=input.records.slice(0,plan.phases.findIndex(p=>p.id==="implementation"));
  const mismatched=await registry.call("luma_implementation_gate",{checkpoint:{...input,records:readyPrefix},portfolio:{request:{...request,target:"Different mission"}},synthesis:{}});
  assert.equal(mismatched.valid,false);
  const incomplete=await registry.call("luma_implementation_gate",{checkpoint:{...input,records:readyPrefix},portfolio:{request:plan.request},synthesis:{}});
  assert.equal(incomplete.valid,false);
  const concepts=await Promise.all(input.records.find(r=>r.phase==="explore").artifacts.map(async a=>JSON.parse(await readFile(path.join(input.evidenceRoot,a.path),"utf8"))));
  const inherited=await registry.call("luma_implementation_gate",{checkpoint:{...input,records:readyPrefix},portfolio:{request:plan.request,concepts},synthesis:{}});
  assert.equal(inherited.valid,false);
  assert.equal(inherited.targetCertified,false);
  const altered=concepts.map(c=>({...c,changed:true}));
  const mismatch=await registry.call("luma_implementation_gate",{checkpoint:{...input,records:readyPrefix},portfolio:{request:plan.request,concepts:altered},synthesis:{}});
  assert.match(mismatch.errors.join(" "),/concept bytes/);
});

test("slightly different pixels are flagged for visual review without a novelty verdict", async t => {
  const {input,root} = await fixture(t);
  const [first,second] = input.records.find(r=>r.phase==="prototype").artifacts;
  const original = await readFile(path.join(root,first.path));
  const { decodePng } = await import("../src/analyzers/image-metrics.mjs");
  const { encodeRgbPng } = await import("./helpers/png.mjs");
  const image = decodePng(original);
  const buffer = Buffer.alloc(image.width * image.height * 3);
  const stride = image.pixels.length / (image.width * image.height);
  for (let i=0;i<buffer.length;i++) buffer[i] = image.pixels[Math.floor(i/3)*stride+i%3];
  buffer[0] = buffer[0] > 0 ? buffer[0]-1 : 1;
  const replacement = encodeRgbPng(image.width,image.height,buffer);
  second.sha256 = sha256Bytes(replacement);
  await writeFile(path.join(root,second.path),replacement);
  const result = await verifyOrchestrationCheckpoint(input);
  assert.ok(result.valid,result.errors.join(", "));
  assert.ok(result.similarPrototypes.some(p=>p.candidates.includes(first.candidateId) && p.candidates.includes(second.candidateId)));
  assert.equal(result.targetCertified,false);
});
