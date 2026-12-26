//
//  PPOrderDetailsRouter.h
//  Pure Pets
//
//  Single reversible route seam for the customer order-details experience.
//  The legacy OrderDetailsViewController remains available as a fail-safe.
//

#import <UIKit/UIKit.h>
#import "OrderDetailsViewController.h"

NS_ASSUME_NONNULL_BEGIN

@interface PPOrderDetailsRouter : NSObject

+ (UIViewController *)controllerWithOrder:(PPOrder *)order;

+ (UIViewController *)controllerWithOrder:(PPOrder *)order
                   entryPresentationState:(PPOrderDetailsEntryPresentationState)state
                                    message:(nullable NSString *)message;

/// Push must name its recipient. The inbox additionally binds the original
/// UsersCol/{uid} listener to every recipient field in the document.
+ (nullable NSString *)notificationRecipientForPayload:(NSDictionary<NSString *, id> *)payload
                                           inboxOwner:(nullable NSString *)owner
    NS_SWIFT_NAME(notificationRecipient(for:inboxOwner:));

/// A notification can request focus only within the verified order’s existing parcels.
+ (void)configureFulfillmentFocus:(NSString *)fulfillmentID onController:(UIViewController *)controller
    NS_SWIFT_NAME(configureFulfillmentFocus(_:on:));

/// Presents the confirmed-order receipt once. Returns NO if the source is not ready.
+ (BOOL)presentCheckoutSuccessFrom:(UIViewController *)presenter
                             order:(PPOrder *)order
                           message:(nullable NSString *)message
    NS_SWIFT_NAME(presentCheckoutSuccess(from:order:message:));

@end

NS_ASSUME_NONNULL_END
