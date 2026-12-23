# Motion decision and mechanics policy

Use the exact `8.0` schema in `src/core/motion-contract.mjs`. This reference explains how to make the decisions; it does not replace the executable validator.

## Keep intent and mechanics separate

Motion intent owns:

- whether motion should exist;
- trigger and observed frequency;
- user benefit and causal purpose;
- attention cost and spatial meaning.

Animation mechanics own:

- native mechanism;
- explicit value and property scope;
- timing, easing, and spring hypotheses;
- stable identity;
- looping, lifecycle, and rendering cost.

Do not justify motion by naming an API. Do not choose an API before establishing benefit and attention cost.

## Decision table

| Decision | Use when | Required phase count | Reject when |
|---|---|---:|---|
| `none` | No motion exists or static state already communicates the outcome | 0 | Any animation mechanism, interpolation, loop, animated property, or continuous work remains |
| `delete` | Existing motion adds delay, distraction, instability, sickness risk, or no causal value | 0 | Removal erases necessary state or completion meaning without replacement |
| `reduce` | The causal signal matters but current distance, time, phases, frequency, or attention cost is excessive | 1–6 | It is merely a renamed full-strength treatment |
| `feedback` | A user action or state change needs immediate acknowledgement | 1–6 | It delays the action or competes with more important state |
| `transition` | Hierarchy, causality, state change, attention order, or spatial continuity would otherwise be ambiguous | 1–6 | Identity is unstable or a static change is clearer |
| `direct-manipulation` | Motion continuously follows touch, gesture, pointer, or accessibility action | 1–6 | It is not user-initiated, interruptible, reversible, and interactive |
| `ambient` | Progress or ongoing status needs low-cost continuity; bounded brand expression may support it | 1–6 | Keyboard-triggered, decorative forever, lifecycle-unbound, or missing a static alternative |

Allowed intent purposes are contract-specific:

- `none`, `delete`: `none` only.
- `feedback`: feedback, state change, or causality.
- `transition`: state change, spatial continuity, hierarchy, causality, or attention guidance.
- `direct-manipulation`: direct manipulation or spatial continuity.
- `ambient`: progress, ambient status, or brand expression.
- `reduce`: any substantive purpose except `none`.

## Trigger and frequency rules

Classify observed use:

- `not-applicable`: 0 uses/day;
- `rare`: 0–1;
- `occasional`: 2–9;
- `frequent`: 10–99;
- `high-frequency`: 100 or more.

Record modality: none, touch, gesture, pointer, keyboard, accessibility action, system, data, lifecycle, or programmatic.

Keyboard-triggered spatial motion and spatial motion used at least 100 times/day are contract failures. High-attention motion is valid only for rare or not-applicable frequency. Frequently triggered executable motion must be interruptible. Prefer `none`, `delete`, or a nonspatial/reduced response as frequency rises.

## Ownership and phase model

Name a concrete state owner and animation owner. One owner controls every phase. Each phase records:

- unique semantic ID;
- purpose;
- owner;
- start condition;
- completion condition;
- whether interaction remains available;
- exact animated properties.

Phase properties must also appear in the performance plan. Do not create duplicate product state merely to stage a visual sequence.

## Interaction, lifecycle, and accessibility

Define what happens when motion is interrupted, reversed, cancelled, completed, retriggered, dismissed, backgrounded, or restored. Direct manipulation must continue from the current presentation state and reverse continuously with input.

All executable motion stops on disappearance and background. Every contract defines a static alternative even when the normal path animates.

Select a Reduce Motion strategy: static, cross-fade, reduced distance, or system behavior. Preserve equivalent meaning and respond when the preference changes live. A `none` or `delete` decision may use only `not-applicable` or a truly static equivalent; it cannot conceal cross-fade, reduced-distance, system, or any other animation in its accessibility path. Haptics/audio need independent visual/accessibility meaning and a fallback.

## Mechanics and performance

Select one verified native mechanism from the executable enum. Scope animation to explicit values and set `broadImplicitAnimation` to false.

Declare timing as duration, spring, interactive, or system; declare easing as system, linear, ease-out, ease-in-out, cubic-bezier, spring, or interactive. Linear is reserved for progress or ambient status. A cubic Bezier must be parseable and cannot encode delayed ease-in interface response. Selecting a spring in either timing or easing requires a bounded, explicit spring hypothesis rather than unused or copied constants.

Explicit duration hypotheses are bounded by intent and observed frequency: reduce and feedback at 300 ms, transition at 600 ms, direct manipulation completion at 500 ms, ambient brand expression at 1.2 seconds, and ambient status at 10 seconds. Frequent or high-frequency executable interactions are capped at 200 ms. These are fail-closed interface maxima, not preferred targets; device measurement may justify shortening them but cannot silently expand the structural contract.

Declare stable product identity and its key for spatial or identity-sensitive mechanisms. Inventory animated properties, continuous work, lifecycle binding, expected frame budget, measurement plan, and expensive effects.

Infinite loops are allowed only for `ambient`, never decorative, and require disappearance/background stops, lifecycle-bound rendering, continuous-work declaration, measurement, and a complete static alternative.

## Canonical source binding

Each nested `motionContract.sourceEvidence` entry must be an exact subset of the Creative direction's canonical top-level `sourceEvidence`: the ID, normalized `path:startLine-endLine` locator, file SHA-256, and observation must match exactly. Rogue records and rewritten observations fail closed. Direct standalone validation may remain structurally valid without canonical records, but reports `sourceEvidenceBound: false`, `requiresCanonicalSourceEvidence: true`, and the structural-only proof boundary; it never resolves source bytes or upgrades runtime proof.

## Structural proof boundary

A valid result is `VALID_MOTION_CONTRACT` with classification `STRUCTURAL_MOTION_POLICY`. It proves schema and policy consistency only. It cannot establish visual feel, frame pacing, interruption, accessibility, directional behavior, or native runtime correctness.
