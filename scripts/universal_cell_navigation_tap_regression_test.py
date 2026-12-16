"""Regression contracts for Universal Cell detail navigation and tap ownership."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1] / "Pure Pets"
CELL = (ROOT / "MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift").read_text()
ADS = (ROOT / "MainApp/PetsAdsFiles/AdsBrowser/PPAdsBrowser.m").read_text()

def region(source, start, end):
    return source.split(start, 1)[1].split(end, 1)[0]

class UniversalCellNavigationTapTests(unittest.TestCase):
    def test_all_non_skeleton_presentations_enable_scoped_detail_taps(self):
        scope = region(CELL, "private var usesScopedCardTap:", "@ViewBuilder\n    private func scopedCardNavigationTarget")
        self.assertIn("!store.model.isSkeleton", scope)
        self.assertNotIn("store.isHomePresentation", scope)

        target = region(CELL, "private func scopedCardNavigationTarget<Content: View>(", "private func decoratedCard<Content: View>(")
        self.assertIn(".onTapGesture", target)
        self.assertIn("store.tapCard()", target)
        self.assertIn(".accessibilityAction", target)

    def test_media_image_is_a_detail_target_but_video_and_overlay_controls_keep_ownership(self):
        media = region(CELL, "private var media: some View", "private var mediaContent: some View")
        self.assertIn("if store.isVideoPlaying", media)
        self.assertIn("scopedCardNavigationTarget(mediaContent)", media)
        self.assertLess(media.index("scopedCardNavigationTarget(mediaContent)"), media.index("mediaOverlay"))

        overlay = region(CELL, "private var mediaOverlay: some View", "private var mediaNoticeRow:")
        for token in ("favoriteControl", "ownerMenu", "mediaPlayControl"):
            self.assertIn(token, overlay)
        self.assertNotIn("scopedCardNavigationTarget", overlay)

    def test_legacy_information_targets_exclude_cart_and_details_actions(self):
        info = region(CELL, "private var information: some View", "private var bottomAnchoredInformation:")
        self.assertIn("scopedCardNavigationTarget(", info)
        target = info.split("scopedCardNavigationTarget(", 1)[1].split("if !isAdsMode", 1)[0]
        for token in ("titleContent", "subtitleContent", "priceRow"):
            self.assertIn(token, target)
        self.assertNotIn("bottomCTA", target)
        self.assertNotIn("detailsFooter", target)

        anchored = region(CELL, "private var bottomAnchoredInformation:", "/// Focus is an editorial spotlight")
        target = anchored.split("scopedCardNavigationTarget(", 1)[1].split("if showsBottomCTA", 1)[0]
        self.assertIn("titleContent", target)
        self.assertIn("priceRow", target)
        self.assertNotIn("bottomCTA", target)

        focus = region(CELL, "private var focusInformation:", "private var hasHomeMetadata:")
        target = focus.split("scopedCardNavigationTarget(", 1)[1].split("if !isAdsMode", 1)[0]
        self.assertIn("titleContent", target)
        self.assertIn("priceRow", target)
        self.assertNotIn("bottomCTA", target)

    def test_ads_browser_falls_back_to_detail_router_when_outer_delegate_is_absent(self):
        self.assertIn('#import "PPOverlayCoordinator.h"', ADS)
        method = region(ADS, "- (void)PPUniversalCell_tapCard:(PPUniversalCellViewModel *)universalModel", "- (void)PPUniversalCell_tapShare:")
        self.assertIn("delegate && delegate != self", method)
        self.assertIn("[delegate PPUniversalCell_tapCard:universalModel]", method)
        self.assertIn("UIViewController *presenter = self.adManager.ParentVC", method)
        self.assertIn("pp_resolvedPresenterFrom:self.window.rootViewController", method)
        self.assertIn("pp_openDetailForObject:universalModel.ModelObject", method)
        self.assertIn("fromVC:presenter", method)
        self.assertLess(method.index("[delegate PPUniversalCell_tapCard:universalModel]"), method.index("pp_openDetailForObject"))

    def test_store_detail_tap_keeps_existing_callback_and_delegate_contract(self):
        tap = region(CELL, "    func tapCard() {", "    func tapShare() {")
        for token in ("guard !model.isSkeleton", "if let cardTap", "delegate?.ppUniversalCell_tapCard?(viewModel)", "actions.onTap?(currentModel)"):
            self.assertIn(token, tap)

    def test_cart_controls_remain_outside_navigation_targets(self):
        primary = region(CELL, "private var foodInformation:", "private var foodPrimaryAction:")
        self.assertIn("scopedCardNavigationTarget", primary)
        self.assertIn("foodPrimaryAction", primary)
        self.assertLess(primary.index("scopedCardNavigationTarget"), primary.index("foodPrimaryAction"))
        control = region(CELL, "private struct PPUniversalCartControl:", "private struct PPUniversalScaleButtonStyle:")
        self.assertIn("Button(action: increment ? increase : decrease)", control)
        self.assertIn("store.changeQuantity(by: 1)", CELL)
        self.assertIn("store.changeQuantity(by: -1)", CELL)

if __name__ == "__main__":
    unittest.main()
