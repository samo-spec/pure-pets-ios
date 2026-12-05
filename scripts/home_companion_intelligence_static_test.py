#!/usr/bin/env python3
from pathlib import Path
import unittest
ROOT=Path(__file__).resolve().parents[1]/'Pure Pets'
H=ROOT/'MainApp/ModrenAppVC/SwiftUIHome'
class CompanionContract(unittest.TestCase):
    def test_real_scoped_signal(self):
        s=(H/'State/HomeStore.swift').read_text()
        for token in ('buildCompanionSignal(for:', 'matchesMainCategoryID(categoryID)', 'isPurchasable', 'buyAgainAccessories', 'nextReminder(for: pet)', 'performCompanionSignal', 'router.openDetails(for:'):
            self.assertIn(token,s)
        self.assertIn('companionSignal:',s)
    def test_pet_only_organic_portrait_and_action(self):
        s=(H/'Views/HomeHeroV2View.swift').read_text()
        for token in ('HomeCompanionPortraitShape: Shape','HomeCompanionPortrait(', 'page.kind == .pet', 'companionSignalRow(', 'onCompanionSignal', 'accessibilityReduceMotion'):
            self.assertIn(token,s)
    def test_no_standalone_reminder_carousel(self):
        s=(H/'State/HomeStore.swift').read_text()
        pages=s.split('private func buildContextHeroPages()',1)[1].split('var fallbackMarketplaceHeroPage',1)[0]
        self.assertNotIn('kind: .reminder',pages)
        self.assertIn('pages.append(buildPetHeroPage(for: pet))',pages)
        self.assertIn('pages.append(buildMarketplaceHeroPage())',pages)
        signal=s.split('private func buildCompanionSignal(for pet:',1)[1].split('func performCompanionSignal',1)[0]
        self.assertIn('nextReminder(for: pet)',signal)
        self.assertIn('48 * 3600',signal)

    def test_compact_portrait_and_stable_paging(self):
        s=(H/'Views/HomeHeroV2View.swift').read_text()
        hero=s.split('private func hero(_ page: HomeHeroPage)',1)[1].split('private var heroShape',1)[0]
        copy=s.split('private func heroCopy(_ page: HomeHeroPage)',1)[1].split('private func heroActions',1)[0]
        portrait=s.split('private struct HomeCompanionPortrait: View',1)[1].split('// MARK: - Swipe grip',1)[0]
        self.assertIn('side * 0.84',portrait)
        self.assertIn('.frame(width: side, height: portraitHeight, alignment: .top)',portrait)
        self.assertNotIn('PPHomePageControl',copy)
        self.assertNotIn('secondaryControl(page',copy.split('private func primaryActionLabel',1)[0])
        self.assertIn('secondaryControl(page, measuring: false)',s.split('private func heroActions',1)[1].split('// MARK: Artwork resolution',1)[0])
        self.assertIn('contextStageSizing',hero)
        self.assertIn('contextFooter(page, measuring: measuring)',hero)
        self.assertIn('ForEach(pages)',hero)
        self.assertIn('page.kind == .pet ? PPSpace.xs : PPSpace.sm',hero)

    def test_browsing_restore_shares_compact_row(self):
        s=(H/'Views/HomeComponents.swift').read_text()
        row=s.split('struct HomeCompanionScopeLine: View',1)[1].split('struct HomeCompanionIdentity: View',1)[0]
        self.assertIn('HStack(spacing:',row)
        self.assertIn('Spacer(minLength:',row)
        self.assertIn('restore(restoreTitle)',row)
        self.assertIn('.frame(minHeight: HomeVisualTokens.minimumTouchTarget)',row)
        self.assertNotIn('stacked(restoreTitle)',row)
        self.assertIn('checkmark.circle.fill',s.split('private func categoryCell(',1)[1].split('private var selectionSurface',1)[0])
        self.assertIn('home.hero.restorePetScope',row)
        self.assertIn('home.hero.browsingScope',row)
        self.assertIn('Button(action: onRestore)',row)
        self.assertIn('minHeight: HomeVisualTokens.minimumTouchTarget',row)

    def test_localized_signals(self):
        for lang in ('ar','en'):
            s=(ROOT/f'{lang}.lproj/Localizable.strings').read_text()
            for key in ('home_companion_signal_food','home_companion_signal_accessory','home_companion_signal_repeat','home_companion_signal_care'):
                self.assertIn('"'+key+'"',s)
if __name__=='__main__': unittest.main()
