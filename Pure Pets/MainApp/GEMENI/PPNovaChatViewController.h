//
//  PPNovaChatViewController.h
//  Pure Pets
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface PPNovaChatViewController : UIViewController

+ (void)presentNovaFromViewController:(UIViewController *)presentingVC;
+ (void)presentNovaFromViewController:(UIViewController *)presentingVC
                         initialDraft:(nullable NSString *)initialDraft;

/// Opt-in only. Return a visible customer question to the hub for review.
+ (void)presentNovaFromViewController:(UIViewController *)presentingVC
                         initialDraft:(nullable NSString *)initialDraft
                        supportReview:(void (^ _Nullable)(NSString *question))review;

@end

NS_ASSUME_NONNULL_END
