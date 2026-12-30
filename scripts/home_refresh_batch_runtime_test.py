"""Execute the Home refresh and delivery code with in-memory Foundation fixtures."""
from pathlib import Path
import subprocess

home = Path(__file__).resolve().parents[1] / "Pure Pets/MainApp/ModrenAppVC/SwiftUIHome"
repository = (home / "Data/HomeRepository.swift").read_text()
store = (home / "State/HomeStore.swift").read_text()
bridge = (home / "Bridge/PPHomeDataBridge.m").read_text()
cache = (home / "State/HomeScopedShelfCache.swift").read_text()

def method(text, start):
    i = text.index(start)
    cursor = text.index("{", i) + 1
    level = 1
    while level:
        level += (text[cursor] == "{") - (text[cursor] == "}")
        cursor += 1
    return text[i:cursor]

refresh = method(bridge, "- (BOOL)refreshFetchingServerConfig:")
assert "self.refreshDidBegin()" in refresh, "Shelf invalidation must follow an accepted refresh"
assert refresh.index("return NO;") < refresh.index("self.refreshDidBegin()") < refresh.index("refreshAccessoriesForGeneration:")
assert "bridge.refreshDidBegin =" in repository
assert "resolvedRepository.onRefreshAccepted =" in store
assert "resolvedRepository.onEvents =" in store
assert "invalidateSettled" not in method(store, "private func markLoaded(")
assert "globalSources.contains(source)" in method(store, "private func applyEventBatch(")
assert "if wasLoggedIn" in method(store, "private func rebuildPresentationSnapshot(")

fixture = cache + """
typealias HomeRepositoryEvent = Int
final class Repository {
    var isStarted = true
    var queuedBridgeEvents: [HomeRepositoryEvent] = []
    var onEvents: (([HomeRepositoryEvent]) -> Void)?
    func send(_ value: Int) { forward(value) }
""" + method(repository, "private func forward(") + "\n" + method(repository, "func drainPendingEvents(") + """
}
final class Delivery {
    enum HomeRepositoryEvent: Equatable {
        case orders([Int]), petProfiles([Int]), petReminders([Int])
        case homeConfig, mainKinds, ads, nearby, failure
    }
    var urgent: [[HomeRepositoryEvent]] = []
    var ordinary: [HomeRepositoryEvent] = []
    func handle(_ event: HomeRepositoryEvent) { ordinary.append(event) }
    func flushPublicEvents(including events: [HomeRepositoryEvent]) { urgent.append(events) }
    func deliver(_ events: [HomeRepositoryEvent]) { handleBridgeEvents(events) }
""" + method(store, "private func handleBridgeEvents(") + """
}
let delivery = Delivery()
let reset: [Delivery.HomeRepositoryEvent] = [.petProfiles([]), .petReminders([]), .orders([]), .nearby]
delivery.deliver(reset)
precondition(delivery.urgent == [reset] && delivery.ordinary.isEmpty)
delivery.deliver([.mainKinds, .ads])
precondition(delivery.urgent == [reset] && delivery.ordinary == [.mainKinds, .ads])
delivery.deliver([.ads, .failure])
precondition(delivery.ordinary == [.mainKinds, .ads, .ads, .failure])
let firstLoad: [Delivery.HomeRepositoryEvent] = [.mainKinds, .homeConfig] + reset
delivery.deliver(firstLoad)
precondition(delivery.urgent == [reset, firstLoad])
print("PASS one reset batch, startup batch, public-only scroll path, urgent failure order")
enum Source: Int { case catalog = 1, ads = 2 }
final class Store {
    static let categoryShelfSources: [Source] = [.catalog, .ads]
    var scopedShelves = HomeScopedShelfCache<[Int]>()
    var refreshCompletionPending = true
    var refreshPendingSources: Set<Int> = [1]
    var refreshUpdatedSectionIDs = Set<Int>()
    var waitingForScopedRefresh = Set<Int>()
    var state = (selectedMainKindID: Optional(7), other: 0)
    var completed = 0
    func publishSectionDataReload(_ ids: Set<Int>) {}
    func finishTrackedRefresh(timedOut: Bool) {
        precondition(!timedOut)
        completed += 1
        refreshCompletionPending = false
    }
    func accept() { invalidateSettledShelves() }
    func receive(_ global: Bool) {
        let globalSources: Set<Int> = global ? [1] : []
        let sources: Set<Int> = [1]
        var remaining: Set<Int> = [11]
""" + method(store, "for source in Array(waitingForScopedRefresh)") + """
        func sectionIDsAffected(by source: Int) -> Set<Int> { [11] }
""" + method(store, "for source in sources.sorted()") + """
    }
""" + "\n".join(method(store, name) for name in (
    "private func invalidateSettledShelves(",
    "private func publishOrQueueSectionReloads(",
    "private func queueOrPublishSectionDataReload(",
)) + """
}
let r = Repository()
var batches: [[Int]] = []
r.onEvents = { batches.append($0) }
for event in [7, 8, 9, 5] { r.send(event) }
precondition(batches.isEmpty)
DispatchQueue.main.async {
    precondition(batches == [[7, 8, 9, 5]])
    r.send(3)
    r.drainPendingEvents()
    precondition(batches == [[7, 8, 9, 5], [3]])
    r.send(6)
    r.drainPendingEvents()
    precondition(batches == [[7, 8, 9, 5], [3], [6]])
    r.send(4)
    r.isStarted = false
    DispatchQueue.main.async {
        precondition(batches.count == 3)
        print("PASS immediate guest deliveries preserve order, one drain, stop guard")
        exit(0)
    }
}
let key = HomeScopeKey(categoryID: 7, source: 1)
for firstGlobal in [false, true] {
    let s = Store()
    s.accept()
    let token = s.scopedShelves.begin(key)!
    if firstGlobal {
        s.receive(true)
        precondition(s.completed == 0)
    }
    precondition(s.scopedShelves.finish(key, token: token, result: .success([42])))
    s.receive(false)
    if !firstGlobal {
        precondition(s.completed == 0, "A shelf may not complete a missing global read")
        s.receive(true)
    }
    precondition(s.completed == 1)
    precondition(s.scopedShelves.begin(key) == nil, "Same-cycle read repeated")
    s.accept()
    let next = s.scopedShelves.begin(key)!
    precondition(s.scopedShelves[key].value == [42])
    s.accept()
    precondition(s.scopedShelves.begin(key) == nil, "In-flight refresh must be shared")
    precondition(!s.scopedShelves.finish(key, token: token, result: .success([1])))
    precondition(s.scopedShelves.finish(key, token: next, result: .success([43])))
}
let switching = Store()
let abandoned = switching.scopedShelves.begin(key)!
switching.receive(true)
precondition(switching.completed == 0)
switching.state.selectedMainKindID = nil
switching.receive(false)
precondition(switching.completed == 1 && switching.waitingForScopedRefresh.isEmpty)
precondition(switching.scopedShelves.finish(key, token: abandoned, result: .success([7])))
precondition(switching.completed == 1)
print("PASS scoped-first/global-first, switch to All, warm refresh, in-flight coalescing, superseded token")
dispatchMain()
"""
subprocess.run(["swift", "-"], input=fixture, text=True, check=True, timeout=60)
