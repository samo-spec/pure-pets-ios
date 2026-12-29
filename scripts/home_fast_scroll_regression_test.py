"""Source guardrails for fast-fling Home behavior (device timing is separate)."""
from pathlib import Path
import unittest
root=Path(__file__).resolve().parents[1]/"Pure Pets"
home=root/"MainApp/ModrenAppVC/SwiftUIHome"
store=(home/"State/HomeStore.swift").read_text()
view=(home/"Views/HomeView.swift").read_text()
components=(home/"Views/HomeComponents.swift").read_text()
images=(root/"Shared/Components/AppRemoteImage.swift").read_text()
class FastScroll(unittest.TestCase):
    def test_catalog_batch_waits_for_idle_and_urgent_events_bypass(self):
        self.assertNotIn("publicScrollBatchDelay",store)
        self.assertIn("if !active { flushPublicEvents() }",store)
        self.assertIn("guard verticalScrollActive, !refreshCompletionPending",store)
        schedule=store.split("private func schedulePublicEventFlush()",1)[1].split("private func flushPublicEvents",1)[0]
        self.assertIn("!shouldDeferPublicScrollBatch",schedule)
        self.assertIn("case .loaded, .partial",store)
        self.assertIn("case let .connectivity",store)
    def test_gesture_settles_initial_entrance(self):
        self.assertIn("if active { settleLoadedEntrance() }",view)
        self.assertIn("guard !verticalScrollActive, !reduceMotion",view)
        self.assertIn("scroll.isTracking || scroll.isDragging || scroll.isDecelerating",view)
    def test_late_card_reveal_and_shimmer_quiet_during_fling(self):
        self.assertIn("homeVerticalScrollActive",components)
        self.assertNotIn("private struct HomeSkeletonShimmer",components)
        self.assertNotIn("private struct HomeHorizontalCellReveal",components)
        reveal=components.split("func homeHorizontalCellReveal(",1)[1].split("extension View",1)[0]
        self.assertIn("self",reveal)
        self.assertNotIn("animation",reveal)
        self.assertIn("self.onScrollPhaseChange",view)
        self.assertIn("onChange(phase != .idle)",view)
        self.assertIn("if #available(iOS 18.0, *)",view)
    def test_initial_entrance_is_bounded_and_not_a_feed_wide_transaction(self):
        entrance=view.split("private func startLoadedEntranceIfNeeded()",1)[1].split("private func settleLoadedEntrance()",1)[0]
        self.assertIn("loadedEntranceVisible = true",entrance)
        self.assertNotIn("withAnimation",entrance)
        pose=view.split("private struct HomeEcosystemEntranceModifier",1)[1].split("// MARK: - HomeVerticalSectionReveal",1)[0]
        self.assertIn("sectionIndex >= 3",pose)
        self.assertIn("motionSuppressed ? nil : .easeOut(duration: 0.24)",pose)
        self.assertIn("homeMotionStopped",pose)
        self.assertIn("settledAfterDisappearance",pose)

    def test_shop_window_awning_reserves_space_on_first_layout(self):
        panel = view.split("private var shopWindow: some View {", 1)[1].split("// MARK: - Doha Walk", 1)[0]
        self.assertRegex(panel, r"HomeShopWindowAwning\(\)\s+primaryAction\b")
        self.assertNotIn(".padding(.top, 24)", panel)
        self.assertNotIn(".clipped()", panel)
        awning = components.split("struct HomeShopWindowAwning: View", 1)[1].split("struct HomeShopWindowArch:", 1)[0]
        self.assertIn(".frame(height: PPSpace.xl)", awning)
        self.assertIn(".allowsHitTesting(false)", awning)
        self.assertIn(".accessibilityHidden(true)", awning)
        for token in ("@State", ".onAppear", ".onChange", "motionAllowed", ".offset(", ".clipped()"):
            self.assertNotIn(token, awning)

    def test_shop_window_order_label_survives_scroll_motion_changes(self):
        self.assertIn("keepMounted: style == .shopWindow && isOrder", view)
        modifier = view.split("private struct HomePassportStatusTransition:", 1)[1].split("private struct HomeCompanionDestinationPressStyle:", 1)[0]
        self.assertIn("enabled || keepMounted", modifier)
        self.assertIn("if !enabled", modifier)
        self.assertIn("transaction.disablesAnimations = true", modifier)

    def test_hero_stops_decorative_motion_during_scroll(self):
        hero=(home/"Views/HomeHeroV2View.swift").read_text()
        zones=(home/"Views/PPHomeZoneComponents.swift").read_text()
        self.assertIn("motionEnabled: mounted && !reduceMotion && !verticalScrollActive",hero)
        self.assertIn('membrane.removeAnimation(forKey: "home.plate.contour")',hero)
        self.assertNotIn("scroll.observe(",hero)
        self.assertNotIn("scheduleMotionUpdate",hero)
        self.assertNotIn("isBubblePulsing",zones)
        self.assertNotIn("haloPulse",zones)

    def test_feed_disables_implicit_animations_while_native_scroll_is_active(self):
        scroll = view.split("ScrollView {", 1)[1].split(".homeNativeScrollActivity", 1)[0]
        self.assertIn("if verticalScrollActive", scroll)
        self.assertIn("transaction.animation = nil", scroll)
        self.assertIn("transaction.disablesAnimations = true", scroll)

    def test_home_images_do_not_crossfade_and_scope_is_preserved(self):
        self.assertIn("homeImageTransitionsDisabled",images)
        self.assertIn("reduceMotion || homeImageTransitionsDisabled",images)
        self.assertIn("PPImageIdentity.cacheKey(url, scope: scope)",images)
        self.assertIn("homeImageTransitionsDisabled, true",view)
if __name__=="__main__": unittest.main()
