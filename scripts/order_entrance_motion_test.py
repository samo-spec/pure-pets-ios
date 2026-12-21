from pathlib import Path

root = Path(__file__).resolve().parents[1]
source = (root / "Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderDetailsMissionControlViews.swift").read_text()

def section(start, end):
    return source.split(start, 1)[1].split(end, 1)[0]

layout = section("private func orderContainers(", "private var sheetShadow:")
compact = layout.split("} else {", 1)[1]
overview, sheet = compact.split("VStack(spacing: 0)", 1)
assert "orderConnectivityNotice" not in overview
assert sheet.index("primaryOrderButton") < sheet.index("orderConnectivityNotice")
assert layout.count("orderConnectivityNotice") == 3  # Two uses and the declaration

neighbourhood = section("private struct PPOrderNeighbourhood:", "struct PPOrderMissionGlassCard:")
assert "!state.isOffline && stop != .unavailable" in neighbourhood
assert "applicationActive" in neighbourhood
assert "scenePhase == .active" not in neighbourhood
assert "UIApplication.shared.applicationState == .active" in neighbourhood
assert "UIApplication.didBecomeActiveNotification" in neighbourhood
assert "UIApplication.willResignActiveNotification" in neighbourhood
assert "!reduceMotion" in neighbourhood and "!voiceOverEnabled" in neighbourhood
assert "!switchControlEnabled" in neighbourhood
assert ".onScrollVisibilityChange" in neighbourhood and ".onDisappear" in neighbourhood
assert "PPOrderStatusPulse(color: markerFill)" in neighbourhood
assert "TimelineView(.animation" in neighbourhood
assert ".accessibilityHidden(true)" in neighbourhood
assert ".animation(movement, value: state.statusRevision)" in neighbourhood

# LUMA 1.0.0 Order Details entrance choreography contracts
screen = section("struct PPOrderDetailsMissionControlScreen: View {", "private struct PPOrderNeighbourhood:")
assert "private var entranceRevealed = false" in screen
assert "private var revealedOrderID: String?" in screen
assert "private var isEntranceVisible: Bool" in screen
assert "reduceMotion || voiceOverEnabled || switchControlEnabled || entranceSettledWithoutMotion" in screen
assert "UIApplication.shared.applicationState == .active" in screen
assert "UIApplication.willResignActiveNotification" in screen
assert "settleEntranceIfInFlight()" in screen
assert "settleEntranceImmediately()" in screen
assert "cancelEntranceTask()" in screen
assert ".ppOrderDetailsScrollActivity" in screen
assert "value: isEntranceVisible" in screen
assert "isEntered: isEntranceVisible" in screen
assert "animatesEntrance: !entranceMotionSuppressed" in screen
assert "value: isEntered" in neighbourhood
assert "-sign * 14" in neighbourhood
assert "scaleEffect(isEntered ? 1 : 0.86" in neighbourhood
assert "statusPulseAllowed && isEntered" in neighbourhood
print("PASS: order entrance layout, LUMA choreography, and status pulse source contracts")
