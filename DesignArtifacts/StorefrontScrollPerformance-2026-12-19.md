# Storefront scroll performance handoff

Date 2026-12-19. Consumer iOS local checkout, starting commit `2065df9e`. Target is the seller/provider storefront product grid shown in the supplied 15.39-second Arabic screen recording. The adjacent Marketplace Data View is the reference.

## Findings

- The existing provider query read at most 60 owner documents, with no cursor progression. Marketplace Data View uses bounded cursor reads for full catalog snapshots.
- The storefront performed a linear search for each appearing card and constructed multiple new universal cell view models for the prefetch window and masonry calculations. The reference screen uses prepared records and ordinals.
- The hosting controller published its bottom clearance on every UIKit layout pass, including unchanged values. That could invalidate the entire SwiftUI storefront. Card delegates also retained the controller through its hosted root view.
- The storefront lacked the Data View cell entrance ledger. The compact identity used its existing matched-geometry transition.
- The recording establishes the visual symptom. Source inspection identifies concrete avoidable work and a retention cycle; it does not establish a measured frame-time root cause.

## Local implementation

- `PetAccessoryManager.h/.m` adds a storefront-only complete owner-scoped cursor read using the existing 64-document page helper. It preserves market/pharmacy eligibility, moderation, expiry, used-item policy, nondefault-variant exclusion, global family deduplication and final creation-date sorting. Suggestion consumers keep the existing capped behavior. The storefront rejects an incomplete cache page as definitive and retains the visible preview on failure.
- `PPProviderStorefrontDataBridge.h/.m` adds a cancellable request and a serial background record-build queue. The seed preview is validated against owner/category/variant state. A successful authoritative snapshot uses fresh fetched values and preserves the order of still-present seed IDs. Stale seeds absent from the successful catalog are removed. No production writes or backend schema changes.
- `PPSellerProfileSwiftUI.swift` adds prepared catalog snapshots, cached search projections, revision-keyed masonry layout and equatable lazy grid isolation. Cell appearance passes the existing record ordinal to bounded image prefetch (six neighbors, four in-flight requests, 256 successful keys, 64 recent failures). It guards unchanged bottom insets and breaks the card delegate/controller retention cycle with a weak forwarding delegate. Loaded content is retained during refresh, obsolete requests are cancelled and a final snapshot waits through a drag/fling before replacing visible content. The hero and catalog use lazy stacks; missing hero geometry does not reset the pinned identity. Arabic/English, search, dynamic type, existing card layout, favorites, cart quantity commit, rating and message actions are preserved by source.
- `PPMarketplaceDataViewScreen.swift` exposes the existing cell appearance modifier, reveal ledger and scroll-activity probe for reuse. Existing Data View behavior is unchanged.
- `scripts/storefront_scroll_motion_contract_test.py` updates stale storefront-specific assertions and adds source checks. `scripts/storefront_catalog_projection_runtime_test.py` exercises actual extracted production snapshot/projection/partition logic with host Swift fixtures.

## Verification

| Check | Result |
| --- | --- |
| Swift frontend parse for changed Swift files | PASS |
| Storefront source contracts | 11/11 PASS |
| Host Swift catalog harness | PASS (1,000 product records, 500 unchanged layouts without remeasurement; append, replacement, filtering, Arabic search, resize, empty and duplicate IDs) |
| Marketplace scroll pipeline contracts | PASS |
| Marketplace Omega scroll regression | 9/9 PASS |
| Marketplace masonry host harness | PASS |
| Official identity source contracts | 4/4 PASS |
| Extracted grid type-check against host SwiftUI with application dependency stubs | PASS |
| Git diff whitespace check | PASS |
| Full app compile/link, physical-device install, actual animation and frame/memory measurements | UNVERIFIED |

Broader static suites had unchanged baseline failures: Provider Atlas (provider preview and old grid-identity assertions), and public advertiser profile (pet-ad route and message-loading assertion). Verified by substituting the pre-change seller source in the same scripts. These were outside the storefront repair. Firecore's general local preflight also reported 10 missing mapped checkpoints across broader backend domains. No live Firebase calls or deploys were performed.

## Device follow-up

Run the approved `run ios users` shortcut when explicitly requested. On the same physical iPhone and build/cache conditions, compare several cold/warm scroll runs through a large provider catalog, rapid flings and reversals, opening/returning from details, search and reset, Arabic RTL and English, accessibility sizes/Reduce Motion, offline/retry and cart quantity/favorite actions. Inspect Animation Hitches, Time Profiler, Allocations and memory plateau. Verify stable compact identity while scrolling far down. A full owner snapshot can read more documents than the old 60-document cutoff; measure long-catalog first-content latency and read cost. The snapshot approach does not present network pages progressively because complete ordering and search are maintained.

No production deployment, rules/index updates, app build or install. Existing uncommitted edits in other files were untouched.
