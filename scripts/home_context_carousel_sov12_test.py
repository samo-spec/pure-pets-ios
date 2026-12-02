from pathlib import Path
s=(Path(__file__).resolve().parents[1]/'Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views/HomeHeroV2View.swift').read_text()
hero=s.split('private func hero(_ page: HomeHeroPage)',1)[1].split('private var heroShape',1)[0]
copy=s.split('private func heroCopy(_ page: HomeHeroPage)',1)[1].split('private func heroActions',1)[0]
actions=s.split('private func heroActions',1)[1].split('// MARK: Artwork resolution',1)[0]
assert 'usesStableContextLayout' in s
assert 'contextStageSizing' in hero and 'contextFooter' in hero
assert 'ForEach(pages)' in hero
assert 'PPHomePageControl' not in copy
assert 'secondaryControl(page' not in copy.split('private func primaryActionLabel',1)[0], 'Overflow must not take title width'
assert 'secondaryControl(page, measuring: false)' in actions and 'Menu {' not in actions
assert 'contextPage(page, measuring: true)' in hero
assert 'contextPage(page, measuring: false)' in hero
assert 'contextSignalSlot' not in hero
assert 'if hasContextSignal, page.kind == .pet, let signal = page.companionSignal' in hero
assert 'PPHomePageControl' not in hero.split('private func contextStage(',1)[1].split('private func contextFooter(',1)[0]
assert 'PPHomePageControl' in hero.split('return VStack',1)[1].split('ZStack { contextStageSizing }',1)[0]
assert '!discloseCampaign && !pages.isEmpty' in s
assert 'artworkPlaceholder' in hero
assert 'measuring: true' in hero and '.accessibilityHidden(true)' in hero
assert 'onCompanionSignal(page)' in hero
assert 'HomeHeroV2PagingGestureModifier' in hero and 'HomeHeroV2PagingAccessibilityModifier' in hero
print('PASS stable context carousel layout and separated control contracts')
