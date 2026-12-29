"""Regression contracts for the Saved for Later grid interaction repair."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
CART = (ROOT / 'Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles/CartViewController.m').read_text()
CELL = (ROOT / 'Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift').read_text()
HEADER = (ROOT / 'Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCell.h').read_text()
CART_MANAGER = (ROOT / 'Pure Pets/MainApp/PAYMENTS/Manager/Cart/CartManager.m').read_text()
CART_MANAGER_HEADER = (ROOT / 'Pure Pets/MainApp/PAYMENTS/Manager/Cart/CartManager.h').read_text()


def section(source, start, end):
    start_index = source.rindex(start)
    return source[start_index:].split(end, 1)[0]


class SavedForLaterOmegaRegressionTests(unittest.TestCase):
    def test_card_has_authoritative_pending_state_and_real_spinner(self):
        self.assertIn('setSavedForLaterActionState:(NSString * _Nullable)operation blocked:(BOOL)blocked', HEADER)
        self.assertIn('@Published var savedForLaterPendingOperation: String?', CELL)
        handler = section(CELL, 'func handlePrimaryAction() {', 'if !model.usesQuantityControl')
        gate = 'guard !isSavedForLaterActionBlocked, !isSavedForLaterMoveInFlight else { return }'
        self.assertLess(handler.index(gate), handler.index('moveHandler(model)'))
        self.assertLess(handler.index(gate), handler.index('ppUniversalCell_tapMove'))
        label = section(CELL, 'private var commerceActionLabel:', 'private var standardPrimaryAction:')
        self.assertIn('busy: store.isNotifyInFlight || store.isSavedForLaterMoveInFlight', label)
        self.assertIn('savedTint: store.context == .savedForLater ? savedActionTint : nil', label)
        action = section(CELL, 'private var standardPrimaryAction:', 'private var standardPrimaryActionLabel:')
        for flag in ('store.isNotifyInFlight', 'store.isSavedForLaterMoveInFlight', 'store.isSavedForLaterActionBlocked'):
            self.assertIn(flag, action.split('.disabled(', 1)[1].split(')', 1)[0])
        progress = section(CELL, 'private struct PPUniversalActionLabel:', 'private struct PPUniversalCartControl:')
        self.assertIn('if busy && !reduceMotion', progress)
        self.assertIn('ProgressView()', progress)
        self.assertIn('busy ? "hourglass"', progress)
        self.assertIn('setSavedForLaterActionState(_ operation: String?, blocked: Bool)', CELL)

    def test_one_item_pending_refresh_does_not_rebuild_the_grid(self):
        refresh = section(CART, '- (void)pp_refreshVisibleSavedItemID:', '- (void)pp_animateTransferSnapshot:')
        self.assertIn('setPendingItemID:self.pendingSavedForLaterItemID operation:self.pendingSavedForLaterOperation', refresh)
        self.assertNotIn('pp_configureSavedForLaterGridCell:', refresh)
        configure = section(CART, '- (void)configureWithItems:(NSArray<CartItem *> *)items completion:', '+ (CGFloat)heightForWidth:')
        self.assertIn('performBatchUpdates:', configure)
        self.assertIn('reloadItemsAtIndexPaths:', configure)
        self.assertNotIn('[self.collectionView reloadData];\n}', configure)

    def test_transfer_uses_targeted_table_and_grid_updates(self):
        move = section(CART, '- (void)pp_presentGridSavedMoveForItem:(CartItem *)item\n                       sourceSnapshot:', '- (void)pp_presentSuccessfulSavedMoveForItem:')
        self.assertIn('performBatchUpdates:', move)
        self.assertIn('insertRowsAtIndexPaths:', move)
        self.assertIn('deleteRowsAtIndexPaths:', move)
        self.assertIn('pp_configureSavedForLaterGridCell:', move)
        success_path = move.split('NSMutableArray<NSIndexPath *> *deletePaths', 1)[1]
        self.assertNotIn('[self.cartTableView reloadData]', success_path)

    def test_offscreen_cart_destination_still_receives_spatial_transfer(self):
        target = section(CART, '- (CGRect)pp_controllerFrameForCartRow:', '- (void)pp_replaceSavedRowAtIndexPath:')
        self.assertIn('edgeY', target)
        self.assertNotIn('if (!CGRectIntersectsRect(frame, visibleTableFrame)) return CGRectZero;', target)
        animation = section(CART, '- (void)pp_animateTransferSnapshot:', '- (CGRect)pp_controllerFrameForCartRow:')
        self.assertIn('usingSpringWithDamping:', animation)
        self.assertIn('!CGRectIsEmpty(targetFrame)', animation)
        self.assertNotIn('CGRectIntersectsRect(visibleFrame, targetFrame)', animation)

    def test_unsave_keeps_other_grid_cards_and_has_real_pending_state(self):
        removal = section(CART, '- (void)pp_finishSuccessfulSavedForLaterRemovalForItemID:', '- (void)pp_removeSavedForLaterItem:')
        self.assertIn('pp_configureSavedForLaterGridCell:', removal)
        self.assertIn('deleteRowsAtIndexPaths:', removal)
        grid_branch = removal.split('if ([self pp_savedForLaterGridMode]', 1)[1].split('NSMutableArray<NSIndexPath *> *deleteIndexPaths', 1)[0]
        self.assertNotIn('[self.cartTableView reloadData]', grid_branch)
        self.assertIn('operation:@"confirmRemove"', CART)
        self.assertIn('operation:@"remove"', CART)

    def test_stock_notification_and_rtl_copy_paths_are_preserved(self):
        self.assertIn('operation:@"notify"', CART)
        self.assertIn('notify_me_loading', CELL)
        self.assertIn('moving_to_cart', CELL)
        self.assertIn('UIAccessibilityIsReduceMotionEnabled()', CART)
        self.assertIn('semanticAttributeForCurrentLanguage', CART)


    def test_move_waits_for_remote_cart_sync_before_removing_saved_item(self):
        move = section(CART, '- (void)pp_moveSavedForLaterItemToCart:(CartItem *)item\n{', '- (void)pp_moveCartItemToSavedForLater:')
        self.assertIn('addItemAndWaitForSync:resolvedItem', move)
        self.assertNotIn('addItem:resolvedItem', move)
        self.assertLess(move.index('addItemAndWaitForSync:resolvedItem'), move.index('removeItem:item'))
        self.assertIn('addItemAndWaitForSync:(CartItem *)item\npresentingViewController:', CART_MANAGER_HEADER)
        self.assertIn('PPCartCompleteAdd(completion, success, NO)', CART_MANAGER)

    def test_network_wait_does_not_disable_the_entire_cart(self):
        move = section(CART, '- (void)pp_moveSavedForLaterItemToCart:(CartItem *)item\n{', '- (void)pp_moveCartItemToSavedForLater:')
        self.assertNotIn('self.cartTableView.userInteractionEnabled = NO', move)
        self.assertNotIn('self.isPerformingTableMutation = YES', move)
        self.assertIn('setSavedForLaterPendingItemID:item.itemID operation:@"move"', move)

    def test_transfer_snapshot_keeps_resting_appearance_and_reanchors_after_sync(self):
        move = section(CART, '- (void)pp_moveSavedForLaterItemToCart:(CartItem *)item\n{', '- (void)pp_moveCartItemToSavedForLater:')
        snapshot_index = move.index('pp_snapshotForSourceView:sourceView')
        pending_index = move.index('setSavedForLaterPendingItemID:item.itemID operation:@"move"')
        sync_index = move.index('addItemAndWaitForSync:resolvedItem')
        reanchor_index = move.index('transferSnapshot.frame =')
        remove_index = move.index('removeItem:item', reanchor_index)
        self.assertLess(snapshot_index, pending_index)
        self.assertLess(pending_index, sync_index)
        self.assertLess(sync_index, reanchor_index)
        self.assertLess(reanchor_index, remove_index)

    def test_successful_cart_write_finishes_saved_removal_after_controller_dismissal(self):
        move = section(CART, '- (void)pp_moveSavedForLaterItemToCart:(CartItem *)item\n{', '- (void)pp_moveCartItemToSavedForLater:')
        dismissed_branch = move.split('if (!operationSelf)', 1)[1]
        self.assertIn('removeItem:item completion:nil', dismissed_branch)
        self.assertIn('The cart write is confirmed', move)

    def test_saved_move_keeps_scroll_enabled_during_resolution_and_remote_sync(self):
        move = section(CART, '- (void)pp_moveSavedForLaterItemToCart:(CartItem *)item\n{', '- (void)pp_moveCartItemToSavedForLater:')
        self.assertNotIn('scrollEnabled = NO', move)
        self.assertNotIn('userInteractionEnabled = NO', move)

    def test_move_uses_variant_aware_cart_line_identity(self):
        move = section(CART, '- (void)pp_moveSavedForLaterItemToCart:(CartItem *)item\n{', '- (void)pp_moveCartItemToSavedForLater:')
        self.assertIn('pp_cartRowForItem:resolvedItem', move)
        for start, end in (
            ('- (void)pp_presentGridSavedMoveForItem:', '- (void)pp_presentSuccessfulSavedMoveForItem:'),
            ('- (void)pp_presentSuccessfulSavedMoveForItem:', '- (void)pp_presentPartialSavedMoveForItem:'),
            ('- (void)pp_presentPartialSavedMoveForItem:', '- (void)pp_finishSuccessfulSavedForLaterRemovalForItemID:'),
        ):
            self.assertIn('pp_cartRowForItem:item', section(CART, start, end))

    def test_sync_notifications_cannot_rebuild_saved_grid_during_pending_move(self):
        refresh = section(CART, '- (void)updateViewFromSync', '- (BOOL)pp_refreshVisibleActiveCartRows')
        self.assertIn('pendingSavedForLaterOperation isEqualToString:@"move"', refresh)
        move_guard = refresh.split('pendingSavedForLaterOperation isEqualToString:@"move"', 1)[1].split(
            '\n    if (self.pendingQuantitySyncReloadSkips', 1
        )[0]
        self.assertNotIn('[self.cartTableView reloadData]', move_guard)
        self.assertNotIn('pp_refreshVisibleActiveCartRows', move_guard)
        self.assertNotIn('[self updateTotalLabel]', move_guard)

    def test_table_lock_is_limited_to_confirmed_transfer_choreography(self):
        for start, end in (
            ('- (void)pp_presentSuccessfulSavedMoveForItem:', '- (void)pp_presentPartialSavedMoveForItem:'),
            ('- (void)pp_presentPartialSavedMoveForItem:', '- (void)pp_finishSuccessfulSavedForLaterRemovalForItemID:'),
        ):
            body = section(CART, start, end)
            self.assertIn('self.isPerformingTableMutation = YES', body)
            self.assertIn('self.cartTableView.scrollEnabled = NO', body)
            self.assertNotIn('self.cartTableView.userInteractionEnabled = NO', body)

    def test_saved_move_notification_cannot_reload_cart_before_targeted_transfer(self):
        footer = section(CART, '- (void)pp_updateSavedForLaterFooter', '- (void)pp_updateSummaryPresentationHeightIfNeeded')
        guard = footer.find('pendingSavedForLaterOperation isEqualToString:@"move"')
        self.assertGreaterEqual(guard, 0, 'Saved-for-later listener must defer during a move')
        self.assertLess(guard, footer.find('NSArray *saved'))

    def test_transfer_snapshot_has_a_real_render_fallback(self):
        snapshot = section(CART, '- (UIView *)pp_snapshotForSourceView:', '- (void)pp_runSavedDockMorph')
        self.assertIn('UIGraphicsImageRenderer', snapshot)
        self.assertIn('drawViewHierarchyInRect', snapshot)

    def test_transfer_targets_cart_product_image_and_scales_into_it(self):
        target = section(CART, '- (CGRect)pp_controllerFrameForCartRow:', '- (void)pp_replaceSavedRowAtIndexPath:')
        self.assertIn('itemImageView', target)
        animation = section(CART, '- (void)pp_animateTransferSnapshot:', '- (CGRect)pp_controllerFrameForCartRow:')
        self.assertIn('targetFrame.size.width', animation)
        self.assertNotIn('CGAffineTransformMakeScale(0.88, 0.88)', animation)


    def test_grid_pending_state_refresh_does_not_depend_on_removed_item_index_path(self):
        refresh = section(CART, '- (void)pp_refreshVisibleSavedItemID:', '- (void)pp_animateTransferSnapshot:')
        self.assertLess(refresh.index('if ([self pp_savedForLaterGridMode])'), refresh.index('pp_indexPathForSavedForLaterItemID'))
        self.assertIn('setPendingItemID:self.pendingSavedForLaterItemID', refresh)

    def test_pending_state_blocks_sibling_actions_until_transfer_finishes(self):
        for start, end in (
            ('- (void)pp_presentGridSavedMoveForItem:', '- (void)pp_presentSuccessfulSavedMoveForItem:'),
            ('- (void)pp_presentSuccessfulSavedMoveForItem:', '- (void)pp_presentPartialSavedMoveForItem:'),
            ('- (void)pp_presentPartialSavedMoveForItem:', '- (void)pp_finishSuccessfulSavedForLaterRemovalForItemID:'),
        ):
            self.assertNotIn('self.pendingSavedForLaterItemID = nil', section(CART, start, end))
        finish = section(CART, '- (void)pp_finishSavedForLaterMoveFeedback', '- (void)pp_finishSavedForLaterArrivalAtRow:')
        self.assertIn('pp_clearSavedForLaterPendingStateAndReload', finish)

    def test_no_second_saved_action_can_start_during_transfer_animation(self):
        move = section(CART, '- (void)pp_moveSavedForLaterItemToCart:(CartItem *)item\n{', '- (void)pp_moveCartItemToSavedForLater:')
        remove = section(CART, '- (void)pp_confirmRemoveSavedForLaterItem:', '- (void)pp_moveSavedForLaterItemToCart:')
        self.assertIn('self.isPerformingTableMutation', move)
        self.assertIn('self.isPerformingTableMutation', remove)
        self.assertIn('pendingSavedForLaterItemID.length > 0', remove)

    def test_reduce_motion_skips_saved_dock_badge_scale_transition(self):
        arrival = section(CART, '- (void)pp_finishSavedForLaterArrivalAtRow:', '- (void)pp_presentGridSavedMoveForItem:')
        self.assertIn('if (UIAccessibilityIsReduceMotionEnabled())', arrival)
        self.assertIn('configureWithSavedCount:savedCount expanded:YES', arrival)
        self.assertIn('UIView transitionWithView:dockCell.countBadgeLabel', arrival)


if __name__ == '__main__':
    unittest.main(verbosity=2)
