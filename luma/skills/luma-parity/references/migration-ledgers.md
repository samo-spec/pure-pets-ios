# UIKit, SwiftUI, and Objective-C migration ledgers

Map the complete ownership seam before moving implementation.

## Inventory the seam

Inspect:

- `.h`, `.m`, `.mm`, Swift, storyboard, XIB, and generated interface sources;
- initializers, factories, coordinators, routers, and all call sites;
- public selectors, runtime names, protocols, delegates, data sources, target actions, blocks, and callback queues;
- notification names and payloads, KVC/KVO strings, restoration IDs, reuse IDs, reflection, and serialization names;
- target membership, build phases, bridging headers, module imports, resources, and availability;
- models, services, caches, permissions, media loading, analytics, and tests.

## Build the Symbol Ledger

| Runtime or public symbol | Current owner | New owner | Callers | Compatibility requirement | Target evidence | Final status |
|---|---|---|---|---|---|---|
|  |  |  |  |  |  |  |

Record Swift names, Objective-C runtime names, selectors, protocol conformances, notification names, restoration IDs, and string-based lookups.

## Build the Call-Site Ledger

| Caller path and symbol | Language | Input/output contract | Presentation or action owner | Callback ordering | Migration action | Verification | Status |
|---|---|---|---|---|---|---|---|
|  |  |  |  |  |  |  |  |

Search repository-wide for symbols, selectors, strings, filenames, storyboard IDs, factories, and routes. Re-run the search after switching callers.

## Build the Behavior Parity Matrix

Map all source behaviors to one target owner and one verification artifact. Include routes, back and dismissal, keyboard, auth, permission, language, lifecycle, analytics, persistence, repeated input, cancellation, stale responses, errors, recovery, and accessibility.

## Migrate through one seam

1. Select the narrowest reversible boundary.
2. Build the target implementation without changing unapproved contracts.
3. Add a thin host, representable, or facade only where callers require it.
4. Switch call sites in reviewable groups.
5. Verify runtime presentation, callback ordering, and target membership.
6. Prove exactly one active owner.
7. Retire legacy membership or files only after the ledgers close.

Block two navigation owners, two stores, two listeners, two analytics emitters, or two classes with the same runtime responsibility. Treat renamed compiled backups as duplicate owners.

## Handoff migration evidence

Return before/after ownership, retained compatibility surfaces, retired sources, unresolved callers, parity status, rollback seam, validation actually run, and unverified runtime paths.
