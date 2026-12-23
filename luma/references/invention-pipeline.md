# Executable V8 invention contract

The current host reasoning model performs invention and qualitative criticism. This dependency-free plugin produces task-specific reasoning packets, checks structured decisions, composes compatible mechanisms, and binds review records to actual files. It contains no hidden model API, renderer, device driver, credentials, or numeric artistic judge.

## Request and strategy

`plan_invention_strategy({request})` accepts the following brief. Use actual source references and observed host capabilities. The declaration guides planning; it is not availability or execution evidence.

```json
{
  "target": "Sources/Care/CareTimelineView.swift",
  "domain": "Companion animal care scheduling",
  "purpose": "Help a household coordinate recurring pet care without duplicate completion.",
  "primaryOutcome": "Complete the next due care task with clear household ownership and safe undo.",
  "mode": "redesign",
  "kind": "redesign",
  "risk": "medium",
  "uncertainty": "high",
  "budgetMinutes": 30,
  "constraints": ["Preserve source-owned state, Arabic RTL, English LTR, and accessibility."],
  "preservedContracts": ["Existing identifiers, routes, permissions, writes and audit events remain unchanged."],
  "sourceEvidenceIds": ["care-source"],
  "capabilities": {
    "modelReasoning": true,
    "imageInspection": false,
    "renderer": false,
    "nativeBuild": false,
    "deviceRuntime": false
  }
}
```

Kinds are repair, polish, redesign, invent; risk/uncertainty are low, medium, high. Seven existing modes remain supported. Budget is 1–480 minutes and bounds exploration rather than authorizing tool execution. A repair may use one idea. Material invention starts with two structurally distinct possibilities and can expand to twelve across at most five rounds, according to uncertainty and budget. Focused review/audit/animate and behavior-only repair refactors use their existing contracts without speculative concepts.

`prepare_invention_round({request,round,priorDiscoveries})` returns a model execution packet. Execute its questions using the available host model; retain only concrete decisions, discoveries, and tradeoffs. The returned `automaticModelCall` is always false. It cannot generate or inspect an idea by itself.

## One interoperable portfolio

`evaluate_invention_portfolio({portfolio})` accepts:

```text
portfolio = { request, concepts, selection, explorationLog }
explorationLog[] = { round, conceptIds, marginalValue: high|low|none,
                     unresolvedQuestions: string[], rationale }
```

Concepts retain the Creative Director fields, structuralSignature and antiGenericity described in its creative contract. The standalone portfolio evaluator needs id, name, eight substantive structuralSignature decisions, and invention. A full Creative direction continues to require composition, interaction, state, typography, material, accessibility, localization, migration and other existing art-direction fields. Add:

```text
concept.invention = {
  hypothesis, counterfactual, crossDomainTransfer, falsificationTest,
  mechanisms: [{
    id, userBenefit, nativePrimitive, integrationSeam,
    stateOwner, navigationOwner, availability, fallback, validation,
    sourceEvidenceIds: string[], requiresNewBackend: boolean,
    incompatibleWith: string[]
  }],
  feasibility: {
    status: feasible|risky|unverified|infeasible,
    deploymentCompatibility, performance, stateAndConcurrency,
    accessibilityAndRtl, rollback
  }
}
```

Mechanisms are bounded to eight per concept. Availability and feasibility are reasoned hypotheses until source/build/runtime evidence establishes them. Backend-changing mechanisms require separately authorized backend work and cannot become eligible under this preserved-contract pipeline. Replan after an explicit contract change rather than silently broadening scope.

Selection uses the existing independent qualitative Creative assessment:

```text
selection = {
  creativeAuthorId, assessmentReviewerId, implementationOwnerId,
  criteriaFrozenBeforeConcepts: true,
  assessments: [{ conceptId, dimensions: {
    taskClarity, productDnaFit, informationArchitecture, visualHierarchy,
    typographyCraft, colorMaterialIconography, nativeAppleBehavior,
    interactionDelight, accessibilityRtlResilience, reachableStateCompleteness,
    motionMeaning, animationCraft, performanceFeasibility, migrationSafety,
    antiGenericity, longTermProductLeverage
  }}],
  selectedConceptId,
  rejectedConcepts: [{conceptId,rationale}], rationale
}
each dimension = {status: pass|fail|unverified, evidenceIds, observation}
```

Every concept is assessed once. The reviewer differs from creative and implementation owners. IDs alone do not authenticate that reviewer; `judgmentProvenanceVerified` remains false. Numeric self-scores are rejected. Hard gates cannot be traded for an average score. A reviewer makes the comparative selection and explains every rejection; deterministic code never ranks artistic excellence.

Each sequential round introduces known new concept IDs. The log accounts for every retained alternative. `readyForImplementation` requires a valid, independently eligible selection, no unresolved questions, and either diminishing marginal value or the cost boundary. If a promising alternative could resolve an uncertainty, explore again within bounds. Exhausted budgets return STOP_WITH_UNRESOLVED_GATES when no safe selection exists. Do not treat `valid` as convergence or certification.

Conventional-pattern detection returns STATIC_HINT observations from a small illustrative English motif lexicon; it does not recognize every style or language. Qualitative criticism remains responsible for broader novelty assessment. It inspects proposed treatment, not anti-goals. Native lists, cards, familiar gestures and materials can be useful; their mere presence never proves genericity. Model/human criticism must judge domain fit, transplantability, usefulness, visual authorship and novelty tax.

## Synthesis and direct implementation

`synthesize_invention({portfolio,synthesis})` and `plan_invention_implementation({portfolio,synthesis})` accept:

```text
synthesis = {
  baseConceptId,
  contributions: [{conceptId,mechanismId,compatibilityRationale}],
  coherenceReview: {reviewerId,status: pass,observation}
}
```

Use the selected concept as the task model. Contributions must come from eligible concepts, include the base, remain compatible, and preserve one state/navigation owner. `incompatibleWith` can name mechanism IDs or conceptId/mechanismId keys. The comparative reviewer checks coherence. The implementation plan carries integration seams, native primitives, availability/fallback, source IDs, preserved contracts, native UX/motion obligations, and validation gaps. Studio implements the actual source within user and repository authority.

For a full schema-8 Creative direction add `invention: {request,explorationLog}` at the top level and `invention` to each concept. Reuse the same concepts and selection; do not create a second parallel concept record. The request must match scope, source evidence, purpose and primary outcome. Direction/source/visual bundle validation and Studio consume that adaptive result. The legacy direction shape without invention retains its previous strict compatibility validation for existing integrations.

Source-safe authoring and final certification have separate gates. Unknown permissions, data authority or essential ownership block dependent changes. An unavailable capture path or unsigned review stays UNVERIFIED while authorized implementation may continue. Source bytes, product correctness, rendered appearance and target certification are different evidence classes.

## Rendered creative evaluation

`evaluate_rendered_invention({evidenceRoot,bundlePath,portfolioPath})` reads the real Visual Review Bundle and portfolio, verifies image integrity and measurements, and returns a reviewPacket. Use an available image-capable model or human to open the listed files and inspect actual pixels. Do not infer artistic quality from entropy, contrast, hashes, or source.

Save a review JSON and call again with reviewPath:

```text
review = {
  visualBundleSha256, portfolioSha256, selectedConceptId,
  reviewerId, method: host-model-image-inspection|human-image-inspection,
  dimensions: {
    originality, productRelevance, composition, typography, colorAndNoise,
    legibility, visibleAffordances, brandCoherence,
    responsiveAdaptation, implementationFidelity
  }
}
each dimension = {
  status: pass|fail|unverified, observation, correction,
  regions: [{captureId,x,y,width,height}]
}
```

Regions use normalized coordinates inside verified captures. Every dimension cites candidate pixels, and the combined critique covers every candidate capture. State what to retain even when no correction is needed. Reviews bind to current file hashes and selected direction; changed artifacts invalidate them. `advisoryReady` means structurally valid qualitative findings all passed. It does not establish reviewer provenance or native target certification. Failed/unverified judgments remain actionable findings without pretending a deterministic metric assessed their truth.

Still images cannot verify gesture response, VoiceOver, motion quality, interruption, or native performance. Those need authorized runtime evidence. The existing Proof skill retains external host trust, signer independence, freshness, native device, behavior, brand, source and permission boundaries. No invention tool returns targetCertified true.

## Reproducible examples and CLI

`fixtures/invention/` contains explicitly synthetic package-evaluation inputs. They exercise contracts, not target design quality. Examples:

```sh
node dist/cli.mjs invention-strategy fixtures/invention/request.json
node dist/cli.mjs invention-evaluate fixtures/invention/portfolio.json
node dist/cli.mjs invention-implement fixtures/invention/implementation-input.json
```

The six invention MCP tools are read-only. The host performs model reasoning, source authoring, rendering and file saving through its separately available, authorized tools.
