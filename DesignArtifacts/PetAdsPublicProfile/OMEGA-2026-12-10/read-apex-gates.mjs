import fs from "node:fs/promises";
import { withMcpClient } from "/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/.codex/plugins/apex/scripts/lib/mcp-client.mjs";
const names=["apex_implementation_gate","apex_review","evaluate_rendered_invention","analyze_paradigm_genome","analyze_experience_path","prepare_invention_round","apex_specialist_review","validate_native_ux_contract","validate_motion_contract","validate_behavior_ledger","validate_brand_contract","evaluate_invention_portfolio","synthesize_invention"];
const {value}=await withMcpClient(async ({request})=>{
 const r=await request("tools/list",{});
 return r.result.tools.filter(t=>names.includes(t.name));
});
await fs.writeFile("/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS/DesignArtifacts/PetAdsPublicProfile/OMEGA-2026-12-10/apex-tool-schemas.json",JSON.stringify(value,null,2)+"\n");
process.stdout.write(JSON.stringify(value.map(t=>({name:t.name,description:t.description.slice(0,1400),inputSchema:t.inputSchema})),null,2));
