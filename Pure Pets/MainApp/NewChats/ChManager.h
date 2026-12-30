//
//  ChManager.h
//  Pure Pets
//
//  Created by Mohammed Ahmed on 28/07/2025.
//


// ChManager.h
// Pure Pets
//
// Created by Mohammed Ahmed on [Date].

#import <Foundation/Foundation.h>
#import "ChatThreadModel.h"
@protocol FIRListenerRegistration;
typedef void (^ChThreadFetchCompletion)(ChatThreadModel * _Nullable thread);

@class ChatMessageModel, PetAd, PetAccessory;
NS_ASSUME_NONNULL_BEGIN

typedef void (^ChMessageObservationCompletion)(NSArray<ChatMessageModel *> *messages,
                                                BOOL initialLoadCompleted,
                                                BOOL canLoadOlder,
                                                NSError * _Nullable error);

@protocol ChManagerDelegate <NSObject>
/// Called whenever a chat’s peer goes online/offline
- (void)chat:(ChatThreadModel *_Nullable)chat didUpdateOnlineStatus:(BOOL)status;
 
@end

@interface ChManager : NSObject

- (void)sendMessage:(ChatMessageModel *)msg
           inThread:(NSString *)threadID
           senderID:(NSString *)senderID
         completion:(void (^)(NSError * _Nullable error))completion;


- (void)sendImageMessage:(UIImage *)image
                 message:(ChatMessageModel *)msg
                inThread:(NSString *)threadID
                progress:(void (^)(CGFloat progress))progress
              completion:(void (^)(NSError * _Nullable error))completion;


// Send a video message: uploads video, sets fileURL, and then sends message
- (void)sendVideoMessage:(NSURL *)videoURL
                 message:(ChatMessageModel *)msg
                inThread:(NSString *)threadID
              completion:(void (^)(NSError * _Nullable error))completion;;
- (nullable id<FIRListenerRegistration>)listenForOtherUserTypingInThread:(NSString *)threadID
                                      otherUser:(NSString *)otherUserID
                                                              completion:(void (^)(BOOL isTyping))completion;
@property (nonatomic, weak) id<ChManagerDelegate> delegate;
+ (instancetype)sharedManager;
@property (nonatomic, strong) NSString *AccessToken;
// Observe all chat threads for a user
 
// Stop listening
- (void)stopListening;

- (void)createOrGetChatThreadWithUser:(UserModel *)otherUser
                           completion:(void (^)(ChatThreadModel * _Nullable thread, NSError * _Nullable error))completion;
- (void)createOrGetChatThreadWithUser:(UserModel *)otherUser
                          contextType:(nullable NSString *)contextType
                            contextID:(nullable NSString *)contextID
                           completion:(void (^)(ChatThreadModel * _Nullable thread, NSError * _Nullable error))completion;
- (void)startListeningForOtherUserTypingInThread:(NSString *)threadID
                                      otherUser:(NSString *)otherUserID
                                      completion:(void (^)(BOOL isTyping))completion;
- (void)stopListeningForOtherUserTypingInThread:(NSString *)threadID
                                      otherUser:(NSString *)otherUserID;
+ (CGFloat)heightForMessage:(NSString *)text onController:(UIViewController *)cont;

- (void)setTyping:(BOOL)isTyping
         inThread:(NSString *)threadID
           byUser:(NSString *)userID;


+ (NSString *)formattedLastSeen:(NSDate *)date;

@property (nonatomic, strong) AVAudioPlayer *globalPlayer;
@property (nonatomic, strong) NSArray<ChatThreadModel *> *chatsArray;

/// Set the user’s online flag (YES/NO) and update lastSeen to server timestamp
- (void)setOnline:(BOOL)isOnline
        forUserID:(NSString *)userID
       completion:(void(^)(NSError * _Nullable error))completion;

/// Update only lastSeen (to server timestamp) without touching online flag
- (void)updateLastSeenForUserID:(NSString *)userID
                     completion:(void(^)(NSError * _Nullable error))completion;
+ (void)chatWith:(UserModel *)user FromController:(UIViewController *)controller;
- (void)checkChatAvailabilityForUser:(NSString *)toUserID
                          completion:(void (^)(BOOL available, NSString * _Nullable reason))completion;
- (void)checkUserAvailabilityForUser:(NSString *)toUserID
                          completion:(void (^)(BOOL available, NSString * _Nullable reason))completion;
- (void)openSupportChatFromController:(UIViewController *)controller
    NS_SWIFT_NAME(openSupportChat(from:));
- (void)openSupportChatFromController:(UIViewController *)controller
                  initialInquiryDraft:(nullable NSString *)initialInquiryDraft
    NS_SWIFT_NAME(openSupportChat(from:initialInquiryDraft:));
- (void)openSupportChatFromController:(UIViewController *)controller
                  initialInquiryDraft:(nullable NSString *)initialInquiryDraft
                      attachedOrderID:(nullable NSString *)attachedOrderID
                         orderPreview:(nullable NSDictionary<NSString *, id> *)orderPreview;
/// A topic is attached only to outgoing messages from this presentation.
- (void)openSupportChatFromController:(UIViewController *)controller
                  initialInquiryDraft:(nullable NSString *)initialInquiryDraft
                          generalTopic:(nullable NSString *)topic
                            canPresent:(BOOL (^ _Nullable)(void))canPresent
                            completion:(void (^ _Nullable)(BOOL presented))completion;
- (void)openSupportChatFromController:(UIViewController *)controller
                  initialInquiryDraft:(nullable NSString *)initialInquiryDraft
                          generalTopic:(nullable NSString *)topic
                       attachedOrderID:(nullable NSString *)attachedOrderID
                          orderPreview:(nullable NSDictionary<NSString *, id> *)orderPreview
                            canPresent:(BOOL (^ _Nullable)(void))canPresent
                            completion:(void (^ _Nullable)(BOOL presented))completion;
/// Opens a pending conversation before resolving an optional peer UID.
/// Completion follows a visible, authorized chat or a dismissed/cancelled opening.
- (void)openChatFromController:(UIViewController *)controller
                          user:(nullable UserModel *)user
                       peerUID:(nullable NSString *)peerUID
                   contextType:(nullable NSString *)contextType
                     contextID:(nullable NSString *)contextID
                         petAd:(nullable PetAd *)petAd
                     accessory:(nullable PetAccessory *)accessory
                  inquiryDraft:(nullable NSString *)draft
                    canPresent:(BOOL (^ _Nullable)(void))canPresent
                    completion:(void (^ _Nullable)(BOOL presented))completion
    NS_SWIFT_NAME(openChat(from:user:peerUID:contextType:contextID:petAd:accessory:inquiryDraft:canPresent:completion:));
- (void)startListeningForThreadMessages:(NSArray<ChatThreadModel *> *)threads;

/// Observes the active conversation and returns the complete ordered page on
/// every snapshot. The UI bridge owns the page size and can restart this
/// observer with a larger limit when the user requests older messages.
- (void)startObservingMessagesInThreadID:(NSString *)threadID
                                   limit:(NSInteger)limit
                              completion:(ChMessageObservationCompletion)completion
    NS_SWIFT_NAME(startObservingMessages(inThreadID:limit:completion:));
- (void)stopObservingMessagesInThreadID:(NSString *)threadID
    NS_SWIFT_NAME(stopObservingMessages(inThreadID:));

- (void)stopAllThreadMessageListeners;

- (void)deleteChatThreadWithID:(NSString *)threadID
                    completion:(void (^)(NSError * _Nullable error))completion;

- (void)editMessageWithID:(NSString *)messageID
                 threadID:(NSString *)threadID
                     text:(NSString *)text
         expectedRevision:(NSInteger)expectedRevision
               completion:(void (^)(NSError * _Nullable error))completion
    NS_SWIFT_NAME(editMessage(id:threadID:text:expectedRevision:completion:));

/// Redacts a sender-owned message through the audited backend lifecycle.
- (void)unsendMessageWithID:(NSString *)messageID
                   threadID:(NSString *)threadID
                 completion:(void (^)(NSError * _Nullable error))completion;

- (void)startChatWith:(UserModel *)user fromController:(UIViewController *)controller;
// Thread actions
- (void)muteThreadWithID:(NSString *)threadID
                 muted:(BOOL)muted
             completion:(void (^)(NSError * _Nullable error))completion;
- (void)binThreadWithID:(NSString *)threadID
                binned:(BOOL)binned
            completion:(void (^)(NSError * _Nullable error))completion;
- (void)reportThread:(ChatThreadModel *)thread
              reason:(nullable NSString *)reason
          completion:(void (^)(NSError * _Nullable error))completion;
/// Bind the report to the account that opened the sheet. On success, duplicate
/// means the original report was retained and the new details were not added.
- (void)reportThread:(ChatThreadModel *)thread
              reason:(nullable NSString *)reason
         reporterUID:(NSString *)reporterUID
          completion:(void (^)(BOOL duplicate, NSError * _Nullable error))completion
    NS_SWIFT_NAME(reportThread(_:reason:reporterUID:completion:));
- (void)setPeerBlockedForThread:(ChatThreadModel *)thread
                        blocked:(BOOL)blocked
                     completion:(void (^)(NSError * _Nullable error))completion
    NS_SWIFT_NAME(setPeerBlocked(for:blocked:completion:));

+ (void)setOnline:(BOOL)online orText:(NSString *)TXT onLabel:(UILabel *)label;

- (_Nullable id<FIRListenerRegistration>)getListenerFromObserveChatThreadsForUserID:(NSString *)userID
                                completion:(void (^)(NSArray<ChatThreadModel *> *threads,
                                                     NSError *  error))completion;

+ (UIImage *)createCircleWithColor:(UIColor *)color size:(CGFloat)size ;
+ (void)fetchThreadWithID:(NSString *)threadID
               completion:(ChThreadFetchCompletion)completion;

@property (nonatomic, strong) NSDictionary<NSString *, NSNumber *> *unreadCounts;
#pragma mark - Message Status Flow Helpers
@property (nonatomic, assign) BOOL isHandlingNotificationHandoff;
@property (nonatomic, copy, nullable) NSString *activeThreadID;
/// Mark a message as DELIVERED when receiver snapshot is observed
- (void)markMessageAsDelivered:(NSString *)messageID
                       threadID:(NSString *)threadID;
+ (void)playIncomingMessageFeedback;
/// Mark all messages as READ in a thread (called when chat opens)
- (void)markMessagesAsReadInThread:(NSString *)threadID
                          fromUser:(NSString *)senderID;

- (void)startGlobalUnreadListenerForUser:(NSString *)userID;
@property (nonatomic, strong, nullable) id<FIRListenerRegistration> globalUnreadListener;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *liveUnreadCounts;
@property (nonatomic, strong, nullable) NSMutableDictionary<NSString *, ChatMessageModel *> *latestUnreadMessages;

+ (UIImage *)normalizedImage:(UIImage *)image;
- (_Nullable id<FIRListenerRegistration>)
observeChatThreadsWithUnreadCountsForUserID:(NSString *)userID
                                 completion:(void (^)(NSArray<ChatThreadModel *> *threads,
                                                      NSError * _Nullable error))completion;
- (void)syncPendingDeliveriesForUser:(nullable NSString *)userID
                          completion:(nullable void (^)(void))completion;
- (void)startGlobalIncomingMessageListenerForUser:(NSString *)userID;
- (NSSet<NSString *> *)mutedThreadIDs;
//- (void)startGlobalDeliveryListenerForUser:(NSString *)userID;
@end

NS_ASSUME_NONNULL_END

 
