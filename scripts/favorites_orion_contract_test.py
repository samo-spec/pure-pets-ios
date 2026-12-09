from pathlib import Path
import re

root = Path(__file__).resolve().parents[1] / "Pure Pets"
controller = (root / "MainApp/UserFiles/MyItemsViewControllerr.m").read_text()
shared = root / "MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells"
swift = (shared / "PPUniversalCellSwiftUI.swift").read_text()
header = (shared / "PPUniversalCell.h").read_text()

# Four distinct categories, retaining the original indices.
assert 'selected == 3 ? ViewTypeAccess' in controller
assert 'kLang(@"myitems_orion_products")' in controller
assert 'favoritesAccessories' in controller
assert 'favoritesAdoptPets' in controller
assert 'favoritesAds' in controller
# Adaptive sizes rather than fixed-height cells.
assert 'discoveryFittingHeightForViewModel:model' in controller
assert 'self.items.count == 1' in controller
assert 'UIContentSizeCategoryIsAccessibilityCategory' in controller
assert 'PPMyItemsColumnHeight' not in controller
# Saved-item removal must be a scoped operation, never a listing deletion.
remove = controller.split('- (void)PPUniversalCell_removeSavedFavorite:',1)[1].split('- (void)PPUniversalCell_tapFavorite:',1)[0]
assert 'removeFavoriteAdWithID:identifier collection:collection forUserID:userID' in remove
assert 'PPAlertHelper showActionSheetIn:' in remove and 'PPAlertActionStyleDestructive' in remove
assert 'pendingFavoriteRemovals' in remove and 'if (error)' in remove
assert 'deletePetAd:' not in remove and 'deleteAccessory:' not in remove
assert 'currentUser.ID isEqualToString:userID' in remove
assert 'NS_SWIFT_NAME(ppRemoveSavedFavorite(_:))' in header
assert 'delegateResponds(to: "PPUniversalCell_removeSavedFavorite:")' in swift
assert 'if store.canShowFavorite {' in swift and 'if isFavoritesLibrary { return items }' in swift
# Cart actions stay with CartManager and existing variant presentation.
cart = controller.split('- (void)PPUniversalCell_changeQuantity:',1)[1].split('- (void)PPUniversalCell_tapCard:',1)[0]
for token in ['CartManager', 'pendingCartAdds', 'presentingViewController:self',
              'didCancel', 'kCartUpdatedNotification', 'updateQuantity:safeQuantity', 'stock']:
    assert token in cart, token
assert 'presentVariantSelection()' in swift
assert 'PPOverlayCoordinator pp_openDetailForObject:object' in controller
assert 'AdoptPetDetailsViewController' in controller
assert 'PPAdSharingHelper shareItem:' in controller
# All newly introduced strings must exist exactly once in both languages.
keys = set(re.findall(r'"(myitems_orion_[a-z_]+)"', controller + swift))
assert len(keys) >= 12
for locale in ('ar','en'):
    strings = (root / f'{locale}.lproj/Localizable.strings').read_text()
    for key in keys:
        assert strings.count(f'"{key}" =') == 1, (locale,key)
print("PASS: Favorites source contracts, adaptive layout, scoped removal, cart routing, detail routing and bilingual keys")
