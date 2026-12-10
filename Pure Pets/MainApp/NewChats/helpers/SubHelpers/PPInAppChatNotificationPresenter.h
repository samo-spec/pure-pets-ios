//
//  PPInAppChatNotificationPresenter.h
//  Pure Pets
//

#import <Foundation/Foundation.h>

@class ChatThreadModel;
@class ChatMessageModel;

NS_ASSUME_NONNULL_BEGIN

@interface PPInAppChatNotificationPresenter : NSObject

+ (instancetype)sharedPresenter;

- (void)showChatNotificationForThread:(nullable ChatThreadModel *)thread
                              message:(ChatMessageModel *)message
                             userInfo:(NSDictionary<NSString *, id> *)userInfo;

/// Presents a non-chat foreground push in the same passthrough overlay used by
/// chat. Returns NO only when a safe foreground scene cannot host the banner.
- (void)presentSystemNotificationWithTitle:(nullable NSString *)title
                                      body:(nullable NSString *)body
                          requestIdentifier:(nullable NSString *)requestIdentifier
                                   userInfo:(NSDictionary<NSString *, id> *)userInfo
                                 completion:(void (^)(BOOL didPresent))completion;

/// Main-thread query used to avoid duplicating the specialized chat banner,
/// while retaining a native fallback if the Firestore listener is late.
- (BOOL)isShowingChatNotificationForThreadID:(NSString *)threadID;

- (void)dismissCurrentNotificationAnimated:(BOOL)animated;

@end

NS_ASSUME_NONNULL_END
