# Current State

Snapshot date: **2026-11-04**

This is an observed engineering snapshot, not a release declaration. Machine freshness anchors live in `docs/agent/generated/HEADS.json`.

## Observed Repository Heads

| Repository | Branch | Observed HEAD | Role |
|---|---|---|---|
| `samo-spec/PurePetsProjects` | `main` | `self` | Umbrella/project authority; dynamically resolved |
| `samo-spec/pure-pets-infra` | `main` | `d2ba272c6f82905c3b568dab551a66d0d34c3acf` | Backend authority + satellite |
| `samo-spec/pure-pets-ios` | `main` | `2588b116c5ef814cea5e0baad52a3b6047a998ed` | Consumer iOS/parity + satellite |
| `samo-spec/pure-pets-console` | `main` | `8b4df029d7afd854d5264a7e072777024f3851f7` | Web operations + satellite |
| `samo-spec/pure-pets-admin` | `main` | `9ac633a9fbbeb6bc3bfab11a7e57ec4d153b96c6` | Staff iOS + satellite |
| `samo-spec/pure-pets-android` | `main` | `f2a759d0a4ee110cf188ea52c4053d0afd4b1e61` | Consumer Android + satellite |
| `samo-spec/pure-pets-pro` | `main` | `afe7cc791fc69c108f248b3a4b8fe5f6bc72dc92` | Provider iOS + satellite |
| `samo-spec/PPAgent` | `main` | `e44f8b53c603a4a12bea9154ce84bb2e4b82926b` | Experimental tooling + satellite |

`sn-app` remains auxiliary/unclassified. Mama Sana repositories remain separate products.

## Activation State

Standalone activation is installed on `main` for every core PP repository listed above. Each has root `AGENTS.md` and `project-brain.json`; therefore Codex sessions opened directly in a core repo receive a Project Brain satellite instead of depending on the umbrella working directory.

## Current Architecture Signals

### Pets Hotel

Infra keeps capability-specific hotel, billing, care, medication and health authorization. Incident/media data uses redacted server projections where direct rules cannot safely redact. Medication administration remains a dedicated server-controlled workflow.

### Delivery

Infra owns dedicated delivery permissions and callable-owned command/outbox/exception records; direct client access remains denied.

### POS / Live Animal Inventory

Console carries individual unit/ring return metadata. Financial refund is distinct from physical return acceptance; physical acceptance remains `stock.manage` gated and returns a live animal to quarantine/non-sellable state.

### Payments / QIB

Checkout/QIB session, verification, retry and cancellation remain security-sensitive backend lifecycle operations. Consumer iOS retains `PPCheckoutCoordinator`; device limitations remain applicable.

### Skill Routing

Native iOS/iPadOS and Android UI work in Consumer, Pro and Admin routes exclusively to ORION v1.0 ABSOLUTE OMEGA. Console web and dual staff-contract work remain Command Center; backend ownership remains unchanged. See the routing map and brain manifest for actual discovery.

### Agent Navigation

Evidence-seeded maps now exist for code, API, Firestore, permission, tests and UI authority anchors under `docs/agent/generated/`. These are derived routing aids only; current source/rules/tests outrank them.

## Executable Freshness Algorithm

Use:

```bash
python3 tools/project-brain/pp_brain.py --workspace-root .. status
python3 tools/project-brain/pp_brain.py --workspace-root .. refresh
```

A head mismatch means “potentially stale in the affected scope,” not “discard all memory.” `refresh` reports changed files and affected domains. `refresh --write` updates brain metadata/generated local indexes only after explicit invocation.
