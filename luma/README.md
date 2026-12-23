# LUMA 1.0.0

LUMA is a local, opt-in design and engineering plugin. Invoke **$luma** with a target, the user’s task and any parts to preserve. The nine specialists and 51 read-only MCP tools share one local package. The plugin works independently alongside other design tools. Project defaults stay in place.

- **Review** — Use `$luma Review the Universal Cell in Arabic and English. Preserve the media view and cart action.`
- **Explore** — Use `$luma Compare ways to select a size. Show the options before editing.`
- **Arabic** — `$luma راجع بطاقة المنتج وتحقق من وضوح حالة المخزون مع تكبير الخط.`

## Reproduce the diagnostics

Run these commands from the plugin root with Node 22.16 or later in its supported range. No application build is required.

| Command | What it measures |
| --- | --- |
| `npm run audit:capabilities` | The same 50 capability criteria and nested 25 iOS checks used for the original framework review. A missing, duplicate, skipped or unsuccessful check receives no credit. |
| `npm run evals:bilingual` | TF-IDF routing of paired Arabic and English requests. This measures descriptions, independently of model fluency. |
| `npm run inspect:labels -- screenshot.png` | Bounding regions and estimated contrast for repeated strokes on tinted surfaces in a local PNG. Review candidates against source tokens. |
| `npm run verify` | Build, static analysis, unit tests, coverage, package integrity, routing, specialist evaluations and a live local MCP check. |
| `npm run benchmark:ui -- rubric` | Separate product review that requires signed evidence for real targets. |

The diagnostics award 20,000 points per passed criterion and 40 per iOS criterion numbered 06 through 10 in each group. A full result covers those selected tests only. The score cannot grant native certification, authorize an edit or establish a global rank. See [design review](references/luma-review.md), [orchestration](references/luma-orchestration.md) and [comparative review](references/comparative-review.md).

## V10 Computational Experience Invention Studio

LUMA 1.0.0 exposes 51 read-only MCP tools, including six V8 invention/lab tools and eight V10 computational analyzers covering physics, perceptual color, typography, layout stress, multi-scale saliency, semantic topology, shader validation, cryptographic review integrity, and Compose/Android UX verification:

| V10 Analyzer | MCP tool | CLI command | Proof boundary |
|---|---|---|---|
| Analytical Spring Physics | `simulate_spring_physics` | `spring-physics` | Closed-form ODE trajectory, settling duration & overshoot; not subjective feel |
| Visual Saliency & Attention Maps | `analyze_perceptual_saliency` | `saliency-lab` | Three-scale center-surround pixel contrast; not eye-tracking or artistic excellence |
| Oklab Chroma Harmonizer | `harmonize_perceptual_chroma` | `chroma-harmonizer` | Oklab coordinates and WCAG contrast of supplied pairs; state/brand harmony unverified |
| Semantic Topology Graph | `analyze_semantic_topology` | `semantic-topology` | Token-boundary graph distance & Arabic normalization; not market uniqueness |
| Crypto Crucible | `verify_crypto_crucible` | `crypto-crucible` | HMAC integrity under supplied keys only; actual independent provenance unverified |
| Dynamic Type Stress Testing | `stress_dynamic_type_reflow` | `type-stress` | Modeled per-axis overflow and 44x44pt targets; not a rendered accessibility audit |
| Optical Typography Calibration | `calibrate_optical_typography` | `optical-typography` | Declared metric/size bounds, heuristic tashkeel flags; real font metrics not certified |
| Studio Materials Validation | `validate_studio_material` | `studio-material` | Bounded Metal specification and fallback checks; compilation/performance unverified |
| Android Compose Source Audit | `audit_android_compose_source` | `audit-android-compose` | Heuristic static risk hints only; no compilation, accessibility, or device proof |
| Android Native UX Contract | `validate_android_ux_contract` | `validate-android-ux` | Structural eleven-domain task review; no runtime, build, or device certification |

**Inherited invention workflow:** Source-grounded brief → inherited adaptive invention → V8 paradigm comparison → V8 experience-path hypothesis → inherited synthesis/native implementation → V8 art trace + purposeful delight → blind external experiments → inherited independent proof.

See [`references/v8-invention-labs.md`](references/v8-invention-labs.md) for JSON schemas and operating guidance, and run `node scripts/run-v8-evals.mjs` for 43 synthetic adversarial checks and `node scripts/run-v10-evals.mjs` for 50 computational checks.

## Inherited V7 invention engine

- **Task-aware invention strategy.** Repairs, polish, material redesign, uncertain invention and focused non-design modes get different exploration bounds. No universal three-concept ritual. Diminishing-value judgment, unresolved questions and cost limits decide convergence.
- **Host-model reasoning packets.** First-principles questions, counterfactual challenges, cross-domain mechanism transfer, spatial/behavioral exploration and adversarial critique use the actual product purpose and outcome. The tool prepares a packet; the available model executes it.
- **Qualitative concept assessment.** Sixteen existing product/native dimensions, independent comparative judgments, structural divergence, feasibility and conventional-pattern hints support selection. Numeric artistic self-scores cannot substitute for judgments or evidence.
- **Compatible synthesis.** Compose selected mechanisms around one task model. Reject incompatible contributions, competing state/navigation owners, unknown owner placeholders, and unauthorized backend requirements.
- **Design-to-code guidance.** Carry native primitives, actual integration seams, source references, availability fallbacks, lifecycle/interaction/motion obligations, preserved contracts and validation gaps into Studio.
- **Rendered creative criticism.** Read actual PNG review bundles; keep image measurements separate from ten qualitative visual dimensions; bind reviews to current file hashes and visible image regions. Still images leave native gestures, VoiceOver, motion and performance unverified.

V8 retains source-bound Product DNA, branding and approved-logo authority, behavior ledgers, modern SwiftUI/UIKit source auditing, native UX and motion contracts, source resolution, visual integrity checks, benchmark/runtime verification, invalidation, external host trust, signer independence and fail-closed proof. Blind Arena now supports both between-subjects and balanced two-candidate crossover studies; paired deltas remain descriptive, never causal proof. See [migration](MIGRATION.md) for intentional identity/schema changes and coexistence.

## Quick start

Use **Node >=22.16.0 <27** and **npm >=10** as declared in package.json; the local package was tested with Node 24. Runtime and deterministic build/test tooling have no package dependencies. Pinned parser/type-check tools are installed into an isolated temporary directory by static analysis; that stage needs package-registry access and never changes the distributable lockfile. For offline verification only, set `LUMA_STATIC_TOOLS_ROOT` to an absolute external folder containing exact versions TypeScript 5.9.2, ESLint 9.34.0 and `@types/node` 22.18.0 under `node_modules`; the script checks all three versions and never ships the cache.

```sh
npm run build
node dist/cli.mjs identity
node dist/cli.mjs invention-strategy fixtures/invention/request.json
node dist/cli.mjs invention-evaluate fixtures/invention/portfolio.json
node dist/cli.mjs invention-implement fixtures/invention/implementation-input.json
node scripts/run-v8-evals.mjs
npm run verify
npm run release
```

The examples are explicitly synthetic package fixtures. Their declared owners and qualitative judgments demonstrate contracts, not actual product source ownership, independent target review or visual acceptance. Use the target's real source-bound brief for delivery. Read [the exact invention contract](references/invention-pipeline.md) when producing machine-consumed inputs.

## Nine skills with one responsibility each

| Skill | Owns |
|---|---|
| `$luma` | Default mode, scope, orchestration, specialist routing and final handoff |
| `$luma-creative-director` | Product DNA, perceptual autopsy, invention, art direction, comparative concept selection and creative critique |
| `$luma-native-ux-intelligence` | Navigation, presentation, state/async ownership, focus, accessibility, RTL, adaptation and recovery |
| `$luma-motion-director` | None/delete/reduce/causal-motion decisions, springs, continuity, interruption and Reduce Motion |
| `$luma-brand-steward` | Verified tokens, typography, semantic roles, approved logo and locale authority |
| `$luma-studio` | Actual native source, component/state integration, localization, availability and implementation craft |
| `$luma-visual-lab` | Observed renderer capabilities, real captures, image inspection and review bundle assembly |
| `$luma-parity` | Behavior/contract ledger, ownership preservation and regression veto |
| `$luma-proof` | Independent artifact/trust/native verification and certification verdict |

Read only the specialists and references the task requires. Studio can perform authorized source-safe implementation while unavailable evidence remains UNVERIFIED. Unknown critical ownership, permissions or backend contracts block dependent changes. A UI skill never invents server authority or replaces the target's UIKit/SwiftUI architecture decision.

## MCP and CLI surface

The server is **luma-tools**, started by `.mcp.json` through `node ./dist/server.mjs`. All 51 MCP tools are read-only and non-destructive.

The output is `release/luma-1.0.0.zip` with a neighboring `.sha256`. RELEASE-PROVENANCE.json records executed package checks, not a fabricated release signature. Target certification and universal design excellence are not implied.

Installation is separate from activation. Existing workspace activation rules stay in the Project Brain routing map; Admin/Console and backend authority remain independent. This package does not change routing or grant access to app/server state. Plugin discovery and native target verification remain host-specific.

## Quality boundary

Successful `npm run verify` and release packaging establish that the **plugin package and deterministic tests** pass in the observed environment; they are not a measured 100/100 score for world-class UX, creativity, or market originality. A target needs actual renders, first-time-user task observations, independent blinded evaluation, signed/host-anchored reviewer and device provenance, physical Apple device evidence where required, and a separate target proof bundle. Unmet gates remain `BLOCKED/UNVERIFIED`.

## V10 — First-class native Android (Kotlin/Jetpack Compose)

The same nine independent invention, delivery and proof specialists now have an Android lane. Read [the native Android category contract](references/android-native-category-contract.md); use `audit_android_compose_source` to spot source-level risks and `validate_android_ux_contract` to check an Android-specific 11-domain plan. Apple source review can optionally invoke the host Swift compiler in parse-only mode; this does not typecheck, link, build, or prove runtime behavior. Native Android validation does not reuse Apple AX5-only claims and never implies real build or device proof.

Pure Pets uses source-verified **Beiruti** across Consumer iOS/Android and Pro Android. Preserve the actual `Type.kt` and `PPBrandFont` mappings, `Color.kt`, `Theme.kt`, Material 3 and existing Activity navigation; do not use the inherited SF Arabic generic defaults as Pure Pets typography. Keep `values/` and `values-ar/` string resources, RTL/LTR and permission boundaries. Source-backed iOS-to-Android screen migration is one screen at a time, with iOS read-only.

**Isolation** — LUMA is a separate local package. Activation is verified separately from the package, using the workspace routing map and host discovery. V10 compilation tests verify the package; they do **not** certify a changed Android or iOS app.

## Independent plugin

LUMA builds on the source described in PROVENANCE.md. This plugin uses its own namespace, version and MCP server. No new artistic certification is implied. Select one design driver per task.

### Sovereign creative acceptance gate

For material redesigns, use the quality packet in the invention portfolio: selected concept ID, source evidence IDs, unique findings for each planned creative lens, composition viewport, critical control rectangles, text contrast pairs, and one evidence-linked journey per material concept (nodes and typed edges). The portfolio output exposes creativeQuality and nextAction. Missing or failing evidence blocks advisory prototype readiness; legacy readyForImplementation is a structural advisory flag only. The implementation policy directImplementation flag is false until the quality packet passes. Journey topology checks detect role-labelled duplicate designs independently of node names and verify declared reachability, success and recovery paths; they are conservative advisory checks, not originality proof. Inspect rendered pixels and run the established source/trust/native checks before claiming actual quality. Android portfolios require nativeAndroidBehavior instead of nativeAppleBehavior.

## Sovereign XII Supreme Intelligence — integrated MAX
V12 remains one standalone package. The MAX profile is integrated into invention planning, portfolio evaluation, synthesis, creative direction, render review and implementation planning. The six work packets organize ten dimensions at a minimum 97/100 ambition each. Concept counts and exploration rounds are budget-aware. Numeric/cosmetic variants, repeated rejection reasons, missing scope bindings and reused or stale artifacts block advisory readiness.

CLI: `supreme-plan <request.json>`, `supreme-assess <packet.json>` and `supreme-verify <packet-and-paths.json>`. The latter verifies actual bytes when given evidenceRoot; with cyclePath it requires a host-anchored independent signed review. A MAX implementation plan remains advisory and directImplementation=false until its evidenceRoot artifacts and inherited creative quality gate pass.

The signed cycle uses separate host trust purpose supreme-target and accepts physical iOS, iPadOS and Android target bindings without changing the legacy Apple category certificate. It checks native platform build/test records, primary-task/navigation/stress performance, nonuniform baseline and candidate PNGs, exact portfolio and dimension-specific evidence coverage. Scores are independent reviewer judgments, not deterministic artistic measurements. Synthetic evidence never meets the production threshold. No hidden model calls or native device operations occur in these tools. See references/supreme-max-cycle.md for the schema and limitations.


## Execution Intelligence

LUMA now includes explicit execution ownership and evidence-bound build verification:

- luma_execution_plan inspects the target repository, classifies LUMA-native, FIRECORE-backend or coordinated ownership, detects package manifests/lockfiles and returns exact non-shell command arguments.
- luma_execution_receipt verifies command IDs, argv, working directories, exit codes, timestamps, redacted log hashes, test summaries and unchanged project manifests.
- Node/npm engine mismatches, conflicting lockfiles, Firebase project mismatches and missing Xcode schemes block the relevant execution path.
- Backend changes are handed to the installed Pure Pets Firebase Mission Control V4 Sovereign skill; LUMA does not invent backend authority or deploy.
- Focused repairs use an adaptive narrow path; material redesigns retain full OMEGA invention and visual review.
- Both tools are read-only. A structurally validated self-reported receipt is not a host-signed execution attestation or production certification.

See the LUMA skill and references/execution-intelligence.md.
