# LUMA — MAX correction and evidence contract

This is a read-only contract, not autonomous creative execution. Use the host's real source, rendering, native build, measurement and reviewer capabilities. Do not fabricate any of them.

## 1. Planning and divergence

For material redesign/invention, use the inherited invention request with profile MAX and supported mode/kind, risk and budget. plan_invention_strategy incorporates plan_supreme_intelligence. Its six work packets and ten dimensions define concrete deliverables. Treat numeric concept count as a floor, not proof of novelty. Compare genuinely different interaction and recovery mechanisms; don't use styling variants or invented external references. Narrow repair is not speculative redesign.

## 2. Bound planning packet

Construct a portfolio containing request, concepts, selection, explorationLog, qualityPacket and supremePacket. Use the exports supremeRequest and supremePortfolioDigest in src/core/supreme-intelligence.mjs to create the same simplified request and exact canonical portfolio binding. The packet contains:

- request: target, mode (the inherited request.kind), risk, budgetMinutes.
- concepts: id, hypothesis and falsifier (exact inherited invention.hypothesis and falsificationTest), signature (taskModel = navigationFocusModel, topology = informationTopology, interaction = signatureInteraction, recovery = stateRecoveryModel).
- rounds: number, conceptIds, discovery, challenge. Round IDs match the inherited log.
- selectedId, rejections: id, reason (match selected and rejected concepts exactly).
- findings: six division rows (invention, art, human-experience, native-engineering, correction, independent-proof), each division, status, observation, artifactPath, artifactSha256.
- comparisons: at least two distinct real external comparison artifacts for material work, each reference, differentiator, artifactPath, artifactSha256. This is comparative evidence, not universal originality.
- sourceSnapshot: evidenceId, artifactPath, artifactSha256 for every inherited source evidence ID, captured baseline bytes.
- authorId, reviewerId, openDefects (empty only when planning defects are resolved).
- binding: scopeSha256 = supremeScopeDigest(packet), targetScopeSha256 = supremeTargetDigest(packet), portfolioSha256 = supremePortfolioDigest(portfolio). The scope digest excludes binding; target scope is stable for the same captured baseline and target.

Artifact paths are normalized relative paths under the absolute evidence root. Different evidence roles require different paths and digests. assess_supreme_intelligence verifies structure; pass evidenceRoot to verify actual file bytes. An unchanged hash string alone is not authentication. A new baseline starts a new target scope. A revision of the same candidate task uses the same baseline snapshot but may have a revised portfolio.

plan_invention_implementation({portfolio,synthesis,evidenceRoot}) verifies MAX file bytes before granting advisory directImplementation. Source authorization and all inherited workflow/verification rules remain in force.

## 3. Upgrade, review, test, evaluate

Use a real independent reviewer to assess every dimension and record a cycle report. Ten dimension IDs and obligations are returned by plan_supreme_intelligence. Each dimension row contains id, integer score 0–100, observation, defects [{severity: critical|major|minor, description}], evidenceIds (the exact keys of the dimension's required artifacts from SUPREME_EVIDENCE_REQUIREMENTS). Require >=97 in each dimension and no major/critical defect. Scores are independent target-specific judgments; never generate self-scores to pass a gate.

Report fields: schemaVersion "12.0", synthetic false (true only in tests), policyPath, generatedAt (canonical ISO), target (exact host expectedTarget), packetSha256 (canonical whole packet), iteration (positive integer), previousCycle (null at 1, else {path,sha256} for preceding signed report), implementationOwnerId, nativeRunnerId, reviewerId, dimensions, artifacts, attestations. Every artifact row contains id, path, sha256. Required artifact IDs: design-portfolio (actual full eligible MAX portfolio JSON), review-record, comparative-study, originality-comparison, baseline-render, candidate-render (real nonuniform PNGs), accessibility-runtime, native-build, native-tests, engineering-profile, motion-runtime, cross-screen. Native build/test records bind tool (gradle for Android, xcodebuild for iOS/iPadOS), platform, deviceId, candidateSha256, exitCode; native-tests also passed, failed, skipped. Engineering profile uses inherited performance metrics schema and includes primary-task, navigation and stress scenario IDs. Use actual measured evidence. These normalized records are not device execution by the plugin.

Host trust purpose supreme-target is separate from legacy target certification. It requires a physically connected supported native device. expectedTarget.subjectSha256 must equal targetScopeSha256, promptSha256 must equal sha256Canonical(packet.request), and the repository worktree SHA must identify the candidate. Host-owned config (outside evidence root) must anchor trust policy, expected signers and expected target. The three role attestations implementation, native-runner, proof sign supremeCycleStatement(report) under domain luma/supreme-cycle using the established Ed25519 format. The proof principal cannot be the author, implementer or native runner. Do not mint reviewer credentials inside the delivery workflow. Signatures and report must be fresh.

Call assess_supreme_intelligence({packet,evidenceRoot,cyclePath}) or CLI supreme-verify with the same JSON. If scores fall below 97 or major/critical defects remain, the next action is UPGRADE_REVIEW_TEST_EVALUATE_AGAIN; preserve prior signed review, correct concrete findings, rerun native tests and profile, re-render and obtain a new independent review. Missing/stale evidence blocks; no synthetic review qualifies. A successful threshold is target-specific and does not replace the inherited 1000-point category certificate or establish universal artistic superiority. No plugin can force a host model to perform more reasoning than the host offers.

### Structured observations (mandatory, not opaque text)
The final reviewer must inspect actual evidence, not only hash a prose statement. Each of these JSON documents binds candidateSha256 to the current host worktree:
- comparative-study: baselineRenderSha256, candidateRenderSha256, taskIds, trials with taskId, participantId, counterbalanced order (baseline-first/candidate-first), baseline and candidate {completed,durationMs,errors}. Minimum five paired participants per task and balanced order. Candidate completion and errors must not regress; median matched duration must not worsen by over 10%. At least one observed material gain: 10-point completion-rate improvement, 0.2 fewer errors per participant, or 10% faster paired median. This is descriptive observed-sample evidence, not statistical significance or universal superiority.
- originality-comparison: references [{sha256,differentiator}] matching every actual comparison artifact, transplantTest, falsifier.
- review-record: baselineRenderSha256, candidateRenderSha256, findings with all ARTISTIC_LENSES IDs, status, observation, correction, normalized candidate region {x,y,width,height}. Require distinct observations and passing findings; subjective artistic judgment comes from the independent reviewer.
- accessibility-runtime and motion-runtime: deviceId, platform, checks [{id,passed,observation}]. Require the exact runtimeObservationIds(platform,kind) set, distinct observations and no failed checks. These are signed normalized observations, not hidden device execution.
- cross-screen: roles (semantic role to authorized token), screens [{id,sourcePath,sourceSha256,tokens}], at least two distinct screens, matching role maps and actual source hashes containing the mapped tokens. This is source consistency evidence, not a complete proof of runtime use or cross-platform parity.
