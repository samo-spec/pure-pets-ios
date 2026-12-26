# Cross-Repository Feature Map

Use this file as the first routing layer after bootstrap. It identifies where to look; it does not replace source inspection when implementation details matter.

## Identity, Authentication, RBAC, App Check

**Canonical backend:** `pure-pets-infra`

Primary surfaces:
- Infra: staff auth, user access, permission checks, Firestore/Storage rules.
- Admin: App Check + Firebase Auth + `staff_users` RBAC, PPStaffAuth/RPManager/FUManager.
- Pro: provider/staff auth, role and permission managers, biometric gates.
- Console: ProtectedRoute/session/permission guards.
- iOS/Android: consumer auth/session and App Check clients.

Load `DATA_SECURITY_MAP.md` before changing this domain.

## Marketplace / Catalog / Listings

**Canonical backend:** `pure-pets-infra`

Surfaces:
- Infra: provider marketplace, product/listing functions and Firestore contracts.
- Console: catalog/live-pet management, Command Center workspace.
- Pro: provider marketplace items/branches.
- iOS/Android: marketplace browsing and consumer detail flows.

Preserve existing collection identities and provider ownership rules.

## Pure Lens / Animal Identification

**Canonical recognition and support boundary:** `pure-pets-infra/functions/lensAnimalIdentify.js` and `lensAnimalIdentityCore.js`.

Surfaces:
- Infra: image-based animal identity, uncertainty candidates, and support resolution against live visible `MainKindsCollection` entries.
- iOS: `MyFrames/PureLensPackage` owns scan state and result presentation; the consumer host bridge scopes discovery to the server-validated `mainKindID`.
- Android: Global Search image search is a separate Products flow; do not treat it as a Pure Lens identity client.

An uncertain or failed identity cannot authorize catalog discovery. A user-selected candidate must be validated by Infra before its exact species can be matched to a visible catalog kind. An identified animal with no supported kind remains a valid identity result with no commerce scope.

## Inventory / Stock / Live Animals

**Canonical backend:** `pure-pets-infra`

Surfaces:
- Infra: inventory validation, stock movements, live-pet server contracts.
- Console: stock operations, POS inventory integration, unit/quantity inventory modes.
- iOS/Android: consumer availability/read behavior.

Important invariant: live-animal physical identity and physical return state are not interchangeable with generic quantity stock or financial refund state.

## POS

**Primary operations UI:** `pure-pets-console`

Surfaces:
- Console: sale, transaction history, refunds, live-animal physical return/quarantine.
- Infra: authoritative write validation, payment/refund/inventory mutations.

For live animals, a financial refund is not a physical stock return. Physical acceptance is separately authorized and returns the unit into quarantine, not sellable stock.

## Checkout / Payments / QIB

**Canonical backend/lifecycle:** `pure-pets-infra`

Surfaces:
- Infra: pending order, QIB session/verification, retry/cancel, reconciliation and payment transitions.
- iOS: PPCheckoutCoordinator, order manager, QIB payment manager, payment selection.
- Android: commerce repository/UI and device-only QIB AAR integration.
- Admin/Console: payment/order operational controls.

QIB integration has physical-device constraints. Authentication and cancellation fallback behavior are security-sensitive.

## Orders / Fulfillment / Refunds

**Canonical backend:** `pure-pets-infra`

Surfaces:
- Infra: Orders, FulfillmentOrders, transaction/order transitions, provider/admin fulfillment controls.
- Console: Command Center order/refund workspaces and POS transaction history.
- Admin: payment/order management.
- Pro: provider fulfillment.
- iOS/Android: consumer order status/detail.

Do not infer lifecycle transitions from UI labels; verify server transition contracts.

## Delivery

**Canonical backend:** `pure-pets-infra`

Surfaces:
- Infra: delivery companies, members, requests, driver assignment/status, official fleet, command/outbox/exception records.
- Console: delivery Command Center.
- Admin: delivery-company staff management.
- Pro: delivery company/driver/provider workflows.
- Consumer clients: tracking/status display.

Current security boundary: delivery command/outbox/exception records are callable-owned; direct client read/write is denied. Dedicated delivery permissions must be preserved.

## Pets Hotel / Boarding / Care

**Canonical backend:** `pure-pets-infra`

Surfaces:
- Infra: hotel reservations/stays, rooms, care tasks, medication, health, incidents/media, billing and projections.
- Console/Admin: operational/staff hotel workflows where implemented.
- Consumer clients: owner reservation/stay views where implemented.

Critical invariants:
- clinical/care/medication/health access is capability-scoped;
- sensitive incident/media data must use redacted callable projections when direct Firestore reads cannot safely redact;
- medication administration is a dedicated workflow, not generic task completion;
- mutations remain server/callable controlled.

## Veterinarian / Pharmacy / Services

**Canonical backend:** `pure-pets-infra`

Surfaces:
- Pro: provider vet/pharmacy/service management.
- Admin: staff moderation/management.
- iOS/Android: consumer discovery/detail.

Preserve provider ownership, subscription/plan semantics and server authorization.

## Adoption

Surfaces:
- Infra: authoritative persistence/security.
- Pro: provider adoption management.
- iOS/Android: consumer adoption discovery.

## Chat / Support

**Canonical backend:** `pure-pets-infra`

Surfaces:
- Infra: support, chat notifications, report handling and storage rules.
- iOS: NewChats/ChManager.
- Android: ChManager/chat UI.
- Console/Admin: operational support where implemented.

Media/storage ownership and listener lifecycle are security/performance-sensitive.

## Notifications

**Canonical backend:** `pure-pets-infra`

Surfaces:
- Infra: notification triggers, V2 device registration/deactivation, durable inbox behavior.
- Admin/Pro: notification composition/inbox/device management.
- iOS/Android: push receive/device registration.

Generation cutovers and notification lifecycle ownership must be verified in Infra before changing client behavior.

## Nova / Pury AI

**Canonical runtime:** `pure-pets-infra`

Surfaces:
- Infra: Nova Genkit chat and Pury admin AI.
- Console: Nova UI/runtime adapter and result-card resolution.
- Android/iOS: Nova consumer surfaces where implemented.
- PPAgent: experimental skills/design bundles only.

Never hardcode assistant answers into product UI. Runtime responses remain authoritative.

## Banners / Taxonomy / MainKinds

**Canonical backend:** `pure-pets-infra`

Surfaces:
- Admin/Console: management tools.
- iOS/Android: consumer rendering/filtering.

Do not rename historical Firestore collections or taxonomy identities solely for cleanup.

## Audit / Reports / Reconciliation

**Canonical backend:** `pure-pets-infra`

Sensitive mutations must preserve audit evidence. Reporting/reconciliation code is downstream of source transactions and must not become an alternate mutation path.

## Design Systems

- iOS: `PPDesignTokens.h` and existing PP reusable UI primitives.
- Console: `pure-pets-command-center`, MainLayout/ProtectedRoute/Card/Modal/Toast/PageHeader/ContextBar/DecisionGrid and existing `pp-*` primitives.
- Android: existing Compose/Material 3 design token/theme layer.
- Admin/Pro: existing UIKit/XLForm conventions unless a scoped redesign contract explicitly supersedes them.

Design work must preserve routes, sessions, permissions and business behavior unless the task explicitly changes them.

## Native iOS & Android Performance & Responsiveness

**Client performance owner:** All approved Pure Pets native iOS and Android apps, driven by VOLT Sovereign ($volt).

Surfaces:
- iOS: UIKit/Objective-C lifecycle, existing SwiftUI surfaces, navigation/first frame, scrolling, image pipeline, client cache/request lifecycle, concurrency, memory and energy.
- Android: Kotlin/Jetpack Compose and RecyclerView, Activity lifecycle/navigation, frame pacing, list virtualization, image-loader/cache/prefetch, concurrency, memory and energy.
- Tests: each target repository’s existing XCTest, Macrobenchmark, Perfetto, Gradle and static performance gates.
- Infra: authoritative Firebase schema, indexes, rules, Cloud Functions and callable/backend contracts; route backend changes to Mission Control V3.

Preserve each target repository build/device contract. Consumer iOS requires the connected physical iPhone 13 Pro Max, default DerivedData and no Simulator SDK. Consumer Android follows its local Gradle/device policy and requires physical hardware for performance claims. ORION remains the native visual design authority. VOLT changes client performance only and must preserve UI behavior, accessibility, localization, authorization, and data semantics.
