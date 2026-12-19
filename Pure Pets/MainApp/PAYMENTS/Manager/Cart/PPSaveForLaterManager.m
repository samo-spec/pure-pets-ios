#import "PPSaveForLaterManager.h"
#import "PPUniversalCellViewModel.h"
#import "PetAccessoryManager.h"
#import "UserManager.h"
@import FirebaseFunctions;
@import Firebase;
@import FirebaseAuth;
@import FirebaseFirestore;
@import FirebaseStorage;
@import FirebaseFirestore;
static NSString * const PPSaveForLaterUpdatedNotification = @"PPSaveForLaterUpdatedNotification";
static NSString * const PPSaveForLaterErrorDomain = @"com.purepets.savedForLater";

static NSString *PPSaveForLaterSafeString(id value) {
    if ([value isKindOfClass:[NSString class]]) {
        return (NSString *)value;
    }
    if ([value isKindOfClass:[NSNumber class]]) {
        return [(NSNumber *)value stringValue];
    }
    return @"";
}

static double PPSaveForLaterSafeDouble(id value) {
    if (value == nil || [value isKindOfClass:[NSNull class]] ||
        ![value respondsToSelector:@selector(doubleValue)]) {
        return 0.0;
    }
    double parsed = [value doubleValue];
    return isfinite(parsed) && parsed >= 0.0 ? parsed : 0.0;
}

static NSInteger PPSaveForLaterSafeQuantity(id value) {
    if (value == nil || [value isKindOfClass:[NSNull class]] ||
        ![value respondsToSelector:@selector(integerValue)]) {
        return 1;
    }
    return MAX(1, [value integerValue]);
}

static NSInteger PPSaveForLaterStockQuantityFromValue(id value) {
    if (value != nil && ![value isKindOfClass:[NSNull class]] &&
        [value respondsToSelector:@selector(integerValue)]) {
        NSInteger rawStock = [value integerValue];
        return rawStock == NSNotFound ? NSNotFound : MAX(0, rawStock);
    }
    return NSNotFound;
}

static NSError *PPSaveForLaterError(NSInteger code, NSString *description) {
    return [NSError errorWithDomain:PPSaveForLaterErrorDomain
                               code:code
                           userInfo:@{NSLocalizedDescriptionKey: description ?: @"Saved item operation failed."}];
}

static void PPSaveForLaterCompleteOnMain(PPSaveForLaterRemoveCompletion _Nullable completion, NSError * _Nullable error) {
    if (!completion) { return; }
    dispatch_async(dispatch_get_main_queue(), ^{
        completion(error);
    });
}

@interface PPSaveForLaterManager ()
@property (nonatomic, strong, nullable) id<FIRListenerRegistration> savedForLaterListener;
@property (nonatomic, assign) FIRAuthStateDidChangeListenerHandle authStateHandle;
@property (nonatomic, assign) BOOL suppressSavedForLaterUpdateNotifications;
@end

@implementation PPSaveForLaterManager {
    NSMutableArray<CartItem *> *_items;
}

static NSString * const kPPUserFullWidthCellInSavedForLaterKey = @"userFullWidthCellInSavedForLater";

+ (BOOL)userFullWidthCellInSavedForLater {
    id val = [[NSUserDefaults standardUserDefaults] objectForKey:kPPUserFullWidthCellInSavedForLaterKey];
    if (val == nil) {
        return YES;
    }
    return [val boolValue];
}

+ (void)setUserFullWidthCellInSavedForLater:(BOOL)value {
    [[NSUserDefaults standardUserDefaults] setBool:value forKey:kPPUserFullWidthCellInSavedForLaterKey];
}

+ (instancetype)sharedManager {
    static PPSaveForLaterManager *manager;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        manager = [[PPSaveForLaterManager alloc] init];
    });
    return manager;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _items = [NSMutableArray array];
        self.suppressSavedForLaterUpdateNotifications = YES;
        
        // Load initial local cache if a user is already signed in
        NSString *userID = [FIRAuth auth].currentUser.uid;
        if (userID.length == 0) userID = UserManager.sharedManager.currentUser.ID;
        if (userID.length > 0) {
            [self loadLocalCacheForUser:userID];
            [self startListeningToSavedForLaterChanges];
        }
        
        // Setup state change listener to monitor dynamic Auth logins/logouts
        __weak typeof(self) weakSelf = self;
        self.authStateHandle = [[FIRAuth auth] addAuthStateDidChangeListener:^(FIRAuth * _Nonnull auth, FIRUser * _Nullable user) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            
            if (user) {
                [strongSelf loadLocalCacheForUser:user.uid];
                [strongSelf startListeningToSavedForLaterChanges];
            } else {
                [strongSelf stopListeningToSavedForLaterChanges];
                [strongSelf clearLocalAndMemory];
            }
        }];

        self.suppressSavedForLaterUpdateNotifications = NO;
    }
    return self;
}

- (void)dealloc {
    if (self.authStateHandle && [FIRAuth auth]) {
        [[FIRAuth auth] removeAuthStateDidChangeListener:self.authStateHandle];
    }
    [self.savedForLaterListener remove];
}

- (NSArray<CartItem *> *)savedItems {
    return [_items copy];
}

- (void)saveItemForLater:(CartItem *)item {
    if (!item || item.itemID.length == 0) return;
    
    NSString *userID = [FIRAuth auth].currentUser.uid;
    if (userID.length == 0) userID = UserManager.sharedManager.currentUser.ID;
    if (userID.length == 0) return; // Must be logged in to save to Firestore
    
    // 1. Update local memory
    NSInteger resolvedStockQuantity = item.stockQuantity;
    if (resolvedStockQuantity == NSNotFound) {
        PetAccessory *cachedAccessory = [[PetAccessoryManager sharedManager] getAccessoryID:item.itemID];
        if (cachedAccessory) {
            resolvedStockQuantity = MAX(0, cachedAccessory.quantity);
        }
    }

    if (![self isItemSaved:item.itemID]) {
        CartItem *itemCopy = [[CartItem alloc] init];
        itemCopy.itemID = item.itemID;
        itemCopy.name = item.name;
        itemCopy.price = item.price;
        itemCopy.originalPrice = item.originalPrice;
        itemCopy.imageURL = item.imageURL;
        itemCopy.providerID = item.providerID;
        itemCopy.type = item.type ?: @"";
        itemCopy.stockQuantity = resolvedStockQuantity;
        itemCopy.quantity = 1;
        [_items addObject:itemCopy];
        [self persistForUser:userID];
    }
    
    // 2. Sync via Cloud Function: saveItemForLater
    FIRHTTPSCallable *callable = [[FIRFunctions functionsForRegion:@"us-central1"]
                                  HTTPSCallableWithName:@"saveItemForLater"];
    callable.timeoutInterval = 30.0;

    NSMutableDictionary *payload = [@{
        @"itemID": item.itemID ?: @"",
        @"name": item.name ?: @"",
        @"price": @(item.price),
        @"originalPrice": @(item.originalPrice),
        @"imageURL": item.imageURL ?: @"",
        @"providerID": item.providerID ?: @"",
        @"quantity": @(1),
    } mutableCopy];
    if (item.type.length > 0) {
        payload[@"type"] = item.type;
    }
    if (resolvedStockQuantity != NSNotFound) {
        payload[@"stockQuantity"] = @(MAX(0, resolvedStockQuantity));
    }

    [callable callWithObject:payload completion:^(FIRHTTPSCallableResult * _Nullable result, NSError * _Nullable error) {
        if (error) {
            NSLog(@"❌ SavedForLater: Failed to save via Cloud Function: %@", error.localizedDescription);
        }
    }];
}

- (void)saveViewModelForLater:(PPUniversalCellViewModel *)viewModel {
    if (!viewModel || viewModel.ModelID.length == 0) return;
    
    CartItem *item = [[CartItem alloc] init];
    item.itemID = viewModel.ModelID;
    item.name = viewModel.title ?: @"";
    double basePrice = viewModel.price ? [viewModel.price doubleValue] : 0.0;
    double finalPrice = viewModel.finalPrice ? [viewModel.finalPrice doubleValue] : basePrice;
    if (finalPrice <= 0.0 && basePrice > 0.0) {
        finalPrice = basePrice;
    }
    item.price = finalPrice;
    item.originalPrice = basePrice > 0.0 ? basePrice : finalPrice;
    item.imageURL = viewModel.imageURL ?: @"";
    item.stockQuantity = MAX(0, viewModel.itemQuantitiy);
    item.type = viewModel.modelType ?: @"";
    
    id model = viewModel.ModelObject;
    if ([model isKindOfClass:PetAccessory.class]) {
        PetAccessory *accessory = (PetAccessory *)model;
        item.stockQuantity = MAX(0, accessory.quantity);
    }
    if ([model respondsToSelector:@selector(providerID)]) {
        item.providerID = [model performSelector:@selector(providerID)];
    } else if ([model respondsToSelector:@selector(userID)]) {
        item.providerID = [model performSelector:@selector(userID)];
    } else if ([model respondsToSelector:@selector(ownerID)]) {
        item.providerID = [model performSelector:@selector(ownerID)];
    }
    
    [self saveItemForLater:item];
}

- (NSString *)pp_currentUserID
{
    NSString *userID = [FIRAuth auth].currentUser.uid;
    if (userID.length == 0) userID = UserManager.sharedManager.currentUser.ID;
    return userID ?: @"";
}

- (void)pp_removeLocalItemID:(NSString *)itemID forUser:(NSString *)userID
{
    if (itemID.length == 0 || userID.length == 0) { return; }
    for (CartItem *existing in [_items copy]) {
        if ([existing.itemID isEqualToString:itemID]) {
            [_items removeObject:existing];
            break;
        }
    }
    [self persistForUser:userID];
}

- (void)removeItem:(CartItem *)item {
    if (!item || item.itemID.length == 0) return;

    NSString *userID = [self pp_currentUserID];
    if (userID.length == 0) return;

    // 1. Update local memory
    [self pp_removeLocalItemID:item.itemID forUser:userID];
    
    // 2. Delete via Cloud Function: removeSavedItem
    FIRHTTPSCallable *callable = [[FIRFunctions functionsForRegion:@"us-central1"]
                                  HTTPSCallableWithName:@"removeSavedItem"];
    callable.timeoutInterval = 30.0;

    NSDictionary *payload = @{ @"itemID": item.itemID ?: @"" };
    [callable callWithObject:payload completion:^(FIRHTTPSCallableResult * _Nullable result, NSError * _Nullable error) {
        if (error) {
            NSLog(@"❌ SavedForLater: Failed to delete via Cloud Function: %@", error.localizedDescription);
        }
    }];
}

- (void)removeItem:(CartItem *)item completion:(PPSaveForLaterRemoveCompletion _Nullable)completion
{
    if (!item || item.itemID.length == 0) {
        PPSaveForLaterCompleteOnMain(completion, PPSaveForLaterError(1001, @"Invalid saved item."));
        return;
    }

    NSString *userID = [self pp_currentUserID];
    if (userID.length == 0) {
        PPSaveForLaterCompleteOnMain(completion, PPSaveForLaterError(1002, @"A signed-in user is required."));
        return;
    }

    __weak typeof(self) weakSelf = self;
    FIRHTTPSCallable *callable = [[FIRFunctions functionsForRegion:@"us-central1"]
                                  HTTPSCallableWithName:@"removeSavedItem"];
    callable.timeoutInterval = 30.0;

    NSDictionary *payload = @{ @"itemID": item.itemID ?: @"" };
    [callable callWithObject:payload completion:^(FIRHTTPSCallableResult * _Nullable result, NSError * _Nullable error) {
        if (error) {
            NSLog(@"❌ SavedForLater: Failed to delete via Cloud Function: %@", error.localizedDescription);
            PPSaveForLaterCompleteOnMain(completion, error);
            return;
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (strongSelf) {
                [strongSelf pp_removeLocalItemID:item.itemID forUser:userID];
            }
            if (completion) {
                completion(nil);
            }
        });
    }];
}

- (BOOL)isItemSaved:(NSString *)itemID {
    if (itemID.length == 0) return NO;
    for (CartItem *existing in _items) {
        if ([existing.itemID isEqualToString:itemID]) {
            return YES;
        }
    }
    return NO;
}

- (void)clearAll {
    NSString *userID = [FIRAuth auth].currentUser.uid;
    if (userID.length == 0) userID = UserManager.sharedManager.currentUser.ID;
    if (userID.length == 0) return;
    
    [_items removeAllObjects];
    [self persistForUser:userID];
    
    FIRHTTPSCallable *callable = [[FIRFunctions functionsForRegion:@"us-central1"]
                                  HTTPSCallableWithName:@"clearSavedForLater"];
    callable.timeoutInterval = 30.0;

    [callable callWithObject:@{} completion:^(FIRHTTPSCallableResult * _Nullable result, NSError * _Nullable error) {
        if (error) {
            NSLog(@"❌ SavedForLater: Failed to clear via Cloud Function: %@", error.localizedDescription);
        }
    }];
}

#pragma mark - Local Caching

- (void)postSavedForLaterUpdatedNotification {
    if (self.suppressSavedForLaterUpdateNotifications) {
        return;
    }

    dispatch_block_t notifyBlock = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:PPSaveForLaterUpdatedNotification object:nil];
    };

    if ([NSThread isMainThread]) {
        notifyBlock();
    } else {
        dispatch_async(dispatch_get_main_queue(), notifyBlock);
    }
}

- (void)loadLocalCacheForUser:(NSString *)userID {
    if (userID.length == 0) return;
    NSString *userKey = [NSString stringWithFormat:@"PPSaveForLaterItemsKey_%@", userID];
    NSArray *array = [[NSUserDefaults standardUserDefaults] arrayForKey:userKey];
    [_items removeAllObjects];
    for (NSDictionary *dict in array) {
        if (![dict isKindOfClass:[NSDictionary class]]) continue;
        NSString *itemID = PPSaveForLaterSafeString(dict[@"itemID"]);
        if (itemID.length == 0) continue;
        CartItem *item = [[CartItem alloc] init];
        item.itemID = itemID;
        item.name = PPSaveForLaterSafeString(dict[@"name"]);
        item.price = PPSaveForLaterSafeDouble(dict[@"price"]);
        item.originalPrice = PPSaveForLaterSafeDouble(dict[@"originalPrice"]);
        item.imageURL = PPSaveForLaterSafeString(dict[@"imageURL"]);
        item.providerID = PPSaveForLaterSafeString(dict[@"providerID"]);
        item.type = PPSaveForLaterSafeString(dict[@"type"]);
        item.stockQuantity = PPSaveForLaterStockQuantityFromValue(dict[@"stockQuantity"]);
        item.quantity = PPSaveForLaterSafeQuantity(dict[@"quantity"]);
        [_items addObject:item];
    }
    [self postSavedForLaterUpdatedNotification];
}

- (void)persistForUser:(NSString *)userID {
    if (userID.length == 0) return;
    NSString *userKey = [NSString stringWithFormat:@"PPSaveForLaterItemsKey_%@", userID];
    NSMutableArray *serialized = [NSMutableArray array];
    for (CartItem *item in [_items copy]) {
        if (![item isKindOfClass:[CartItem class]]) continue;
        NSString *safeItemID = PPSaveForLaterSafeString(item.itemID);
        if (safeItemID.length == 0) continue;
        double safePrice = isfinite(item.price) && item.price >= 0.0 ? item.price : 0.0;
        double safeOriginalPrice = isfinite(item.originalPrice) && item.originalPrice >= 0.0 ? item.originalPrice : safePrice;
        NSMutableDictionary *dict = [@{
            @"itemID": safeItemID,
            @"name": PPSaveForLaterSafeString(item.name),
            @"price": @(safePrice),
            @"originalPrice": @(safeOriginalPrice),
            @"imageURL": PPSaveForLaterSafeString(item.imageURL),
            @"providerID": PPSaveForLaterSafeString(item.providerID),
            @"quantity": @(MAX(1, item.quantity))
        } mutableCopy];
        NSString *safeType = PPSaveForLaterSafeString(item.type);
        if (safeType.length > 0) {
            dict[@"type"] = safeType;
        }
        if (item.stockQuantity != NSNotFound) {
            dict[@"stockQuantity"] = @(MAX(0, item.stockQuantity));
        }
        [serialized addObject:dict];
    }
    [[NSUserDefaults standardUserDefaults] setObject:serialized forKey:userKey];
    
    [self postSavedForLaterUpdatedNotification];
}

- (void)clearLocalAndMemory {
    [_items removeAllObjects];
    [self postSavedForLaterUpdatedNotification];
}

#pragma mark - Firestore Synchronization

- (void)startListeningToSavedForLaterChanges {
    NSString *userID = [FIRAuth auth].currentUser.uid;
    if (userID.length == 0) userID = UserManager.sharedManager.currentUser.ID;
    if (userID.length == 0) return;
    
    [self.savedForLaterListener remove];
    self.savedForLaterListener = nil;
    
    FIRFirestore *db = [FIRFirestore firestore];
    __weak typeof(self) weakSelf = self;
    
    self.savedForLaterListener =
    [[[[db collectionWithPath:@"UsersCol"]
       documentWithPath:userID]
      collectionWithPath:@"savedForLater"]
     addSnapshotListener:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
        if (error) {
            NSLog(@"❌ SavedForLater listener error: %@", error.localizedDescription);
            return;
        }
        if (!snapshot) return;
        
        NSMutableArray<CartItem *> *remoteItems = [NSMutableArray array];
        for (FIRDocumentSnapshot *doc in snapshot.documents) {
            if (doc.documentID.length == 0) continue;
            CartItem *item = [[CartItem alloc] init];
            item.itemID = doc.documentID;
            item.name = PPSaveForLaterSafeString(doc[@"name"]);
            item.price = PPSaveForLaterSafeDouble(doc[@"price"]);
            item.originalPrice = PPSaveForLaterSafeDouble(doc[@"originalPrice"]);
            item.imageURL = PPSaveForLaterSafeString(doc[@"imageURL"]);
            item.providerID = PPSaveForLaterSafeString(doc[@"providerID"]);
            item.type = PPSaveForLaterSafeString(doc[@"type"]);
            item.stockQuantity = PPSaveForLaterStockQuantityFromValue(doc[@"stockQuantity"]);
            item.quantity = PPSaveForLaterSafeQuantity(doc[@"quantity"]);
            [remoteItems addObject:item];
        }
        
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf) {
            if ([NSThread isMainThread]) {
                [strongSelf updateLocalItems:remoteItems forUser:userID];
            } else {
                dispatch_async(dispatch_get_main_queue(), ^{
                    [strongSelf updateLocalItems:remoteItems forUser:userID];
                });
            }
        }
    }];
}

- (void)stopListeningToSavedForLaterChanges {
    [self.savedForLaterListener remove];
    self.savedForLaterListener = nil;
}

- (void)updateLocalItems:(NSArray<CartItem *> *)remoteItems forUser:(NSString *)userID {
    [_items removeAllObjects];
    [_items addObjectsFromArray:remoteItems];
    [self persistForUser:userID];
}

@end
