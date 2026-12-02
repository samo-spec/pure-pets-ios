"""Source regression: the passport editor reserves only uncovered dock overlap."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
EDITOR = ROOT / 'Pure Pets/MainApp/UserFiles/PetsProfiles/PPPetProfileEditorViewController.m'

class PassportEditorBottomClearance(unittest.TestCase):
    def test_editor_uses_dock_geometry_and_does_not_double_count_safe_area(self):
        source = EDITOR.read_text()
        layout = source.split('- (void)viewDidLayoutSubviews {', 1)[1].split('- (void)pp_applyCanvasBackground', 1)[0]
        self.assertIn('pp_novaAmbientBottomNavigationAnchorView', layout)
        self.assertIn('convertRect:anchor.bounds toView:self.view', layout)
        self.assertIn('self.view.safeAreaInsets.bottom - insets.bottom', layout)
        self.assertIn('MAX(0.0, naturalSafeBottomY - dockTopY)', layout)
        self.assertIn('insets.bottom = clearance', layout)

if __name__ == '__main__':
    unittest.main()
