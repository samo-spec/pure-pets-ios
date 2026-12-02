from pathlib import Path
import unittest
root=Path(__file__).resolve().parents[1]/'Pure Pets'
hub=(root/'MainApp/AdoptPet/PPCommunityScreens.swift').read_text()
detail=(root/'MainApp/AdoptPet/AdoptPetDetailsScreen.swift').read_text()
hub=hub[hub.index('struct PPCommunityGatewayScreen: View'):hub.index('private struct CommunityAmbientCanvas: View')]
phone=detail[detail.index('private struct AdoptPetDetails_iPhone: View'):detail.index('private struct AdoptPetDetails_iPad: View')]
class CommunityPresentationTests(unittest.TestCase):
    def test_gateway_uses_new_sections(self):
        self.assertIn('sovereignAdoptionHero',hub)
        self.assertIn('sovereignReportPanel',hub)
        self.assertIn('sovereignGatewayRow',hub)
    def test_report_routes_respect_configuration(self):
        self.assertIn('if store.configuration?.missingPetsEnabled == true',hub)
        self.assertIn('if store.configuration?.foundPetReportsEnabled == true',hub)
        self.assertIn('presentedQuickForm = .missing',hub)
        self.assertIn('presentedQuickForm = .found',hub)
    def test_existing_destination_bindings(self):
        for token in ['CommunityAdoptionDestination(onSelect: onSelectAdoption, onCreate: onCreateAdoption)', 'CommunityLostFoundScreen(configuration: config)', 'CommunityActivityScreen(messagingEnabled:', 'CommunitySavedScreen(sightingsEnabled:', 'CommunityOrganizationsScreen()', 'rolloutAvailable != true']:
            self.assertIn(token,hub)
    def test_detail_reserves_actual_footer_space(self):
        self.assertIn('.safeAreaInset(edge: .bottom',phone)
        self.assertNotIn('.padding(.bottom, 120)',phone)
        self.assertNotIn('adopt_detail_available_now',phone)
    def test_detail_keeps_store_actions(self):
        for token in ['store.toggleFavorite()', 'store.sharePet(from: hostViewControllerProvider())','store.presentApplication(from: hostViewControllerProvider())','.disabled(!store.isApplicationAvailable)','if !store.isOwner','onClose()','resolvedFacts(for: store.pet)']:
            self.assertIn(token,phone)
        self.assertIn('dynamicTypeSize.isAccessibilitySize',phone)
    def test_new_localizations(self):
        for lang in ('en','ar'):
            s=(root/(lang+'.lproj')/'Localizable.strings').read_text()
            for key in ['community_sov11_explore','community_sov11_share','community_sov11_save','community_sov11_remove_saved','community_sov11_your_space']:
                self.assertEqual(s.count('"'+key+'" ='),1)
if __name__=='__main__': unittest.main()
