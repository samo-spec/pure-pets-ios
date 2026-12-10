import {spawn} from "node:child_process";
import readline from "node:readline";
import {readFile,writeFile} from "node:fs/promises";
const root="/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS/DesignArtifacts/PetPassport/OMEGA-2026-12-10/two-screen-identity-share";
const plugin="/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/.codex/plugins/apex";
const child=spawn(process.execPath,[plugin+"/dist/server.mjs"],{cwd:plugin,stdio:["pipe","pipe","pipe"]});
const pending=new Map();let seq=0;let stderr="";
child.stderr.on("data",c=>stderr+=c.toString());
const lines=readline.createInterface({input:child.stdout,crlfDelay:Infinity});
lines.on("line",line=>{try{const r=JSON.parse(line);const w=pending.get(r.id);if(w){pending.delete(r.id);clearTimeout(w.timer);r.error?w.reject(new Error(JSON.stringify(r.error))):w.resolve(r);}}catch(e){}});
function request(method,params={}){const id=++seq;return new Promise((resolve,reject)=>{const timer=setTimeout(()=>{pending.delete(id);reject(new Error("Timed out: "+method+"\n"+stderr));},60000);pending.set(id,{resolve,reject,timer});child.stdin.write(JSON.stringify({jsonrpc:"2.0",id,method,params})+"\n");});}
try{
 await request("initialize",{protocolVersion:"2025-06-18",capabilities:{},clientInfo:{name:"pet-passport-omega-implementation-gate",version:"1.0.0"}});
 child.stdin.write(JSON.stringify({jsonrpc:"2.0",method:"notifications/initialized",params:{}})+"\n");
 const checkpoint=JSON.parse(await readFile(root+"/checkpoint-input.json","utf8"));
 const portfolio=JSON.parse(await readFile(root+"/portfolio.json","utf8"));
 const synthesis=JSON.parse(await readFile(root+"/synthesis.json","utf8"));
 const result=await request("tools/call",{name:"apex_implementation_gate",arguments:{checkpoint,portfolio,synthesis}});
 const body=result.result?.structuredContent??result.result?.content??result.result;
 await writeFile(root+"/implementation-gate.json",JSON.stringify(body,null,2)+"\n");
 process.stdout.write(JSON.stringify(body,null,2)+"\n");
}catch(e){console.error(e.stack);process.exitCode=1;}finally{child.stdin.end();setTimeout(()=>child.kill("SIGTERM"),1000);}
