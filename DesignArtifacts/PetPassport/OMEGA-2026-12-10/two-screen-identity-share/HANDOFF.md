# Pure Pets Pet Passport — Two-Screen OMEGA Handoff

**Status:** IN PROGRESS — concept selected, native implementation pending verification  
**Target:** iOS consumer app, UIKit-hosted SwiftUI Pet Passport route  
**Scope:** Identity/overview page, share-preview page, and the existing share-card renderer only.

## Frozen scope and contracts

- Preserve the Care page, Add/Edit Pet Profile editor, pet list, app tab bar, UIKit navigation owner, and unrelated repository work.
- Preserve existing pet profile and private-passport reads, care journal ownership, authentication/session checks, account-switch invalidation, stale-result rejection, and portrait refresh behavior.
- Keep the share projection fixed: pet name, species/category, breed when present, portrait or neutral paw placeholder, and owner-reported provenance.
- Never share ownerPassport fields, owner notes, care history, ownerCareRecords, veterinarian records, birth date, sex, microchip/tag/registration/passport references, account identifiers, or private metadata.
- The displayed preview and UIActivityViewController must receive the same UIImage instance. Opening/cancelling the native share sheet is not delivery confirmation.
- Preserve Arabic RTL, English LTR, Beiruti typography, PP semantic tokens, light/dark appearance, Dynamic Type, and native accessibility.

## Design selection

Selected direction: **Provenance Plate** (C01), with compatible source-boundary and exact-preview contributions from C05 and C06.

- Identity becomes one compact portrait/name/taxonomy/age plate.
- Owner-reported birth date and sex move into a distinct, explicitly owner-sourced details surface.
- Edit and share-preview remain visible, grouped secondary actions.
- View care records remains the single persistent primary action.
- Share preview displays the exact fixed artifact, a concise included-content summary, and a separate private-data boundary.
- The renderer becomes a balanced landscape identity document; it does not add any fields to the share allowlist.

## Validation boundary

Six distinct Figma concept boards were rendered and inspected. Native implementation, Xcode build, physical-device captures, VoiceOver, AX5, dark appearance, interruption motion, and performance remain to be verified. Independent reviewer/agent execution is unavailable in the current host; all model critique is sequential and must not be described as independent certification.

## Change log

- 2026-12-10 — Inspected the two supplied screens, current SwiftUI owner, share renderer, data/session contracts, localization, design tokens, and previous iPhone 13 Pro Max evidence.
- 2026-12-10 — Explored six structurally distinct directions and rendered six editable Figma boards, each pairing identity and share-preview screens.
- 2026-12-10 — Selected Provenance Plate with compatible source-boundary and exact-share-preview mechanisms. Native source implementation is the next step.
- 2026-12-10 — Implemented the Provenance Plate in the existing UIKit-hosted SwiftUI route. Identity/profile taxonomy and age are presented separately from private owner birth-date/sex fields; edit/share-preview controls are grouped; share preview now exposes its included scope and private-data boundary.
- 2026-12-10 — Reworked the existing share renderer into a balanced RTL/LTR document while preserving the strict share allowlist. The native activity sheet now receives the current preview UIImage instance rather than forcing a second render.
- 2026-12-10 — Added Arabic and English localization for owner-reported details, included share content, and private-data boundary. Added Reduce Motion-aware local page navigation and bidi isolation for mixed-script values.
- 2026-12-10 — New focused provenance/privacy/accessibility tests pass (6/6). Existing passport static, guided-flow, and form-engine regression tests pass (10/10). Xcode device build is running; native visual/runtime verification remains pending.
