import fs from "node:fs/promises";
import { withMcpClient } from "/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/.codex/plugins/apex/scripts/lib/mcp-client.mjs";
const root="/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS/DesignArtifacts/PetAdsPublicProfile/OMEGA-2026-12-10";
const request={mode:"redesign",target:{platform:"ios",hasBaseline:true,requiresBrandAssets:true,requiresArabicEnglish:true,requiresMotion:true},capabilities:{imageInspection:true,physicalDeviceCapture:true,accessibilityRuntime:true,motionCapture:true,performanceProfiler:true,brandAssetAccess:true}};
const {value,stderr}=await withMcpClient(async ({request:call})=>{
 const r=await call("tools/call",{name:"plan_visual_validation",arguments:{request}});
 return r.result?.structuredContent??r.result?.result??r.result??null;
});
await fs.writeFile(root+"/visual-validation-plan.json",JSON.stringify({request,result:value,stderr},null,2)+"\n");
process.stdout.write(JSON.stringify({saved:"visual-validation-plan.json",result:value,stderr},null,2)+"\n");
