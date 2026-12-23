import { isRecord, hasSubstantiveText } from "../evidence/primitives.mjs";

function luminance(hex) {
  if (typeof hex !== "string" || !/^#[0-9a-f]{6}$/iu.test(hex)) return null;
  const rgb = [1,3,5].map(i => parseInt(hex.slice(i,i+2),16)/255)
    .map(v => v <= 0.04045 ? v/12.92 : ((v+0.055)/1.055)**2.4);
  return 0.2126*rgb[0]+0.7152*rgb[1]+0.0722*rgb[2];
}

const JOURNEY_ROLES = new Set(["entry","context","task","detail","action","recovery","completion"]);
const EDGE_TYPES = new Set(["progress","failure","retry","success","back"]);

function reachable(start, edges) {
  const seen = new Set([start]);
  const pending = [start];
  while (pending.length) {
    const current = pending.pop();
    for (const edge of edges) {
      if (edge.from === current && !seen.has(edge.to)) {
        seen.add(edge.to);
        pending.push(edge.to);
      }
    }
  }
  return seen;
}

// Role-labelled topology deliberately ignores arbitrary node IDs and decorative names.
// This is a conservative structural duplicate check, not a proof of originality.
function assessJourneys(journeys, concepts, bound, issues) {
  if (!Array.isArray(journeys) || journeys.length !== concepts.length || journeys.length < 2 || journeys.length > 12) {
    issues.push("Provide one declared structural journey for each material concept");
    return 0;
  }
  const expected = new Set(concepts.map(c => c.id));
  const seen = new Set();
  const signatures = new Map();
  let accepted = 0;
  for (const journey of journeys) {
    const id = journey?.conceptId;
    if (!expected.has(id) || seen.has(id)) { issues.push("Unknown or duplicate concept journey"); continue; }
    seen.add(id);
    const before = issues.length;
    if (!Array.isArray(journey.nodes) || journey.nodes.length < 4 || journey.nodes.length > 64
      || !Array.isArray(journey.edges) || journey.edges.length < 3 || journey.edges.length > 256) {
      issues.push("Invalid bounded journey: "+id); continue;
    }
    const nodes = new Map();
    for (const node of journey.nodes) {
      if (!isRecord(node) || typeof node.id !== "string" || !node.id.trim() || node.id.length > 128
        || nodes.has(node.id) || !JOURNEY_ROLES.has(node.role) || !bound(node.evidenceIds)) {
        issues.push("Invalid or unbound journey node: "+id); continue;
      }
      nodes.set(node.id, node.role);
    }
    const edges = [];
    const edgeKeys = new Set();
    for (const edge of journey.edges) {
      const key = JSON.stringify([edge?.from,edge?.to,edge?.type]);
      if (!isRecord(edge) || !nodes.has(edge.from) || !nodes.has(edge.to) || !EDGE_TYPES.has(edge.type)
        || edgeKeys.has(key) || edge.from === edge.to) {
        issues.push("Invalid or duplicate journey edge: "+id); continue;
      }
      edgeKeys.add(key);
      edges.push(edge);
    }
    const ofRole = role => [...nodes].filter(([,value])=>value===role).map(([key])=>key);
    const entry = ofRole("entry"), actions = ofRole("action"), recovery = ofRole("recovery"), completion = ofRole("completion");
    if (entry.length !== 1 || !actions.length || !recovery.length || !completion.length) {
      issues.push("Journey requires one entry, action, recovery and completion: "+id); continue;
    }
    const fromEntry = reachable(entry[0],edges);
    if (fromEntry.size !== nodes.size) issues.push("Unreachable journey state (including recovery): "+id);
    for (const action of actions) {
      const forward = edges.filter(e => e.type === "progress" || e.type === "success");
      const progress = reachable(action, forward);
      if (!edges.some(e => e.type === "success" && progress.has(e.from) && completion.includes(e.to))) {
        issues.push("Action lacks explicit forward completion path: "+id+"/"+action);
      }
      const failures = edges.filter(e => e.from === action && e.type === "failure");
      const retry = edges.filter(e => e.type === "retry" || e.type === "progress");
      const recoverable = failures.every(edge => nodes.get(edge.to) === "recovery"
        && retry.some(e => e.from === edge.to && e.type === "retry" && reachable(e.to, retry).has(action)));
      if (!failures.length || !recoverable) issues.push("Every failure needs a recovery and retry path: "+id+"/"+action);
    }
    const signature = JSON.stringify([
      [...nodes.values()].sort(),
      edges.map(e=>JSON.stringify([nodes.get(e.from),e.type,nodes.get(e.to)])).sort()
    ]);
    if (signatures.has(signature)) issues.push("Conservatively detected duplicate journey topology: "+signatures.get(signature)+" / "+id);
    else signatures.set(signature,id);
    if (issues.length===before) accepted++;
  }
  return accepted;
}

// This checks a proposed journey, geometry and declared colors, never rendered pixels or artistic taste.
export function evaluateCreativeQuality(packet, request, strategy, selectedId, concepts = []) {
  const issues = [];
  const metrics = { controls: 0, contrastPairs: 0, lensCoverage: 0, distinctJourneys: 0 };
  const evidence = new Set(request.sourceEvidenceIds);
  const bound = ids => Array.isArray(ids) && ids.length > 0 && ids.length <= 64 && ids.every(id => evidence.has(id));
  if (!isRecord(packet)) issues.push("Missing source-bound Sovereign quality packet");
  else {
    if (!selectedId || packet.conceptId !== selectedId || !bound(packet.evidenceIds)) issues.push("Packet must bind the selected concept and declared source evidence");
    const observations = new Set();
    for (const lens of strategy.creativeLenses) {
      const f = packet.lensFindings?.[lens];
      const observation = typeof f?.observation === "string" ? f.observation.trim().toLowerCase() : "";
      if (f?.status !== "pass" || !hasSubstantiveText(f?.observation,{minimumLength:24,minimumUniqueTokens:5}) || !bound(f?.evidenceIds) || observations.has(observation)) issues.push("Missing, duplicate or unresolved lens: "+lens);
      else { observations.add(observation); metrics.lensCoverage++; }
    }
    if (strategy.profile === "adaptive-invention") metrics.distinctJourneys = assessJourneys(packet.journeys, concepts, bound, issues);
    const c = packet.composition;
    const v = c?.viewport;
    const validViewport = Number.isFinite(v?.width) && Number.isFinite(v?.height) && v.width>0 && v.height>0 && v.width<=10000 && v.height<=10000;
    if (!validViewport) issues.push("Invalid composition viewport");
    const controls = c?.controls;
    if (!Array.isArray(controls) || controls.length<1 || controls.length>128) issues.push("Provide 1..128 simultaneously visible critical controls");
    else {
      const seen = new Set();
      const valid = [];
      for (const r of controls) {
        const ok = isRecord(r) && typeof r.id === "string" && r.id.trim() && !seen.has(r.id)
          && ["primary","secondary"].includes(r.role)
          && [r.x,r.y,r.width,r.height].every(Number.isFinite) && r.x>=0 && r.y>=0 && r.width>0 && r.height>0;
        if (!ok) {issues.push("Invalid or duplicate control geometry");continue;}
        seen.add(r.id);valid.push(r);
        if (validViewport && (r.x+r.width>v.width || r.y+r.height>v.height)) issues.push("Control outside viewport: "+r.id);
        const target = request.platform === "android" ? 48 : 44;
        if(r.width<target || r.height<target) issues.push("Undersized native touch target: "+r.id);
      }
      metrics.controls=valid.length;
      if(valid.filter(r=>r.role==="primary").length!==1) issues.push("Exactly one declared primary action required");
      for(let i=0;i<valid.length;i++)for(let j=i+1;j<valid.length;j++){
        const a=valid[i],b=valid[j];
        if(Math.min(a.x+a.width,b.x+b.width)>Math.max(a.x,b.x)&&Math.min(a.y+a.height,b.y+b.height)>Math.max(a.y,b.y)) issues.push("Critical control overlap: "+a.id+" / "+b.id);
      }
    }
    if(!Array.isArray(c?.textPairs)||c.textPairs.length<1||c.textPairs.length>128) issues.push("Provide 1..128 declared text contrast pairs");
    else for(const pair of c.textPairs){
      const a=luminance(pair?.foreground),b=luminance(pair?.background);
      if(a===null||b===null||typeof pair?.large!=="boolean"){issues.push("Invalid text contrast pair");continue;}
      metrics.contrastPairs++;
      const ratio=(Math.max(a,b)+0.05)/(Math.min(a,b)+0.05);
      if(pair.large && !(Number.isFinite(pair.fontSize) && (pair.fontSize>=24 || (pair.fontSize>=18.67 && pair.bold===true)))) issues.push("Unverified large-text contrast exemption: "+String(pair.id??"unnamed"));
      if(ratio<(pair.large?3:4.5)) issues.push("Insufficient declared contrast: "+String(pair.id??"unnamed"));
    }
  }
  if(strategy.budgetStatus==="INSUFFICIENT_FOR_MATERIAL_EXPLORATION") issues.push("Insufficient budget for material creative exploration");
  return {status:issues.length?"BLOCKED/UNVERIFIED":"ADVISORY_QUALITY_PACKET_COMPLETE",readyForPrototype:issues.length===0,metrics,issues,
    sourceEvidenceResolved:false,reviewerProvenanceVerified:false,renderedQualityVerified:false,targetCertified:false,
    limitations:"Declared journey topology, design geometry, colors and findings only; not observed pixels, independent review, actual native layout or artistic excellence."};
}
