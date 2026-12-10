import { readFile, writeFile } from "node:fs/promises";
import { withMcpClient } from "/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/.codex/plugins/apex/scripts/lib/mcp-client.mjs";
const root="/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS/DesignArtifacts/PetPassport/OMEGA-2026-12-10/two-screen-identity-share";
const req=JSON.parse(await readFile(root+"/request.json","utf8"));
const out=await withMcpClient(async ({request})=>{
  const results={};
  const sup=await request("tools/call",{name:"plan_supreme_intelligence",arguments:{request:{target:req.target,mode:req.mode,risk:req.risk,budgetMinutes:req.budgetMinutes}}});
  results.supreme=sup.result?.structuredContent??sup.result?.content??sup;
  await writeFile(root+"/supreme-plan.json",JSON.stringify(results.supreme,null,2)+"\n");
  let discoveries=[];
  for(let round=1;round<=3;round++){
    const r=await request("tools/call",{name:"prepare_invention_round",arguments:{request:req,round,priorDiscoveries:discoveries}});
    const body=r.result?.structuredContent??r.result?.content??r;
    results["round"+round]=body;
    await writeFile(root+"/round-"+round+"-packet.json",JSON.stringify(body,null,2)+"\n");
    discoveries.push("Round "+round+" will compare genuinely different mechanisms for pet identity and safe sharing; no cosmetic variants.");
  }
  return results;
});
process.stdout.write(JSON.stringify(out.value,null,2)+"\n");
