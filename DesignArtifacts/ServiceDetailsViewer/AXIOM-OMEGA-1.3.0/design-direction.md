# AXIOM OMEGA 1.3.0 — Service Details Viewer
## Selected direction: Offer Passport + Decision Dock

### Product job
Help a pet owner understand the service, verify who provides it, understand the existing offer facts, and make a valid contact attempt. This is not a booking, chat, payment or scheduling screen.

### Why this direction won
Six structurally different concepts were rendered at the same 430×844 CSS viewport and compared with the same Arabic content and service image. Decision Dock was the strongest action architecture; Service Manifest had the strongest compact information grouping. The synthesis combines them into one Offer Passport: price, service type and provider identity/verification share one coherent surface. One persistent contact action remains the sole primary action.

### Composition
1. **Native top bar** — existing close/back and share actions, 44-point hit targets, centered localized title.
2. **Service identity** — category eyebrow, 36-point Beiruti title, live/unavailable state. Remove the redundant category-symbol tile when the title and service image already identify the service.
3. **Service image** — existing PPAccessoryRemoteImageView, fixed 208-point height, PPCorner.card (22-point) clipping, cached image and existing blur-hash/fallback behavior.
4. **Offer Passport** — one continuous secondary-surface panel. Price is the dominant numeric fact; service type and optional available date are compact metadata. A divider separates provider identity, avatar and the existing verified state. No duplicate provider sign-in/contact button.
5. **Description** — existing localized heading and full source description, unchanged.
6. **Reviews** — existing rating summary, composer, empty/error/loading states and lazy review list, unchanged.
7. **Decision Dock** — existing persistent 58-point contact button. It remains the only primary action and continues to reflect the store's existing signed-out, loading, unavailable and contact-ready states.

### Visual system — source-owned tokens only
- Background: ppBackground / Light #F8F8F9; Dark #0E0B0C.
- Primary surface: ppSurface / Light #FFFFFF; Dark #171214.
- Warm secondary surface: ppSecondarySurface / Light #F7F1ED; Dark #2B2024.
- Brand action: ppPrimary / Light and Dark #CB2654.
- Soft state surface: ppSoftRose / Light #F6E2E8; Dark #2B2024.
- Primary text: ppTextPrimary / Light #2A1D21; Dark #FFF8FA.
- Secondary text: ppTextSecondary / Light #75666B; Dark #C2B4B9.
- Border: ppSurfaceBorder / Light #EEDDE3; Dark #3B2D32.
- Spacing: PPSpace.screenMargin 20; md 12; base 16; lg 20; xl 24; xxl 32.
- Radius: PPCorner.medium 18; PPCorner.card 22.
- Bottom action: PPBottomDecisionBarGeometry.controlHeight 58; controlRadius 18; preserve safe-area padding.
- Typography: Beiruti-Bold 36 relativeTo .largeTitle for service title; PPAccessoryTypography.price 30; headline 18; body 17; caption/callout for metadata. All sizes must remain Dynamic Type relative.

### Interaction and motion
- One action owner: PPServiceViewerStore.callProvider.
- The provider row explains provider/contact state but does not duplicate the sign-in action.
- Preserve existing action enablement exactly: live service + owner ID + current auth/contact conditions.
- Optional state feedback: crossfade only the contact icon/label within fixed geometry, about 160–180 ms ease-out. No scale/position change, no looping, no spring on state changes. Reduce Motion shows the final state immediately.
- Preserve existing PPServiceViewerPressStyle, which already removes scale animation under Reduce Motion.
- Do not claim call success before the existing tel handoff reports success.

### State coverage
- Service: loading, loaded, cached/offline, missing, error/retry.
- Provider: loading, ready/verified, signed-out, contact pending, owner error/retry.
- Contact: guest sign-in, loading, unavailable, call-ready, handoff failure.
- Reviews: loading, empty, loaded, partial/pagination, retryable error, composer validation, submission, success and retained draft.
- Navigation: close, share, sheet dismissal, return from sign-in and phone handoff.
- Language and lifecycle: Arabic RTL / English LTR, language-change refresh, foreground/background, listener stop and stale-result rejection.

### Accessibility and RTL
- Use leading/trailing, not left/right.
- Keep top-bar and primary action hit targets at least 44×44 points.
- Preserve accessibility header traits, combined status/fact/provider semantics and localized labels.
- Keep the price value as a single accessible reading unit; do not split currency and number order.
- Preserve the existing environment locale and layout-direction owner.
- Validate VoiceOver order, announcements, Switch Control, AX5 reflow, mixed Arabic/Latin and number/currency ordering on a native device before release.

### Performance and stability
- No new Firestore listeners, requests, timers, dependencies or permissions.
- Keep PPServiceViewerStore as the sole async/business state owner.
- Reuse PPAccessoryRemoteImageView and its cache/blur-hash behavior.
- Keep review rows LazyVStack with stable IDs.
- No GeometryReader expansion, matched geometry, blur, shader or continuous animation.
- Avoid changing the UIKit presentation controller.

### RTL / long-content adaptation
- iPhone: one vertical reading path; the Offer Passport follows the image and keeps the provider identity in the same decision object.
- iPad: keep the existing wide split; service description in the main column and the same Offer Passport in the 300-point decision column.
- AX5: hide only the decorative service symbol as current code does; allow title, passport facts and provider details to wrap without truncation; the action may grow vertically rather than clip.
- Compact width: preserve 20-point standard margins and 16-point compact margins; facts may stack when horizontal space is insufficient.

### Acceptance criteria
- Exactly one visible primary contact action.
- Provider card no longer presents a second sign-in CTA.
- Offer Passport contains only source-backed price/type/optional date/provider data.
- No Firestore schema, query, auth, eligibility or review behavior changes.
- All existing service/provider/review retry and empty/error states remain reachable.
- No title, price, currency, provider name or button label clipping at AX5.
- RTL and LTR preserve semantic order and mixed-script readability.
- Reduce Motion removes non-essential transition while preserving final state and focus.
- No stale async callback updates the visible service after navigation or background.
- Xcode build, unit/UI tests and physical-device captures are still required before production readiness.
