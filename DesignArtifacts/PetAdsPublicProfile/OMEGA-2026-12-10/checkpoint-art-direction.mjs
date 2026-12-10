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
 ]},
 {phase:"explore",planDigest,modelTier:"highest",modelConfirmedByUser:true,agentMode:"sequential",fallbackReason:"The connected host exposes no independent-agent dispatch. Six distinct concepts were generated and reviewed sequentially; no claim of independent author or reviewer execution is made.",artifacts:[
  {role:"concept",candidateId:"identity-first",path:"concepts/identity-first.json",sha256:"320ec68afcb73244819ff39d2bdfc82e6f02901e2b0d15b516f943d521d58072"},
  {role:"concept",candidateId:"catalog-first",path:"concepts/catalog-first.json",sha256:"40a98e967f98e8708cc9ed9859ce2941021f5c88fc20060324905db46072b908"},
  {role:"concept",candidateId:"editorial-profile",path:"concepts/editorial-profile.json",sha256:"809021bcad2b343970514c8f7b2e4dd17e1ebafef7e7b9688a5ca31881a3c0f1"},
  {role:"concept",candidateId:"chronological-stream",path:"concepts/chronological-stream.json",sha256:"f7361e8052f25476c1677eb9dcd50849d375921f67d6fc29e3b27794e4c39872"},
  {role:"concept",candidateId:"category-sliced",path:"concepts/category-sliced.json",sha256:"2c3a352217871934fc4705ba7295d3ba82dc620846878935c467f84abad08f20"},
  {role:"concept",candidateId:"featured-listing",path:"concepts/featured-listing.json",sha256:"87c81053d5ca828e2ff209a2adb2d60071e02994a499a43e185afc658bf32755"}
 ]},
 {phase:"art-direction",planDigest,modelTier:"highest",modelConfirmedByUser:true,artifacts:[
  {role:"art-direction",path:"art-direction.md",sha256:"b9c6bfca9dc050613236dfc1f182fc18e48e7c50ca4458aeebc812632705506d"}
 ]}
];
const checkpoint={request,host:{independentAgents:false},planDigest,evidenceRoot:root,records,currentModelTier:"highest",modelConfirmedByUser:true};
const {value,stderr}=await withMcpClient(async ({request:call})=>{
 const response=await call("tools/call",{name:"apex_orchestration_checkpoint",arguments:{checkpoint}});
 return {result:response.result?.structuredContent??response.result??null,isError:response.result?.isError===true};
});
const out={checkpoint,result:value,stderr};
await fs.writeFile(root+"/checkpoints/art-direction.json",JSON.stringify(out,null,2)+"\n");
process.stdout.write(JSON.stringify({saved:"checkpoints/art-direction.json",result:out.result,stderr},null,2)+"\n");
