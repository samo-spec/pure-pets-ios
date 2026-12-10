import fs from "node:fs/promises";
import { withMcpClient } from "/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/.codex/plugins/apex/scripts/lib/mcp-client.mjs";
const root="/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS/DesignArtifacts/PetAdsPublicProfile/OMEGA-2026-12-10";
const portfolio=JSON.parse(await fs.readFile(root+"/portfolio.json","utf8"));
const synthesis=JSON.parse(await fs.readFile(root+"/synthesis.json","utf8"));
const {value,stderr}=await withMcpClient(async ({request:call})=>{
 const invoke=async(name,args)=>{const r=await call("tools/call",{name,arguments:args});return {isError:r.result?.isError===true,result:r.result?.structuredContent??r.result??null,content:r.result?.content??[]};};
 const evaluation=await invoke("evaluate_invention_portfolio",{portfolio});
 const review=await invoke("apex_review",{portfolio,evidenceRoot:root});
 const synthesisResult=await invoke("synthesize_invention",{portfolio,synthesis});
 const implementationPlan=await invoke("plan_invention_implementation",{portfolio,synthesis,evidenceRoot:root});
 return {evaluation,review,synthesisResult,implementationPlan};
});
const out={...value,stderr};
await fs.writeFile(root+"/portfolio-review.json",JSON.stringify(out,null,2)+"\n");
process.stdout.write(JSON.stringify({saved:"portfolio-review.json",evaluation:out.evaluation.result,review:out.review.result,synthesis:out.synthesisResult.result,implementationPlan:out.implementationPlan.result,stderr},null,2)+"\n");
