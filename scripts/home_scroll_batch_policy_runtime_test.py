"""Exercise the actual HomeStore scheduling methods using a Foundation-only fixture.
This is deterministic policy/queue evidence, not UI frame-time evidence.
"""
from pathlib import Path
import subprocess
root=Path(__file__).resolve().parents[1]
s=(root/'Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/State/HomeStore.swift').read_text()
def extract(start):
    i=s.index(start); a=s.index('{',i); depth=1; j=a+1
    while depth:
        depth+=(s[j]=='{')-(s[j]=='}'); j+=1
    return s[i:j]
constant=next(line.strip() for line in s.splitlines() if 'private static let publicScrollBatchDelay:' in line)
methods='\n'.join(extract(t) for t in ('private var shouldDeferPublicScrollBatch:', 'func setVerticalScrollActive(', 'private func schedulePublicEventFlush()', 'private func flushPublicEvents()'))
fixture="""
import Foundation
final class Harness {
    enum Phase { case coldLoading, warmLoading, loaded, refreshing, partial, empty, failed }
    struct State { var phase = Phase.loaded }
    var state = State()
    var verticalScrollActive = false
    var refreshCompletionPending = false
    var pendingPublicEvents: [Int] = []
    var pendingPublicFlush: DispatchWorkItem?
    var batches: [[Int]] = []
    func restartHeroRotation() {}
    func restartPromotionRotation() {}
    func handleBatch(_ events: [Int]) { batches.append(events) }
    func enqueue(_ event: Int) { pendingPublicEvents.append(event); schedulePublicEventFlush() }
    func drain() { flushPublicEvents() }
    var deferred: Bool { shouldDeferPublicScrollBatch }
"""+constant+'\n'+methods+'\n}\n'+"""
let h = Harness()
precondition(!h.deferred)
h.setVerticalScrollActive(true)
precondition(h.deferred)
h.state.phase = .partial
precondition(h.deferred)
for phase in [Harness.Phase.coldLoading, .warmLoading, .refreshing, .empty, .failed] {
    h.state.phase = phase; precondition(!h.deferred)
}
h.state.phase = .loaded
h.refreshCompletionPending = true
precondition(!h.deferred)
h.refreshCompletionPending = false
h.enqueue(1); h.enqueue(2)
precondition(h.pendingPublicEvents == [1, 2] && h.batches.isEmpty)
h.setVerticalScrollActive(false)
precondition(h.batches == [[1, 2]] && h.pendingPublicEvents.isEmpty && h.pendingPublicFlush == nil)
h.setVerticalScrollActive(true); h.enqueue(3); h.drain()
precondition(h.batches == [[1, 2], [3]])
h.setVerticalScrollActive(false)
precondition(h.batches.count == 2)
print("PASS actual HomeStore policy: scroll/phase/refresh guards, idle drain, urgent drain, no duplicate batches")
"""
subprocess.run(['swift','-'],input=fixture,text=True,check=True)
