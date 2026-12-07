"""Source-level design and ownership checks, not runtime or visual proof."""
import unittest
from pathlib import Path
root=Path(__file__).resolve().parents[1]/'Pure Pets'
d=root/'MainApp'
sheet=(d/'Helpers/PPHomeLocationSheetViewController.m').read_text()
mapvc=(d/'Helpers/LocationPickerViewController.m').read_text()
home=(d/'ModrenAppVC/PPHomeViewController.m').read_text()
settings=(d/'UserFiles/SettingVC.m').read_text()
host=(d/'ModrenAppVC/SwiftUIHome/Hosting/PPHomeHostingController.swift').read_text()
class NearbyContracts(unittest.TestCase):
    def test_content_sized_native_sheet(self):
        for x in ['customDetentWithIdentifier:@"pp.location.content"','systemLayoutSizeFittingSize:','invalidateDetents','UISheetPresentationControllerDetent.largeDetent','context.maximumDetentValue * 0.9']:
            self.assertIn(x,sheet)
        for s in [home,settings]: self.assertIn('[sheet pp_presentFrom:self completion:',s)
    def test_header_and_scroll_safe_area(self):
        for x in ['_header.topAnchor constraintEqualToAnchor:safe.topAnchor','_scrollView.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor','_contentStack.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor','_backButton.widthAnchor constraintEqualToConstant:44.0']:
            self.assertIn(x,sheet)
    def test_status_and_choices_are_separate(self):
        for x in ['_currentTitleLabel','_choiceSurface = [self pp_groupForStack:_choiceStack]','self.userInteractionEnabled = showsChevron','_recentSurface.hidden = (self.recentLocations.count == 0)']:
            self.assertIn(x,sheet)
    def test_preserve_callbacks_and_permission(self):
        for x in ['self.onUseCurrentLocation','self.onChangeArea','self.onOpenSettings','self.onSelectRecentLocation(record)','!self.showsUseCurrentLocationAction','!self.showsOpenSettingsAction','if (_dismissingAction) return']:
            self.assertIn(x,sheet)
    def test_scoped_map_ui(self):
        for s in [home,settings]: self.assertIn('picker.nearbyDiscoveryPresentation = YES',s)
        for p in [d/'UserFiles/Adressess/AddressFormVC.m',d/'PetsAdsFiles/New Ad/AddNewAd.m']:
            self.assertNotIn('nearbyDiscoveryPresentation',p.read_text())
    def test_confirmation_remains_pinned(self):
        for x in ['[self.dockChromeView.contentView addSubview:self.confirmButton]','self.confirmButton.topAnchor constant:-4.0','contentSize.height + (PPSpaceBase * 2.0) + actionHeight','self.dockScrollView.scrollEnabled']:
            self.assertIn(x,mapvc)
    def test_initial_location_is_real_state(self):
        self.assertIn('homeLocationCoordinate: CLLocationCoordinate2D',host)
        self.assertIn('picker.initialCoordinate = coordinate',home)
        self.assertIn('if (areaItems.count == 0 && !self.nearbyDiscoveryPresentation)',mapvc)
    def test_accessibility_and_languages(self):
        self.assertIn('adjustsFontForContentSizeCategory = YES',sheet)
        self.assertIn('Language semanticAttributeForCurrentLanguage',sheet)
        self.assertIn('UIAccessibilityIsReduceMotionEnabled()',sheet)
        for lang in ['ar','en']:
            s=(root/(lang+'.lproj')/'Localizable.strings').read_text()
            for key in ['home_location_sheet_active_area','home_location_sheet_methods','home_location_sheet_change_area']:
                self.assertEqual(s.count('"'+key+'" ='),1)
if __name__=='__main__': unittest.main(verbosity=2)
