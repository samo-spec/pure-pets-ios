import { withMcpClient } from "/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/.codex/plugins/apex/scripts/lib/mcp-client.mjs";
const {value}=await withMcpClient(async ({request})=>{
 const r=await request("tools/list",{});
 return r.result.tools.filter(t=>/paradigm|experience|visual_validation|invention_round|invention_strategy|apex_plan|apex_orchestration_plan|apex_specialist_plan|supreme_intelligence/.test(t.name));
});
process.stdout.write(JSON.stringify(value,null,2));
