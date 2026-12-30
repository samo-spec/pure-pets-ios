"""Pure-Python VOLT + PULSE contract tests for Users iOS Home load, progressive
sections reveal, 120Hz scroll hot-path isolation, and off-main image pipeline.

Note: Static/source and state-machine contract verification only. Physical-device
Xcode / Instruments xctrace runtime benchmarking remains a separate gate.
"""

from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "Pure Pets"
HOME = APP / "MainApp/ModrenAppVC/SwiftUIHome"

HOSTING = (HOME / "Hosting/PPHomeHostingController.swift").read_text()
BRIDGE = (HOME / "Bridge/PPHomeDataBridge.m").read_text()
ADAPTER = (HOME / "Data/HomeModelAdapter.swift").read_text()
STORE = (HOME / "State/HomeStore.swift").read_text()
VIEW = (HOME / "Views/HomeView.swift").read_text()
COMPONENTS = (HOME / "Views/HomeComponents.swift").read_text()
UNIVERSAL_CARD = (HOME / "Views/HomeUniversalCard.swift").read_text()
UNIVERSAL_CELL = (
    APP / "MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift"
).read_text()
REMOTE_IMAGE = (APP / "Shared/Components/AppRemoteImage.swift").read_text()


def simulate_screen_phase(
    loaded_sources: set[int],
    has_any_content: bool,
    has_categories: bool,
    came_from_cache: bool = False,
    source_errors: dict[int, str] | None = None,
    refresh_pending: bool = False,
    current_phase: str = "coldLoading",
) -> str:
    """Mirrors HomeStore.updateScreenPhase() progressive shell reveal semantics."""
    errors = source_errors or {}
    core_sources = {0, 2, 4, 5, 9}  # mainKinds, accessories, ads, services, homeConfig
    shell_sources = {0, 9}  # mainKinds, homeConfig
    core_finished = core_sources.issubset(loaded_sources)
    shell_ready = shell_sources.issubset(loaded_sources)
    can_reveal_progressively = shell_ready and (has_any_content or has_categories)
    has_failures = bool(errors)

    if not (core_finished or can_reveal_progressively):
        if not has_any_content:
            return "warmLoading" if came_from_cache else "coldLoading"
        return current_phase

    if not has_any_content and not has_categories:
        if errors:
            return f"failed:{next(iter(errors.values()))}"
        return "empty"
    if refresh_pending:
        return "refreshing"
    if has_failures and core_finished:
        return "partial"
    return "loaded"


class HomeVoltPulseLoadScrollContracts(unittest.TestCase):
    def test_hosting_splash_reveal_is_low_latency(self):
        self.assertIn("initialCoverLookupAttempts < 2", HOSTING)
        self.assertIn(".now() + 0.025", HOSTING)
        self.assertIn("let duration = UIAccessibility.isReduceMotionEnabled ? 0.0 : 0.22", HOSTING)
        self.assertNotIn("0.40", HOSTING)

    def test_bridge_offloads_transforms_and_deduplicates_initial_config_fetch(self):
        self.assertIn("bridgeTransformQueue", BRIDGE)
        self.assertIn("com.purepets.home.bridge.transform", BRIDGE)
        self.assertIn("QOS_CLASS_USER_INITIATED", BRIDGE)
        self.assertGreaterEqual(
            BRIDGE.count("dispatch_async(self.bridgeTransformQueue") + BRIDGE.count("dispatch_async(projectionQueue"),
            7,
            "Expected promotions, accessories, medicines, ads, services, pets, and reminders offloaded",
        )
        # Cache, HTTP and error deliveries must share a serial order.
        promo = BRIDGE.split("- (void)startPromotionListenerForGeneration:", 1)[1].split("#pragma mark", 1)[0]
        self.assertIn("DISPATCH_QUEUE_SERIAL", promo)
        self.assertIn("dispatch_async(projectionQueue", promo)
        self.assertIn("deliveredProjection &&", promo)
        self.assertIn("publishError:error source:PPHomeBridgeSourcePromotions", promo)
        self.assertGreaterEqual(promo.count("isRefreshGenerationCurrent:generation"), 3)
        self.assertNotIn("PPSaveForLaterUpdatedNotification", BRIDGE)
        self.assertIn("[self refreshFetchingServerConfig:NO];", BRIDGE)
        self.assertIn("return [self refreshFetchingServerConfig:YES];", BRIDGE)
        self.assertIn("if (fetchServerConfig) {\n        [self refreshHomeConfigFromServer];\n    }", BRIDGE)
        self.assertIn("fetchHomeItemsOfKind:AccessTypeFood mainCategoryID:0 limit:48", BRIDGE)
        self.assertNotIn("fetchHomeItemsOfKind:AccessTypeFood mainCategoryID:0 limit:250", BRIDGE)

    def test_progressive_screen_phase_and_state_machine_invariants(self):
        phase_fn = STORE.split("private func updateScreenPhase()", 1)[1].split(
            "private func buildContextHeroPages()", 1
        )[0]
        self.assertIn("let shellSources: Set<Int>", phase_fn)
        self.assertIn("let canRevealProgressively = shellReady && (hasAnyContent || !state.categories.isEmpty)", phase_fn)
        self.assertIn("guard coreFinished || canRevealProgressively else", phase_fn)
        self.assertIn("else if hasFailures && coreFinished", phase_fn)

        # Cold start before shell sources arrive stays in loading.
        self.assertEqual(simulate_screen_phase({0}, False, True, came_from_cache=False), "coldLoading")
        self.assertEqual(simulate_screen_phase({9}, False, False, came_from_cache=True), "warmLoading")
        # As soon as mainKinds + homeConfig arrive with categories, Home exits full-screen skeleton
        # so Hero, Category Rail, and per-section skeleton rails render progressively.
        self.assertEqual(simulate_screen_phase({0, 9}, False, True), "loaded")
        # Early transient error on one slow source does not flash partial banner until core finishes,
        # and empty categories + no content never declares empty/failed until all 5 core sources finish.
        self.assertEqual(
            simulate_screen_phase({0, 9}, False, False, source_errors={2: "timeout"}),
            "coldLoading",
        )
        self.assertEqual(
            simulate_screen_phase({0, 9}, False, True, source_errors={2: "timeout"}),
            "loaded",
        )
        self.assertEqual(
            simulate_screen_phase({0, 2, 4, 5, 9}, False, True, source_errors={2: "timeout"}),
            "partial",
        )
        self.assertEqual(simulate_screen_phase({0, 2, 4, 5, 9}, False, False), "empty")
        self.assertEqual(
            simulate_screen_phase({0, 2, 4, 5, 9}, False, False, source_errors={2: "offline"}),
            "failed:offline",
        )

    def test_store_and_adapter_memoize_view_models_facts_and_formatters(self):
        self.assertIn("private var cardViewModelCache: [CardViewModelCacheKey: PPUniversalCellViewModel]", STORE)
        self.assertIn("private var productFactsCache: [ProductFactsCacheKey: HomeProductFacts?]", STORE)
        self.assertIn("private var relativeDateFormatters: [String: RelativeDateTimeFormatter]", STORE)
        self.assertIn("if cardViewModelCache.count > 512", STORE)
        self.assertIn("if productFactsCache.count > 512", STORE)
        self.assertGreaterEqual(STORE.count("cardViewModelCache.removeAll(keepingCapacity: true)"), 3)
        self.assertGreaterEqual(STORE.count("productFactsCache.removeAll(keepingCapacity: true)"), 3)
        self.assertIn("viewModelProvider: ((Any, PPCellContext) -> PPUniversalCellViewModel)? = nil", ADAPTER)
        self.assertIn("arabicAgeFormatter", ADAPTER)
        self.assertIn("englishAgeFormatter", ADAPTER)

    def test_home_view_hoists_category_accent_and_avoids_per_row_userdefaults(self):
        self.assertIn('@AppStorage("pp.marketplace.usesMainKindAccentColors") private var usesMainKindAccentColors = false', VIEW)
        self.assertNotIn('UserDefaults.standard.bool(\n            forKey: "pp.marketplace.usesMainKindAccentColors"', VIEW)
        zoned = VIEW.split("private func zonedContent(", 1)[1].split("private func renderRows(", 1)[0]
        self.assertIn("let rowBorderAccent = selectedMainKindAccent", zoned)
        self.assertIn("return ForEach(Array(rows.enumerated()), id: \\.element.id)", zoned)
        self.assertIn(".environment(\\.homeSectionBorderAccent, rowBorderAccent)", zoned)

    def test_featured_pet_card_and_shelf_preference_respect_scroll_activity(self):
        featured = COMPONENTS.split("struct HomeFeaturedPetCard: View", 1)[1].split(
            "private func petPhoto(", 1
        )[0]
        self.assertIn("@Environment(\\.homeVerticalScrollActive) private var verticalScrollActive", featured)
        self.assertIn("animationEnabled: !reduceMotion && !verticalScrollActive", featured)
        self.assertIn("playbackEnabled: !verticalScrollActive", featured)
        self.assertIn(".onChange(of: verticalScrollActive)", featured)
        self.assertIn("!verticalScrollActive,", featured)

        shelf = COMPONENTS.split("private var standardShelf: some View", 1)[1].split(
            "private func railCards(", 1
        )[0]
        self.assertIn("onPreferenceChange(HomeProductInformationRegionsKey.self)", shelf)
        self.assertIn("transaction.disablesAnimations = true", shelf)

    def test_offscreen_horizontal_shelf_images_defer_during_vertical_fling(self):
        self.assertIn("var homeShelfCardOrdinal: Int", UNIVERSAL_CARD)
        self.assertIn(".environment(\\.homeShelfCardOrdinal, entranceOrdinal)", UNIVERSAL_CARD)

        compat_img = UNIVERSAL_CARD.split("struct HomePreparedProductImage:", 1)[1].split(
            "private struct HomeProductInformationHeightEnvironmentKey", 1
        )[0]
        self.assertIn("homeShelfCardOrdinal >= 4", compat_img)
        self.assertIn("homeVerticalScrollActive", compat_img)
        self.assertIn("deferredForVerticalScroll", compat_img)
        self.assertIn("isPrefetch: isHomeFeedShelf && homeShelfCardOrdinal >= 6", compat_img)

        rep = UNIVERSAL_CELL.split("private struct PPUniversalImageRepresentable:", 1)[1].split(
            "// MARK: - Supporting Views", 1
        )[0]
        self.assertIn("@Environment(\\.homeVerticalScrollActive) private var homeVerticalScrollActive", rep)
        self.assertIn("@Environment(\\.homeShelfCardOrdinal) private var homeShelfCardOrdinal", rep)
        self.assertIn("homeShelfCardOrdinal >= 4", rep)
        self.assertIn("deferredForVerticalScroll", rep)
        self.assertIn("isPrefetch: isHomeFeedShelf && homeShelfCardOrdinal >= 6", rep)

    def test_service_note_reuses_cached_number_formatters(self):
        note = UNIVERSAL_CELL.split("private struct PPUniversalServiceNote", 1)[1].split(
            "private struct PPUniversalServiceCard: View", 1
        )[0]
        self.assertIn("currencyFormatters: NSCache<NSString, NumberFormatter>", note)
        self.assertIn("decimalFormatters: NSCache<NSString, NumberFormatter>", note)
        init_body = note.split("init(model: PPUniversalCardModel", 1)[1]
        self.assertNotIn("NumberFormatter()", init_body)

    def test_remote_image_pipeline_decodes_in_background_and_isolates_originals_to_disk(self):
        self.assertIn("static let diskOnlyOriginalCache: ImageCache", REMOTE_IMAGE)
        self.assertIn("cache.memoryStorage.config.expiration = .expired", REMOTE_IMAGE)
        self.assertIn(".originalCache(PPImageIdentity.diskOnlyOriginalCache)", REMOTE_IMAGE)
        self.assertIn(".backgroundDecode()", REMOTE_IMAGE)
        self.assertIn(".backgroundDecode,", REMOTE_IMAGE)
        # SwiftUI takes a Bool. The imperative flag has no Bool payload:
        # adding it would enable synchronous disk I/O.
        swiftui, imperative = REMOTE_IMAGE.split("enum AppRemoteImagePipeline {", 1)
        self.assertIn(".loadDiskFileSynchronously(false)", swiftui)
        self.assertNotIn(".loadDiskFileSynchronously", imperative)
        self.assertIn(".asyncCacheTypeCheck", imperative)

    def test_existing_harness_slice_anchors_remain_intact(self):
        cache_slice = STORE[
            STORE.index("    @Published private(set) var committedState:") : STORE.index(
                "    private(set) var state: HomeViewState"
            )
        ]
        self.assertNotIn("cardViewModelCache", cache_slice)
        self.assertNotIn("productFactsCache", cache_slice)

        key_start = REMOTE_IMAGE.index("    static func cacheKey(_ url: URL, scope: String) -> String {")
        key_slice = REMOTE_IMAGE[key_start : REMOTE_IMAGE.index("\n    }", key_start) + 6]
        self.assertIn("pp.image.v1.", key_slice)
        self.assertNotIn("diskOnlyOriginalCache", key_slice)


if __name__ == "__main__":
    unittest.main(verbosity=2)
