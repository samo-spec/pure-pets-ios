"""Source-level guard for the communication hub chrome (not runtime UI proof)."""
from pathlib import Path

root = Path(__file__).resolve().parents[1]
hub_dir = root / "Pure Pets/MainApp/ModrenAppVC/Helpers/NotificationsHub"
hub = (hub_dir / "PPNotificationsHubViewController.swift").read_text()
tabs = (hub_dir / "PPHubTopTabsView.swift").read_text()
chats = (root / "Pure Pets/MainApp/NewChats/UserChatsViewController.m").read_text()

assert "private func communicationHeader(width:" in hub and "boundedHeader(in:" in hub
assert "@Published var selectedTab: PPNotificationsHubTab = .notifications" in hub
assert "LinearGradient" not in tabs and ".shadow(" not in tabs.partition("private func selection(")[0]
assert "@ScaledMetric" in tabs and "if stacked" in tabs and "VStack" in tabs
assert "dynamicTypeSize.isAccessibilitySize" in hub
assert "Text(item.title)" in tabs and "hidesTitles" not in tabs
assert "PPHubMetrics.touchTargetMin" in tabs and "PPHubMetrics.touchTargetMin" in hub
assert ".isSelected" in tabs and "onSelect(item.id)" in tabs
assert "model.performPrimaryAction()" in hub and "model.select(tab)" in hub
assert "case .chats: return nil" in hub and "if let command = model.selectedTab.headerAction" in hub
assert "chatsController.startNewChat()" not in hub and "@selector(startNewChat)" not in chats
assert "empty_chats_button" not in hub + chats and "chat_inbox_compose_hint" not in chats
assert "composeButton" not in chats and "square.and.pencil" not in hub + chats
assert "if (loading || self.threads.count > 0)" in chats and "self.tableView.tableFooterView = nil" in chats
assert '@selector(forceReloadThreads)' in chats and '@selector(pp_signInForInbox)' in chats
assert 'kLang(@"empty_chats_subtitle")' in chats and "[recovery removeFromSuperview]" in chats
assert "[self pp_openMessagingThread:thread]" in chats
assert "remindersController.pp_addReminder()" in hub
assert "inboxStore.reloadNotifications()" in hub
assert "PPHubChildControllerView(controller: model.chatsController)" in hub
assert "PPHubChildControllerView(controller: model.remindersController)" in hub
assert ".environment(\\.layoutDirection, layoutDirection)" in hub
assert "accessibilityReduceMotion" in tabs and "if reduceMotion" in tabs
assert "UIAccessibilityIsReduceMotionEnabled()" in chats
assert "matchedGeometryEffect" in tabs and "notificationsHub.selectedTab" in tabs
assert "reduceMotion ? nil : .easeInOut(duration: PPHubMetrics.selectionDuration)" in tabs
assert '.accessibilityHint(PPHubText("empty_retry_button"))' not in hub
print("PASS: notification hub chrome source contract")
