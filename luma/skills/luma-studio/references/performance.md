# Performance contract

Treat budgets as target-specific hypotheses until the project owner or repository defines them and measurement confirms them.

## Protect hot paths

- Keep synchronous disk, network, decoding, parsing, and heavy formatting off the main actor.
- Use stable domain identity for lists, navigation, focus, and matched geometry.
- Bound image, data, and rendered-content caches according to measured target needs.
- Cancel lifecycle-owned tasks, subscriptions, listeners, uploads, and prefetch work.
- Prevent stale results and repeated-input duplication.
- Avoid geometry feedback loops and unnecessary global invalidation.
- Use lazy loading, bounded queries, downsampling, and measured prefetching where appropriate.
- Minimize expensive material, transparency, masking, shadow, blur, and offscreen rendering on hot paths.
- Preserve availability and actor isolation.

## Measure the target

Use repository-authorized tools and configurations. Collect applicable evidence from:

- build diagnostics;
- Time Profiler;
- SwiftUI update or body recomputation diagnostics;
- Core Animation and frame-pacing instruments;
- Allocations and Memory Graph;
- launch, resume, and signpost metrics;
- network and image-loading traces;
- required-device scrolling and interaction traces;
- energy diagnostics for sustained work.

Record scheme, configuration, commit or worktree state, device, OS, dataset, action sequence, run count, result, artifact path, and timestamp.

## Diagnose before optimizing

Map observed symptoms to measured causes. Avoid asserting that a view is created once, that a device always reaches a refresh rate, or that a successful build proves runtime performance. Verify any cache size, launch time, frame time, layer count, or memory threshold against the current target contract.

## Report honestly

Separate static risk, measured regression, measured improvement, and unavailable profiling. Mark device-only or authorization-blocked evidence `UNVERIFIED`; never award performance credit from source inspection alone.
