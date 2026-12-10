import { withMcpClient } from "/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/.codex/plugins/apex/scripts/lib/mcp-client.mjs";
const {value,stderr}=await withMcpClient(async ({request:call})=>{
 const r=await call("tools/list",{});
 const tools=r.result?.tools??[];
 return tools.filter(t=>/apex_review|apex_implementation_gate|evaluate_invention_portfolio|synthesize_invention|plan_invention_implementation|check_apex_portfolio|verify_apex_portfolio|apex_specialist_review/.test(t.name)).map(t=>({name:t.name,description:t.description,inputSchema:t.inputSchema}));
});
process.stdout.write(JSON.stringify({tools:value,stderr},null,2)+"\n");
