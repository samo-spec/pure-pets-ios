#!/usr/bin/env python3
"""Structural regression checks for the in-card product provider profile entry."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift"


class ProductProviderCardLayoutTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = SOURCE.read_text(encoding="utf-8")

    def test_provider_visibility_requires_both_enablement_gates_and_eligible_owner(self):
        self.assertIn(
            "showProductProviders && userShowProductProviders && productProviderAccessory != nil",
            self.source,
        )

    def test_provider_entry_is_inside_intrinsic_card_before_media_layout(self):
        section = self.source.split("private var intrinsicDiscoveryCard", 1)[1].split(
            "private func discoveryCardLayout", 1
        )[0]
        self.assertLess(section.rindex("productProviderEntryRow"), section.rindex("discoveryContent"))
        self.assertIn("return decoratedCard(card)", section)

    def test_provider_entry_is_inside_fixed_card_before_media_layout(self):
        section = self.source.split("private func discoveryCardLayout", 1)[1].split(
            "private var homePinnedFoodInformation", 1
        )[0]
        self.assertLess(section.rindex("productProviderEntryRow"), section.rindex("discoveryContent"))
        self.assertIn("providerHeaderHeight", section)
        self.assertIn("contentHeight - mediaHeight", section)
        self.assertIn("return decoratedCard(card, size: size)", section)

    def test_provider_enabled_media_gets_logical_horizontal_insets_only(self):
        metrics = self.source.split("enum PPUniversalCardMetrics {", 1)[1].split("\n}", 1)[0]
        self.assertIn(
            "static let productProviderMediaHorizontalInset: CGFloat = PPSpace.sm",
            metrics,
        )
        helper = self.source.split("private var providerInsetDiscoveryMedia:", 1)[1].split(
            "private var intrinsicDiscoveryCard", 1
        )[0]
        self.assertIn("if showsProductProviderEntry", helper)
        self.assertIn(
            "discoveryMedia\n                .padding(.horizontal, PPUniversalCardMetrics.productProviderMediaHorizontalInset)",
            helper,
        )
        self.assertIn("} else {\n            discoveryMedia", helper)

        intrinsic = self.source.split("private var intrinsicDiscoveryCard", 1)[1].split(
            "private func discoveryCardLayout", 1
        )[0]
        fixed = self.source.split("private func discoveryCardLayout", 1)[1].split(
            "private var homePinnedFoodInformation", 1
        )[0]
        self.assertIn("providerInsetDiscoveryMedia", intrinsic)
        self.assertIn("providerInsetDiscoveryMedia", fixed)
        self.assertNotIn("providerInsetDiscoveryMedia", self.source.split(
            "private func legacyCardLayout", 1
        )[1].split("private var cardTapMedia", 1)[0])

    def test_provider_is_not_a_detached_row_above_the_card(self):
        section = self.source.split("VStack(spacing: 8) {", 1)[1].split(
            "if usesIntrinsicDiscoveryHeight", 1
        )[0]
        self.assertNotIn("productProviderEntryRow", section)

    def test_profile_action_remains_separate_and_accessible(self):
        self.assertIn("private func openProductProviderProfile()", self.source)
        self.assertIn('pp.product.provider.open.\\(store.model.id)', self.source)
        self.assertIn('pp.product.provider.profile.\\(store.model.id)', self.source)

    def test_provider_avatar_uses_provider_profile_then_user_fallback_and_local_official_logo(self):
        helper = (ROOT / "Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellHelper.m").read_text(encoding="utf-8")
        bridge = (ROOT / "Pure Pets/MainApp/Accessories/AccessFiles/PPAccessoryViewerLegacyBridge.m").read_text(encoding="utf-8")
        self.assertIn("fetchProviderProfileImageURLForOwnerID:uid", helper)
        self.assertIn("providerType:providerType", helper)
        self.assertIn("providerAvatarURL.length > 0", helper)
        self.assertIn("avatarURLForUser:user", helper)
        self.assertIn('completion(officialName, @"purepets://support-logo", 0.0)', helper)
        self.assertIn('providerType:(NSString *)providerType', bridge)
        self.assertIn('collectionWithPath:@"providerProfiles"', bridge)
        self.assertIn('avatarString.hasPrefix("purepets://support-logo")', self.source)
        self.assertIn('UIImage(named: "newlogo")', self.source)


if __name__ == "__main__":
    unittest.main(verbosity=2)
