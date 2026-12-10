import fs from "node:fs/promises";
import { withMcpClient } from "/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/.codex/plugins/apex/scripts/lib/mcp-client.mjs";
const request=JSON.parse(await fs.readFile("/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS/DesignArtifacts/PetAdsPublicProfile/OMEGA-2026-12-10/mission-request.json","utf8"));
const {value,stderr}=await withMcpClient(async ({request:call,initialize})=>{
 const invoke=async(name,args)=>{const response=await call("tools/call",{name,arguments:args});return {isError:response.result?.isError===true,structuredContent:response.result?.structuredContent??null,content:response.result?.content??[]};};
 const orchestration=await invoke("apex_orchestration_plan",{request,host:{independentAgents:false}});
 const mission=await invoke("apex_plan",{request});
 const supreme=await invoke("plan_supreme_intelligence",{request:{target:request.target,mode:request.kind,risk:request.risk,budgetMinutes:request.budgetMinutes}});
 const invention=await invoke("plan_invention_strategy",{request});
 const specialists=await invoke("apex_specialist_plan",{request});
 const visual=await invoke("plan_visual_validation",{request:{mode:"redesign",target:{platform:"ios",hasBaseline:true,requiresArabicEnglish:true,requiresMotion:true,requiresBrandAssets:true},capabilities:{browserCapture:false,browserDomInspection:false,responsiveViewportControl:false,localRenderer:false,imageInspection:true,physicalDeviceCapture:true,accessibilityRuntime:false,motionCapture:false,performanceProfiler:false,brandAssetAccess:true}}});
 const round1=await invoke("prepare_invention_round",{request,round:1,priorDiscoveries:[]});
 return {server:initialize.result?.serverInfo??null,orchestration,mission,supreme,invention,specialists,visual,round1};
});
const output={...value,stderr,request};
await fs.writeFile("/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS/DesignArtifacts/PetAdsPublicProfile/OMEGA-2026-12-10/mission-plans.json",JSON.stringify(output,null,2)+"\n");
const s=Object.fromEntries(Object.entries(output).filter(([k])=>k!=="request").map(([k,v])=>[k,v.structuredContent]));
process.stdout.write(JSON.stringify({saved:"mission-plans.json",server:output.server,plans:s,stderr:output.stderr},null,2)+"\n");
