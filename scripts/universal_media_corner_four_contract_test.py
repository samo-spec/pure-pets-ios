"""Universal Cell media corner geometry contract for identity-header and standard cards."""
from pathlib import Path
import unittest

SOURCE = (Path(__file__).resolve().parents[1] / 'Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift').read_text()

class UniversalMediaFourCornerContract(unittest.TestCase):
    def test_media_radius_metrics_preserve_outer_card_and_action_radii(self):
        metrics = SOURCE.split('enum PPUniversalCardMetrics {', 1)[1].split('\n}', 1)[0]
        self.assertIn('static let mediaCornerRadius: CGFloat = 10', metrics)
        self.assertIn('static let identityMediaCornerRadius: CGFloat = PPCorner.small', metrics)
        self.assertIn('static let cornerRadius: CGFloat = 18', metrics)
        self.assertIn('static let actionCornerRadius: CGFloat = 14', metrics)

    def test_identity_header_and_standard_media_radii_stay_coupled_to_image_view(self):
        renderer = SOURCE.split('private struct PPUniversalCardRenderer: View {', 1)[1]
        media_bottom = renderer.split('private var mediaBottomRadius:', 1)[1].split('}', 1)[0]
        media_top = renderer.split('private var mediaTopRadius:', 1)[1].split('}', 1)[0]
        image_top = renderer.split('private var imageTopRadius:', 1)[1].split('}', 1)[0]
        image_bottom = renderer.split('private var imageBottomRadius:', 1)[1].split('}', 1)[0]
        self.assertIn('showsCardIdentityEntry', media_bottom)
        self.assertIn('mediaTopRadius', media_bottom)
        self.assertIn('PPUniversalCardMetrics.mediaCornerRadius', media_bottom)
        self.assertIn('showsCardIdentityEntry', media_top)
        self.assertIn('PPUniversalCardMetrics.identityMediaCornerRadius', media_top)
        self.assertIn('mediaTopRadius', image_top)
        self.assertIn('mediaContentInset', image_top)
        self.assertIn('showsCardIdentityEntry', image_bottom)
        self.assertIn('imageTopRadius', image_bottom)
        self.assertIn('mediaBottomRadius', image_bottom)
        self.assertIn('mediaContentInset', image_bottom)
        self.assertIn('topRadius: mediaTopRadius,', renderer)
        self.assertIn('bottomRadius: mediaBottomRadius', renderer)
        self.assertIn('topCornerRadius: imageTopRadius,', renderer)
        self.assertIn('bottomCornerRadius: imageBottomRadius,', renderer)

    def test_service_media_uses_same_four_corner_contract(self):
        service = SOURCE.split('private func serviceArtworkRepresentable(', 1)[1].split('private func reviewSummary(', 1)[0]
        self.assertIn('static let serviceMediaCornerRadius: CGFloat = PPCorner.small', SOURCE)
        self.assertIn('topCornerRadius: PPUniversalCardMetrics.serviceMediaCornerRadius', service)
        self.assertIn('bottomCornerRadius: PPUniversalCardMetrics.serviceMediaCornerRadius', service)
        self.assertIn('.clipShape(PPUniversalMediaRoundedShape(', service)
        self.assertIn('topRadius: PPUniversalCardMetrics.serviceMediaCornerRadius', service)
        self.assertIn('bottomRadius: PPUniversalCardMetrics.serviceMediaCornerRadius', service)

    def test_ui_kit_mask_separately_clips_both_pairs(self):
        code = SOURCE.split('private func ppUniversalMediaCornerPath(', 1)[1].split('private struct PPMarketplaceThumbnailSizeKey', 1)[0]
        self.assertIn('let top = min(max(0, topRadius), maximumRadius)', code)
        self.assertIn('let bottom = min(max(0, bottomRadius), maximumRadius)', code)
        self.assertIn('radius: top', code)
        self.assertIn('radius: bottom', code)

if __name__ == '__main__':
    unittest.main()
