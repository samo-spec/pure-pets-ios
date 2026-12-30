"""Exercise the actual feed favorite read policy with fake Firestore and auth."""
from pathlib import Path
import subprocess
import sys

path = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1] / (
    "Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift"
)
source = path.read_text()
assert source.count("feed: isHomeFeedShelf || marketplaceThumbnailSize != nil") == 3
policy = source.split("// Feed cards are transient.", 1)[1]
policy = policy[policy.index("@available"):policy.index("@available", policy.index("@available")+1)]
fixture = r'''
import Foundation
let kUsersCollection = "UsersCol"
enum UIApplication { static let willResignActiveNotification = Notification.Name("resign") }
typealias AuthStateDidChangeListenerHandle = Int
struct User { let uid: String }
final class Auth {
    static let instance = Auth()
    static func auth() -> Auth { instance }
    var change: ((Auth, User?) -> Void)?
    func addStateDidChangeListener(_ callback: @escaping (Auth, User?) -> Void) -> Int { change = callback; return 1 }
}
struct Snapshot { let exists: Bool }
enum Source { case cache }
final class Firestore {
    static let db = Firestore()
    static func firestore() -> Firestore { db }
    var path: [String] = []
    var result: Snapshot?
    var hits = 0
    func collection(_ name: String) -> Firestore { path.append(name); return self }
    func document(_ name: String) -> Firestore { path.append(name); return self }
    func getDocument(source: Source, completion: (Snapshot?, Error?) -> Void) {
        precondition(path == ["UsersCol", "a", "favoritesAccessories", "x"])
        hits += 1
        path.removeAll()
        completion(result, nil)
    }
}
enum PPUniversalCellSwiftUIBridge {
    static var uid = "a"
    static func favoriteUserID() -> String { uid }
    static var requests = [(Bool, Bool) -> Void]()
    static func readFavorite(itemID: String, collection: String, completion: @escaping (Bool, Bool) -> Void) {
        requests.append(completion)
    }
}
''' + policy + r'''
@MainActor func exercise() async {
    typealias Bridge = PPUniversalCellSwiftUIBridge
    let policy = PPFeedFavoriteReads.shared
    var values = [Bool]()
    func read(_ force: Bool = false, _ collection: String = "favoritesAccessories") {
        policy.read(itemID: "x", collection: collection, force: force) { known, value in
            if known { values.append(value) }
        }
    }
    func wait() async { await withCheckedContinuation { c in DispatchQueue.main.async { c.resume() } } }
    read(); read()
    precondition(Bridge.requests.count == 1)
    Bridge.requests.removeFirst()(true, false)
    precondition(values == [false, false])
    // An offscreen detail write without a card notification changes the local document.
    Firestore.db.result = Snapshot(exists: true)
    read(); await wait()
    precondition(values.last == true && Bridge.requests.isEmpty && Firestore.db.hits == 1)
    Firestore.db.result = nil
    read(); await wait()
    precondition(Bridge.requests.count == 1)
    Bridge.requests.removeFirst()(false, false)
    read()
    precondition(Bridge.requests.count == 1)
    NotificationCenter.default.post(name: Notification.Name("PPUniversalFavoriteChanged"),
        object: nil, userInfo: ["userID":"a", "collection":"favoritesAccessories", "itemID":"x", "saved":false])
    Bridge.requests.removeFirst()(true, true)
    precondition(values == [false, false, true, false])
    read(); Bridge.requests.removeFirst()(true, true)
    NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
    read(); precondition(Bridge.requests.count == 1)
    Bridge.uid = "b"; Auth.auth().change?(Auth.auth(), User(uid: "b"))
    read(); precondition(Bridge.requests.count == 2)
    let before = values.count
    Bridge.requests.removeFirst()(true, false)
    precondition(values.count == before)
    Bridge.requests.removeFirst()(true, true)
    read(true); precondition(Bridge.requests.count == 1)
    Bridge.requests.removeFirst()(true, true)
    read(false, "favoritesAdoptPets"); read(false, "favoritesAdoptPets")
    precondition(Bridge.requests.count == 2)
    print("PASS coalescing, warm local write, missed cache, unknown, notification, stale response, foreground, UID, force, adoption")
}
await exercise()
'''
subprocess.run(["swift", "-"], input=fixture, text=True, timeout=60, check=True)

