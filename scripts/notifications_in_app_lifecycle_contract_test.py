#!/usr/bin/env python3
"""Source contract for consumer notification lifecycle, routing and presentation."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PURE = ROOT / "Pure Pets"
APP = (PURE / "AppDelegate.m").read_text()
SCENE = (PURE / "SceneDelegate.m").read_text()
PRESENTER = (PURE / "MainApp/NewChats/helpers/SubHelpers/PPInAppChatNotificationPresenter.m").read_text()
PRESENTER_H = (PURE / "MainApp/NewChats/helpers/SubHelpers/PPInAppChatNotificationPresenter.h").read_text()
INBOX = (PURE / "MainApp/ModrenAppVC/Helpers/NotificationsHub/PPNotificationsInboxStore.swift").read_text()
MODELS = (PURE / "MainApp/ModrenAppVC/Helpers/NotificationsHub/PPNotificationsHubModels.swift").read_text()
INBOX_VIEW = (PURE / "MainApp/ModrenAppVC/Helpers/NotificationsHub/PPNotificationsInboxView.swift").read_text()
HUB = (PURE / "MainApp/ModrenAppVC/Helpers/NotificationsHub/PPNotificationsHubViewController.swift").read_text()
UI_TESTS = (ROOT / "Pure PetsUITests/Pure_PetsUITests.m").read_text()
AR = (PURE / "ar.lproj/Localizable.strings").read_text()
EN = (PURE / "en.lproj/Localizable.strings").read_text()

checks = {
    "foreground non-chat push uses custom presenter": "presentSystemNotificationWithTitle" in APP and "didPresentInApp" in APP,
    "UI test fixture runs from the active scene lifecycle": '"-pp-notification-banner-ui-test"' in SCENE and "presentSystemNotificationWithTitle" in SCENE,
    "foreground app suppresses native banner/list/alert presentation": all(option not in APP for option in (
        "UNNotificationPresentationOptionBanner",
        "UNNotificationPresentationOptionList",
        "UNNotificationPresentationOptionAlert",
    )),
    "custom foreground preserves sound and badge": "UNNotificationPresentationOptionSound" in APP and "UNNotificationPresentationOptionBadge" in APP,
    "chat keeps specialized banner and late custom in-app fallback": (
        "isShowingChatNotificationForThreadID" in APP
        and "customChatBannerVisible" in APP
        and APP.count("presentSystemNotificationWithTitle:notification.request.content.title") == 2
        and "Foreground chat overlay unavailable; native banner suppressed" in APP
    ),
    "background and terminated remain OS-owned": "didReceiveNotificationResponse" in APP and "connectionOptions.notificationResponse" in SCENE,
    "custom banner tap uses the existing route owner": "PPInAppNotificationTapped" in APP and "pp_forwardNotificationTapToActiveScene:userInfo" in APP,
    "custom tap refreshes durable inbox": "PPRemoteNotificationTapped" in APP and "PPRemoteNotificationTapped" in INBOX,
    "one overlay window serves chat and system notifications": "configureWithSystemNotificationTitle" in PRESENTER and "PPChatNoticePassthroughWindow" in PRESENTER,
    "system notification deduplication is bounded": "recentSystemNotificationIDs" in PRESENTER and "count > 64" in PRESENTER,
    "foreground overlay dismisses on app deactivation": "pp_applicationWillResignActive" in PRESENTER and "UIApplicationWillResignActiveNotification" in PRESENTER,
    "foreground presenter avoids synchronous main-thread blocking": "dispatch_sync(dispatch_get_main_queue()" not in PRESENTER,
    "banner exposes separate accessible open and dismiss controls": "pp.notification.foregroundBanner" in PRESENTER and "pp.notification.foregroundBanner.dismiss" in PRESENTER and "dismissButton.accessibilityLabel" in PRESENTER and "openButton.accessibilityLabel" in PRESENTER,
    "banner supports RTL and semantic layout": "Language.semanticAttributeForCurrentLanguage" in PRESENTER and "isRTL" in PRESENTER,
    "inbox remains server-backed and bounded": '.collection("UsersCol").document(uid).collection("inbox")' in INBOX and '.limit(to: 50)' in INBOX,
    "read receipt uses existing callable contract": 'httpsCallable("userNotificationInboxReadAck")' in INBOX and 'HTTPSCallableWithName:@"userNotificationInboxReadAck"' in SCENE,
    "tap read receipt validates authenticated session": '[FIRAuth auth].currentUser.uid.length > 0' in SCENE,
    "inbox timeline groups by local calendar date": "isDateInToday" in INBOX_VIEW and "isDateInYesterday" in INBOX_VIEW,
    "inbox retains refresh and state handling": ".refreshable" in INBOX_VIEW and "PPNotificationsInboxStateView" in INBOX_VIEW,
    "inbox respects reduced motion": "accessibilityReduceMotion" in INBOX_VIEW,
    "inbox exposes route-aware accessibility hints": "accessibilityHint(store.accessibilityHint(for: item))" in INBOX_VIEW and "func accessibilityHint(for item:" in INBOX,
    "chat route recognizes all existing conversation identifier aliases": all(f'"{key}"' in MODELS for key in ["conversationId", "conversationID", "threadID", "threadId", "chatId", "chatID"]),
    "nested data payload is normalized for the existing chat router": 'safeDictionary(payload["data"])' in MODELS and "chatRoutingPayload(from: item.payload)" in INBOX,
    "chat handoff preserves the exact resolved conversation identifier": 'normalized["conversationId"] = resolvedThreadID' in MODELS,
    "missing chat identifier safely opens the existing chats tab": "case .chats:" in INBOX and "hub.pp_showChats()" in INBOX and "@objc func pp_showChats()" in HUB,
    "order and community destinations use existing navigation owners": "PPOrderDetailsRouter.controller(with: order)" in INBOX and "PPCommunityViewController()" in INBOX and "ChNotificationRouter.shared().handleChatNotification" in INBOX,
    "fulfillment event aliases resolve to existing localized copy": "orderFulfillmentTitleKey(type: type, status: status)" in MODELS and "orderFulfillmentBodyKey(type: type, status: status)" in MODELS,
    "generic chat messages are localized rather than duplicated raw copy": "notifications_inbox_chat_new_message_title" in MODELS and "notifications_inbox_chat_new_message_body" in MODELS,
    "generic chat copy cannot override an explicit order or community destination": "if !orderID(from: payload).isEmpty" in MODELS and "hasCommunityType" in MODELS,
    "mixed-script order references are bidi-isolated": "static func bidiIsolate" in MODELS and "bidiIsolate(orderReference)" in INBOX,
    "hub action uses shared accessible target token": "PPHubMetrics.touchTargetMin" in HUB,
    "foreground banner has device UI test and animation signpost metrics": "testForegroundNotificationBannerPresentationAndDismissal" in UI_TESTS and "NotificationBannerEntrance" in UI_TESTS and "NotificationBannerDismissal" in UI_TESTS and "os_signpost_interval_begin" in PRESENTER,
}

for label, passed in checks.items():
    print(("PASS " if passed else "FAIL ") + label)
assert all(checks.values()), "Notification lifecycle contract regression"

for key in [
    "notifications_inbox_section_today",
    "notifications_inbox_section_yesterday",
    "notifications_inbox_section_earlier",
    "notifications_inbox_unread_count_format",
    "notifications_in_app_fallback_title",
    "notifications_in_app_fallback_body",
    "notifications_in_app_open_hint",
    "notifications_in_app_dismiss",
    "notifications_inbox_chat_new_message_title",
    "notifications_inbox_chat_new_message_body",
    "notifications_inbox_chat_fallback_message",
    "notifications_inbox_destination_unavailable",
    "notifications_inbox_open_chats_hint",
    "notifications_inbox_open_community_hint",
]:
    assert AR.count(f'"{key}" =') == 1, f"Arabic localization missing/duplicated: {key}"
    assert EN.count(f'"{key}" =') == 1, f"English localization missing/duplicated: {key}"
print(f"PASS {len(checks)}/{len(checks)} lifecycle and presentation contracts")
print("PASS Arabic/English notification strings")
