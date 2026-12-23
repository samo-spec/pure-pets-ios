import test from "node:test";
import assert from "node:assert/strict";
import { resolveExecutionPolicy } from "../src/core/execution-policy.mjs";
import { evaluateInventionPortfolio, planInventionImplementation } from "../src/core/invention-engine.mjs";
import { planInventionStrategy } from "../src/core/invention-strategy.mjs";
import { inventionPortfolio, inventionRequest, inventionSynthesis } from "./helpers/invention-fixture.mjs";

test("explicit Android chooses Android even with a preferred iPhone connected",()=>{
 const i={kind:"physical",connected:true,platform:"ios",model:"iPhone 13 Pro Max"};
 const a={kind:"physical",connected:true,platform:"android",model:"Pixel"};
 assert.equal(resolveExecutionPolicy({platform:"android",connectedDevices:[i,a]}).selectedDevice,a);
 assert.equal(resolveExecutionPolicy({platform:"android",connectedDevices:[i]}).nativeBuildAllowed,false);
});
test("Android rejects explicit Apple primitives",()=>{
 const p=inventionPortfolio();p.request.platform="android";
 assert.equal(evaluateInventionPortfolio(p).valid,false);
});
test("Apple rejects explicit Compose primitives",()=>{
 const p=inventionPortfolio();p.request.platform="ios";
 p.concepts[0].invention.mechanisms[0].nativePrimitive="Jetpack Compose LazyColumn with native accessible task actions.";
 assert.equal(evaluateInventionPortfolio(p).valid,false);
});
test("missing creative quality packet cannot satisfy Sovereign strict gate",()=>{
 const r=evaluateInventionPortfolio(inventionPortfolio());
 assert.equal(r.creativeQuality.status,"BLOCKED/UNVERIFIED");
 assert.equal(r.creativeQuality.readyForPrototype,false);
 assert.equal(r.nextAction,"COMPLETE_SOVEREIGN_QUALITY_GATE");
});
test("one minute redesign reports insufficient creative budget",()=>{
 const r=planInventionStrategy(inventionRequest({budgetMinutes:1}));
 assert.equal(r.strategy.budgetStatus,"INSUFFICIENT_FOR_MATERIAL_EXPLORATION");
});
test("narrow repair does not require speculative rounds",()=>{
 const r=planInventionStrategy(inventionRequest({kind:"repair",mode:"implement",budgetMinutes:60}));
 assert.equal(r.strategy.maximumRounds,1);
});
function qualityPacket(p){
 const lenses=planInventionStrategy(p.request).strategy.creativeLenses??[];
 const journeys=p.concepts.map((concept,i)=>{
 const roles=i===0?["entry","task","action","recovery","completion"]:["entry","context","task","detail","action","recovery","completion"];
 const path=roles.filter(r=>!["recovery","completion"].includes(r));
 return {conceptId:concept.id,nodes:roles.map(role=>({id:role,role,evidenceIds:["care-source"]})),
 edges:[...path.slice(1).map((to,index)=>({from:path[index],to,type:"progress"})),{from:"action",to:"recovery",type:"failure"},{from:"recovery",to:"action",type:"retry"},{from:"action",to:"completion",type:"success"}]};
 });
 return {conceptId:p.selection.selectedConceptId, evidenceIds:["care-source"],journeys,
  lensFindings:Object.fromEntries(lenses.map((l,i)=>[l,{status:"pass",observation:"Specific design finding for "+l+" with task ownership and comparison "+i,evidenceIds:["care-source"]}])),
  composition:{viewport:{width:390,height:844},controls:[{id:"primary",role:"primary",x:20,y:700,width:350,height:48},{id:"undo",role:"secondary",x:20,y:640,width:100,height:48}],textPairs:[{id:"primary-label",foreground:"#FFFFFF",background:"#164D3A",large:false}]}};
}
test("complete structured quality packet yields advisory prototype eligibility, never certification",()=>{
 const p=inventionPortfolio();p.qualityPacket=qualityPacket(p);
 const r=evaluateInventionPortfolio(p);assert.equal(r.creativeQuality.readyForPrototype,true);
 assert.equal(r.targetCertified,false);assert.equal(r.implementationAuthorized,false);
});
test("quality gate rejects overlapping controls, weak contrast and missing lens findings",()=>{
 const p=inventionPortfolio();p.qualityPacket=qualityPacket(p);
 p.qualityPacket.composition.controls[1].y=710;
 p.qualityPacket.composition.textPairs[0].background="#EEEEEE";
 delete p.qualityPacket.lensFindings["art-direction"];
 const r=evaluateInventionPortfolio(p);assert.equal(r.creativeQuality.readyForPrototype,false);
 assert.ok(r.creativeQuality.issues.some(x=>x.includes("overlap")));
 assert.ok(r.creativeQuality.issues.some(x=>x.includes("contrast")));
 assert.ok(r.creativeQuality.issues.some(x=>x.includes("art-direction")));
});
test("quality packet cannot override a failed concept assessment",()=>{
 const p=inventionPortfolio();p.qualityPacket=qualityPacket(p);
 p.selection.assessments[0].dimensions.taskClarity.status="fail";
 const r=evaluateInventionPortfolio(p);
 assert.equal(r.creativeQuality.readyForPrototype,false);
});
test("quality packet cannot override lack of host reasoning",()=>{
 const p=inventionPortfolio();p.qualityPacket=qualityPacket(p);p.request.capabilities.modelReasoning=false;
 assert.equal(evaluateInventionPortfolio(p).creativeQuality.readyForPrototype,false);
});
test("unsupported device platform fails closed",()=>{
 const d={kind:"physical",connected:true,platform:"ios",model:"iPhone 13 Pro Max"};
 assert.equal(resolveExecutionPolicy({platform:"unknown",connectedDevices:[d]}).nativeBuildAllowed,false);
});
test("advisory implementation plans cannot bypass the quality gate",()=>{
 const p=inventionPortfolio();
 let r=planInventionImplementation({portfolio:p,synthesis:inventionSynthesis()});
 assert.equal(r.executionPolicy.directImplementation,false);
 p.qualityPacket=qualityPacket(p);
 r=planInventionImplementation({portfolio:p,synthesis:inventionSynthesis()});
 assert.equal(r.executionPolicy.directImplementation,true);
 assert.equal(r.implementationAuthorized,false);
});
test("material quality requires reachable structural journeys for every concept",()=>{
 const p=inventionPortfolio();p.qualityPacket=qualityPacket(p);
 delete p.qualityPacket.journeys;
 assert.equal(evaluateInventionPortfolio(p).creativeQuality.readyForPrototype,false);
});
test("C05 renamed nodes cannot disguise duplicate experience architectures",()=>{
 const p=inventionPortfolio();p.qualityPacket=qualityPacket(p);
 const a=structuredClone(p.qualityPacket.journeys[0]);a.conceptId=p.concepts[1].id;
 a.nodes.forEach(n=>n.id="renamed-"+n.id);a.edges.forEach(e=>{e.from="renamed-"+e.from;e.to="renamed-"+e.to;});
 p.qualityPacket.journeys[1]=a;
 const r=evaluateInventionPortfolio(p).creativeQuality;
 assert.equal(r.readyForPrototype,false);
 assert.ok(r.issues.some(x=>x.includes("duplicate journey topology")));
});
test("an action without a recoverable failure path fails the journey gate",()=>{
 const p=inventionPortfolio();p.qualityPacket=qualityPacket(p);
 p.qualityPacket.journeys[0].edges=p.qualityPacket.journeys[0].edges.filter(e=>e.type!=="failure");
 const r=evaluateInventionPortfolio(p).creativeQuality;
 assert.equal(r.readyForPrototype,false);
 assert.ok(r.issues.some(x=>x.includes("recovery")));
});

test("a back gesture cannot masquerade as successful completion", () => {
  const p = inventionPortfolio();
  p.qualityPacket = qualityPacket(p);
  p.qualityPacket.journeys[0].edges.find(e => e.type === "success").type = "back";
  assert.equal(evaluateInventionPortfolio(p).creativeQuality.readyForPrototype, false);
});

test("one working retry must not conceal a stranded second failure", () => {
  const p = inventionPortfolio();
  p.qualityPacket = qualityPacket(p);
  const journey = p.qualityPacket.journeys[0];
  journey.nodes.push({ id: "offline", role: "recovery", evidenceIds: ["care-source"] });
  journey.edges.push({ from: "action", to: "offline", type: "failure" });
  assert.equal(evaluateInventionPortfolio(p).creativeQuality.readyForPrototype, false);
  journey.edges.push({ from: "offline", to: "action", type: "retry" });
  assert.equal(evaluateInventionPortfolio(p).creativeQuality.readyForPrototype, true);
});
