# LUMA design review

Start with a person, a decision and the most costly mistake. Trace what they see, what they touch, what changes and how they recover. Name the part of the current experience worth preserving before proposing changes. Match the work to the request. An audit should leave the product unchanged.

## Review a product shelf

1. Compare a one-line item without a fact, a two-line item with a fact, both facts together and a sold-out item. Repeat in Arabic and English. Include delayed images, unavailable data, error, retry and success. Preserve stable product identity, quantities and the existing cart and favorite actions.
2. Measure the photograph, title, optional rows, price and action as a group. Check the row containing the tallest item. Compare price and action baselines across siblings. Track unused space before the action and verify the shortest card at the largest supported text setting. A uniform card height alone cannot establish a good composition.
3. If the image and action are protected, do not resize them to hide an empty row. First remove hidden constraints and adjust the title and fact group. Preserve readable gaps, intrinsic content heights and a stable action anchor.
4. Reuse the same metadata component for options and pet suitability. Distinguish them by meaning and localized label. Confirm announcements for both, either or neither. Ensure a rapid tap while content refreshes still acts on the same item.
5. Compare default, pressed, loading, selected, disabled, out of stock, unavailable and failed states. Record which result the backend actually confirms. Never show an optimistic update as a confirmed purchase.

## Brand

A valid brief describes the brand. Only the trusted host can verify its source. For Pure Pets bind typography.fontFamily to Beiruti and typography.sourceEvidenceId to a current asset record. Check the weights and Arabic shaping in the actual renderer. Retain platform text scaling. Keep approved logo artwork intact.

The palette tool accepts roleBindings when a verified source explains why two roles may use the same paint. For example, pass {"ppDestructive":{"token":"ppError","source":"Design decision reference"}} only if that decision exists. Leave the mapping absent when its meaning differs. The observation remains a declaration until the host verifies it.

## Creative comparison

Describe each concept using decision order, information visible before each choice, action owner, state persistence, exit and recovery. Compare the actions in order and the resulting state transitions with the baseline. Map equivalent Arabic and English verbs before counting concepts. A different noun, translation, color or animation alone earns no credit. Unclassified terminology requires a concrete interaction trace.

For each serious alternative record a benefit, a displaced cost and an observation that would overturn it. Compare the same real item, locale, text scale and failure moment. Keep an option that reduces errors even if it takes one extra tap. Require observed evidence for preference claims. If none is available, explain what remains a hypothesis.

## Motion

Specify cause, visible delta, stable anchor and who cancels the effect. Compare against an immediate state change. Preserve initial velocity on interruption and keep the semantic end state with Reduce Motion. Test a second tap halfway through, navigation away, app backgrounding, cell reuse and failed network completion. Confirm loops stop after removal. A static capture cannot establish frame pacing.

The spring tool emits a SwiftUI interpolating spring using physical values. Type-check recommendations against the target SDK. The settling estimate describes a model. Measure real rendering, interruption, dropped frames and focus on a permitted device.

## Native UX

Test each sibling control independently. Verify the accessibility tree and focus order after navigation and recovery. Check escape actions and restore focus after dismissing options. Use logical anchors. Verify price and currency as one readable value, including mixed scripts. Give gestures an equivalent VoiceOver or TalkBack action. Check both hit-target dimensions and reflow at large text sizes.

The scanner uses local Swift scopes. Custom wrappers, aliases, cross-file properties, conditional compilation and actual announcements need inspection. Trace the responsible owner before escalating a warning.

## Visual evidence

Pass individual foreground and composited background pairs. Include frame or bounds for every visible text role in each layout variant. Supply spacingPt, horizontalPaddingPt and verticalPaddingPt in the type stress container. Omitted metrics are unmeasured. Compare sibling baselines and verify against a render at native scale.

The PNG inspector estimates repeated strokes on tinted bands. It can miss small text, photos, transparent materials, gradients and atypical letterforms. Manually confirm a flagged area and check unmeasured roles. A whole-screen contrast estimate cannot clear individual labels. Test light, dark, increased contrast, both directions and every layout breakpoint.

## Report

Give the actionable finding, relevant control, evidence, risk, smallest correction and acceptance test. Keep package results separate from source inspection, pixel observations, compiler checks and device observations. Never infer field performance, originality, Apple certification or permission to ship from a score.
