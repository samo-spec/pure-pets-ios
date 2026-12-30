//
//  CartManager.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 03/02/2026.
//
#import "CartManager.h"
#import "PetAccessoryManager.h"
#import "PPStoreBranchManager.h"
#import "PPStoreBranchInventoryManager.h"
#import "PPCartCalculator.h"
#import "PPFirestoreErrorNotifier.h"
#import "PPAlertHelper.h"
#import <UIKit/UIKit.h>
#import <math.h>
@import FirebaseAuth;

NSString * const kCartStoreBranchChangedNotification = @"kCartStoreBranchChangedNotification";

// One in-flight write per exact cart line. Later taps update desiredQuantity;
// only a settled failure may restore the last server-confirmed quantity.
@interface PPCartQuantityMutation : NSObject
@property (nonatomic, strong) CartItem *item;
@property (nonatomic, copy) NSString *userID;
@property (nonatomic, assign) NSInteger confirmedQuantity;
@property (nonatomic, assign) NSInteger desiredQuantity;
@property (nonatomic, assign) NSUInteger revision;
@property (nonatomic, assign) BOOL writeInFlight;
@property (nonatomic, strong) NSMutableArray *completions;
@end

@implementation PPCartQuantityMutation
@end

@interface CartManager()
@property (nonatomic, strong) CartItem *lastRemovedItem;
@property (nonatomic, assign) NSInteger lastRemovedIndex;
@property (nonatomic, assign, readwrite) BOOL isLocked;
@property (nonatomic, assign, readwrite) double deliveryFee;
@property (nonatomic, assign, readwrite) BOOL cashOnDeliveryEnabled;
@property (nonatomic, assign, readwrite) BOOL onlinePaymentEnabled;
@property (nonatomic, assign, readwrite) BOOL applePayEnabled;
@property (nonatomic, assign, readwrite) BOOL ooredooMoneyEnabled;
@property (nonatomic, assign, readwrite) BOOL napsEnabled;
@property (nonatomic, assign, readwrite) BOOL allowMultiProviderCart;
@property (nonatomic, strong, nullable) id<FIRListenerRegistration> cartListener;
@property (nonatomic, strong, nullable) id<FIRListenerRegistration> pricingListener;
@property (nonatomic, strong) NSMutableSet<NSString *> *pendingSyncItemKeys;
@property (nonatomic, strong) NSMutableSet<NSString *> *pendingDeletedItemKeys;
@property (nonatomic, strong) NSMutableDictionary<NSString *, PPCartQuantityMutation *> *quantityMutations;
@property (nonatomic, assign) NSUInteger cartListenerGeneration;
@property (nonatomic, assign) BOOL isRefreshingCartStock;
@property (nonatomic, assign) BOOL pendingForcedStockRefresh;
@property (nonatomic, strong) NSMutableArray<void (^)(BOOL)> *stockRefreshCompletions;
@property (nonatomic, assign) NSTimeInterval lastStockRefreshTimestamp;
@property (nonatomic, copy) NSString *lastValidatedBranchId;

- (BOOL)pp_addItem:(CartItem *)item
    syncCompletion:(void (^ _Nullable)(BOOL success))syncCompletion;
- (void)pp_syncCartItemToFirestore:(CartItem *)item
                        completion:(void (^ _Nullable)(BOOL success))completion;
- (void)clearCartAndSyncToFirestoreWithCompletion:(void (^ _Nullable)(BOOL success))completion
                                 postNotification:(BOOL)postNotification;
- (void)pp_flushQuantityMutation:(PPCartQuantityMutation *)mutation forKey:(NSString *)cartKey;
- (void)pp_finishQuantityMutation:(PPCartQuantityMutation *)mutation forKey:(NSString *)cartKey success:(BOOL)success;
- (void)pp_cancelQuantityMutations;

@end

@interface PPCartAddProjection ()

@property (nonatomic, assign, readwrite) NSInteger addedQuantity;
@property (nonatomic, assign, readwrite) NSInteger totalUnits;
@property (nonatomic, assign, readwrite) double selectionSubtotal;
@property (nonatomic, assign, readwrite) double projectedSubtotal;
@property (nonatomic, assign, readwrite) BOOL requiresProviderSwitch;

- (instancetype)initWithAddedQuantity:(NSInteger)addedQuantity
                           totalUnits:(NSInteger)totalUnits
                  selectionSubtotal:(double)selectionSubtotal
                  projectedSubtotal:(double)projectedSubtotal
              requiresProviderSwitch:(BOOL)requiresProviderSwitch;

@end

@implementation PPCartAddProjection

- (instancetype)initWithAddedQuantity:(NSInteger)addedQuantity
                           totalUnits:(NSInteger)totalUnits
                  selectionSubtotal:(double)selectionSubtotal
                  projectedSubtotal:(double)projectedSubtotal
              requiresProviderSwitch:(BOOL)requiresProviderSwitch
{
    self = [super init];
    if (self) {
        _addedQuantity = MAX(addedQuantity, 0);
        _totalUnits = MAX(totalUnits, 0);
        _selectionSubtotal = MAX(selectionSubtotal, 0.0);
        _projectedSubtotal = MAX(projectedSubtotal, 0.0);
        _requiresProviderSwitch = requiresProviderSwitch;
    }
    return self;
}

@end

@implementation CartManager

- (instancetype)init
{
    self = [super init];
    if (self) {
        _deliveryFee = 22.0;
        _cashOnDeliveryEnabled = YES;
        _onlinePaymentEnabled = YES;
        _applePayEnabled = YES;
        _ooredooMoneyEnabled = YES;
        _napsEnabled = YES;
        _allowMultiProviderCart = NO;
        _pendingSyncItemKeys = [NSMutableSet set];
        _pendingDeletedItemKeys = [NSMutableSet set];
        _quantityMutations = [NSMutableDictionary dictionary];
        _stockRefreshCompletions = [NSMutableArray array];
        _lastValidatedBranchId = @"";
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(pp_handleAppDidBecomeActiveNotification:)
                                                     name:UIApplicationDidBecomeActiveNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(pp_handleStoreBranchDidChangeNotification:)
                                                     name:PPStoreBranchDidChangeNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(pp_handleStoreBranchInventoryDidUpdateNotification:)
                                                     name:PPStoreBranchInventoryDidUpdateNotification
                                                   object:nil];
        [self refreshPricingConfiguration];
    }
    return self;
}

static NSString *PPCartPricingTrimmedString(id value)
{
    if (![value isKindOfClass:NSString.class]) return @"";
    return [(NSString *)value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static BOOL PPCartIsValidDocumentID(NSString * _Nullable value)
{
    if (![value isKindOfClass:NSString.class]) return NO;
    NSString *trimmed = [value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return trimmed.length > 0 &&
        ![trimmed isEqualToString:@"."] &&
        ![trimmed isEqualToString:@".."] &&
        ![trimmed containsString:@"/"];
}

static double PPCartNormalizedDeliveryFee(id value, double fallback)
{
    if ([value respondsToSelector:@selector(doubleValue)]) {
        double candidate = [value doubleValue];
        if (isfinite(candidate) && candidate >= 0.0) {
            return round(candidate * 100.0) / 100.0;
        }
    }
    return MAX(0.0, fallback);
}

static BOOL PPCartBoolOrDefault(id value, BOOL fallback)
{
    if ([value isKindOfClass:NSNumber.class]) {
        return [(NSNumber *)value boolValue];
    }
    NSString *stringValue = [[PPCartPricingTrimmedString(value) lowercaseString] copy];
    if ([stringValue isEqualToString:@"true"] ||
        [stringValue isEqualToString:@"1"] ||
        [stringValue isEqualToString:@"yes"]) {
        return YES;
    }
    if ([stringValue isEqualToString:@"false"] ||
        [stringValue isEqualToString:@"0"] ||
        [stringValue isEqualToString:@"no"]) {
        return NO;
    }
    return fallback;
}

static void PPCartCompleteAdd(PPCartAddItemCompletion completion, BOOL success, BOOL didCancel)
{
    if (!completion) { return; }
    if ([NSThread isMainThread]) {
        completion(success, didCancel);
    } else {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(success, didCancel);
        });
    }
}

static void PPCartCompleteSync(void (^completion)(BOOL success), BOOL success)
{
    if (!completion) { return; }
    if ([NSThread isMainThread]) {
        completion(success);
    } else {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(success);
        });
    }
}

static CartItem *PPCartCopyItem(CartItem *source)
{
    if (![source isKindOfClass:CartItem.class]) { return nil; }
    CartItem *copy = [CartItem new];
    copy.itemID = source.itemID ?: @"";
    copy.nameAr = source.nameAr;
    copy.nameEn = source.nameEn;
    if (copy.nameAr.length == 0 && copy.nameEn.length == 0 && source.name.length > 0) {
        copy.name = source.name;
    }
    copy.quantity = source.quantity;
    copy.stockQuantity = source.stockQuantity;
    copy.price = source.price;
    copy.originalPrice = source.originalPrice;
    copy.imageURL = source.imageURL ?: @"";
    copy.providerID = source.providerID ?: @"";
    copy.type = source.type ?: @"";
    copy.size = source.size ?: @"";
    copy.sellableUnitId = source.sellableUnitId ?: @"";
    copy.variantId = source.variantId ?: @"";
    copy.variantCombinationKey = source.variantCombinationKey ?: @"";
    copy.productFamilyId = source.productFamilyId ?: @"";
    copy.sku = source.sku ?: @"";
    copy.barcode = source.barcode ?: @"";
    copy.isVariant = source.isVariant;
    copy.selectedOptions = [source.selectedOptions copy];
    copy.selectedOptionsSnapshot = [source.selectedOptionsSnapshot copy];
    copy.optionsSummary = source.optionsSummary ?: @"";
    return copy;
}

static void PPCartMergeVariantMetadata(CartItem *source, CartItem *target)
{
    if (![source.itemID isEqualToString:target.itemID]) { return; }
    if (source.nameAr.length > 0 && target.nameAr.length == 0) { target.nameAr = source.nameAr; }
    if (source.nameEn.length > 0 && target.nameEn.length == 0) { target.nameEn = source.nameEn; }
    if (source.productFamilyId.length > 0) { target.productFamilyId = source.productFamilyId; }
    if (source.sellableUnitId.length > 0) { target.sellableUnitId = source.sellableUnitId; }
    if (source.variantId.length > 0) { target.variantId = source.variantId; }
    if (source.variantCombinationKey.length > 0) { target.variantCombinationKey = source.variantCombinationKey; }
    if (source.sku.length > 0) { target.sku = source.sku; }
    if (source.barcode.length > 0) { target.barcode = source.barcode; }
    if (source.selectedOptions.count > 0) { target.selectedOptions = [source.selectedOptions copy]; }
    if (source.selectedOptionsSnapshot.count > 0) { target.selectedOptionsSnapshot = [source.selectedOptionsSnapshot copy]; }
    if (source.optionsSummary.length > 0) { target.optionsSummary = source.optionsSummary; }
    target.isVariant = target.isVariant || source.isVariant;
}

- (void)pp_handleAppDidBecomeActiveNotification:(NSNotification *)notification
{
    (void)notification;
    [self refreshPricingConfiguration];
}

- (void)refreshPricingConfiguration
{
    if (self.pricingListener) {
        return;
    }
    FIRDocumentReference *settingsRef = [[[FIRFirestore firestore] collectionWithPath:@"CommerceConfig"]
                                         documentWithPath:@"payments"];
    __weak typeof(self) weakSelf = self;
    self.pricingListener = [settingsRef addSnapshotListener:^(FIRDocumentSnapshot * _Nullable snapshot, NSError * _Nullable error) {
        if (error) {
            NSLog(@"[Cart] ⚠️ Pricing config live listen failed: %@", error.localizedDescription);
            [PPFirestoreErrorNotifier postError:error context:PPFirestoreContextCartPricingFetch];
            return;
        }
        NSDictionary *data = [snapshot.data isKindOfClass:NSDictionary.class] ? snapshot.data : @{};
        [weakSelf pp_applyPricingConfiguration:data];
    }];
}

- (void)pp_applyPricingConfiguration:(NSDictionary *)data
{
    double nextDeliveryFee = PPCartNormalizedDeliveryFee(data[@"deliveryFee"], self.deliveryFee > 0.0 ? self.deliveryFee : 22.0);
    BOOL nextCashEnabled = PPCartBoolOrDefault(data[@"cashOnDeliveryEnabled"], YES);
    BOOL nextOnlineEnabled = PPCartBoolOrDefault(data[@"onlinePaymentEnabled"], YES);
    BOOL nextAppleEnabled = PPCartBoolOrDefault(data[@"applePayEnabled"], YES);
    BOOL nextOoredooEnabled = PPCartBoolOrDefault(data[@"ooredooMoneyEnabled"], YES);
    BOOL nextNapsEnabled = PPCartBoolOrDefault(data[@"napsEnabled"], YES);
    BOOL nextAllowMultiProviderCart = PPCartBoolOrDefault(data[@"allowMultiProviderCart"], NO);

    BOOL changed = (fabs(self.deliveryFee - nextDeliveryFee) > 0.009) ||
                   (self.cashOnDeliveryEnabled != nextCashEnabled) ||
                   (self.onlinePaymentEnabled != nextOnlineEnabled) ||
                   (self.applePayEnabled != nextAppleEnabled) ||
                   (self.ooredooMoneyEnabled != nextOoredooEnabled) ||
                   (self.napsEnabled != nextNapsEnabled) ||
                   (self.allowMultiProviderCart != nextAllowMultiProviderCart);

    self.deliveryFee = nextDeliveryFee;
    self.cashOnDeliveryEnabled = nextCashEnabled;
    self.onlinePaymentEnabled = nextOnlineEnabled;
    self.applePayEnabled = nextAppleEnabled;
    self.ooredooMoneyEnabled = nextOoredooEnabled;
    self.napsEnabled = nextNapsEnabled;
    self.allowMultiProviderCart = nextAllowMultiProviderCart;

    if (changed) {
        [[NSNotificationCenter defaultCenter] postNotificationName:kCartPricingConfigurationDidChangeNotification object:nil];
        [[NSNotificationCenter defaultCenter] postNotificationName:kCartUpdatedNotification object:nil];
    }
}

- (double)pp_checkoutShippingFeeForItems:(nullable NSArray<CartItem *> *)items
{
    return items.count == 0 ? 0.0 : MAX(0.0, self.deliveryFee);
}

- (double)pp_currentCheckoutShippingFee
{
    return [self pp_checkoutShippingFeeForItems:self.cartItems];
}

- (void)fetchLatestPricingConfigurationWithCompletion:(void (^ _Nullable)(double deliveryFee, NSError * _Nullable error))completion
{
    FIRDocumentReference *settingsRef = [[[FIRFirestore firestore] collectionWithPath:@"CommerceConfig"]
                                         documentWithPath:@"payments"];
    __weak typeof(self) weakSelf = self;
    [settingsRef getDocumentWithCompletion:^(FIRDocumentSnapshot * _Nullable snapshot, NSError * _Nullable error) {
        if (error) {
            NSLog(@"[Cart] ⚠️ Pricing config refresh failed: %@", error.localizedDescription);
            if (completion) {
                completion(weakSelf ? weakSelf.deliveryFee : 0.0, error);
            }
            return;
        }
        NSDictionary *data = [snapshot.data isKindOfClass:NSDictionary.class] ? snapshot.data : @{};
        [weakSelf pp_applyPricingConfiguration:data];
        if (completion) {
            completion(weakSelf ? weakSelf.deliveryFee : 0.0, nil);
        }
    }];
}

- (NSString *)pp_cartKeyForItem:(CartItem *)item
{
    if (!item || item.itemID.length == 0) return @"";
    if (item.variantCombinationKey.length > 0) {
        return [NSString stringWithFormat:@"%@#%@", item.itemID, item.variantCombinationKey];
    }
    return item.itemID;
}

- (BOOL)isSyncPendingForItem:(CartItem *)item
{
    if (!item) return NO;
    NSString *key = [self pp_cartKeyForItem:item];
    @synchronized (self.pendingSyncItemKeys) {
        return [self.pendingSyncItemKeys containsObject:key];
    }
}

- (BOOL)hasPendingSyncOperations
{
    @synchronized (self.pendingSyncItemKeys) {
        if (self.pendingSyncItemKeys.count > 0) return YES;
    }
    @synchronized (self.pendingDeletedItemKeys) {
        return self.pendingDeletedItemKeys.count > 0;
    }
}

- (NSInteger)availableQuantityForItem:(CartItem *)item
{
    return [self pp_stockLimitForItem:item existingItem:[self pp_existingItemMatching:item]];
}

- (BOOL)isQuantityUpdatePendingForItem:(CartItem *)item
{
    return self.quantityMutations[[self pp_cartKeyForItem:item]] != nil;
}

- (BOOL)pp_areCartItems:(NSArray<CartItem *> *)first equalTo:(NSArray<CartItem *> *)second
{
    if (first == second) return YES;
    if (first.count != second.count) return NO;

    NSMutableDictionary<NSString *, CartItem *> *map = [NSMutableDictionary dictionaryWithCapacity:first.count];
    for (CartItem *item in first) {
        NSString *key = [self pp_cartKeyForItem:item];
        if (key.length > 0) map[key] = item;
    }
    for (CartItem *b in second) {
        NSString *key = [self pp_cartKeyForItem:b];
        CartItem *a = map[key];
        if (!a) return NO;
        if (a.quantity != b.quantity) return NO;
        if (fabs(a.price - b.price) > 0.001) return NO;
    }
    return YES;
}


+ (instancetype)sharedManager {
    static CartManager *shared;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[CartManager alloc] init];
        shared.cartItems = [NSMutableArray array];
        [shared loadCart];
    });
    return shared;
}

- (NSInteger)quantityForAccessory:(PetAccessory *)accessory {
    if (!accessory) return 0;
    CartItem *existing = nil;
    if (accessory.accessoryID.length > 0) {
        existing = [self getCartItemForItemID:accessory.accessoryID];
    }
    if (!existing && accessory.accessoryID.length > 0) {
        existing = [self getCartItemForItemID:accessory.accessoryID];
    }
    return existing ? existing.quantity : 0;
}


- (CartItem *)pp_existingItemForID:(NSString *)itemID
{
    if (itemID.length == 0) return nil;
    for (CartItem *existing in self.cartItems) {
        if ([existing.itemID isEqualToString:itemID]) {
            return existing;
        }
    }
    return nil;
}

- (CartItem *)pp_existingItemMatching:(CartItem *)item
{
    if (!item || item.itemID.length == 0) return nil;
    for (CartItem *existing in self.cartItems) {
        if (![existing.itemID isEqualToString:item.itemID]) {
            continue;
        }
        if (existing.variantCombinationKey.length > 0 && item.variantCombinationKey.length > 0) {
            if ([existing.variantCombinationKey isEqualToString:item.variantCombinationKey]) {
                return existing;
            }
            continue;
        }
        return existing;
    }
    return nil;
}

- (NSInteger)pp_stockLimitForItem:(CartItem *)item existingItem:(CartItem *)existingItem
{
    // Both sources are customer catalogue data. Keep explicit catalogue
    // restrictions authoritative even when a fresh branch projection exists.
    PetAccessory *accessory = [[PetAccessoryManager sharedManager] getAccessoryID:item.itemID];
    if (accessory && (accessory.isBlocked || accessory.isDeleted || accessory.isDisabled)) return 0;
    PPStoreBranchInventoryManager *inventoryManager = [PPStoreBranchInventoryManager sharedManager];
    PPStoreBranchInventoryRecord *record = [inventoryManager inventoryRecordForProductId:item.itemID];
    if (record) return record.noStock ? 0 : MAX(0, record.availableQuantity);

    // A stale catalogue projection from another branch is not a stock hint.
    NSString *activeBranchID = [PPStoreBranchManager sharedManager].currentBranchId ?: @"";
    if (accessory.storeBranchId.length > 0) {
        if (activeBranchID.length == 0 ||
            ![accessory.storeBranchId isEqualToString:activeBranchID] ||
            !inventoryManager.isListening ||
            !inventoryManager.isServerConfirmed ||
            ![inventoryManager.activeBranchId isEqualToString:activeBranchID]) {
            return 0;
        }
        // A server-confirmed projection with no matching record is unavailable.
        return 0;
    }

    // F-22: fall back to the live catalogue document.
    if (accessory) {
        if (!accessory.isPurchasable) {
            return 0;
        }
        return MAX(0, accessory.quantity);
    }

    // No catalogue document cached. Fall back to the session hint, taking the LOWER
    // of the two when both exist — a second opinion must never widen a ceiling.
    NSInteger hint = NSNotFound;
    if (item.stockQuantity != NSNotFound) {
        hint = MAX(0, item.stockQuantity);
    }
    if (existingItem && existingItem.stockQuantity != NSNotFound) {
        NSInteger existingHint = MAX(0, existingItem.stockQuantity);
        hint = (hint == NSNotFound) ? existingHint : MIN(hint, existingHint);
    }
    return hint;
}

- (NSMutableDictionary *)pp_firestorePayloadForItem:(CartItem *)item quantity:(NSInteger)quantity
{
    NSMutableDictionary *payload = [[item firestoreDictionary] mutableCopy];
    payload[@"quantity"] = @(MAX(quantity, 0));
    payload[@"qty"] = @(MAX(quantity, 0));
    return payload;
}

- (void)pp_syncCartItemToFirestore:(CartItem *)item
                        completion:(void (^ _Nullable)(BOOL success))completion
{
    if (!UserManager.sharedManager.isUserLoggedIn) {
        PPCartCompleteSync(completion, NO);
        return;
    }
    // U8: Use FIRAuth UID as primary, UserManager as fallback
    NSString *userID = PPCurrentFIRAuthUser.uid;
    if (userID.length == 0) userID = UserManager.sharedManager.currentUser.ID;
    if (!PPCartIsValidDocumentID(userID) || !PPCartIsValidDocumentID(item.itemID)) {
        PPCartCompleteSync(completion, NO);
        return;
    }

    NSString *cartKey = [self pp_cartKeyForItem:item];
    @synchronized (self.pendingSyncItemKeys) {
        if (cartKey.length > 0) [self.pendingSyncItemKeys addObject:cartKey];
    }

    FIRFirestore *db = [FIRFirestore firestore];
    FIRDocumentReference *itemRef = [[[[db collectionWithPath:@"UsersCol"]
                                       documentWithPath:userID]
                                      collectionWithPath:@"cartItems"]
                                     documentWithPath:item.itemID];

    NSMutableDictionary *payload =
        [self pp_firestorePayloadForItem:item quantity:item.quantity];
    __weak typeof(self) weakSelf = self;
    [itemRef setData:payload
               merge:YES
          completion:^(NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (![userID isEqualToString:PPCurrentFIRAuthUser.uid]) {
            PPCartCompleteSync(completion, NO);
            return;
        }
        if (error) {
            NSLog(@"❌ Failed to sync cart item %@: %@",
                  item.itemID, error.localizedDescription);
            [PPFirestoreErrorNotifier postError:error context:PPFirestoreContextCartItemSync];
            // Leave in pendingSyncItemKeys so remote listener won't silently erase it
        } else {
            if (self && cartKey.length > 0 && !self.quantityMutations[cartKey]) {
                @synchronized (self.pendingSyncItemKeys) {
                    [self.pendingSyncItemKeys removeObject:cartKey];
                }
            }
        }
        [[NSNotificationCenter defaultCenter] postNotificationName:kCartUpdatedNotification object:nil];
        PPCartCompleteSync(completion, error == nil);
        });
    }];
}


- (BOOL)addItem:(CartItem *)item
{
    return [self pp_addItem:item syncCompletion:nil];
}

- (BOOL)pp_addItem:(CartItem *)item
    syncCompletion:(void (^)(BOOL success))syncCompletion
{
    if (!UserManager.sharedManager.isUserLoggedIn) { return NO; }
    if (![item isKindOfClass:CartItem.class] || item.itemID.length == 0) { return NO; }
    if (item.quantity <= 0) {
        NSLog(@"[Cart] Reject add: invalid requested quantity for itemID=%@", item.itemID);
        return NO;
    }
    if (item.price < 0.01 || isnan(item.price)) {
        NSLog(@"[Cart] Reject add: invalid price (%.4f) for itemID=%@", item.price, item.itemID);
        return NO;
    }
    if ([self shouldConfirmProviderSwitchForItem:item]) {
        NSLog(@"[Cart] Reject add: provider switch requires user confirmation for itemID=%@", item.itemID);
        return NO;
    }

    @synchronized (self) {
        if (self.isLocked) {
            NSLog(@"[Cart] Reject add: manager is locked for itemID=%@", item.itemID);
            return NO;
        }
        self.isLocked = YES;
    }

    self.lastRemovedItem = nil;
    self.lastRemovedIndex = NSNotFound;

    __block CartItem *itemToSync = nil;
    __block BOOL success = NO;

    @try {
        CartItem *existing = [self pp_existingItemMatching:item];
        if (existing && [self isQuantityUpdatePendingForItem:existing]) return NO;
        NSInteger existingQty = existing ? MAX(existing.quantity, 0) : 0;
        NSInteger stockLimit = [self pp_stockLimitForItem:item existingItem:existing];
        NSInteger increment = item.quantity;

        if (stockLimit == NSNotFound) {
            NSLog(@"[Cart] Reject add: missing/invalid stock for itemID=%@", item.itemID);
            return NO;
        }
        if (stockLimit <= 0) {
            NSLog(@"[Cart] Reject add: stock is 0 for itemID=%@", item.itemID);
            return NO;
        }
        NSInteger availableToAdd = MAX(0, stockLimit - existingQty);
        if (availableToAdd <= 0) {
            NSLog(@"[Cart] Reject add: no remaining stock for itemID=%@", item.itemID);
            return NO;
        }
        increment = MIN(increment, availableToAdd);

        increment = MAX(0, increment);
        if (increment <= 0) {
            return NO;
        }

        if (existing) {
            PPCartMergeVariantMetadata(item, existing);
            existing.quantity += increment;
            if (item.stockQuantity != NSNotFound) {
                existing.stockQuantity = MAX(0, item.stockQuantity);
            } else if (stockLimit != NSNotFound) {
                existing.stockQuantity = stockLimit;
            }
            itemToSync = existing;
        } else {
            item.quantity = increment;
            if (stockLimit != NSNotFound) {
                item.stockQuantity = stockLimit;
            }
            [self.cartItems addObject:item];
            itemToSync = item;
        }

        [self saveCart];
        success = YES;
    }
    @finally {
        self.isLocked = NO;
    }

    if (!success || !itemToSync) {
        return NO;
    }

    [[NSNotificationCenter defaultCenter] postNotificationName:kCartUpdatedNotification object:nil];
    [self pp_syncCartItemToFirestore:itemToSync
                          completion:syncCompletion];
    return YES;
}

- (void)addItemAndWaitForSync:(CartItem *)item
                   completion:(void (^)(BOOL success))completion
{
    CartItem *existingBefore = [self pp_existingItemMatching:item];
    CartItem *existingSnapshot = PPCartCopyItem(existingBefore);

    __weak typeof(self) weakSelf = self;
    BOOL didAdd = [self pp_addItem:item
                    syncCompletion:^(BOOL syncSucceeded) {
        void (^finalizeOnMain)(void) = ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) {
                PPCartCompleteSync(completion, NO);
                return;
            }

            if (!syncSucceeded) {
                CartItem *current = [self pp_existingItemMatching:item];
                if (existingSnapshot) {
                    NSUInteger index = current
                        ? [self.cartItems indexOfObjectIdenticalTo:current]
                        : NSNotFound;
                    if (index != NSNotFound) {
                        self.cartItems[index] = existingSnapshot;
                    } else {
                        [self.cartItems addObject:existingSnapshot];
                    }
                } else if (current) {
                    [self.cartItems removeObjectIdenticalTo:current];
                }
                [self saveCart];
                [[NSNotificationCenter defaultCenter]
                    postNotificationName:kCartUpdatedNotification
                                  object:nil];
            }

            PPCartCompleteSync(completion, syncSucceeded);
        };

        if ([NSThread isMainThread]) {
            finalizeOnMain();
        } else {
            dispatch_async(dispatch_get_main_queue(), finalizeOnMain);
        }
    }];

    if (!didAdd) {
        PPCartCompleteSync(completion, NO);
    }
}

- (BOOL)shouldConfirmProviderSwitchForItem:(CartItem *)item
{
    return [self shouldConfirmProviderSwitchForProviderID:item.providerID];
}

- (BOOL)shouldConfirmProviderSwitchForProviderID:(NSString *)providerID
{
    if (self.allowMultiProviderCart) { return NO; }
    NSString *incomingProviderID = PPCartPricingTrimmedString(providerID);
    if (incomingProviderID.length == 0) { return NO; }

    for (CartItem *existing in self.cartItems) {
        NSString *existingProviderID =
            PPCartPricingTrimmedString(existing.providerID);
        if (existingProviderID.length == 0) { continue; }
        if (![existingProviderID isEqualToString:incomingProviderID]) {
            return YES;
        }
    }
    return NO;
}

- (PPCartAddProjection *)projectionForAddingItem:(CartItem *)item
{
    if (![item isKindOfClass:CartItem.class] ||
        item.itemID.length == 0 ||
        item.quantity <= 0 ||
        item.price < 0.01 ||
        isnan(item.price)) {
        return nil;
    }

    BOOL requiresProviderSwitch =
        [self shouldConfirmProviderSwitchForItem:item];
    NSMutableArray<CartItem *> *candidateItems = [NSMutableArray array];
    if (!requiresProviderSwitch) {
        for (CartItem *existingItem in self.cartItems) {
            CartItem *copy = PPCartCopyItem(existingItem);
            if (copy) { [candidateItems addObject:copy]; }
        }
    }

    CartItem *candidateExisting = nil;
    for (CartItem *candidate in candidateItems) {
        if ([candidate.itemID isEqualToString:item.itemID]) {
            candidateExisting = candidate;
            break;
        }
    }

    NSInteger existingQuantity =
        candidateExisting ? MAX(candidateExisting.quantity, 0) : 0;
    NSInteger stockLimit =
        [self pp_stockLimitForItem:item existingItem:candidateExisting];
    if (stockLimit == NSNotFound || stockLimit <= 0) {
        return nil;
    }

    NSInteger availableToAdd = MAX(0, stockLimit - existingQuantity);
    NSInteger increment = MIN(MAX(item.quantity, 0), availableToAdd);
    if (increment <= 0) { return nil; }

    double selectionUnitPrice = item.price;
    if (candidateExisting) {
        selectionUnitPrice = candidateExisting.price;
        candidateExisting.quantity += increment;
        if (item.stockQuantity != NSNotFound) {
            candidateExisting.stockQuantity = MAX(0, item.stockQuantity);
        } else {
            candidateExisting.stockQuantity = stockLimit;
        }
    } else {
        CartItem *candidate = PPCartCopyItem(item);
        if (!candidate) { return nil; }
        candidate.quantity = increment;
        candidate.stockQuantity = stockLimit;
        [candidateItems addObject:candidate];
    }

    PPCartSummary *summary =
        [PPCartCalculator summaryForItems:candidateItems shippingFee:0.0];
    return [[PPCartAddProjection alloc]
        initWithAddedQuantity:increment
                   totalUnits:summary.totalQuantity
          selectionSubtotal:
            MAX(0.0, selectionUnitPrice * (double)increment)
          projectedSubtotal:summary.subtotal
      requiresProviderSwitch:requiresProviderSwitch];
}

- (void)addItem:(CartItem *)item
presentingViewController:(UIViewController *)presentingViewController
     completion:(PPCartAddItemCompletion)completion
{
    if (![item isKindOfClass:CartItem.class] || item.itemID.length == 0) {
        PPCartCompleteAdd(completion, NO, NO);
        return;
    }

    if (!UserManager.sharedManager.isUserLoggedIn) {
        PPCartCompleteAdd(completion, NO, NO);
        return;
    }

    if (![self shouldConfirmProviderSwitchForItem:item]) {
        BOOL didAdd = [self addItem:item];
        PPCartCompleteAdd(completion, didAdd, NO);
        return;
    }

    UIViewController *presenter = presentingViewController ?: AppMgr.topViewController;
    if (!presenter) {
        PPCartCompleteAdd(completion, NO, NO);
        return;
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        [PPAlertHelper showConfirmationIn:presenter
                                    title:kLang(@"cart_provider_switch_title")
                                 subtitle:kLang(@"cart_provider_switch_message")
                            confirmButton:kLang(@"cart_provider_switch_confirm")
                             cancelButton:kLang(@"cart_provider_switch_cancel")
                                     icon:nil
                             confirmBlock:^(NSString * _Nullable text, BOOL didConfirm) {
            (void)text;
            if (!didConfirm) {
                PPCartCompleteAdd(completion, NO, YES);
                return;
            }

            [self clearCartAndSyncToFirestoreWithCompletion:^(BOOL success) {
                if (!success) {
                    PPCartCompleteAdd(completion, NO, NO);
                    return;
                }

                BOOL didAdd = [self addItem:item];
                PPCartCompleteAdd(completion, didAdd, NO);
            } postNotification:NO];
        } cancelBlock:^{
            PPCartCompleteAdd(completion, NO, YES);
        }];
    });
}


- (void)addItemAndWaitForSync:(CartItem *)item
presentingViewController:(UIViewController *)presentingViewController
     completion:(PPCartAddItemCompletion)completion
{
    if (![item isKindOfClass:CartItem.class] || item.itemID.length == 0) {
        PPCartCompleteAdd(completion, NO, NO);
        return;
    }

    if (!UserManager.sharedManager.isUserLoggedIn) {
        PPCartCompleteAdd(completion, NO, NO);
        return;
    }

    if (![self shouldConfirmProviderSwitchForItem:item]) {
        [self addItemAndWaitForSync:item completion:^(BOOL success) {
            PPCartCompleteAdd(completion, success, NO);
        }];
        return;
    }

    UIViewController *presenter = presentingViewController ?: AppMgr.topViewController;
    if (!presenter) {
        PPCartCompleteAdd(completion, NO, NO);
        return;
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        [PPAlertHelper showConfirmationIn:presenter
                                    title:kLang(@"cart_provider_switch_title")
                                 subtitle:kLang(@"cart_provider_switch_message")
                            confirmButton:kLang(@"cart_provider_switch_confirm")
                             cancelButton:kLang(@"cart_provider_switch_cancel")
                                     icon:nil
                             confirmBlock:^(NSString * _Nullable text, BOOL didConfirm) {
            (void)text;
            if (!didConfirm) {
                PPCartCompleteAdd(completion, NO, YES);
                return;
            }

            [self clearCartAndSyncToFirestoreWithCompletion:^(BOOL success) {
                if (!success) {
                    PPCartCompleteAdd(completion, NO, NO);
                    return;
                }

                [self addItemAndWaitForSync:item completion:^(BOOL success) {
                    PPCartCompleteAdd(completion, success, NO);
                }];
            } postNotification:NO];
        } cancelBlock:^{
            PPCartCompleteAdd(completion, NO, YES);
        }];
    });
}


- (NSInteger)indexOfCartItemForItem:(CartItem *)myitem {
    for (NSInteger i = 0; i < self.cartItems.count; i++) {
        CartItem *item = self.cartItems[i];
        if ([item.itemID isEqualToString:myitem.itemID]) {
            return i;
        }
    }
    return NSNotFound; // means not found
}


- (void)saveCart {
    NSMutableArray *encoded = [NSMutableArray array];
    for (CartItem *item in self.cartItems) {
        // One serializer preserves sellable identity/options in both mirrors.
        // Its stock hint is deliberately session-only, never persisted.
        [encoded addObject:[item firestoreDictionary]];
    }
    [[NSUserDefaults standardUserDefaults] setObject:encoded forKey:kSavedCartKey];
}

- (void)loadCart {
    NSArray *saved = [[NSUserDefaults standardUserDefaults] objectForKey:kSavedCartKey];
    [self.cartItems removeAllObjects];
    if (![saved isKindOfClass:NSArray.class]) { return; }
    for (NSDictionary *dict in saved) {
        if (![dict isKindOfClass:NSDictionary.class]) { continue; }
        CartItem *item = [[CartItem alloc] initWithDictionary:dict];
        if (item.itemID.length == 0 || item.quantity <= 0) { continue; }
        [self.cartItems addObject:item];
    }
    //[[NSNotificationCenter defaultCenter] postNotificationName:kCartUpdatedNotification object:nil];
}

- (void)clearCart {
    [self.cartItems removeAllObjects];
    [self pp_cancelQuantityMutations];
    self.lastRemovedItem = nil;
    self.lastRemovedIndex = NSNotFound;
    @synchronized (self.pendingSyncItemKeys) {
        [self.pendingSyncItemKeys removeAllObjects];
    }
    @synchronized (self.pendingDeletedItemKeys) {
        [self.pendingDeletedItemKeys removeAllObjects];
    }
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:kSavedCartKey];
    [[NSNotificationCenter defaultCenter] postNotificationName:kCartUpdatedNotification object:nil];
}

- (void)clearCartAndSyncToFirestoreWithCompletion:(void (^ _Nullable)(BOOL success))completion
{
    [self clearCartAndSyncToFirestoreWithCompletion:completion postNotification:YES];
}

- (void)clearCartAndSyncToFirestoreWithCompletion:(void (^ _Nullable)(BOOL success))completion
                                 postNotification:(BOOL)postNotification
{
    // A batch delete must not race a queued quantity write that could recreate a line.
    if (self.quantityMutations.count > 0) {
        PPCartCompleteSync(completion, NO);
        return;
    }
    NSArray<CartItem *> *items = [self.cartItems copy];
    NSString *userID = PPCurrentFIRAuthUser.uid;
    if (userID.length == 0) userID = UserManager.sharedManager.currentUser.ID;

    if (items.count == 0 || userID.length == 0) {
        if (postNotification) {
            [self clearCart];
        } else {
            [self.cartItems removeAllObjects];
            self.lastRemovedItem = nil;
            self.lastRemovedIndex = NSNotFound;
            @synchronized (self.pendingSyncItemKeys) {
                [self.pendingSyncItemKeys removeAllObjects];
            }
            @synchronized (self.pendingDeletedItemKeys) {
                [self.pendingDeletedItemKeys removeAllObjects];
            }
            [[NSUserDefaults standardUserDefaults] removeObjectForKey:kSavedCartKey];
        }
        if (completion) { completion(YES); }
        return;
    }

    NSMutableArray<CartItem *> *itemsToClear = [NSMutableArray array];
    for (CartItem *item in items) {
        if (PPCartIsValidDocumentID(item.itemID)) { [itemsToClear addObject:item]; }
    }
    if (itemsToClear.count == 0 || !PPCartIsValidDocumentID(userID)) {
        if (postNotification) {
            [self clearCart];
        } else {
            [self.cartItems removeAllObjects];
            self.lastRemovedItem = nil;
            self.lastRemovedIndex = NSNotFound;
            @synchronized (self.pendingSyncItemKeys) {
                [self.pendingSyncItemKeys removeAllObjects];
            }
            @synchronized (self.pendingDeletedItemKeys) {
                [self.pendingDeletedItemKeys removeAllObjects];
            }
            [[NSUserDefaults standardUserDefaults] removeObjectForKey:kSavedCartKey];
        }
        if (completion) { completion(YES); }
        return;
    }

    FIRFirestore *db = [FIRFirestore firestore];
    FIRCollectionReference *cartItemsRef =
    [[[db collectionWithPath:@"UsersCol"]
      documentWithPath:userID]
     collectionWithPath:@"cartItems"];

    FIRWriteBatch *batch = [db batch];
    for (CartItem *item in itemsToClear) {
        [batch deleteDocument:[cartItemsRef documentWithPath:item.itemID]];
    }

    __weak typeof(self) weakSelf = self;
    [batch commitWithCompletion:^(NSError * _Nullable error) {
        if (error) {
            NSLog(@"❌ Failed to clear cart during provider switch: %@", error.localizedDescription);
            [PPFirestoreErrorNotifier postError:error context:PPFirestoreContextCartBatchSync];
            if (completion) { completion(NO); }
            return;
        }
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf) {
            [strongSelf.cartItems removeAllObjects];
            strongSelf.lastRemovedItem = nil;
            strongSelf.lastRemovedIndex = NSNotFound;
            @synchronized (strongSelf.pendingSyncItemKeys) {
                [strongSelf.pendingSyncItemKeys removeAllObjects];
            }
            @synchronized (strongSelf.pendingDeletedItemKeys) {
                [strongSelf.pendingDeletedItemKeys removeAllObjects];
            }
            [[NSUserDefaults standardUserDefaults] removeObjectForKey:kSavedCartKey];
        }
        if (postNotification) {
            [[NSNotificationCenter defaultCenter] postNotificationName:kCartUpdatedNotification object:nil];
        }
        if (completion) { completion(YES); }
    }];
}

- (void)clearCartAndSyncToFirestore
{
    [self clearCartAndSyncToFirestoreWithCompletion:nil];
}

- (void)removePurchasedItems:(NSArray<CartItem *> *)purchasedItems
                  completion:(void (^ _Nullable)(BOOL success))completion
{
    if (purchasedItems.count == 0) {
        PPCartCompleteSync(completion, YES);
        return;
    }

    NSMutableArray<CartItem *> *itemsToRemoveCompletely = [NSMutableArray array];
    NSMutableArray<CartItem *> *itemsToUpdateQuantity = [NSMutableArray array];
    NSMutableArray<NSString *> *keysToDelete = [NSMutableArray array];

    @synchronized (self) {
        for (CartItem *purchased in purchasedItems) {
            CartItem *matched = [self pp_existingItemMatching:purchased];
            if (!matched) {
                continue;
            }

            NSString *cartKey = [self pp_cartKeyForItem:matched];
            if (matched.quantity <= purchased.quantity) {
                if (PPCartIsValidDocumentID(matched.itemID)) {
                    [itemsToRemoveCompletely addObject:matched];
                }
                if (cartKey.length > 0) {
                    [keysToDelete addObject:cartKey];
                }
            } else {
                matched.quantity -= purchased.quantity;
                if (PPCartIsValidDocumentID(matched.itemID)) {
                    [itemsToUpdateQuantity addObject:matched];
                }
            }
        }

        if (itemsToRemoveCompletely.count == 0 && itemsToUpdateQuantity.count == 0) {
            // No matching items in cart (e.g. Direct Buy Now of an uncarted product)
            PPCartCompleteSync(completion, YES);
            return;
        }

        // Apply complete removals from in-memory cartItems
        for (CartItem *item in itemsToRemoveCompletely) {
            [self.cartItems removeObjectIdenticalTo:item];
        }

        // Track pending deletes / syncs to prevent resurrection on listener reconnect
        @synchronized (self.pendingDeletedItemKeys) {
            for (NSString *k in keysToDelete) {
                [self.pendingDeletedItemKeys addObject:k];
            }
        }
        @synchronized (self.pendingSyncItemKeys) {
            for (NSString *k in keysToDelete) {
                [self.pendingSyncItemKeys removeObject:k];
            }
            for (CartItem *item in itemsToUpdateQuantity) {
                NSString *k = [self pp_cartKeyForItem:item];
                if (k.length > 0) {
                    [self.pendingSyncItemKeys addObject:k];
                }
            }
        }

        // Reset undo buffer since this is a confirmed order purchase
        self.lastRemovedItem = nil;
        self.lastRemovedIndex = NSNotFound;

        // Persist local cache
        [self saveCart];
    }

    // Post exactly ONE notification for the entire purchase cleanup
    [[NSNotificationCenter defaultCenter] postNotificationName:kCartUpdatedNotification object:nil];

    // Synchronize to Firestore
    NSString *userID = PPCurrentFIRAuthUser.uid;
    if (userID.length == 0) userID = UserManager.sharedManager.currentUser.ID;
    if (userID.length == 0) {
        PPCartCompleteSync(completion, YES);
        return;
    }

    if (!PPCartIsValidDocumentID(userID)) {
        PPCartCompleteSync(completion, YES);
        return;
    }

    FIRFirestore *db = [FIRFirestore firestore];
    FIRCollectionReference *cartItemsRef =
    [[[db collectionWithPath:@"UsersCol"]
      documentWithPath:userID]
     collectionWithPath:@"cartItems"];

    FIRWriteBatch *batch = [db batch];
    for (CartItem *removed in itemsToRemoveCompletely) {
        [batch deleteDocument:[cartItemsRef documentWithPath:removed.itemID]];
    }
    for (CartItem *updated in itemsToUpdateQuantity) {
        FIRDocumentReference *docRef = [cartItemsRef documentWithPath:updated.itemID];
        NSMutableDictionary *payload = [self pp_firestorePayloadForItem:updated quantity:updated.quantity];
        [batch setData:payload forDocument:docRef merge:YES];
    }
    if (itemsToRemoveCompletely.count == 0 && itemsToUpdateQuantity.count == 0) {
        PPCartCompleteSync(completion, YES);
        return;
    }

    __weak typeof(self) weakSelf = self;
    [batch commitWithCompletion:^(NSError * _Nullable error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (error) {
            NSLog(@"❌ [CartManager] Failed to sync purchased items cleanup to Firestore: %@",
                  error.localizedDescription);
            [PPFirestoreErrorNotifier postError:error context:PPFirestoreContextCartBatchSync];
            // Leave in pendingDeletedItemKeys to protect local state from resurrection
            PPCartCompleteSync(completion, NO);
            return;
        }

        if (self) {
            @synchronized (self.pendingDeletedItemKeys) {
                for (NSString *k in keysToDelete) {
                    [self.pendingDeletedItemKeys removeObject:k];
                }
            }
            @synchronized (self.pendingSyncItemKeys) {
                for (CartItem *item in itemsToUpdateQuantity) {
                    NSString *k = [self pp_cartKeyForItem:item];
                    if (k.length > 0) {
                        [self.pendingSyncItemKeys removeObject:k];
                    }
                }
            }
        }
        PPCartCompleteSync(completion, YES);
    }];
}

- (void)syncCartToFirestore:(NSArray<CartItem *> *)items {
    
    // U8: Use FIRAuth UID as primary, UserManager as fallback
    NSString *userID = PPCurrentFIRAuthUser.uid;
    if (userID.length == 0) userID = UserManager.sharedManager.currentUser.ID;
    if (!userID) return;

    FIRFirestore *db = [FIRFirestore firestore];
    FIRCollectionReference *userCartRef = [[[db collectionWithPath:@"UsersCol"] documentWithPath:userID] collectionWithPath:@"cartItems"];

    FIRWriteBatch *batch = [db batch];
    for (CartItem *item in items) {
        if (![item isKindOfClass:CartItem.class] || item.itemID.length == 0) { continue; }
        FIRDocumentReference *ref = [userCartRef documentWithPath:item.itemID];
        NSMutableDictionary *data = [self pp_firestorePayloadForItem:item quantity:item.quantity];
        [batch setData:data forDocument:ref merge:YES];
    }
    [batch commitWithCompletion:^(NSError * _Nullable error) {
        if (error) {
            NSLog(@"❌ Failed to sync cart batch: %@", error.localizedDescription);
            [PPFirestoreErrorNotifier postError:error context:PPFirestoreContextCartBatchSync];
        } else {
            NSLog(@"✅ Cart batch synced");
        }
    }];
    
    [[NSNotificationCenter defaultCenter] postNotificationName:kCartUpdatedNotification object:nil];
}



- (void)startListeningToCartChanges {
    // U8: Use FIRAuth UID as primary, UserManager as fallback
    NSString *userID = PPCurrentFIRAuthUser.uid;
    if (userID.length == 0) userID = UserManager.sharedManager.currentUser.ID;
    if (userID.length == 0) { return; }

    // Remove previous listener to prevent stacking
    [self.cartListener remove];
    self.cartListener = nil;
    NSUInteger generation = ++self.cartListenerGeneration;

    FIRFirestore *db = [FIRFirestore firestore];
    __weak typeof(self) weakSelf = self;
    self.cartListener =
    [[[[db collectionWithPath:@"UsersCol"] documentWithPath:userID] collectionWithPath:@"cartItems"]
     addSnapshotListener:^(FIRQuerySnapshot *snapshot, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || generation != self.cartListenerGeneration || ![userID isEqualToString:PPCurrentFIRAuthUser.uid]) return;

        if (error) {
            NSLog(@"❌ Cart listener error: %@", error.localizedDescription);
            [PPFirestoreErrorNotifier postError:error context:PPFirestoreContextCartListener];
            if (error.code == FIRFirestoreErrorCodePermissionDenied ||
                error.code == FIRFirestoreErrorCodeUnauthenticated) {
                [self stopListeningToCartChanges];
            }
            return;
        }
        if (!snapshot) return;

        NSMutableDictionary<NSString *, CartItem *> *mergedByItemID = [NSMutableDictionary dictionary];
        for (FIRDocumentSnapshot *doc in snapshot.documents) {
            CartItem *item = [[CartItem alloc] initWithDictionary:doc.data ?: @{}];
            NSString *itemID = [doc[@"itemID"] isKindOfClass:NSString.class] ? doc[@"itemID"] : @"";
            if (itemID.length == 0) {
                itemID = doc.documentID ?: @"";
            }
            if (itemID.length == 0) {
                continue;
            }
            item.itemID = itemID;

            // Malformed check: validate item has non-negative valid price and positive quantity
            if (item.quantity <= 0 || item.price < 0.01 || isnan(item.price)) {
                continue;
            }

            NSString *cartKey = [self pp_cartKeyForItem:item];
            if (cartKey.length == 0) {
                continue;
            }

            // If locally deleted and delete is in flight/retrying, skip to prevent resurrection
            BOOL isDeletedLocally = NO;
            @synchronized (self.pendingDeletedItemKeys) {
                isDeletedLocally = [self.pendingDeletedItemKeys containsObject:cartKey];
            }
            if (isDeletedLocally) {
                continue;
            }

            CartItem *existing = mergedByItemID[cartKey];
            if (existing) {
                PPCartMergeVariantMetadata(item, existing);
                existing.quantity += item.quantity;
                if (item.stockQuantity != NSNotFound) {
                    if (existing.stockQuantity == NSNotFound) {
                        existing.stockQuantity = item.stockQuantity;
                    } else {
                        // F-22: merging two cart documents must take the LOWER
                        // ceiling. `MAX` let a stale, larger snapshot win over a
                        // fresher, smaller one and widen the purchasable ceiling.
                        existing.stockQuantity = MIN(existing.stockQuantity, item.stockQuantity);
                    }
                }
                if (item.name.length > 0) { existing.name = item.name; }
                if (item.imageURL.length > 0) { existing.imageURL = item.imageURL; }
                if (item.providerID.length > 0) { existing.providerID = item.providerID; }
                if (item.price > 0) { existing.price = item.price; }
            } else {
                mergedByItemID[cartKey] = item;
            }
        }

        NSArray<NSString *> *sortedIDs =
            [[mergedByItemID allKeys] sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
        NSMutableArray<CartItem *> *remoteCart = [NSMutableArray arrayWithCapacity:sortedIDs.count];
        for (NSString *cartKey in sortedIDs) {
            CartItem *item = mergedByItemID[cartKey];
            if (!item || item.quantity <= 0 || item.price < 0.01 || isnan(item.price)) { continue; }

            NSInteger stockLimit = [self pp_stockLimitForItem:item existingItem:item];
            if (stockLimit != NSNotFound) {
                if (stockLimit <= 0) {
                    continue;
                }
                item.quantity = MIN(item.quantity, stockLimit);
            }
            [remoteCart addObject:item];
        }

        // Reconcile items that were added/mutated locally but haven't synced to Firestore yet
        for (CartItem *localItem in self.cartItems) {
            NSString *localKey = [self pp_cartKeyForItem:localItem];
            BOOL isPending = NO;
            @synchronized (self.pendingSyncItemKeys) {
                isPending = [self.pendingSyncItemKeys containsObject:localKey];
            }
            if (isPending) {
                BOOL foundInRemote = NO;
                for (CartItem *remoteItem in remoteCart) {
                    if ([[self pp_cartKeyForItem:remoteItem] isEqualToString:localKey]) {
                        foundInRemote = YES;
                        // Local pending mutation takes precedence over stale remote snapshot
                        remoteItem.quantity = localItem.quantity;
                        break;
                    }
                }
                if (!foundInRemote) {
                    // Local-only pending item: preserve it, never drop it!
                    [remoteCart addObject:localItem];
                    // The quantity queue owns its write. A second writer here
                    // could settle out of order and clear its pending marker.
                    if (!self.quantityMutations[localKey]) {
                        [self pp_syncCartItemToFirestore:localItem completion:nil];
                    }
                }
            }
        }

        // Duplicate snapshot check: avoid redundant disk write & notification spam
        if ([self pp_areCartItems:self.cartItems equalTo:remoteCart]) {
            [self refreshCartStockAvailabilityIfNeededWithCompletion:nil];
            return;
        }

        self.cartItems = remoteCart;
        [self saveCart]; // persist to local
        [[NSNotificationCenter defaultCenter] postNotificationName:kCartUpdatedNotification object:nil];
        [self refreshCartStockAvailabilityIfNeededWithCompletion:nil];
    }];
}




- (void)updateQuantity:(NSInteger)newQuantity
              forItem:(CartItem *)item
           completion:(void (^ _Nullable)(BOOL success))completion
{
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self updateQuantity:newQuantity forItem:item completion:completion];
        });
        return;
    }
    if (self.isLocked || ![item isKindOfClass:CartItem.class] || item.itemID.length == 0) {
        PPCartCompleteSync(completion, NO);
        return;
    }

    CartItem *existing = [self pp_existingItemMatching:item];
    if (!existing) {
        PPCartCompleteSync(completion, NO);
        return;
    }
    NSString *cartKey = [self pp_cartKeyForItem:existing];
    PPCartQuantityMutation *mutation = self.quantityMutations[cartKey];
    // Adding/restoring/deleting a line remains owned by its existing operation.
    if ((!mutation && [self isSyncPendingForItem:existing]) ||
        [self.pendingDeletedItemKeys containsObject:cartKey]) {
        PPCartCompleteSync(completion, NO);
        return;
    }

    NSInteger clampedQuantity = MAX(newQuantity, 1);
    NSInteger stockLimit = [self pp_stockLimitForItem:item existingItem:existing];
    // Missing availability never authorizes an increase. Customers can still
    // reduce an unavailable line; the backend remains the checkout authority.
    if (clampedQuantity > existing.quantity &&
        (stockLimit == NSNotFound || stockLimit <= 0)) {
        PPCartCompleteSync(completion, NO);
        return;
    }
    if (stockLimit != NSNotFound && stockLimit > 0) {
        clampedQuantity = MIN(clampedQuantity, stockLimit);
    }
    if (clampedQuantity == existing.quantity && !mutation) {
        PPCartCompleteSync(completion, YES);
        return;
    }

    NSString *userID = PPCurrentFIRAuthUser.uid ?: @"";
    if (mutation && ![mutation.userID isEqualToString:userID]) {
        [self pp_finishQuantityMutation:mutation forKey:cartKey success:NO];
        PPCartCompleteSync(completion, NO);
        return;
    }
    if (!mutation) {
        mutation = [PPCartQuantityMutation new];
        mutation.item = PPCartCopyItem(existing);
        mutation.userID = userID;
        mutation.confirmedQuantity = existing.quantity;
        mutation.completions = [NSMutableArray array];
        self.quantityMutations[cartKey] = mutation;
        @synchronized (self.pendingSyncItemKeys) {
            [self.pendingSyncItemKeys addObject:cartKey];
        }
    }
    if (completion) [mutation.completions addObject:[completion copy]];
    mutation.desiredQuantity = clampedQuantity;
    mutation.revision += 1;
    existing.quantity = clampedQuantity;
    // Use the same authoritative ceiling as validation and the visible controls.
    if (stockLimit != NSNotFound) existing.stockQuantity = stockLimit;
    mutation.item = PPCartCopyItem(existing);
    [self saveCart];
    [[NSNotificationCenter defaultCenter] postNotificationName:kCartUpdatedNotification object:nil];

    if (userID.length == 0) {
        // Preserve guest/local editing without writing through a stale cached UID.
        [self pp_finishQuantityMutation:mutation forKey:cartKey success:YES];
        return;
    }
    [self pp_flushQuantityMutation:mutation forKey:cartKey];
}

- (void)pp_flushQuantityMutation:(PPCartQuantityMutation *)mutation forKey:(NSString *)cartKey
{
    if (self.quantityMutations[cartKey] != mutation || mutation.writeInFlight) return;
    if (![mutation.userID isEqualToString:PPCurrentFIRAuthUser.uid ?: @""]) {
        [self pp_finishQuantityMutation:mutation forKey:cartKey success:NO];
        return;
    }
    if (!PPCartIsValidDocumentID(mutation.userID) || !PPCartIsValidDocumentID(mutation.item.itemID)) {
        [self pp_finishQuantityMutation:mutation forKey:cartKey success:NO];
        return;
    }
    mutation.writeInFlight = YES;
    NSInteger submittedQuantity = mutation.desiredQuantity;
    NSUInteger submittedRevision = mutation.revision;
    FIRDocumentReference *itemRef = [[[[FIRFirestore.firestore collectionWithPath:@"UsersCol"]
                                      documentWithPath:mutation.userID]
                                     collectionWithPath:@"cartItems"]
                                    documentWithPath:mutation.item.itemID];
    NSDictionary *payload = [self pp_firestorePayloadForItem:mutation.item quantity:submittedQuantity];
    __weak typeof(self) weakSelf = self;
    [itemRef setData:payload merge:YES completion:^(NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            // A removed/replaced queue or changed user cannot mutate the new cart.
            if (!self || self.quantityMutations[cartKey] != mutation) return;
            mutation.writeInFlight = NO;
            if (![mutation.userID isEqualToString:PPCurrentFIRAuthUser.uid ?: @""]) {
                [self pp_finishQuantityMutation:mutation forKey:cartKey success:NO];
                return;
            }
            if (!error) mutation.confirmedQuantity = submittedQuantity;
            if (mutation.revision != submittedRevision &&
                (error || mutation.desiredQuantity != submittedQuantity)) {
                // Keep the latest optimistic intent and pending state. The next
                // write starts only after this one has settled, even on failure.
                [self pp_flushQuantityMutation:mutation forKey:cartKey];
                return;
            }
            if (error) {
                CartItem *current = [self pp_existingItemMatching:mutation.item];
                if (current) {
                    current.quantity = mutation.confirmedQuantity;
                    [self saveCart];
                }
                [PPFirestoreErrorNotifier postError:error context:PPFirestoreContextCartQuantityUpdate];
            }
            [self pp_finishQuantityMutation:mutation forKey:cartKey success:error == nil];
        });
    }];
}

- (void)pp_finishQuantityMutation:(PPCartQuantityMutation *)mutation
                          forKey:(NSString *)cartKey
                         success:(BOOL)success
{
    if (self.quantityMutations[cartKey] != mutation) return;
    [self.quantityMutations removeObjectForKey:cartKey];
    @synchronized (self.pendingSyncItemKeys) {
        [self.pendingSyncItemKeys removeObject:cartKey];
    }
    NSArray *completions = [mutation.completions copy];
    [mutation.completions removeAllObjects];
    [[NSNotificationCenter defaultCenter] postNotificationName:kCartUpdatedNotification object:nil];
    for (void (^completion)(BOOL) in completions) PPCartCompleteSync(completion, success);
}

- (void)pp_cancelQuantityMutations
{
    NSArray<PPCartQuantityMutation *> *mutations = self.quantityMutations.allValues;
    [self.quantityMutations removeAllObjects];
    for (PPCartQuantityMutation *mutation in mutations) {
        @synchronized (self.pendingSyncItemKeys) {
            [self.pendingSyncItemKeys removeObject:[self pp_cartKeyForItem:mutation.item]];
        }
        NSArray *completions = [mutation.completions copy];
        [mutation.completions removeAllObjects];
        for (void (^completion)(BOOL) in completions) PPCartCompleteSync(completion, NO);
    }
}


- (PetAccessory *)accessoryForCartItem:(CartItem *)item inArray:(NSArray<PetAccessory *> *)accessories {
    for (PetAccessory *accessory in accessories) {
        if ([accessory.accessoryID isEqualToString:item.itemID]) {
            return accessory;
        }
    }
    return nil; // not found
}

- (void)removeItem:(CartItem *)item {
    [self removeItem:item completion:nil];
}

- (void)removeItem:(CartItem *)item completion:(void (^ _Nullable)(BOOL success))completion {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self removeItem:item completion:completion]; });
        return;
    }
    // Do not allow a pending setData to resurrect a deleted line. The quantity
    // controls stay responsive; removing/saving becomes available once synced.
    if (self.isLocked || [self isSyncPendingForItem:item] || !item || item.itemID.length == 0) {
        PPCartCompleteSync(completion, NO);
        return;
    }

    NSString *cartKey = [self pp_cartKeyForItem:item];
    if (cartKey.length > 0) {
        @synchronized (self.pendingDeletedItemKeys) {
            [self.pendingDeletedItemKeys addObject:cartKey];
        }
        @synchronized (self.pendingSyncItemKeys) {
            [self.pendingSyncItemKeys removeObject:cartKey];
        }
    }

    // 🔁 Remove from local cartItems
    NSUInteger indexToRemove = NSNotFound;
    for (NSUInteger i = 0; i < self.cartItems.count; i++) {
        CartItem *existing = self.cartItems[i];
        if ([existing.itemID isEqualToString:item.itemID]) {
            if (existing.variantCombinationKey.length > 0 && item.variantCombinationKey.length > 0) {
                if (![existing.variantCombinationKey isEqualToString:item.variantCombinationKey]) {
                    continue;
                }
            }
            indexToRemove = i;
            break;
        }
    }

    if (indexToRemove == NSNotFound) {
        if (cartKey.length > 0) {
            @synchronized (self.pendingDeletedItemKeys) {
                [self.pendingDeletedItemKeys removeObject:cartKey];
            }
        }
        PPCartCompleteSync(completion, NO);
        return;
    }

    self.lastRemovedItem = item;
    self.lastRemovedIndex = indexToRemove;

    [self.cartItems removeObjectAtIndex:indexToRemove];
    [self saveCart];

    [[NSNotificationCenter defaultCenter]
        postNotificationName:kCartUpdatedNotification
                      object:nil];

    // 🔁 Remove from Firestore
    // U8: Use FIRAuth UID as primary, UserManager as fallback
    NSString *userID = PPCurrentFIRAuthUser.uid;
    if (userID.length == 0) userID = UserManager.sharedManager.currentUser.ID;
    if (userID.length == 0) {
        if (cartKey.length > 0) {
            @synchronized (self.pendingDeletedItemKeys) {
                [self.pendingDeletedItemKeys removeObject:cartKey];
            }
        }
        PPCartCompleteSync(completion, YES);
        return;
    }

    if (!PPCartIsValidDocumentID(userID) || !PPCartIsValidDocumentID(item.itemID)) {
        if (cartKey.length > 0) {
            @synchronized (self.pendingDeletedItemKeys) {
                [self.pendingDeletedItemKeys removeObject:cartKey];
            }
        }
        PPCartCompleteSync(completion, YES);
        return;
    }

    FIRFirestore *db = [FIRFirestore firestore];
    FIRCollectionReference *cartItemsRef =
    [[[db collectionWithPath:@"UsersCol"]
      documentWithPath:userID]
     collectionWithPath:@"cartItems"];

    __weak typeof(self) weakSelf = self;
    [[cartItemsRef queryWhereField:@"itemID" isEqualTo:item.itemID]
     getDocumentsWithCompletion:^(FIRQuerySnapshot *snapshot, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (error) {
            NSLog(@"❌ Error querying Firestore for delete: %@",
                  error.localizedDescription);
            [PPFirestoreErrorNotifier postError:error context:PPFirestoreContextCartDeleteQuery];
            // Leave in pendingDeletedItemKeys so listener doesn't resurrect it
            PPCartCompleteSync(completion, NO);
            return;
        }

        NSMutableArray<FIRDocumentSnapshot *> *docsToDelete = [NSMutableArray array];
        for (FIRDocumentSnapshot *doc in snapshot.documents) {
            NSString *docVariantKey = [doc[@"variantCombinationKey"] isKindOfClass:NSString.class] ? doc[@"variantCombinationKey"] : @"";
            if (item.variantCombinationKey.length > 0 && docVariantKey.length > 0) {
                if (![item.variantCombinationKey isEqualToString:docVariantKey]) {
                    continue; // Skip different variant of the same product
                }
            }
            [docsToDelete addObject:doc];
        }

        if (docsToDelete.count == 0) {
            // Also attempt direct delete on doc with itemID as document ID
            [[cartItemsRef documentWithPath:item.itemID]
             deleteDocumentWithCompletion:^(NSError * _Nullable err) {
                if (err) {
                    NSLog(@"❌ Failed to delete cart item: %@", err.localizedDescription);
                    [PPFirestoreErrorNotifier postError:err context:PPFirestoreContextCartDeleteItem];
                } else {
                    if (self && cartKey.length > 0) {
                        @synchronized (self.pendingDeletedItemKeys) {
                            [self.pendingDeletedItemKeys removeObject:cartKey];
                        }
                    }
                }
                PPCartCompleteSync(completion, err == nil);
            }];
            return;
        }

        FIRWriteBatch *batch = [db batch];
        for (FIRDocumentSnapshot *doc in docsToDelete) {
            [batch deleteDocument:[cartItemsRef documentWithPath:doc.documentID]];
        }
        [batch commitWithCompletion:^(NSError * _Nullable batchErr) {
            if (batchErr) {
                NSLog(@"❌ Failed to delete cart item batch: %@", batchErr.localizedDescription);
                [PPFirestoreErrorNotifier postError:batchErr context:PPFirestoreContextCartDeleteItem];
            } else {
                if (self && cartKey.length > 0) {
                    @synchronized (self.pendingDeletedItemKeys) {
                        [self.pendingDeletedItemKeys removeObject:cartKey];
                    }
                }
            }
            PPCartCompleteSync(completion, batchErr == nil);
        }];
    }];
}

- (void)removeItemForAccessory:(PetAccessory *)accessory {
    // Forward to unified remover
    CartItem *item =
    [self getCartItemForItemID:accessory.accessoryID];
    [self removeItem:item];
    return;
}

-(CartItem *)getCartItemForItemID:(NSString *)ItemID
{
    for (NSUInteger i = 0; i < self.cartItems.count; i++) {
        CartItem *item = self.cartItems[i];
        if ([item.itemID isEqualToString:ItemID]) {
            return item;
            break;
        }
    }
    return nil;
}

- (NSInteger)totalItemsCount {
    PPCartSummary *summary = [PPCartCalculator summaryForItems:self.cartItems shippingFee:0.0];
    return summary.totalQuantity;
}

- (double)subtotalAmount {
    PPCartSummary *summary = [PPCartCalculator summaryForItems:self.cartItems shippingFee:0.0];
    return summary.subtotal;
}

- (double)totalAmount {
    PPCartSummary *summary = [PPCartCalculator currentSummary];
    return summary.finalTotal;
}

- (BOOL)isCartEmpty {
    return self.cartItems.count == 0;
}

- (BOOL)undoLastRemoval
{
    if (![NSThread isMainThread] || self.isLocked || !self.lastRemovedItem) return NO;

    CartItem *itemToRestore = self.lastRemovedItem;
    if ([self isSyncPendingForItem:itemToRestore] || [self shouldConfirmProviderSwitchForItem:itemToRestore]) return NO;
    NSString *cartKey = [self pp_cartKeyForItem:itemToRestore];
    if (cartKey.length > 0) {
        @synchronized (self.pendingDeletedItemKeys) {
            if ([self.pendingDeletedItemKeys containsObject:cartKey]) return NO;
        }
    }
    CartItem *existing = [self pp_existingItemMatching:itemToRestore];
    if (existing) {
        NSInteger restoredQuantity = itemToRestore.quantity > NSIntegerMax - existing.quantity
            ? NSIntegerMax : existing.quantity + itemToRestore.quantity;
        [self updateQuantity:restoredQuantity forItem:existing completion:nil];
        self.lastRemovedItem = nil;
        self.lastRemovedIndex = NSNotFound;
        return YES;
    }

    NSInteger insertIndex =
        MIN(self.lastRemovedIndex, self.cartItems.count);

    [self.cartItems insertObject:itemToRestore
                          atIndex:insertIndex];

    // reset snapshot
    self.lastRemovedItem = nil;
    self.lastRemovedIndex = NSNotFound;

    [self saveCart];

    // Re-sync restored item to Firestore
    [self pp_syncCartItemToFirestore:itemToRestore completion:nil];
    [[NSNotificationCenter defaultCenter] postNotificationName:kCartUpdatedNotification object:nil];

    return YES;
}

- (void)stopListeningToCartChanges {
    self.cartListenerGeneration += 1;
    [self.cartListener remove];
    self.cartListener = nil;
    [self.pricingListener remove];
    self.pricingListener = nil;
}

- (void)pp_handleStoreBranchDidChangeNotification:(NSNotification *)notification {
    [self revalidateCartItemsWithCompletion:nil];
    [self refreshCartStockAvailabilityForced:YES completion:nil];
}

- (void)pp_handleStoreBranchInventoryDidUpdateNotification:(NSNotification *)notification {
    [self revalidateCartItemsWithCompletion:nil];
}

- (void)refreshCartStockAvailabilityIfNeededWithCompletion:(void (^ _Nullable)(BOOL updated))completion {
    [self refreshCartStockAvailabilityForced:NO completion:completion];
}

- (void)refreshCartStockAvailabilityForced:(BOOL)forced
                                completion:(void (^ _Nullable)(BOOL updated))completion {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self refreshCartStockAvailabilityForced:forced completion:completion];
        });
        return;
    }

    if (self.cartItems.count == 0) {
        PPCartCompleteSync(completion, NO);
        return;
    }

    NSMutableOrderedSet<NSString *> *targetIDs = [NSMutableOrderedSet orderedSet];
    BOOL hasUnknownStock = NO;
    BOOL hasMissingLocalizedNames = NO;
    BOOL activeIsRTL = Language.isRTL;
    for (CartItem *item in self.cartItems) {
        if (!PPCartIsValidDocumentID(item.itemID)) { continue; }
        BOOL missingActiveName = activeIsRTL ? (item.nameAr.length == 0) : (item.nameEn.length == 0);
        if (missingActiveName) {
            hasMissingLocalizedNames = YES;
            [targetIDs addObject:item.itemID];
        }
        if ([self availableQuantityForItem:item] == NSNotFound) {
            hasUnknownStock = YES;
            [targetIDs addObject:item.itemID];
        } else if (forced) {
            [targetIDs addObject:item.itemID];
        }
    }

    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    if (!hasUnknownStock && !hasMissingLocalizedNames && forced && (now - self.lastStockRefreshTimestamp) < 5.0) {
        PPCartCompleteSync(completion, NO);
        return;
    }
    if (targetIDs.count == 0) {
        PPCartCompleteSync(completion, NO);
        return;
    }

    if (completion) {
        [self.stockRefreshCompletions addObject:[completion copy]];
    }
    if (self.isRefreshingCartStock) {
        if (forced) {
            self.pendingForcedStockRefresh = YES;
        }
        return;
    }

    self.isRefreshingCartStock = YES;
    NSArray<NSString *> *requestedIDs = targetIDs.array;
    FIRFirestore *db = [FIRFirestore firestore];
    NSMutableDictionary<NSString *, NSNumber *> *resolvedStockByID = [NSMutableDictionary dictionaryWithCapacity:requestedIDs.count];
    NSMutableDictionary<NSString *, NSDictionary<NSString *, NSString *> *> *resolvedNamesByID =
        [NSMutableDictionary dictionaryWithCapacity:requestedIDs.count];
    dispatch_group_t group = dispatch_group_create();

    for (NSString *itemID in requestedIDs) {
        dispatch_group_enter(group);
        [[[db collectionWithPath:@"petAccessories"] documentWithPath:itemID]
         getDocumentWithCompletion:^(FIRDocumentSnapshot * _Nullable snapshot, NSError * _Nullable error) {
            if (!error && snapshot.exists && snapshot.data) {
                PetAccessory *accessory = [[PetAccessory alloc] initWithDictionary:snapshot.data
                                                                        documentID:snapshot.documentID];
                accessory.accessoryID = snapshot.documentID;
                [[PetAccessoryManager sharedManager] cacheAccessory:accessory];
                NSInteger qty = accessory.isPurchasable ? MAX(0, accessory.quantity) : 0;
                @synchronized (resolvedStockByID) {
                    resolvedStockByID[itemID] = @(qty);
                    resolvedNamesByID[itemID] = @{
                        @"nameAr": accessory.nameAr ?: @"",
                        @"nameEn": accessory.nameEn ?: @""
                    };
                }
                dispatch_group_leave(group);
                return;
            }

            [[[db collectionWithPath:@"petMedicines"] documentWithPath:itemID]
             getDocumentWithCompletion:^(FIRDocumentSnapshot * _Nullable medSnapshot, NSError * _Nullable medError) {
                if (!medError && medSnapshot.exists && medSnapshot.data) {
                    NSDictionary *medData = medSnapshot.data;
                    NSString *rawTitle = [medData[@"title"] isKindOfClass:NSString.class] ? medData[@"title"] : ([medData[@"name"] isKindOfClass:NSString.class] ? medData[@"name"] : @"");
                    NSString *rawAr = [medData[@"titleAr"] isKindOfClass:NSString.class] ? medData[@"titleAr"] : ([medData[@"nameAr"] isKindOfClass:NSString.class] ? medData[@"nameAr"] : @"");
                    NSString *rawEn = [medData[@"titleEn"] isKindOfClass:NSString.class] ? medData[@"titleEn"] : ([medData[@"nameEn"] isKindOfClass:NSString.class] ? medData[@"nameEn"] : @"");
                    PetAccessory *parsed = [[PetAccessory alloc] initWithDictionary:@{
                        @"name": rawTitle,
                        @"nameAr": rawAr,
                        @"nameEn": rawEn
                    } documentID:medSnapshot.documentID];
                    NSInteger medStock = [medData[@"stockQuantity"] respondsToSelector:@selector(integerValue)]
                        ? MAX(0, [medData[@"stockQuantity"] integerValue]) : 0;
                    BOOL isAvailable = medData[@"isAvailable"] == nil || [medData[@"isAvailable"] boolValue];
                    @synchronized (resolvedStockByID) {
                        resolvedStockByID[itemID] = @(isAvailable ? medStock : 0);
                        resolvedNamesByID[itemID] = @{
                            @"nameAr": parsed.nameAr ?: @"",
                            @"nameEn": parsed.nameEn ?: @""
                        };
                    }
                } else if (!error) {
                    @synchronized (resolvedStockByID) {
                        resolvedStockByID[itemID] = @0;
                    }
                }
                dispatch_group_leave(group);
            }];
        }];
    }

    __weak typeof(self) weakSelf = self;
    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) { return; }

        NSDictionary<NSString *, NSNumber *> *stockSnapshot = nil;
        NSDictionary<NSString *, NSDictionary<NSString *, NSString *> *> *namesSnapshot = nil;
        @synchronized (resolvedStockByID) {
            stockSnapshot = [resolvedStockByID copy];
            namesSnapshot = [resolvedNamesByID copy];
        }

        BOOL didUpdate = NO;
        BOOL didHydrateNames = NO;
        for (CartItem *item in [self.cartItems copy]) {
            if (!item.itemID.length) { continue; }
            NSNumber *resolved = stockSnapshot[item.itemID];
            if (resolved) {
                NSInteger newStock = MAX(0, resolved.integerValue);
                if (item.stockQuantity != newStock) {
                    item.stockQuantity = newStock;
                    didUpdate = YES;
                }
            }
            NSDictionary<NSString *, NSString *> *names = namesSnapshot[item.itemID];
            if (names) {
                NSString *hydratedAr = names[@"nameAr"] ?: @"";
                NSString *hydratedEn = names[@"nameEn"] ?: @"";
                if (hydratedAr.length > 0 && ![hydratedAr isEqualToString:(item.nameAr ?: @"")]) {
                    item.nameAr = hydratedAr;
                    didUpdate = YES;
                    didHydrateNames = YES;
                }
                if (hydratedEn.length > 0 && ![hydratedEn isEqualToString:(item.nameEn ?: @"")]) {
                    item.nameEn = hydratedEn;
                    didUpdate = YES;
                    didHydrateNames = YES;
                }
            }
        }
        if (didHydrateNames) {
            [self saveCart];
        }

        self.lastStockRefreshTimestamp = NSDate.date.timeIntervalSince1970;
        self.isRefreshingCartStock = NO;
        NSArray<void (^)(BOOL)> *pendingCompletions = [self.stockRefreshCompletions copy];
        [self.stockRefreshCompletions removeAllObjects];

        if (didUpdate) {
            [[NSNotificationCenter defaultCenter] postNotificationName:kCartUpdatedNotification object:nil];
        }
        for (void (^block)(BOOL) in pendingCompletions) {
            block(didUpdate);
        }

        if (self.pendingForcedStockRefresh) {
            self.pendingForcedStockRefresh = NO;
            BOOL stillNeedsRefresh = NO;
            for (CartItem *item in self.cartItems) {
                if ([self availableQuantityForItem:item] == NSNotFound) {
                    stillNeedsRefresh = YES;
                    break;
                }
            }
            if (stillNeedsRefresh) {
                [self refreshCartStockAvailabilityIfNeededWithCompletion:nil];
            }
        }
    });
}

- (void)revalidateCartItemsWithCompletion:(void (^)(NSArray<CartItem *> *clampedItems, NSArray<CartItem *> *outOfStockItems, NSString *branchName))completion
{
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self revalidateCartItemsWithCompletion:completion]; });
        return;
    }
    NSString *branchName = [[PPStoreBranchManager sharedManager] localizedCurrentBranchName] ?: @"";
    NSString *branchId = [PPStoreBranchManager sharedManager].currentBranchId ?: @"";
    if (self.cartItems.count == 0) {
        self.lastValidatedBranchId = branchId;
        if (completion) completion(@[], @[], branchName);
        return;
    }

    PPStoreBranchInventoryManager *invMgr = [PPStoreBranchInventoryManager sharedManager];
    NSMutableArray<CartItem *> *clampedItems = [NSMutableArray array];
    NSMutableArray<CartItem *> *outOfStockItems = [NSMutableArray array];

    // Wait for the new branch listener's authoritative snapshot. Revalidating
    // against the previous branch during this handoff creates false stock alerts.
    if (branchId.length > 0 && invMgr.isListening &&
        (![invMgr.activeBranchId isEqualToString:branchId] || !invMgr.isServerConfirmed)) {
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(@[], @[], branchName); });
        }
        return;
    }

    BOOL didChange = NO;
    BOOL branchChanged = branchId.length > 0 && ![self.lastValidatedBranchId isEqualToString:branchId];
    self.lastValidatedBranchId = branchId;

    for (CartItem *item in [self.cartItems copy]) {
        if (!item.itemID.length) continue;

        NSInteger available = [self pp_stockLimitForItem:item existingItem:item];
        if (available == NSNotFound) continue;

        if (item.stockQuantity != available) {
            item.stockQuantity = available;
            didChange = YES;
        }

        if (available <= 0) {
            [outOfStockItems addObject:item];
            didChange = YES;
        } else if (item.quantity > available) {
            NSInteger clampedQty = available;
            // Do not mutate quantity before the existing mutation pipeline;
            // it must capture the previous quantity and persist the change.
            NSInteger previousQuantity = item.quantity;
            [self updateQuantity:clampedQty forItem:item completion:nil];
            if (item.quantity < previousQuantity) {
                [clampedItems addObject:item];
                didChange = YES;
            }
        }
    }

    if (didChange) {
        [self saveCart];
    }

    BOOL shouldNotify = branchChanged || clampedItems.count > 0 || outOfStockItems.count > 0;
    if (shouldNotify || completion) {
        NSDictionary *info = @{
            @"branchId": branchId,
            @"branchName": branchName,
            @"clampedItems": [clampedItems copy],
            @"outOfStockItems": [outOfStockItems copy],
        };

        dispatch_async(dispatch_get_main_queue(), ^{
            if (shouldNotify) {
                [[NSNotificationCenter defaultCenter] postNotificationName:kCartStoreBranchChangedNotification
                                                                    object:self
                                                                  userInfo:info];
            }
            if (completion) {
                completion(clampedItems, outOfStockItems, branchName);
            }
        });
    }
}

- (void)dealloc
{
    [self.cartListener remove];
    self.cartListener = nil;
    [self.pricingListener remove];
    self.pricingListener = nil;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end
