from pathlib import Path
import unittest

source = (Path(__file__).resolve().parents[1] / 'Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views/HomeHeroV2View.swift').read_text()
hero = source.split('private func hero(_ page: HomeHeroPage)', 1)[1].split('private var contextStageSizing', 1)[0]
stage = source.split('private func contextStage(_ page:', 1)[1].split('private func contextFooter', 1)[0]
context = source.split('private func contextPage(_ page:', 1)[1].split('private func contextStage(_ page:', 1)[0]

class ContextHeroInsets(unittest.TestCase):
    def test_indicator_is_fixed_at_top_logical_leading_outside_page_transition(self):
        branch = hero.split('return VStack', 1)[1].split('ZStack { contextStageSizing }', 1)[0]
        self.assertIn('if allowsPaging', branch)
        self.assertIn('PPHomePageControl', branch)
        self.assertIn('alignment: .leading', branch)
        self.assertNotIn('PPHomePageControl', stage)

    def test_bill_gap_and_outer_insets_share_one_token(self):
        self.assertIn('private var contextCardInset: CGFloat { PPSpace.md }', source)
        self.assertIn('.padding(.horizontal, usesStableContextLayout ? contextCardInset : PPSpace.base)', hero)
        self.assertIn('.padding(.vertical, usesStableContextLayout ? contextCardInset : PPSpace.md)', hero)
        self.assertIn('spacing: contextCardInset', context)

    def test_no_vertical_spacer_between_copy_and_cta(self):
        self.assertNotIn('Spacer(', context)
        self.assertIn('if showsContextSignal(page)', context)
        self.assertIn('contextFooter(page, measuring: measuring)', context)
        self.assertIn('contextCopyAndActions(page, measuring: measuring)', stage)
        self.assertIn('VStack(alignment: .leading, spacing: PPSpace.sm)', stage)

    def test_context_title_anchors_to_indicator_without_vertical_slack(self):
        self.assertIn('spacing: usesStableContextLayout ? PPSpace.xs : PPSpace.sm', hero)
        self.assertIn('.overlay(alignment: .topLeading)', hero)
        self.assertNotIn('maxHeight: measuring ? nil : .infinity', context)
        self.assertIn('contextStage(page, measuring: measuring)', context)

    def test_copy_and_actions_share_artwork_stage(self):
        self.assertIn('artworkPlaceholder', stage)
        self.assertIn('heroCopy(page, measuring: measuring)', stage)
        self.assertIn('heroActions(page)', stage)
        self.assertIn('primaryActionLabel(page)', stage)
        self.assertIn('secondaryControl(page, measuring: true)', stage)

if __name__ == '__main__':
    unittest.main()
