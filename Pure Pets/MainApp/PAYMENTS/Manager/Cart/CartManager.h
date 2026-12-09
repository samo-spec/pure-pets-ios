//
//  CartManager.h
//  Pure Pets
//
//  Created by Mohammed Ahmed on 03/02/2026.
//


#import <Foundation/Foundation.h>
#import "PetAccessory.h"
#import "CartItem.h"
@class UIViewController;
NS_ASSUME_NONNULL_BEGIN

extern NSString * const kCartStoreBranchChangedNotification;

typedef void (^PPCartAddItemCompletion)(BOOL success, BOOL didCancel);

@interface PPCartAddProjection : NSObject

@property (nonatomic, assign, readonly) NSInteger addedQuantity;
@property (nonatomic, assign, readonly) NSInteger totalUnits;
@property (nonatomic, assign, readonly) double selectionSubtotal;
@property (nonatomic, assign, readonly) double projectedSubtotal;
@property (nonatomic, assign, readonly) BOOL requiresProviderSwitch;

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

@end

@interface CartManager : NSObject

@property (nonatomic, strong) NSMutableArray<CartItem *> *cartItems;
@property (nonatomic, assign, readonly) BOOL isLocked;
@property (nonatomic, assign, readonly) double deliveryFee;
@property (nonatomic, assign, readonly) BOOL cashOnDeliveryEnabled;
@property (nonatomic, assign, readonly) BOOL onlinePaymentEnabled;
@property (nonatomic, assign, readonly) BOOL applePayEnabled;
@property (nonatomic, assign, readonly) BOOL ooredooMoneyEnabled;
@property (nonatomic, assign, readonly) BOOL napsEnabled;
@property (nonatomic, assign, readonly) BOOL allowMultiProviderCart;

+ (instancetype)sharedManager;
- (BOOL)addItem:(CartItem *)item;
- (void)addItemAndWaitForSync:(CartItem *)item
                   completion:(void (^ _Nullable)(BOOL success))completion;
- (void)addItem:(CartItem *)item
presentingViewController:(UIViewController * _Nullable)presentingViewController
     completion:(PPCartAddItemCompletion _Nullable)completion;
- (void)addItemAndWaitForSync:(CartItem *)item
presentingViewController:(UIViewController * _Nullable)presentingViewController
     completion:(PPCartAddItemCompletion _Nullable)completion;
- (void)syncCartToFirestore:(NSArray<CartItem *> *)items;
- (void)saveCart;
- (void)clearCart;
- (void)startListeningToCartChanges;
/// Stops the Firestore cart listener. Call on logout or when the listener is no longer needed.
- (void)stopListeningToCartChanges;
- (NSInteger)quantityForAccessory:(PetAccessory *)accessory;
- (void)updateQuantity:(NSInteger)newQuantity
              forItem:(CartItem *)item
           completion:(void (^ _Nullable)(BOOL success))completion;
- (void)removeItemForAccessory:(PetAccessory *)accessory;
- (PetAccessory *)accessoryForCartItem:(CartItem *)item inArray:(NSArray<PetAccessory *> *)accessories;
- (CartItem *)getCartItemForItemID:(NSString *)ItemID;

- (void)removeItem:(CartItem *)item;
- (void)removeItem:(CartItem *)item completion:(void (^ _Nullable)(BOOL success))completion;
/// Restores the most recent removal after its remote deletion has settled.
- (BOOL)undoLastRemoval;
- (BOOL)isSyncPendingForItem:(CartItem *)item;
- (BOOL)isQuantityUpdatePendingForItem:(CartItem *)item;
/// The existing catalogue/session ceiling; NSNotFound means availability is unknown.
- (NSInteger)availableQuantityForItem:(CartItem *)item;
- (BOOL)hasPendingSyncOperations;
- (NSInteger)totalItemsCount;
- (double)subtotalAmount;
- (double)totalAmount;
- (BOOL)isCartEmpty;
- (BOOL)shouldConfirmProviderSwitchForItem:(CartItem *)item;
/// Read-only provider compatibility check shared by previews and mutations.
- (BOOL)shouldConfirmProviderSwitchForProviderID:(nullable NSString *)providerID;
- (nullable PPCartAddProjection *)projectionForAddingItem:(CartItem *)item;
- (void)clearCartAndSyncToFirestoreWithCompletion:(void (^ _Nullable)(BOOL success))completion;
- (void)clearCartAndSyncToFirestore;
- (void)removePurchasedItems:(NSArray<CartItem *> *)purchasedItems
                  completion:(void (^ _Nullable)(BOOL success))completion;
- (void)refreshPricingConfiguration;
- (double)pp_currentCheckoutShippingFee;
- (double)pp_checkoutShippingFeeForItems:(nullable NSArray<CartItem *> *)items;
- (void)fetchLatestPricingConfigurationWithCompletion:(void (^ _Nullable)(double deliveryFee, NSError * _Nullable error))completion;
- (void)refreshCartStockAvailabilityIfNeededWithCompletion:(void (^ _Nullable)(BOOL updated))completion;
- (void)refreshCartStockAvailabilityForced:(BOOL)forced
                                completion:(void (^ _Nullable)(BOOL updated))completion;
- (void)revalidateCartItemsWithCompletion:(nullable void (^)(NSArray<CartItem *> *clampedItems, NSArray<CartItem *> *outOfStockItems, NSString *branchName))completion;
@end

NS_ASSUME_NONNULL_END
