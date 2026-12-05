from pathlib import Path
import unittest
root=Path(__file__).resolve().parents[1]/'Pure Pets/MainApp/AdoptPet'
community=(root/'PPCommunityScreens.swift').read_text()
listing=(root/'AdoptPetListScreen.swift').read_text()
detail=(root/'AdoptPetDetailsScreen.swift').read_text()
form=community.split('struct PPAdoptionApplicationScreen: View',1)[1].split('private struct CommunityConfiguredQuestionField',1)[0]
class OrionAdoptionPresentationTests(unittest.TestCase):
    def test_form_dock_and_required_progress(self):
        self.assertIn('.safeAreaInset(edge: .bottom, spacing: 0)',form)
        self.assertIn('requiredProgress',form)
        self.assertIn('store.questions.filter',form)
        self.assertIn('store.saveDraft()',form)
        self.assertIn('store.submit()',form)
        self.assertIn('.disabled(!store.complete)',form)
    def test_choice_rows_adapt_and_keep_bindings(self):
        self.assertIn('dynamicTypeSize.isAccessibilitySize',form)
        self.assertIn('choiceMenu',form)
        self.assertIn('answer = PPAdoptLang(key)',form)
    def test_gateway_uses_single_column_trust_and_native_actions(self):
        self.assertIn('omegaTrustRow',community)
        self.assertIn('opensAdoption = true',community)
    def test_listing_does_not_simulate_favorites(self):
        lead=listing.split('private struct AdoptPetLeadCard: View',1)[1].split('private struct AdoptPetCompanionCard: View',1)[0]
        self.assertNotIn('heart.fill',lead)
        self.assertIn('pet.visibility == 0',lead)
    def test_profile_gallery_and_full_width_safety(self):
        phone=detail.split('private struct AdoptPetDetails_iPhone: View',1)[1].split('private struct AdoptPetDetails_iPad: View',1)[0]
        self.assertIn('omegaGallery',phone)
        self.assertIn('omegaFactTile',phone)
        self.assertIn('store.presentApplication(from:',phone)
if __name__=='__main__': unittest.main()
