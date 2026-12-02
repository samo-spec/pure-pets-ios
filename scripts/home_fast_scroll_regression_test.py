"""Source guardrails for fast-fling Home behavior (device timing is separate)."""
from pathlib import Path
import unittest
root=Path(__file__).resolve().parents[1]/"Pure Pets"
home=root/"MainApp/ModrenAppVC/SwiftUIHome"
store=(home/"State/HomeStore.swift").read_text()
view=(home/"Views/HomeView.swift").read_text()
components=(home/"Views/HomeComponents.swift").read_text()
images=(root/"Shared/Components/AppRemoteImage.swift").read_text()
class FastScroll(unittest.TestCase):
    def test_catalog_batch_bounded_and_idle_drained(self):
        self.assertIn("publicScrollBatchDelay",store)
        self.assertIn("if !active { flushPublicEvents() }",store)
        self.assertIn("guard verticalScrollActive, !refreshCompletionPending",store)
        self.assertIn("case .loaded, .partial",store)
        self.assertIn("case let .connectivity",store)
    def test_gesture_settles_initial_entrance(self):
        self.assertIn("if active { settleLoadedEntrance() }",view)
        self.assertIn("guard !verticalScrollActive, !reduceMotion",view)
        self.assertIn("scroll.isTracking || scroll.isDragging || scroll.isDecelerating",view)
    def test_late_card_reveal_and_shimmer_quiet_during_fling(self):
        self.assertIn("homeVerticalScrollActive",components)
        self.assertIn("if reduceMotion || verticalScrollActive",components)
        self.assertIn("if $0 { settleImmediately() }",components)
    def test_home_images_do_not_crossfade_and_scope_is_preserved(self):
        self.assertIn("homeImageTransitionsDisabled",images)
        self.assertIn("reduceMotion || homeImageTransitionsDisabled",images)
        self.assertIn("PPImageIdentity.cacheKey(url, scope: scope)",images)
        self.assertIn("homeImageTransitionsDisabled, true",view)
if __name__=="__main__": unittest.main()
