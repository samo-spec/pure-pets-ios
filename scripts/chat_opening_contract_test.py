"""Source contracts for chat opening. No Firebase requests or device actions."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1] / "Pure Pets"
MAIN = ROOT / "MainApp"
CHAT = MAIN / "NewChats"
MANAGER = (CHAT / "ChManager.m").read_text()
OPENING = (CHAT / "SwiftUI/MessagingScreenVC.swift").read_text().split("struct MessagingScreenVC:", 1)[0]
HOST = (CHAT / "SwiftUI/PPMessagingScreen.swift").read_text()
ORDERS = MAIN / "PAYMENTS/CartAndOrdersFiles"


class ChatOpeningContracts(unittest.TestCase):
    def test_launch_sites_use_the_shared_pending_screen(self):
        for path in (
            "ModrenAppVC/PPHomeViewController.m",
            "ModrenAppVC/PPDataView/PPMarketplaceDataViewBridge.m",
            "Accessories/AccessFiles/PPAccessoryViewerLegacyBridge.m",
            "AdsViewer Files/SwiftUI/PPPetAdViewerLegacyBridge.m",
            "PAYMENTS/CartAndOrdersFiles/PPOrderDetailsMissionControlBridge.m",
        ):
            with self.subTest(path=path):
                source = (MAIN / path).read_text()
                self.assertIn("openChatFromController:", source)
                self.assertNotIn("createOrGetChatThreadWithUser:", source)
        community = (MAIN / "AdoptPet/PPCommunityScreens.swift").read_text().split(
            "final class PPCommunityChatCoordinator", 1
        )[1].split("\n}", 1)[0]
        self.assertIn("ChManager.shared().openChat(", community)
        self.assertIn("contextType: contextType, contextID: contextID", community)
        self.assertNotIn("getOtherUserModelFromFirestore", community)

    def test_support_routes_through_verified_official_thread(self):
        self.assertNotIn('documentWithPath:@"supportChat"', MANAGER)
        for invariant in (
            "user:PPCanonicalSupportUser()", "canonicalSupportThreadIDForCustomerID:",
            "PPSupportThreadDataCanAcceptCustomerMessage(threadData",
            "thread.launchAttachedOrderID = orderID", "thread.launchSupportTopic = supportTopic",
            "thread.startsSupportInquiry = YES", "thread.launchAdoptionApplicationID = safeContextID",
            'isSupportRecipient ? @"supportChatCommand" : @"chatMessageCommand"',
        ):
            self.assertIn(invariant, MANAGER)

    def test_session_and_membership_before_handoff(self):
        create = MANAGER.split("BOOL invalidSupportID =", 1)[1].split(
            "getListenerFromObserveChatThreadsForUserID:", 1
        )[0]
        self.assertIn("sessionChanged", create)
        for participant in ("currentUserID", "user.ID"):
            self.assertIn('PPSupportArrayContainsString(threadData[@"members"], ' + participant, create)
        self.assertLess(create.index("!validPeerThread"), create.index("completion(thread, nil)"))
        self.assertNotIn("startListeningForThreadMessages:", create)
        self.assertNotIn("forceReloadThreads", create)

    def test_pending_is_cancellable_and_cannot_send(self):
        self.assertLess(OPENING.index("presenter.present(nav"), OPENING.index("screen.start()"))
        self.assertNotIn("sendMessage", OPENING)
        for marker in ("byWindow.object(forKey: window) == nil", "generation == token",
                       "Auth.auth().currentUser?.uid == accountID", "validation?() != false",
                       "timeout?.cancel()", "pp.chat.open.cancel", "pp.chat.open.retry",
                       "nav.setViewControllers([chat], animated: false)", "chat.didOpenConversation"):
            self.assertIn(marker, OPENING)
        self.assertIn("[weakOpening isCurrent:token]", MANAGER)
        self.assertIn("[screen isCurrent:token]", MANAGER)
        self.assertEqual(MANAGER.count("if (current && !current()) return;"), 2)

    def test_order_inquiry_survives_cancellation(self):
        store = (ORDERS / "PPOrderDetailsMissionControlStore.swift").read_text()
        self.assertLess(store.index("initialInquiry.utf16.count <= 4000"), store.index("pendingSupportChatID = draft.id"))
        self.assertIn("self.pendingSupportChatID == draft.id", store)
        self.assertIn("guard !presented, self.state.isAuthorized", store)
        self.assertIn("self.activeSheet = .supportConversationComposer(draft)", store)
        self.assertIn("self.state.orderID == draft.orderID", store)

    def test_no_picker_double_dismiss_or_fixed_delay(self):
        for source in ((CHAT / "UserChatsViewController.m").read_text(),
                       (ROOT / "BirdsCards/MainControllerFiles/MainController.m").read_text()):
            self.assertIn("picker.onDismiss =", source)
        inbox = (CHAT / "UserChatsViewController.m").read_text()
        self.assertNotIn("createOrGetChatThreadWithUser:", inbox)
        self.assertIn("pp_openChatThread:thread", inbox)
        self.assertIn("menu.transitionCoordinator", OPENING)

    def test_history_does_not_wait_for_sticker_urls(self):
        self.assertLess(HOST.index("self.screenState.apply("), HOST.index("self.resolveStickerDownloadURLs(paths:"))
        self.assertIn("resolvingStickerPaths.insert(path).inserted", HOST)
        self.assertIn("self.stickerScope == scope", HOST)
        self.assertIn('row.kind == "sticker", !row.isDeleted, row.fileURLString.isEmpty', HOST)
        self.assertIn("self.screenState.applyStickerURLs(self.stickerURLs)", HOST)

    def test_opening_is_localized_and_accessible(self):
        self.assertIn(".accessibilityAction(.escape", OPENING)
        self.assertIn(".rightToLeft", OPENING)
        self.assertIn("UIAccessibility.isReduceMotionEnabled", OPENING)
        for locale in ("ar", "en"):
            table = (ROOT / (locale + ".lproj") / "Localizable.strings").read_text()
            for key in ("chat.cancel", "support_hub_opening", "chat_start_failed_title", "Retry",
                        "offline_action_message", "connection_timeout_message", "chat_message_too_long"):
                self.assertIn('"' + key + '" =', table)


if __name__ == "__main__":
    unittest.main()
