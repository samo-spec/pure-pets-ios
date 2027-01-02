//
//  PPStoreBranchInventoryManager.m
//  Pure Pets
//
//  Customer-safe stock projection from petAccessories; protected branch stock is server-only.
//

#import "PPStoreBranchInventoryManager.h"
#import "PPStoreBranchManager.h"
#import <FirebaseFirestore/FirebaseFirestore.h>
#import <math.h>

// Canonical platform owner from Infra/constants.js. Never accept another seller's stock as the official branch projection.
static NSString * const PPConsumerStockOfficialOwnerID = @"PUIDPOFFICILAL20262214";

NSString * const PPStoreBranchInventoryDidUpdateNotification = @"PPStoreBranchInventoryDidUpdateNotification";

@implementation PPStoreBranchInventoryRecord

- (instancetype)initWithDictionary:(NSDictionary *)dict documentId:(NSString *)docId {
    self = [super init];
    if (self) {
        _recordId = [docId copy] ?: @"";
        _branchId = [dict[@"branchId"] isKindOfClass:[NSString class]] ? [dict[@"branchId"] copy] : @"";
        _productId = [dict[@"productId"] isKindOfClass:[NSString class]] ? [dict[@"productId"] copy] : @"";
        
        id rawQty = dict[@"quantity"];
        _quantity = [rawQty respondsToSelector:@selector(integerValue)] ? [rawQty integerValue] : 0;
        
        id rawReserved = dict[@"reservedQuantity"];
        _reservedQuantity = [rawReserved respondsToSelector:@selector(integerValue)] ? [rawReserved integerValue] : 0;
        
        id rawAvailable = dict[@"availableQuantity"];
        if ([rawAvailable respondsToSelector:@selector(integerValue)]) {
            _availableQuantity = [rawAvailable integerValue];
        } else {
            _availableQuantity = MAX(0, _quantity - _reservedQuantity);
        }
        
        id rawNoStock = dict[@"noStock"];
        if ([rawNoStock respondsToSelector:@selector(boolValue)]) {
            _noStock = [rawNoStock boolValue];
        } else {
            _noStock = (_availableQuantity <= 0);
        }
        
        id rawPrice = dict[@"sellingPrice"];
        if ([rawPrice respondsToSelector:@selector(doubleValue)] && [rawPrice doubleValue] > 0.0) {
            _sellingPrice = @([rawPrice doubleValue]);
        } else {
            _sellingPrice = nil;
        }
        
        id ts = dict[@"updatedAt"];
        if ([ts isKindOfClass:[FIRTimestamp class]]) {
            _updatedAt = [(FIRTimestamp *)ts dateValue];
        } else if ([ts isKindOfClass:[NSDate class]]) {
            _updatedAt = (NSDate *)ts;
        } else {
            _updatedAt = nil;
        }
    }
    return self;
}

@end

@interface PPStoreBranchInventoryManager ()

@property (nonatomic, copy, readwrite, nullable) NSString *activeBranchId;
@property (nonatomic, assign, readwrite) BOOL isListening;
@property (nonatomic, assign, readwrite) BOOL isServerConfirmed;
@property (nonatomic, strong, readwrite, nullable) NSDate *lastSyncDate;
@property (nonatomic, strong) id<FIRListenerRegistration> listenerRegistration;
@property (nonatomic, strong) NSMutableDictionary<NSString *, PPStoreBranchInventoryRecord *> *inventoryMap;
@property (nonatomic, strong) dispatch_queue_t syncQueue;
@property (nonatomic, assign) NSUInteger listenerGeneration;

@end

@implementation PPStoreBranchInventoryManager

+ (instancetype)sharedManager {
    static PPStoreBranchInventoryManager *sharedInstance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        sharedInstance = [[PPStoreBranchInventoryManager alloc] init];
    });
    return sharedInstance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _inventoryMap = [NSMutableDictionary dictionary];
        _syncQueue = dispatch_queue_create("com.purepets.branchInventorySyncQueue", DISPATCH_QUEUE_CONCURRENT);
        _isListening = NO;
        _isServerConfirmed = NO;
        
        // Listen to active consumer branch change from PPStoreBranchManager
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(pp_storeBranchDidChange:)
                                                     name:PPStoreBranchDidChangeNotification
                                                   object:nil];
        
        // Initial bind if branch is already known
        NSString *initialBranchId = [PPStoreBranchManager sharedManager].currentBranchId;
        if (initialBranchId.length > 0) {
            [self bindToBranchId:initialBranchId];
        }
    }
    return self;
}

- (void)startListening {
    [self bindToBranchId:[PPStoreBranchManager sharedManager].currentBranchId];
}

- (void)stopListening {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self stopListening]; });
        return;
    }
    self.listenerGeneration += 1;
    [self.listenerRegistration remove];
    self.listenerRegistration = nil;
    self.isListening = NO;
    dispatch_barrier_sync(self.syncQueue, ^{
        [self.inventoryMap removeAllObjects];
        self.activeBranchId = nil;
        self.isServerConfirmed = NO;
        self.lastSyncDate = nil;
    });
}

- (void)pp_storeBranchDidChange:(NSNotification *)notification {
    // Resolve the latest configuration, not a queued notification's old branch.
    [self startListening];
}

- (void)bindToBranchId:(NSString *)branchId {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self bindToBranchId:[PPStoreBranchManager sharedManager].currentBranchId];
        });
        return;
    }
    NSString *trimmed = [branchId isKindOfClass:NSString.class]
        ? [branchId stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]
        : @"";
    if (trimmed.length > 0 && self.isListening && [self.activeBranchId isEqualToString:trimmed]) return;

    [self stopListening];
    if (trimmed.length == 0) return;

    dispatch_barrier_sync(self.syncQueue, ^{
        self.activeBranchId = trimmed;
    });
    self.isListening = YES;
    NSUInteger generation = self.listenerGeneration;

    // Infra exposes only the catalogue projection to customers. The operational
    // branchInventory collection includes protected staff and stock-ledger data.
    FIRQuery *query = [[[[FIRFirestore firestore] collectionWithPath:@"petAccessories"]
                         queryWhereField:@"storeBranchId" isEqualTo:trimmed]
                         queryWhereField:@"ownerID" isEqualTo:PPConsumerStockOfficialOwnerID];

    __weak typeof(self) weakSelf = self;
    self.listenerRegistration = [query addSnapshotListenerWithIncludeMetadataChanges:YES listener:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf || generation != strongSelf.listenerGeneration ||
                ![trimmed isEqualToString:[PPStoreBranchManager sharedManager].currentBranchId]) return;

            if (error) {
                NSLog(@"[PPStoreBranchInventoryManager] Consumer catalogue projection unavailable: %@", error.localizedDescription);
                if (error.code == FIRFirestoreErrorCodePermissionDenied ||
                    error.code == FIRFirestoreErrorCodeUnauthenticated) {
                    [strongSelf stopListening];
                    dispatch_async(dispatch_get_main_queue(), ^{
                        [[NSNotificationCenter defaultCenter] postNotificationName:PPStoreBranchInventoryDidUpdateNotification
                                                                            object:strongSelf
                                                                          userInfo:@{
                            @"branchId": trimmed,
                            @"recordsCount": @0,
                            @"isFromCache": @NO,
                            @"error": error
                        }];
                    });
                }
                return;
            }
            // Never clamp or reprice a cart from cached/pending snapshots.
            if (!snapshot || snapshot.metadata.isFromCache || snapshot.metadata.hasPendingWrites) return;

            NSMutableDictionary<NSString *, PPStoreBranchInventoryRecord *> *newMap = [NSMutableDictionary dictionaryWithCapacity:snapshot.documents.count];
            for (FIRDocumentSnapshot *doc in snapshot.documents) {
                NSDictionary *data = doc.data ?: @{};
                if (![data[@"ownerID"] isEqual:PPConsumerStockOfficialOwnerID] ||
                    ![data[@"storeBranchId"] isEqual:trimmed] || doc.documentID.length == 0) continue;

                // Match consumerStockSync.isEligibleOfficialProjection exactly.
                // Partner goods, live pets, archived variants, and unit-tracked
                // products stay excluded; official variant families and lot-tracked
                // catalog items are projected per sellable productId.
                NSInteger accessKind = [data[@"accessKindType"] respondsToSelector:@selector(integerValue)]
                    ? [data[@"accessKindType"] integerValue] : -1;
                if (accessKind != 1 && accessKind != 2 && accessKind != 4) continue;
                if ([data[@"ownerType"] isEqual:@"partner"] ||
                    [data[@"source"] isEqual:@"provider_marketplace"] ||
                    [data[@"isBlocked"] boolValue] ||
                    [data[@"isDeleted"] boolValue] ||
                    [data[@"isArchived"] boolValue] ||
                    [data[@"isDisabled"] boolValue] ||
                    [data[@"variantIsArchived"] boolValue] ||
                    [data[@"inventoryMode"] isEqual:@"INDIVIDUAL_TRACKED"]) continue;

                id trackingPolicy = data[@"inventoryTrackingPolicy"];
                if (trackingPolicy && trackingPolicy != NSNull.null &&
                    ![trackingPolicy isEqual:@"quantity"] &&
                    ![trackingPolicy isEqual:@"lot"]) continue;

                id rawQuantity = data[@"quantity"];
                double quantityValue = [rawQuantity isKindOfClass:NSNumber.class] ? [rawQuantity doubleValue] : -1.0;
                BOOL validQuantity = isfinite(quantityValue) && quantityValue >= 0 &&
                    quantityValue <= 9007199254740991.0 && floor(quantityValue) == quantityValue;
                if (!validQuantity) continue;
                NSInteger quantity = [rawQuantity integerValue];
                BOOL unavailable = quantity <= 0;
                for (NSString *key in @[@"noStock", @"isBlocked", @"blocked", @"deleted", @"archived", @"isDeleted", @"isDisabled", @"isArchived", @"variantIsArchived"]) {
                    id value = data[key];
                    if ([value respondsToSelector:@selector(boolValue)] && [value boolValue]) unavailable = YES;
                }
                BOOL familyOption = [data[@"isVariant"] isEqual:@YES] && [data[@"isDefaultVariant"] isEqual:@NO] &&
                    [data[@"productFamilyId"] isKindOfClass:NSString.class] && [data[@"productFamilyId"] length] > 0;
                NSString *status = [data[@"status"] isKindOfClass:NSString.class] ? [data[@"status"] lowercaseString] : @"";
                unavailable = unavailable || (!familyOption && [data[@"showInAppMarket"] isEqual:@NO]) ||
                    [data[@"active"] isEqual:@NO] || [data[@"isActive"] isEqual:@NO] || [data[@"isAvailable"] isEqual:@NO] ||
                    [@[@"disabled", @"blocked", @"archived", @"inactive", @"deleted"] containsObject:status];
                if (unavailable) quantity = 0;
                // Map only the explicitly public quantity/availability fields.
                // No reserve counts, internal price, staff UID, or shelf data.
                NSDictionary *projection = @{
                    @"branchId": trimmed,
                    @"productId": doc.documentID,
                    @"quantity": @(quantity),
                    @"availableQuantity": @(unavailable ? 0 : quantity),
                    @"noStock": @(unavailable)
                };
                newMap[doc.documentID] = [[PPStoreBranchInventoryRecord alloc] initWithDictionary:projection documentId:doc.documentID];
            }

            // Publish before notifying consumers so every read observes this snapshot.
            dispatch_barrier_sync(strongSelf.syncQueue, ^{
                strongSelf.inventoryMap = newMap;
                strongSelf.isServerConfirmed = YES;
                strongSelf.lastSyncDate = [NSDate date];
            });
            [[NSNotificationCenter defaultCenter] postNotificationName:PPStoreBranchInventoryDidUpdateNotification
                                                                object:strongSelf
                                                              userInfo:@{
                                                                  @"branchId": trimmed,
                                                                  @"recordsCount": @(newMap.count),
                                                                  @"isFromCache": @NO
                                                              }];
        });
    }];
}

#pragma mark - Query Methods

- (NSInteger)availableStockForProductId:(NSString *)productId fallback:(NSInteger)fallback {
    PPStoreBranchInventoryRecord *record = [self inventoryRecordForProductId:productId];
    return record ? MAX(0, record.availableQuantity) : fallback;
}

- (BOOL)isOutOfStockForProductId:(NSString *)productId fallback:(BOOL)fallback {
    PPStoreBranchInventoryRecord *record = [self inventoryRecordForProductId:productId];
    return record ? (record.noStock || record.availableQuantity <= 0) : fallback;
}

- (nullable NSNumber *)sellingPriceForProductId:(NSString *)productId {
    // Consumer prices are resolved from catalogue fields, never branch inventory.
    return nil;
}

- (BOOL)hasInventoryRecordForProductId:(NSString *)productId {
    return [self inventoryRecordForProductId:productId] != nil;
}

- (nullable PPStoreBranchInventoryRecord *)inventoryRecordForProductId:(NSString *)productId {
    if (productId.length == 0) return nil;
    NSString *currentBranch = [PPStoreBranchManager sharedManager].currentBranchId;
    __block PPStoreBranchInventoryRecord *record = nil;
    dispatch_sync(self.syncQueue, ^{
        if (self.isServerConfirmed && currentBranch.length > 0 && [self.activeBranchId isEqualToString:currentBranch]) {
            record = self.inventoryMap[productId];
        }
    });
    return record;
}

- (NSDictionary<NSString *, NSNumber *> *)availableStockSnapshot {
    NSString *currentBranch = [PPStoreBranchManager sharedManager].currentBranchId;
    __block NSMutableDictionary<NSString *, NSNumber *> *copy = [NSMutableDictionary dictionary];
    dispatch_sync(self.syncQueue, ^{
        if (!self.isServerConfirmed || currentBranch.length == 0 || ![self.activeBranchId isEqualToString:currentBranch]) return;
        [self.inventoryMap enumerateKeysAndObjectsUsingBlock:^(NSString *key, PPStoreBranchInventoryRecord *obj, BOOL *stop) {
            copy[key] = @(MAX(0, obj.availableQuantity));
        }];
    });
    return [copy copy];
}

- (void)dealloc {
    [self.listenerRegistration remove];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end
