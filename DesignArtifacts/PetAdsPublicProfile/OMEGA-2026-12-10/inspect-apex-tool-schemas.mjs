import { withMcpClient } from "/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/.codex/plugins/apex/scripts/lib/mcp-client.mjs";
const {value}=await withMcpClient(async ({request})=>{
 const r=await request("tools/list",{});
 return r.result.tools.filter(t=>["apex_orchestration_checkpoint","prepare_invention_round","analyze_paradigm_genome","evaluate_invention_portfolio","synthesize_invention","plan_invention_implementation","validate_native_ux_contract","validate_motion_contract","validate_behavior_ledger","validate_brand_contract","apex_specialist_plan","apex_specialist_review","apex_implementation_gate","audit_apple_ui_source","plan_visual_validation","plan_purposeful_delight","evaluate_rendered_invention"].includes(t.name));
});
process.stdout.write(JSON.stringify(value,null,2));
