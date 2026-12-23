# SwiftUI, UIKit, and Objective-C engineering

Inspect deployment targets, language modes, frameworks, package versions, target membership, and existing ownership before choosing an implementation route.

## Choose the correct owner

| Concern | Prefer |
|---|---|
| Ephemeral focus, presentation, or selection | View-local value state |
| Child mutation of parent value | Binding or existing callback contract |
| Feature state and async operations | Existing store, model, controller, or service boundary |
| Session, auth, language, or routing | Existing app-level owner |
| UIKit-owned route | `UIHostingController` with narrow inputs and outputs |
| Specialized UIKit leaf | `UIViewRepresentable` or `UIViewControllerRepresentable` |
| Objective-C callers | Narrow Swift facade with proven `@objc` names and callback semantics |

Keep one state owner, one navigation owner, and one live listener owner.

## Apply SwiftUI patterns safely

- Select Observation or `ObservableObject` from the supported deployment range and project conventions.
- Own an observable reference at the correct lifetime boundary.
- Pass small values, bindings, and actions to subviews instead of exposing the entire store unnecessarily.
- Use stable IDs; never use index or offset identity for mutable collections.
- Keep sorting, filtering, decoding, network work, and expensive formatting outside hot `body` paths.
- Use structured concurrency and explicit cancellation.
- Model mutually exclusive reachable states with an enum or established project equivalent.
- Preserve route-driven navigation, deep links, restoration, and dismissal semantics.

## Preserve UIKit and Objective-C contracts

- Preserve public headers, selectors, runtime class names, protocol conformance, delegates, data sources, callback ordering, notification names, KVC/KVO strings, restoration identifiers, reuse identifiers, and target membership.
- Preserve weak ownership where existing delegate lifetime requires it.
- Convert models at one bridge boundary instead of duplicating domain types.
- Keep compatibility shells thin, reversible, and free of duplicated business logic.
- Verify all Swift exposure, generated interfaces, bridging headers, module imports, and availability annotations.

## Use native interaction

Preserve expected navigation stacks, split views, tabs, toolbars, sheets, popovers, alerts, confirmation, menus, context menus, focus, keyboard avoidance, scrolling, selection, interactive back, dismissal, pointer, and restoration behavior. Consult current official Apple documentation for APIs and platform guidance when facts may have changed.

## Test public seams

Prioritize store and controller unit tests, route and callback tests, state snapshots, accessibility tests, localization and RTL tests, cancellation and stale-result tests, and migration parity tests. Avoid brittle assertions against private SwiftUI view structure.
