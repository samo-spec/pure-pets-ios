#!/usr/bin/env python3
"""Regression suite for Saved-for-Later move-to-cart crash fixes and UIKit batch invariants."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
CART_VC = (ROOT / "Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles/CartViewController.m").read_text(encoding="utf-8")
CART_ITEM = (ROOT / "Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles/CartItem.m").read_text(encoding="utf-8")
PET_ACCESSORY = (ROOT / "Pure Pets/MainApp/Accessories/AccessFiles/PetAccessory.m").read_text(encoding="utf-8")
SAVE_MANAGER = (ROOT / "Pure Pets/MainApp/PAYMENTS/Manager/Cart/PPSaveForLaterManager.m").read_text(encoding="utf-8")


def section(source: str, start: str, end: str) -> str:
    start_index = source.rindex(start)
    return source[start_index:].split(end, 1)[0]


def simulate_grid_move_batch(old_cart_count, new_cart_count, old_cart_row, target_row, saved_count, displayed_rows, has_window=True, uncommitted=False):
    """Mirror CartViewController.pp_presentGridSavedMoveForItem: pre-flight guard."""
    inserted = old_cart_row is None and target_row is not None and new_cart_count == old_cart_count + 1
    merged = old_cart_row is not None and target_row is not None and new_cart_count == old_cart_count
    if target_row is None:
        return "abort_missing_target"

    delete_rows = [old_cart_count, old_cart_count + 1] if saved_count == 0 else []
    expected_new_rows = new_cart_count + (2 if saved_count > 0 else 0)
    deletes_in_bounds = all(0 <= r < displayed_rows for r in delete_rows)
    target_valid = (0 <= target_row < expected_new_rows) if inserted else (merged and 0 <= target_row < displayed_rows)
    expected_delta = (1 if inserted else 0) - len(delete_rows)
    can_batch = (
        (inserted or merged)
        and has_window
        and not uncommitted
        and deletes_in_bounds
        and target_valid
        and (displayed_rows + expected_delta == expected_new_rows)
    )
    if can_batch:
        # UIKit invariant assertion:
        assert displayed_rows - len(delete_rows) + (1 if inserted else 0) == expected_new_rows
        return "batch"
    return "reconcile_reload"


class SavedForLaterMoveCrashRegressionTests(unittest.TestCase):
    def test_grid_collection_view_guards_perform_batch_updates_and_reloads(self):
        configure = section(
            CART_VC,
            "- (void)configureWithItems:(NSArray<CartItem *> *)items completion:",
            "- (void)setPendingItemID:",
        )
        self.assertIn("BOOL uniqueIDs =", configure)
        self.assertIn("self.collectionView.window != nil", configure)
        self.assertIn("!self.collectionView.hasUncommittedUpdates", configure)
        self.assertIn("currentCollectionItems == (NSInteger)previousItems.count", configure)
        self.assertIn("((NSInteger)previousItems.count - (NSInteger)deletedPaths.count + (NSInteger)insertedPaths.count) == (NSInteger)nextItems.count", configure)
        self.assertIn("BOOL canReloadItems =", configure)
        self.assertIn("BOOL collectionMatchesCount =", configure)

    def test_grid_move_validates_table_batch_invariants_and_handles_provider_switch(self):
        move = section(
            CART_VC,
            "- (void)pp_presentGridSavedMoveForItem:(CartItem *)item\n                       sourceSnapshot:",
            "- (void)pp_presentSuccessfulSavedMoveForItem:",
        )
        # Only abort with SomethingWentWrong when targetRow is genuinely missing.
        self.assertIn("if (targetRow == NSNotFound) {", move)
        self.assertNotIn("if (targetRow == NSNotFound || (!insertedNewCartRow && !mergedIntoCartRow))", move)
        # Pre-flight batch safety check + safe non-batch fallback helper.
        self.assertIn("BOOL canBatchTableUpdate =", move)
        self.assertIn("displayedRows + expectedDelta == expectedNewRows", move)
        self.assertIn("deletePathsInBounds", move)
        self.assertIn("targetPathValid", move)
        self.assertIn("pp_reconcileCartTableWithoutBatchWithCompletion:", move)

    def test_move_passes_resolved_variant_item_to_presenters(self):
        move = section(
            CART_VC,
            "- (void)pp_moveSavedForLaterItemToCart:(CartItem *)item\n{",
            "- (void)pp_moveCartItemToSavedForLater:",
        )
        self.assertIn("pp_presentPartialSavedMoveForItem:resolvedItem", move)
        self.assertIn("pp_presentSuccessfulSavedMoveForItem:resolvedItem", move)
        self.assertNotIn("pp_presentPartialSavedMoveForItem:item", move)
        self.assertNotIn("pp_presentSuccessfulSavedMoveForItem:item", move)

    def test_competing_table_mutations_are_blocked_during_saved_move(self):
        size_change = section(
            CART_VC,
            "- (void)pp_cartContentSizeCategoryDidChange:",
            "- (void)setSummuryViewAtBottom",
        )
        self.assertIn("pp_isSavedForLaterMoveInProgress", size_change)
        self.assertIn("pp_cartTableRowCountMatchesDataSource", size_change)

        layout = section(CART_VC, "- (void)viewDidLayoutSubviews", "- (void)reloadFormData")
        self.assertIn("pp_isSavedForLaterMoveInProgress", layout)
        self.assertIn("pp_cartTableRowCountMatchesDataSource", layout)

        branch = section(
            CART_VC,
            "- (void)pp_handleCartStoreBranchChangedNotification:",
            "- (void)pp_sizeBranchBannerForWidth:",
        )
        self.assertIn("[self pp_isSavedForLaterMoveInProgress]", branch)

        dismiss = section(
            CART_VC,
            "- (void)pp_dismissBranchBanner",
            "- (void)pp_presentUnavailableItemsAlertForItems:",
        )
        self.assertIn("![self pp_isSavedForLaterMoveInProgress]", dismiss)

        can_edit = section(
            CART_VC,
            "- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:",
            "- (void)tableView:(UITableView *)tableView\ncommitEditingStyle:",
        )
        self.assertIn("[self pp_isSavedForLaterMoveInProgress]", can_edit)

        remeasure = section(
            CART_VC,
            "- (void)pp_remeasureCartRows",
            "- (void)pp_performSavedTransferTableUpdates:",
        )
        self.assertIn("![self pp_cartTableRowCountMatchesDataSource]", remeasure)

    def test_controller_frame_and_grid_cell_lookup_are_bounds_safe(self):
        frame = section(
            CART_VC,
            "- (CGRect)pp_controllerFrameForCartRow:",
            "- (void)pp_replaceSavedRowAtIndexPath:",
        )
        self.assertIn("row >= [self.cartTableView numberOfRowsInSection:0]", frame)
        self.assertLess(
            frame.index("row >= [self.cartTableView numberOfRowsInSection:0]"),
            frame.index("rectForRowAtIndexPath:indexPath"),
        )

        grid_lookup = section(
            CART_VC,
            "- (PPSavedForLaterGridTableCell *)pp_savedForLaterGridCell",
            "- (void)pp_configureSavedForLaterGridCell:(PPSavedForLaterGridTableCell *)cell\n{",
        )
        self.assertIn("self.cartTableView.visibleCells", grid_lookup)

    def test_resolve_and_primary_action_guard_nil_and_weak_self(self):
        resolve = section(
            CART_VC,
            "- (void)pp_resolveCartItemForMoveToCart:",
            "- (void)pp_setSavedForLaterPendingItemID:",
        )
        self.assertIn("if (!savedItem || savedItem.itemID.length == 0)", resolve)
        self.assertIn("__weak typeof(self) weakSelf = self;", resolve)
        self.assertIn("|| !self.savedAvailability", resolve)
        self.assertIn("if (!item || item.itemID.length == 0", resolve)

    def test_pet_accessory_deserialization_is_nsnull_safe(self):
        self.assertIn("static BOOL PPAccessorySafeBool(id value)", PET_ACCESSORY)
        self.assertIn("static NSInteger PPAccessorySafeInteger(id value)", PET_ACCESSORY)
        self.assertIn("static NSNumber *PPAccessorySafeNumber(id value)", PET_ACCESSORY)
        self.assertIn("static NSString *PPAccessorySafeString(id value)", PET_ACCESSORY)
        self.assertIn("static NSDictionary *PPAccessorySanitizedSelectedOptions(id value)", PET_ACCESSORY)

        init_body = section(
            PET_ACCESSORY,
            "- (instancetype)initWithDictionary:(NSDictionary *)dict documentID:(NSString *)docID",
            "+ (instancetype)deepCopyFrom:",
        )
        # No unguarded direct [dict[...] boolValue] / [dict[...] integerValue] in initWithDictionary.
        self.assertIsNone(re.search(r"\[dict\[@\"[^\"]+\"\]\s+(boolValue|integerValue|doubleValue)\]", init_body))
        self.assertIn("_selectedOptions = PPAccessorySanitizedSelectedOptions(dict[@\"selectedOptions\"]);", init_body)

        final_price = section(PET_ACCESSORY, "- (NSNumber *)calculateFinalPrice", "- (BOOL)pp_isBranchProjectionUnavailableForCurrentBranch")
        self.assertIn("PPAccessorySafeNumber(self.price)", final_price)
        self.assertIn("PPAccessorySafeNumber(self.discountPercent)", final_price)
        self.assertIn("PPAccessorySafeNumber(self.discountAmount)", final_price)

    def test_cart_item_sanitizes_options_for_user_defaults_and_prices(self):
        self.assertIn("PPCartItemSanitizedOptions", CART_ITEM)
        self.assertIn("PPCartItemSanitizedOptionsSnapshot", CART_ITEM)
        init_acc = section(CART_ITEM, "- (instancetype)initWithAccessory:", "#pragma mark - Firestore")
        self.assertIn("respondsToSelector:@selector(doubleValue)", init_acc)
        self.assertIn("PPCartItemSanitizedOptions(accessory.selectedOptions)", init_acc)
        fs_dict = section(CART_ITEM, "- (NSDictionary *)firestoreDictionary", "#pragma mark - Init from Dictionary")
        self.assertIn("PPCartItemSanitizedOptions(self.selectedOptions)", fs_dict)
        self.assertIn("PPCartItemSanitizedOptionsSnapshot(self.selectedOptionsSnapshot)", fs_dict)

    def test_save_for_later_manager_deserialization_is_nsnull_safe(self):
        self.assertIn("static NSString *PPSaveForLaterSafeString(id value)", SAVE_MANAGER)
        self.assertIn("static double PPSaveForLaterSafeDouble(id value)", SAVE_MANAGER)
        self.assertIn("static NSInteger PPSaveForLaterSafeQuantity(id value)", SAVE_MANAGER)
        listener = section(SAVE_MANAGER, "- (void)startListeningToSavedForLaterChanges", "- (void)stopListeningToSavedForLaterChanges")
        self.assertNotIn("[doc[@\"price\"] doubleValue]", listener)
        self.assertNotIn("[doc[@\"originalPrice\"] doubleValue]", listener)
        self.assertNotIn("[doc[@\"quantity\"] integerValue]", listener)

    def test_batch_state_machine_never_violates_uikit_row_invariant(self):
        # Empty cart + last saved item -> delete dock+grid (2), insert cart row (1): 2 - 2 + 1 == 1
        self.assertEqual(simulate_grid_move_batch(0, 1, None, 0, 0, displayed_rows=2), "batch")
        # Empty cart + 2 saved items -> keep dock+grid, insert cart row (1): 2 + 1 == 3
        self.assertEqual(simulate_grid_move_batch(0, 1, None, 0, 1, displayed_rows=2), "batch")
        # Existing cart (2 items) + 2 saved items -> insert row 2: 4 + 1 == 5
        self.assertEqual(simulate_grid_move_batch(2, 3, None, 2, 1, displayed_rows=4), "batch")
        # Merge into existing cart row 0 + last saved item -> delete dock+grid (2), reload row 0: 4 - 2 == 2
        self.assertEqual(simulate_grid_move_batch(2, 2, 0, 0, 0, displayed_rows=4), "batch")
        # Merge into existing cart row 0 + remaining saved items -> reload row 0: 4 == 4
        self.assertEqual(simulate_grid_move_batch(2, 2, 0, 0, 1, displayed_rows=4), "batch")
        # Provider switch replaced 2 cart items with 1 item -> safely reconciles via reload instead of crashing or erroring
        self.assertEqual(simulate_grid_move_batch(2, 1, None, 0, 1, displayed_rows=4), "reconcile_reload")
        # Concurrent reload already grew displayed_rows to 5 -> safely falls back to reconcile instead of crashing
        self.assertEqual(simulate_grid_move_batch(2, 3, None, 2, 1, displayed_rows=5), "reconcile_reload")
        # Detached window or uncommitted updates -> safely falls back
        self.assertEqual(simulate_grid_move_batch(0, 1, None, 0, 0, displayed_rows=2, has_window=False), "reconcile_reload")
        self.assertEqual(simulate_grid_move_batch(0, 1, None, 0, 0, displayed_rows=2, uncommitted=True), "reconcile_reload")
        # Missing target row -> aborts cleanly
        self.assertEqual(simulate_grid_move_batch(1, 1, None, None, 1, displayed_rows=3), "abort_missing_target")

    def test_async_move_freezes_table_data_source_until_reconciliation(self):
        move = section(
            CART_VC,
            "- (void)pp_moveSavedForLaterItemToCart:(CartItem *)item\n{",
            "- (void)pp_moveCartItemToSavedForLater:",
        )
        self.assertIn("frozenCartItemsDuringSavedMove", move)
        self.assertIn("frozenSavedItemsDuringSavedMove", move)
        self.assertLess(move.index("frozenCartItemsDuringSavedMove ="), move.index("addItemAndWaitForSync:resolvedItem"))
        self.assertIn("pp_clearFrozenSavedMoveSnapshots", move)

        for presenter in (
            "- (void)pp_presentGridSavedMoveForItem:(CartItem *)item\n                       sourceSnapshot:",
            "- (void)pp_presentSuccessfulSavedMoveForItem:",
            "- (void)pp_presentPartialSavedMoveForItem:",
        ):
            self.assertIn("pp_clearFrozenSavedMoveSnapshots", CART_VC[CART_VC.rindex(presenter):CART_VC.rindex(presenter) + 500])

        cell_for_row = section(
            CART_VC,
            "- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:",
            "- (CGFloat)tableView:(UITableView *)tableView estimatedHeightForRowAtIndexPath:",
        )
        self.assertIn("[self pp_displayedCartItems]", cell_for_row)
        self.assertNotIn("[CartManager sharedManager].cartItems", cell_for_row)

    def test_swiftui_move_tap_defers_and_prewarms_heights_outside_batch_updates(self):
        grid_cell = section(
            CART_VC,
            "- (__kindof UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:",
            "- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:",
        )
        self.assertIn("dispatch_async(dispatch_get_main_queue()", grid_cell)

        snapshot = section(
            CART_VC,
            "- (UIView *)pp_snapshotForSourceView:(UIView *)sourceView",
            "- (void)pp_runSavedDockMorphFromSnapshot:",
        )
        self.assertIn("isfinite(boundsSize.width)", snapshot)
        self.assertIn("![sourceView isKindOfClass:UICollectionViewCell.class]", snapshot)

        grid_move = section(
            CART_VC,
            "- (void)pp_presentGridSavedMoveForItem:(CartItem *)item\n                       sourceSnapshot:",
            "- (void)pp_presentSuccessfulSavedMoveForItem:",
        )
        self.assertLess(
            grid_move.index("[PPSavedForLaterGridTableCell heightForWidth:tableWidth"),
            grid_move.index("if (canBatchTableUpdate)"),
        )

        grid_configure = section(
            CART_VC,
            "- (void)configureWithItems:(NSArray<CartItem *> *)items completion:",
            "- (void)setPendingItemID:",
        )
        self.assertLess(
            grid_configure.index("PPSavedGridCardSizeForItem(candidate"),
            grid_configure.index("[self.collectionView performBatchUpdates:"),
        )
        self.assertIn("deletedInBounds", grid_configure)
        self.assertIn("insertedInBounds", grid_configure)
        self.assertIn("CGRectGetWidth(self.collectionView.bounds) > 1.0", grid_configure)

        remeasure = section(
            CART_VC,
            "- (void)pp_remeasureCartRows",
            "- (void)pp_performSavedTransferTableUpdates:",
        )
        self.assertIn("!self.cartTableView.window", remeasure)

    def test_save_for_later_persistence_and_listener_are_main_thread_and_plist_safe(self):
        persist = section(SAVE_MANAGER, "- (void)persistForUser:(NSString *)userID", "- (void)clearLocalAndMemory")
        self.assertIn("isfinite(item.price)", persist)
        self.assertIn("PPSaveForLaterSafeString(item.name)", persist)
        listener = section(SAVE_MANAGER, "- (void)startListeningToSavedForLaterChanges", "- (void)stopListeningToSavedForLaterChanges")
        self.assertIn("[NSThread isMainThread]", listener)
        self.assertIn("dispatch_get_main_queue()", listener)


if __name__ == "__main__":
    unittest.main(verbosity=2)
