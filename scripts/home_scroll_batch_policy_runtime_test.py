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
methods='\n'.join(extract(t) for t in ('private var hasPendingPublicWork:', 'private var shouldDeferPublicScrollBatch:', 'func setVerticalScrollActive(', 'private func schedulePublicEventFlush()', 'private func flushPublicEvents('))
fixture="""
import Foundation
final class Harness {
    enum Phase { case coldLoading, warmLoading, loaded, refreshing, partial, empty, failed }
    typealias HomeRepositoryEvent = Int
    struct HomeScopeKey: Hashable { let categoryID: Int; let source: Int }
    struct State { var phase = Phase.loaded; var selectedMainKindID: Int? = 1 }
    var state = State()
    var verticalScrollActive = false
    var refreshCompletionPending = false
    var pendingPublicEvents: [Int] = []
    var pendingPublicFlush: DispatchWorkItem?
    var pendingScopedSources = Set<HomeScopeKey>()
    var batches: [[Int]] = []
    var scopeBatches: [Set<Int>] = []
    func restartHeroRotation() {}
    func restartPromotionRotation() {}
    func handleBatch(_ events: [Int], scopedSources: Set<Int>) {
        batches.append(events); scopeBatches.append(scopedSources)
    }
    func enqueue(_ event: Int) { pendingPublicEvents.append(event); schedulePublicEventFlush() }
    func enqueueScope(_ category: Int, _ source: Int) {
        pendingScopedSources.insert(HomeScopeKey(categoryID: category, source: source))
        schedulePublicEventFlush()
    }
    func drain(_ urgent: [Int] = []) { flushPublicEvents(including: urgent) }
    var deferred: Bool { shouldDeferPublicScrollBatch }
"""+'\n'+methods+'\n}\n'+"""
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
h.enqueue(1); h.enqueue(2); h.enqueueScope(1, 7); h.enqueueScope(1, 7); h.enqueueScope(2, 9)
precondition(h.pendingPublicEvents == [1, 2] && h.batches.isEmpty)
RunLoop.current.run(until: Date().addingTimeInterval(0.55))
precondition(h.batches.isEmpty, "No 450ms fling-time commit")
h.setVerticalScrollActive(false)
precondition(h.batches == [[1, 2]] && h.scopeBatches == [Set([7])])
precondition(h.pendingPublicEvents.isEmpty && h.pendingScopedSources.isEmpty && h.pendingPublicFlush == nil)
h.setVerticalScrollActive(true); h.enqueue(3); h.enqueueScope(1, 8); h.drain([4])
precondition(h.batches == [[1, 2], [3, 4]] && h.scopeBatches.last == Set([8]))
h.setVerticalScrollActive(false)
precondition(h.batches.count == 2)
h.setVerticalScrollActive(true); h.enqueueScope(1, 7); h.state.selectedMainKindID = 2
h.setVerticalScrollActive(false); precondition(h.batches.count == 2, "Stale scope cannot republish")
h.setVerticalScrollActive(true); h.enqueueScope(2, 9)
RunLoop.current.run(until: Date().addingTimeInterval(2.2))
precondition(h.batches.count == 2, "Public work waits for idle even during a long fling")
h.setVerticalScrollActive(false); precondition(h.batches.count == 3 && h.scopeBatches.last == Set([9]))
print("PASS actual HomeStore scheduling: phase/refresh guards, 450ms no-flush, unified scoped/public idle drain, urgent merge, stale scope, duplicate suppression, long-fling idle-only drain")
"""
subprocess.run(['swift','-'],input=fixture,text=True,check=True)
