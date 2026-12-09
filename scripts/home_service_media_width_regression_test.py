"""Home service-only width ownership checks; not on-device scroll verification."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1] / "Pure Pets/MainApp"
HOME = ROOT / "ModrenAppVC/SwiftUIHome/Views"
CARD = (HOME / "HomeUniversalCard.swift").read_text()
SHELF = (HOME / "HomeComponents.swift").read_text()
SHARED = (ROOT / "PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift").read_text()
SERVICE = SHARED.split("private struct PPUniversalServiceCard: View", 1)[1].split("private enum PPUniversalServiceArtworkPlaceholder", 1)[0]
HELPER = CARD.split("func homeDiscoverServiceMediaFrame(", 1)[1].split("func homeProductInformationRegion(", 1)[0]

class HomeServiceMediaWidthTests(unittest.TestCase):
    def test_shelf_owns_width(self):
        rail = SHELF.split("private func railCards(", 1)[1].split("private struct HomeShelfViewportWidthKey", 1)[0]
        self.assertIn("section.kind == .services ? width : nil", rail)
        self.assertIn(".frame(width: width)", rail)

    def test_media_uses_width_not_height_proposal(self):
        self.assertIn("let totalHorizontalInset = 2 * (3 + PPUniversalCardMetrics.serviceMediaHorizontalInset)", HELPER)
        self.assertIn("cardWidth.isFinite, cardWidth > totalHorizontalInset", HELPER)
        self.assertIn("let mediaWidth = cardWidth - totalHorizontalInset", HELPER)
        self.assertIn("self.frame(width: mediaWidth,", HELPER)
        self.assertIn("height: mediaWidth / HomeUniversalCardSizing.discoverServiceMediaAspectRatio", HELPER)
        self.assertNotIn(".aspectRatio(", HELPER)

    def test_both_renderers_use_same_authority(self):
        for source in (CARD, SERVICE):
            self.assertIn("cardWidth: homeDiscoverServiceCardWidth,", source)
        self.assertIn(".padding(3)", CARD)
        self.assertIn(".padding(.horizontal, 3)", SHARED)

    def test_intrinsic_home_surface_has_no_compact_switch(self):
        self.assertIn("if fullWidthServiceMedia {", SERVICE)
        branch = SERVICE.split("if fullWidthServiceMedia {", 1)[1].split("} else {", 1)[0]
        self.assertIn("openSurface(note).fixedSize(horizontal: false, vertical: true)", branch)
        self.assertNotIn("ViewThatFits", branch)
        self.assertIn("ViewThatFits(in: .vertical)", SERVICE)

    def test_unchanged_non_service_scope(self):
        self.assertIn("card.kind == .service || card.context == .forServices", CARD)
        self.assertIn("isHomeDiscoverServicesShelf && isServiceMedia", CARD)
        self.assertIn("isServiceMedia ? PPUniversalCardMetrics.serviceMediaCornerRadius : PPUniversalCardMetrics.mediaCornerRadius", CARD)
        self.assertIn(".padding(.horizontal, isServiceMedia ? PPUniversalCardMetrics.serviceMediaHorizontalInset : 0)", CARD)
        self.assertIn(".padding(.horizontal, PPUniversalCardMetrics.serviceMediaHorizontalInset)", SERVICE)
        self.assertIn("isHomeFeedShelf && isHomeDiscoverServicesShelf", SERVICE)
        self.assertIn("self.frame(height: defaultHeight)", HELPER)
        self.assertIn(".scaledToFill()", SERVICE)
        self.assertIn("usesAspectFitContainment: false", SERVICE)
        self.assertIn("if store.context == .services", SHARED)

if __name__ == "__main__":
    unittest.main()
