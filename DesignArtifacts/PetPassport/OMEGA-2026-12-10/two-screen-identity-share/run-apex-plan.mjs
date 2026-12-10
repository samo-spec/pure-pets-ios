import { readFile, writeFile } from "node:fs/promises";
import { withMcpClient } from "/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/.codex/plugins/apex/scripts/lib/mcp-client.mjs";

const root = "/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS/DesignArtifacts/PetPassport/OMEGA-2026-12-10/two-screen-identity-share";
const req = JSON.parse(await readFile(root + "/request.json", "utf8"));
const out = await withMcpClient(async ({ request, initialize }) => {
  const calls = [
    ["orchestration-plan", "apex_orchestration_plan", { request: req, host: { independentAgents: false } }],
    ["apex-plan", "apex_plan", { request: req }],
    ["invention-strategy", "plan_invention_strategy", { request: req }],
    ["specialist-plan", "apex_specialist_plan", { request: req }]
  ];
  const results = { server: initialize.result?.serverInfo, tools: {} };
  for (const [file, name, args] of calls) {
    const response = await request("tools/call", { name, arguments: args });
    const body = response.result?.structuredContent ?? response.result?.content ?? response;
    results.tools[file] = body;
    await writeFile(root + "/" + file + ".json", JSON.stringify(body, null, 2) + "\n");
    if (response.result?.isError) throw new Error(name + " returned MCP error: " + JSON.stringify(body));
  }
  return results;
});
process.stdout.write(JSON.stringify(out.value, null, 2) + "\n");
