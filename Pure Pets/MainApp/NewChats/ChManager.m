 //
//  ChManager 2.h
//  Pure Pets
//
//  Created by Mohammed Ahmed on 28/07/2025.
//


// ChManager.m
// Pure Pets
//
// Created by Mohammed Ahmed on [Date].

static NSString * const kPresenceCol  = @"UserPresence";
static NSString * const kFieldOnline  = @"online";
static NSString * const kFieldisOnline  = @"isOnline";
static NSString * const kFieldLastSeen = @"lastSeen";
static NSString * const kPPSupportAvatarToken = @"purepets://support-logo";
@import FirebaseAuth;
static NSString * const PURE_PETS_OFFICIAL_USER_ID = @"PUIDPOFFICILAL20262214";
static NSString * const kPPSupportOfficialActorKey = @"support:official";
static NSString * const kPPChatNotificationsPreferenceKey = @"notificationsSet";
static NSString * const kPPMessagesPrivacyPreferenceKey = @"messagesPrivacyValue";
@import Firebase;
@import FirebaseFirestore;
@import FirebaseStorage;
@import FirebaseFunctions;
#import "ChManager.h"
#import "PPChatFeedbackManager.h"
#import <UIKit/UIKit.h>
#import <math.h>
#import "PPOverlayCoordinator.h"
#import "UserManager.h"
#import "UserModel.h"
#import "PPFirebaseSessionBridge.h"
#import "PPAlertHelper.h"
#import "PPInAppChatNotificationPresenter.h"

static BOOL PPChatAlertsAllowed(void) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    BOOL notificationsEnabled = YES;
    if ([defaults objectForKey:kPPChatNotificationsPreferenceKey]) {
        notificationsEnabled = [defaults boolForKey:kPPChatNotificationsPreferenceKey];
    }
    BOOL allowsIncomingConversations =
        [defaults integerForKey:kPPMessagesPrivacyPreferenceKey] != 1;
    return notificationsEnabled && allowsIncomingConversations;
}

static NSDate *PPThreadActivityDate(ChatThreadModel *thread) {
    if (![thread isKindOfClass:ChatThreadModel.class]) {
        return [NSDate distantPast];
    }
    NSDate *lastMessageAt = thread.lastMessageAt;
    NSDate *timestamp = thread.timestamp;

    BOOL hasValidLast = lastMessageAt && ![lastMessageAt isEqual:[NSDate distantPast]];
    BOOL hasValidTs   = timestamp && ![timestamp isEqual:[NSDate distantPast]];

    if (hasValidLast && hasValidTs) {
        return ([lastMessageAt compare:timestamp] == NSOrderedAscending) ? timestamp : lastMessageAt;
    }
    if (hasValidLast) return lastMessageAt;
    if (hasValidTs)   return timestamp;

    return [NSDate distantPast];
}

static NSString *PPSupportTrimmedString(id value) {
    if (![value isKindOfClass:NSString.class]) {
        return @"";
    }
    return [(NSString *)value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static NSError *PPChatMediaStorageError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:@"PPChatMedia"
                               code:code
                           userInfo:@{NSLocalizedDescriptionKey: message ?: @"Chat media could not be reused or uploaded."}];
}

static BOOL PPChatStorageObjectNotFound(NSError *error) {
    return error && error.code == FIRStorageErrorCodeObjectNotFound;
}

static FIRStorageReference *PPChatStorageReferenceForURL(NSString *URLString) {
    NSString *candidateURL = PPSupportTrimmedString(URLString);
    if (candidateURL.length == 0) return nil;
    @try {
        return [[FIRStorage storage] referenceForURL:candidateURL];
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static BOOL PPChatStorageURLMatchesReference(NSString *URLString, FIRStorageReference *reference) {
    if (!reference) return NO;
    FIRStorageReference *candidate = PPChatStorageReferenceForURL(URLString);
    return candidate &&
           [candidate.fullPath isEqualToString:reference.fullPath] &&
           [candidate.bucket isEqualToString:reference.bucket];
}

// Mirrors the server's canonical message-object identity and also accepts
// legacy per-attempt suffixes (messageID.attempt.ext) for safe recovery.
static BOOL PPChatStorageReferenceBelongsToMessage(
    FIRStorageReference *reference,
    NSString *threadID,
    NSString *messageID
) {
    if (!reference || threadID.length == 0 || messageID.length == 0) return NO;

    NSString *expectedBucket = [[[FIRStorage storage] reference] bucket] ?: @"";
    if (expectedBucket.length > 0 && ![reference.bucket isEqualToString:expectedBucket]) return NO;

    NSString *threadPrefix = [NSString stringWithFormat:@"Chats/%@/", threadID];
    NSString *fileNamePrefix = [NSString stringWithFormat:@"%@.", messageID];
    NSString *fullPath = reference.fullPath ?: @"";
    NSString *fileName = fullPath.lastPathComponent ?: @"";
    return [fullPath hasPrefix:threadPrefix] && [fileName hasPrefix:fileNamePrefix];
}

static BOOL PPChatStorageReferenceMatchesStickerPath(
    FIRStorageReference *reference,
    NSString *storagePath
) {
    NSString *expectedPath = PPSupportTrimmedString(storagePath);
    if (!reference || expectedPath.length == 0) return NO;
    if (![expectedPath hasPrefix:@"stickers/"] && ![expectedPath hasPrefix:@"sticker/"]) return NO;

    NSString *expectedBucket = [[[FIRStorage storage] reference] bucket] ?: @"";
    return (expectedBucket.length == 0 || [reference.bucket isEqualToString:expectedBucket]) &&
           [reference.fullPath isEqualToString:expectedPath];
}

static BOOL PPChatMediaMetadataMatches(FIRStorageMetadata *stored,
                                       NSString *senderID,
                                       NSString *threadID,
                                       NSString *messageID,
                                       NSString *mediaType,
                                       NSString *contentType,
                                       int64_t expectedSize) {
    if (!stored || expectedSize <= 0) return NO;
    NSDictionary *custom = stored.customMetadata ?: @{};
    int64_t storedSize = stored.size;
    return [PPSupportTrimmedString(custom[@"uploaded_by"]) isEqualToString:senderID] &&
           [PPSupportTrimmedString(custom[@"thread_id"]) isEqualToString:threadID] &&
           [PPSupportTrimmedString(custom[@"message_id"]) isEqualToString:messageID] &&
           [PPSupportTrimmedString(custom[@"media_type"]) isEqualToString:mediaType] &&
           [PPSupportTrimmedString(stored.contentType) isEqualToString:contentType] &&
           // A stable message path may only be reused for the exact same
           // bytes. Matching owner/path metadata alone can hide a stale or
           // replaced object and silently attach the wrong media to a retry.
           storedSize == expectedSize &&
           storedSize < 50 * 1024 * 1024;
}

// Stable client-side media identity per chat message. A retry first resolves
// the existing object and reuses its URL; it uploads only when the path is absent.
static void PPResolveOrUploadChatMedia(FIRStorageReference *reference,
                                       NSData * _Nullable data,
                                       NSURL * _Nullable fileURL,
                                       FIRStorageMetadata *metadata,
                                       int64_t expectedSize,
                                       NSString *senderID,
                                       NSString *threadID,
                                       NSString *messageID,
                                       NSString *mediaType,
                                       NSString * _Nullable existingDownloadURL,
                                       void (^ _Nullable progress)(CGFloat),
                                       void (^completion)(NSURL * _Nullable URL, NSError * _Nullable error)) {
    if (!reference || !metadata || expectedSize <= 0 || senderID.length == 0 ||
        threadID.length == 0 || messageID.length == 0 || !completion ||
        ((data == nil) == (fileURL == nil))) {
        completion(nil, PPChatMediaStorageError(400, @"Invalid chat media upload parameters."));
        return;
    }

    [reference metadataWithCompletion:^(FIRStorageMetadata * _Nullable existing, NSError * _Nullable metadataError) {
        if (existing) {
            if (!PPChatMediaMetadataMatches(existing, senderID, threadID, messageID,
                                             mediaType, metadata.contentType, expectedSize)) {
#if DEBUG
                NSLog(@"[ChatMediaUpload] stage=metadata_identity_conflict media=%@ expectedBytes=%lld storedBytes=%lld",
                      mediaType, expectedSize, existing.size);
#endif
                completion(nil, PPChatMediaStorageError(409, @"The message media identity is already bound to a different upload."));
                return;
            }
            if (PPChatStorageURLMatchesReference(existingDownloadURL, reference)) {
                completion([NSURL URLWithString:existingDownloadURL], nil);
                return;
            }
            [reference downloadURLWithCompletion:^(NSURL * _Nullable URL, NSError * _Nullable error) {
                completion(URL, error ?: (URL ? nil : PPChatMediaStorageError(502, @"The existing media URL is unavailable.")));
            }];
            return;
        }

        if (!PPChatStorageObjectNotFound(metadataError)) {
#if DEBUG
            NSLog(@"[ChatMediaUpload] stage=metadata_lookup media=%@ domain=%@ code=%ld",
                  mediaType, metadataError.domain ?: @"", (long)metadataError.code);
#endif
            completion(nil, metadataError ?: PPChatMediaStorageError(500, @"The existing media object could not be verified."));
            return;
        }

        FIRStorageUploadTask *task = data
            ? [reference putData:data metadata:metadata]
            : [reference putFile:fileURL metadata:metadata];

        [task observeStatus:FIRStorageTaskStatusProgress handler:^(FIRStorageTaskSnapshot *snapshot) {
            if (!progress || snapshot.progress.totalUnitCount <= 0) return;
            CGFloat value = (CGFloat)snapshot.progress.completedUnitCount /
                            (CGFloat)snapshot.progress.totalUnitCount;
            progress(value);
        }];

        [task observeStatus:FIRStorageTaskStatusFailure handler:^(FIRStorageTaskSnapshot *snapshot) {
#if DEBUG
            NSLog(@"[ChatMediaUpload] stage=upload media=%@ domain=%@ code=%ld",
                  mediaType, snapshot.error.domain ?: @"", (long)snapshot.error.code);
#endif
            completion(nil, snapshot.error ?: PPChatMediaStorageError(500, @"Chat media upload failed."));
        }];

        [task observeStatus:FIRStorageTaskStatusSuccess handler:^(__unused FIRStorageTaskSnapshot *snapshot) {
            [reference downloadURLWithCompletion:^(NSURL * _Nullable URL, NSError * _Nullable error) {
#if DEBUG
                if (error) {
                    NSLog(@"[ChatMediaUpload] stage=download_url media=%@ domain=%@ code=%ld",
                          mediaType, error.domain ?: @"", (long)error.code);
                }
#endif
                completion(URL, error ?: (URL ? nil : PPChatMediaStorageError(502, @"The uploaded media URL is unavailable.")));
            }];
        }];
    }];
}

static BOOL PPChatFunctionErrorIsDefinitive(NSError *error) {
    if (!error || ![error.domain isEqualToString:@"com.firebase.functions"]) return NO;
    switch ((FIRFunctionsErrorCode)error.code) {
        case FIRFunctionsErrorCodeInvalidArgument:
        case FIRFunctionsErrorCodeNotFound:
        case FIRFunctionsErrorCodePermissionDenied:
        case FIRFunctionsErrorCodeFailedPrecondition:
        case FIRFunctionsErrorCodeUnauthenticated:
            return YES;
        default:
            return NO;
    }
}

static UserModel *PPSupportUserFromConfig(NSDictionary *config) {
    NSString *supportUserId = PPSupportTrimmedString(config[@"supportUserId"]);

    if (supportUserId.length == 0) {
        NSLog(@"⚠️ [SupportChat] CommerceConfig/supportChat is missing supportUserId. "
              @"Falling back to official UID: %@", PURE_PETS_OFFICIAL_USER_ID);
        supportUserId = PURE_PETS_OFFICIAL_USER_ID;
    }

    if (![supportUserId isEqualToString:PURE_PETS_OFFICIAL_USER_ID]) {
        NSLog(@"⚠️ [SupportChat] Firestore supportUserId (%@) does not match official UID (%@). "
              @"Using the canonical support account for this session.",
              supportUserId, PURE_PETS_OFFICIAL_USER_ID);
        supportUserId = PURE_PETS_OFFICIAL_USER_ID;
    }

    UserModel *supportUser = [UserModel new];
    supportUser.ID = supportUserId;
    supportUser.UserName = kLang(@"chat_header_support") ?: @"Pure Pets Support";
    supportUser.UserImageUrl = [NSURL URLWithString:kPPSupportAvatarToken];
    return supportUser;
}

static NSString *PPSupportUserActorKey(NSString *uid) {
    NSString *safeUID = PPSupportTrimmedString(uid);
    return safeUID.length > 0 ? [NSString stringWithFormat:@"user:%@", safeUID] : @"";
}

static BOOL PPSupportArrayContainsString(id value, NSString *needle) {
    NSString *safeNeedle = PPSupportTrimmedString(needle);
    if (![value isKindOfClass:NSArray.class] || safeNeedle.length == 0) {
        return NO;
    }
    for (id candidate in (NSArray *)value) {
        if ([PPSupportTrimmedString(candidate) isEqualToString:safeNeedle]) {
            return YES;
        }
    }
    return NO;
}

static BOOL PPSupportThreadDataCanAcceptCustomerMessage(NSDictionary *data,
                                                        NSString *customerID,
                                                        NSString *supportUserID) {
    if (![data isKindOfClass:NSDictionary.class]) {
        return NO;
    }

    NSString *safeCustomerID = PPSupportTrimmedString(customerID);
    NSString *safeSupportUserID = PPSupportTrimmedString(supportUserID).length > 0
        ? PPSupportTrimmedString(supportUserID)
        : PURE_PETS_OFFICIAL_USER_ID;
    if (safeCustomerID.length == 0 || safeSupportUserID.length == 0) {
        return NO;
    }

    BOOL hasCustomerUID = PPSupportArrayContainsString(data[@"participantUids"], safeCustomerID) ||
        PPSupportArrayContainsString(data[@"members"], safeCustomerID);
    BOOL hasSupportUID = PPSupportArrayContainsString(data[@"participantUids"], safeSupportUserID) ||
        PPSupportArrayContainsString(data[@"members"], safeSupportUserID);
    BOOL hasCustomerActor = PPSupportArrayContainsString(data[@"participantKeys"], PPSupportUserActorKey(safeCustomerID));
    BOOL hasSupportActor = PPSupportArrayContainsString(data[@"participantKeys"], kPPSupportOfficialActorKey);

    return hasCustomerUID && hasSupportUID && hasCustomerActor && hasSupportActor;
}

static void PPSupportPresentUnavailableAlert(UIViewController *controller, NSString *message) {
    if (!controller) {
        return;
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        // Resolve + verify the presenter can actually present right now
        void (^tryPresent)(int) = ^(int attempt) {
            UIViewController *presenter = [PPOverlayCoordinator pp_resolvedPresenterFrom:controller];
            if (!presenter || ![PPOverlayCoordinator pp_canPresentFrom:presenter]) {
                if (attempt < 1) {
                    // VC may be mid-transition — retry once after a short delay
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)),
                                   dispatch_get_main_queue(), ^{
                        UIViewController *retry = [PPOverlayCoordinator pp_resolvedPresenterFrom:controller];
                        if (retry && [PPOverlayCoordinator pp_canPresentFrom:retry]) {
                            [PPAlertHelper showErrorIn:retry
                                                 title:(kLang(@"chat_header_support") ?: @"Pure Pets Support")
                                              subtitle:(message.length ? message : (kLang(@"Support chat is temporarily unavailable.") ?: @"Support chat is temporarily unavailable."))];
                        }
                    });
                }
                return;
            }

            [PPAlertHelper showErrorIn:presenter
                                 title:(kLang(@"chat_header_support") ?: @"Pure Pets Support")
                              subtitle:(message.length ? message : (kLang(@"Support chat is temporarily unavailable.") ?: @"Support chat is temporarily unavailable."))];
        };
        tryPresent(0);
    });
}


@interface ChManager ()
@property (nonatomic, strong) FIRFirestore *firestore;
@property (nonatomic, strong, nullable) id<FIRListenerRegistration> listener;
@property (nonatomic, strong) NSMutableDictionary<NSString *, id<FIRListenerRegistration>> *presenceListeners;
@property (nonatomic, strong) NSMutableSet<NSString *> *mutedThreadIDsStorage;

@property (nonatomic, strong) NSMutableDictionary<NSString *, id<FIRListenerRegistration>> *threadMessageListeners;
@property (nonatomic, strong) NSMutableDictionary<NSString *, id<FIRListenerRegistration>> *activeMessageListeners;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSMutableSet<NSString *> *> *knownMessageIDsByThread;
@property (nonatomic, assign) BOOL didFinishInitialMessageSync;
@property (nonatomic, strong) NSMutableSet<NSString *> *initialSyncedThreads;
@property (nonatomic, strong) NSCache<NSString *, NSNumber *> *supportThreadClassificationCache;
//@property (nonatomic, strong) id<FIRListenerRegistration> globalDeliveryListener;
@property (nonatomic, strong, nullable) id<FIRListenerRegistration> globalIncomingListener;
@property (nonatomic, copy, nullable) NSString *globalIncomingListenerUserID;
@property (nonatomic, copy, nullable) NSString *globalUnreadListenerUserID;
@property (nonatomic, copy, nullable) NSString *deliverySyncInFlightUserID;
@property (nonatomic, copy, nullable) NSString *lastDeliverySyncUserID;
@property (nonatomic, strong, nullable) NSDate *lastDeliverySyncCompletedAt;

- (void)pp_invokeChatCallableNamed:(NSString *)callableName
                           payload:(NSDictionary *)payload
                        completion:(void (^)(NSDictionary * _Nullable data,
                                             NSError * _Nullable error))completion;
- (void)pp_invokeChatCommandForThreadID:(NSString *)threadID
                                  action:(NSString *)action
                                 payload:(nullable NSDictionary *)payload
                              completion:(void (^)(NSDictionary * _Nullable data,
                                                   NSError * _Nullable error))completion;

- (void)pp_presentForegroundChatNotificationForThreadID:(NSString *)threadID
                                                message:(ChatMessageModel *)message
                                         receiverUserID:(NSString *)receiverUserID;

@end

@implementation ChManager
+ (instancetype)sharedManager {
    static ChManager *sharedInstance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        sharedInstance = [[ChManager alloc] init];
        sharedInstance.firestore = [FIRFirestore firestore];
        sharedInstance.presenceListeners = [NSMutableDictionary dictionary];
        
        sharedInstance.threadMessageListeners = [NSMutableDictionary dictionary];
        sharedInstance.activeMessageListeners = [NSMutableDictionary dictionary];
        if (!sharedInstance.knownMessageIDsByThread) {
            sharedInstance.knownMessageIDsByThread = [NSMutableDictionary dictionary];
        }        sharedInstance.didFinishInitialMessageSync = NO;
        sharedInstance.initialSyncedThreads = [NSMutableSet set];
        sharedInstance.supportThreadClassificationCache = [NSCache new];
        sharedInstance.supportThreadClassificationCache.countLimit = 200;
        
        sharedInstance.liveUnreadCounts = [NSMutableDictionary dictionary];
        sharedInstance.latestUnreadMessages = [NSMutableDictionary dictionary];
        sharedInstance.mutedThreadIDsStorage = [NSMutableSet set];
    });
    return sharedInstance;
}

- (NSString *)pp_authenticatedUIDForRequestedUID:(nullable NSString *)requestedUID
{
    NSString *authUID = [FIRAuth auth].currentUser.uid ?: @"";
    if (!authUID.length) {
        return @"";
    }
    if (requestedUID.length > 0 && ![requestedUID isEqualToString:authUID]) {
        NSLog(@"⚠️ [ChatAuth] UID mismatch for chat query. requested=%@ auth=%@. Using auth UID.", requestedUID, authUID);
    }
    return authUID;
}

- (NSArray<NSString *> *)pp_identityCandidatesForRequestedUID:(nullable NSString *)requestedUID
{
    NSMutableOrderedSet<NSString *> *ids = [NSMutableOrderedSet orderedSet];
    NSString *authUID = [FIRAuth auth].currentUser.uid ?: @"";
    NSString *modelID = UserManager.sharedManager.currentUser.ID ?: @"";
    NSString *requested = requestedUID ?: @"";

    if (authUID.length) [ids addObject:authUID];
    if (requested.length) [ids addObject:requested];
    if (modelID.length) [ids addObject:modelID];

    return ids.array ?: @[];
}

- (BOOL)pp_array:(NSArray<NSString *> * _Nullable)array containsAnyIdentity:(NSArray<NSString *> *)identityCandidates
{
    if (![array isKindOfClass:NSArray.class] || identityCandidates.count == 0) return NO;
    for (NSString *candidate in identityCandidates) {
        if (candidate.length > 0 && [array containsObject:candidate]) {
            return YES;
        }
    }
    return NO;
}

- (void)pp_invokeChatCallableNamed:(NSString *)callableName
                           payload:(NSDictionary *)payload
                        completion:(void (^)(NSDictionary * _Nullable data,
                                             NSError * _Nullable error))completion
{
    NSString *safeName = PPSupportTrimmedString(callableName);
    if (safeName.length == 0) {
        if (completion) {
            completion(nil, [NSError errorWithDomain:@"ChManager"
                                                 code:400
                                             userInfo:@{NSLocalizedDescriptionKey:
                                                            kLang(@"SomethingWentWrong")}]);
        }
        return;
    }

    FIRHTTPSCallable *callable =
        [[FIRFunctions functionsForRegion:@"us-central1"] HTTPSCallableWithName:safeName];
    callable.timeoutInterval = 30.0;
    [callable callWithObject:payload ?: @{}
                  completion:^(FIRHTTPSCallableResult * _Nullable result,
                               NSError * _Nullable error) {
        NSDictionary *data = [result.data isKindOfClass:NSDictionary.class]
            ? (NSDictionary *)result.data
            : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(data, error);
        });
    }];
}

- (void)pp_invokeChatCommandForThreadID:(NSString *)threadID
                                  action:(NSString *)action
                                 payload:(nullable NSDictionary *)payload
                              completion:(void (^)(NSDictionary * _Nullable data,
                                                   NSError * _Nullable error))completion
{
    NSString *safeThreadID = PPSupportTrimmedString(threadID);
    NSString *safeAction = PPSupportTrimmedString(action);
    if (safeThreadID.length == 0 || safeAction.length == 0) {
        if (completion) {
            completion(nil, [NSError errorWithDomain:@"ChManager"
                                                 code:400
                                             userInfo:@{NSLocalizedDescriptionKey:
                                                            kLang(@"SomethingWentWrong")}]);
        }
        return;
    }

    NSNumber *cachedSupport = [self.supportThreadClassificationCache objectForKey:safeThreadID];
    void (^invokeForClassification)(BOOL) = ^(BOOL supportThread) {
        [self.supportThreadClassificationCache setObject:@(supportThread) forKey:safeThreadID];
        NSMutableDictionary *command = [payload mutableCopy] ?: [NSMutableDictionary dictionary];
        command[@"action"] = safeAction;
        command[@"threadId"] = safeThreadID;
        [self pp_invokeChatCallableNamed:(supportThread ? @"supportChatCommand" : @"chatMessageCommand")
                                 payload:command.copy
                              completion:completion];
    };
    if (cachedSupport) {
        invokeForClassification(cachedSupport.boolValue);
        return;
    }

    FIRDocumentReference *threadRef =
        [[self.firestore collectionWithPath:@"Chats"] documentWithPath:safeThreadID];
    [threadRef getDocumentWithCompletion:^(FIRDocumentSnapshot * _Nullable snapshot,
                                           NSError * _Nullable readError) {
        if (readError || !snapshot.exists) {
            NSError *resolvedError = readError ?: [NSError errorWithDomain:@"ChManager"
                                                                       code:404
                                                                   userInfo:@{NSLocalizedDescriptionKey:
                                                                                  kLang(@"SomethingWentWrong")}];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(nil, resolvedError);
            });
            return;
        }
        NSDictionary *threadData = snapshot.data ?: @{};
        BOOL supportThread = [threadData[@"supportThread"] boolValue] ||
            [PPSupportTrimmedString(threadData[@"conversationType"]) isEqualToString:@"support"] ||
            [PPSupportTrimmedString(threadData[@"conversationType"]) isEqualToString:@"user_support"] ||
            [PPSupportTrimmedString(threadData[@"threadType"]) isEqualToString:@"support"];
        invokeForClassification(supportThread);
    }];
}

- (void)pp_openSupportChatWithUser:(UserModel *)supportUser
                         customerID:(NSString *)customerID
                 initialInquiryDraft:(nullable NSString *)initialInquiryDraft
                    fromController:(UIViewController *)controller
                       generalTopic:(nullable NSString *)topic
                    attachedOrderID:(nullable NSString *)attachedOrderID
                       orderPreview:(nullable NSDictionary<NSString *, id> *)orderPreview
                         canPresent:(BOOL (^ _Nullable)(void))canPresent
                         completion:(void (^ _Nullable)(BOOL presented))completion
{
    if (!supportUser || supportUser.ID.length == 0 || customerID.length == 0 || !controller) {
        if (completion) completion(NO);
        return;
    }

    __weak typeof(self) weakSelf = self;
    __weak UIViewController *weakController = controller;

    [self pp_openSupportChatViaCloudFunctionWithCustomerID:customerID completion:^(NSString * _Nullable threadId, NSError * _Nullable error) {
        UIViewController *strongController = weakController;
        if (!strongController || ![[FIRAuth auth].currentUser.uid isEqualToString:customerID] ||
            (canPresent && !canPresent())) {
            if (completion) completion(NO);
            return;
        }

        if (error || ![threadId isEqualToString:[ChatThreadModel canonicalSupportThreadIDForCustomerID:customerID]]) {
            if (completion) completion(NO);
            NSLog(@"❌ [SupportChat] Failed to create support thread: %@", error.localizedDescription ?: @"unknown error");
            NSString *message = error ? [PPFirebaseSessionBridge publicMessageForError:error fallbackKey:@"pp_support_open_failed"] : (kLang(@"pp_support_open_failed") ?: @"Could not open support chat right now.");
            PPSupportPresentUnavailableAlert(strongController, message);
            return;
        }

        // Fetch the created/existing thread
        FIRFirestore *db = weakSelf.firestore ?: [FIRFirestore firestore];
        FIRDocumentReference *threadRef = [[db collectionWithPath:@"Chats"] documentWithPath:threadId];
        [threadRef getDocumentWithCompletion:^(FIRDocumentSnapshot * _Nullable snapshot, NSError * _Nullable readError) {
            if (![[FIRAuth auth].currentUser.uid isEqualToString:customerID] ||
                (canPresent && !canPresent())) {
                if (completion) completion(NO);
                return;
            }
            if (readError || !snapshot.exists) {
                if (completion) completion(NO);
                NSLog(@"❌ [SupportChat] Failed to read support thread after creation: %@", readError.localizedDescription);
                NSString *message = readError
                    ? [PPFirebaseSessionBridge publicMessageForError:readError fallbackKey:@"pp_support_open_failed"]
                    : (kLang(@"pp_support_open_failed") ?: @"Could not open support chat right now.");
                PPSupportPresentUnavailableAlert(strongController, message);
                return;
            }

            NSDictionary *threadData = snapshot.data ?: @{};
            if (!PPSupportThreadDataCanAcceptCustomerMessage(threadData, customerID, PURE_PETS_OFFICIAL_USER_ID)) {
                if (completion) completion(NO);
                NSLog(@"❌ [SupportChat] Server-created thread is missing canonical participants");
                PPSupportPresentUnavailableAlert(
                    strongController,
                    kLang(@"pp_support_open_failed") ?: @"Could not open support chat right now."
                );
                return;
            }

            ChatThreadModel *thread = [[ChatThreadModel alloc] initWithDictionary:snapshot.data];
            thread.ID = snapshot.documentID;
            thread.otherUser = supportUser;
            thread.startsSupportInquiry = YES;
            thread.launchSupportTopic = topic;
            NSString *safeAttachedOrderID = PPSupportTrimmedString(attachedOrderID);
            if (safeAttachedOrderID.length > 0) {
                thread.launchAttachedOrderID = safeAttachedOrderID;
                thread.launchAttachedOrderPreview = orderPreview;
            }

            dispatch_async(dispatch_get_main_queue(), ^{
                if (![[FIRAuth auth].currentUser.uid isEqualToString:customerID] ||
                    (canPresent && !canPresent())) {
                    if (completion) completion(NO);
                    return;
                }
                NSString *draft = PPSupportTrimmedString(initialInquiryDraft);
                if (draft.length > 0 || topic.length > 0 || safeAttachedOrderID.length > 0) {
                    BOOL didPresent = [PPOverlayCoordinator pp_openChatThread:thread
                                                             supportInquiryDraft:draft
                                                                          fromVC:strongController];
                    if (completion) completion(didPresent);
                    if (!didPresent) {
                        PPSupportPresentUnavailableAlert(
                            strongController,
                            kLang(@"pp_support_open_failed") ?: @"Could not open support chat right now."
                        );
                    }
                } else {
                    [PPOverlayCoordinator pp_openChatThread:thread fromVC:strongController];
                    if (completion) completion(YES);
                }
            });
        }];
    }];
}

- (void)pp_openSupportChatViaCloudFunctionWithCustomerID:(NSString *)customerID
                                              completion:(void (^)(NSString * _Nullable threadId, NSError * _Nullable error))completion
{
    NSString *safeCustomerID = PPSupportTrimmedString(customerID);
    if (safeCustomerID.length == 0) {
        if (completion) {
            completion(nil, [NSError errorWithDomain:@"ChManager"
                                                 code:401
                                             userInfo:@{NSLocalizedDescriptionKey:
                                                            kLang(@"pp_support_open_failed")}]);
        }
        return;
    }

    [self pp_invokeChatCallableNamed:@"supportChatCommand"
                             payload:@{
                                 @"action": @"create_or_get",
                                 @"sourceApp": @"user_ios",
                                 @"sourcePlatform": @"ios",
                             }
                          completion:^(NSDictionary * _Nullable data,
                                       NSError * _Nullable error) {
        NSString *threadId = PPSupportTrimmedString(data[@"threadId"]);
        if (completion) completion(threadId.length > 0 ? threadId : nil, error);
    }];
}

- (void)openSupportChatFromController:(UIViewController *)controller
{
    [self openSupportChatFromController:controller initialInquiryDraft:nil];
}

- (void)openSupportChatFromController:(UIViewController *)controller
                  initialInquiryDraft:(nullable NSString *)initialInquiryDraft
{
    [self openSupportChatFromController:controller initialInquiryDraft:initialInquiryDraft
                          generalTopic:nil attachedOrderID:nil orderPreview:nil canPresent:nil completion:nil];
}

- (void)openSupportChatFromController:(UIViewController *)controller
                  initialInquiryDraft:(nullable NSString *)initialInquiryDraft
                      attachedOrderID:(nullable NSString *)attachedOrderID
                         orderPreview:(nullable NSDictionary<NSString *, id> *)orderPreview
{
    [self openSupportChatFromController:controller
                  initialInquiryDraft:initialInquiryDraft
                          generalTopic:nil
                       attachedOrderID:attachedOrderID
                          orderPreview:orderPreview
                            canPresent:nil
                            completion:nil];
}

- (void)openSupportChatFromController:(UIViewController *)controller
                  initialInquiryDraft:(nullable NSString *)initialInquiryDraft
                          generalTopic:(nullable NSString *)topic
                            canPresent:(BOOL (^ _Nullable)(void))canPresent
                            completion:(void (^ _Nullable)(BOOL presented))completion
{
    [self openSupportChatFromController:controller
                  initialInquiryDraft:initialInquiryDraft
                          generalTopic:topic
                       attachedOrderID:nil
                          orderPreview:nil
                            canPresent:canPresent
                            completion:completion];
}

- (void)openSupportChatFromController:(UIViewController *)controller
                  initialInquiryDraft:(nullable NSString *)initialInquiryDraft
                          generalTopic:(nullable NSString *)topic
                       attachedOrderID:(nullable NSString *)attachedOrderID
                          orderPreview:(nullable NSDictionary<NSString *, id> *)orderPreview
                            canPresent:(BOOL (^ _Nullable)(void))canPresent
                            completion:(void (^ _Nullable)(BOOL presented))completion
{
    if (!controller || (canPresent && !canPresent())) {
        if (completion) completion(NO);
        return;
    }

    NSString *customerID = [FIRAuth auth].currentUser.uid;
    if (!customerID.length) {
        if (completion) completion(NO);
        [UserManager showPromptOnTopController];
        return;
    }

    FIRFirestore *db = self.firestore ?: [FIRFirestore firestore];
    FIRDocumentReference *supportRef = [[db collectionWithPath:@"CommerceConfig"] documentWithPath:@"supportChat"];

    [supportRef getDocumentWithCompletion:^(FIRDocumentSnapshot *snapshot, NSError *error) {
        if (![[FIRAuth auth].currentUser.uid isEqualToString:customerID] || (canPresent && !canPresent())) {
            if (completion) completion(NO);
            return;
        }
        if (error) {
            if (completion) completion(NO);
            NSLog(@"❌ [SupportChat] Failed to load support config: %@", error.localizedDescription);
            PPSupportPresentUnavailableAlert(controller, [PPFirebaseSessionBridge publicMessageForError:error fallbackKey:@"pp_support_config_failed"]);
            return;
        }

        UserModel *supportUser = PPSupportUserFromConfig(snapshot.data ?: @{});
        if (!supportUser) {
            if (completion) completion(NO);
            NSLog(@"❌ [SupportChat] Missing supportUserId in CommerceConfig/supportChat");
            PPSupportPresentUnavailableAlert(controller, kLang(@"pp_support_config_failed"));
            return;
        }

        NSString *safeDraft = PPSupportTrimmedString(initialInquiryDraft);
        [self pp_openSupportChatWithUser:supportUser
                              customerID:customerID
                      initialInquiryDraft:safeDraft
                         fromController:controller
                           generalTopic:topic
                        attachedOrderID:attachedOrderID
                           orderPreview:orderPreview
                             canPresent:canPresent
                             completion:completion];
    }];
}


- (void)pp_reconcileOutgoingMediaFailureForMessage:(ChatMessageModel *)msg
                                             threadID:(NSString *)threadID
                                              senderID:(NSString *)senderID
                                                 error:(NSError *)originalError
                                           completion:(void (^)(NSError * _Nullable error))completion {
    BOOL isSticker = msg.isStickerMessage &&
        msg.fileURL.length > 0 &&
        msg.stickerStoragePath.length > 0;
    BOOL isUploadedChatMedia = !isSticker &&
        (msg.isImageMessage || msg.isVideoMessage || msg.isAudioMessage) &&
        msg.fileURL.length > 0;

    if ((!isUploadedChatMedia && !isSticker) || threadID.length == 0 || msg.ID.length == 0) {
        if (completion) completion(originalError);
        return;
    }

    FIRFirestore *db = self.firestore ?: [FIRFirestore firestore];
    FIRDocumentReference *messageReference =
        [[[[db collectionWithPath:@"Chats"] documentWithPath:threadID]
          collectionWithPath:@"Messages"] documentWithPath:msg.ID];

    [messageReference getDocumentWithSource:FIRFirestoreSourceServer
                                 completion:^(FIRDocumentSnapshot * _Nullable snapshot,
                                              NSError * _Nullable readError) {
        if (readError || !snapshot) {
            // A failed server read is ambiguous. Never delete media on that basis.
            if (completion) completion(originalError);
            return;
        }

        if (snapshot.exists) {
            NSDictionary *stored = snapshot.data ?: @{};
            NSString *storedFileURL = PPSupportTrimmedString(stored[@"fileURL"]);
            FIRStorageReference *storedReference = PPChatStorageReferenceForURL(storedFileURL);
            FIRStorageReference *currentReference = PPChatStorageReferenceForURL(msg.fileURL);

            NSString *storedReplyID = PPSupportTrimmedString(stored[@"replyToMessageID"]);
            NSString *messageReplyID = PPSupportTrimmedString(msg.replyToMessageID);
            NSString *storedMimeType = PPSupportTrimmedString(stored[@"mimeType"]);
            NSString *messageMimeType = PPSupportTrimmedString(msg.mimeType);
            NSNumber *storedFileSize = [stored[@"fileSize"] isKindOfClass:NSNumber.class]
                ? stored[@"fileSize"] : nil;
            NSNumber *storedDuration = [stored[@"mediaDuration"] isKindOfClass:NSNumber.class]
                ? stored[@"mediaDuration"] : nil;
            NSNumber *storedWidth = [stored[@"mediaWidth"] isKindOfClass:NSNumber.class]
                ? stored[@"mediaWidth"] : nil;
            NSNumber *storedHeight = [stored[@"mediaHeight"] isKindOfClass:NSNumber.class]
                ? stored[@"mediaHeight"] : nil;
            NSArray *storedWaveform = [stored[@"waveform"] isKindOfClass:NSArray.class]
                ? stored[@"waveform"] : @[];
            NSString *storedMediaThreadID = PPSupportTrimmedString(stored[@"mediaThreadId"]);

            BOOL sameBaseMessage =
                [PPSupportTrimmedString(stored[@"senderID"]) isEqualToString:senderID] &&
                [PPSupportTrimmedString(stored[@"receiverID"]) isEqualToString:msg.receiverID] &&
                [PPSupportTrimmedString(stored[@"text"]) isEqualToString:msg.text ?: @""] &&
                [stored[@"type"] integerValue] == msg.messageType &&
                [storedReplyID isEqualToString:messageReplyID];

            BOOL sameMimeType = messageMimeType.length == 0 ||
                [storedMimeType isEqualToString:messageMimeType];
            BOOL sameFileSize = isSticker || msg.fileSize <= 0 ||
                (storedFileSize && storedFileSize.longLongValue == msg.fileSize);
            BOOL sameDuration = msg.mediaDuration <= 0 ||
                (storedDuration && fabs(storedDuration.doubleValue - msg.mediaDuration) < 0.01);
            BOOL sameDimensions = isSticker ||
                ((msg.mediaWidth <= 0 || (storedWidth && fabs(storedWidth.doubleValue - msg.mediaWidth) < 0.5)) &&
                 (msg.mediaHeight <= 0 || (storedHeight && fabs(storedHeight.doubleValue - msg.mediaHeight) < 0.5)));
            NSArray *messageWaveform = msg.waveformSamples ?: @[];
            BOOL sameWaveform = messageWaveform.count == 0 ||
                [storedWaveform isEqualToArray:messageWaveform];

            BOOL sameFileObject = NO;
            if (isSticker) {
                NSString *storedStickerPath = PPSupportTrimmedString(stored[@"stickerStoragePath"]);
                sameFileObject =
                    [storedStickerPath isEqualToString:PPSupportTrimmedString(msg.stickerStoragePath)] &&
                    PPChatStorageReferenceMatchesStickerPath(storedReference, storedStickerPath) &&
                    PPChatStorageReferenceMatchesStickerPath(currentReference, storedStickerPath) &&
                    [storedReference.bucket isEqualToString:currentReference.bucket];
            } else {
                sameFileObject =
                    PPChatStorageReferenceBelongsToMessage(storedReference, threadID, msg.ID) &&
                    PPChatStorageReferenceBelongsToMessage(currentReference, threadID, msg.ID) &&
                    [storedReference.bucket isEqualToString:currentReference.bucket] &&
                    (storedMediaThreadID.length == 0 || [storedMediaThreadID isEqualToString:threadID]);
            }

            BOOL sameMessage = sameBaseMessage &&
                sameMimeType &&
                sameFileSize &&
                sameDuration &&
                sameDimensions &&
                sameWaveform &&
                sameFileObject;

            if (sameMessage) {
                // The server document is authoritative. Restore its URL when
                // an older retry uploaded a second attempt object for this ID.
                msg.fileURL = storedFileURL;
                msg.isUploading = NO;
                msg.transferProgress = 1.0;
                msg.status = ChatMessageStatusSent;
                [[NSNotificationCenter defaultCenter] postNotificationName:@"forceReloadThreads" object:nil];

                BOOL hasOrphanedRetryObject = isUploadedChatMedia &&
                    currentReference && storedReference &&
                    [currentReference.bucket isEqualToString:storedReference.bucket] &&
                    ![currentReference.fullPath isEqualToString:storedReference.fullPath];
                if (hasOrphanedRetryObject) {
                    [currentReference deleteWithCompletion:^(NSError * _Nullable deleteError) {
                        if (deleteError && !PPChatStorageObjectNotFound(deleteError)) {
                            NSLog(@"[ChatMediaCleanup] Could not remove superseded retry object — code=%ld domain=%@",
                                  (long)deleteError.code, deleteError.domain ?: @"");
                        }
                    }];
                }

                NSLog(@"[ChatSend] Reconciled committed %@ message after callable failure — id=%@",
                      isSticker ? @"sticker" : @"media", msg.ID);
                if (completion) completion(nil);
            } else if (completion) {
                completion(originalError);
            }
            return;
        }

        if (!PPChatFunctionErrorIsDefinitive(originalError)) {
            // Network/deadline/internal failures may have committed after the
            // client lost its response. Preserve the object for a safe retry.
            if (completion) completion(originalError);
            return;
        }

        if (!isUploadedChatMedia) {
            if (completion) completion(originalError);
            return;
        }

        FIRStorageReference *mediaReference = PPChatStorageReferenceForURL(msg.fileURL);
        if (!mediaReference) {
            if (completion) completion(originalError);
            return;
        }

        // A definitive server rejection plus a server-confirmed absent message
        // is the only case where eager orphan cleanup is safe.
        [mediaReference deleteWithCompletion:^(NSError * _Nullable deleteError) {
            BOOL objectRemoved = !deleteError || PPChatStorageObjectNotFound(deleteError);
            if (objectRemoved) {
                msg.fileURL = nil;
                msg.isUploading = NO;
                msg.transferProgress = 0;
            } else {
                NSLog(@"[ChatMediaCleanup] Could not remove rejected upload — code=%ld domain=%@",
                      (long)deleteError.code, deleteError.domain ?: @"");
            }
            if (completion) completion(originalError);
        }];
    }];
}

- (void)sendMessage:(ChatMessageModel *)msg
           inThread:(NSString *)threadID
           senderID:(NSString *)senderID
         completion:(void (^)(NSError * _Nullable error))completion
{
    NSString *resolvedSenderID = [self pp_authenticatedUIDForRequestedUID:senderID];

    // ─────────────────────────────
    // 0️⃣ Validation
    // ─────────────────────────────
    NSString *resolvedReceiverID = msg.receiverID ?: @"";
    if (!msg ||
        threadID.length == 0 ||
        resolvedSenderID.length == 0 ||
        resolvedReceiverID.length == 0 ||
        [resolvedReceiverID isEqualToString:resolvedSenderID]) {
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion([NSError errorWithDomain:@"ChManager"
                                                code:400
                                            userInfo:@{
                                                NSLocalizedDescriptionKey:
                                                kLang(@"chat_invalid_message_parameters")
                                            }]);
            });
        }
        return;
    }

    // Ensure ID & status
    if (!msg.ID.length) {
        msg.ID = NSUUID.UUID.UUIDString;
    }

    msg.senderID = resolvedSenderID;
    msg.status   = ChatMessageStatusSent;

    NSMutableDictionary *serverMessage = [[msg toDictionary] mutableCopy];
    [serverMessage removeObjectsForKeys:@[
        @"ID", @"id", @"senderID", @"receiverID", @"timestamp",
        @"createdAt", @"status", @"read", @"readBy", @"hiddenFrom"
    ]];
    // Sticker assets are canonical shared-catalog objects, not uploads scoped
    // to this conversation. Only thread-owned media receives mediaThreadId.
    if (!msg.isStickerMessage && (msg.fileURL.length > 0 || msg.thumbnailURL.length > 0)) {
        serverMessage[@"mediaThreadId"] = threadID;
    }

    BOOL isSupportMessage = [resolvedReceiverID isEqualToString:PURE_PETS_OFFICIAL_USER_ID];
    NSString *attachedOrderID = PPSupportTrimmedString(msg.outgoingAttachedOrderID);
    if (isSupportMessage && attachedOrderID.length > 0) {
        serverMessage[@"attachedOrderId"] = attachedOrderID;
    } else if (isSupportMessage && msg.outgoingSupportTopic.length) {
        serverMessage[@"supportTopic"] = msg.outgoingSupportTopic;
    } else if (isSupportMessage && msg.continuesSupportTopic) {
        serverMessage[@"continueSupportTopic"] = @YES;
    }
    NSDictionary *payload = @{
        @"action": isSupportMessage ? @"send_customer_message" : @"send",
        @"threadId": threadID,
        @"messageId": msg.ID,
        @"receiverID": resolvedReceiverID,
        @"text": msg.text ?: @"",
        @"sourceApp": @"user_ios",
        @"sourcePlatform": @"ios",
        @"message": serverMessage.copy,
    };
    NSString *callableName = isSupportMessage ? @"supportChatCommand" : @"chatMessageCommand";
    [self pp_invokeChatCallableNamed:callableName
                             payload:payload
                          completion:^(__unused NSDictionary * _Nullable data,
                                       NSError * _Nullable error) {
        if (error) {
            NSLog(@"❌ [ChatSend] Callable failed — code=%ld domain=%@",
                  (long)error.code,
                  error.domain ?: @"");
            [self pp_reconcileOutgoingMediaFailureForMessage:msg
                                                       threadID:threadID
                                                        senderID:resolvedSenderID
                                                           error:error
                                                     completion:completion];
            return;
        }

        msg.status = ChatMessageStatusSent;
        [[NSNotificationCenter defaultCenter] postNotificationName:@"forceReloadThreads" object:nil];
        if (completion) completion(nil);
    }];
}
- (void)pp_presentForegroundChatNotificationForThreadID:(NSString *)threadID
                                                message:(ChatMessageModel *)message
                                         receiverUserID:(NSString *)receiverUserID
{
    if (threadID.length == 0 || !message) {
        return;
    }

    if (receiverUserID.length > 0 &&
        message.senderID.length > 0 &&
        [message.senderID isEqualToString:receiverUserID]) {
        return;
    }

    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive ||
        !PPChatAlertsAllowed() ||
        self.isHandlingNotificationHandoff ||
        [self.mutedThreadIDsStorage containsObject:threadID] ||
        (self.activeThreadID.length && [self.activeThreadID isEqualToString:threadID])) {
        return;
    }

    __weak typeof(self) weakSelf = self;
    [ChManager fetchThreadWithID:threadID completion:^(ChatThreadModel * _Nullable thread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf || !thread) {
                return;
            }

            if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive ||
                !PPChatAlertsAllowed() ||
                strongSelf.isHandlingNotificationHandoff ||
                [strongSelf.mutedThreadIDsStorage containsObject:threadID] ||
                (strongSelf.activeThreadID.length && [strongSelf.activeThreadID isEqualToString:threadID])) {
                return;
            }

            NSMutableDictionary<NSString *, id> *userInfo = [@{
                @"type": @"chat",
                @"threadID": threadID,
                @"threadId": threadID
            } mutableCopy];

            if (message.ID.length > 0) {
                userInfo[@"messageID"] = message.ID;
                userInfo[@"messageId"] = message.ID;
            }
            if (message.senderID.length > 0) {
                userInfo[@"senderID"] = message.senderID;
                userInfo[@"senderId"] = message.senderID;
            }

            [[PPInAppChatNotificationPresenter sharedPresenter]
             showChatNotificationForThread:thread
                                    message:message
                                   userInfo:userInfo.copy];
        });
    }];
}



- (void)startGlobalIncomingMessageListenerForUser:(NSString *)userID
{
    NSString *resolvedUserID = [self pp_authenticatedUIDForRequestedUID:userID];
    if (!resolvedUserID.length) return;

    if (self.globalIncomingListener &&
        [self.globalIncomingListenerUserID isEqualToString:resolvedUserID]) {
        NSLog(@"🔔 [GlobalIncoming] Listener already active for user=%@ — skipping duplicate start", resolvedUserID);
        return;
    }

    if (self.globalIncomingListener) {
        [self.globalIncomingListener remove];
        self.globalIncomingListener = nil;
    }
    self.globalIncomingListenerUserID = resolvedUserID;

    // 🔐 Firestore Security Rules (best practices) for this collectionGroup query:
    // The client is querying:
    //   collectionGroup("Messages").where("receiverID" == myUID).where("status" == SENT)
    // You MUST enforce the same constraint server-side with Firestore rules.
    //
    // ✅ Recommended rules shape (paste into firestore.rules and adapt field names):
    //
    // rules_version = '2';
    // service cloud.firestore {
    //   match /databases/{database}/documents {
    //
    //     function signedIn() { return request.auth != null; }
    //     function uid() { return request.auth.uid; }
    //     function isAdmin() { return request.auth.token.role == 'admin'; } // optional custom-claims role
    //
    //     match /Chats/{threadId} {
    //       // Only members can read chat metadata
    //       allow read: if signedIn() && (uid() in resource.data.members);
    //     }
    //
    //     match /Chats/{threadId}/Messages/{messageId} {
    //       // Read: only sender or receiver can read a message
    //       allow get, list: if signedIn() &&
    //         (resource.data.senderID == uid() || resource.data.receiverID == uid());
    //
    //       // Create: sender can create messages only in threads they belong to,
    //       // and receiver must be another member of the same thread.
    //       allow create: if signedIn() &&
    //         request.resource.data.senderID == uid() &&
    //         (uid() in get(/databases/$(database)/documents/Chats/$(threadId)).data.members) &&
    //         (request.resource.data.receiverID in get(/databases/$(database)/documents/Chats/$(threadId)).data.members) &&
    //         request.resource.data.status == 0; // SENT on create (align with your enum)
    //
    //       // Update: receiver can advance status (SENT -> DELIVERED -> READ) and set timestamps.
    //       // Prevent edits to content fields.
    //       allow update: if signedIn() && (
    //         resource.data.receiverID == uid() || isAdmin()
    //       ) &&
    //       request.resource.data.diff(resource.data).changedKeys()
    //         .hasOnly(['status','deliveredAt','readAt']) &&
    //       request.resource.data.status >= resource.data.status;
    //
    //       // Delete: usually disallow (or restrict to admin tooling)
    //       allow delete: if false;
    //     }
    //   }
    // }
    //
    // ✅ Indexing: collectionGroup queries need a composite index for receiverID + status.
    // Firestore will prompt you with an index link if missing.
    //
    // ✅ Role model: prefer "membership" (members array on Chats) over broad roles.
    // Only use custom-claims roles (admin/support) for moderation tools.
    
    // U5: Limit unbounded chat query to 500 documents
    FIRQuery *query =
    [[[[[FIRFirestore firestore]
       collectionGroupWithID:@"Messages"]
      queryWhereField:@"receiverID" isEqualTo:resolvedUserID]
     queryWhereField:@"status" isEqualTo:@(ChatMessageStatusSent)]
     queryLimitedTo:500];

    NSLog(@"🔔 [GlobalIncoming] Listener started");
    __block BOOL didCompleteInitialSync = NO;

    // U4: Prevent retain cycle in global incoming listener
    __weak typeof(self) weakSelf = self;
    self.globalIncomingListener =
    [query addSnapshotListener:^(FIRQuerySnapshot *snapshot, NSError *error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;

        if (error || !snapshot) {
            if (error) NSLog(@"⚠️ [GlobalIncoming] Listener error: %@", error.localizedDescription);
            return;
        }

        BOOL isInitialSync = !didCompleteInitialSync;

        for (FIRDocumentChange *change in snapshot.documentChanges) {

            if (change.type != FIRDocumentChangeTypeAdded) continue;

            NSString *threadID = change.document.reference.parent.parent.documentID;
            NSString *messageID = change.document.documentID;

            // Always advance to DELIVERED when receiver app observes SENT messages.
            // This runs for initial sync + incremental additions.
            [strongSelf markMessageAsDelivered:messageID threadID:threadID];

            // Suppress startup notification sounds for initial backlog.
            if (isInitialSync) continue;

            BOOL isChatOpen =
                strongSelf.activeThreadID.length &&
                [strongSelf.activeThreadID isEqualToString:threadID];

            if (UIApplication.sharedApplication.applicationState == UIApplicationStateActive &&
                PPChatAlertsAllowed() &&
                !isChatOpen &&
                ![strongSelf.mutedThreadIDsStorage containsObject:threadID] &&
                !strongSelf.isHandlingNotificationHandoff) {

                NSLog(@"🔔 [GlobalIncoming] Sound fired");
                [ChManager playIncomingMessageFeedback];
                ChatMessageModel *message =
                    [[ChatMessageModel alloc] initWithDictionary:change.document.data ?: @{}];
                if (message.ID.length == 0) {
                    message.ID = messageID;
                }
                [strongSelf pp_presentForegroundChatNotificationForThreadID:threadID
                                                                    message:message
                                                             receiverUserID:resolvedUserID];
            }
        }

        didCompleteInitialSync = YES;
    }];
}



// Refactored: syncPendingDeliveriesForUser:completion:
- (void)syncPendingDeliveriesForUser:(nullable NSString *)userID
                          completion:(nullable void (^)(void))completion
{
    // Always use authenticated UID to match Firestore security rules.
    NSString *resolvedUserID = [self pp_authenticatedUIDForRequestedUID:userID];

    if (resolvedUserID.length == 0) {
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), completion);
        }
        return;
    }

    if ([self.deliverySyncInFlightUserID isEqualToString:resolvedUserID]) {
        NSLog(@"🔄 [DeliverySync] Already in flight for receiver=%@ — skipping duplicate request.", resolvedUserID);
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), completion);
        }
        return;
    }

    if ([self.lastDeliverySyncUserID isEqualToString:resolvedUserID] &&
        self.lastDeliverySyncCompletedAt &&
        [[NSDate date] timeIntervalSinceDate:self.lastDeliverySyncCompletedAt] < 12.0) {
        NSLog(@"🔄 [DeliverySync] Recently synced receiver=%@ — skipping duplicate warm-up request.", resolvedUserID);
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), completion);
        }
        return;
    }

    self.deliverySyncInFlightUserID = resolvedUserID;
    NSLog(@"🔄 [DeliverySync] Checking pending deliveries for receiver=%@ ...", resolvedUserID);

    // NOTE:
    // - "Messages" is a SUBCOLLECTION under /Chats/{threadId}/Messages/{messageId}
    // - collectionGroup("Messages") is the correct way to query ALL Messages subcollections
    //   across ALL threads.
    // - Your security rules must enforce that only the authenticated receiver (and/or staff)
    //   can read these docs.

    FIRQuery *query =
    [[[[[FIRFirestore firestore]
       collectionGroupWithID:@"Messages"]
      queryWhereField:@"receiverID" isEqualTo:resolvedUserID]
     queryWhereField:@"status" isEqualTo:@(ChatMessageStatusSent)]
     queryLimitedTo:500];

    [query getDocumentsWithCompletion:^(FIRQuerySnapshot *snapshot, NSError *error) {

        if (error || !snapshot) {
            DLog(@"[DeliverySync] Query failed | domain=%@ code=%ld", error.domain ?: @"", (long)error.code);

            // Helpful hint for the common permission failure
            // (e.g. auth not ready, user not a thread member, or rules too strict)
            if (error.code == FIRFirestoreErrorCodePermissionDenied) {
                NSLog(@"🚫 [DeliverySync] Permission denied. Ensure the user is authenticated and Firestore rules allow receiver to read Messages via collectionGroup.");
            }

            dispatch_async(dispatch_get_main_queue(), ^{
                self.deliverySyncInFlightUserID = nil;
                if (completion) completion();
            });
            return;
        }

        if (snapshot.documents.count == 0) {
            NSLog(@"ℹ️ [DeliverySync] No pending deliveries.");
            self.lastDeliverySyncUserID = resolvedUserID;
            self.lastDeliverySyncCompletedAt = [NSDate date];
            self.deliverySyncInFlightUserID = nil;
            if (completion) {
                dispatch_async(dispatch_get_main_queue(), completion);
            }
            return;
        }

        NSMutableOrderedSet<NSString *> *threadIDs = [NSMutableOrderedSet orderedSet];
        for (FIRDocumentSnapshot *doc in snapshot.documents) {
            NSString *threadID = doc.reference.parent.parent.documentID;
            if (threadID.length > 0) [threadIDs addObject:threadID];
        }

        dispatch_group_t updateGroup = dispatch_group_create();
        for (NSString *threadID in threadIDs) {
            dispatch_group_enter(updateGroup);
            __block void (^acknowledgePage)(void) = nil;
            acknowledgePage = ^{
                [self pp_invokeChatCommandForThreadID:threadID
                                               action:@"mark_delivered"
                                              payload:nil
                                           completion:^(NSDictionary * _Nullable data,
                                                        NSError * _Nullable commandError) {
                    if (commandError) {
                        DLog(@"[DeliverySync] Command failed | domain=%@ code=%ld",
                             commandError.domain ?: @"",
                             (long)commandError.code);
                        acknowledgePage = nil;
                        dispatch_group_leave(updateGroup);
                        return;
                    }
                    if ([data[@"hasMore"] boolValue] &&
                        [data[@"acknowledgedMessageCount"] integerValue] > 0) {
                        acknowledgePage();
                        return;
                    }
                    acknowledgePage = nil;
                    dispatch_group_leave(updateGroup);
                }];
            };
            if (acknowledgePage) {
                acknowledgePage();
            } else {
                dispatch_group_leave(updateGroup);
            }
        }

        DLog(@"[DeliverySync] Awaiting %lu server command(s)",
             (unsigned long)threadIDs.count);
        dispatch_group_notify(updateGroup, dispatch_get_main_queue(), ^{
            self.lastDeliverySyncUserID = resolvedUserID;
            self.lastDeliverySyncCompletedAt = [NSDate date];
            self.deliverySyncInFlightUserID = nil;
            if (completion) completion();
        });

    }];
}

+ (UIImage *)normalizedImage:(UIImage *)image
{
    if (!image) return nil;

    CGSize size = image.size;
    UIGraphicsImageRendererFormat *format =
        [UIGraphicsImageRendererFormat preferredFormat];
    format.scale = image.scale;
    format.opaque = NO;

    UIGraphicsImageRenderer *renderer =
        [[UIGraphicsImageRenderer alloc] initWithSize:size format:format];

    UIImage *normalized =
        [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
            [image drawInRect:CGRectMake(0, 0, size.width, size.height)];
        }];

    return normalized;
}

- (void)startGlobalUnreadListenerForUser:(NSString *)userID
{
    NSString *resolvedUserID = [self pp_authenticatedUIDForRequestedUID:userID];
    if (!resolvedUserID.length) return;

    if (self.globalUnreadListener &&
        [self.globalUnreadListenerUserID isEqualToString:resolvedUserID]) {
        NSLog(@"📡 Global unread listener already active for user=%@ — skipping duplicate start", resolvedUserID);
        return;
    }

    if (self.globalUnreadListener) {
        [self.globalUnreadListener remove];
        self.globalUnreadListener = nil;
    }
    self.globalUnreadListenerUserID = resolvedUserID;

    FIRQuery *query =
    [[[[[FIRFirestore firestore]
       collectionGroupWithID:@"Messages"]
      queryWhereField:@"receiverID" isEqualTo:resolvedUserID]
     queryWhereField:@"status"
          isLessThan:@(ChatMessageStatusRead)]
     queryLimitedTo:500];

    NSLog(@"📡 Global unread listener started");

    __weak typeof(self) weakSelf = self;

    self.globalUnreadListener =
    [query addSnapshotListener:^(FIRQuerySnapshot *snapshot, NSError *error) {

        if (error || !snapshot) return;

        NSMutableDictionary *counts = [NSMutableDictionary dictionary];
        NSMutableDictionary *latestMessages = [NSMutableDictionary dictionary];

        for (FIRDocumentSnapshot *doc in snapshot.documents) {
            NSString *threadID = doc.reference.parent.parent.documentID;
            NSInteger c = [counts[threadID] integerValue];
            counts[threadID] = @(c + 1);

            ChatMessageModel *msg = [[ChatMessageModel alloc] initWithDictionary:doc.data ?: @{}];
            if (msg.ID.length == 0) {
                msg.ID = doc.documentID;
            }
            if (threadID.length > 0) {
                ChatMessageModel *existing = latestMessages[threadID];
                if (!existing || [msg.timestamp compare:existing.timestamp] == NSOrderedDescending) {
                    latestMessages[threadID] = msg;
                }
            }
        }

        weakSelf.liveUnreadCounts = counts;
        weakSelf.latestUnreadMessages = latestMessages;

        [[NSNotificationCenter defaultCenter]
         postNotificationName:@"UnreadCountsUpdated"
         object:nil];
    }];
}

- (void)forceReloadThreads
{
    NSLog(@"🔄 [ChManager] forceReloadThreads BEGIN");

    // 1️⃣ Stop all listeners
    NSLog(@"🛑 [ChManager] Stopping ALL listeners");

    [self stopAllThreadMessageListeners];

    if (self.globalIncomingListener) {
        [self.globalIncomingListener remove];
        self.globalIncomingListener = nil;
        self.globalIncomingListenerUserID = nil;
        NSLog(@"🛑 [ChManager] GlobalIncomingListener removed");
    }

    if (self.globalUnreadListener) {
        [self.globalUnreadListener remove];
        self.globalUnreadListener = nil;
        self.globalUnreadListenerUserID = nil;
        NSLog(@"🛑 [ChManager] GlobalUnreadListener removed");
    }

    // 2️⃣ Reset state (CRITICAL)
    [self.initialSyncedThreads removeAllObjects];
    [self.knownMessageIDsByThread removeAllObjects];

    NSLog(@"♻️ [ChManager] Internal caches cleared");

    // 3️⃣ Restart observers
    NSString *myUserID = [self pp_authenticatedUIDForRequestedUID:UserManager.sharedManager.currentUser.ID];
    if (!myUserID.length) {
        NSLog(@"❌ [ChManager] forceReloadThreads aborted (no user)");
        return;
    }

    NSLog(@"▶️ [ChManager] Restarting observers for user=%@", myUserID);

    [self startGlobalIncomingMessageListenerForUser:myUserID];
    [self startGlobalUnreadListenerForUser:myUserID];

    NSLog(@"✅ [ChManager] forceReloadThreads DONE");
}



// --- PATCHED: startListeningForThreadMessages with thread-level initial sync tracking
- (void)startListeningForThreadMessages:(NSArray<ChatThreadModel *> *)threads
{
    NSLog(@"📡 [ChManager] startListeningForThreadMessages (PRODUCTION)");

    NSString *myUserID = [self pp_authenticatedUIDForRequestedUID:UserManager.sharedManager.currentUser.ID];
    if (!myUserID.length) {
        NSLog(@"❌ [ChManager] No current user — abort");
        return;
    }

    for (ChatThreadModel *thread in threads) {

        if (!thread.ID.length) continue;

        // 🔒 Prevent duplicate listeners
        if (self.threadMessageListeners[thread.ID]) {
            NSLog(@"⏭️ [ThreadListener] Already attached → %@", thread.ID);
            continue;
        }

        NSLog(@"🟢 [ThreadListener] Attaching → %@", thread.ID);

        // Init per-thread cache
        if (!self.knownMessageIDsByThread[thread.ID]) {
            self.knownMessageIDsByThread[thread.ID] = [NSMutableSet set];
        }

        FIRCollectionReference *messagesRef =
        [[[[FIRFirestore firestore]
           collectionWithPath:@"Chats"]
          documentWithPath:thread.ID]
         collectionWithPath:@"Messages"];

        FIRQuery *query =
        [[messagesRef queryOrderedByField:@"timestamp"] queryLimitedToLast:200];

        __weak typeof(self) weakSelf = self;

        id<FIRListenerRegistration> listener =
        [query addSnapshotListener:^(FIRQuerySnapshot *snapshot,
                                     NSError *error) {

            if (error || !snapshot) {
                NSLog(@"❌ [ThreadListener] Error %@ → %@",
                      thread.ID, error.localizedDescription);
                return;
            }

            BOOL isInitialSync =
                ![weakSelf.initialSyncedThreads containsObject:thread.ID];

            if (isInitialSync) {
                NSLog(@"📥 [Thread %@] Initial snapshot (%lu docs)",
                      thread.ID, (unsigned long)snapshot.documents.count);
            }

            NSMutableSet *knownIDs =
                weakSelf.knownMessageIDsByThread[thread.ID];

            for (FIRDocumentChange *change in snapshot.documentChanges) {

                if (change.type != FIRDocumentChangeTypeAdded) continue;

                FIRDocumentSnapshot *doc = change.document;
                NSDictionary *data = doc.data;

                NSString *msgID = doc.documentID;
                NSString *senderID = data[@"senderID"];
                NSString *receiverID = data[@"receiverID"];
                NSInteger status = [data[@"status"] integerValue];

                // 🔁 Dedup
                if ([knownIDs containsObject:msgID]) {
                    continue;
                }
                [knownIDs addObject:msgID];

                BOOL isIncoming =
                    ![senderID isEqualToString:myUserID];

                BOOL isLocalWrite =
                    snapshot.metadata.hasPendingWrites &&
                    !isIncoming;

                BOOL isForActiveChat =
                    weakSelf.activeThreadID.length &&
                    [weakSelf.activeThreadID isEqualToString:thread.ID];

                // 🚫 Skip local optimistic writes
                if (isLocalWrite) {
                    continue;
                }

                // 📦 DELIVERY: mark receiver-side SENT messages as delivered,
                // including initial sync (covers pending backlog).
                if (isIncoming &&
                    status == ChatMessageStatusSent &&
                    [receiverID isEqualToString:myUserID]) {

                    NSLog(@"📦 [Delivery] msg=%@ thread=%@",
                          msgID, thread.ID);

                    [[ChManager sharedManager]
                     markMessageAsDelivered:msgID
                     threadID:thread.ID];
                }

                // 🚫 Skip initial sync side-effects after delivery update
                if (isInitialSync) {
                    continue;
                }

                // 🔔 SOUND (true new incoming only)
                if (!weakSelf.globalIncomingListener &&
                    isIncoming &&
                    !isForActiveChat &&
                    UIApplication.sharedApplication.applicationState ==
                        UIApplicationStateActive &&
                    !weakSelf.isHandlingNotificationHandoff &&
                    ![weakSelf.mutedThreadIDsStorage containsObject:thread.ID] &&
                    status < ChatMessageStatusRead) {

                    NSLog(@"🔔 [IncomingSound] thread=%@", thread.ID);
                    [ChManager playIncomingMessageFeedback];
                }
            }

            // ✅ Mark initial sync done ONCE
            if (isInitialSync) {
                [weakSelf.initialSyncedThreads addObject:thread.ID];
                NSLog(@"✅ [Thread %@] Initial sync DONE", thread.ID);
            }
        }];

        self.threadMessageListeners[thread.ID] = listener;
    }
}

- (void)startObservingMessagesInThreadID:(NSString *)threadID
                                   limit:(NSInteger)limit
                              completion:(ChMessageObservationCompletion)completion
{
    if (threadID.length == 0 || !completion) {
        return;
    }

    [self stopObservingMessagesInThreadID:threadID];

    NSString *myUserID = [self pp_authenticatedUIDForRequestedUID:nil];
    if (myUserID.length == 0) {
        NSError *error = [NSError errorWithDomain:@"ChManager"
                                               code:401
                                           userInfo:@{NSLocalizedDescriptionKey: @"Chat authentication is unavailable."}];
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(@[], NO, NO, error);
        });
        return;
    }

    NSInteger resolvedLimit = MAX(1, limit);
    FIRCollectionReference *messagesRef =
    [[[self.firestore collectionWithPath:@"Chats"]
       documentWithPath:threadID]
      collectionWithPath:@"Messages"];
    FIRQuery *query =
    [[messagesRef queryOrderedByField:@"timestamp"] queryLimitedToLast:resolvedLimit];

    __weak typeof(self) weakSelf = self;
    id<FIRListenerRegistration> listener =
    [query addSnapshotListener:^(FIRQuerySnapshot * _Nullable snapshot,
                                 NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }

        if (error || !snapshot) {
            NSLog(@"❌ [ChatMessages] Snapshot failed thread=%@ code=%ld: %@",
                  threadID,
                  (long)error.code,
                  error.localizedDescription ?: @"unknown error");
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(@[], NO, NO, error ?: [NSError errorWithDomain:@"ChManager"
                                                                         code:500
                                                                     userInfo:@{NSLocalizedDescriptionKey: @"Chat messages could not be loaded."}]);
            });
            return;
        }

        NSMutableArray<ChatMessageModel *> *messages =
            [NSMutableArray arrayWithCapacity:snapshot.documents.count];
        for (FIRDocumentSnapshot *document in snapshot.documents) {
            ChatMessageModel *message =
                [[ChatMessageModel alloc] initWithDictionary:document.data ?: @{}];
            if (document.documentID.length > 0) {
                message.ID = document.documentID;
            }
            [messages addObject:message];

            if (message.status == ChatMessageStatusSent &&
                [message.receiverID isEqualToString:myUserID] &&
                ![message.senderID isEqualToString:myUserID]) {
                [strongSelf markMessageAsDelivered:message.ID threadID:threadID];
            }
        }

        BOOL canLoadOlder = snapshot.documents.count >= resolvedLimit;
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(messages.copy, YES, canLoadOlder, nil);
        });
    }];

    if (listener) {
        self.activeMessageListeners[threadID] = listener;
    }
}

- (void)stopObservingMessagesInThreadID:(NSString *)threadID
{
    if (threadID.length == 0) {
        return;
    }

    id<FIRListenerRegistration> listener = self.activeMessageListeners[threadID];
    [listener remove];
    [self.activeMessageListeners removeObjectForKey:threadID];
}

- (void)createOrGetChatThreadWithUser:(UserModel *)user
                           completion:(void (^)(ChatThreadModel *thread, NSError *error))completion
{
    [self createOrGetChatThreadWithUser:user
                            contextType:nil
                              contextID:nil
                             completion:completion];
}

- (void)createOrGetChatThreadWithUser:(UserModel *)user
                          contextType:(nullable NSString *)contextType
                            contextID:(nullable NSString *)contextID
                           completion:(void (^)(ChatThreadModel *thread, NSError *error))completion
{
    if (!user.ID.length) {
        if (completion) completion(nil, [NSError errorWithDomain:@"Chat"
                                                            code:400
                                                        userInfo:@{NSLocalizedDescriptionKey:
                                                                       kLang(@"SomethingWentWrong")}]);
        return;
    }

    NSString *currentUserID = [self pp_authenticatedUIDForRequestedUID:UserManager.sharedManager.currentUser.ID];
    if (!currentUserID.length) {
        if (completion) {
            completion(nil, [NSError errorWithDomain:@"Chat"
                                                code:401
                                            userInfo:@{NSLocalizedDescriptionKey:
                                                           kLang(@"SomethingWentWrong")}]);
        }
        return;
    }
    if ([currentUserID isEqualToString:user.ID]) {
        if (completion) {
            completion(nil, [NSError errorWithDomain:@"Chat"
                                                code:400
                                            userInfo:@{NSLocalizedDescriptionKey:
                                                           kLang(@"SomethingWentWrong")}]);
        }
        return;
    }

    NSString *safeContextType = [PPSupportTrimmedString(contextType) lowercaseString];
    NSString *safeContextID = PPSupportTrimmedString(contextID);
    if ((safeContextType.length == 0) != (safeContextID.length == 0)) {
        if (completion) {
            completion(nil, [NSError errorWithDomain:@"Chat"
                                                code:400
                                            userInfo:@{NSLocalizedDescriptionKey:
                                                           kLang(@"SomethingWentWrong")}]);
        }
        return;
    }

    // The official account is always a canonical support conversation. Pet-ad
    // context is presentation data here; support routing stays server-owned.
    BOOL isSupportRecipient = [user.ID isEqualToString:PURE_PETS_OFFICIAL_USER_ID];
    NSMutableDictionary *payload = [@{
        @"action": @"create_or_get",
        @"sourceApp": @"user_ios",
        @"sourcePlatform": @"ios",
    } mutableCopy];
    if (!isSupportRecipient) {
        payload[@"receiverID"] = user.ID;
        if (safeContextType.length > 0) {
            payload[@"contextType"] = safeContextType;
            payload[@"contextId"] = safeContextID;
        }
    }

    NSString *callableName = isSupportRecipient ? @"supportChatCommand" : @"chatMessageCommand";
    [self pp_invokeChatCallableNamed:callableName
                             payload:payload.copy
                          completion:^(NSDictionary * _Nullable data,
                                       NSError * _Nullable error) {
        NSString *threadID = PPSupportTrimmedString(data[isSupportRecipient ? @"threadId" : @"threadID"]);
        NSString *expectedSupportID = [ChatThreadModel canonicalSupportThreadIDForCustomerID:currentUserID];
        BOOL invalidSupportID = isSupportRecipient && ![threadID isEqualToString:expectedSupportID];
        BOOL sessionChanged = ![[FIRAuth auth].currentUser.uid isEqualToString:currentUserID];
        if (error || threadID.length == 0 || invalidSupportID || sessionChanged) {
            if (completion) {
                completion(nil, error ?: [NSError errorWithDomain:@"Chat"
                                                              code:500
                                                          userInfo:@{NSLocalizedDescriptionKey:
                                                                         kLang(isSupportRecipient ? @"pp_support_open_failed" : @"SomethingWentWrong")}]);
            }
            return;
        }

        FIRDocumentReference *threadRef =
            [[self.firestore collectionWithPath:@"Chats"] documentWithPath:threadID];
        [threadRef getDocumentWithCompletion:^(FIRDocumentSnapshot * _Nullable snapshot,
                                               NSError * _Nullable readError) {
            dispatch_async(dispatch_get_main_queue(), ^{
                NSDictionary *threadData = snapshot.data ?: @{};
                BOOL sessionChanged = ![[FIRAuth auth].currentUser.uid isEqualToString:currentUserID];
                BOOL validSupportThread = !isSupportRecipient ||
                    ([threadData[@"supportThread"] isEqual:@YES] &&
                     [PPSupportTrimmedString(threadData[@"customerId"]) isEqualToString:currentUserID] &&
                     PPSupportThreadDataCanAcceptCustomerMessage(threadData, currentUserID, PURE_PETS_OFFICIAL_USER_ID));
                if (readError || !snapshot.exists || sessionChanged || !validSupportThread) {
                    if (completion) {
                        completion(nil, readError ?: [NSError errorWithDomain:@"Chat"
                                                                         code:404
                                                                     userInfo:@{NSLocalizedDescriptionKey:
                                                                                    kLang(isSupportRecipient ? @"pp_support_open_failed" : @"SomethingWentWrong")}]);
                    }
                    return;
                }

                ChatThreadModel *thread = [[ChatThreadModel alloc] initWithDictionary:threadData];
                thread.ID = snapshot.documentID;
                thread.otherUser = isSupportRecipient
                    ? PPSupportUserFromConfig(@{@"supportUserId": PURE_PETS_OFFICIAL_USER_ID})
                    : user;
                // Support has one customer thread. Carry the review only into
                // this presentation, never into the support document or topic.
                if (isSupportRecipient && [safeContextType isEqualToString:@"adoption_application"]) {
                    thread.launchAdoptionApplicationID = safeContextID;
                }
                [self.supportThreadClassificationCache setObject:@(isSupportRecipient) forKey:thread.ID];
                [self startListeningForThreadMessages:@[thread]];
                [[NSNotificationCenter defaultCenter] postNotificationName:@"forceReloadThreads" object:nil];
                if (completion) completion(thread, nil);
            });
        }];
    }];
    return;

}


- (_Nullable id<FIRListenerRegistration>) getListenerFromObserveChatThreadsForUserID:(NSString *)userID
                                completion:(void (^)(NSArray<ChatThreadModel *> *threads,
                                                     NSError * _Nullable error))completion
{
    NSString *resolvedUserID = [self pp_authenticatedUIDForRequestedUID:userID];
    if (resolvedUserID.length == 0) {
        if (completion) {
            completion(@[],
                       [NSError errorWithDomain:@"ChManager"
                                           code:400
                                       userInfo:@{NSLocalizedDescriptionKey:
                                                  @"Invalid userID"}]);
        }
        return nil;
    }
    NSArray<NSString *> *identityCandidates = [self pp_identityCandidatesForRequestedUID:userID];

    FIRCollectionReference *colRef =
        [self.firestore collectionWithPath:@"Chats"];

    FIRQuery *query =
        [[colRef queryWhereField:@"members" arrayContains:resolvedUserID]
         queryOrderedByField:@"timestamp"];

    NSLog(@"📡 [ChManager] Attaching chat threads listener for requested=%@ resolved=%@", userID, resolvedUserID);

    // U4: Prevent retain cycle in chat threads listener
    __weak typeof(self) weakSelf = self;
    id<FIRListenerRegistration> listener =
    [query addSnapshotListener:^(FIRQuerySnapshot * _Nullable snapshot,
                                 NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;

        if (error) {
            NSString *authUID = [FIRAuth auth].currentUser.uid ?: @"";
            NSLog(@"❌ [ChManager] Snapshot error: %@ (code=%ld, authUID=%@, requestedUserID=%@)",
                  error.localizedDescription,
                  (long)error.code,
                  authUID,
                  userID ?: @"");
            if (completion) completion(nil, error);
            return;
        }

        NSMutableArray<ChatThreadModel *> *results = [NSMutableArray array];

        for (FIRDocumentSnapshot *doc in snapshot.documents) {

            ChatThreadModel *thread =
                [[ChatThreadModel alloc] initWithDictionary:doc.data];
            thread.ID = doc.documentID;
            // Recompute per-user flags in case current user changed
            thread.isMuted = [strongSelf pp_array:thread.mutedBy containsAnyIdentity:identityCandidates];
            thread.isBinned = [strongSelf pp_array:thread.binnedBy containsAnyIdentity:identityCandidates];
            thread.isReportedByMe = [strongSelf pp_array:thread.reportedBy containsAnyIdentity:identityCandidates];

            id msgCount = doc.data[@"messagesCount"];
            thread.messagesCount =
                [msgCount respondsToSelector:@selector(integerValue)]
                ? [msgCount integerValue]
                : 0;

            // Skip empty threads (no messages yet)
            if (thread.messagesCount == 0 && thread.lastMessage.length == 0) {
                continue;
            }

            [results addObject:thread];
        }

        // Sort by last message time (latest first)
        NSArray *sorted =
        [results sortedArrayUsingComparator:^NSComparisonResult(ChatThreadModel *a,
                                                                ChatThreadModel *b) {
            NSDate *dateA = PPThreadActivityDate(a);
            NSDate *dateB = PPThreadActivityDate(b);
            NSComparisonResult cmp = [dateB compare:dateA];
            if (cmp != NSOrderedSame) return cmp;
            return [a.ID compare:b.ID];
        }];

        if (completion) {
            completion(sorted, nil);
        }
    }];

    return listener;
}

- (_Nullable id<FIRListenerRegistration>)observeChatThreadsWithUnreadCountsForUserID:(NSString *)userID
                                 completion:(void (^)(NSArray<ChatThreadModel *> *threads,
                                                      NSError * _Nullable error))completion
{
    NSString *resolvedUserID = [self pp_authenticatedUIDForRequestedUID:userID];
    if (resolvedUserID.length == 0) {
        if (completion) {
            completion(@[],
                       [NSError errorWithDomain:@"ChManager"
                                           code:400
                                       userInfo:@{NSLocalizedDescriptionKey:
                                                  @"Invalid userID"}]);
        }
        return nil;
    }
    NSArray<NSString *> *identityCandidates = [self pp_identityCandidatesForRequestedUID:userID];

    FIRCollectionReference *colRef =
        [self.firestore collectionWithPath:@"Chats"];

    FIRQuery *query =
        [[colRef queryWhereField:@"members" arrayContains:resolvedUserID]
         queryOrderedByField:@"timestamp"];

    NSLog(@"📡 [ChManager] Observing chat threads (+ unread) requested=%@ resolved=%@", userID, resolvedUserID);

    __weak typeof(self) weakSelf = self;
    id<FIRListenerRegistration> listener =
    [query addSnapshotListener:^(FIRQuerySnapshot * _Nullable snapshot,
                                 NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;

        if (error) {
            NSString *authUID = [FIRAuth auth].currentUser.uid ?: @"";
            NSLog(@"❌ [ChManager] Threads snapshot error: %@ (code=%ld, authUID=%@, requestedUserID=%@)",
                  error.localizedDescription,
                  (long)error.code,
                  authUID,
                  userID ?: @"");
            strongSelf.mutedThreadIDsStorage = [NSMutableSet set];
            if (completion) completion(nil, error);
            return;
        }

        if (!snapshot || snapshot.documents.count == 0) {
            strongSelf.mutedThreadIDsStorage = [NSMutableSet set];
            if (completion) completion(@[], nil);
            return;
        }

        NSMutableArray<ChatThreadModel *> *threads =
            [NSMutableArray arrayWithCapacity:snapshot.documents.count];
        NSMutableSet<NSString *> *mutedSet = [NSMutableSet set];

        for (FIRDocumentSnapshot *doc in snapshot.documents) {

            ChatThreadModel *thread =
                [[ChatThreadModel alloc] initWithDictionary:doc.data];
            thread.ID = doc.documentID;

            id msgCount = doc.data[@"messagesCount"];
            thread.messagesCount =
                [msgCount respondsToSelector:@selector(integerValue)]
                ? [msgCount integerValue]
                : 0;

            // Skip empty threads (design decision)
            if (thread.messagesCount == 0 && thread.lastMessage.length == 0) {
                continue;
            }

            thread.isMuted = [strongSelf pp_array:thread.mutedBy containsAnyIdentity:identityCandidates];
            thread.isBinned = [strongSelf pp_array:thread.binnedBy containsAnyIdentity:identityCandidates];
            thread.isReportedByMe = [strongSelf pp_array:thread.reportedBy containsAnyIdentity:identityCandidates];

            if (thread.isMuted) {
                [mutedSet addObject:thread.ID];
            }

            [threads addObject:thread];
        }

        // 🔽 Sort newest first
        [threads sortUsingComparator:^NSComparisonResult(ChatThreadModel *a,
                                                         ChatThreadModel *b) {
            NSDate *dateA = PPThreadActivityDate(a);
            NSDate *dateB = PPThreadActivityDate(b);
            NSComparisonResult cmp = [dateB compare:dateA];
            if (cmp != NSOrderedSame) return cmp;
            return [a.ID compare:b.ID];
        }];

      
        for (ChatThreadModel *thread in threads) {
            NSNumber *count = [ChManager sharedManager].liveUnreadCounts[thread.ID];
            thread.unreadCount = count.integerValue;
        }

            strongSelf.mutedThreadIDsStorage = mutedSet;
            if (completion) {
                completion([threads copy], nil);
            }
      
    }];

    return listener;
}

- (NSSet<NSString *> *)mutedThreadIDs
{
    return [self.mutedThreadIDsStorage copy] ?: [NSSet set];
}
 

-(void)dealloc
{
    [self stopListening];
}

- (void)stopListening {
    if (self.listener) {
        [self.listener remove];
        self.listener = nil;
    }

    if (self.globalIncomingListener) {
        [self.globalIncomingListener remove];
        self.globalIncomingListener = nil;
        self.globalIncomingListenerUserID = nil;
    }

    if (self.globalUnreadListener) {
        [self.globalUnreadListener remove];
        self.globalUnreadListener = nil;
        self.globalUnreadListenerUserID = nil;
    }

    [self.liveUnreadCounts removeAllObjects];
    [self.latestUnreadMessages removeAllObjects];
}

 


#pragma mark - Media Send APIs

 

- (void)markMessageAsDelivered:(NSString *)messageID
                       threadID:(NSString *)threadID
{
    if (messageID.length == 0 || threadID.length == 0) return;
    [self pp_invokeChatCommandForThreadID:threadID
                                   action:@"mark_delivered"
                                  payload:@{@"messageId": messageID}
                               completion:^(__unused NSDictionary * _Nullable data,
                                            NSError * _Nullable error) {
        if (error) {
            NSLog(@"⚠️ [ChatReceipt] Delivery acknowledgement failed — code=%ld domain=%@",
                  (long)error.code,
                  error.domain ?: @"");
        }
    }];
}

- (void)markMessagesAsReadInThread:(NSString *)threadID
                          fromUser:(NSString *)senderID
{
    (void)senderID;
    if (threadID.length == 0) return;
    __weak typeof(self) weakSelf = self;
    [self pp_invokeChatCommandForThreadID:threadID
                                   action:@"mark_read"
                                  payload:nil
                               completion:^(NSDictionary * _Nullable data,
                                            NSError * _Nullable error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        if (error) {
            NSLog(@"⚠️ [ChatReceipt] Read acknowledgement failed — code=%ld domain=%@",
                  (long)error.code,
                  error.domain ?: @"");
            return;
        }

        NSMutableDictionary *counts = [strongSelf.liveUnreadCounts mutableCopy]
            ?: [NSMutableDictionary dictionary];
        NSMutableDictionary *latest = [strongSelf.latestUnreadMessages mutableCopy]
            ?: [NSMutableDictionary dictionary];
        [counts removeObjectForKey:threadID];
        [latest removeObjectForKey:threadID];
        strongSelf.liveUnreadCounts = counts;
        strongSelf.latestUnreadMessages = latest;

        // The inbox row can outlive or become detached from the in-memory unread
        // cache. Always publish the successful server acknowledgement so every
        // visible consumer recomputes its badge from the now-cleared cache.
        [[NSNotificationCenter defaultCenter]
         postNotificationName:@"UnreadCountsUpdated"
         object:nil];

        if ([data[@"hasMore"] boolValue] && [data[@"acknowledgedMessageCount"] integerValue] > 0) {
            [strongSelf markMessagesAsReadInThread:threadID fromUser:@""];
        }
    }];
}

- (void)sendImageMessage:(UIImage *)image
                 message:(ChatMessageModel *)msg
                inThread:(NSString *)threadID
                progress:(void (^)(CGFloat progress))progress
              completion:(void (^)(NSError * _Nullable error))completion
{
    if (!image || !msg || !threadID.length) {
        if (completion) completion(PPChatMediaStorageError(400, kLang(@"chat_message_failed_title")));
        return;
    }

    NSString *senderID = [FIRAuth auth].currentUser.uid ?: @"";
    if (senderID.length == 0) {
        if (completion) completion(PPChatMediaStorageError(401, kLang(@"chat_message_failed_title")));
        return;
    }
    if (!msg.ID.length) msg.ID = NSUUID.UUID.UUIDString;
    msg.senderID = senderID;
    msg.isUploading = YES;
    msg.transferProgress = 0;

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSData *imageData = UIImageJPEGRepresentation(image, 0.82);
        if (!imageData || imageData.length == 0 || imageData.length >= 50 * 1024 * 1024) {
            NSError *encodingError = PPChatMediaStorageError(500, kLang(@"chat_image_encoding_failed"));
            dispatch_async(dispatch_get_main_queue(), ^{
                msg.isUploading = NO;
                msg.transferProgress = 0;
                if (completion) completion(encodingError);
            });
            return;
        }

        NSString *objectPath = [NSString stringWithFormat:@"Chats/%@/media/images/%@.jpg", threadID, msg.ID];
        FIRStorageReference *reference = [[[FIRStorage storage] reference] child:objectPath];
        FIRStorageMetadata *metadata = [FIRStorageMetadata new];
        metadata.contentType = @"image/jpeg";
        metadata.customMetadata = @{
            @"uploaded_by": senderID,
            @"thread_id": threadID,
            @"message_id": msg.ID,
            @"media_type": @"image"
        };
        msg.mimeType = metadata.contentType;
        if (msg.fileSize <= 0) {
            msg.fileSize = (long long)imageData.length;
        }

        PPResolveOrUploadChatMedia(
            reference, imageData, nil, metadata, (int64_t)imageData.length,
            senderID, threadID, msg.ID, @"image", msg.fileURL,
            ^(CGFloat value) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    msg.transferProgress = value;
                    if (progress) progress(value);
                });
            },
            ^(NSURL * _Nullable URL, NSError * _Nullable error) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (error || !URL) {
                        msg.isUploading = NO;
                        msg.transferProgress = 0;
                        if (completion) completion(error ?: PPChatMediaStorageError(502, kLang(@"chat_message_failed_title")));
                        return;
                    }

                    msg.fileURL = URL.absoluteString;
                    msg.isUploading = NO;
                    msg.transferProgress = 1.0;
                    [self sendMessage:msg
                             inThread:threadID
                             senderID:senderID
                           completion:completion];
                });
            }
        );
    });
}

// Send a video message through the stable per-message media upload pipeline.
- (void)sendVideoMessage:(NSURL *)videoURL
                 message:(ChatMessageModel *)msg
                inThread:(NSString *)threadID
              completion:(void (^)(NSError * _Nullable error))completion
{
    if (!videoURL || !msg || threadID.length == 0) {
        if (completion) completion(PPChatMediaStorageError(400, kLang(@"chat_message_failed_title")));
        return;
    }

    NSString *senderID = [FIRAuth auth].currentUser.uid ?: @"";
    if (senderID.length == 0) {
        if (completion) completion(PPChatMediaStorageError(401, kLang(@"chat_message_failed_title")));
        return;
    }
    if (!videoURL.isFileURL ||
        ![[NSFileManager defaultManager] fileExistsAtPath:videoURL.path]) {
        if (completion) completion(PPChatMediaStorageError(500, kLang(@"chat_message_failed_title")));
        return;
    }

    NSError *attributesError = nil;
    NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:videoURL.path
                                                                                 error:&attributesError];
    int64_t expectedSize = [attributes[NSFileSize] longLongValue];
    if (attributesError || expectedSize <= 0 || expectedSize >= 50 * 1024 * 1024) {
        if (completion) completion(attributesError ?: PPChatMediaStorageError(413, kLang(@"chat_message_failed_title")));
        return;
    }

    if (!msg.ID.length) msg.ID = NSUUID.UUID.UUIDString;
    msg.senderID = senderID;
    msg.fileSize = (NSInteger)expectedSize;

    NSString *sourceExtension = videoURL.pathExtension.lowercaseString;
    BOOL isQuickTime = [sourceExtension isEqualToString:@"mov"];
    NSString *storageExtension = isQuickTime ? @"mov" : @"mp4";
    NSString *contentType = isQuickTime ? @"video/quicktime" : @"video/mp4";
    NSString *objectPath = [NSString stringWithFormat:@"Chats/%@/media/videos/%@.%@", threadID, msg.ID, storageExtension];
    FIRStorageReference *reference = [[[FIRStorage storage] reference] child:objectPath];

    msg.isUploading = YES;
    msg.transferProgress = 0;
    FIRStorageMetadata *metadata = [FIRStorageMetadata new];
    metadata.contentType = contentType;
    metadata.customMetadata = @{
        @"uploaded_by": senderID,
        @"thread_id": threadID,
        @"message_id": msg.ID,
        @"media_type": @"video"
    };
    msg.mimeType = contentType;

    PPResolveOrUploadChatMedia(
        reference, nil, videoURL, metadata, expectedSize,
        senderID, threadID, msg.ID, @"video", msg.fileURL,
        ^(CGFloat value) {
            dispatch_async(dispatch_get_main_queue(), ^{
                msg.transferProgress = value;
            });
        },
        ^(NSURL * _Nullable URL, NSError * _Nullable error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (error || !URL) {
                    msg.isUploading = NO;
                    msg.transferProgress = 0;
                    if (completion) completion(error ?: PPChatMediaStorageError(502, kLang(@"chat_message_failed_title")));
                    return;
                }

                msg.fileURL = URL.absoluteString;
                msg.isUploading = NO;
                msg.transferProgress = 1.0;
                [self sendMessage:msg
                         inThread:threadID
                         senderID:senderID
                       completion:completion];
            });
        }
    );
}

+ (CGFloat)heightForMessage:(NSString *)text onController:(UIViewController *)cont {
    UIFont *font = [UIFont systemFontOfSize:15];

    CGRect rect = [text boundingRectWithSize:CGSizeMake(MAX_BUBBLE_WIDTH(cont.view) - 20, CGFLOAT_MAX)
                                     options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                                  attributes:@{NSFontAttributeName: font}
                                     context:nil];

    CGFloat verticalPadding = 20; // padding inside the cell (top + bottom + spacing)
    return ceil(rect.size.height) + verticalPadding;
}


- (void)setTyping:(BOOL)isTyping
         inThread:(NSString *)threadID
           byUser:(NSString *)userID
{
    if (threadID.length == 0 || userID.length == 0) return;
    [self pp_invokeChatCommandForThreadID:threadID
                                   action:@"set_typing"
                                  payload:@{@"isTyping": @(isTyping)}
                               completion:^(__unused NSDictionary * _Nullable data,
                                            NSError * _Nullable error) {
        if (error) {
            NSLog(@"⚠️ [ChatTyping] Command failed — code=%ld domain=%@",
                  (long)error.code,
                  error.domain ?: @"");
        }
    }];
}
- (void)startListeningForOtherUserTypingInThread:(NSString *)threadID
                                      otherUser:(NSString *)otherUserID
                                     completion:(void (^)(BOOL isTyping))completion
{
    [self listenForOtherUserTypingInThread:threadID otherUser:otherUserID completion:completion];
}
// Listen for the typing status of the OTHER user in a thread
- (nullable id<FIRListenerRegistration>)listenForOtherUserTypingInThread:(NSString *)threadID
                                      otherUser:(NSString *)otherUserID
                                     completion:(void (^)(BOOL isTyping))completion
{
    if (threadID.length == 0 || otherUserID.length == 0) return nil;

    FIRDocumentReference *threadRef =
    [[self.firestore collectionWithPath:@"Chats"] documentWithPath:threadID];

    // Remove existing listener for safety
    id<FIRListenerRegistration> existing =
        self.presenceListeners[[NSString stringWithFormat:@"%@_%@", threadID, otherUserID]];
    if (existing) {
        [existing remove];
    }

    NSString *listenerKey = [NSString stringWithFormat:@"%@_%@", threadID, otherUserID];

    __weak typeof(self) weakSelf = self;
    id<FIRListenerRegistration> listener =
    [threadRef addSnapshotListener:^(FIRDocumentSnapshot *snapshot, NSError *error) {

        if (error || !snapshot.exists) return;

        NSDictionary *typingStatus = snapshot.data[@"typingStatus"];
        if (![typingStatus isKindOfClass:[NSDictionary class]]) {
            if (completion) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    completion(NO);
                });
            }
            return;
        }

        BOOL isTyping = [typingStatus[otherUserID] boolValue];

        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(isTyping);
        });
    }];

    weakSelf.presenceListeners[listenerKey] = listener;
    return listener;
}

// Optional: Stop listening for the typing status of the other user in a thread
- (void)stopListeningForOtherUserTypingInThread:(NSString *)threadID
                                      otherUser:(NSString *)otherUserID
{
    NSString *key = [NSString stringWithFormat:@"%@_%@", threadID, otherUserID];
    id<FIRListenerRegistration> listener = self.presenceListeners[key];
    if (listener) {
        [listener remove];
        [self.presenceListeners removeObjectForKey:key];
    }
}

+ (NSString *)formattedLastSeen:(id)date {
    if (!date) return @"unknown";
    
    NSDate *targetDate = nil;
    
    // Check if it's a Firebase Timestamp
    if ([date isKindOfClass:[FIRTimestamp class]]) {
        targetDate = [date dateValue];
    }
    // Check if it's already an NSDate
    else if ([date isKindOfClass:[NSDate class]]) {
        targetDate = (NSDate *)date;
    }
    // Check if it's a string that can be converted
    else if ([date isKindOfClass:[NSString class]]) {
        // Try to parse from string if needed
        // Add your string-to-date parsing logic here
        return @"unknown";
    }
    else {
        return @"unknown";
    }
    
    if (!targetDate) return @"unknown";

    NSTimeInterval secondsAgo = [[NSDate date] timeIntervalSinceDate:targetDate];

    if (secondsAgo < 60) {
        return @"just now";
    } else if (secondsAgo < 3600) {
        NSInteger minutes = secondsAgo / 60;
        return [NSString stringWithFormat:@"%ld minute%@ ago", (long)minutes, minutes == 1 ? @"" : @"s"];
    } else if (secondsAgo < 86400) {
        NSInteger hours = secondsAgo / 3600;
        return [NSString stringWithFormat:@"%ld hour%@ ago", (long)hours, hours == 1 ? @"" : @"s"];
    } else {
        NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
        formatter.dateStyle = NSDateFormatterMediumStyle;
        formatter.timeStyle = NSDateFormatterShortStyle;
        return [formatter stringFromDate:targetDate];
    }
}

- (void)setOnline:(BOOL)isOnline
         forUserID:(NSString *)userID
        completion:(void(^)(NSError * _Nullable error))completion
{
    FIRUser *authUser = [FIRAuth auth].currentUser;
    if (authUser) {
        FIRDocumentReference *ref =
        [[self.firestore collectionWithPath:kPresenceCol] documentWithPath:userID];
        
        // Use server timestamp for lastSeen
        NSDictionary *data = @{
            @"uid": userID ?: @"",
            @"online": @(isOnline),
            @"lastSeen": [FIRFieldValue fieldValueForServerTimestamp],
            @"updatedAt": [FIRFieldValue fieldValueForServerTimestamp]
        };
        
        NSLog(@"OnlineStatus ---- >>>>>> %@  ---- userID: %@ ",isOnline ? @"YES" : @"NO",userID);
        
        [ref setData:data merge:YES completion:^(NSError * _Nullable error) {
            if (completion) completion(error);
        }];
    }
}

- (void)updateLastSeenForUserID:(NSString *)userID
                    completion:(void(^)(NSError * _Nullable error))completion
{
    FIRDocumentReference *ref =
      [[self.firestore collectionWithPath:kPresenceCol] documentWithPath:userID];

    NSDictionary *data = @{
      @"uid": userID ?: @"",
      @"online": @NO,
      @"lastSeen":[FIRFieldValue fieldValueForServerTimestamp],
      @"updatedAt":[FIRFieldValue fieldValueForServerTimestamp]
    };

    [ref setData:data merge:YES completion:^(NSError * _Nullable error) {
        if (completion) completion(error);
    }];
}
 

#pragma mark - Chat Availability (Cloud Function HTTP)
#pragma mark - Chat Availability (Cloud Function HTTP)

- (void)checkChatAvailabilityForUser:(NSString *)toUserID
                          completion:(void (^)(BOOL available, NSString * _Nullable reason))completion
{
    if (toUserID.length == 0) {
        if (completion) completion(NO, @"invalid_uid");
        return;
    }

    NSURL *url = [NSURL URLWithString:
        @"https://us-central1-pure-pets-49199.cloudfunctions.net/checkChatAvailability"];

    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = @"POST";
    request.timeoutInterval = 15;

    NSDictionary *payload = @{
        @"uid": toUserID ?: @""
    };

    NSData *bodyData =
        [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
    request.HTTPBody = bodyData;

    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];

    NSURLSessionDataTask *task =
    [[NSURLSession sharedSession]
     dataTaskWithRequest:request
     completionHandler:^(NSData * _Nullable data,
                         NSURLResponse * _Nullable response,
                         NSError * _Nullable error) {

        if (error) {
            NSLog(@"❌ [ChatAvailability][HTTP] Error: %@", error.localizedDescription);
            if (completion) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    completion(NO, @"network_error");
                });
            }
            return;
        }

        NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
        NSString *responseString =
            [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];

        NSLog(@"📡 [ChatAvailability][HTTP] Status Code: %ld", (long)http.statusCode);
        NSLog(@"📨 [ChatAvailability][HTTP] Response: %@", responseString);

        NSDictionary *json =
            [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];

        BOOL available = [json[@"available"] boolValue];
        NSString *reason = json[@"reason"];

        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(available, reason);
            });
        }
    }];

    [task resume];
}
- (void)checkUserAvailabilityForUser:(NSString *)toUserID
                          completion:(void (^)(BOOL available, NSString * _Nullable reason))completion
{
    if (toUserID.length == 0) {
        if (completion) completion(NO, @"invalid_uid");
        return;
    }

    NSURL *url = [NSURL URLWithString:
        @"https://us-central1-pure-pets-49199.cloudfunctions.net/checkUserAvailability"];

    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = @"POST";
    request.timeoutInterval = 15;

    NSDictionary *payload = @{
        @"uid": toUserID ?: @""
    };

    NSData *bodyData =
        [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
    request.HTTPBody = bodyData;

    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];

    NSURLSessionDataTask *task =
    [[NSURLSession sharedSession]
     dataTaskWithRequest:request
     completionHandler:^(NSData * _Nullable data,
                         NSURLResponse * _Nullable response,
                         NSError * _Nullable error) {

        if (error) {
            NSLog(@"❌ [ChatAvailability][HTTP] Error: %@", error.localizedDescription);
            if (completion) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    completion(NO, @"network_error");
                });
            }
            return;
        }

        NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
        NSString *responseString =
            [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];

        NSLog(@"📡 [ChatAvailability][HTTP] Status Code: %ld", (long)http.statusCode);
        NSLog(@"📨 [ChatAvailability][HTTP] Response: %@", responseString);

        NSDictionary *json =
            [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];

        BOOL available = [json[@"available"] boolValue];
        NSString *reason = json[@"reason"];

        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(available, reason);
            });
        }
    }];

    [task resume];
}
- (void)getLocalUnreadCountsForUser:(NSString *)userID
                      fromChats:(NSArray<ChatThreadModel *> *)chatsArr
                     completion:(void (^)(NSArray<ChatThreadModel *> *countedChatsArr))completion {

     completion(chatsArr);

    
}
  

+ (void)playIncomingMessageFeedback
{
    // 1️⃣ Respect app foreground
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) {
        return;
    }
    
    [[PPChatFeedbackManager shared]
            playFeedbackForEvent:
                PPChatFeedbackEventIncomingOutsideChat];
   
}


- (void)stopAllThreadMessageListeners {
    for (id<FIRListenerRegistration> listener in self.threadMessageListeners.allValues) {
        [listener remove];
    }
    [self.threadMessageListeners removeAllObjects];

    for (id<FIRListenerRegistration> listener in self.activeMessageListeners.allValues) {
        [listener remove];
    }
    [self.activeMessageListeners removeAllObjects];
}

- (void)deleteChatThreadWithID:(NSString *)threadID
                    completion:(void (^)(NSError * _Nullable error))completion {
    [self pp_invokeChatCommandForThreadID:threadID
                                   action:@"set_binned"
                                  payload:@{@"enabled": @YES}
                               completion:^(__unused NSDictionary * _Nullable data,
                                            NSError * _Nullable error) {
        if (completion) completion(error);
    }];
}

- (void)editMessageWithID:(NSString *)messageID
                 threadID:(NSString *)threadID
                     text:(NSString *)text
         expectedRevision:(NSInteger)expectedRevision
               completion:(void (^)(NSError * _Nullable error))completion
{
    if (!threadID.length || !messageID.length || expectedRevision < 0 || text.length > 4000) {
        if (completion) completion([NSError errorWithDomain:@"ChManager" code:400 userInfo:nil]);
        return;
    }

    [self pp_invokeChatCommandForThreadID:threadID
                                   action:@"edit"
                                  payload:@{@"messageId": messageID, @"text": text ?: @"",
                                            @"expectedRevision": @(expectedRevision)}
                               completion:^(NSDictionary * _Nullable result, NSError * _Nullable error) {
        if (error) {
            if (completion) completion(error);
            return;
        }
        BOOL accepted = [result[@"ok"] boolValue] &&
            [result[@"messageId"] isEqual:messageID] &&
            [result[@"threadId"] isEqual:threadID] &&
            [result[@"editRevision"] integerValue] == expectedRevision + 1;
        if (completion) completion(accepted ? nil :
            [NSError errorWithDomain:@"ChManager" code:409 userInfo:nil]);
    }];
}

- (void)unsendMessageWithID:(NSString *)messageID
                   threadID:(NSString *)threadID
                 completion:(void (^)(NSError * _Nullable error))completion
{
    NSString *trimmedMessageID =
        [messageID stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSString *trimmedThreadID =
        [threadID stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmedMessageID.length == 0 || trimmedThreadID.length == 0) {
        NSError *error = [NSError errorWithDomain:@"ChManager"
                                             code:400
                                         userInfo:@{NSLocalizedDescriptionKey:
                                                        kLang(@"chat_unsend_failed")}];
        if (completion) completion(error);
        return;
    }

    [PPFirebaseSessionBridge ensureFreshAuthSessionForcingRefresh:NO
                                                       completion:^(NSError * _Nullable authError) {
        if (authError) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(authError);
            });
            return;
        }

        FIRHTTPSCallable *callable =
            [[FIRFunctions functionsForRegion:@"us-central1"]
             HTTPSCallableWithName:@"unsendChatMessage"];
        NSDictionary *payload = @{
            @"threadID": trimmedThreadID,
            @"messageID": trimmedMessageID,
        };
        [callable callWithObject:payload
                     completion:^(__unused FIRHTTPSCallableResult * _Nullable result,
                                  NSError * _Nullable error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(error);
            });
        }];
    }];
}

- (void)muteThreadWithID:(NSString *)threadID
                 muted:(BOOL)muted
             completion:(void (^)(NSError * _Nullable error))completion
{
    if (!threadID.length) {
        if (completion) completion([NSError errorWithDomain:@"ChManager"
                                                       code:400
                                                   userInfo:@{NSLocalizedDescriptionKey:
                                                                  kLang(@"SomethingWentWrong")}]);
        return;
    }
    [self pp_invokeChatCommandForThreadID:threadID
                                   action:@"set_muted"
                                  payload:@{@"enabled": @(muted)}
                               completion:^(__unused NSDictionary * _Nullable data,
                                            NSError * _Nullable error) {
        if (!error) {
            if (muted) {
                [self.mutedThreadIDsStorage addObject:threadID];
            } else {
                [self.mutedThreadIDsStorage removeObject:threadID];
            }
        }
        if (completion) completion(error);
    }];
}

- (void)binThreadWithID:(NSString *)threadID
                binned:(BOOL)binned
            completion:(void (^)(NSError * _Nullable error))completion
{
    if (!threadID.length) {
        if (completion) completion([NSError errorWithDomain:@"ChManager"
                                                       code:400
                                                   userInfo:@{NSLocalizedDescriptionKey:
                                                                  kLang(@"SomethingWentWrong")}]);
        return;
    }
    [self pp_invokeChatCommandForThreadID:threadID
                                   action:@"set_binned"
                                  payload:@{@"enabled": @(binned)}
                               completion:^(__unused NSDictionary * _Nullable data,
                                            NSError * _Nullable error) {
        if (completion) completion(error);
    }];
}

- (void)reportThread:(ChatThreadModel *)thread
              reason:(nullable NSString *)reason
          completion:(void (^)(NSError * _Nullable error))completion
{
    [self reportThread:thread reason:reason reporterUID:[self pp_authenticatedUIDForRequestedUID:nil]
            completion:^(__unused BOOL duplicate, NSError * _Nullable error) {
        if (completion) completion(error);
    }];
}

- (void)reportThread:(ChatThreadModel *)thread
              reason:(nullable NSString *)reason
         reporterUID:(NSString *)reporterUID
          completion:(void (^)(BOOL duplicate, NSError * _Nullable error))completion
{
    NSString *myUID = [[self pp_authenticatedUIDForRequestedUID:nil] copy];
    NSString *threadID = [thread.ID copy];
    NSString *reportReason = PPSupportTrimmedString(reason);
    if (!threadID.length || !myUID.length || ![myUID isEqualToString:reporterUID] ||
        thread.supportThread || [ChatThreadModel isSupportThread:thread] || reportReason.length > 600) {
        if (completion) completion(NO, [NSError errorWithDomain:@"ChManager" code:400
                                                       userInfo:@{NSLocalizedDescriptionKey: kLang(@"SomethingWentWrong")}]);
        return;
    }
    if ([thread.reportedBy containsObject:myUID]) {
        if (completion) completion(YES, nil);
        return;
    }

    [self pp_invokeChatCallableNamed:@"chatMessageCommand"
                             payload:@{
                                 @"action": @"report",
                                 @"threadId": threadID,
                                 @"reason": reportReason,
                             }
                          completion:^(NSDictionary * _Nullable data,
                                       NSError * _Nullable error) {
        if (!completion) return;
        if (error) {
            completion(NO, error);
            return;
        }
        // A transport success alone cannot establish whether a report was created.
        NSNumber *ok = data[@"ok"];
        NSNumber *duplicate = data[@"duplicate"];
        if (![[FIRAuth auth].currentUser.uid isEqualToString:myUID] ||
            ![thread.ID isEqualToString:threadID] ||
            ![ok isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)ok) != CFBooleanGetTypeID() ||
            !ok.boolValue || ![data[@"action"] isEqual:@"report"] || ![data[@"threadID"] isEqual:threadID] ||
            !PPSupportTrimmedString(data[@"reportID"]).length ||
            ![duplicate isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)duplicate) != CFBooleanGetTypeID()) {
            completion(NO, [NSError errorWithDomain:@"ChManager" code:409
                                            userInfo:@{NSLocalizedDescriptionKey: kLang(@"SomethingWentWrong")}]);
            return;
        }
        completion(duplicate.boolValue, nil);
    }];
}

- (void)setPeerBlockedForThread:(ChatThreadModel *)thread
                        blocked:(BOOL)blocked
                     completion:(void (^)(NSError * _Nullable error))completion
{
    NSString *myUID = [self pp_authenticatedUIDForRequestedUID:nil];
    NSString *targetUID = @"";
    for (NSString *candidateUID in thread.memberIDs) {
        if (candidateUID.length > 0 && ![candidateUID isEqualToString:myUID]) {
            targetUID = candidateUID;
            break;
        }
    }
    if (!thread.ID.length || !myUID.length || !targetUID.length ||
        [ChatThreadModel isSupportThread:thread]) {
        if (completion) completion([NSError errorWithDomain:@"ChManager"
                                                       code:400
                                                   userInfo:@{NSLocalizedDescriptionKey:
                                                                  kLang(@"SomethingWentWrong")}]);
        return;
    }

    [self pp_invokeChatCallableNamed:@"chatMessageCommand"
                             payload:@{
                                 @"action": @"set_blocked",
                                 @"threadId": thread.ID,
                                 @"targetUid": targetUID,
                                 @"enabled": @(blocked),
                             }
                          completion:^(__unused NSDictionary * _Nullable data,
                                       NSError * _Nullable error) {
        if (completion) completion(error);
    }];
}

// MARK: - startChatWith SelectUser
- (void)startChatWith:(UserModel *)user fromController:(UIViewController *)controller {
    [ChManager.sharedManager createOrGetChatThreadWithUser:user completion:^(ChatThreadModel * _Nullable thread, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error || !thread) {
                NSLog(@"❌ Failed to create chat thread: %@", error.localizedDescription);
                if (controller) {
                    [PPAlertHelper showErrorIn:controller
                                         title:[PPFirebaseSessionBridge publicChatTitleForError:error]
                                      subtitle:[PPFirebaseSessionBridge publicChatMessageForError:error
                                                                                      fallbackKey:@"chat_start_failed_message"]];
                }
                return;
            }

            // Open chat messaging screen
            [PPOverlayCoordinator pp_openChatThread:thread fromVC:controller];
        });
    }];
}


//// END OF ONLINE
///
///



+ (void)setOnline:(BOOL)online orText:(NSString *)TXT onLabel:(UILabel *)label{
    if (online) {
        NSTextAttachment *dotAttachment = [[NSTextAttachment alloc] init];
        dotAttachment.bounds = CGRectMake(0, -2, 8, 8);
        dotAttachment.image = [self createCircleWithColor:UIColor.systemGreenColor size:8];

        NSAttributedString *dotString = [NSAttributedString attributedStringWithAttachment:dotAttachment];
        NSMutableAttributedString *status = [[NSMutableAttributedString alloc] initWithAttributedString:dotString];
        [status appendAttributedString:[[NSAttributedString alloc] initWithString:kLang(@"Online")  attributes:@{NSFontAttributeName: label.font}]];

    label.attributedText = status;
    } else {
        label.text = TXT;
    }
}


+ (UIImage *)createCircleWithColor:(UIColor *)color size:(CGFloat)size {
    CGRect rect = CGRectMake(0, 0, size, size);
    UIGraphicsBeginImageContextWithOptions(rect.size, NO, 0.0);
    CGContextRef context = UIGraphicsGetCurrentContext();
    
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextFillEllipseInRect(context, rect);
    
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}
+ (void)fetchThreadWithID:(NSString *)threadID
               completion:(ChThreadFetchCompletion)completion {

    if (threadID.length == 0) {
        if (completion) completion(nil);
        return;
    }

    FIRFirestore *db = [FIRFirestore firestore];

    [[[db collectionWithPath:@"Chats"]
      documentWithPath:threadID]
     getDocumentWithCompletion:^(FIRDocumentSnapshot *snapshot, NSError *error) {

        if (error || !snapshot.exists) {
            NSLog(@"❌ [ChatThread] Fetch failed: %@", error.localizedDescription);
            if (completion) completion(nil);
            return;
        }
        
    
        ChatThreadModel *thread = [[ChatThreadModel alloc] initWithDictionary:snapshot.data];
        thread.ID = snapshot.documentID;
 

        if (completion) completion(thread);
    }];
}

+ (void)chatWith:(UserModel *)user FromController:(UIViewController *)controller
{
    [[ChManager sharedManager] createOrGetChatThreadWithUser:user completion:^(ChatThreadModel * _Nullable chatThread, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error || !chatThread) {
                if (controller) {
                    [PPAlertHelper showErrorIn:controller
                                         title:[PPFirebaseSessionBridge publicChatTitleForError:error]
                                      subtitle:[PPFirebaseSessionBridge publicChatMessageForError:error
                                                                                      fallbackKey:@"chat_start_failed_message"]];
                }
                return;
            }

            // Open chat messaging screen
            [PPOverlayCoordinator pp_openChatThread:chatThread fromVC:controller];
        });
    }];
}
@end
