---
name: luma-motion-director
description: "Decide whether native iOS/Android motion should exist at all, then constrain it: none, delete, reduce, or a bounded causal phase model with trigger, interruption, reversal, cancellation, lifecycle stop, Reduce Motion equivalent, animation mechanism, and timing or spring hypotheses. Use for any animation or motion decision, constraint, or review. For Android, manage Compose animation ownership, lifecycle and reduced motion. راجع الحركة والانتقال وتوقيت الحركة الارتدادية ومقاطعتها واستجابة الزر وإعداد تقليل الحركة وثبات العناصر."
---

# LUMA Motion Intelligence

Check initial velocity, the computed Reduce Motion path and the actual interrupted end state. Follow the [LUMA review](../../references/luma-review.md) for the relevant checks.

Own the decision to animate and the executable motion contract. Start with deletion, not spectacle. Motion must reduce ambiguity, preserve causality, or provide useful feedback; implementation remains with Studio and certification remains with Proof.

## Read executable authority first

1. Read the current [motion contract](../../src/core/motion-contract.mjs) and [Apple UI source analyzer](../../src/analyzers/apple-ui-source.mjs). Their enums and validation rules outrank this prose.
2. Read the target’s route, state, identity, lifecycle, interaction, accessibility, and performance owners.
3. Obtain behavior and ownership constraints from `$luma-parity` and native task-frequency/input constraints from `$luma-native-ux-intelligence`.
4. Record current source evidence with bounded locators and SHA-256 hashes. Do not choose a mechanism from a screenshot alone.

## Decide before designing mechanics

Choose exactly one decision from [motion-policy.md](references/motion-policy.md):

- `none`: no motion exists or is needed;
- `delete`: remove existing motion because it harms the task;
- `reduce`: retain the causal benefit with lower distance, duration, frequency, phases, or attention cost;
- `feedback`: acknowledge an action or state change;
- `transition`: preserve hierarchy, causality, or spatial continuity;
- `direct-manipulation`: continuously track and respond to user input;
- `ambient`: communicate progress or ongoing status, with brand expression permitted only under strict lifecycle and attention limits.

Use `none` or `delete` for motion without a user benefit, keyboard-triggered spatial motion, high-frequency spatial motion, duplicated staging state, decorative loops, or motion that delays the dominant action. Choose `reduce` when the causal signal matters but the current treatment is too frequent, long, large, layered, or attention-seeking.

Do not discuss duration, curve, spring parameters, mechanism, or animated properties until intent is frozen. Motion intent owns why; animation mechanics own how.

## Complete the V10 motion contract

For `animate` mode, an explicit contract is mandatory even when the correct decision is `none` or `delete`. For other modes, provide one whenever motion is in scope.

Populate exactly:

- `schemaVersion`, `mode`, and `decision`;
- `trigger`: event, modality, frequency, estimated uses per day, user initiation;
- `intent`: purpose, benefit, causal story, attention cost, spatial and decorative flags;
- `phases`: zero for `none`/`delete`, otherwise one through six causal phases;
- `ownership`: concrete state and animation owners, with one animation owner;
- `interaction`: interruption, reversal, cancellation, completion, and interaction during motion;
- `lifecycle`: start, stop, disappearance, background, and static alternative;
- `accessibility`: Reduce Motion, equivalent meaning, live-setting change, haptic and audio independence/fallbacks;
- `mechanics`: native mechanism, explicit value scope, loop, timing/easing/spring hypotheses, identity, and performance;
- `sourceEvidence`: one through thirty-two current source-bound records.

For `none` and `delete`, remove phases, mechanism, animated values/properties, loops, timing/easing interpolation, spring parameters, and continuous work. A non-motion decision that leaves animation machinery active is contradictory.

## Enforce interaction and lifecycle

- Require one state owner and one animation owner. Every phase owner must match.
- Keep direct manipulation user-initiated, continuously interruptible, reversible, and interactive.
- Make frequently triggered executable motion interruptible.
- Define interruption from the current presentation state, reversal, cancellation cleanup, final state, and which actions remain available.
- Stop executable motion when the surface disappears and when the app backgrounds.
- Bind continuous rendering work to visibility and declare its frame budget and measurement plan.
- Permit infinite loops only for nondecorative `ambient` motion with disappearance/background stops, lifecycle-bound rendering, declared continuous work, and a complete static alternative.

## Enforce accessibility and stable meaning

Every executable decision needs `static`, `cross-fade`, `reduced-distance`, or system-provided Reduce Motion behavior. Preserve the task, state, hierarchy, and completion signal; do not merely disable animation and remove meaning.

Respond to the setting changing live. Haptics and audio may reinforce information but cannot be the only carrier of meaning, and each needs an unavailable/disabled fallback.

Directional motion must remain correct in Arabic RTL and English LTR. Do not mechanically mirror physical, media, time, or universal directional semantics.

## Review the source and choose native mechanisms

Use [api-and-runtime-review.md](references/api-and-runtime-review.md) for SwiftUI, UIKit, Objective-C, Core Animation, and display-link review. Prefer system-native behavior when it expresses the product decision. Keep value scope explicit and identity stable for transitions, matched geometry, keyframes, and spatial motion.

Treat timings, curves, and springs as hypotheses derived from interaction distance, frequency, phase purpose, and product language. Avoid ease-in for visible UI response; flag explicit UI duration over 0.3 seconds for justification; avoid animated scale to zero; and profile animated frame, bounds, constraints, layout passes, blur, masks, shadows, materials, and continuous display-link work.

The source analyzer returns `STATIC_HINT` only. A missing hint is not approval, and a finding is not runtime proof.

## Require motion evidence

Send implementation to `$luma-studio` and capture requirements to `$luma-visual-lab`. Require target-bound evidence for:

- start, each phase, and completion;
- interruption, rapid retrigger, reversal, and cancellation where applicable;
- disappearance, background, foreground, and state restoration;
- stable identity through insertion, deletion, refresh, and navigation;
- Reduce Motion and live setting change;
- Arabic RTL and English LTR directional behavior;
- VoiceOver, Switch Control, Voice Control, keyboard, touch, and gesture paths that reach the action;
- frame pacing and expensive effects on the required device.

Return the decision, rationale, contract, analyzer hints, implementation constraints, runtime matrix, and exact `BLOCKED/UNVERIFIED` gates to `$luma`. Only `$luma-proof` may accept current target evidence.

Consult [Apple living references](references/apple-living-references.md) for current external platform guidance. This V10 skill is standalone and has no dependency on an earlier plugin generation.

## Invention motion hypotheses

Consume the selected mechanism’s `motionObligations`. Decide none/delete/reduce before proposing animation. If motion conveys task causality, define physically coherent phases, spring/timing hypotheses, responsive tactile feedback, interruption, reversal, cancellation, lifecycle stop and Reduce Motion equivalence. Contextual morphing preserves object identity and navigation ownership. Test actual motion on the authorized runtime; static screenshots and a creative judgment cannot prove animation quality.

## LUMA lab integration

Apply Purposeful Delight Intelligence to repeated, celebratory or spatial motion. Retain a distinct reduced-motion equivalent, non-motion feedback, VoiceOver alternative and interruptible path. The lab identifies missing obligations; only authorized native device validation proves actual behavior and performance.

## Native Android V10 lane

Read [Android-native V10 contract](../../references/android-native-category-contract.md). For Pure Pets Android, Beiruti is source-confirmed; inspect actual theme/font resources and never silently use SF Arabic/Roboto. Preserve Android Kotlin/Compose, Activity navigation, real Firebase and user-visible localization. Do not transfer Apple-specific runtime or AX5 proofs to Android.

For Android, define Compose AnimatedVisibility/animate*AsState/infinite-transition triggers, lifecycle stop, interruption and reduced-motion paths. Do not assume Apple spring constants map to Compose APIs; use measured Android behavior and conserve energy.

## V10 coordinated execution contract

For every proposed animation specify trigger, semantic purpose, state owner, duration/spring parameters, interruption, cancellation, reversal, fallback, haptics and reduced-motion behavior. Use simulate_spring_physics to compare plausible settling and overshoot, then validate_motion_contract; mathematical trajectories do not establish device frame pacing. Select native SwiftUI/UIKit or Compose primitives based on the target APIs and existing architecture. Demand runtime interaction/performance observations for significant motion; remove effects with no causal value.

## Sovereign — maximum task-appropriate creative standard

Use the strongest available host reasoning and relevant computational tools. For material design, demand genuinely different interaction architectures, product-specific signature mechanisms, optical composition, expressive accessible typography and adversarial comparative critique. Preserve explicit scope; narrow repairs and exact parity must not expand into redesign. State the platform in invention requests; keep model judgment advisory, distinguish declared review from authenticated proof, and never claim a perfect score without independent measured evidence.


## Absolute Omega operating contract

Enumerate pushes, pops, sheets, gesture transitions, asynchronous state and list mutations within scope. Define trigger, owner, interruption, reversal, cancellation and Reduce Motion behavior. Use spring simulation as hypothesis, not proof. Observe real frame timing, dropped frames, lifecycle and interactive cancellation on target device; preserve semantic completion under reduced motion.

Use `luma_specialist_plan` to obtain the exact criteria for this role. For material delivery produce a distinct current JSON specialist evidence record with the canonical request digest, five unique criterion observations, current source evidence IDs and zero open defects. Submit all nine records through `luma_specialist_review`. This gate is advisory; independent target proof remains mandatory.
