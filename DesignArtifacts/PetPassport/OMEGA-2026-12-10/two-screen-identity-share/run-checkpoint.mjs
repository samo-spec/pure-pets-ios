import {readFile,writeFile} from "node:fs/promises";
import {withMcpClient} from "/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/.codex/plugins/apex/scripts/lib/mcp-client.mjs";
const root="/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS/DesignArtifacts/PetPassport/OMEGA-2026-12-10/two-screen-identity-share";
const checkpoint=JSON.parse(await readFile(root+"/checkpoint-input.json","utf8"));
const out=await withMcpClient(async({request})=>{
 const r=await request("tools/call",{name:"apex_orchestration_checkpoint",arguments:{checkpoint}});
 const body=r.result?.structuredContent??r.result?.content??r;
 await writeFile(root+"/checkpoint-result.json",JSON.stringify(body,null,2)+"\n");
 return body;
});
process.stdout.write(JSON.stringify(out.value,null,2)+"\n");
