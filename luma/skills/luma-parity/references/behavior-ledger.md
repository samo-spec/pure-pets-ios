# Behavior ledger

Create one row per observable or integration contract. Split rows when sources, owners, or verification methods differ.

## Ledger schema

| ID | Category | Source owner | Source evidence | Preserved behavior | Target owner | Verification method | Status | Notes |
|---|---|---|---|---|---|---|---|---|
|  |  |  |  |  |  |  |  |  |

Use file and symbol references, schema paths, rule clauses, tests, logs, or runtime artifacts as source evidence. Avoid unsupported prose claims.

## Required categories

Cover every applicable category:

- entry points, routes, deep links, tabs, pushes, presentations, dismissals, and restoration;
- reachable data and interaction states;
- auth, role, permission, subscription, ownership, visibility, and account status;
- request, response, validation, error, and side-effect contracts;
- persistence keys, formats, migrations, caches, and offline behavior;
- analytics events, parameters, ordering, and deduplication;
- loading, retained, empty, partial, stale, delayed, reconnecting, offline, denied, error, retry, and recovery;
- cancellation, debounce, idempotency, repeated input, and stale-result handling;
- paging, sorting, filtering, search, uploads, media loading, and missing media;
- navigation, presentation, focus, keyboard, and scroll ownership;
- stable model, list, navigation, and accessibility identity;
- notifications, delegates, callbacks, listeners, observation, and lifecycle cleanup;
- accessibility, RTL, localization, and motion behavior;
- background, resume, language change, auth change, and interrupted action.

## Compare behavior

Verify outputs and side effects, not only call existence. Check ordering, actor or queue, exactly-once behavior, failure semantics, and ownership lifetime.

For public-facing cross-platform behavior, compare shared models and backend contracts while preserving platform-native presentation. Do not force pixel parity where behavioral parity is the requirement.

## Close the ledger

Require source evidence, target evidence, and an explicit status for every row. Keep removed or changed behavior only when the request or authoritative contract explicitly authorizes it.
