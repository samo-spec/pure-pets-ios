import fs from "node:fs/promises";
import { withMcpClient } from "/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/.codex/plugins/apex/scripts/lib/mcp-client.mjs";
const root="/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS/DesignArtifacts/PetAdsPublicProfile/OMEGA-2026-12-10";
const portfolio=JSON.parse(await fs.readFile(root+"/portfolio.json","utf8"));
const request=JSON.parse(await fs.readFile(root+"/mission-request.json","utf8"));
const concepts=portfolio.concepts.map(c=>({
 id:c.id,
 signature:c.structuralSignature,
 mechanisms:(c.invention?.mechanisms??[]).map(m=>[m.id,m.userBenefit].filter(Boolean).join(" — "))
}));
function experienceJourney(j) {
 const byId=new Map(j.nodes.map(n=>[n.id,n]));
 const edges=j.edges??[];
 const mainPath=[];
 let cursor=j.nodes.find(n=>n.role==="entry")?.id??j.nodes[0]?.id??null;
 const seen=new Set();
 while(cursor&&!seen.has(cursor)) {
  seen.add(cursor);
  const node=byId.get(cursor); if(!node)break;
  mainPath.push(node);
  const edge=edges.find(e=>e.from===cursor&&e.type==="success")??edges.find(e=>e.from===cursor&&e.type==="progress");
  cursor=edge?.to??null;
 }
 return {
  id:"public-profile/"+j.conceptId,
  goal:"Identify the advertiser from a pet-ad card, understand their public identity, and open another public pet advertisement.",
  steps:mainPath.map((node,index)=>({
   id:node.id,
   title:({entry:"Open the pet-ad card",context:"Recognize the advertiser identity",task:"Review the public profile",action:"Open another public pet ad",recovery:"Recover or retry a failed load",completion:"Reach the selected pet-ad detail"}[node.role]??node.role),
   primaryActionVisible:true,
   accessible:true,
   recovery:node.role==="action"?"available":"not-needed",
   nextId:mainPath[index+1]?.id??null
  }))
 };
}
const journeys=portfolio.qualityPacket.journeys.map(experienceJourney);
const {value,stderr}=await withMcpClient(async ({request:call})=>{
 const invoke=async(name,args)=>{const r=await call("tools/call",{name,arguments:args});return {isError:r.result?.isError===true,result:r.result?.structuredContent??r.result?.result??null};};
 const [genome,...experience]=await Promise.all([
  invoke("analyze_paradigm_genome",{genome:{domain:"Pet advertiser identity and public pet-ad discovery",concepts}}),
  ...journeys.map(journey=>invoke("analyze_experience_path",{journey}))
 ]);
 const visual=await invoke("plan_visual_validation",{request:{
  mode:"redesign",
  target:{platform:"ios",hasBaseline:true,requiresBrandAssets:true,requiresArabicEnglish:true,requiresMotion:true},
  capabilities:{imageInspection:true,physicalDeviceCapture:true,brandAssetAccess:true,performanceProfiler:false,accessibilityRuntime:false,motionCapture:false}
 }});
 return {genome,experience,visual};
});
const output={domain:"Pet advertiser identity and public pet-ad discovery",concepts:concepts.map(c=>c.id),genome:value.genome,journeys,experience:value.experience,visual:value.visual,stderr};
await fs.writeFile(root+"/paradigm-genome.json",JSON.stringify(output,null,2)+"\n");
process.stdout.write(JSON.stringify({saved:"paradigm-genome.json",genome:output.genome,experience:output.experience.map(e=>e.result),visual:output.visual.result,stderr},null,2)+"\n");
