import {readFile,writeFile} from "node:fs/promises";import {withMcpClient} from "/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/.codex/plugins/apex/scripts/lib/mcp-client.mjs";
const root="/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS/DesignArtifacts/PetPassport/OMEGA-2026-12-10/two-screen-identity-share";
const portfolio=JSON.parse(await readFile(root+"/portfolio.json","utf8"));
const qualityPacket=JSON.parse(await readFile(root+"/quality-packet.json","utf8"));
const genome=JSON.parse(await readFile(root+"/genome.json","utf8"));
portfolio.qualityPacket=qualityPacket;
await writeFile(root+"/portfolio.json",JSON.stringify(portfolio,null,2)+"\n");
const out=await withMcpClient(async({request})=>{
 const results={};
 const a=await request("tools/call",{name:"analyze_paradigm_genome",arguments:{genome}});
 results.genome=a.result?.structuredContent??a.result?.content??a;
 await writeFile(root+"/genome-review.json",JSON.stringify(results.genome,null,2)+"\n");
 const b=await request("tools/call",{name:"evaluate_invention_portfolio",arguments:{portfolio}});
 results.portfolio=b.result?.structuredContent??b.result?.content??b;
 await writeFile(root+"/portfolio-evaluation.json",JSON.stringify(results.portfolio,null,2)+"\n");
 return results;
});
process.stdout.write(JSON.stringify(out.value,null,2)+"\n");