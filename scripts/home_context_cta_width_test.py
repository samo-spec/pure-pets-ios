from pathlib import Path
import unittest
s=(Path(__file__).resolve().parents[1]/'Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views/HomeHeroV2View.swift').read_text()
class CompactCTA(unittest.TestCase):
    def test_label_is_intrinsic_not_stretched(self):
        label=s.split('private func primaryActionLabel(',1)[1].split('private func secondaryControl(',1)[0]
        self.assertNotIn('Spacer(',label)
        self.assertNotIn('maxWidth:',label)
        self.assertIn('minHeight: HomeVisualTokens.minimumTouchTarget',label)
        self.assertIn('chevron.forward',label)
    def test_measured_and_live_rail_share_spacing(self):
        page=s.split('private func contextCopyAndActions(',1)[1].split('private func contextFooter(',1)[0]
        actions=s.split('private func heroActions(',1)[1].split('// MARK: Artwork resolution',1)[0]
        self.assertIn('contextActionSeparation(page)',page)
        self.assertIn('contextActionSeparation(page)',actions)
        self.assertIn('secondaryControl(page, measuring: false)',actions)
        self.assertIn('Button(action: onPrimaryAction)',actions)
if __name__=='__main__': unittest.main()
