# Pure Pets Project Brain

This directory is the canonical cross-repository context system for coding agents working on the Pure Pets platform.

## Boot Sequence

1. Read `/AGENTS.md`.
2. Read `docs/agent/INDEX.md`.
3. Read `docs/agent/governance/GOVERNANCE.md`.
4. For any iOS/iPadOS build or test, obey `docs/agent/governance/IOS_XCODE_GUI_ONLY.md`: Xcode graphical interface + the user's currently connected physical device only; no CLI or simulator.
5. Select the affected domain from `docs/agent/maps/FEATURE_MAP.md`.
6. Select the delivery surface from `docs/agent/maps/SKILL_ROUTING.md` and activate its entry skill.
7. Read `docs/agent/maps/DATA_SECURITY_MAP.md` for Firebase, permissions, identity, payments, health/clinical data, delivery, inventory or other sensitive state.
8. Use `docs/agent/generated/` to jump to known code/API/rule/test anchors.
9. Read `docs/agent/state/CURRENT_STATE.md` only when current implementation state matters.
10. Inspect only the source files required for the selected domain.

Do not recursively inspect the entire platform by default. Repository-wide rediscovery is a fallback for missing/stale coverage or an explicit full audit.

## Standalone Activation

The brain no longer depends on opening only the umbrella workspace. Root Project Brain satellites are installed on `main` for:

- `pure-pets-infra`
- `pure-pets-ios`
- `pure-pets-android`
- `pure-pets-console`
- `pure-pets-admin`
- `pure-pets-pro`
- `PPAgent`

Each satellite has `AGENTS.md` plus `project-brain.json`. Console keeps its stronger Command Center authority; PPAgent is explicitly non-runtime authority.

## Control Plane

Run from the umbrella checkout:

```bash
python3 tools/project-brain/pp_brain.py status
python3 tools/project-brain/pp_brain.py check
python3 tools/project-brain/pp_brain.py skills
python3 tools/project-brain/pp_brain.py benchmark
python3 tools/project-brain/pp_brain.py doctor
```

For a workspace containing the sibling repositories:

```bash
python3 tools/project-brain/pp_brain.py --workspace-root .. --require-satellites doctor
```

Indexing and refresh are read-only unless `--write` is explicit:

```bash
python3 tools/project-brain/pp_brain.py --workspace-root .. index
python3 tools/project-brain/pp_brain.py --workspace-root .. index --write
python3 tools/project-brain/pp_brain.py --workspace-root .. refresh
python3 tools/project-brain/pp_brain.py --workspace-root .. refresh --write
```

`refresh --write` updates brain metadata and generated indexes only. It does not deploy, publish or mutate Firebase/product runtime state.

## Brain Layers

| Layer | Purpose | Stability |
|---|---|---|
| `AGENTS.md` | Minimal bootloader and hard invariants | Highest |
| `governance/GOVERNANCE.md` | Authority, execution, memory and context policy | High |
| `maps/FEATURE_MAP.md` | Cross-repo feature ownership/router | Medium |
| `maps/SKILL_ROUTING.md` | Work surface → entry skill binding and precedence | Medium |
| `maps/DATA_SECURITY_MAP.md` | Security/data boundaries and trust model | High |
| `generated/*.json` | Code/API/Firestore/permission/test/UI navigation anchors | Derived |
| `state/CURRENT_STATE.md` | Human-readable current architecture state | Volatile |
| `generated/HEADS.json` | Machine-readable freshness anchors | Volatile |
| `state/KNOWN_DRIFT.md` | Known conflicts/hygiene findings | Volatile |
| `canonical-memory/` | Hash-addressed source-backed claims | Versioned |
| `benchmarks/` | Deterministic routing/security contract scenarios | Versioned |

## Repository Roles

- `samo-spec/PurePetsProjects` — umbrella authority and brain control plane.
- `samo-spec/pure-pets-infra` — canonical backend/Firebase/security/lifecycle authority.
- `samo-spec/pure-pets-ios` — consumer iOS and default consumer parity reference.
- `samo-spec/pure-pets-android` — consumer Android implementation.
- `samo-spec/pure-pets-console` — web operations; Command Center is local product-architecture authority.
- `samo-spec/pure-pets-admin` — internal staff iOS application.
- `samo-spec/pure-pets-pro` — provider/professional iOS application.
- `samo-spec/PPAgent` — experimental/generated agent/design artifacts; never product source of truth.
- `samo-spec/sn-app` — auxiliary/unclassified; not canonical PP runtime unless explicitly established.
- Mama Sana repositories are separate products and excluded from PP canonical memory.

## Freshness Rule

The umbrella uses `head_policy: self`, so merging the brain cannot make its own snapshot instantly stale. Other repos use explicit observed heads. A mismatch means only the affected current-state/domain context may be stale; inspect the changed range and refresh that scope rather than discarding stable architecture knowledge.

## Canonical Memory

`canonical-memory/bundle.json` follows Canonical Memory Verifier schema `0.1.0`. Claims are source-referenced and `approval_eligible` is always false. Memory may route work; it never authorizes privileged/destructive actions.

## CI Gate

`.github/workflows/project-brain.yml` compiles the tooling, verifies canonical memory, checks brain contracts and requires the deterministic benchmark to pass for Project Brain changes.

- **Before any iOS verification:** read `docs/agent/governance/IOS_XCODE_GUI_ONLY.md`. User-owned Xcode is the default; agents must not start native builds/tests during implementation or in parallel.
