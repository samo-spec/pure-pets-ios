"""Execute actual snapshot-plan cache and image-key code with host fixtures.
This is not a device timing test. UIKit binding checks are source contracts.
"""
from pathlib import Path
import subprocess
root = Path(__file__).resolve().parents[1] / "Pure Pets"
home = root / "MainApp/ModrenAppVC/SwiftUIHome"
store = (home / "State/HomeStore.swift").read_text()
image = (root / "Shared/Components/AppRemoteImage.swift").read_text()
cache = store[store.index("    @Published private(set) var committedState:"):store.index("    private(set) var state: HomeViewState")]
start = image.index("    static func cacheKey(_ url: URL, scope: String) -> String {")
key = image[start:image.index("\n    }",start)+6]
fixture = """
import Foundation
import Combine
import CryptoKit
struct HomeViewState { let generation: Int }
struct PPHomePresentationPlan { let generation: Int }
enum PPHomePresentationResolver {
    static var calls = 0
    static func plan(for state: HomeViewState) -> PPHomePresentationPlan {
        calls += 1
        return PPHomePresentationPlan(generation: state.generation)
    }
}
final class Harness {
""" + cache + """
    init() { committedState = HomeViewState(generation: 0) }
    func commit(_ n: Int) { committedState = HomeViewState(generation: n) }
    func stage(_ n: Int?) { stagedState = n.map { HomeViewState(generation: $0) } }
}
enum PPImageIdentity {
""" + key + """
}
let h = Harness()
for _ in 0..<100 { precondition(h.presentationPlan.generation == 0) }
precondition(PPHomePresentationResolver.calls == 1)
h.stage(2)
precondition(h.presentationPlan.generation == 2)
h.stage(nil)
precondition(h.presentationPlan.generation == 0)
precondition(PPHomePresentationResolver.calls == 2)
h.commit(3)
for _ in 0..<100 { precondition(h.presentationPlan.generation == 3) }
precondition(PPHomePresentationResolver.calls == 3)
for i in 0..<300 {
    let url = URL(string: "https://example.test/photo-\\(i).jpg?version=\\(i)")!
    for scope in ["guest", "user:a", "user:مرحبا"] {
        let material = "\\(scope.utf8.count):\\(scope)\\(url.absoluteString)"
        let original = "pp.image.v1." + SHA256.hash(data: Data(material.utf8)).map { String(format: "%02x", $0) }.joined()
        precondition(original == PPImageIdentity.cacheKey(url, scope: scope))
    }
}
print("PASS snapshot cache: 200 repeated accesses, staged/committed separation, invalidation; 900 exact legacy cache-key comparisons")
"""
subprocess.run(["swift", "-"], input=fixture,text=True,check=True)
hero = (home / "Views/HomeHeroV2View.swift").read_text()
card = (home / "Views/HomeUniversalCard.swift").read_text()
universal = (root / "MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift").read_text()
assert "context.coordinator.boundScope != scope" in hero and "coordinator.boundScope == scope" in hero
assert "context.coordinator.scope != scope" in card and "coordinator?.scope == scope" in card
assert "let requestScope = (isHomeFeedShelf || marketplaceThumbnailSize != nil) ? AppRemoteImagePipeline.bindingScope : nil" in universal
assert "requestScope == nil || AppRemoteImagePipeline.bindingScope == requestScope" in universal
print("PASS scoped Home image binding source contracts")
