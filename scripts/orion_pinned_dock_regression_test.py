"""Source-contract regression, not a rendered geometry or accessibility test."""
from pathlib import Path
import re
import subprocess

root = Path(__file__).resolve().parents[1]
base = root / "Pure Pets/MainApp/ModrenAppVC/SwiftUIRoot"
deck = (base / "Views/ PPCommandDeckTabBar.swift").read_text()
overlay = (base / "Views/PPRootBottomOverlayView.swift").read_text()
store = (base / "Coordinator/PPRootStore.swift").read_text()
checks = []

def check(name, value):
    assert value, name
    checks.append(name)
    print("PASS", name)

for name in ("hostHorizontalInset", "hostTopInset", "hostBottomInset"):
    check(name + " has no floating margin", re.search(rf"{name}: CGFloat = 0\b", deck))
check("Opaque background reaches container bottom and sides",
      ".ignoresSafeArea(.container, edges: [.horizontal, .bottom])" in deck)
check("No enclosing shadow or rounded shell",
      "deckShadowColor" not in deck and "deckShape" not in deck and ".shadow(" not in deck)
check("Row has accessible touch geometry", "minimumTouchWidth: CGFloat = 44" in deck and "deckHeight: CGFloat = 64" in deck)
check("Wide-screen row has bounded width without narrowing dock surface", "maximumRowWidth: CGFloat = 600" in deck)
check("Only selected destination owns rail", ".opacity(isSelected ? 1 : 0)" in deck and "activeRailHeight: CGFloat = 3" in deck)
check("Create remains a separate action", "onCreate()" in deck and "store.selectTab(.create)" in overlay)
check("All four destination bindings preserved", all(f"tab: .{tab}," in deck for tab in ["home", "myAds", "chats", "menu"]))
check("Badge and accessibility selection preserved", "PPCommandDeckUnreadBadge" in deck and ".accessibilityAddTraits(isSelected ? .isSelected : [])" in deck)
check("Reduce Motion and large-content accessibility", "reduceMotion ? nil : .easeOut" in deck and ".accessibilityShowsLargeContentViewer" in deck)
check("Arabic/English layout direction retained", 'store.languageCode == "ar" ? .rightToLeft : .leftToRight' in overlay)
dock = overlay.split("PPRootCommandDeck(store: store)", 1)[1].split("// The floating cart", 1)[0]
check("Dock has no external inset", ".padding(" not in dock)
check("Physical safe area measured once", "geo.size.height + (store.shouldShowDock ? proxy.safeAreaInsets.bottom : 0)" in overlay and "max(bottomOverlayHeight, fallbackClearance)" in store)
check("Measured fallback includes safe area", "minimumBottomContentClearance + activeSafeAreaBottom" in store)
check("Cart clearance unchanged", "let baseBarHeight: CGFloat = 56.0" in store and "baseBarHeight + 12.0" in store)
# Compare actual state/navigation owners with tracked baseline; scope excludes unrelated dirty work.
relative = (base / "Coordinator/PPRootStore.swift").relative_to(root)
previous = subprocess.check_output(["git", "show", f"HEAD:{relative.as_posix()}"], cwd=root, text=True)
check("Navigation, authentication, cart, haptics and recovery behavior unchanged",
      store.split("// MARK: - State Mutations & Actions", 1)[1] == previous.split("// MARK: - State Mutations & Actions", 1)[1])
print(f"{len(checks)}/{len(checks)} source checks passed")
