//
//  PPAdSharingHelper.h
//  Pure Pets
//
//  Created by Mohammed Ahmed on 15/01/2026.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface PPAdSharingHelper : NSObject
+ (void)sharePetAd:(PetAd *)petAd fromViewController:(UIViewController *)viewController NS_SWIFT_NAME(sharePetAd(_:from:));
+ (void)shareItem:(id)item fromViewController:(UIViewController *)viewController NS_SWIFT_NAME(shareItem(_:from:));
/// Text/link share for owned public listings. No synchronous image downloads.
+ (BOOL)shareMyListing:(id)item fromViewController:(UIViewController *)viewController
    NS_SWIFT_NAME(shareMyListing(_:from:));
@end

NS_ASSUME_NONNULL_END
