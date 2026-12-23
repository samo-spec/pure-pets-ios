# Seven mode contracts

Select one primary mode and keep one integration owner. When a UI/UX request does not name a mode, **default to `redesign`**. Combine modes only for separate explicitly requested deliverables.

| Mode | Use for | Required evidence-aware deliverable |
|---|---|---|
| `implement` | New screen, flow, or capability | Complete implementation plus reachable-state and render plan |
| `redesign` | Material presentation or interaction overhaul with retained behavior | Baseline, before/after behavior matrix, visual review, complete implementation |
| `refactor` | Architecture, state, accessibility, performance, or migration | Ledgers, neutral-or-better behavior proof, scoped refactor |
| `review` | Findings without code changes | Evidence-bound findings and remediation |
| `animate` | Motion-only change | Causal motion contract, interruption and Reduce Motion evidence |
| `audit` | Cross-cutting inspection | Coverage matrix, risk ranking, exact proof boundaries |
| `spec` | No-code handoff | Source-bound product, state, token, motion, localization, and verification specification |

Before work, record scope/exclusions, acceptance criteria, authority sources, preserved behavior, platform/device bounds, source-bound brand assets, authorized tool actions, and the required mode deliverable. Do not silently turn a requested review into an implementation or a simple refactor into cosmetic redesign.
