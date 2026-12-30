"""Exercise the production download gate, cancellation and directory projection on a Mac.
These are isolated host checks. A real cache/network/device run is separate.
"""
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1] / "Pure Pets"
image = (ROOT / "Shared/Components/AppRemoteImage.swift").read_text()
directory = (ROOT / "MainApp/Accessories/AccessFiles/PPProviderCompaniesSwiftUI.swift").read_text()
home = ROOT / "MainApp/ModrenAppVC/SwiftUIHome"
store = (home / "State/HomeStore.swift").read_text()
bridge = (home / "Bridge/PPHomeDataBridge.m").read_text()
vm = (ROOT / "MainApp/ModrenAppVC/PPDataView/PPDataViewVM.m").read_text()
assert vm.count("includeSort:NO") == 1 and vm.count("includeSort:YES") == 2
assert vm.index("if (!includeSort) return filtered") < vm.index('sortSignpostID')
assert 'pending.owner == ownerUID, pending.ids == itemIDs' in store
assert 'generation == self.orderResolutionGeneration else { return }' in store
accepted = store.split("resolvedRepository.onRefreshAccepted =", 1)[1].split("resolvedRepository.onEvents =", 1)[0]
assert "lastAcceptedRefresh = ProcessInfo.processInfo.systemUptime" in accepted
assert store.count("lastAcceptedRefresh =") == 1
reselection = store.split("func handleReselection(", 1)[1].split("\n    }", 1)[0]
assert reselection.index("guard !refreshCompletionPending") < reselection.index("repository.refresh()")
tracked = store.split("private func beginTrackedRefresh()", 1)[1]
assert tracked.index("repository.drainPendingEvents()") < tracked.index("flushPublicEvents()") < tracked.index("refreshRequestGeneration += 1")
assert 'if (fetchServerConfig) [self publishCurrentMainKinds];' in bridge
assert 'refreshOrdersListenerIfNeededForce:accessChanged' in bridge
assert 'self.ordersListener = nil;' in bridge.split('Keep error delivery',1)[1].split('publishError:',1)[0]
assert 'self.pathMonitor === monitor' in (home / "Data/HomeRepository.swift").read_text()
assert 'if hostedLanguage !=' in directory and 'requestedCategory != store.categoryIdentifier' in directory
assert 'let previews = isCompact || dynamicTypeSize.isAccessibilitySize ? [] : previewItems' in directory

playback = bridge.split("- (void)pp_updateMarketplacePlayback\n{", 1)[1].split("@end", 1)[0]
assert "pp_loadMarketplaceAnimationIfNeeded" not in playback
assert "!self.window || !self.playbackEnabled" in playback
assert "self.window && [notification.name isEqualToString:UIApplicationDidBecomeActiveNotification]" in bridge
assert "self.fallbackImageView.hidden = self.animationLoaded" in bridge
card = (ROOT / "MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift").read_text()
assert "if self.favoriteStatus != saved" in card and "if self.favoriteStatus != next" in card
assert card.index("favoriteGeneration &+= 1",card.index("func receiveFavoriteChange(")) < card.index("guard loadedFavoriteIdentity != identity")
gate = image[image.index("final class AppRemoteImageTask:"):image.index("enum AppRemoteImagePipeline {")]
fixture = r"""
import Foundation
import Combine
protocol AsyncImageDownloadRequestModifier: Sendable {
    func modified(for request: URLRequest) async -> URLRequest?
    var onDownloadTaskStarted: (@Sendable (DownloadTask?) -> Void)? { get }
}
enum PPImageIdentity { static var scope = "a" }
final class DownloadTask { var cancelled = false; func cancel() { cancelled = true } }
""" + gate + r"""
let req = URLRequest(url: URL(string:"https://example.invalid/image")!)
func checkGate() async {
    let owner = AppRemoteImageTask()
    let gate = AppImageDownloadGate(owner:owner, scope:"a")
    let valid = await gate.modified(for:req)
    precondition(valid != nil)
    let first = DownloadTask(), retry = DownloadTask()
    gate.onDownloadTaskStarted?(first)
    gate.onDownloadTaskStarted?(retry)
    owner.cancel()
    precondition(retry.cancelled && !owner.finish())
    let late = DownloadTask()
    gate.onDownloadTaskStarted?(late)
    precondition(late.cancelled)
    let rejected = await gate.modified(for:req)
    precondition(rejected == nil)
    let next = AppRemoteImageTask()
    let other = AppImageDownloadGate(owner: next, scope:"a")
    PPImageIdentity.scope = "b"
    let stale = await other.modified(for:req)
    precondition(stale == nil)
    let crossing = DownloadTask()
    other.onDownloadTaskStarted?(crossing)
    precondition(crossing.cancelled)
    precondition(next.finish() && !next.finish())
}
await checkGate()
print("PASS cancel before start, active retry, late start, account switch, single completion")
"""
# Preserve the real store's filter, category matching, sorting and invalidation.
source = directory[directory.index("final class PPProviderCompaniesStore:"):directory.index("// MARK: - Screen View")]
source = source[:source.index("    func load()")] + source[source.index("    func toggleFavorite"):]
source = source.replace("    private var indexedKinds", """
    func publish(_ values:[PPProviderStorefrontProviderRecord]) { records = values }
    private var indexedKinds""")
fixture += r"""
enum Language { static var code = "ar"; static func currentLanguageCode() -> String? { code } }
enum PPProviderStorefrontL10n { static func text(_ key: String) -> String { key } }
struct Item {
    let raw: String
    let petMainCategoryID: Int
    init(name: String, petMainCategoryID: Int) { raw = name; self.petMainCategoryID = petMainCategoryID }
    var name: String { raw == "A" && Language.code == "en" ? "" : raw }
}
struct PPProviderStorefrontProviderRecord {
    let displayName: String
    let verified: Bool
    let productCount: Int
    let items:[Item]
    var latestCreatedAt: Date? { nil }
    let aboutText = "home"
    let cityText = "doha"
}
""" + source + r"""
let directory = PPProviderCompaniesStore()
let records = [
    PPProviderStorefrontProviderRecord(displayName:"Éva",verified:false,productCount:8,items:[Item(name:"A",petMainCategoryID:11)]),
    PPProviderStorefrontProviderRecord(displayName:"سالم",verified:true,productCount:3,items:[Item(name:"  ",petMainCategoryID:11),Item(name:"B",petMainCategoryID:12)])
]
directory.publish(records)
func names()->[String] { directory.visibleRecords.map(\.displayName) }
precondition(names()==["سالم","Éva"])
directory.toggleFavorite(for:"1")
precondition(names()==["سالم","Éva"])
directory.searchQuery = "eva"
precondition(names()==["Éva"])
directory.searchQuery = "سالم"
precondition(names()==["سالم"])
directory.clearDiscovery()
directory.selectBrowseCategory(1)
precondition(names()==["Éva"])
Language.code = "en"
precondition(names().isEmpty && !directory.availableBrowseKinds.contains(11))
Language.code = "ar"
precondition(directory.availableBrowseKinds.contains(11) && names()==["Éva"])
directory.selectBrowseCategory(8)
precondition(names()==["سالم"])
directory.clearDiscovery()
directory.discoveryMode = .topSellers
precondition(names()==["Éva","سالم"])
directory.discoveryMode = .featured
precondition(names()==["سالم"])
directory.publish([records[0]])
precondition(names().isEmpty)
directory.clearDiscovery()
precondition(names()==["Éva"])
directory.configure(categoryIdentifier:"pharmacy", categoryTitleKey:nil, categorySubtitleKey:nil)
precondition(names().isEmpty)
print("PASS category aliases, whitespace, English/Arabic search, mode, favorite, replacement and category reset")
"""
subprocess.run(["swift","-swift-version","5","-"], input=fixture, text=True, check=True)
