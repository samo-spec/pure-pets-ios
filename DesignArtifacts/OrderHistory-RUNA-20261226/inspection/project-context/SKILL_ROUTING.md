# Skill Routing Map

Routing layer that binds a work surface to the skill package that owns delivery for it. Load this after `FEATURE_MAP.md` selects the domain and before opening source.

This map decides **who drives the change**. It never changes **who owns the truth**: repository authority in `AGENTS.md` and `governance/GOVERNANCE.md` still wins, and `pure-pets-infra` remains the backend authority regardless of which skill is driving.

Machine-readable form: `skill_routing` in `docs/agent/brain-manifest.json`. Validate with:

```bash
python3 tools/project-brain/pp_brain.py skills
python3 tools/project-brain/pp_brain.py check
```

## Routing Decision

ORION v1.0 ABSOLUTE OMEGA is the default native UI design plugin across all six native apps. Explicit `runa <target>`, `RUNA Target: <target>` or `/runa <target>` selects RUNA 1.0.0 for that invocation. Explicit `lum <target>`, `LUM Target: <target>` or `/lum <target>` selects LUMA 1.0.0 for that invocation. Explicit `AXO Target: <screen or component>` selects the AXIOM OMEGA 1.3.0 plugin for that invocation. Explicit APEX UX triggers select the separate APEX plugin for that invocation only; explicit ORION UX triggers select ORION. See `docs/agent/ux-protocols/TRIGGER_ROUTING.md` for case-insensitive trigger matching and mandatory response openings. Explicit OMEGA for material redesign/invention, focused repair/audit/animation otherwise. Do not blend drivers or silently downgrade a profile.

Resolve exactly one entry skill before reviewing or editing source.

| # | Surface | Trigger | Entry skill |
|---|---|---|---|
| 0 | Full Pure Pets platform review | Whole workspace, cross-repository journey, multi-app parity, platform security/architecture or release-readiness review | `pure-pets-platform-review` (read-only orchestrator; preserves domain authority) |
| 1 | Consumer iOS UI/UX | Visual, layout, motion, interaction or native craft work in `Pure Pets IOS/` | `orion` |
| 2 | Console web staff UI | Any work in `Pure Pets Console/` | `command-center-nextgen-v1-dispatch` → `-console` |
| 3 | Admin iOS staff UI | Native visual/interaction work in `Pure Pets Admin/` | `orion` |
| 4 | Console + Admin one behavior | One Infra-owned operation implemented/verified in both staff clients | `command-center-nextgen-v1-dispatch` → `-parity` |
| 5 | Backend, any platform | Firebase/Firestore/Storage rules, Cloud Functions, callables, payments, orders, inventory, fulfillment, delivery, notifications, chats, App Check, indexes, queues, data modeling | `pure-pets-firebase-mission-control-v3` |
| 6 | Pro iOS provider UI | Veterinary, pharmacy, services, and provider native UI/UX in `Pure Pets Pro/` | `orion` |
| 7 | Consumer Android UI | Native UI/UX in `Pure Pets Android/` | `orion` (Android lane) |
| 8 | Pro Android UI | Native UI/UX in `Pure Pets Pro Android/` | `orion` (Android lane) |
| 9 | Admin Android UI | Native UI/UX in `Pure Pets Admin Android/` | `orion` (Android lane; staff contracts unchanged) |
| 10 | Native iOS/Android performance engineering | Profiling, scroll/frame pacing, image loading, optimization, regression and release evidence in native iOS or Android apps | volt |

## Platform-wide review entry

Use `pure-pets-platform-review` only when the requested review spans repositories or platform surfaces. It inventories actual local roots and Git state, checks Project Brain freshness, maps domain coverage, and coordinates the existing specialist authorities. It is read-only by default and does not replace the UI, backend, Console/Admin, or performance entry skills. A single-screen UI review remains on `pure-pets-ui-review`; backend-only work remains on Mission Control V3; native performance remains on VOLT.

Precedence when more than one trigger matches:

1. If the change alters or audits backend behavior, **Mission Control V3 owns the backend slice** even when a UI skill drives the client slice. Never let a UI skill define a server contract.
2. Console web and staff contracts retain Command Center authority. Admin native UI design defaults to ORION v1.0 — ABSOLUTE OMEGA under those contracts, unless the user explicitly selects AXO, LUM or APEX for that invocation via the UX trigger contract.
3. `command-center-nextgen-v1-admin` explicitly excludes consumer iOS, so surface 1 and surface 3 never compete.
4. A generic "admin" request is ambiguous between Console and Admin iOS. Dispatch blocks it by design — resolve the target with the user before proceeding.

## Explicit UX trigger override

When a request explicitly invokes AXO, RUNA, LUM, APEX or ORION using the patterns in `docs/agent/ux-protocols/TRIGGER_ROUTING.md`, follow that selected plugin for the current task. RUNA maps to `.codex/plugins/runa/skills/runa/SKILL.md` and `docs/agent/ux-protocols/RUNA_FULL_PROMPT.md`. LUM maps to `.codex/plugins/luma/skills/luma/SKILL.md` and `docs/agent/ux-protocols/LUM_FULL_PROMPT.md`. AXO maps to `.codex/plugins/axiom/skills/axiom/SKILL.md` and its full prompt; APEX maps to `.codex/plugins/apex/skills/apex/SKILL.md`; ORION maps to `.codex/plugins/orion/skills/orion/SKILL.md`. The trigger's target(s), constraints and required first-response opening must be preserved. This is an invocation-level override only; it does not alter the default route below.

## 1, 6 and 7 — Consumer/Pro iOS and consumer Android UI → ORION v1.0 — ABSOLUTE OMEGA

Entry: `orion` for consumer and Pro iOS and consumer Android. It routes to nine engines, master-orchestrated by `orion`:

| Engine | Owns |
|---|---|
| `orion` | Computational orchestration, mode/scope freeze, closing report, score boundary |
| `orion-studio` | SwiftUI/UIKit/Objective-C implementation, single state/navigation ownership |
| `orion-creative-director` | Perceptual diagnosis, Itti-Koch attention, product DNA, spatial rhythm |
| `orion-native-ux-intelligence` | HIG, Dynamic Type AX1-AX5 reflow, optical Arabic typography, touch targets |
| `orion-motion-director` | Analytical spring physics, interruptible gestures, Reduce Motion |
| `orion-brand-steward` | Oklab chroma harmony, verified token mapping, palettes, asset integrity |
| `orion-parity` | Zero regression in backend contracts, semantic topology, state, navigation |
| `orion-visual-lab` | Rendered screenshot evidence, side-by-side inspection, Metal shaders |
| `orion-proof` | Independent attestation, cryptographic multi-agent crucible |

Binding rules:

- Infer redesign only for an unqualified visual request; explicit repair, polish and exact parity retain their narrow scope.
- Android uses the ORION native Android contract, Kotlin/Compose, existing Activity navigation, source-bound Beiruti typography, Gradle and device verification. For parity the iOS reference is read-only. Pro Android and Admin Android use ORION under repo-local authority; staff Admin contract ownership is not changed.
- Preserve behavior. `AppManager`/`AppMgr` stays the global state/Firebase singleton and `GM` stays the stateless utility layer; do not duplicate or weaken `AccessoryManager`/`AppManager`/Firestore contracts.
- Use existing `PPDesignTokens.h` tokens and the 4/8pt spacing scale rather than new primitives.
- Use logical leading/trailing constraints and `Language.semanticAttributeForCurrentLanguage`; never hardcode left/right or user-facing strings.
- Keep business/Firebase logic out of design-only layers.
- Rendered evidence is required for a visual claim. A text checklist is not visual proof; if no honest render path exists, report the blocker.
- Native visual review is owned by ORION proof and visual-lab; staff and backend contract authorities remain unchanged.
- Builds run only on the connected physical device, in the default DerivedData location. This matches the workspace iOS build rules and the umbrella execution policy; documentation examples elsewhere do not grant simulator execution.

## 10 — Native iOS/Android performance engineering → VOLT Sovereign

Entry: VOLT Sovereign, invoked only as $volt. One orchestrator selects the native platform and its specialists internally.

Binding rules:

- VOLT owns measured native client performance across iOS and Android: Instruments/XCTest, Macrobenchmark/Perfetto, UIKit/SwiftUI, Kotlin/Compose/RecyclerView, scroll/frame pacing, image fetch/decode/cache/prefetch, concurrency, memory, network and energy.
- Read the target repository AGENTS.md, Project Brain pointer, device/build policy, existing performance tests and current image-loader/cache owner before source edits.
- Consumer iOS retains its connected physical iPhone 13 Pro Max and default DerivedData-only build policy; never use Simulator SDK. Consumer Android follows its local Gradle/device constraints and requires physical-device evidence for performance claims.
- ORION remains the native visual design and interaction authority. VOLT does not redesign screens or alter behavior merely to improve a metric.
- Firebase schema, indexes, rules, Cloud Functions, callable contracts and backend lifecycle always escalate to Mission Control V3 / Infra. VOLT never invents a server contract.
- Use orion-parity for behavior/data parity when a performance change could affect shared semantics, and orion-proof for independent evidence review where available.
- Existing platform performance scripts and native trace metrics must be discovered and reused before adding new gates.
- No performance claim is accepted from source inspection, static hints, screenshot, or asset inventory alone. Require comparable physical-device before/after evidence and preserve raw artifacts.
