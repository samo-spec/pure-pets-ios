# Motion contract

Use motion to communicate state, hierarchy, causality, feedback, or spatial continuity. Keep static behavior complete before adding motion.

First choose one explicit decision with `$luma-motion-director`: `none`, `delete`, `reduce`, `feedback`, `transition`, `direct-manipulation`, or `ambient`. `none` and `delete` have zero phases and no animation mechanism. Every executable decision has one to six phases. Product motion intent owns whether motion should exist and why; animation mechanics own the concrete native API, values, timing, easing/spring hypothesis, identity, and performance plan.

## Define the phase model

Answer before implementation:

1. What changed?
2. What triggered the change?
3. Which state owns the motion?
4. What remains interactive?
5. Can the user interrupt or reverse it?
6. What happens on cancellation or disappearance?
7. What is the completion state?
8. What preserves meaning with Reduce Motion enabled?
9. What is the spatial and temporal attention order across phases?
10. Which velocity changes communicate intent instead of ornament?
11. Does a haptic or audio cue add information, and what happens when unavailable?

## Choose native mechanisms

- Use value-scoped SwiftUI animation for explicit state changes.
- Use interactive springs only for measured direct manipulation.
- Use matched geometry only with stable identity and single ownership.
- Use phase or keyframe APIs only when the deployment target and state model justify them.
- Use UIKit transitions or `UIViewPropertyAnimator` for UIKit-owned interruptible motion.
- Use Core Animation for deliberate layer behavior that has been profiled.
- Use haptics only when feedback improves comprehension.

Derive timing, velocity, curve, and spring behavior from the target's motion language, interaction distance, phase purpose, and measured behavior. Treat sample values as hypotheses, never universal tokens. Choreograph one attention path; avoid simultaneous effects competing for focus.

## Reject unsafe motion

- Reject decorative infinite loops and perpetual ambient work.
- Reject broad implicit animation without an explicit value or state owner.
- Reject animation that delays the dominant action.
- Reject non-interruptible direct manipulation.
- Reject duplicated state created only to stage spectacle.
- Reject unbounded blur, shadow, particles, masks, transparency, or offscreen composition.
- Reject motion whose meaning disappears under Reduce Motion.

## Verify motion

Capture start, intermediate, interruption, reversal where applicable, cancellation, completion, gesture continuity, phase order, lifecycle stop, haptic/audio fallback, Reduce Motion behavior, and measured frame pacing on required devices. Mark uncaptured phases `UNVERIFIED`.
