import path from "node:path";
import { planLumaMission } from "./luma.mjs";
import { decodePng, isUniformImage, perceptualHash, hammingDistanceHex } from "../analyzers/image-metrics.mjs";
import { hasText, isRecord, isSha256, readRegularFile, sha256Bytes, sha256Canonical } from "../evidence/primitives.mjs";

const stage = (id, tier, purpose, required, agent = false) => ({ id, tier, purpose, required, agent });
const blocked = (errors) => ({ valid: false, status: "BLOCKED/UNVERIFIED", errors, targetCertified: false, implementationAuthorized: false, readOnly: true });

/** @param {any} request @param {any} host */
export function planOrchestration(request, host) {
  if (!isRecord(host) || typeof host.independentAgents !== "boolean") return blocked(["Declare host.independentAgents after observing available host tools."]);
  const mission = planLumaMission(request);
  if (!mission.valid || !("strategy" in mission) || !("request" in mission)) return blocked(mission.errors ?? ["Invalid native mission."]);
  const strategy = mission.strategy;
  const material = strategy.profile === "adaptive-invention";
  const readOnly = ["review", "audit", "spec"].includes(mission.request.mode);
  const phases = [
    stage("inspect", "inspection", "Capture source authority, target revision, owner chain and preserved behavior; extract facts without design decisions.", {"source-snapshot":1,"behavior-ledger":1}),
    stage("context", "highest", "Validate inspection against the actual source; resolve missing critical contracts, first-principles task and acceptance criteria.", {"context-validation":1,"acceptance-criteria":1}),
  ];
  if (material) {
    phases.push(
      stage("explore", "highest", "Generate genuinely different task architectures in isolated contexts, then run inherited adaptive invention rounds.", {concept:strategy.minimumConcepts}, true),
      stage("art-direction", "highest", "Explore product-specific visual language, optical hierarchy, expressive accessible typography and interaction mechanisms.", {"art-direction":1}),
      stage("prototype", "highest", "Render every competing concept at a common viewport; compare actual images before writing production source.", {prototype:strategy.minimumConcepts}),
      stage("competition", "highest", "Blind and adversarial comparison against usability, originality, accessibility, feasibility and contract vetoes.", {"comparative-review":1}, true),
      stage("synthesis", "highest", "Select and synthesize the strongest coherent direction; record rejected alternatives and exact visual and motion specification.", {"design-spec":1,"selection-record":1}),
    );
  } else {
    phases.push(stage("bounded-analysis", "highest", "Respect scope and exact parity; select the narrowest correction or review, not a new composition.", {"decision-record":1}));
  }
  if (!readOnly) {
    phases.push(
      stage("architecture", "highest", "Resolve real native ownership seams, states, motion, integration, performance and security constraints.", {"implementation-contract":1}),
      stage("implementation", "highest", "Implement only the selected authorized scope and preserve source/backend contracts.", {"source-diff":1}),
      stage("execute", "inspection", "Run the already-defined build, tests and runtime capture without making design or code decisions.", {"build-log":1,"test-log":1,"runtime-capture":1}),
      stage("evaluate", "highest", "Review actual native results independently against the acceptance criteria; log specific defects and uncertainty.", {"independent-review":1}, true),
      stage("refinement", "highest", "Correct findings within the inherited correction budget; re-run affected gates for each new revision.", {"correction-ledger":1,"current-test-log":1}),
    );
  } else {
    phases.push(stage("evaluate", "highest", "Review and report source-bound findings, preserving read-only scope.", {"independent-review":1}, true));
  }
  phases.push(stage("handoff", "highest", "Report evidence, unresolved gates and proof boundaries. Never turn a synthetic fixture or a model claim into target certification.", {"handoff-report":1}));
  const body = {
    identity: "luma", schemaVersion: 1, request: mission.request, host: { independentAgents: host.independentAgents },
    material, readOnlyMission: readOnly, phases,
    bounds: { minimumConcepts:strategy.minimumConcepts, maximumConcepts:strategy.maximumConcepts, minimumRounds:strategy.minimumRounds, maximumRounds:strategy.maximumRounds, maximumCorrectionPasses:strategy.maximumCorrectionPasses },
  };
  return {
    ...body, valid:true, planDigest:sha256Canonical(body), targetCertified:false, implementationAuthorized:false, readOnly:true,
    agentPolicy:host.independentAgents ? "HOST_DISPATCH_REQUIRED; record distinct agent contexts and independent critic IDs." : "SEQUENTIAL_FALLBACK; no claim of independent execution or independent proof.",
    modelPolicy:"Manual user-confirmed switch between inspection and highest available model/reasoning. Mechanical collection only on inspection tier. Model declarations are not host attestation.",
    prototypePolicy:"Material work requires real, distinct, nonuniform PNG renders; unavailable renderer blocks the prototype checkpoint, not permission to fake evidence.",
    proofBoundary:"This plan and byte-bound checkpoints do not establish model identity, agent independence, aesthetic merit or target certification. Inherited signed proof remains mandatory.",
    errors:[],
  };
}

/** @param {any} input */
export async function verifyOrchestrationCheckpoint(input) {
  if (!isRecord(input)) return blocked(["Checkpoint input must be an object."]);
  const plan = planOrchestration(input.request, input.host);
  if (!plan.valid || !("phases" in plan)) return plan;
  if (input.planDigest !== plan.planDigest) return blocked(["Plan digest is stale or mismatched. Replan after any mission change."]);
  if (typeof input.evidenceRoot !== "string" || !path.isAbsolute(input.evidenceRoot) || input.evidenceRoot.length>8192) return blocked(["Absolute bounded evidenceRoot required."]);
  if (!Array.isArray(input.records) || input.records.length>plan.phases.length) return blocked(["Records must be a contiguous, bounded phase prefix."]);
  const errors = [], paths = new Set(), digests = new Set(), conceptIds = new Set(), prototypeIds = new Set();
  const creatorIds = new Set(), criticIds = new Set(), prototypePixels = new Set(), conceptDigests = new Map();
  const prototypeHashes = new Map(), similarPrototypes = [];
  let prototypeViewport = "";
  let bytes = 0;
  for (const [index, record] of input.records.entries()) {
    const phase = plan.phases[index];
    if (!isRecord(record) || record.phase!==phase.id || record.planDigest!==plan.planDigest) {
      errors.push("Out-of-order or foreign phase record at index "+index); break;
    }
    if (record.modelTier!==phase.tier || record.modelConfirmedByUser!==true) errors.push(phase.id+": wrong model tier or missing user confirmation.");
    if (phase.agent) {
      const expected = plan.host.independentAgents ? "independent" : "sequential";
      if (record.agentMode!==expected) errors.push(phase.id+": agent execution mode does not match observed capabilities.");
      if (expected==="independent") {
        const ids=record.agentIds;
        if (!Array.isArray(ids) || ids.length<(phase.id==="explore"?2:1) || ids.length>12 || new Set(ids).size!==ids.length || ids.some(id=>!hasText(id,128))) errors.push(phase.id+": distinct bounded agent IDs are required.");
        else for (const id of ids) {
          if (phase.id==="explore") creatorIds.add(id);
          else {
            if (creatorIds.has(id) || criticIds.has(id)) errors.push(phase.id+": reviewer context reused across creation/review.");
            criticIds.add(id);
          }
        }
      } else if (!hasText(record.fallbackReason,2048)) errors.push(phase.id+": document why independent dispatch was unavailable.");
    }
    if (!Array.isArray(record.artifacts) || record.artifacts.length>16) {
      errors.push(phase.id+": bounded artifact references required."); continue;
    }
    const counts = new Map();
    for (const artifact of record.artifacts) {
      if (!isRecord(artifact) || !Object.hasOwn(phase.required,artifact.role) || !hasText(artifact.path,1024) || !isSha256(artifact.sha256)) {
        errors.push(phase.id+": malformed or unexpected artifact."); continue;
      }
      if (paths.has(artifact.path) || digests.has(artifact.sha256)) { errors.push(phase.id+": reused artifact bytes or path."); continue; }
      paths.add(artifact.path); digests.add(artifact.sha256);
      try {
        const file=await readRegularFile(input.evidenceRoot,artifact.path,{maximumBytes:8*1024*1024});
        bytes+=file.bytes;
        if (bytes>64*1024*1024) return blocked(["Checkpoint exceeds 64 MiB evidence limit; use bounded artifacts."]);
        if (!file.bytes || file.sha256!==artifact.sha256) throw new Error("Empty or stale bytes.");
        if (artifact.role==="concept" || artifact.role==="prototype") {
          if (!hasText(artifact.candidateId,128)) throw new Error("Candidate ID required.");
          const ids=artifact.role==="concept"?conceptIds:prototypeIds;
          if (ids.has(artifact.candidateId)) throw new Error("Duplicate candidate ID.");
          if (artifact.role==="concept") {
            const concept=JSON.parse(file.buffer.toString("utf8"));
            if (!isRecord(concept) || concept.id!==artifact.candidateId) throw new Error("Concept JSON must use the matching candidate ID.");
            conceptDigests.set(artifact.candidateId,sha256Canonical(concept));
          }
          if (artifact.role==="prototype") {
            if (!conceptIds.has(artifact.candidateId)) throw new Error("Prototype has no matching concept.");
            if (file.buffer.length<24 || file.buffer.readUInt32BE(16)*file.buffer.readUInt32BE(20)>10_000_000) throw new Error("Invalid or oversized prototype dimensions.");
            const image=decodePng(file.buffer);
            if (image.width<100 || image.height<100 || isUniformImage(image)) throw new Error("Prototype is too small or uniform.");
            const viewport=image.width+"x"+image.height;
            if (prototypeViewport && viewport!==prototypeViewport) throw new Error("Prototype viewport differs from other candidates.");
            prototypeViewport=viewport;
            const pixelDigest=sha256Bytes(image.pixels);
            if (prototypePixels.has(pixelDigest)) throw new Error("Duplicate decoded prototype pixels.");
            prototypePixels.add(pixelDigest);
            const fingerprint = perceptualHash(image);
            for (const [other,hash] of prototypeHashes) {
              const distance = hammingDistanceHex(hash,fingerprint);
              if (distance <= 6) similarPrototypes.push({ candidates:[other,artifact.candidateId],distance,
                review:"Compare the visible action, reading order and recovery. Merge cosmetic variants or document an actual behavioral difference." });
            }
            prototypeHashes.set(artifact.candidateId,fingerprint);
          }
          ids.add(artifact.candidateId);
        }
        counts.set(artifact.role,(counts.get(artifact.role)??0)+1);
      } catch (error) { errors.push(phase.id+": "+artifact.path+": "+String(error instanceof Error?error.message:error)); }
    }
    for (const [role, minimum] of Object.entries(phase.required)) if ((counts.get(role)??0)<minimum) errors.push(phase.id+": missing "+role+" evidence (minimum "+minimum+").");
    if (phase.id==="explore" && conceptIds.size>plan.bounds.maximumConcepts) errors.push("Concept count exceeds inherited budget.");
    if (phase.id==="prototype" && (prototypeIds.size!==conceptIds.size || [...conceptIds].some(id=>!prototypeIds.has(id)))) errors.push("Every competing concept needs a distinct rendered prototype.");
  }
  if (errors.length) return blocked(errors);
  const nextPhase=plan.phases[input.records.length]??null;
  const modelReady=nextPhase===null || (input.currentModelTier===nextPhase.tier && input.modelConfirmedByUser===true);
  return {
    valid:true, status:nextPhase===null?"WORKFLOW_RECORD_COMPLETE":modelReady?"NEXT_PHASE_READY":"AWAIT_MODEL_SWITCH",
    planDigest:plan.planDigest, requestDigest:sha256Canonical(plan.request), verifiedRecords:input.records.length, verifiedArtifacts:paths.size, candidateIds:[...conceptIds].sort(), conceptDigests:Object.fromEntries(conceptDigests), material:plan.material,
    similarPrototypes, nextPhase, modelSwitchRequired:!modelReady, readyForImplementationReview:modelReady&&nextPhase?.id==="implementation",
    declaredAgentMode:plan.host.independentAgents?"independent":"sequential", agentIndependenceVerified:false, modelIdentityVerified:false,
    targetCertified:false, implementationAuthorized:false, readOnly:true, errors:[],
    proofBoundary:"Current artifact hashes and structural workflow records only. Independent signed native proof and authorization remain separate.",
  };
}
