# Project Brain Governance

## 1. Authority Order

When two sources conflict, use this order for the affected concern:

1. **Live executable/security source** — current source code, Firestore/Storage rules, indexes and runtime configuration.
2. **Tests and CI contracts** — executable evidence of intended behavior.
3. **Platform hard invariants** — root `AGENTS.md` and this governance document.
4. **Repo-local architecture authority** — repo `AGENTS.md`, approved design-system/command-center contracts and architecture docs.
5. **Canonical memory** — verified source-referenced claims under `canonical-memory/`.
6. **Generated/derived maps** — feature, symbol, dependency or route maps.
7. **Historical handoffs/audits/conversations** — context only; never current authority by themselves.

Concern-specific authority:

- Firebase schema, rules, functions, storage, indexes, payments/order lifecycle and server authorization: **pure-pets-infra wins**.
- Default consumer UX/behavior parity: **pure-pets-ios is the reference**, unless a platform-specific contract intentionally differs.
- Console shell/navigation/workspace anatomy: **pure-pets-command-center** in Console is the local authority.
- Repo-local instructions may tighten platform rules; they may not silently weaken security, audit, permission or approval boundaries.

## 2. Context Loading Protocol

Agents must use progressive disclosure instead of full-repository rediscovery.

### Tier A — Bootstrap

Load only:
- root `AGENTS.md`;
- `docs/agent/INDEX.md`;
- this file.

### Tier B — Domain Context

Load:
- the selected domain in `maps/FEATURE_MAP.md`;
- `maps/DATA_SECURITY_MAP.md` when applicable;
- the relevant repo-local `AGENTS.md`/architecture contract.

### Tier C — Current Evidence

Load `state/CURRENT_STATE.md` and compare only relevant repository heads. If stale, inspect changed commits/files for that domain.

### Tier D — Source Inspection

Open specific source/test/rule files referenced by the domain map. Expand outward only when dependency evidence requires it.

A full recursive scan is allowed only when the brain is missing, demonstrably stale across the requested surface, or the user explicitly requests a complete audit.

## 3. Memory Classes

Every persisted fact belongs to one class:

- **canonical fact** — stable architectural/business/security invariant backed by source evidence;
- **current state** — observed implementation/head state that can become stale;
- **derived map** — generated routing/index information, never higher authority than source;
- **historical decision** — useful prior decision with provenance but no live approval power;
- **hypothesis** — never stored as canonical truth until verified.

Do not persist raw chat transcripts as project memory. Extract durable decisions/facts and retain provenance instead.

## 4. Canonical Memory Rules

Canonical memory must:

- use source references and SHA-256 hashes;
- preserve exactly one current head per functional claim key;
- use explicit supersession edges when a claim changes;
- never mark imported memory as approval-eligible;
- exclude secrets, credentials, private keys, tokens, `.env` content, signing material and user/customer PII;
- separate stable facts from volatile state;
- be refreshed incrementally when relevant repository heads change.

Historical authorization is never present authorization. A remembered deploy approval, production access approval, destructive action approval or wallet/signing approval must be re-obtained live.

## 5. Execution Guardrails

Unless the user explicitly authorizes otherwise:

- no deployment, publish, release or production mutation;
- no `git push` from an agent-controlled shell;
- no production database mutation;
- no security-rule weakening, App Check bypass or permission bypass;
- no secret-file ingestion;
- no new dependency or SDK solely for convenience when existing project facilities suffice;
- no destructive migration or deletion based only on remembered context;
- no broad refactor when the requested outcome can be achieved in a focused slice.

For every iOS/iPadOS build and test, the Xcode GUI + currently connected physical device policy in `IOS_XCODE_GUI_ONLY.md` is mandatory and overrides any conflicting example in repository documentation, skills, or agent prompts. Repository documentation may describe historical commands without granting permission to execute them.

## 6. Change Protocol

For architecture-changing work:

1. identify affected brain keys/domains before implementation;
2. make the smallest source change that satisfies the user contract;
3. run the strongest safe verification available;
4. update affected maps/current-state claims only after source changes are verified;
5. add a supersession edge rather than silently rewriting a historical canonical claim when history matters;
6. report verification state explicitly: verified, partially verified, blocked or failed.

Documentation-only/UI-only changes do not automatically require canonical-memory changes. Persist only information likely to prevent future rediscovery or architectural regression.

## 7. Index Exclusions

Exclude by default:

- `.env*`, credentials, certificates, provisioning secrets, private keys, auth caches;
- `Pods/`, `node_modules/`, build/DerivedData outputs, Android SDK mirrors, logs;
- zip archives and generated design bundles;
- binary frameworks/AARs unless the task concerns their integration contract;
- archived legacy application trees unless the task explicitly targets them;
- unrelated product repositories.

Names and paths may be indexed when needed to route work, but secret-bearing file contents must not be read into memory.

## 8. Completion Standard

A task is not “100/100”, “world-class” or complete merely because code/docs exist. Completion requires evidence appropriate to the changed surface: integration, behavior, permissions, error/loading/empty states where relevant, RTL/LTR, accessibility/responsiveness for UI, security invariants for backend changes and passing build/tests when execution is permitted.


### iOS build serialization (mandatory)

The user owns Xcode by default. Agents are source-only during iOS implementation/review and must not trigger native Build/Test/Run/Archive/install/launch or compile-triggering previews. Generic requests to fix, audit, verify or reach production-ready do not authorize an agent build. Finish edits and report native build/test as NOT RUN — reserved for the user. An agent may take the exclusive Xcode GUI slot only after a direct current-turn request and confirmation that the user is not running Xcode build/test; one primary agent only, never parallel subagents. Never clean/delete DerivedData or build.db to resolve a lock. Follow the full protocol in `IOS_XCODE_GUI_ONLY.md`.
