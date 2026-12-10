"""Focused source contract for the Home companion switcher; runtime remains a separate gate."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
SOURCE = (ROOT / 'Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views/HomeComponents.swift').read_text()
ROUTER = (ROOT / 'Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Routing/HomeRouter.swift').read_text()
OWNER = (ROOT / 'Pure Pets/MainApp/ModrenAppVC/PPHomeViewController.m').read_text()
SWITCHER = SOURCE.split('struct HomeCompanionIdentity: View', 1)[1].split('struct HomeCompanionTag: View', 1)[0]

class CompanionSwitcherGlassNavigationTests(unittest.TestCase):
    def test_manage_routes_only_after_sheet_dismissal(self):
        self.assertIn('.sheet(isPresented: $showsCompanionSwitcher, onDismiss:', SWITCHER)
        self.assertIn('openProfilesAfterSwitcherDismissal', SWITCHER)
        self.assertIn('onOpenProfiles()', SWITCHER.split('onDismiss:', 1)[1].split(') {', 1)[0])
        manage = SWITCHER.split('"home.hero.switchPet.manageCompanions"', 1)[0].split('Button {')[-1]
        self.assertNotIn('onOpenProfiles()', manage)
        self.assertIn('owner?.pp_homeOpenPetProfiles()', ROUTER)
        self.assertIn('router.openPetProfiles()', (ROOT / 'Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/State/HomeStore.swift').read_text())
        self.assertIn('PPPetProfilesViewController new', OWNER)

    def test_frosted_sheet_and_top_breathing_with_accessibility_fallback(self):
        self.assertIn('.presentationBackground(', SWITCHER)
        self.assertIn('ultraThinMaterial', SWITCHER)
        self.assertIn('accessibilityReduceTransparency', SWITCHER)
        sheet = SWITCHER.split('private func companionSwitcherSheet', 1)[1].split('// iOS 15 has no SwiftUI detents', 1)[0]
        self.assertIn('.padding(.top, PPSpace.xl)', sheet)
        self.assertIn('ScrollView(.vertical, showsIndicators: false)', sheet)
        self.assertIn('compactCompanionSheetHeight', SWITCHER)

    def test_selected_indicator_and_row_are_borderless(self):
        row = SWITCHER.split('private func switcherRow<', 1)[1].split('private func identity(pet:', 1)[0]
        self.assertIn('Image(systemName: "checkmark")', row)
        self.assertNotIn('shape.strokeBorder(', row)
        self.assertNotIn('Circle().strokeBorder(', row)
        self.assertIn('shape.fill(selected ? Color.ppPrimary.opacity(', row)

    def test_tactile_open_with_existing_selection_haptic_untouched(self):
        self.assertIn('UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.25)', SWITCHER)
        store = (ROOT / 'Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/State/HomeStore.swift').read_text()
        self.assertIn('func selectPet(_ pet: HomePetModel)', store)
        self.assertIn('UISelectionFeedbackGenerator().selectionChanged()', store)

if __name__ == '__main__':
    unittest.main(verbosity=2)
