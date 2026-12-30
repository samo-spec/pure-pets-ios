"""Source contract checks for My Ads. Not native runtime or backend integration tests."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "Pure Pets"
S = (APP / "MainApp/UserFiles/PPMyAdsNextGenView.swift").read_text()
AD = (APP / "MainApp/PetsAdsFiles/PetAdManager.m").read_text()
AD_H = (APP / "MainApp/PetsAdsFiles/PetAdManager.h").read_text()
ADOPT = (APP / "MainApp/AdoptPet/AdoptPetManager.m").read_text()
ADOPT_H = (APP / "MainApp/AdoptPet/AdoptPetManager.h").read_text()
SHARE = (APP / "MainApp/PetsAdsFiles/New Ad/PPAdSharingHelper.m").read_text()

class MyAdsContracts(unittest.TestCase):
    def test_single_pinned_filter_section(self):
        self.assertIn("pinnedViews: [.sectionHeaders]", S)
        self.assertEqual(S.count("PPMyAdsFilterPillBar(store: store)"), 1)
        self.assertIn("} header: {", S)
        self.assertIn(".background(Color.ppBackground)", S)

    def test_filter_does_not_animate_list_mutation(self):
        rail = S.split("struct PPMyAdsFilterPillBar: View {", 1)[1].split("struct PPMyAdsCardView: View {", 1)[0]
        self.assertNotIn("withAnimation", rail)
        self.assertIn("store.selectedFilter = tab", rail)
        self.assertIn("value: selected", rail)
        self.assertIn("reduceMotion ? nil", rail)

    def test_stable_cross_collection_identity(self):
        self.assertIn('id: "classified:" + id', S)
        self.assertIn('id: "adoption:" + id', S)
        self.assertIn("seen.insert($0.id).inserted", S)
        self.assertNotIn("id: ad.adID ?? UUID()", S)

    def test_real_adoption_state_mapping(self):
        for state in ("pending_review", "needs_changes", "applications_closed", "match_in_progress", "archived", "adopted"):
            self.assertIn('"' + state + '"', S)
        self.assertIn("default: itemStatus = .unavailable", S)
        self.assertIn("!isAdoption && status == .active && isPublic && !isBoosted", S)
        self.assertNotIn("viewsCount: 42", S)
        self.assertNotIn('["status": "adopted"]', S)

    def test_mutations_revalidate_confirmed_intent(self):
        for term in ("busyItemID == nil", "!isRefreshing", "item.status == expected.status", "item.isPublic == expected.isPublic", "item.rawAdopt?.version == expected.rawAdopt?.version", "action.isAllowed(for: item)"):
            self.assertIn(term, S)
        self.assertIn("afterMutation: true", S)
        self.assertIn("myads_action_failed", S)
        self.assertNotIn("ad.priorityScore = NSNumber", S)

    def test_classified_targeted_transaction(self):
        section = AD.split("- (void)pp_applyOwnedListingActionWithID:", 1)[1].split("+ (void)fetchAdsForUserID:", 1)[0]
        for term in ("runTransactionWithBlock", "getDocument:ref", "current.ownerID", "current.isApproved", "current.isSold", "updateData:fields forDocument:ref", '@"statusCode"', '@"priorityScore"'):
            self.assertIn(term, section)
        self.assertNotIn("toFirestoreDictionary", section)

    def test_adoption_server_lifecycle(self):
        for action in ("complete_adoption", "close_applications", "reopen_applications"):
            self.assertIn('@"' + action + '"', ADOPT)
        self.assertIn("expectedVersion", ADOPT)
        self.assertIn("completeAdoption(withID:completion:)", ADOPT_H)
        self.assertIn("setApplicationsClosed(_:id:completion:)", ADOPT_H)
        for action in ("complete_adoption", "close_applications", "reopen_applications", "pause", "resume", "archive"):
            self.assertIn(action, S)
        self.assertIn('transition.submit(for: pet, account: loadedUserID, completion: finish)', S)
        transition = S.split("enum PPConfirmedAdoptionAction", 1)[1].split("public enum PPMyAdsFont", 1)[0]
        for token in ("let version = pet.version", "version > 0", "account == pet.ownerID",
                      "PPCommunityService.customerUID == account", "transitionAdoptionListing",
                      '"expectedVersion": version', '"action": rawValue'):
            self.assertIn(token, transition)
        self.assertNotIn("communityBrowse", transition)

    def test_media_cleanup_waits_for_confirmed_document_deletion(self):
        deletion = AD.split("- (void)deletePetAd:", 1)[1].split("#pragma mark", 1)[0]
        success = deletion.split("deleteDocumentWithCompletion:", 1)[1].split("if (!error) {", 1)[1].split("}", 1)[0]
        for method in ("deleteEntityMediaWithEntityType:", "pp_deleteStorageImagesForURLs:"):
            self.assertIn(method, success)
            self.assertEqual(deletion.count(method), 1)

    def test_share_is_public_and_no_blocking_image_io(self):
        body = SHARE.split("+ (BOOL)shareMyListing:", 1)[1].split("#pragma mark - Sharing", 1)[0]
        self.assertIn("shareableLinkForPetAd", body)
        self.assertIn("AdoptPetModel.class", body)
        self.assertIn("community_share_privacy_note", body)
        self.assertIn("UIActivityViewController", body)
        self.assertNotIn("dataWithContentsOfURL", body)
        self.assertNotIn("ownerContact", body)
        self.assertIn("PPAdSharingHelper.shareMyListing", S)

    def test_error_aware_reads_and_refresh_completion(self):
        self.assertIn("fetchOwnedAds(userID:completion:)", AD_H)
        self.assertIn("completion(error ? nil : ads.copy, error)", AD)
        self.assertIn("adError != nil || adoptError != nil", S)
        self.assertIn("loadGeneration == generation", S)
        self.assertIn("withCheckedContinuation", S)
        self.assertIn("reloadAfterCurrent", S)

    def test_one_sheet_owner_and_native_editor_routes(self):
        self.assertEqual(S.count(".sheet(item: $workflow"), 1)
        self.assertNotIn(".actionSheet(", S)
        self.assertIn("guard queuedAction == nil", S)
        self.assertIn("onDismiss: finishWorkflow", S)
        self.assertIn("PPMyAdsPresentation(route: .confirm(item, .feature), account: store.accountGeneration)", S)
        self.assertIn("presentation.account == store.accountGeneration", S)
        self.assertIn("intent.account == store.accountGeneration", S)
        self.assertNotIn("var workflowAccount:", S)
        self.assertIn("editor.mode = .create", S)
        self.assertIn("editor.mode = .edit", S)
        self.assertIn("AddAdoptPetHostingController(pet: nil", S)
        self.assertIn("AddAdoptPetHostingController(pet: pet", S)
        self.assertIn("isUserLoggedIn()", S)

    def test_localization_coverage(self):
        keys = set(re.findall(r'"((?:myads_|community_status_)[A-Za-z0-9_]+)"', S))
        for language in ("en", "ar"):
            source = (APP / (language + ".lproj") / "Localizable.strings").read_text()
            for key in keys:
                self.assertRegex(source, r'"' + re.escape(key) + r'"\s*=')

    def test_accessibility_and_geometry(self):
        self.assertIn("typeSize.isAccessibilitySize", S)
        self.assertIn("minHeight: 44", S)
        self.assertIn(".accessibilityLabel(Text(title))", S)
        self.assertIn(".rightToLeft : .leftToRight", S)
        self.assertIn("PPCorner.card", S)
        self.assertIn("accessibilityReduceMotion", S)

if __name__ == "__main__":
    unittest.main(verbosity=2)
