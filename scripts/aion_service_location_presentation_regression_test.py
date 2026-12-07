"""Source-level presentation guards; not rendered UI or runtime proof."""
import unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]/'Pure Pets/MainApp'
S=(ROOT/'PetsServices/PPServiceViewerScreen.swift').read_text()
C=(ROOT/'PetsServices/PPServiceViewerComponents.swift').read_text()
L=(ROOT/'Helpers/PPHomeLocationSheetViewController.m').read_text()
class PresentationContracts(unittest.TestCase):
    def test_location_uses_localized_existing_key_and_reflows(self):
        self.assertIn('kLang(@"home_location_sheet_active_area")', L)
        self.assertIn('_subtitleLabel.numberOfLines = 0;', L)
        self.assertIn('[_scrollView addSubview:_contentStack];', L)
        self.assertIn('_scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;', L)
    def test_location_distinguishes_status_from_actions(self):
        self.assertIn('if (!_showsChevron || UIAccessibilityIsReduceMotionEnabled())', L)
        self.assertIn('_surfaceView.backgroundColor = _showsChevron ? UIColor.clearColor : [GM AppForegroundColor];', L)
        for call in ['self.onUseCurrentLocation','self.onChangeArea','self.onOpenSettings','self.onSelectRecentLocation(record)']:
            self.assertIn(call,L)
    def test_service_controls_and_reviews_have_clear_presentation(self):
        self.assertIn('PPServiceViewerRatingStars', C)
        self.assertIn('PPServiceViewerRatingStars(rating: snapshot.ratingValue)',S)
        self.assertIn('PPServiceViewerRatingStars(rating: Double(item.rating))',C)
        self.assertIn('showsReview = true',S)
        self.assertIn('store.callProvider',S)
        self.assertIn('store.shareService()',S)
        self.assertIn('store.retryReviews',S)
        self.assertIn('store.loadMoreReviews',S)
if __name__ == '__main__': unittest.main(verbosity=2)
