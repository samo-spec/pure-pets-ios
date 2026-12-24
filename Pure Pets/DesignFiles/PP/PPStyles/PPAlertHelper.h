// Compatibility import for Objective-C callers. The Swift bridge must not import this header.
#import <UIKit/UIKit.h>
#import <Pure_Pets-Swift.h>

NS_ASSUME_NONNULL_BEGIN
typedef void (^AlertCompletionBlock)(NSString * _Nullable text, BOOL didConfirm);
typedef void (^PPAlertSimpleActionBlock)(void);
NS_ASSUME_NONNULL_END
