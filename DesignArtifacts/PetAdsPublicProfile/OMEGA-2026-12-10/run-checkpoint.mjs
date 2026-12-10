import fs from "node:fs/promises";
import { withMcpClient } from "/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/.codex/plugins/apex/scripts/lib/mcp-client.mjs";
const root="/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS/DesignArtifacts/PetAdsPublicProfile/OMEGA-2026-12-10";
const request=JSON.parse(await fs.readFile(root+"/mission-request.json","utf8"));
const plan=JSON.parse(await fs.readFile(root+"/mission-plans.json","utf8"));
const planDigest=plan.orchestration.structuredContent.planDigest;
const records=[
 {phase:"inspect",planDigest,modelTier:"inspection",modelConfirmedByUser:true,artifacts:[
  {role:"source-snapshot",path:"source-snapshot.md",sha256:"e8d01b1d44af1afdcf3fe19fd2ec020b004320a112187eb504806a47fcfb9b69"},
  {role:"behavior-ledger",path:"behavior-ledger.md",sha256:"d75ed2d1563714a0c274d46624a4c634993f7ca43daa2d146e671abf21209f9e"}
 ]},
 {phase:"context",planDigest,modelTier:"highest",modelConfirmedByUser:true,artifacts:[
  {role:"context-validation",path:"context-validation.md",sha256:"52e5a824dfd2de4732a3eab141033e143007a108c334c531384585192d6c7343"},
  {role:"acceptance-criteria",path:"acceptance-criteria.md",sha256:"f2f437f59bd6ce6ea2467be6cbde436d3bc237781eec3d77f8d176deeb90df8f"}
 ]}
];
const checkpoint={request,host:{independentAgents:false},planDigest,evidenceRoot:root,records,currentModelTier:"highest",modelConfirmedByUser:true};
const {value,stderr}=await withMcpClient(async ({request:call})=>{
 const response=await call("tools/call",{name:"apex_orchestration_checkpoint",arguments:{checkpoint}});
 return {result:response.result?.structuredContent??response.result??null,isError:response.result?.isError===true};
});
const out={checkpoint,result:value,stderr};
await fs.mkdir(root+"/checkpoints",{recursive:true});
await fs.writeFile(root+"/checkpoints/inspect-context.json",JSON.stringify(out,null,2)+"\n");
process.stdout.write(JSON.stringify({saved:"checkpoints/inspect-context.json",result:out.result,stderr},null,2)+"\n");
