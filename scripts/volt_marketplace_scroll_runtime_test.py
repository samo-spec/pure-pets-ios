"""Exercise the Marketplace scroll coordinator on macOS with deterministic queue turns."""
from pathlib import Path
import subprocess
import sys
import tempfile

screen = Path(__file__).resolve().parents[1] / "Pure Pets/MainApp/ModrenAppVC/PPDataView/PPMarketplaceDataViewScreen.swift"
text = (Path(sys.argv[1]) if len(sys.argv) > 1 else screen).read_text()
start = text.index("    final class Coordinator {", text.index("private struct PPMarketplaceScrollStabilityController"))
coordinator = text[start:text.index("\n}", start)]
coordinator = coordinator.replace("DispatchQueue.main", "Turns.main").replace("NSKeyValueObservation?", "Observation?")
start = text.index("final class PPMarketplaceCellRevealLedger")
ledger = text[start:text.index("\n}", start)+2]
assert "measuredScrollContentHeight" not in text
assert "guard store.isReplacingContext, height.isFinite, height > 0" in text
assert "guard !store.isReplacingContext, retainedScrollContentHeight > 0" in text

fixture = r"""
import Foundation
import CoreGraphics
class Turns {
    static let main = Turns()
    var queue = [()->Void]()
    func async(_ call: @escaping ()->Void) { queue.append(call) }
    func step() { queue.removeFirst()() }
    func drain() { while !queue.isEmpty { step() } }
}
class UIView {
    weak var superview: UIView?
    var window: Bool? = true
    static func performWithoutAnimation(_ action: ()->Void) { action() }
}
final class Observation { func invalidate() {} }
final class UIScrollView: UIView {
    var contentSize = CGSize(width: 300, height: 2000)
    var bounds = CGSize(width: 300, height: 500)
    var contentOffset = CGPoint(x: 0, y: 680)
    var adjustedContentInset: (top: CGFloat, bottom: CGFloat) = (20, 10)
    var isScrollEnabled = true, isDragging = false, isDecelerating = false
    var changed: ((UIScrollView, Int)->Void)?
    func observe(_ key: KeyPath<UIScrollView, CGSize>, options: NSKeyValueObservingOptions,
                 changeHandler: @escaping (UIScrollView, Int)->Void) -> Observation {
        changed = changeHandler
        return Observation()
    }
    func setContentOffset(_ point: CGPoint, animated: Bool) { contentOffset = point }
    func layoutIfNeeded() {}
}
enum UIAccessibility {
    enum Notification { case layoutChanged }
    static let isVoiceOverRunning = true
    static var announcements = 0
    static func post(notification: Notification, argument: Any?) { announcements += 1 }
}
enum PPMarketplaceContentTransitionIntent { case initial, sectionChange }
""" + coordinator + "\n" + ledger + r"""
let turns = Turns.main
let coordinator = Coordinator()
let marker = UIView(), original = UIScrollView(), replacement = UIScrollView()
marker.superview = original
func update(_ replacing: Bool, _ change: Bool = false, _ revision: Int = 1) {
    coordinator.update(anchorView: marker, isReplacingContext: replacing,
                       contentTransitionIntent: change ? .sectionChange : .initial,
                       contentRevision: revision, onRestorationCompleted: {})
}
// The same scroll view keeps the old offset and clamps a shorter result.
update(true); turns.drain()
precondition(!original.isScrollEnabled)
original.contentOffset.y = 0
update(false); turns.drain()
precondition(original.isScrollEnabled && original.contentOffset.y == 680)
update(true); turns.drain()
original.contentSize.height = 600
update(false); turns.drain()
precondition(original.contentOffset.y == 110 && UIAccessibility.announcements == 2)
// Enqueue a section switch before the pending restoration callback.
update(true); turns.drain()
update(false); update(false, true, 2); turns.drain()
precondition(original.isScrollEnabled && original.contentOffset.y == -20)
original.contentOffset.y = 30
update(false, true, 2); turns.drain()
precondition(original.contentOffset.y == 30 && UIAccessibility.announcements == 2)
// Rebinding cannot move or announce a departed view.
update(true); turns.drain()
update(false); update(false); turns.step()
marker.superview = replacement
original.contentOffset.y = 800
original.changed?(original, 0)
turns.drain()
precondition(original.isScrollEnabled && original.contentOffset.y == 800)
precondition(replacement.contentOffset.y == 680 && UIAccessibility.announcements == 2)
update(true); turns.drain()
coordinator.dismantle()
precondition(replacement.isScrollEnabled)
let ledger = PPMarketplaceCellRevealLedger()
precondition(!ledger.startsVisible("a", in: 0))
ledger.scrollActive = true
for i in 0..<2000 {
    precondition(ledger.startsVisible(String(i), in: 1))
    ledger.markRevealed(String(i), in: 1)
}
ledger.scrollActive = false
precondition(ledger.startsVisible("73", in: 1))
precondition(!ledger.startsVisible("unseen", in: 1))
precondition(!ledger.startsVisible("73", in: 2))
print("PASS offset, clamp, section change, rebinding, deferred callbacks, accessibility, teardown and 2000 reveal IDs")
"""
with tempfile.TemporaryDirectory() as temp:
    path = Path(temp) / "main.swift"
    path.write_text(fixture)
    subprocess.run(["xcrun", "--sdk", "macosx", "swift", "-swift-version", "5", path], check=True, timeout=90)
