# Pure Pets Users iOS · Home scrolling and image reuse

30 December 2026 · Users workspace on Sac.local · HEAD 11a34751 with concurrent unpublished work · Debug, physical iPhone 13 Pro Max, iOS 27.2.1 (24B156)

**Status**  Home card regression reproduced and corrected in an isolated test. The performance and craftsmanship scores remain unassigned. No release certification.

The visible flash and the data requests have separate causes. A lazy Home row can be reconstructed without a new catalog query. A reconstructed card cleared the existing picture before asking the cache, then delayed even a memory hit during a fast scroll. Favorite and public seller lookups also outlived only the mounted card. A section revision, image binding, Firestore cache read and outbound network request are four different events.

## Measurements and limits

**Built, installed and launched on the iPhone.** The standard Users shortcut returned zero. The first attempt lost the shared DerivedData directory before linking. The retry used the shortcut’s isolated build root and existing resolved packages. The signed Debug build log is /Volumes/XCodeTemp/PurePets-VOLT.6aoGj12K/resume/UsersBuild/Logs/ios-users-20261230-193730.log. The wrapper log is resume/phone.log. The installed candidate was launched at 19:48. The compiled app’s debug library SHA-256 was 6804ce26330fa83f0e14ec9bd74f96d01a0a9d9f634a3bffa32ac3198bc69452. All 24 records in ready.sha matched after the build. Build warnings include existing non-Sendable completion conversions and extension version 1.4.0 against parent 1.4.2. No provisioning settings or versions were changed.

### Apple Instruments

Time Profiler with os_signpost, 13 second requested process launches. Durations below use matching app PID, signpost name, identifier and interval. Totals are summed rebuild intervals per launch, in milliseconds. Revisions are HomeStore presentation changes. Launch recordings did not control server data, pre-existing cache contents or gestures. They cannot distinguish an empty disk cache from a warm one.

| Recording | Elapsed s | Rebuilds | Sum ms | Longest ms | Revisions | Thermal state |
|---|---:|---:|---:|---:|---:|---|
| before_launch1 | 13.83 | 13 | 53.713 | 11.258 | 18 | Nominal thermal state |
| before_launch2 | 13.84 | 13 | 60.962 | 12.087 | 18 | Nominal thermal state, Fair thermal state |
| before_launch3 | 13.93 | 14 | 52.697 | 10.036 | 17 | Fair thermal state |
| after_launch1 | 13.80 | 8 | 50.324 | 17.395 | 16 | Fair thermal state |
| after_launch2 | 13.80 | 9 | 46.893 | 8.238 | 18 | Fair thermal state |
| after_launch3 | 13.78 | 7 | 29.719 | 8.76 | 16 | Fair thermal state |

Baseline median sum 53.713 ms. Longest single recorded baseline rebuild 12.087 ms. Do not treat the sum as launch time, frame time or total main-thread cost. A 13-second sample containing a scroll is different from an idle one. No causal estimate follows from one pair.

The after_launch traces used the installed image candidate before the subsequent Objective-C formatter change. All three had Fair thermal state and no identified drag. Median summed rebuild duration moved from 53.713 to 46.893 ms and the median count from 13 to 8. The longest individual interval increased from 12.087 to 17.395 ms. Runs had different card exposure and baseline runs included gestures, so this comparison is descriptive. The slowest 17.395 ms rebuild began at 2,993.577 ms. Of 13 main samples there, three included the price path, including formatter regeneration. Localization, card construction and pet presentation also appeared. A separate 14.058 ms shelf update included 12 main samples. Samples overlap and cannot be summed into causal elapsed times.

Each of three launches emitted 15 memory misses and 15 disk completions. The observed total was 45 disk completions and zero uncached completions on the instrumented path. These are launch observations without per-image identifiers. They are neither unique-image counts nor a network audit. No equivalent cache-source markers existed on the baseline.

Animation Hitches, process-specific rows only.

| Recording | Elapsed s | App hitches | Total hitch ms | Hang risks | Thermal state |
|---|---:|---:|---:|---:|---|
| baseline_scroll | 38.93 | 1 | 16.668 | 0 | Fair thermal state |
| final_scroll | 52.89 | 0 | — | 0 | Fair thermal state |

The baseline attachment had one 16.668 ms hitch about 19.893 s in. No target scroll was confirmed during it. The 915 display frame lifetimes lack a process field and the 941 vsync markers have 1 ns marker widths. They do not establish app FPS, frame deadlines, or dropped-frame rate. The failed initial Instruments recording and intermediate builds were excluded. The 52.892 s attachment contained 18,514 app main-thread samples and zero attributed hitches or hang risks. No matching scroll interval was confirmed. An independent stack count found 191 inclusive order-rail samples, 181 in companionCurrentStep, with activity in each five-second window. Core Graphics and AttributeGraph also appeared heavily. The earlier sample was a different content state. Do not attribute all rendering costs to the order rail or use the zero as a scroll result. Neither an adaptive 120 Hz result nor a comparison with a fixed 60 Hz device is established.

### Host measurements

Replayed 1,000 independent card mounts cycling through shelf positions 1–8 during active scrolling, then idled and dismantled each surface. The same scoped 240 × 144 variant was already present in the memory double. The baseline used the original update method and the same test surface. This measures assignments and calls, not frames or traffic.

| Card method | Cleared visible image | Immediate foreground and background hit | Deferred | Loader calls through settle |
|---|---:|---:|---:|---:|
| Before | 1,000 | 0 | 500 | 1,000 |
| Integrated | 0 | 1,000 | 0 | 0 |

Reproduction files are remount.py, remount.log and the old and new Swift fixtures in the session folder.

Extracted the production Marketplace partition in optimized Swift on the Mac. Each timed block has 1,000 repeated lookups after populating the cache for a two-column, 170 pt, unchanged revision. Median of nine blocks in milliseconds. Synthetic row heights, no scrolling, rendering or networking. Repeated retrieval is the only operation covered.

| Rows | Original | First optimized run | Integrated rerun |
|---:|---:|---:|---:|
| 250 | 1.502667 | 0.149625 | 0.172583 |
| 2,000 | 10.434250 | 0.149084 | 0.172583 |

The subsequent currency fixture used the same current digit converter in both arms and a fresh versus reused formatter. Each entry is the host median of five 600-price batches. English (en_QA) 116.587 → 28.401 ms and Arabic (ar_QA) 135.896 → 30.910 ms. Timing depends on host contention. Parity covered mutable currencies, zero, negative, fractional and fallback values, worker isolation and the eight-key bound. A discarded digit shortcut changed the handling of Devanagari input. The integrated narrow path passed nil, empty, bidi, mixed-script, composed-character and mutable-input cases across ten workers. The initial test used a code-unit oracle that did not preserve Foundation's composed-character behavior. The retained test compares the original nonliteral replacement semantics.

### Device tests

Signed Debug build, ProMotion-capable iPhone 13 Pro Max. XCUI automation used the selected physical device, the installed account and real content. The test checks UI state, with no configured performance baseline. A passing interaction check does not imply a responsive screen. The scroll metric covers dragging and deceleration during each measured block. Three samples per completed test, after the warm-up. Fast Home uses four fast upward and four fast downward swipes. Marketplace checks for a populated list, verifies movement, then uses two fast swipes each way. Regular Home uses three swipes each way. XCTest also performs an unreported measurement iteration.

#### Image and price fixes

Bundle home-ui.xcresult • 2 passed, 1 failed, 0 skipped. Test log home-ui.log.

Debug library SHA-256 d92f889ef633177de36db2a144d66ef9b1480c13e9b12d1bf386444d6f79ec49.

| Route | Mean fps | Mean hitch ms/s | Individual hitch ms/s | Individual hitch counts | Mean hitch ms | Mean measured s |
|---|---:|---:|---|---|---:|---:|
| Home fast | 73.972 | 46.858 | 9.79, 16.75, 114.03 | 2.00, 4.00, 23.00 | 119.452 | 2.533 |
| Marketplace | 35.566 | 492.198 | 548.90, 473.30, 454.39 | 60.00, 65.00, 64.00 | 1225.885 | 2.492 |

The first item returned after reversal. The back control returned to Home with the shop launcher within the 2 pt tolerance.

Regular Home stopped at Pure_PetsUITests.m line 340 after about 47 seconds. XCTest could no longer match the Home scroll identifier. Orientation changed during retries and the device reported a different app PID later. The underlying cause is unknown. The recorded crash list did not show a new Users crash at this time. No regular-speed metric was produced. The test result remains failed. The optional post-failure device diagnostic stopped waiting for a terminal and was cancelled after the test. The result and metrics were recovered from the finalized XCResult.

#### Scroll follow-up

Bundle scroll-ui.xcresult • 2 passed, 1 failed, 0 skipped. Test log scroll-ui.log.

Debug library SHA-256 409b40a9a13019365959109331d13ceceed327c4d830fc58b95ffff6c17fb316.

| Route | Mean fps | Mean hitch ms/s | Individual hitch ms/s | Individual hitch counts | Mean hitch ms | Mean measured s |
|---|---:|---:|---|---|---:|---:|
| Home fast | 68.993 | 106.067 | 3.32, 180.56, 134.33 | 1.00, 30.00, 25.00 | 269.462 | 2.533 |
| Marketplace | 33.532 | 519.359 | 561.90, 575.37, 420.80 | 58.00, 57.00, 62.00 | 1311.197 | 2.525 |

The first item returned after reversal. The back control returned to Home with the shop launcher within the 2 pt tolerance.

The failed tests are listed in the XCResult. Incomplete metrics have not been imputed.

The first device scroll numbers were captured after the image and currency work. There is no same-gesture baseline from before those fixes. The first fast Home run varied widely. Marketplace was consistently slow. XCTest reported zero for its frame-count field despite nonzero durations, frame rates and hitch counts. No frame count, refresh rate guarantee, inferred dropped-frame count or display utilization is derived from that field. The Debug build, thermal load, network, changing live content, other Mac builds and system activity are uncontrolled.

#### What replaced Home

The exported failure hierarchies from both bundles show the same Arabic Pure Lens camera screen, including its close button, camera guidance and lock shield. On both occasions XCTest had issued swipes only, with no Lens tap. The follow-up trace also contains PureLensStore and camera initialization. Screen replacement explains why the identifier disappeared. This supersedes the earlier uncertainty about orientation. No camera result was approved or shared. The two failures remain in the history.

Instruments active_scroll-ui.trace covered 19.602 s during the second regular test before the process ended. The device reported Serious thermal state in this recording. One complete 2,457.857 ms drag and deceleration interval was captured. Of 1,808 sampled main-thread leaves during that interval, 483 were in AG::Graph::UpdateStack::update, 363 in AG::Graph::propagate_dirty and 300 in AG::Subgraph::update. A separate reviewer also identified AttributeGraph as the largest binary by top frame across the whole trace. One stack touched a favorite lookup. No Home rebuild, section revision or instrumented image-source event was seen in this interval. A missing event does not demonstrate a cache hit or zero traffic. The attachment started after Home launch and did not contain a complete forward and reverse cycle.

The average hitch time was worse on the second run of both comparable tests. Fast Home moved from 46.858 to 106.067 ms/s and Marketplace from 492.198 to 519.359 ms/s. The wall-clock sample variation and lack of matched thermal data prevent attribution to a specific code change. Both remain open performance issues. The serious state was observed specifically in the later partial regular recording, not directly measured during those two test blocks.

Concurrent local work after scroll-ui updated the order-motion guard, retained-height handling, restoration checks and Marketplace reveal ledger. The corresponding local Users wrapper completed successfully, with the signed Debug build log at /Volumes/XCodeTemp/PurePets-VOLT.6aoGj12K/resume/UsersBuild/Logs/ios-users-20261230-204705.log. The targeted Home rerun includes those changes and the subsequent drag fix. Neither prior fast-scroll comparison certifies that later binary.

## Tracking matrix

File names map to exact repository paths below. Lines are in the reviewed checkout unless labelled old. Where no paired measurements exist the status says what was actually tested. The Users worktree already contained performance edits and other local development. The results describe the integrated version. They cannot isolate a specific contributor.

| ID and source | Baseline and cause | Correction or retained behavior | After and status |
|---|---|---|---|
| H01 · HomeView.swift 285, 1530 · HomeComponents.swift 6507, 6579, 6613 | Lazy vertical rows recreate horizontal cards. Shelf appearance prepares the next row. An idle scroll has no reason to request the catalog. | Keep stable shelf IDs, bookmarks and one vertical virtualization boundary. Empty public drains return at HomeStore.swift 1401. | Host scroll policy passed including 450 ms active and idle drains. No section event in the first recorded scrolling interval. A real network log is still required. |
| H02 · PPUniversalCellSwiftUI.swift old 8161, 8162 → 8252, 8295, 8312 | A new product surface cleared its pixels before the loader. Ordinal 4 and above waited for settle even with the exact image in memory. | Probe the exact account, URL and processor before clearing or deferral. Cancel the previous binding. Mirror foreground and background without a fade. Retain cold miss and custom loader paths. | Recycled card 7 during a fling failed with the old method, passed with the current method on a simulated UIKit surface. Memory only. Cold or evicted restored cards can still wait for settle. |
| H03 · HomeUniversalCard.swift 52 · HomeHeroV2View.swift 1089 · HomeComponents.swift 1664, 1875 | Legacy product, hero and pet profile could bind placeholders on warm remounts. | Probe the actual display size. Initialize the portrait once per scoped URL, retain cutout cancellation, fallbacks and local artwork. | Host legacy product and hero warm/cold tests pass. Portrait, Vision output and iOS 15 device appearance need review. |
| H04 · AppRemoteImage.swift 10, 33, 362, 403, 567, 575 | A new SwiftUI binding could show a placeholder while Kingfisher checked the same variant. Same URL across accounts needed fresh identity. | Scoped SHA-256 key keeps the full URL including versions. Shared auth observer, single lookup per binding, immediate hit. Existing 80 MiB thumbnail memory limit, 600 s expiry, separate 200 MiB disk limits for originals and shared cache. No extra image cache. | Host account/version/processor mismatch and stale callback tests passed. Identical URLs with replaced content still require an upstream revision or invalidation. No disk hit ratio or byte savings measured. |
| H05 · AppRemoteImage.swift 443, 453, 506, 527, 540, 585 · PPMarketplaceCompatibilityCard.swift 167 | Deferred probes, retries and low priority prefetch can outlive cells or hold visible loads at low priority. | Track task ownership, cancel only the subscriber, promote a joined transfer, guard scope at delivery, keep custom modifiers. Background decoding and downsampling remain in Kingfisher. | Host cancellation, late delivery, coalescing priority and once-only completion passed. Disk timing, visible priority and real bytes still need device traces. |
| H05a · AppRemoteImage.swift 686 | Loader callbacks alone could not distinguish a memory hit from a disk result. | Instruments events for immediate probes, asynchronous pipeline completion source and prefetch outcome. No identity values. | Feed probe counts are per lookup. Shared pipeline events can include other screens. Uncached does not imply HTTP. Failed callbacks on the SwiftUI path are not counted by the imperative failure event. |
| H06 · PPUniversalCellSwiftUI.swift old 3844 → 1400, 1487, 2006, 3988 · PPUniversalCellHelper.m 362, 451 | Each recreated signed-in card could ask for the favorite document again. A detail write can occur without an observed card notification. | Share concurrent reads per user, collection and item. For up to 30 s after a known result use the Firestore local document, up to 256 timestamps. Retry an unknown cache result. Reset on account/background, preserve forced checks, adoption semantics and write confirmation. | Controlled test merged two requests to one and reflected an offscreen local write. A warm remount still checks local storage. External changes can wait for revalidation. Production read counts unknown. |
| H07 · PPUniversalCellHelper.m 182, 898, 925, 963 · PPUniversalCellSwiftUI.swift 6627 | Distinct cards from one seller could request identical profile data concurrently. | Merge only overlapping main-thread lookups keyed by viewer, owner and marketplace, pharmacy or public ad. Do not reuse service-specific ratings or keep completed results. | Foundation fixture used one leader for 32 subscribers. Reentrancy, errors, logout and separation pass. Sequential remounts may fetch fresh seller data. |
| H08 · HomeRepository.swift 48, 219, 303 · PPHomeDataBridge.h 50 · PPHomeDataBridge.m 976 · HomeStore.swift 1334, 1381, 1406, 1413, 2029 | Guest resets and source bursts caused redundant recomposition. A scoped arrival could be confused with global completion. | Drain bursts once. Coalesce public events during scroll. Process urgent changes in order, reject old owners, keep global and scoped loading separate and avoid duplicate shelf requests. | Host reset, active scroll, refresh, account replacement and both completion orders passed. Device rebuild and event counts above. |
| H09 · PPBannersManager.m 753, 758, 818, 839, 855 | Main-queue JSON and repeated promotion projection, invalid ETag acceptance and old-account cached delivery. | Parse and project on URLSession callback queue, retain accepted ETag, reuse same identity, reject invalidated deliveries. | Foundation projection tests cover Arabic/English fallback, nulls, ordering and interval. No measured thread time delta. |
| H10 · HomeStore.swift 3015, 3035 · PPMarketplaceDataViewStore.swift 572, 649 | Speculation can compete with visible cards. | Home warms at most two upcoming images with bounded attempts. Low power, offline, inactive and identity guards. Marketplace cancels stale tasks and bounds successful keys. | Source and policy checks. Home's 24-key budget counts attempts including failures until reset. Visible requests bypass that budget. No battery or memory claim. |
| H11 · PPHomeHostingController.swift 65, 75, 84 · HomeStore.swift 263, 379, 421 · PPHomeDataBridge.m 743, 954, 1019 | Appearance and activation can coincide and trigger redundant refresh. | One start per store. Visibility uses a 60 s freshness limit and the bridge a 1.2 s minimum. Account switches bypass cooldown. Remove listeners on stop. | Source guards traced. Background and return paths need device verification. |
| H12 · HomeHeroPortraitStore.swift 60, 81, 88, 118 · HomeView.swift 2684 | Public illustrations have a separate path from pet photos. | Retain 12 MiB memory and 20 MiB disk, generation check at six hours, in-flight sharing and recovery. | Inspected. Public art is never a source for private URLs. Real-device stale replacement and disk eviction open. |
| H13 · PPHomeZoneComponents.swift 2415, 3298 · HomeStore.swift 530, 2193 | Zone can reappear as the feed recycles. | Request only idle count signals, coalesce loading and validate the active category on completion. | Source review. No count-query trace for a populated returning account. |
| H14 · PPIntroViewController.m 494, 505 · PPUniversalCellSwiftUI.swift 2011, 3612 | Baseline Time Profiler showed launch animation work and favorite state assignment. Cards repeatedly created number formatters. | Concurrent work moved intro file processing off main, gated unchanged setters and shared fixed decimal formatters. | Intro main-stack samples 70, 75, 74 before. The other session’s formatter fixture reports 1,384 parity cases. No on-device localization certification. |
| H15 · PPUniversalCellViewModel.m 200, 330 · GM.m 2384 · PPChatsFunc.m 160 | The slowest launch rebuild included preparing card prices. Creating a formatter per card regenerates ICU state. The digit converter visits 20 mappings even for Latin prices. | Reuse up to eight immutable formatter configurations per thread, keyed by exact currency and fractional mode. Skip replacement only for printable ASCII and the two price spaces. Preserve Foundation for all other input. | Isolated parity and worker tests pass. See the host timing note above. No claim that this alone resolves the measured interval. |
| H16 · HomeView.swift 843, 2896, 3901 · PPOrderLivingHandoffRail.swift 236, 252, 263 | During the idle attachment the current-order marker updated throughout. | Existing companion visibility, app state, active-scroll, Reduce Motion, assistive technology and terminal-order guards are present. Retain the confirmed status and visual cadence. | Idle rendering work remains open. Compare identical visible and hidden order states under Core Animation and Energy Log before changing motion. |
| D01 · PPDataViewVM.m 119, 619, 630, 654, 757, 857 · PPMarketplaceDataViewStore.swift 536 | Current sources supply snapshots. Repeating a full snapshot as a next page would duplicate results. | Preserve no next-page append, one start per mounted store, cancellable tokens, stale-result rejection and off-main construction. | Source inspected. Backend pagination and device stress against large live datasets remain unverified. |
| D02 · PetAccessoryManager.m 539, 567, 578 | Potential cost of building full catalog snapshots and repeated list entry. | Keep existing public visibility, descending order and 250 item global limit. Decode model dictionaries and filter away from the main queue. Preserve separate category and pharmacy paths. | Source review. The 2,000-row synthetic layout case does not establish a live 2,000-item query. |
| M01 · PPMarketplaceDataViewScreen.swift 1345, 1414, 1501, 1794, 1810 | Repeated mosaic lookup touched unchanged input. Card appearance schedules image work. | Reuse partition for matching geometry and revision. Preserve relayout for changed content and density. | Host measurements above. Initial packing, layout passes and FPS are separate costs. |
| M02 · PPMarketplaceDataViewStore.swift 1029, 1245, 1312 · PPMarketplaceDataViewBridge.m 1427, 1449 | Redundant draft counts for sorting, delayed callbacks during a section transition. | Skip sort-only recount. Guard delayed provider changes on both sides of the wait, defer during scrolling, limit parallel identity lookups. | Three provider and filter host tests passed. Live filter and offline recovery remain open. |
| M03 · PPMarketplaceDataViewScreen.swift 295, 328, 815 · PPMarketplaceDataViewComponents.swift 474, 555, 568 | Lazy height estimates reached the root screen, then a write-only controller field. Scroll coordinates continued publishing after the seam stopped changing. Dock updates could reset a section more than once. | Measure only for replacement, guard delayed floor writes and clears. Reset once per section revision. Bound only the decorative seam coordinate after 420 + 34 points. Preserve true offsets, geometry, overscroll and pinned controls. | Independent extracted Swift comparison matched 4,632 positions and 54 height cases. Simulated preference changes fell from 4,519 to 1,217 overall, and 3,188 to 0 at depth. Device hitches are a separate measurement. |
| M04 · PPMarketplaceDataViewScreen.swift old 1605, 1705, 1749 → 1591, 1614, 1618, 1719 | Every new card began hidden and scheduled a reveal, even at depth. Only wave replay was bounded. | Preserve the initial eight animations and the per-wave ledger. Show later cards immediately with stable identity, including reorder and accessibility paths. | Host replay of the extracted reveal logic changed initial hidden and queued counts from 250 to 8. All 250 remounts appeared immediately in both runs. All 250 reduced-motion examples appeared immediately. See reveal-test.py and reveal-test.log. No claim of pixel validation. |
| H17 · PPUniversalCellSwiftUI.swift 1533, 2001, 2347, 3375, 3956, 6394 | Offscreen cart stores published repeated idle states. Unknown to negative favorite replies invalidated the card without changing the heart. Controls recomputed account identity multiple times. | Keep the tri-state response. Notify on saved transitions including a different identity. Evaluate selection once per control. Skip idle-to-idle resets and retain pending writes. | Extracted Combine test passed 1,000 offscreen cycles with no redundant changes or identity reads, plus account transitions, write confirmation, failure and fallback cards. An independent source review checked these deltas and flagged both stale height clears, now guarded. |
| H18 · HomeView.swift 755, 1511 · HomeComponents.swift 7080, 7343, 7376, 7403, 7416, 7424, 7474 · HomeRouter.swift 46 | Both ordinary swipe tests failed at Pure_PetsUITests.m 340. Both failure hierarchies showed the Pure Lens camera rather than Home. Only motion-enabled horizontal movement latched the button’s previous drag veto. | Track actual movement in global coordinates in any direction, independently of the optical effect, through release and cancellation. Preserve Button, VoiceOver, Switch Control and the horizontal scrub. No blanket scroll-phase veto because mere touch tracking can start that phase. | 11 existing Lens checks passed. See the targeted rerun. An intentional camera launch, gesture cancellation, assistive input and both language directions still need hands-on verification. |
| H19 · HomeView.swift 311, 343, 1530 · HomeStore.swift 449 | During one recorded regular drag and deceleration, AttributeGraph work dominated sampled main-thread leaves. This does not identify a single SwiftUI owner. | Keep the finding open. The same-build SwiftUI instrument and view update reasons are needed before changing broad invalidation or animation behavior. | 1,146 out of 1,808 in-window main-thread samples ended in three graph operations. Serious thermal state. No automatic transfer of this result to fast Home or Marketplace. |
| Q01 · Pure_PetsUITests.m 315, 350, 378 | Different lists and empty screens can yield misleading scrolling metrics. | Target Home and a populated Marketplace, assert movement, reverse direction and test Home position on return. | See device results. Opening individual details, state restoration after termination and explicit refresh still require separate runs. |

### Device stability exception

An intermediate binary exited about 2.74 seconds after launch while Animation Hitches was starting. The crash report interim-192907.ips identifies a Firestore assertion during LevelDbTransaction::Commit, reached through AcknowledgeBatch. The linked Firestore source at Firestore/core/src/local/leveldb_transaction.cc line 217 requires the database write to succeed. The log lacks the underlying status. The device storage fields were inconclusive. No evidence connects that failure to a Home read, and the final edits were not installed yet. A normal launch at 19:31:10 stayed on the same PID through 27 seconds. This is an unresolved reliability issue. Do not clear persistence or infer that the failed trace verified scrolling.

## Regression record

Named suite before edits passed 26 of 44 scripts. The integrated run passed 42 of 58. New failures relative to the original suite are none. Two existing source contracts changed during concurrent work. Their passing results cannot be credited as runtime improvements. Counts refer to scripts, not individual assertions.

| Script | Baseline | Integrated |
|---|---|---|
| home_admin_order_parity_test | Fail | Fail |
| home_care_gateway_static_test | Pass | Pass |
| home_community_gateway_static_test | Pass | Pass |
| home_companion_index_spacing_test | Fail | Fail |
| home_companion_intelligence_static_test | Fail | Fail |
| home_companion_switcher_apex_test | Fail | Fail |
| home_companion_switcher_glass_navigation_regression_test | Pass | Pass |
| home_config_freshness_test | Pass | Pass |
| home_context_carousel_sov12_test | Pass | Pass |
| home_context_cta_width_test | Pass | Pass |
| home_context_hero_compact_test | Fail | Fail |
| home_context_hero_insets_test | Pass | Pass |
| home_discovery_refinement_test | Fail | Fail |
| home_explore_sov12_static_test | Pass | Pass |
| home_fast_scroll_regression_test | Pass | Pass |
| home_image_identity_regression | Pass | Pass |
| home_liquid_section_border_static_test | Fail | Fail |
| home_main_kind_hero_sync_runtime_test | Fail | Fail |
| home_marketplace_hero_surface_sov11_test | Fail | Fail |
| home_media_first_load_regression_test | Pass | Pass |
| home_notifications_entry_static_test | Pass | Pass |
| home_off_hero_layout_test | Pass | Pass |
| home_performance_core_static_test | Pass | Pass |
| home_pet_category_mismatch_artwork_test | Fail | Fail |
| home_promotion_carousel_runtime_test | Pass | Pass |
| home_pure_lens_static_test | Pass | Pass |
| home_quick_action_geometry_test | Fail | Fail |
| home_scroll_batch_policy_runtime_test | Pass | Pass |
| home_scroll_budget_static_test | Pass | Pass |
| home_scroll_hot_path_regression_test | Pass | Pass |
| home_section_surface_static_test | Fail | Fail |
| home_service_media_width_regression_test | Pass | Pass |
| home_volt_pulse_load_scroll_contract_test | Fail | Pass |
| home_volt_snapshot_image_regression_test | Pass | Pass |
| marketplace_command_dock_v3_activation_test | Fail | Fail |
| marketplace_omega_scroll_regression_test | Fail | Pass |
| marketplace_pinterest_runtime_test | Pass | Pass |
| marketplace_pp_menu_helper_static_test | Fail | Fail |
| marketplace_scroll_pipeline_contract_test | Pass | Pass |
| marketplace_straight_deck_test | Fail | Fail |
| official_marketplace_identity_static_test | Pass | Pass |
| performance_concurrency_safety_regression_test | Pass | Pass |
| phase11_marketplace_search_static_test | Fail | Fail |
| phase12_performance_resilience_static_test | Pass | Pass |
| volt_home_marketplace_runtime_test | — | Pass |
| home_refresh_batch_runtime_test | — | Pass |
| marketplace_provider_refresh_runtime_test | — | Pass |
| volt_feed_image_ownership_test | — | Pass |
| volt_promo_projection_test | — | Pass |
| volt_feed_currency_runtime_test | — | Pass |
| volt_home_warm_thumbnail_test | — | Pass |
| volt_feed_digits_runtime_test | — | Pass |
| home_account_batch_runtime_test | — | Pass |
| volt_recycled_thumbnail_runtime_test | — | Pass |
| feed_favorite_reads_runtime_test | — | Pass |
| feed_owner_reads_runtime_test | — | Pass |
| volt_marketplace_geometry_runtime_test | — | Pass |
| volt_card_observation_runtime_test | — | Pass |

The hero destination exercise passed its behavioral cases then failed a source assertion on the expected number of rebuild calls. Other remaining assertions need review against the current product design. Additional checks outside this named group found failures for price and stock, provider presentation, profile loading and the My Ads whole-unit price assertion. No claim of a clean regression suite. Independent source review confirmed the memory hit key matches the installed Kingfisher defaults and that per-card lookups can duplicate. The host doubles do not verify Firebase billing or on-device rendering.

### Failure triage

These are the first outstanding expectations by script. The run logs preserve the full output. Keep each failure open until a product check or an updated requirement resolves it.

| Area | Outstanding expectation |
|---|---|
| Admin order and companion index | Living-companion branch and compact portrait dimensions. |
| Companion intelligence and switcher | Browsing checkmark, active-row gradient direction and layout. |
| Context hero and mismatched pet category | Both match a specific living-plate background declaration. |
| Discovery and liquid border | Expected source delimiters or selected-accent injection do not match. |
| Category-to-hero synchronization | Rebuild invocation count, after successful page resolution scenarios. |
| Marketplace hero, quick actions and shelf surface | Exact gradient stop, height, type layout and opaque-surface source checks. |
| Command dock, helper menu and straight deck | Expected component boundaries, menu count and background view. |
| Phase 11 | Exact minPrice assignment pattern in PetAccessory.m. The separate formatting and aggregation assertions passed. |

## Open verification

- Collect same-build, same-account, same-catalog scroll traces with a recorded gesture path. Separate memory hits, disk hits, HTTP transfers, Firebase reads and revisions. Record request count, bytes, cancellation and wrong-image checks. Protect private identifiers.
- Compare stable launch and relaunch with cold and warm caches on an older 60 Hz iPhone and ProMotion hardware. Use device display deadlines and application frame data for frame pacing and touch latency.
- Run a slow network, loss and recovery, offline cache misses, large live inventory and corrupt images. Exercise memory warnings, background, navigation back, pull-to-refresh, changing accounts, categories and detail writes.
- Capture allocations, retained controllers, leaks, GPU overdraw, energy and thermal trends. Check RTL/LTR, large text, VoiceOver, Reduce Motion, visual parity, gestures and restoration. No destructive cache clears, production data writes or network settings changes were used.
- Require independent device replay and disposition of every remaining failure before any score.

## Reproducibility

Checkout  `/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS`

Trace root  `/Volumes/XCodeTemp/PurePets-VOLT.6aoGj12K` · current session  `/Volumes/XCodeTemp/PurePets-VOLT.6aoGj12K/resume`. Host logs in priced-check, scroll-check and lens-check. Source hashes in ready.sha (image candidate), priced.sha (formatting) scroll.sha (scroll changes) and lens.sha (gesture correction, including intervening local edits). Initial UI results in home-ui.xcresult with ui-results.json and ui-metrics.json. The follow-ups are recorded separately in scroll-ui.log and retry-ui.log. Original card snapshot in resume-original. Raw measurements in BASE/times.txt, AFTER/times.txt, resume/final-layout/times.txt and resume/metrics.json. Trace storage on the external volume is temporary. The code and this report stay in the local repository.

| Source | Repository path |
|---|---|
| GM.m | `Pure Pets/GM.m` |
| PetAccessoryManager.m | `Pure Pets/MainApp/Accessories/AccessFiles/PetAccessoryManager.m` |
| PPBannersManager.m | `Pure Pets/MainApp/Banners/PPBannersManager.m` |
| PPDataViewVM.m | `Pure Pets/MainApp/ModrenAppVC/PPDataView/PPDataViewVM.m` |
| PPMarketplaceCompatibilityCard.swift | `Pure Pets/MainApp/ModrenAppVC/PPDataView/PPMarketplaceCompatibilityCard.swift` |
| PPMarketplaceDataViewBridge.m | `Pure Pets/MainApp/ModrenAppVC/PPDataView/PPMarketplaceDataViewBridge.m` |
| PPMarketplaceDataViewComponents.swift | `Pure Pets/MainApp/ModrenAppVC/PPDataView/PPMarketplaceDataViewComponents.swift` |
| PPMarketplaceDataViewScreen.swift | `Pure Pets/MainApp/ModrenAppVC/PPDataView/PPMarketplaceDataViewScreen.swift` |
| PPMarketplaceDataViewStore.swift | `Pure Pets/MainApp/ModrenAppVC/PPDataView/PPMarketplaceDataViewStore.swift` |
| PPIntroViewController.m | `Pure Pets/MainApp/ModrenAppVC/PPIntroViewController.m` |
| PPHomeDataBridge.h | `Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Bridge/PPHomeDataBridge.h` |
| PPHomeDataBridge.m | `Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Bridge/PPHomeDataBridge.m` |
| HomeHeroPortraitStore.swift | `Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Data/HomeHeroPortraitStore.swift` |
| HomeRepository.swift | `Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Data/HomeRepository.swift` |
| PPHomeHostingController.swift | `Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Hosting/PPHomeHostingController.swift` |
| HomeStore.swift | `Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/State/HomeStore.swift` |
| HomeComponents.swift | `Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views/HomeComponents.swift` |
| HomeHeroV2View.swift | `Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views/HomeHeroV2View.swift` |
| HomeUniversalCard.swift | `Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views/HomeUniversalCard.swift` |
| HomeView.swift | `Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views/HomeView.swift` |
| PPHomeZoneComponents.swift | `Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views/PPHomeZoneComponents.swift` |
| PPChatsFunc.m | `Pure Pets/MainApp/NewChats/helpers/PPChatsFunc.m` |
| PPOrderLivingHandoffRail.swift | `Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderLivingHandoffRail.swift` |
| PPUniversalCellHelper.m | `Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellHelper.m` |
| PPUniversalCellSwiftUI.swift | `Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift` |
| PPUniversalCellViewModel.m | `Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellViewModel.m` |
| AppRemoteImage.swift | `Pure Pets/Shared/Components/AppRemoteImage.swift` |
| Pure_PetsUITests.m | `Pure PetsUITests/Pure_PetsUITests.m` |
