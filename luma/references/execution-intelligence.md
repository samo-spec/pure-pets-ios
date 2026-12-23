# LUMA 1.2 — Execution Intelligence

## Purpose

Execution Intelligence closes the gap between an excellent implementation plan and a verified build. It separates task ownership, repository discovery, toolchain selection, command execution and proof. LUMA remains the native product/design authority; FIRECORE remains the Pure Pets backend authority.

## Ownership contract

| Owner result | Required action |
|---|---|
| LUMA_NATIVE | LUMA owns native source, interaction, architecture and native verification. |
| FIRECORE_BACKEND | Invoke pure-pets-firebase-mission-control-v4-sovereign. Backend implementation must stay in Pure Pets Infra/. |
| COORDINATED_LUMA_FIRECORE | FIRECORE freezes server contracts first; LUMA then implements the native consumer. Verify both sides. |
| UNRESOLVED | Stop source changes until the exact owner and repository are identified. |

A path, platform or task summary can establish an ownership signal. If the request contains both native and backend signals, the result is coordinated rather than allowing either specialist to guess the other side's contract.

## MCP tools

### luma_execution_plan

Input request fields:

- projectRoot: required absolute path to the exact repository root.
- platform/domain: ios, ipados, android, backend, firebase, server, or an explicit domain signal.
- mode/kind: audit, review, spec, trace, repair, fix, redesign, invent, and related task classifications.
- summary/taskSummary/changeSummary and paths: bounded task and source-owner hints.
- workspace/xcodeProject/scheme: explicit Xcode target selection when required.
- physicalDeviceId/physicalDeviceConfirmed: physical-device runtime testing only when the user explicitly confirms the device.
- expectedFirebaseProject: exact Firebase project identity expected by the task.
- runtime.nodeVersion/runtime.packageManagerVersion: optional observations from the actual target build shell, never inferred from the MCP server process.
- sourceRevision: current Git commit hash for mutating work; obtain it with git rev-parse HEAD and repeat it in every command receipt.

The tool inspects a bounded set of known manifests and direct project roots. It does not recursively crawl the repository, inspect secrets, invoke a compiler, install packages, change source, execute shell commands or deploy.

### luma_execution_receipt

Input receipt fields:

- plan: the complete plan returned by luma_execution_plan.
- evidenceRoot: absolute directory containing preserved command logs.
- records: one record for each required command, with commandId, exact argv, exact cwd, exitCode, startedAt, completedAt, logPath and logSha256.
- testSummary on test records: tests, passed, failed and skipped, with internally consistent totals and zero failures.

The verifier binds receipts to the plan digest and, when supplied, the exact source revision, exact command arguments and working directories, successful exit codes, strict timestamps, hashed non-symlink logs and unchanged project manifests/lockfiles. It checks observed Node/npm versions against the declared engine ranges. Potential credential/token material in logs blocks verification and is never echoed.

## Toolchain behavior

### Node and Firebase

- Discover package.json from the target root or known Functions package locations.
- Detect npm, pnpm, yarn or bun from the package declaration and lockfile.
- Conflicting lockfiles or a packageManager/lockfile disagreement block execution.
- Read engines.node and engines.npm. The actual target shell must satisfy them before build/test commands run.
- Version discovery commands run before compilation. A known mismatch blocks the plan; an unknown version remains an explicit preflight requirement.
- Dependency installation is not part of the automatic plan. npm install/npm ci may change the dependency tree and require separate user authorization.
- FIRECORE must run the appropriate emulator, rules, contract, concurrency, retry/replay and integration tests. A package build is not live Firebase proof.

### Xcode

- Discover a workspace/project only in the exact target root or its direct child directories.
- Require the actual scheme; never guess one.
- In Pure Pets and user-owned workspaces, collect source evidence only. Leave build and physical-device testing to the user in Xcode GUI. Do not schedule a command-line build or clean.
- For projects that explicitly support command-line builds, keep Xcode’s default DerivedData.
- Do not invent a custom DerivedData path or silently use a simulator.
- Runtime tests require an explicitly confirmed physical device and the execution method permitted by the project.

### Android

- Require the repository's Gradle wrapper and settings file.
- Use wrapper-pinned Gradle/JVM, run tests and assembleDebug; add lint as an optional check.
- Never substitute an arbitrary global Gradle version.

## Adaptive task policy

Focused repair: inspect → identify first violated invariant → patch the owning layer → targeted build/test → affected regression → independent review.

Material invention: retain the existing LUMA process for source-grounded discovery, genuinely different concepts, prototype comparison, synthesis, architecture, implementation and visual review. Execution Intelligence adds toolchain and evidence controls; it does not replace invention.

Read-only audit: no implementation/build/test command is scheduled. Inspection and authority mapping remain read-only.

## Safety and proof boundary

- MCP tools are read-only planners/verifiers. The host executes the returned commands.
- Plans contain argv arrays and cwd, never shell-interpolated command strings.
- No deployment, production write, rules weakening, App Check disabling, secret access or legacy fallback is permitted by this subsystem.
- A plan is not execution. A log is not a test result unless the command receipt and test summary bind it. A structurally valid receipt is not a host-signed execution attestation.
- RECEIPT_VALIDATED means self-reported command records and hashed logs passed structural checks; it does not independently attest that the host executed them. It does not certify a physical device, Firebase emulator/rules, deployed configuration, production readiness, accessibility, performance or independent target review.
- Unrun checks remain BLOCKED/UNVERIFIED. No numeric package score can override that boundary.
