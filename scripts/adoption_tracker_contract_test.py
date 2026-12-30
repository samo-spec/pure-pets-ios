"""Cross-file source invariants; native and live flows need separate verification."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "Pure Pets"
ADOPTION = APP / "MainApp" / "AdoptPet"
MENU = APP / "MainApp" / "UserFiles"
SERVICE = (ADOPTION / "PPCommunityService.swift").read_text()
INBOX = (ADOPTION / "PPAdoptionApplications.swift").read_text()
CASES = (ADOPTION / "PPCommunityScreens.swift").read_text()
DETAIL = (ADOPTION / "AdoptPetSwiftUIStore.swift").read_text()


class AdoptionTrackerContracts(unittest.TestCase):
    def test_real_routes(self):
        discovery = (ADOPTION / "AdoptPetListScreen.swift").read_text()
        account = (MENU / "PPUserMenuScreen.swift").read_text()
        self.assertEqual(discovery.count("AdoptApplicationsLink {"), 2)
        self.assertIn("row(.adoptionApplications,", account)
        self.assertIn("onAction(.adoptionApplications)", account)
        self.assertIn("PPAdoptionApplicationsController openFrom:self", (MENU / "PPUserMenuViewController.m").read_text())
        self.assertIn("PPAdoptionApplications.swift in Sources", (ROOT / "Pure Pets.xcodeproj/project.pbxproj").read_text())
        self.assertIn("CommunityActivityScreen(messagingEnabled:", CASES)

    def test_private_ownership_and_pages(self):
        for token in ('"my_adoption_applications"', 'payload["cursorId"] = cursor', 'response["listingId"] as? String == listingID',
                      'viewer == Self.customerUID', 'rows.count <= 1', 'next != cursor || time != cursorTime', 'payload["cursorTime"] = cursorTime', 'result["nextCursorTime"]'):
            self.assertIn(token, SERVICE)
        for token in (r'key == "\(listing)_\(viewer)"', 'seen.insert(next +', 'PPCommunityService.adoptionAccessLost(failure)', 'cursorTime = result.nextTime', 'indices[item.id]',
                      'generation == token', 'prior.listingID', 'Auth.auth().removeStateDidChangeListener',
                      'routeRecipient": store.viewer', 'PPUserManagerDidSignOutNotification'):
            self.assertIn(token, INBOX)
        self.assertNotIn('Firestore.firestore()', INBOX)
        self.assertIn('Unsupported Community read action', SERVICE)
        self.assertIn(r'id == "\(listing)_\(viewer)"', SERVICE)
        self.assertIn('limited: true', SERVICE)

    def test_first_submission_and_existing_application(self):
        flow = CASES.split("final class PPAdoptionApplicationStore:", 1)[1].split("struct PPAdoptionApplicationScreen:", 1)[0]
        self.assertLess(flow.index("service.myApplication("), flow.index("service.publicAdoptionListing("))
        self.assertIn('result["applicationId"] as? String == id', flow)
        self.assertNotIn("isDuplicateApplicationError", flow)
        self.assertIn("PPAdoptionApplicationsController(viewer: viewer, applicationID: id)", CASES)
        self.assertIn("entry.viewer == PPCommunityService.customerUID", DETAIL)
        self.assertIn("currentApplicationID != nil", DETAIL)

    def test_followup_and_chat_are_distinct(self):
        for token in ('"adopt_inbox_send"', '"adopt_inbox_questions_note"', "managedButton(.respondToQuestions)",
                      "case .respondToQuestions:", 'store.item["chatAvailable"]', 'status != "unavailable"',
                      'expectedOrganizationID: messageLink?.organizationID', "expectedThreadID:"):
            self.assertIn(token, CASES)
        self.assertIn('"hasUnreadMessages"', INBOX)
        self.assertIn('managedButton(.confirmReceipt)', CASES)

    def test_bilingual_tracker(self):
        source = INBOX + CASES + DETAIL + (ADOPTION / "AdoptPetDetailsScreen.swift").read_text()
        keys = set(re.findall(r'"(adopt_inbox_[a-z_]+)"', source))
        keys.update("adopt_inbox_" + key for key in ("attention", "active", "drafts", "history"))
        for lang in ("ar", "en"):
            catalog = (APP / f"{lang}.lproj" / "Localizable.strings").read_text()
            for key in keys:
                self.assertEqual(catalog.count(f'"{key}" ='), 1, key)
            self.assertIn("%@", re.search(r'"adopt_inbox_updated" = "([^"]+)"', catalog).group(1))


if __name__ == "__main__":
    unittest.main()
