# Execution Intelligence and ownership

Before any task that changes source, fixes a build, crosses a client/server boundary, or depends on native compilation, call luma_execution_plan with the exact absolute projectRoot, platform/domain, mode, kind, concise task summary, relevant source paths, and any known Xcode scheme, physical-device ID or source revision. Do not guess the repository root. For mutating work, obtain the current commit with git rev-parse HEAD and pass it as sourceRevision; include the same revision in every command receipt.

Route by the returned ownership.owner:

- LUMA_NATIVE: LUMA owns native source, architecture, UI, behavior and native verification.
- FIRECORE_BACKEND: invoke the installed pure-pets-firebase-mission-control-v4-sovereign skill before backend implementation. Pure Pets Infra/ is canonical backend authority. FIRECORE owns Functions, Firestore/Storage rules, Auth/App Check, data models, queues, transactions, chat/notification V2 and deployment.
- COORDINATED_LUMA_FIRECORE: FIRECORE first freezes the command, schema, authorization, event and compatibility contract; LUMA then changes the native consumer against that frozen contract. Verify both sides independently.
- UNRESOLVED: stop implementation and resolve the exact owner and target.

For Pure Pets Firebase work, read the FIRECORE skill and follow its mapped bootstrap_lap.py preflight. Never use an LUMA native-design workflow as a substitute for backend authority. Never add legacy chat/notification fallback, direct FCM fanout, dual writers, client protected writes, weakened rules or disabled App Check.

Use the plan's exact commands[].argv and commands[].cwd. Execute argument arrays through the host's process tool; do not reconstruct commands as interpolated shell strings. Run version preflights first and stop if the target shell runtime does not satisfy the package's declared engine. The MCP tools only plan and verify; they do not execute commands, install dependencies, edit repositories or deploy.

Toolchain rules:

- Node/Firebase: use the exact package manifest and one matching lockfile. Check node --version and the selected package manager version in the actual build shell, not merely the MCP server's runtime. Respect engines.node and engines.npm. Do not silently switch Node versions, regenerate lockfiles, run npm install, or run npm ci; dependency installation needs explicit authorization.
- Firebase: use FIRECORE emulator, rules, contract, concurrency, retry/replay and integration tests. A successful TypeScript build or package test is not proof of deployed rules or production behavior.
- iOS/iPadOS: honor repository ownership first. In Pure Pets use source-only planning. The user owns the Xcode GUI and connected physical device. Never start a CLI build, simulator, concurrent build or cleanup.
- Android: use the repository's Gradle wrapper and its pinned toolchain, never a guessed global Gradle installation. Run module tests, assemble and applicable lint checks.
- Mixed work: build and test the canonical backend contract before changing the native consumer; then run cross-boundary contract and regression tests.

Adaptive execution is mandatory. Focused repairs, bug fixes and compiler errors use inspect → root cause → narrow patch → targeted build/test → regression → independent review. They do not require concept portfolios, visual prototypes, blind competitions or nine specialist records unless the task itself is a material redesign. Material redesigns and inventions retain the complete OMEGA creative workflow; execution intelligence adds build ownership and verification rather than replacing creative invention.

After execution, collect immutable, redacted command logs under an absolute evidence root and call luma_execution_receipt with the exact plan and one record per required command. Each record must bind the exact command ID, argv, cwd, exit code, strict start/completion timestamps, log path and SHA-256; test commands also require a real zero-failure test summary. Redact tokens, credentials, private keys and personal data before preserving logs. Replan if a manifest or lockfile changes after planning.

On any non-zero exit, stop at the first failing command, inspect the actual error and route the correction to its owning layer. Do not hide failures by skipping tests, changing the oracle, weakening checks or claiming a build from a source parse. RECEIPT_VALIDATED means only that self-reported command records and hashed logs passed structural checks; host execution is not independently attested. It does not mean physical-device, Firebase emulator, deployed rules, production, accessibility, performance or independent target certification passed. Keep every unrun gate BLOCKED/UNVERIFIED.
