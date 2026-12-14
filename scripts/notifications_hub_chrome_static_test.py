"""Source-level guard for the communication hub chrome (not runtime UI proof)."""
from pathlib import Path

root = Path(__file__).resolve().parents[1]
hub_dir = root / "Pure Pets/MainApp/ModrenAppVC/Helpers/NotificationsHub"
hub = (hub_dir / "PPNotificationsHubViewController.swift").read_text()
tabs = (hub_dir / "PPHubTopTabsView.swift").read_text()

assert "private var communicationHeader" in hub, "new header missing"
assert "LinearGradient" not in tabs and ".shadow(" not in tabs, "decorative chrome returned"
assert "dynamicTypeSize.isAccessibilitySize" in tabs and "VStack" in tabs
assert "Text(item.title)" in tabs and "hidesTitles" not in tabs
assert "PPHubMetrics.touchTargetMin" in tabs and "PPHubMetrics.touchTargetMin" in hub
assert ".isSelected" in tabs and "onSelect(item.id)" in tabs
assert "model.performPrimaryAction()" in hub and "model.select(tab)" in hub
assert "chatsController.startNewChat()" in hub
assert "remindersController.pp_addReminder()" in hub
assert "inboxStore.reloadNotifications()" in hub
assert "PPHubChildControllerView(controller: model.chatsController)" in hub
assert "PPHubChildControllerView(controller: model.remindersController)" in hub
assert ".environment(\\.layoutDirection, layoutDirection)" in hub
assert "accessibilityReduceMotion" in hub and "accessibilityReduceMotion" in tabs
assert "UIAccessibility.isReduceMotionEnabled" in hub
assert "matchedGeometryEffect" in tabs and "notificationsHub.selectedTab" in tabs
assert "spring(response: 0.34, dampingFraction: 0.90)" in hub
assert '.accessibilityHint(PPHubText("empty_retry_button"))' not in hub
print("PASS: notification hub chrome source contract")
