---
name: luma-native-ux-intelligence
description: "Decide how a native iOS/Android flow must behave before it is built: navigation and presentation ownership, dismissal and restoration, single state owner, async owner, cancellation path, stale-result rejection, focus and keyboard behaviour, scroll continuity, touch ergonomics and safe areas, AX5 reflow, accessibility semantics, bidirectional mixed-script text, permissions and error recovery. Use to settle interaction contracts, not to write code. For Android, define Activity back navigation, Compose state, TalkBack, IME and font-scale reflow. تحقق من سهولة الاستخدام وإمكانية الوصول وبديل الإيماءة وتركيز قارئ الشاشة ولوحة المفاتيح واستعادة التركيز والتنقل."
---

# LUMA Native UX Intelligence

Review each control in its own scope and verify focus after cancellation. Follow the [LUMA review](../../references/luma-review.md) for the relevant checks.

Own native task-flow intelligence between frozen behavior and implementation. Produce a target-specific UX contract that another engineer can implement and an independent reviewer can verify. Do not own visual style, product-source edits, implementation, or certification.

## Establish authority before opinion

1. Read the target instructions and repository authority files.
2. Trace the reachable route from entry action through dismissal, restoration, data/service calls, permissions, errors, and recovery.
3. Read the current package [native UX validator](../../src/core/native-ux-contract.mjs). Its schema and validators outrank this prose if they differ.
4. Ask `$luma-parity` for the behavior ledger when route, state, backend, analytics, persistence, permission, or ownership behavior may change.
5. Record platform and deployment target. Never assume an API, control, input modality, physical device, or build permission exists.
6. Collect current source evidence before proposing a decision. Do not use screenshots alone to infer state, navigation, focus, async, permission, or recovery ownership.

## Build one complete native UX contract

Cover every domain in [native-ux-domains.md](references/native-ux-domains.md):

1. task, frequency, context, and risk;
2. navigation, presentation, dismissal, and restoration;
3. state ownership and asynchronous work;
4. focus, keyboard, and input modalities;
5. scrolling, selection, and position continuity;
6. touch ergonomics, system gestures, and safe areas;
7. adaptive reflow and Dynamic Type through AX5;
8. accessibility semantics, focus, and alternate input;
9. RTL, mixed-script content, and locale behavior;
10. feedback, permissions, destructive actions, and recovery;
11. native components, source-bound tokens, dark mode, and contrast.

Do not compress different decisions into repeated generic text. Name the actual owner, route, state, failure, recovery, and evidence for each claim. Mark what is observed, what is inferred, and what remains unknown.

Only scroll and selection may be `not-applicable`, and only after verified reachability evidence proves the target has no such behavior. Treat every other domain as critical.

## Apply native intelligence, not visual convention

- Make the dominant outcome obvious and reduce interaction cost as task frequency rises.
- Preserve one navigation owner, one presentation owner, one state owner, and one async owner.
- Define back, swipe-to-dismiss, cancellation, unsaved-data, deep-link, and restoration behavior before changing presentation.
- Keep stale async results from mutating current state. Define listener lifetime, idempotency, duplicate-submit protection, retry, and lifecycle stop.
- Define initial focus, validation-error focus, post-dismissal return focus, keyboard avoidance, submit, dismissal, and hardware-keyboard behavior.
- Preserve stable domain identity, selection, and scroll position across refresh, language changes, restoration, and data updates.
- Protect system-edge gestures, safe areas, bars, home indicator, Dynamic Island, and reachable controls. Custom gestures need semantic alternatives.
- Reflow instead of shrinking. Prove compact and regular contexts, multitasking, rotation, long content, keyboard presence, and Dynamic Type through AX5.
- Prefer native semantic controls. A custom control inherits full responsibility for names, values, traits, actions, focus order, Voice Control, Switch Control, keyboard access, and non-color meaning.
- Treat Arabic as a first-class composition. Use logical directions; isolate mixed Arabic/Latin identifiers, URLs, phone numbers, currencies, numerals, and product codes; preserve task parity in RTL and LTR.
- Request permissions in context with honest purpose and a denial path. Define destructive confirmation, undo or recovery, offline/error feedback, and reachable retry.
- Prefer source-bound native primitives and tokens. Cover light/dark appearance, increased contrast, Reduce Transparency, and material fallbacks.

If meaningful motion exists, hand the trigger, frequency, state owner, directional behavior, and Reduce Motion requirements to `$luma-motion-director`. Do not invent animation mechanics here.

## Bind every assertion to evidence

Follow [evidence-and-runtime-boundaries.md](references/evidence-and-runtime-boundaries.md). Every source record needs a safe relative path, bounded locator, byte count, current SHA-256, substantive observation, and unique ID. Every claim, safety check, verification, and not-applicable decision must resolve to those IDs.

Use the contract statuses exactly:

- Claim: `observed`, `inferred`, or `unknown`.
- Safety: `pass`, `fail`, or `unverified`.
- Verification: `verified` or `unverified` with a supported method.

Unknown claims, failed or unverified safety checks, and unverified domain verification remain blockers. Never turn an inference into an observation or reuse filler prose across domains.

## Hand off without crossing ownership

Return:

- target and authority map;
- current source-evidence inventory;
- the complete 11-domain contract;
- risks and contradictions ordered by task harm;
- decisions authorized for implementation;
- exact `FAIL`, `UNVERIFIED`, and unknown blockers;
- runtime scenarios required for acceptance.

Send source-bound token questions to `$luma-brand-steward`, implementation to `$luma-studio`, rendered scenarios to `$luma-visual-lab`, and independent acceptance to `$luma-proof`. Return the integrated handoff to `$luma`.

The synchronous validator can establish contract completeness and evidence-reference integrity only. It may return `structurallyReadyForStudio: true`, but it always returns `readyForStudio: false`, `sourceEvidenceResolved: false`, and `targetBindingVerified: false`; declared paths, byte counts, and hashes are not current-file proof. Resolve the source registry and exact host target binding asynchronously before workflow. It cannot certify runtime focus, VoiceOver, keyboard avoidance, RTL behavior, restoration, touch ergonomics, performance, or target quality.

Consult [Apple living references](references/apple-living-references.md) for current platform guidance. Treat those external pages as changeable context, not copied package authority.

## Novel interaction feasibility

Consume the selected invention mechanisms and `nativeUXObligations` from `plan_invention_implementation`. Set visible discoverability, equivalent VoiceOver/keyboard controls, focus restoration, asynchronous cancellation, touch ergonomics, ownership, AX5 reflow and Arabic RTL/mixed-script recovery. Challenge interaction novelty that adds memory or gesture tax. Preserve UIKit or SwiftUI architecture authority and backend permissions; return unresolved runtime evidence explicitly.

## LUMA lab integration

Use the Experience Physics Lab to map visible primary actions, navigation edges, recoverable mistakes, and assistive accessibility along the actual user task. Distinguish caller-declared hazards from observed user trials. Do not invent participant data or task-completion rates.

## Native Android V10 lane

Read [Android-native V10 contract](../../references/android-native-category-contract.md). For Pure Pets Android, Beiruti is source-confirmed; inspect actual theme/font resources and never silently use SF Arabic/Roboto. Preserve Android Kotlin/Compose, Activity navigation, real Firebase and user-visible localization. Do not transfer Apple-specific runtime or AX5 proofs to Android.

On Android, use validate_android_ux_contract rather than Apple-only validate_native_ux_contract. Freeze Activity back/predictive back, IME, state owner, process restoration, font scaling, RTL, TalkBack, foldable/tablet needs and denied/error/offline recovery. Structural validation cannot certify the runtime.

## V10 coordinated execution contract

Map the actual task as reachable states, transitions, actions, ownership, recovery and accessible alternatives. Use analyze_experience_path to locate friction; validate_native_ux_contract or validate_android_ux_contract according to platform, and stress_dynamic_type_reflow as modeled overflow guidance only. Explicitly cover keyboard/IME, focus, back/dismissal, offline, permission denial, loading, empty, error, long content, RTL and adaptation. Include platform-specific accessibility semantics and test scenarios; declare unobserved behavior unverified.

## Sovereign — maximum task-appropriate creative standard

Use the strongest available host reasoning and relevant computational tools. For material design, demand genuinely different interaction architectures, product-specific signature mechanisms, optical composition, expressive accessible typography and adversarial comparative critique. Preserve explicit scope; narrow repairs and exact parity must not expand into redesign. State the platform in invention requests; keep model judgment advisory, distinguish declared review from authenticated proof, and never claim a perfect score without independent measured evidence.


## Absolute Omega operating contract

Map entry, success, empty, error, offline, denied, loading and recovery routes. Freeze state ownership, async invalidation and restoration. Verify keyboard/IME focus, touch target and navigation semantics on iOS/iPadOS or Android. Test VoiceOver or TalkBack, large text, RTL and adaptive widths; do not introduce unapproved architecture or hidden actions.

Use `luma_specialist_plan` to obtain the exact criteria for this role. For material delivery produce a distinct current JSON specialist evidence record with the canonical request digest, five unique criterion observations, current source evidence IDs and zero open defects. Submit all nine records through `luma_specialist_review`. This gate is advisory; independent target proof remains mandatory.
