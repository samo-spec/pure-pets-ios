"""Run the real Marketplace store's provider and filter callbacks on the Mac.
The clock and data source are controlled. No device, network or app build.
"""
from pathlib import Path
import subprocess
import unittest

DATA = Path(__file__).resolve().parents[1] / "Pure Pets/MainApp/ModrenAppVC/PPDataView"
STORE = (DATA / "PPMarketplaceDataViewStore.swift").read_text()
BRIDGE = (DATA / "PPMarketplaceDataViewBridge.m").read_text()


def method(name):
    start = STORE.index("func " + name + "(")
    return STORE[start:STORE.index("\n    }", start) + 6]


class MarketplaceRefreshTests(unittest.TestCase):
    def test_delayed_refresh_and_filter_actions(self):
        code = r"""
import Foundation
enum Clock {
    static var callbacks: [() -> Void] = []
    static func schedule(_ action: @escaping () -> Void) { callbacks.append(action) }
    static func flush() {
        let pending = callbacks
        callbacks.removeAll()
        pending.forEach { $0() }
    }
}
struct Section { let rawValue = 1 }
enum PPMarketplaceText { static func localized(_ key: String) -> String { key } }
enum LoadState: Equatable { case content, offline(String), failed(String) }
enum Intent { case initial }
enum Failure: Error { case unavailable }
struct PPMarketplaceProviderOption {
    let providerID: String
    let title: String
    let photoURL: String?
    let itemCount: Int
}
let PPFilterIDSort = "sort"
final class Group {
    let filterID: String
    var selectedValue = 0
    init(_ id: String) { filterID = id }
}
struct Draft { let groups = [Group(PPFilterIDSort), Group("price")] }
struct UISelectionFeedbackGenerator { func selectionChanged() {} }
struct Motion { static func spring(response: Double, dampingFraction: Double) -> Self { Self() } }
struct Signal { func send() {} }
final class Bridge {
    var isLoading = false
    var currentSection = Section()
    var isNetworkAvailable = false
    var incomingTitle: String?
    var scans = 0
    var counts = 0
    func sectionSupportsProviderFilter(_ section: Section) -> Bool { true }
    func activeFilterCount(for section: Section) -> Int { 0 }
    func navigationContext(for section: Section, selectedProviderID: String) -> (subtitle: String, id: String) {
        ("Shop", selectedProviderID)
    }
    func providerOptions(items: [String], section: Section) -> [PPMarketplaceProviderOption] {
        scans += 1
        return items.map { PPMarketplaceProviderOption(providerID: $0, title: incomingTitle ?? $0, photoURL: nil, itemCount: 1) }
    }
    func previewResultCount(for draft: Draft, matchingProviderID: String?) -> Int {
        counts += 1
        return draft.groups.last!.selectedValue == 1 ? 7 : 8
    }
}
final class Store {
    let bridge = Bridge()
    var currentSection = Section()
    var isRefreshing = false
    var isReplacingContext = false
    var contentTransitionIntent = Intent.initial
    var didLoadContent = false
    var updateErrorMessage: String?
    var loadState = LoadState.content
    var navigationRefreshes = 0
    func refreshPresentationState(includeContext: Bool) {}
    func commitBridgeContentTransitionIfNeeded() {}
    var selectedProviderID: String? = "A"
    var selectedProviderIDs = [1: "A"]
    var providerOptions: [PPMarketplaceProviderOption] = []
    var rawItems = ["A"]
    var bridgeContextCommitPending = false
    var scrollInteractionActive = false
    var providerIdentityRefreshPending = false
    var providerIdentityRefreshScheduled = false
    var filterDraft: Draft? = Draft()
    var filterPreviewCount = 8
    var records = ["A"]
    let objectWillChange = Signal()
    func rebuildNavigationContext() { navigationRefreshes += 1 }
    func performMotion(_ motion: Motion, _ action: () -> Void) { action() }
    func synchronizeMedicineFilters(in state: Draft, changedGroupID: String, newValue: Int) {}
"""
        for name in ("consume", "setMarketplaceScrollActive", "scheduleProviderIdentityRefresh",
                     "rebuildProviderOptions", "selectFilterOption", "updateFilterPreview"):
            code += method(name).replace(
                "DispatchQueue.main.asyncAfter(deadline: .now() + 0.12)", "Clock.schedule"
            ) + "\n"
        code += r"""
}
var failures = [String]()
func check(_ value: Bool, _ message: String) { if !value { failures.append(message) } }
let s = Store()
s.scheduleProviderIdentityRefresh()
check(Clock.callbacks.count == 1, "initial refresh not scheduled")
s.bridgeContextCommitPending = true
s.bridge.isLoading = true
s.rawItems = []
Clock.flush()
check(s.selectedProviderIDs[1] == "A" && s.selectedProviderID == "A", "late refresh erased remembered shop")
s.scheduleProviderIdentityRefresh()
check(Clock.callbacks.isEmpty, "refresh queued while replacing context")
Clock.flush()
s.bridge.isLoading = false
s.scheduleProviderIdentityRefresh()
Clock.flush()
check(s.bridge.scans == 0, "recounted before replacement commit")
s.bridgeContextCommitPending = false
s.rawItems = ["A","B"]
s.scheduleProviderIdentityRefresh()
s.scheduleProviderIdentityRefresh()
s.setMarketplaceScrollActive(true)
Clock.flush()
check(s.providerIdentityRefreshPending && s.bridge.scans == 0, "recounted during scrolling")
s.setMarketplaceScrollActive(false)
Clock.flush()
check(s.bridge.scans == 1 && s.providerOptions.count == 2, "missed coalesced refresh after scrolling")
s.rawItems = ["B"]
s.rebuildProviderOptions()
check(s.selectedProviderID == nil && s.selectedProviderIDs.isEmpty, "lost genuine shop removal")
s.selectFilterOption(groupID: PPFilterIDSort, value: 3)
check(s.bridge.counts == 0 && s.filterPreviewCount == 8, "sort rescanned draft membership")
s.selectFilterOption(groupID: "price", value: 1)
s.selectFilterOption(groupID: PPFilterIDSort, value: 4)
check(s.bridge.counts == 1 && s.filterPreviewCount == 7, "membership preview invalidated incorrectly")
let retained = Store()
retained.rebuildProviderOptions()
retained.bridge.isLoading = true
retained.bridge.incomingTitle = "Updated A"
retained.scheduleProviderIdentityRefresh()
check(Clock.callbacks.isEmpty, "reconciled a transient loading snapshot")
retained.bridge.isLoading = false
retained.setMarketplaceScrollActive(true)
retained.consume(error: Failure.unavailable)
Clock.flush()
check(retained.bridge.scans == 1 && retained.records == ["A"], "recount during scrolling")
retained.setMarketplaceScrollActive(false)
Clock.flush()
check(retained.providerOptions.first?.title == "Updated A" && retained.navigationRefreshes == 1, "lost identity on failed refresh")
check(retained.selectedProviderID == "A" && retained.loadState == .content && retained.updateErrorMessage != nil, "stale-context handling damaged retained results")
let replaced = Store()
replaced.bridgeContextCommitPending = true
replaced.consume(error: Failure.unavailable)
Clock.flush()
check(replaced.rawItems.isEmpty && replaced.records.isEmpty && replaced.bridge.scans == 0, "restored previous context on failed switch")
let empty = Store()
empty.records = []
empty.rawItems = []
empty.consume(error: Failure.unavailable)
Clock.flush()
check(empty.bridge.scans == 0, "reloaded identities on empty failure")
if !failures.isEmpty { print(failures.joined(separator: "\n")); exit(1) }
"""
        result = subprocess.run(["swift", "-"], input=code, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_empty_loading_snapshot_does_not_forget_retained_shops(self):
        body = BRIDGE.split("- (void)hydrateProviderIdentitiesForItems:", 1)[1].split("#pragma mark", 1)[0]
        self.assertIn("if (self.viewModel.isLoading && items.count == 0)", body)
        guard = body.split("if (self.viewModel.isLoading && items.count == 0)", 1)[1].split("}", 1)[0]
        self.assertIn("removeAllObjects", guard)
        self.assertIn("return;", guard)
        self.assertNotIn("activeProviderIdentityIDs =", guard)
        self.assertLess(body.index("if (self.viewModel.isLoading"), body.index("self.activeProviderIdentityIDs = providerIDs.set"))

    def test_bridge_suppresses_unrelated_or_unchanged_notifications(self):
        finish = BRIDGE.split("[self.providerIdentityFetchesInFlight removeObject:providerID];", 1)[1]
        finish = finish.split("[self pp_drainProviderIdentityQueue]", 1)[0]
        self.assertLess(finish.index("previousIdentity ="), finish.index("pp_storeProviderIdentityForID:"))
        self.assertLess(finish.index("isEqualToDictionary:"), finish.index("self.providerIdentitiesDidChange();"))
        self.assertIn("[self.activeProviderIdentityIDs containsObject:providerID]", finish)
        self.assertIn("self.activeProviderIdentityIDs = providerIDs.set;", BRIDGE)
        self.assertIn("self.activeProviderIdentityIDs = nil;", BRIDGE)


if __name__ == "__main__":
    unittest.main()
