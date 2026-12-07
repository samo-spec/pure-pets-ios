#!/usr/bin/env python3
"""Source-level regression checks for the iOS product-detail first-load motion."""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ACCESS = ROOT / "Pure Pets/MainApp/Accessories/AccessFiles"
SCREEN = (ACCESS / "PPAccessoryViewerScreen.swift").read_text()
STORE = (ACCESS / "PPAccessoryViewerStore.swift").read_text()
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
    "Loading skeleton remains visible until the UIKit transition completes",
    "if !hasEntered &&" in SCREEN
    and "store.hostTransitionDidComplete || scenePhase != .active" in SCREEN
    and "loadingState(proxy: proxy)" in SCREEN
    and "visiblePhaseIdentity" in SCREEN,
)
check(
    "Loading, loaded and failure states use a bounded phase crossfade",
    SCREEN.count(".transition(.opacity)") >= 3
    and "Animation.easeInOut(duration: 0.18)" in SCREEN
    and "value: visiblePhaseIdentity" in SCREEN,
)
check(
    "Entrance waits for both loaded data and host presentation completion",
    "store.phase == .loaded &&" in SCREEN
    and "store.hostTransitionDidComplete" in SCREEN
    and ".task(id: entranceReady)" in SCREEN
    and "await Task.yield()" in SCREEN
    and "@Environment(\\.scenePhase) private var scenePhase" in SCREEN
    and "scenePhase == .active" in SCREEN,
)
check(
    "A single entrance state replaces the four independent spring flags",
    "@State private var hasEntered = false" in SCREEN
    and all(token not in SCREEN for token in (
        "heroResolved", "identityResolved", "cardsResolved", "actionResolved"
    )),
)
check(
    "Entrance timing is short, ease-out and lightly staggered",
    ".easeOut(duration: 0.28)" in SCREEN
    and "entrance(delay: 0.04)" in SCREEN
    and "entrance(delay: 0.08)" in SCREEN
    and ".spring(response: 0.44" not in SCREEN
    and ".spring(response: 0.50" not in SCREEN,
)
check(
    "Hidden scroll, chrome and purchase actions cannot receive taps",
    SCREEN.count(".allowsHitTesting(hasEntered)") >= 3,
)
check(
    "Reduce Motion removes phase and entrance interpolation",
    SCREEN.count("reduceMotion ? nil : PPAccessoryViewerMotion") >= 5,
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

failed = [name for name, passed in checks if not passed]
for name, passed in checks:
    print(("PASS " if passed else "FAIL ") + name)
print(f"\n{len(checks) - len(failed)}/{len(checks)} checks passed")
if failed:
    raise SystemExit(1)
