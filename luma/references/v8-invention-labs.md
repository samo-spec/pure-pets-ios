# NextGen V8 — executable creative laboratories

V8 adds **six read-only MCP calls** to the V7 host-model invention pipeline. Values supplied by the caller are *inputs*; the tools do not claim to have observed people, market competitors, rendered pixels, source bytes, or actual animation. All responses keep `targetCertified: false`.

## 1. Experience Physics Lab

Input: `analyze_experience_path({ journey })`. The journey contains `id`, `goal`, and 1–64 ordered `steps`. Each step: `id`, `title`, `primaryActionVisible` (boolean), `accessible` (boolean), `recovery` (`available|missing|not-needed`), optional `nextId` (step id or null). Optional `observations` hold at most 500 `{participantId,completed,durationSeconds,errors}` trial records. Distinct participant ids are required. Output: high-severity affordance/accessibility/recovery warnings, completion fraction, median successful duration, mean errors and honest sample/provenance status. Five observations are the minimum for a *descriptive* sample and never prove causality.

CLI example: `node dist/cli.mjs experience-lab fixtures/v8/journey.json`.

## 2. Paradigm Genome

Input: `analyze_paradigm_genome({ genome })` with `domain` and 2–12 `concepts`. Each concept supplies `id`, a `signature` with `informationTopology`, `dominantRegion`, `navigationFocusModel`, `disclosureStrategy`, `signatureInteraction`, `motionModel`, `stateRecoveryModel`, `adaptationModel`, plus 1–12 `mechanisms` as explicit causal descriptions. Output: pairwise changed structural fields, shared mechanisms and candidate-level divergence. Literal normalization cannot recognize all paraphrases or validate originality against the market. External semantic critique and actual prototypes remain mandatory.

CLI example: `node dist/cli.mjs paradigm-genome fixtures/v8/genome.json`.

## 3. Blind Arena

Prepare with `prepare_blind_arena({brief})` where `brief` has an id, nontrivial private seed, and 2–12 `{id, authorId, artifactSha256}` candidates with distinct artifacts. **Only send the returned `reviewPacket` and independently anonymized assets to reviewers.** Keep `ownerOnlyAssignments` restricted to the experiment organizer. The tool returns both to the invoking organizer and cannot attest blind conditions.

Evaluate with `evaluate_blind_arena({arena})`: `{briefId,blindIds:["A","B"],sampleDesign:"BETWEEN_SUBJECTS"|"COUNTERBALANCED_CROSSOVER",trials:[{blindId,participantId,completed,durationSeconds,errors,sequence?}],critiques:[{blindId,reviewerId,preferred,rationale}]}`. Between-subjects requires at least five roughly balanced unique participants per arm. Counterbalanced crossover is limited to exactly two candidates; every participant must complete both once, one at sequence 1 and one at sequence 2, with at least ten participants and at least five participants assigned to each first-position order. It reports paired completion wins/ties, median duration and error deltas, and order counts. All comparisons remain descriptive: no statistical significance, verified human identity, independent model provenance, causal attribution, or actual creative superiority is established. `comparativeWinner` is a **descriptive completion-rate leader**, not artistic winner. Equal completion rates yield null.

CLI: `arena-prepare` and `arena-evaluate` with matching JSON files.

## 4. Living Art Direction Studio

Input: `review_living_art_direction({trace})`, containing `screenId`, required state/locale/theme arrays, `captures` with `id/state/locale/theme/sha256`, and `mappings` with `elementId/ownerFile/tokenSource/captureId/sourceSha256/region` (normalized `[x,y,width,height]`). Output: missing state/locale/theme combinations (complete cross-product), unreviewed captures, and mapped elements. Paths, hashes and region coordinates are **caller declarations**, not opened bytes. Actual image reading and independent device/reviewer provenance require Visual Lab and Proof.

CLI: `studio-trace <trace.json>`.

## 5. Purposeful Delight Intelligence

Input: `plan_purposeful_delight({interaction})` with `id`, `userOutcome`, `trigger`, `frequency` (`frequent|occasional|rare`), `motion`, `causalBenefit`, `reducedMotionEquivalent`, `nonMotionFeedback`, `interruptible`, `accessibleAlternative`, optional `measurementPlan`. Output: `REVISE_OR_REMOVE` for inaccessible/irreversible/unclear motion, or `CANDIDATE_FOR_USER_TEST` with native obligations. Passing never establishes a delightful or performant experience.

CLI: `delight-plan <interaction.json>`.

## V8 acceptance protocol

1. Start with the authorized target source, brand assets and preserved behavior. V8 Parity, Brand Steward, Native UX and Proof remain the plugin authority, subject to the host project’s existing routing rules.
2. Define the primary user task and at least one falsifiable hypothesis. Never make new backend contracts or silent production writes.
3. Examine structural alternatives with Paradigm Genome, propose a task path, implement only feasible mechanisms with safe recovery and accessibility.
4. Capture real states in Arabic RTL and English LTR; inspect dark/light and large type; use Living Studio to find mapping coverage gaps.
5. Ask an *external* organizer to run blind reviews, independently anonymize artifacts, and record task observations and failures before unblinding.
6. Review without invented numeric perfection. Synthetic passing tests, reviewer-name strings and uploaded screenshots cannot substitute for signed native target evidence.

`npm run evals:v8` executes **43 synthetic adversarial checks** of these invariants. `npm run evals:v10` executes **41 computational checks**. Neither suite invokes an external model, independent human study, renderer, or physical device; those remain separate conditional gates.
