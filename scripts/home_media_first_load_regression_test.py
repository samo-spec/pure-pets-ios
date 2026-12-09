"""First-load Home media regression contracts (source checks, not device rendering)."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1] / "Pure Pets/MainApp"
S = (ROOT / "PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift").read_text()
H = (ROOT / "ModrenAppVC/SwiftUIHome/Views/HomeUniversalCard.swift").read_text()
MEDIA = S.split("private var mediaContent: some View", 1)[1].split("private var mediaFocusesPetFace:", 1)[0]
CANVAS = S.split("private final class PPUniversalMediaContainerView:", 1)[1].split("private func ppUniversalApplyMediaCornerMask(", 1)[0]
REP = S.split("private struct PPUniversalImageRepresentable:", 1)[1].split("static func dismantleUIView(", 1)[0]

class FirstLoadMedia(unittest.TestCase):
    def test_exact_native_proposal(self):
        self.assertIn("if isHomeFeedShelf {", MEDIA)
        self.assertIn("GeometryReader { canvas in", MEDIA)
        self.assertIn("artwork\n                            .frame(width: canvas.size.width, height: canvas.size.height)", MEDIA)
        self.assertIn("return CGSize(width: width, height: height)", REP)

    def test_single_home_geometry_owner(self):
        self.assertIn("container.usesExactHomeBounds = isHomeFeedShelf", REP)
        self.assertIn("if !isHomeFeedShelf {\n            NSLayoutConstraint.activate([", REP)
        self.assertIn("if usesExactHomeBounds {\n            layoutHomeMediaCanvas()", CANVAS)
        self.assertIn("let childBounds = CGRect(origin: .zero, size: bounds.size)", CANVAS)
        self.assertIn("child.bounds = childBounds", CANVAS)
        self.assertIn("child.center = childCenter", CANVAS)

    def test_masks_update_atomically(self):
        exact = CANVAS.split("private func layoutHomeMediaCanvas()", 1)[1]
        self.assertIn("CATransaction.setDisableActions(true)", exact)
        self.assertIn("child.layer.mask = nil", exact)
        self.assertIn("ppUniversalApplyMediaCornerMask(to: self", exact)
        self.assertIn("child.layoutIfNeeded()", exact)

    def test_cache_and_async_image_completion(self):
        self.assertIn("coordinator.signature == requestSignature", REP)
        self.assertIn("targetView.image = image", REP)
        self.assertIn("targetView.setNeedsLayout()", REP)
        self.assertIn("targetView.layoutIfNeeded()", REP)
        self.assertIn("guard let imageView = context.coordinator.imageView else { return }", REP)
        self.assertNotIn("resolvedImageView = references.imageView", REP)

    def test_compatibility_image_canvas(self):
        self.assertIn("GeometryReader { canvas in\n                                HomePreparedProductImage", H)
        self.assertIn(".frame(width: canvas.size.width, height: canvas.size.height)", H)
        self.assertIn("if let view, !view.bounds.isEmpty", H)
        self.assertIn("view.layoutIfNeeded()", H)

    def test_non_home_and_image_policy_preserved(self):
        self.assertIn("if !isHomeFeedShelf {", REP)
        self.assertIn("adaptiveProductMedia: isProductImagePresentation && !isAdsMode", MEDIA)
        self.assertIn("usesAspectFitContainment:", MEDIA)
        self.assertIn("VideoPlayer(player: player)", MEDIA)

if __name__ == "__main__":
    unittest.main()
