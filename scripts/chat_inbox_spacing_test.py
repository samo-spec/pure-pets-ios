from pathlib import Path
import unittest
ROOT = Path(__file__).resolve().parents[1]
BRIDGE = (ROOT / "Pure Pets/MainApp/NewChats/PPChatCellBridge.swift").read_text()
PACKAGE = ROOT / "MyFrames/PPWorldClassChatCell/Sources/PPChatCellUI"
class InboxSpacing(unittest.TestCase):
    def test_inbox_overrides_only_outer_spacing(self):
        self.assertIn("PPChatCellStyle(brand: Color(uiColor: brand), outerVerticalInset: 5)", BRIDGE)
        self.assertIn(".margins(.all, 0)", BRIDGE)
        self.assertIn(".padding(.vertical, style.outerVerticalInset)", (PACKAGE / "PPExpandableChatCell.swift").read_text())
if __name__ == "__main__":
    unittest.main()
