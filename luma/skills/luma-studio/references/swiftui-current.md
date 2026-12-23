# Current SwiftUI surface and ownership rules

Resolve the project's deployment target first, then choose from the tier it actually supports. Verify every symbol against current official Apple documentation before use — this file records durable ownership and pairing rules, not a frozen API list.

## Own state with the Observation framework

| Type | Owner in the view | Passing down | Never |
|---|---|---|---|
| `@Observable` class | `@State` | plain `let` property, or `@Bindable` for two-way binding | `@StateObject`, `@ObservedObject`, `@EnvironmentObject` |
| Legacy `ObservableObject` | `@StateObject` | `@ObservedObject` | `@State` |
| Value type | `@State` | `let`, or `@Binding` for mutation | reference wrappers |
| App-wide dependency | `@Environment` with a typed key | `@Environment` | a second global singleton |

`@State private var model = FeedModel()` is correct when `FeedModel` is `@Observable`. Pairing an `@Observable` type with `@StateObject`, or an `ObservableObject` with `@State`, is a defect the source audit reports. Do not migrate a project to Observation unless the deployment target and the parity ledger both allow it.

## Prefer value-driven navigation

- Use `NavigationStack(path:)` with a typed path for a single column, and `NavigationSplitView` for multi-column iPad and Mac layouts. `NavigationView` is superseded.
- Register destinations with `navigationDestination(for:)` so deep links, restoration, and programmatic pops all traverse the same route table.
- Keep one navigation owner. A `UIHostingController` inside a UIKit route must not also host a `NavigationStack` that pushes.
- Model presentation state as an enum of mutually exclusive cases rather than several independent booleans.

## Use the current component vocabulary where it earns its place

- `ContentUnavailableView` for empty, no-results, and error states instead of a hand-built stack.
- `.searchable` with a scoped token model rather than a bespoke search field.
- `Table` for multi-column data on iPad and Mac; `List` with `LazyVStack` sections for dense feeds.
- `.inspector` for a persistent detail pane; `.sheet`/`.popover` for transient tasks.
- `.safeAreaInset` and `.safeAreaPadding` for bars that must not overlap content, rather than fixed padding.
- `.containerRelativeFrame` for proportional layout instead of `GeometryReader` wrapping the whole subtree.
- `.sensoryFeedback` for haptics tied to a state change, so the cue follows the value rather than an imperative call site.
- `.scrollTargetBehavior(.viewAligned)` **requires** a matching `.scrollTargetLayout()`; without it there are no snap targets. Pair `.scrollPosition` and `.defaultScrollAnchor` with stable domain identity.
- `.symbolEffect` and `.contentTransition` for symbol and text state change; keep them value-scoped.

## Respect concurrency isolation

- Annotate UI-owning models `@MainActor`; do not hop actors inside `body`.
- Prefer `.task(id:)` over a fire-and-forget `Task { }` in a view: the identity re-triggers the work and cancels the previous run, and the view lifecycle owns cancellation.
- Make model types `Sendable` where they cross isolation boundaries; conform value types rather than adding `@unchecked Sendable`.
- `nonisolated(unsafe)` disables data-race checking at that declaration. Prove the synchronization or move the state behind an actor.
- Use `AsyncStream`/`AsyncThrowingStream` for continuous producers and check `Task.isCancelled` inside long loops.

## Gate deployment-sensitive API

Guard newer symbols with `@available` on the declaration or `#available` at the branch. The source audit reports an ungated use of the deployment-sensitive surface it tracks, including phase and keyframe animators, navigation transitions, glass and material effects, scroll target and scroll position APIs, container-relative layout, sensory feedback, symbol effects, geometry-change observation, and `ContentUnavailableView`.

When a symbol is unavailable on the supported floor, provide a real fallback composition — not a disabled feature — and record which tier each path serves.

## Use the modern closure signatures

- `onChange(of:)` takes the zero-parameter or `(oldValue, newValue)` form. The single-parameter closure is deprecated and hides the previous value.
- `onGeometryChange(for:of:action:)` replaces a `GeometryReader` used only to read a value.
- Prefer `.foregroundStyle` over `.foregroundColor`, and `.clipShape(.rect(cornerRadius:))` over a bare corner-radius modifier where the shape matters.

## Keep hot paths measurable

Stable domain identity for lists, navigation, and matched geometry; sorting, filtering, decoding, and formatting outside `body`; bounded caches; lazy containers for long content. Performance claims are settled by the measured metrics document the evidence contract requires, not by inspection.
