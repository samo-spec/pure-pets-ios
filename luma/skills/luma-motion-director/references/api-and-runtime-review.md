# Native motion API and runtime review

## SwiftUI families

Review motion created through:

- `.animation(_:value:)` and broad `.animation` use;
- `withAnimation`;
- `Transaction(animation:)`, transaction animation assignment, and `.transaction`;
- `.transition` and `.contentTransition`;
- `.navigationTransition`;
- `.matchedGeometryEffect`;
- `TimelineView(.animation)`;
- `.symbolEffect`;
- `.scrollTransition`;
- `.phaseAnimator` and `PhaseAnimator`;
- `.keyframeAnimator` and `KeyframeAnimator`;
- `.repeatForever` and autoreversing animation.

Require explicit state/value scope, one owner, stable identity where topology changes, deployment availability, cancellation/lifecycle behavior, and a Reduce Motion equivalent. A transition describes insertion/removal behavior but does not justify why motion should occur.

## UIKit and Core Animation families

Review Swift and Objective-C forms of:

- `UIView.animate`, `animateKeyframes`, and `transition`;
- `animateWithDuration:`, `animateKeyframesWithDuration:`, and `transitionWithView:`;
- `UIViewPropertyAnimator`;
- custom `UIViewControllerAnimatedTransitioning` / interactive view-controller transitions;
- `CABasicAnimation`, `CAKeyframeAnimation`, `CAAnimationGroup`, `CASpringAnimation`, and `CATransition`;
- `CADisplayLink`.

Confirm the owning object, retained animator/display-link lifetime, interruption and completion callbacks, cancellation cleanup, presentation/model-layer synchronization, disappearance/background stops, and deallocation. Core Animation and display-link work require target-device profiling.

## High-signal source hints

The V8 analyzer should raise review hints for:

- meaningful motion without a visible Reduce Motion path;
- broad SwiftUI animation not scoped to a value;
- infinite repeat and repeat/autoreverse/display-link work without paired lifecycle stop;
- explicit UI durations above 0.3 seconds without known justification;
- ease-in UI response;
- animated scale to zero;
- animated frame, bounds, constraints, or layout passes;
- unstable identity, excessive compositing, or availability risks already covered by the broader analyzer.

Comments, string literals, identity transitions, nil animation, paused timelines, zero-duration UIKit calls, nonzero subtle scale, and unanimated layout must not be promoted into motion findings solely by lexical coincidence. Conversely, a declaration such as `reduceMotion = false`, an unused preference token, an unrelated task `.cancel()`, or a lifecycle callback stopping a different owner must not suppress a finding. Accept only semantic Reduce Motion APIs/branches close to the motion operation and lifecycle cleanup paired with the repeating-motion owner.

Every analyzer result remains `STATIC_HINT`. Inspect types, owners, branches, target availability, and runtime behavior before deciding severity or remediation.

## Runtime matrix

Capture the smallest matrix that proves the contract:

| Axis | Required observations |
|---|---|
| Phase | Start, every intermediate phase, completion |
| Interaction | Rapid retrigger, interruption, reversal, cancellation, concurrent input |
| Lifecycle | Disappear, dismiss, background, foreground, restore, owner release |
| Identity | Insert, delete, reorder, refresh, navigation transition, stale-result rejection |
| Accessibility | Reduce Motion normal launch and live change; equivalent state/feedback; assistive input paths |
| Direction | Arabic RTL and English LTR; directional symbol, origin, gesture, and spatial continuity |
| Content | AX5, long localized content, loading/error/recovery states |
| Performance | Required device, actual refresh conditions, frame pacing, CPU/GPU/render work, expensive effects |

Static images can establish start or completion appearance but cannot prove interpolation, interruption, reversal, lifecycle stop, stable identity over time, or frame pacing. Video without target, device, state, timestamp, and source binding is not sufficient evidence.
