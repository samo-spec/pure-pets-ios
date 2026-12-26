# Data & Security Trust Map

## Trust Boundary

Pure Pets clients are not trusted to establish authorization by UI visibility. Server/rules authorization is authoritative.

Baseline path for sensitive writes:

`authenticate -> authorize permission/scope -> validate input -> execute domain logic -> persist -> audit`

A UI permission check improves UX but never replaces server enforcement.

## Core Identity Layers

1. Firebase App Check protects application/backend entry points where configured.
2. Firebase Authentication establishes user identity.
3. Staff/provider/customer role, ownership and permission checks establish authorization.
4. Branch/region/resource scope narrows authorization where the domain supports scoped access.
5. Callable/server mutation boundaries protect invariants that clients cannot safely enforce.

Do not collapse these layers into a single “is admin” or “is staff” check.

## Firestore Authority

`pure-pets-infra/firestore.rules` is authoritative for direct Firestore access. Cloud Functions may intentionally expose safer, redacted or computed projections beyond what direct Firestore reads can safely provide.

Known canonical collection identities include `UsersCol`, `PublicUserProfiles`, `staff_users`, `PermisstionsCol` (historical spelling is intentional), `Orders`, `FulfillmentOrders`, `ProviderLedger`, `petAccessories`, `stockMovements`, `branches`, `agents` and other domain collections defined by Infra.

Never rename a collection because its spelling looks wrong without an explicit migration design.

## Callable-Only / Projection Patterns

Use callable/server paths when:

- a mutation requires multiple invariants or audit logging;
- direct rules cannot safely redact fields;
- a command must be idempotent/concurrency-controlled;
- business state spans multiple records;
- role/capability-specific projections differ materially.

### Pets Hotel

Hotel records can contain customer identity, billing and pet health/clinical information.

- general hotel access is permission/scoped;
- billing permissions are separate from general hotel visibility;
- care/medication/health access is capability-specific;
- incident/media records may require redacted server projections;
- medication administration remains a dedicated operation;
- direct client mutations are not an acceptable shortcut around callable validation.

### Delivery

Delivery company/member/request access uses dedicated delivery/provider/assignment permissions and ownership semantics.

`deliveryCommands`, `deliveryOutbox` and `deliveryExceptions` are durable server-owned operational records. Direct client read/write is denied; consumers use server projections/commands.

Driver authority (Infra `deliveryDriverWorkspace.js`, `deliveryCompanies.js`):

- Official Pure Pets workforce drivers are staff (`staff_users` + workforce driver grant). Their only task writer is `executeDriverDeliveryTask`; `updateCompanyDeliveryStatus` refuses staff official drivers (`OFFICIAL_FLEET_DRIVER_WORKSPACE_REQUIRED`).
- Partner-company drivers progress `deliveryRequests` only through `updateCompanyDeliveryStatus`, which re-checks the live membership inside the transaction, computes `otpVerified` on the server and keeps only proof URLs under the request's own storage path.
- `getMyDeliveryCompanies` (contractVersion 2) returns server-resolved workspaces/contexts with capabilities. Clients route from these projections; client role inference is not authorization.
- Notifications V2: Pro (`pro_ios`) may host the `staff.delivery` scope only (`STAFF_SCOPE_HOST_APP_IDS`). Such a registration is a staff identity (no provider scopes, no `providerIds`, staff capability only) and is authorized against the active staff record and `loadDriverIdentity`. Pro never hosts dispatcher or other staff scopes. Partner driver/company pushes address the recipient as `providerId: uid`.

### Payments / Orders / Fulfillment

Payment/order transitions are lifecycle operations, not arbitrary document edits. Verify allowed transitions and authentication adapter behavior in Infra. QIB session creation, verification, retry and cancellation must not bypass server authentication or payment state contracts.

### Inventory / Live Animals

Generic quantity inventory and individually identified live-animal inventory have different invariants. Ring/tag/unit identity must survive sale/refund/return flows where applicable. A financial refund is not evidence that the physical animal has returned. Physical return acceptance is permission-gated and must place the animal in the appropriate quarantine/non-sellable state until release conditions are satisfied.

## Storage

Firebase Storage rules in Infra are authoritative for upload/read ownership. Chat/media/card/cage or other legacy paths with weaker historical validation require extra scrutiny; do not assume a storage path is safe because a client currently uploads to it.

## Audit

A missing audit record on a sensitive write is a defect when the domain contract requires audit. Audit logging must capture enough actor/action/resource/outcome context to support operational review without leaking secrets.

Audit data does not itself grant authorization.

## Secret Boundary

Never ingest or persist into agent memory:

- `.env` contents;
- API keys, private keys or signing material;
- Google/Firebase service credentials;
- APNs credentials;
- QIB secrets/session credentials;
- auth caches/tokens;
- customer/user PII unrelated to the engineering task.

The project brain may record that a secret-bearing file exists, but not its contents.

## Approval Boundary

Canonical memory and historical handoffs may document that an action was approved in the past. They are **never live approval** for:

- production mutation;
- deployment/publish/release;
- destructive migration/deletion;
- wallet/signing actions;
- secret access;
- bypassing security controls.

Live authority must be obtained from the current control plane/user interaction.

## Security Change Checklist

Before changing a sensitive domain:

1. identify direct-read versus callable boundaries;
2. identify actor types and permission keys;
3. identify ownership/scope restrictions;
4. identify state transition/idempotency/concurrency rules;
5. identify audit requirements;
6. inspect tests/rules for negative access cases;
7. verify that the proposed UI/client behavior does not create a bypass path;
8. update this map only when the architectural boundary actually changes.
