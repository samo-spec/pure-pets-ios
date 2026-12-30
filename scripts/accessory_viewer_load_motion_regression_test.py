#!/usr/bin/env python3
"""Source-level regression checks for the iOS product-detail first-load motion."""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ACCESS = ROOT / "Pure Pets/MainApp/Accessories/AccessFiles"
SCREEN = (ACCESS / "PPAccessoryViewerScreen.swift").read_text()
STORE = (ACCESS / "PPAccessoryViewerStore.swift").read_text()
COMPONENTS = (ACCESS / "PPAccessoryViewerComponents.swift").read_text()
LOADED = SCREEN.split("private func loaded(", 1)[1].split("private func presentPanel(", 1)[0]
BAR = COMPONENTS.split("struct PPAccessoryViewerTopBar: View", 1)[1].split("struct PPAccessoryViewerNavBarSmartPill", 1)[0]
ASK = COMPONENTS.split("struct PPAccessoryPetFitCard: View", 1)[1].split("struct PPAccessoryPetCheckDetails", 1)[0]
DETAILS = COMPONENTS.split("struct PPAccessoryPetCheckDetails: View", 1)[1].split("private extension PPAccessoryViewerDetailTone", 1)[0]
DOCK = COMPONENTS.split("private struct PPAccessoryCommerceDock: View", 1)[1].split("private struct PPAccessoryPaymentOptions", 1)[0]
HOST = (ACCESS / "PPAccessoryViewerHostingController.swift").read_text()
LEGACY = (ACCESS / "AccessViewerVC.m").read_text()
BRIDGE = (ACCESS / "PPAccessoryViewerLegacyBridge.m").read_text()
REMOTE_IMAGE = (ROOT / "Pure Pets/Shared/Components/AppRemoteImage.swift").read_text()

checks = []

def check(name: str, condition: bool) -> None:
    checks.append((name, bool(condition)))

check(
    "UIKit presentation completion is published by the existing viewer store",
    "@Published private(set) var hostTransitionDidComplete = false" in STORE
    and "func markHostTransitionDidComplete()" in STORE,
)
check(
    "Hosting controller forwards the completion signal to the store",
    "private let store: PPAccessoryViewerStore" in HOST
    and "@objc func hostTransitionDidComplete()" in HOST
    and "store.markHostTransitionDidComplete()" in HOST,
)
check(
    "UIKit signals completion from AccessViewerVC.viewDidAppear",
    "- (void)viewDidAppear:(BOOL)animated" in LEGACY
    and "[self.swiftUIViewerController hostTransitionDidComplete];" in LEGACY,
)
check(
    "Local cart projection, not scene activation or a delayed task, resolves the loading bar",
    "if store.hasLoadedInitialState {" in LOADED
    and "PPAccessoryPersistentDecisionBarLoading(" in LOADED
    and "PPAccessoryPersistentDecisionBar(" in LOADED
    and "@Published private(set) var hasLoadedInitialState = false" in STORE
    and "refreshCartState()\n        hasLoadedInitialState = true" in STORE
    and "scenePhase" not in SCREEN and "entranceReady" not in SCREEN,
)
check(
    "Expensive media and supplementary reads remain deferred to the UIKit push",
    "mediaLoadingEnabled: store.shouldLoadRemoteMedia" in LOADED
    and "contentScope == .quickAdd || hostTransitionDidComplete" in STORE
    and "guard !didStartSupplementaryLoads, let snapshot" in STORE,
)
check(
    "Loading, loaded and failure states use a bounded phase crossfade",
    SCREEN.count(".transition(.opacity)") >= 3
    and "Animation.easeInOut(duration: 0.18)" in SCREEN
    and "value: visiblePhaseIdentity" in SCREEN,
)
check(
    "Navigation and scrolling are never hidden or disabled by a presentation flag",
    "PPAccessoryViewerTopBar(" in LOADED and "ScrollView {" in LOADED
    and "hasEntered" not in SCREEN
    and ".allowsHitTesting(" not in LOADED and ".accessibilityHidden(" not in LOADED
    and ".disabled(" not in LOADED
    and all(action in BAR for action in ("store.close", "store.toggleFavorite", "store.share"))
    and BAR.count("width: 44, height: 44") >= 2,
)
check(
    "The bottom controls occupy their own space without a full-screen hit layer",
    "VStack(spacing: 0) {\n                ScrollViewReader" in LOADED
    and ".frame(maxHeight: .infinity, alignment: .bottom)" not in LOADED
    and "decisionBarHeight" not in SCREEN,
)
check(
    "Details, payments and seller each have an independent full-width button",
    all(('open: $' + state) in DETAILS and ('if ' + state + ' {') in DETAILS
        for state in ("expanded", "showsPayment", "showsSeller"))
    and "open.wrappedValue.toggle()" in DETAILS
    and ".frame(maxWidth: .infinity, minHeight: 64" in DETAILS
    and ".contentShape(Rectangle())" in DETAILS
    and ".accessibilityValue(" in DETAILS and ".id(snapshot.id)" in LOADED
    and "PPAccessoryPaymentOptions(" in DETAILS and "PPAccessoryDetailRail(" in DETAILS,
)
check(
    "Expanding near the dock brings the section into view without scrolling on collapse",
    ".id(key)" in DETAILS and "guard isOpen else { return }" in DETAILS
    and "row.bounds(of: .scrollView)" in DETAILS and "revealSection(key)" in DETAILS
    and "scrollProxy.scrollTo(section, anchor: .center)" in LOADED,
)
check(
    "Pet artwork has a separate column, a wrapping layout and a non-interactive fallback",
    "HStack(alignment: .bottom" in ASK
    and "width: portraitSide, height: portraitSide" in ASK
    and "ViewThatFits(in: .horizontal)" in ASK
    and ".overlay(alignment: .bottomLeading)" not in ASK
    and ".offset(" not in ASK and ".allowsHitTesting(false)" in ASK
    and "store.canPreparePetInquiry" in ASK and "pp.petCheck.ask" in ASK
    and "layoutDirection == .rightToLeft" in ASK and "isAccessibilitySize" in ASK,
)
check(
    "Interrupted cart feedback clears local progress and retains store validation",
    "commitTask?.cancel()" in DOCK.split(".onDisappear", 1)[1].split("private var rail", 1)[0]
    and "commitPhase = .idle" in DOCK.split(".onDisappear", 1)[1].split("private var rail", 1)[0]
    and all(gate in DOCK for gate in ("store.cartPhase != .processing", "!store.isCheckoutProcessing",
        "store.remainingStock > 0", "store.hasResolvedVariantOptions", "store.checkoutPreviewCanCommit",
        "store.isPurchaseDataCurrent", "!snapshot.isUnavailable")),
)
check(
    "Entrance affects only visual properties, with Reduce Motion support",
    "store.hostTransitionDidComplete || reduceMotion" in LOADED
    and "reduceMotion ? nil : PPAccessoryViewerMotion.phaseTransition" in SCREEN
    and "reduceMotion ? nil : PPAccessoryViewerMotion.entrance" in LOADED
    and "Task.yield()" not in SCREEN,
)
check(
    "Existing UIKit push navigation remains the route owner",
    "[navigation pushViewController:viewer animated:YES];" in BRIDGE,
)
check(
    "Remote-image fade and Reduce Motion policy remain unchanged",
    "fadeDuration: TimeInterval = 0.2" in REMOTE_IMAGE
    and ".fade(duration: reduceMotion || homeImageTransitionsDisabled ? 0 : fadeDuration)" in REMOTE_IMAGE,
)

listener = STORE.split("private func startLiveListener()", 1)[1].split("private func stopLiveListener()", 1)[0]
product = BRIDGE.split('collectionWithPath:@"petAccessories"] documentWithPath:cleanID];', 1)[1].split("+ (void)fetchOwnerForAccessory:", 1)[0]
check(
    "Product cache, uncommitted changes and local deletion cannot establish server stock",
    "addSnapshotListenerWithIncludeMetadataChanges:YES" in product
    and product.index("snapshot.metadata.isFromCache") < product.index("snapshot.metadata.hasPendingWrites")
    < product.index("onUpdate(PPAccessoryLiveUpdateStatusFailed") < product.index("if (!snapshot.exists)")
    < product.index("onUpdate(PPAccessoryLiveUpdateStatusUpdated"),
)
check(
    "Detail, quick add and variant previews wait for a confirmed product, with bounded recovery",
    "var livePhase: PPAccessoryViewerLivePhase = .refreshing" in STORE
    and "livePhase = nextSnapshot.isUnavailable ? .deleted : .refreshing" in STORE
    and "if contentScope" not in listener
    and listener.index("livePhase = .refreshing") < listener.index("observeShop()")
    and listener.count("self.liveRequestID == requestID") >= 2
    and "self.livePhase == .refreshing else { return }" in listener
    and "guard livePhase == .current, let accessory, let snapshot else { return false }" in STORE,
)

failed = [name for name, passed in checks if not passed]
for name, passed in checks:
    print(("PASS " if passed else "FAIL ") + name)
print(f"\n{len(checks) - len(failed)}/{len(checks)} checks passed")
if failed:
    raise SystemExit(1)
