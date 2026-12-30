"""Consumer saved-library contracts across SwiftUI and shared commerce."""
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1] / "Pure Pets"
folder = root / "MainApp/UserFiles"
controller = (folder / "MyItemsViewController.swift").read_text()
shared = root / "MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells"
swift = (shared / "PPUniversalCellSwiftUI.swift").read_text()
header = (shared / "PPUniversalCell.h").read_text()
project = (root.parent / "Pure Pets.xcodeproj/project.pbxproj").read_text()

for name in ("MyItemsViewControllerr.m", "MyItemsViewController.h"):
    assert not (folder / name).exists() and name not in project
assert "MyItemsViewController.swift in Sources" in project
for token in ("@objc(initWithMode:)", "case myAds = 0", "case favorites = 1",
              "PPMyAdsNextGenHostingController()", "FavoritesScreen(library:",
              "case all, ads, adoption, products", "myitems_orion_products", "favoritesAccessories",
              "favoritesAdoptPets", "favoritesAds", "fetchSavedPets", "fetchPets(withIDs:",
              "LazyVGrid", "entries.count == 1", "typeSize.isAccessibilitySize", "AppRemoteImage",
              "SavedSource.allCases", "self.revision == request", "Task.isCancelled",
              "metadata.isFromCache", "favorites_partial", "myitems_error_title"):
    assert token in controller, token
for token in ("UITableView", "UICollectionView", "PPMyItemsColumnHeight", "getDocuments(source: .cache"):
    assert token not in controller, token

# Remove a saved reference only after confirmation, using the account and collection.
remove = controller.split("func remove(_ item:", 1)[1].split("func receiveFavorite", 1)[0]
assert ".confirmationDialog(" in controller and "role: .destructive" in controller
for token in ("begin(item)", "self.finish(id, token)", "removeFavoriteAd(withID: id.document",
              "collection: id.source.rawValue", "forUserID: id.account", "removeSavedAdoptionItem",
              "myitems_orion_remove_failed", "PPUniversalFavoriteChanged"):
    assert token in remove, token
assert remove.index("guard error == nil") < remove.index("self.drop(id)")
assert "operations[item.id] == nil" in controller and "id.account == SavedRepository.account" in controller
assert "deletePetAd" not in remove and "deleteAccessory" not in remove
assert "NS_SWIFT_NAME(ppRemoveSavedFavorite(_:))" in header
assert 'delegateResponds(to: "PPUniversalCell_removeSavedFavorite:")' in swift
assert "if store.canShowFavorite {" in swift and "if isFavoritesLibrary { return items }" in swift

# Stock, current cart quantity, variants and cancellation must be checked.
cart = controller.split("func commit(_ target:", 1)[1].split("func notify(", 1)[0]
for token in ("requiresVariantSelection", "usesQuantityControl", "previous ==", "commitCartQuantity(",
              "guard !cancelled", "accepted && quantity == target", "CartUpdated"):
    assert token in cart, token
for token in ("PPUniversalVariantPicker(", "quantity >= stock", "registerStockNotification",
              "PPOverlayCoordinator.pp_openDetail", "AdoptPetDetailsViewController", "PPAdSharingHelper.shareItem"):
    assert token in controller, token
assert "presentVariantSelection()" in swift
# Detail and library must agree on older and current adoption favorites.
detail = (root / "MainApp/AdoptPet/AdoptPetSwiftUIStore.swift").read_text()
for token in ("PPUniversalCellSwiftUIBridge.readFavorite(", "removeSavedAdoptionItem(",
              "verifiedFavoriteAccount == uid", "guard !favoritePending", "PPUniversalFavoriteChanged"):
    assert token in detail, token
assert "load != nil || groups[source]" in controller
assert "line.ppMatchesLibraryProduct(product)" in controller
assert "guard !hasConflictingLines(item)" in cart
keys = set(re.findall(r'"((?:myitems_orion|favorites)_[a-z_]+)"', controller + swift))
assert len(keys) >= 12
for locale in ("ar", "en"):
    strings = (root / f"{locale}.lproj/Localizable.strings").read_text()
    for key in keys:
        assert strings.count(f'"{key}" =') == 1, (locale, key)
print("PASS: SwiftUI Favorites, session isolation, adaptive layout, removal, cart, routes and localization")
