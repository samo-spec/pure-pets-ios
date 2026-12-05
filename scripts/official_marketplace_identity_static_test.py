from pathlib import Path
import unittest
R=Path(__file__).resolve().parents[1]/"Pure Pets"
A=R/"MainApp/Accessories/AccessFiles"
class OfficialIdentity(unittest.TestCase):
    def test_localization(self):
        for lang, market, support in [("ar","متجر بيور بتس","دعم بيور بتس"),("en","Pure Pets Marketplace","Pure Pets Support")]:
            s=(R/f"{lang}.lproj/Localizable.strings").read_text()
            self.assertIn(f'"accessory_view_store_name" = "{market}";',s)
            self.assertIn(f'"chat_header_support" = "{support}";',s)
    def test_identity_guard(self):
        s=(A/"PPAccessoryViewerLegacyBridge.m").read_text()
        method=s.split("+ (nullable NSString *)officialMarketplaceNameForUserID:",1)[1].split("+ (NSString *)displayNameForUser:",1)[0]
        self.assertIn("isEqualToString:PPAccessoryOfficialSupportUserID",method)
        self.assertIn("return nil;",method)
    def test_viewer_consumers(self):
        for path in ["MainApp/Accessories/AccessFiles/PPSellerProfileSwiftUI.swift","MainApp/Accessories/AccessFiles/PPProviderStorefrontDataBridge.m","MainApp/Accessories/AccessFiles/PPProviderProfileHeroStore.swift","MainApp/AdsViewer Files/SwiftUI/PPPetAdViewerSnapshot.swift","MainApp/PetsServices/PPServiceViewerModels.swift","MainApp/ModrenAppVC/PPDataView/PPMarketplaceDataViewBridge.m"]:
            self.assertIn("officialMarketplaceName",(R/path).read_text(),path)
    def test_support_context(self):
        for path in ["ChatThreadModel.m","ChManager.m","PPChatCellBridge.swift","SwiftUI/PPMessagingScreen.swift"]:
            self.assertIn("chat_header_support",(R/"MainApp/NewChats"/path).read_text(),path)
if __name__=="__main__": unittest.main()
