"""VOLT hot-path contracts. Device frame measurements are a separate gate."""
from pathlib import Path
import subprocess
import unittest
R=Path(__file__).resolve().parents[1]/"Pure Pets/MainApp"
H=R/"ModrenAppVC/SwiftUIHome"
VIEW=(H/"Views/HomeView.swift").read_text()
SHELF=(H/"Views/HomeComponents.swift").read_text()
CARD=(H/"Views/HomeUniversalCard.swift").read_text()
STORE=(H/"State/HomeStore.swift").read_text()
UNIVERSAL=(R/"PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift").read_text()

class HotPath(unittest.TestCase):
    def test_viewport_before_row_creation(self):
        self.assertIn("homeContent(viewportWidth: min(max(1, viewport.size.width), 1120))", VIEW)
        self.assertIn(r".environment(\.homeShelfViewportWidth, viewportWidth)", VIEW)
        s=SHELF.split("struct HomeFeedSection: View",1)[1].split("private struct HomeShelfViewportWidthKey",1)[0]
        self.assertIn(r"@Environment(\.homeShelfViewportWidth)",s)
        self.assertNotIn("@State private var viewportWidth",s)
        self.assertNotIn("onPreferenceChange(HomeShelfViewportWidthKey",s)
        self.assertIn("section.kind == .services ? width : nil",s)

    def test_cart_notifications_not_body_scans(self):
        sig=UNIVERSAL.split("private var legacySourceSignature:",1)[1].split("private func syncLegacySource",1)[0]
        self.assertIn('(legacyDataViewPresentation || legacyIsHomePresentation) ? "notification-owned"',sig)
        self.assertIn("if legacyIsHomePresentation { store.refreshCartQuantity() }",UNIVERSAL)
        self.assertIn('for: Notification.Name("CartUpdated")',UNIVERSAL)
        self.assertIn("guard clamped != quantity else",UNIVERSAL)

    def test_only_sized_adaptive_media_forces_layout(self):
        self.assertIn("if isHomeFeedShelf && adaptiveProductMedia && !targetView.bounds.isEmpty",UNIVERSAL)
        self.assertIn("if let view, !view.bounds.isEmpty",CARD)
        self.assertIn("coordinator.signature == requestSignature",UNIVERSAL)
        self.assertIn("coordinator?.generation == generation",CARD)

    def test_no_home_mirror_crossfade(self):
        self.assertIn("imageView.mirrorsWithoutTransition = isHomeFeedShelf",UNIVERSAL)
        self.assertIn("if mirrorsWithoutTransition {",UNIVERSAL)
        self.assertIn("!background.isHidden, background.image !== image",UNIVERSAL)

    def test_connectivity_does_not_force_pending_catalog_flush_during_fling(self):
        case=STORE.split("case let .connectivity(connectivity):",1)[1].split("default:",1)[0]
        self.assertIn("hasPendingPublicWork && !shouldDeferPublicScrollBatch",case)
        self.assertIn("applyEvent(event, needsBuyAgain: &ignored)",case)
        self.assertIn("updateScreenPhase()",case)

    def test_layout_width_policy_real_swift(self):
        start=SHELF.index("enum HomeCarouselMetrics {")
        end=SHELF.index("/// One Home-owned optical treatment",start)
        code="import Foundation\nenum HomeVisualTokens { static let contentHorizontalMargin: CGFloat = 16 }\n"+SHELF[start:end]+"""
for width: CGFloat in [320, 375, 390, 414, 428, 768, 1120] {
    let available = width - 32
    let standard = HomeCarouselMetrics.cardWidth(viewport: width, accessibility: false)
    let large = HomeCarouselMetrics.cardWidth(viewport: width, accessibility: true)
    precondition(standard > 0 && standard <= available && standard <= 176)
    precondition(large > 0 && large <= available && large <= 320)
    let service = min(max(1, width - 32), standard + 32)
    precondition(service >= standard && service <= available)
}
print("21 geometry assertions passed")
"""
        subprocess.run(["xcrun","swift","-"],input=code,text=True,check=True,timeout=60)
if __name__=="__main__": unittest.main(verbosity=2)
