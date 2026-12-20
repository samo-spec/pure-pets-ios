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
assert "scenePhase == .active" in neighbourhood
assert "!reduceMotion" in neighbourhood and "!voiceOverEnabled" in neighbourhood
assert "!switchControlEnabled" in neighbourhood
assert ".onScrollVisibilityChange" in neighbourhood and ".onDisappear" in neighbourhood
assert "PPOrderStatusPulse(color: accent)" in neighbourhood
assert "TimelineView(.animation" in neighbourhood
assert ".accessibilityHidden(true)" in neighbourhood
assert ".animation(movement, value: state.statusRevision)" in neighbourhood
print("PASS: order entrance layout and status pulse source contracts")
