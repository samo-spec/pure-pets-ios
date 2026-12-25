#!/usr/bin/env python3
"""Source-contract regression checks; not native runtime tests."""
from pathlib import Path
import re
import json
import unittest

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "Pure Pets/MainApp"
MANAGER = (APP / "Accessories/AccessFiles/PPStoreBranchInventoryManager.m").read_text()
MODEL = (APP / "Accessories/AccessFiles/PetAccessory.m").read_text()
CART = (APP / "PAYMENTS/Manager/Cart/CartManager.m").read_text()
INFRA = ROOT.parent / "Pure Pets Infra"

class ConsumerStockProjectionContract(unittest.TestCase):
    def test_listener_queries_only_public_catalogue(self):
        self.assertNotIn('collectionWithPath:@"branchInventory"', MANAGER)
        self.assertIn('collectionWithPath:@"petAccessories"', MANAGER)
        self.assertIn('queryWhereField:@"storeBranchId" isEqualTo:trimmed', MANAGER)
        self.assertIn('queryWhereField:@"ownerID" isEqualTo:PPConsumerStockOfficialOwnerID', MANAGER)
        constants = (INFRA / "functions/constants.js").read_text()
        official = re.search(r'const PURE_PETS_OFFICIAL_USER_ID = "([^"]+)"', constants).group(1)
        self.assertIn('PPConsumerStockOfficialOwnerID = @"' + official + '"', MANAGER)

    def test_stale_branch_callback_and_unconfirmed_snapshot_are_rejected(self):
        self.assertIn("generation != strongSelf.listenerGeneration", MANAGER)
        self.assertIn("self.listenerGeneration += 1", MANAGER)
        self.assertIn("snapshot.metadata.isFromCache || snapshot.metadata.hasPendingWrites", MANAGER)
        self.assertIn("[self.activeBranchId isEqualToString:currentBranch]", MANAGER)
        self.assertIn("[self.inventoryMap removeAllObjects]", MANAGER)
        self.assertLess(MANAGER.index("strongSelf.inventoryMap = newMap"), MANAGER.rindex("postNotificationName:PPStoreBranchInventoryDidUpdateNotification"))

    def test_listener_mirrors_server_projection_eligibility(self):
        for token in [
            "accessKind != 1 && accessKind != 2 && accessKind != 4",
            'ownerType"] isEqual:@"partner"',
            'source"] isEqual:@"provider_marketplace"',
            'variantIsArchived',
            'INDIVIDUAL_TRACKED',
            'inventoryTrackingPolicy',
            '![trackingPolicy isEqual:@"lot"]',
        ]:
            self.assertIn(token, MANAGER)
        for excluded_token in [
            '[data[@"isVariant"] boolValue]',
            'data[@"productFamilyId"]',
            'data[@"variantSchemaVersion"]',
        ]:
            self.assertNotIn(excluded_token, MANAGER)

    def test_stale_catalogue_projection_cannot_leak_across_branches(self):
        header = (APP / "Accessories/AccessFiles/PetAccessory.h").read_text()
        model = (APP / "Accessories/AccessFiles/PetAccessory.m").read_text()
        self.assertIn("NSString *storeBranchId", header)
        self.assertIn('PPAccessoryStringValueForKeys(dict, @[@"storeBranchId"])', model)
        self.assertIn("pp_isBranchProjectionUnavailableForCurrentBranch", model)
        self.assertIn("if ([self pp_isBranchProjectionUnavailableForCurrentBranch]) return 0;", model)
        self.assertIn("!inventoryManager.isListening", model)
        self.assertIn("!inventoryManager.isServerConfirmed", model)
        self.assertIn("inventoryManager.isServerConfirmed", model)
        self.assertIn("inventoryManager.activeBranchId", model)
        self.assertIn("inventoryManager.isServerConfirmed", CART)
        self.assertIn("copy.storeBranchId = [source.storeBranchId copy]", model)
        self.assertIn("accessory.storeBranchId.length > 0", CART)
        serializer = model.split("- (NSDictionary *)toFirestoreDictionary", 1)[1].split("\n}", 1)[0]
        self.assertNotIn('@"storeBranchId"', serializer)

    def test_public_projection_contains_no_operational_fields(self):
        projection = MANAGER.split("NSDictionary *projection = @{", 1)[1].split("};", 1)[0]
        self.assertEqual(set(re.findall(r'@"([^"]+)"\s*:', projection)),
                         {"branchId", "productId", "quantity", "availableQuantity", "noStock"})
        self.assertIn("unavailable ? 0 : quantity", projection)
        self.assertIn('@"noStock", @"isBlocked", @"isDeleted", @"isDisabled"', MANAGER)

    def test_store_branch_projection_marker_is_server_owned_in_rules(self):
        rules = (INFRA / "firestore.rules").read_text()
        create_guard = rules.split("function clientDoesNotClaimServerInventoryFields()", 1)[1].split("function boundedCatalogNumber", 1)[0]
        update_guard = rules.split("function doesNotChangeServerVariantFields()", 1)[1].split("function changesProtectedLivePetInventoryFields", 1)[0]
        self.assertIn("'storeBranchId'", create_guard)
        self.assertIn("'storeBranchId'", update_guard)
        catalog_block = rules.split("match /petAccessories/{itemID}", 1)[1].split("match /serviceOffers", 1)[0]
        update_rule = catalog_block.split("allow update: if ('storeBranchId' in request.resource.data)", 1)[1].split("allow delete:", 1)[0]
        self.assertIn("('storeBranchId' in request.resource.data)", catalog_block)
        self.assertIn("? false", update_rule)
        self.assertIn("catalogUpdateAllowedAfterProjectionGuard()", update_rule)
        self.assertIn("storeBranchId", (INFRA / "functions/tests/consumerStockProjectionRead.rules.test.js").read_text())

    def test_branch_owner_query_has_explicit_composite_index(self):
        index_file = INFRA / "firestore/indexes.json"
        indexes = json.loads(index_file.read_text())["indexes"]
        self.assertTrue(any(
            item.get("collectionGroup") == "petAccessories"
            and {"ownerID", "storeBranchId"}.issubset(
                {field.get("fieldPath") for field in item.get("fields", [])}
            )
            for item in indexes
        ), "customer stock listener must have an explicit branch/owner composite index")

    def test_legacy_admin_branch_sync_waits_for_saved_branch_and_config(self):
        admin = (ROOT.parent / "Pure Pets Admin/PurePetsAdmin/BranchSection/PPBranchEditorViewController.m").read_text()
        execute_save = admin.split("- (void)executeSave:", 1)[1].split("- (void)pp_completeBranchSave:", 1)[0]
        helper = admin.split("- (void)pp_completeBranchSave:", 1)[1].split("- (void)handleSaveCompletion:", 1)[0]
        self.assertNotIn("syncConsumerBranchStock", execute_save)
        self.assertIn("pp_completeBranchSave:error", execute_save)
        self.assertLess(helper.index("[configRef setData:"), helper.index("HTTPSCallableWithName:@\"syncConsumerBranchStock\""))
        self.assertIn("if (saveError)", helper)
        self.assertIn("pp_markPersistedBranchForRetryWithID:branchID", helper)
        self.assertIn("savedBranch.branchID = branchID", admin)

    def test_prices_stay_on_catalogue(self):
        body = MODEL.split("- (NSNumber *)calculateFinalPrice", 1)[1].split("- (NSInteger)quantity", 1)[0]
        self.assertIn("effectiveBasePrice = self.price", body)
        self.assertNotIn("sellingPriceForProductId", body)
        self.assertNotIn("sellingPriceForProductId", CART)

    def test_checkout_validates_branch_stock_on_both_payment_paths(self):
        qib = (INFRA / "functions/qibPayment.js").read_text()
        self.assertIn("function validateConsumerBranchStockForCheckout", qib)
        for start, end in [
            ("function stageInventoryDeduction(", "function orderInventoryDeductionApplies("),
            ("function stageInventoryReservation(", "function stageReservationConsumption("),
        ]:
            block = qib.split(start, 1)[1].split(end, 1)[0]
            self.assertIn("validateConsumerBranchStockForCheckout(", block)

    def test_cart_revalidates_all_items_after_confirmed_branch_snapshot(self):
        revalidate = CART.split("- (void)revalidateCartItemsWithCompletion:", 1)[1].split("- (void)dealloc", 1)[0]
        self.assertIn("!invMgr.isServerConfirmed", revalidate)
        self.assertIn("[self pp_stockLimitForItem:item existingItem:item]", revalidate)
        self.assertNotIn("if (record)", revalidate)
        self.assertIn("PPStoreBranchInventoryDidUpdateNotification", MANAGER)

    def test_cart_honors_no_stock_and_uses_existing_mutation_pipeline(self):
        method = CART.split("- (NSInteger)pp_stockLimitForItem:", 1)[1].split("- (NSMutableDictionary *)pp_firestorePayloadForItem:", 1)[0]
        self.assertIn("accessory.isBlocked || accessory.isDeleted || accessory.isDisabled", method)
        self.assertIn("record.noStock ? 0", method)
        revalidate = CART.split("- (void)revalidateCartItemsWithCompletion:", 1)[1]
        self.assertIn("[self updateQuantity:clampedQty forItem:item completion:nil]", revalidate)
        self.assertNotIn("item.quantity = clampedQty", revalidate)

if __name__ == "__main__":
    unittest.main(verbosity=2)
