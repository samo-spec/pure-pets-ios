"""Exercise actual Swift callback queue handoff and account filtering without Firebase or UIKit."""
from pathlib import Path
import subprocess

home = Path(__file__).resolve().parents[1] / 'Pure Pets/MainApp/ModrenAppVC/SwiftUIHome'
repo = (home / 'Data/HomeRepository.swift').read_text()
store = (home / 'State/HomeStore.swift').read_text()
bridge = (home / 'Bridge/PPHomeDataBridge.m').read_text()


def method(text, name):
    start = text.index(name)
    end = text.index('\n    }', start) + 6
    return text[start:end]


refresh = method(store, 'private func beginTrackedRefresh(')
assert refresh.index('repository.drainPendingEvents()') < refresh.index('refreshCompletionPending = true')
assert bridge.count('![ownerUID isEqualToString:(FIRAuth.auth.currentUser.uid ?: @"")]') == 2
assert bridge.count('[self publishEmptyAccountContent];') == 2
assert 'if (!accountChanged && self.lastRefreshDate &&' in bridge
assert 'if (self.promotionsDidChange) self.promotionsDidChange(@[]);' in bridge
assert repo.count('ownerUID: Auth.auth().currentUser?.uid') == 4

code = """
import Foundation
typealias PetAccessory = NSObject
typealias PetAd = NSObject
typealias ServiceModel = NSObject
typealias PPHomeBridgeLocationState = Int
typealias CLLocationCoordinate2D = Int
typealias HomeConnectivityState = Int
final class Auth {
    static let instance = Auth()
    static func auth() -> Auth { instance }
    var currentUser: User? = User(uid: "A")
    struct User { var uid: String }
}
""" + repo[repo.index("enum HomeRepositoryEvent"):repo.index("@MainActor")] + """
final class Queue {
    var isStarted = true
    var queuedBridgeEvents: [HomeRepositoryEvent] = []
    var onEvents: (([HomeRepositoryEvent]) -> Void)?
    func send(_ event: HomeRepositoryEvent) { forward(event) }
""" + method(repo, "private func forward(") + "\n" + method(repo, "func drainPendingEvents(") + """
}
final class Store {
    var delivered: [HomeRepositoryEvent] = []
    func withStateBatch(_ body: () -> Void) { body() }
    func applyEventBatch(_ events: [HomeRepositoryEvent], scopedSources: Set<Int>) {
        delivered.append(contentsOf: events)
    }
    func receive(_ events: [HomeRepositoryEvent]) { handleBatch(events) }
""" + method(store, "private func handleBatch(") + """
}
let q = Queue(), s = Store()
let a: [HomeRepositoryEvent] = [.orders([NSObject()], ownerUID:"A"),
    .promotions([NSObject()], ownerUID:"A"), .petProfiles([NSObject()], ownerUID:"A"),
    .petReminders([NSObject()], ownerUID:"A")]
for event in a { q.send(event) }
q.send(.mainKinds([]))
Auth.instance.currentUser = nil
q.onEvents = { s.receive($0) }
q.drainPendingEvents()
precondition(s.delivered.count == 1)
guard case .mainKinds = s.delivered.first else { exit(1) }
s.receive([.promotions([], ownerUID:nil)])
precondition(s.delivered.count == 2)
Auth.instance.currentUser = Auth.User(uid:"B")
s.receive(a + [.promotions([NSObject()], ownerUID:"B")])
precondition(s.delivered.count == 3)
guard case let .promotions(_, uid) = s.delivered.last, uid == "B" else { exit(1) }
q.send(.food([]))
DispatchQueue.main.async {
    precondition(s.delivered.count == 4)
    guard case .food = s.delivered.last else { exit(1) }
    print("PASS queued A → guest → B, private/delayed stale data rejected, public event retained, refresh handoff delivers once")
    exit(0)
}
dispatchMain()
"""
subprocess.run(["swift", "-"], input=code, text=True, check=True, timeout=60)
