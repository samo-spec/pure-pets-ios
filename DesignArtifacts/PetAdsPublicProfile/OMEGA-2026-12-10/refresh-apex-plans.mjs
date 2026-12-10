import fs from "node:fs/promises";
import { withMcpClient } from "/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/.codex/plugins/apex/scripts/lib/mcp-client.mjs";
const root="/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS/DesignArtifacts/PetAdsPublicProfile/OMEGA-2026-12-10";
const request=JSON.parse(await fs.readFile(root+"/mission-request.json","utf8"));
const {value,stderr}=await withMcpClient(async ({request:call})=>{
 const invoke=async(name,args)=>{const r=await call("tools/call",{name,arguments:args});return {isError:r.result?.isError===true,structuredContent:r.result?.structuredContent??r.result?.result??null,content:r.result?.content??[]};};
 const [orchestration,mission,supreme,invention,specialists,visual]=await Promise.all([
  invoke("apex_orchestration_plan",{request,host:{independentAgents:false}}),
  invoke("apex_plan",{request}),
  invoke("plan_supreme_intelligence",{request:{target:request.target,mode:request.kind,risk:request.risk,budgetMinutes:request.budgetMinutes}}),
  invoke("plan_invention_strategy",{request}),
  invoke("apex_specialist_plan",{request}),
  invoke("plan_visual_validation",{request:{platform:"ios",target:{platform:"ios",name:request.target,kind:"native-screen",sourceFiles:["Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift","Pure Pets/MainApp/UserFiles/PPPublicProfileOmegaPreview.swift"],evidenceRoot:root},mode:"redesign",capabilities:request.capabilities,requiredScenarios:["pet-ad-provider-disabled","pet-ad-provider-enabled","product-provider-regression","public-profile-loading","public-profile-loaded-with-posts","public-profile-empty","public-profile-error","Arabic-RTL","English-LTR","light","dark","large-text"]}})
 ]);
 return {orchestration,mission,supreme,invention,specialists,visual};
});
const out={request,...value,stderr};
await fs.writeFile(root+"/mission-plans.json",JSON.stringify(out,null,2)+"\n");
process.stdout.write(JSON.stringify({saved:"mission-plans.json",planDigest:out.orchestration.structuredContent?.planDigest,requestDigest:out.orchestration.structuredContent?.request? "bound":"missing",mission:out.mission.structuredContent,visual:out.visual.structuredContent,stderr},null,2)+"\n");
