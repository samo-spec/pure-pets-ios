"""Scope contract: the universal cell's image container has a 4pt radius on every corner."""
from pathlib import Path
import unittest

SOURCE = (Path(__file__).resolve().parents[1] / 'Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift').read_text()

class UniversalMediaFourCornerContract(unittest.TestCase):
    def test_media_radius_is_four_while_outer_card_and_action_are_unchanged(self):
        metrics = SOURCE.split('enum PPUniversalCardMetrics {', 1)[1].split('\n}', 1)[0]
        self.assertIn('static let mediaCornerRadius: CGFloat = 4', metrics)
        self.assertIn('static let cornerRadius: CGFloat = 18', metrics)
        self.assertIn('static let actionCornerRadius: CGFloat = 14', metrics)

    def test_renderer_uses_same_media_radius_for_top_and_bottom(self):
        renderer = SOURCE.split('private struct PPUniversalCardRenderer: View {', 1)[1]
        self.assertIn('PPUniversalCardMetrics.mediaCornerRadius', renderer.split('private var mediaBottomRadius:', 1)[1].split('}', 1)[0])
        self.assertIn('PPUniversalCardMetrics.mediaCornerRadius', renderer.split('private var mediaTopRadius:', 1)[1].split('}', 1)[0])
        self.assertIn('topRadius: mediaTopRadius,', renderer)
        self.assertIn('bottomRadius: mediaBottomRadius', renderer)

    def test_service_media_uses_same_four_corner_contract(self):
        service = SOURCE.split('private func serviceArtworkRepresentable(', 1)[1].split('private func reviewSummary(', 1)[0]
        self.assertIn('topCornerRadius: PPUniversalCardMetrics.mediaCornerRadius', service)
        self.assertIn('bottomCornerRadius: PPUniversalCardMetrics.mediaCornerRadius', service)
        self.assertIn('.clipShape(RoundedRectangle(cornerRadius: PPUniversalCardMetrics.mediaCornerRadius', service)

    def test_ui_kit_mask_separately_clips_both_pairs(self):
        code = SOURCE.split('private func ppUniversalMediaCornerPath(', 1)[1].split('private struct PPMarketplaceThumbnailSizeKey', 1)[0]
        self.assertIn('let top = min(max(0, topRadius), maximumRadius)', code)
        self.assertIn('let bottom = min(max(0, bottomRadius), maximumRadius)', code)
        self.assertIn('radius: top', code)
        self.assertIn('radius: bottom', code)

if __name__ == '__main__':
    unittest.main()
