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
check("Dock keeps an 8pt top inset and adds 16pt bottom breathing room",
      "floatingTopInset: CGFloat = 8" in deck and
      "floatingBottomBreathingInset: CGFloat = 16" in deck and
      "hostTopInset: CGFloat =\n        PPCommandDeckMetrics.floatingTopInset" in deck and
      "hostBottomInset: CGFloat =\n        PPCommandDeckMetrics.floatingBottomBreathingInset" in deck)
check("Dock uses a rounded elevated surface and shadow",
      "RoundedRectangle(" in deck and "floatingCornerRadius: CGFloat = 23" in deck and
      ".shadow(" in deck and "pp.commandDeck.floating" in deck)
check("Dock no longer paints an edge-to-edge background",
      ".ignoresSafeArea(.container, edges: .horizontal)" not in deck and
      ".ignoresSafeArea(.container, edges: [.horizontal, .bottom])" not in deck)
check("Row has accessible touch geometry", "minimumTouchWidth: CGFloat = 44" in deck and "deckHeight: CGFloat = 64" in deck)
check("Measured row clearance includes asymmetric top and bottom margins", "minimumBottomContentClearance: CGFloat =\n        PPCommandDeckMetrics.minimumBottomContentClearance" in deck and "deckHeight + floatingTopInset + floatingBottomBreathingInset" in deck)
check("Wide-screen floating surface is centered and capped at 600pt", "maximumRowWidth: CGFloat = 600" in deck and "hostMaximumWidth" in deck and ".frame(maxWidth: .infinity, alignment: .center)" in overlay)
check("One active destination owns the traveling rail", "if isSelected {" in deck and
      'id: "pp.commandDeck.activeRail"' in deck and "@Namespace" in deck and
      "activeRailHeight: CGFloat = 3" in deck)
check("Create is a distinct circular brand command", "createButtonSize: CGFloat = 38" in deck and
      ".background(Circle().fill(theme.createTint))" in deck and ".accessibilityIdentifier(\"pp.commandDeck.create\")" in deck)
check("Menu carries the live profile identity", "PPRootAvatarView(sessionState: sessionState, isSelected: isSelected)" in deck and
      "Color.ppAccentText" in (base / "Views/PPRootAvatarView.swift").read_text())
check("Menu large-content symbol matches the profile destination", "person.crop.circle" in deck and "person.crop.circle.fill" in deck)
check("AX5 expands the same five-action rail and preserves visible labels",
      "accessibilityDeckHeight: CGFloat = 120" in deck and
      "usesExpandedLayout(for size: DynamicTypeSize)" in deck and
      "size >= .xxxLarge" in deck and "Text(tab.title)" in deck and
      ".lineLimit(2)" in deck and "relativeTo: .caption2" in deck)
check("Create retains a visible localized label in the expanded rail",
      "if usesExpandedAccessibilityLayout" in deck and
      'Text(Language.get("Add", alter: "Add") ?? "Add")' in deck and
      'accessibilityIdentifier("pp.commandDeck.create")' in deck)
check("AX5 uses a taller measured surface without changing navigation topology",
      ".frame(minHeight: activeDeckHeight)" in deck and
      "destinationTile(.home)" in deck and "destinationTile(.myAds)" in deck and
      "destinationTile(.chats)" in deck and "destinationTile(.menu)" in deck and
      "height: geo.size.height" in overlay)
check("Selection motion is fast, damped and retargetable",
      "response: 0.18, dampingFraction: 0.98" in deck and
      "selectionSpring" in deck and 'id: "pp.commandDeck.activeRail"' in deck)
check("Selected symbols replace without decorative bounce",
      ".symbolEffect(.replace)" in deck and ".symbolEffect(.bounce" not in deck)
check("Reduce Motion keeps equivalent opacity transitions and removes press scaling",
      "reduceMotion ? .opacity : .symbolEffect(.replace)" in deck and
      "configuration.isPressed && !reduceMotion" in deck and
      "PPCommandDeckMotion.dockTransition" in overlay)
check("Dock entrance uses restrained distance and centralized motion tokens",
      "static let pressFeedback" in deck and "static let unreadCount" in deck and
      ".offset(y: 10).combined(with: .opacity)" in deck)
check("Create remains a separate action", "onCreate()" in deck and "store.selectTab(.create)" in overlay)
check("All four destination bindings preserved", all(f"destinationTile(.{tab})" in deck for tab in ["home", "myAds", "chats", "menu"]))
check("Badge and accessibility selection preserved", "PPCommandDeckUnreadBadge" in deck and ".accessibilityAddTraits(isSelected ? .isSelected : [])" in deck)
check("Reduce Motion and large-content accessibility", "reduceMotion ? nil : PPCommandDeckMotion.pressFeedback" in deck and ".accessibilityShowsLargeContentViewer" in deck)
check("AX5 preview coverage includes Arabic RTL and English LTR", "Command Deck — AX5 Arabic RTL" in deck and "Command Deck — AX5 English LTR" in deck)
check("Arabic/English layout direction retained", 'store.languageCode == "ar" ? .rightToLeft : .leftToRight' in overlay)
dock = overlay.split("PPRootCommandDeck(store: store)", 1)[1].split("if store.shouldShowCartBar {", 1)[0]
check("Floating dock is inset and centered within a 600pt max width",
      ".padding(.horizontal, PPCommandDeckTabBar.hostHorizontalInset)" in dock and
      ".padding(.top, PPCommandDeckTabBar.hostTopInset)" in dock and
      ".padding(.bottom, PPCommandDeckTabBar.hostBottomInset)" in dock and
      dock.count(".frame(maxWidth: PPCommandDeckTabBar.hostMaximumWidth)") == 1 and
      ".frame(maxWidth: .infinity, alignment: .center)" in dock)
check("Empty bottom spacer matches live safe area", "let dockBottomSpacing = store.shouldShowDock ? max(0, proxy.safeAreaInsets.bottom) : 0" in overlay and ".frame(height: dockBottomSpacing)" in dock and ".allowsHitTesting(false)" in dock and ".accessibilityHidden(true)" in dock)
check("Physical safe area measured once", "height: geo.size.height" in overlay and "height: proxy.size.height + dockBottomSpacing" in overlay and "geo.size.height +" not in overlay and "max(measuredCart ? 0 : bottomOverlayHeight, fallbackClearance)" in store)
check("Measured fallback includes safe area", "minimumBottomContentClearance + activeSafeAreaBottom" in store)
# The cart now shares the host, but has a different clearance contract.
cart = (base / "Views/PPCartFloatingBarView.swift").read_text()
cart_host = overlay.split("if store.shouldShowCartBar {", 1)[1].split(".passthroughTouches(true)", 1)[0]
check("Cart surface fills the home indicator area without a second inset",
      ".ignoresSafeArea(.container, edges: [.horizontal, .bottom])" in cart and
      ".padding(.bottom, PPBottomDecisionBarGeometry.bottomBreathingRoom)" in cart and
      ".padding(" not in cart_host and ".reportsBottomOverlayInteractiveFrame()" in cart_host)
check("Cart clearance tracks the active surface and ignores stale measurements",
      "guard isCart == shouldShowCartBar" in store and
      "max(minimum, measuredCart ? bottomOverlayHeight : 0)" in store and
      "isCart: measurement.isCart" in overlay and
      "source?.pp_updateBottomNavigationInsetsIfNeeded()" in store)
check("Cart stays visible and reviews with a single tap",
      "collapseTimer" not in store and "isCollapsed" not in cart and
      "guard shouldShowCartBar" in store and "PPHaptics.softImpact()\n        open()" in store and
      "store.handleCartTapped()" in cart_host)
check("Cart keeps accessible localized summary and responsive layout",
      "ViewThatFits(in: .horizontal)" in cart and "copy.accessibilityValue" in cart and
      "checkout_review_cart_action" in cart and "copy.isRTL" in cart and
      "reduceMotion" in cart and "PPBottomDecisionBarGeometry.controlHeight" in cart)

# Keep the navigation and authentication comparison independent of intentional
# changes to cart ownership, timers and overlay height delivery.
relative = (base / "Coordinator/PPRootStore.swift").relative_to(root)
previous = subprocess.check_output(["git", "show", f"HEAD:{relative.as_posix()}"], cwd=root, text=True)
def unchanged_actions(source):
    actions = ("selectTab", "setDockHidden", "setExternallyHidden", "setUsesLegacyBar",
               "synchronizeSelectedTab", "handleNovaTapped", "handleBlockedContactSupportCall",
               "handleBlockedContactSupportWhatsApp", "handleBlockedSignOut",
               "refreshSurfaceForTopViewController", "setCustomAccentColor")
    return [source.split("public func " + name + "(", 1)[1].split("\n    }", 1)[0]
            for name in actions]
check("Navigation, authentication, haptics and recovery actions unchanged",
      unchanged_actions(store) == unchanged_actions(previous))
print(f"{len(checks)}/{len(checks)} source checks passed")
