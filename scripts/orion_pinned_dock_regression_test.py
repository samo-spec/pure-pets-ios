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

check("Floating side inset is 16pt", "floatingHorizontalInset: CGFloat = 16" in deck and
      "hostHorizontalInset: CGFloat =\n        PPCommandDeckMetrics.floatingHorizontalInset" in deck)
check("Floating vertical breathing room is 8pt on both sides",
      "floatingVerticalInset: CGFloat = 8" in deck and
      "hostTopInset: CGFloat =\n        PPCommandDeckMetrics.floatingVerticalInset" in deck and
      "hostBottomInset: CGFloat =\n        PPCommandDeckMetrics.floatingVerticalInset" in deck)
check("Dock uses a rounded elevated surface and shadow",
      "RoundedRectangle(" in deck and "floatingCornerRadius: CGFloat = 23" in deck and
      ".shadow(" in deck and "pp.commandDeck.floating" in deck)
check("Dock no longer paints an edge-to-edge background",
      ".ignoresSafeArea(.container, edges: .horizontal)" not in deck and
      ".ignoresSafeArea(.container, edges: [.horizontal, .bottom])" not in deck)
check("Row has accessible touch geometry", "minimumTouchWidth: CGFloat = 44" in deck and "deckHeight: CGFloat = 64" in deck)
check("Measured row clearance includes floating vertical margins", "minimumBottomContentClearance: CGFloat =\n        PPCommandDeckMetrics.minimumBottomContentClearance" in deck and "deckHeight + (floatingVerticalInset * 2)" in deck)
check("Wide-screen floating surface is centered and capped at 600pt", "maximumRowWidth: CGFloat = 600" in deck and "hostMaximumWidth" in deck and ".frame(maxWidth: .infinity, alignment: .center)" in overlay)
check("One active destination owns the traveling rail", "if isSelected {" in deck and
      'id: "pp.commandDeck.activeRail"' in deck and "@Namespace" in deck and
      "activeRailHeight: CGFloat = 3" in deck)
check("Create is a distinct circular brand command", "createButtonSize: CGFloat = 38" in deck and
      ".background(Circle().fill(theme.createTint))" in deck and ".accessibilityIdentifier(\"pp.commandDeck.create\")" in deck)
check("Menu carries the live profile identity", "PPRootAvatarView(sessionState: sessionState, isSelected: isSelected)" in deck and
      "Color.ppAccentText" in (base / "Views/PPRootAvatarView.swift").read_text())
check("Menu large-content symbol matches the profile destination", "person.crop.circle" in deck and "person.crop.circle.fill" in deck)
check("Selection motion is spring-driven and respects Reduce Motion", ".interpolatingSpring(mass: 1.0, stiffness: 386, damping: 36)" in deck and
      ".symbolEffect(.bounce, value: isSelected)" in deck and "if reduceMotion" in deck)
check("Create remains a separate action", "onCreate()" in deck and "store.selectTab(.create)" in overlay)
check("All four destination bindings preserved", all(f"tab: .{tab}," in deck for tab in ["home", "myAds", "chats", "menu"]))
check("Badge and accessibility selection preserved", "PPCommandDeckUnreadBadge" in deck and ".accessibilityAddTraits(isSelected ? .isSelected : [])" in deck)
check("Reduce Motion and large-content accessibility", "reduceMotion ? nil : .easeOut" in deck and ".accessibilityShowsLargeContentViewer" in deck)
check("Arabic/English layout direction retained", 'store.languageCode == "ar" ? .rightToLeft : .leftToRight' in overlay)
dock = overlay.split("PPRootCommandDeck(store: store)", 1)[1].split("// The floating cart", 1)[0]
check("Floating dock is inset and centered within a 600pt max width",
      ".padding(.horizontal, PPCommandDeckTabBar.hostHorizontalInset)" in dock and
      ".padding(.top, PPCommandDeckTabBar.hostTopInset)" in dock and
      ".padding(.bottom, PPCommandDeckTabBar.hostBottomInset)" in dock and
      dock.count(".frame(maxWidth: PPCommandDeckTabBar.hostMaximumWidth)") == 1 and
      ".frame(maxWidth: .infinity, alignment: .center)" in dock)
check("Empty bottom spacer matches live safe area", "let dockBottomSpacing = store.shouldShowDock ? max(0, proxy.safeAreaInsets.bottom) : 0" in overlay and ".frame(height: dockBottomSpacing)" in dock and ".allowsHitTesting(false)" in dock and ".accessibilityHidden(true)" in dock)
check("Physical safe area measured once", "value: geo.size.height" in overlay and "height: proxy.size.height + dockBottomSpacing" in overlay and "geo.size.height +" not in overlay and "max(bottomOverlayHeight, fallbackClearance)" in store)
check("Measured fallback includes safe area", "minimumBottomContentClearance + activeSafeAreaBottom" in store)
check("Cart clearance unchanged", "let baseBarHeight: CGFloat = 56.0" in store and "baseBarHeight + 12.0" in store)
# Compare actual state/navigation owners with tracked baseline; scope excludes unrelated dirty work.
relative = (base / "Coordinator/PPRootStore.swift").relative_to(root)
previous = subprocess.check_output(["git", "show", f"HEAD:{relative.as_posix()}"], cwd=root, text=True)
check("Navigation, authentication, cart, haptics and recovery behavior unchanged",
      store.split("// MARK: - State Mutations & Actions", 1)[1] == previous.split("// MARK: - State Mutations & Actions", 1)[1])
print(f"{len(checks)}/{len(checks)} source checks passed")
