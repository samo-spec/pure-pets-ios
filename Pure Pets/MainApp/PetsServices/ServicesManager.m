//
//  ServicesManager.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 14/07/2025.
//

#import "ServicesManager.h"
#import "ServiceModel.h"
#import "ArabicNormalizer.h"
#import "UserManager.h"
#import "UserModel.h"
#import "PPUserKitCompatibility.h"
#import "PPFunc.h"
#import "PPFirebaseSessionBridge.h"
#if __has_include(<FirebaseAppCheck/FirebaseAppCheck.h>)
@import FirebaseAppCheck;
#define PP_SERVICE_HAS_APP_CHECK 1
#else
#define PP_SERVICE_HAS_APP_CHECK 0
#endif
@import FirebaseAuth;
@import FirebaseFirestore;
@import FirebaseFunctions;
@import FirebaseStorage;

@implementation ServicesManager {
    id<FIRListenerRegistration>  _allServicesListener;
    id<FIRListenerRegistration>  _kindServicesListener;
    NSMutableArray<id<FIRListenerRegistration>> *_multiKindListeners;
}

static NSError *PPServiceWriteError(NSInteger code, NSString *key) {
    return [NSError errorWithDomain:@"ServicesManager"
                               code:code
                           userInfo:@{NSLocalizedDescriptionKey: kLang(key ?: @"service_management_error_permission")}];
}

+ (instancetype)sharedInstance {
    static ServicesManager *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

#pragma mark - Add Service

- (void)addService:(ServiceModel *)service image:(nullable UIImage *)image completion:(void (^)(NSError * _Nullable))completion {
    UserManager *userManager = [UserManager sharedManager];
    UserModel *currentUser = userManager.currentUser;
    NSString *uid = [FIRAuth auth].currentUser.uid ?: @"";

    if (uid.length == 0) {
        if (completion) completion(PPServiceWriteError(-41, @"service_management_error_sign_in"));
        return;
    }

    if (currentUser.isBlocked || [userManager isCurrentUserBlocked]) {
        if (completion) completion(PPServiceWriteError(-41, @"service_management_error_blocked"));
        return;
    }

    if (![currentUser hasAnyPermissionInKeys:@[kPermManageServices, kPermAdminAll]]) {
        if (completion) completion(PPServiceWriteError(-41, @"service_management_error_permission"));
        return;
    }

    // Round-trip serialization includes moderation and review projections.
    // Creation submits only provider content and server creation timestamps.
    NSMutableDictionary *data = [[service providerToDictionary] mutableCopy];
    data[@"availableDate"] = service.availableDate ?: NSNull.null;
    data[@"timestamp"] = FIRFieldValue.fieldValueForServerTimestamp;
    data[@"createdAt"] = FIRFieldValue.fieldValueForServerTimestamp;
    FIRFirestore *db = [FIRFirestore firestore];
    void (^saveContent)(void) = ^{
        if (![uid isEqualToString:FIRAuth.auth.currentUser.uid]) {
            if (completion) completion(PPServiceWriteError(-41, @"service_management_error_session"));
            return;
        }
        [[db collectionWithPath:@"serviceOffers"] addDocumentWithData:data completion:completion];
    };
    
    if (image) {
        NSData *imageData = UIImageJPEGRepresentation(image, 0.8);
        if (!imageData.length) {
            if (completion) completion(PPServiceWriteError(-42, @"service_management_error_image"));
            return;
        }
        NSString *fileName = [NSString stringWithFormat:@"services/%@.jpg", [[NSUUID UUID] UUIDString]];
        FIRStorageReference *ref = [[FIRStorage storage].reference child:fileName];

        FIRStorageMetadata *metadata = [[FIRStorageMetadata alloc] init];
        metadata.contentType = @"image/jpeg";
        metadata.customMetadata = @{
            @"uploaded_by": uid,
            @"entity_type": @"service",
            @"entity_id": service.serviceID ?: @""
        };

        [ref putData:imageData metadata:metadata completion:^(FIRStorageMetadata *metadata, NSError *error) {
            if (error) {
                if (completion) completion(error);
                return;
            }
            [ref downloadURLWithCompletion:^(NSURL * _Nullable url, NSError * _Nullable error) {
                if (error || !url) {
                    if (completion) completion(error ?: PPServiceWriteError(-42, @"service_management_error_image"));
                    return;
                }
                data[@"imageURL"] = url.absoluteString;
                saveContent();
            }];
        }];
    } else {
        saveContent();
    }
}

#pragma mark - Update Service

- (void)updateService:(NSString *)documentID withModel:(ServiceModel *)service completion:(void (^)(NSError * _Nullable))completion {
    FIRFirestore *db = [FIRFirestore firestore];
    // Never replace the whole document: doing so drops server projections,
    // unknown future fields and the moderation decision already on the record.
    NSMutableDictionary *data = [[service providerToDictionary] mutableCopy];
    data[@"availableDate"] = service.availableDate ?: NSNull.null;
    [[[db collectionWithPath:@"serviceOffers"] documentWithPath:documentID] updateData:data completion:completion];
}

#pragma mark - Delete Service

- (void)deleteService:(NSString *)documentID completion:(void (^)(NSError * _Nullable))completion {
    FIRFirestore *db = [FIRFirestore firestore];
    FIRDocumentReference *docRef = [[db collectionWithPath:@"serviceOffers"] documentWithPath:documentID];
    
    // 🗑️ Fetch image URL before deleting so we can clean up Storage
    [docRef getDocumentWithCompletion:^(FIRDocumentSnapshot * _Nullable snapshot, NSError * _Nullable error) {
        NSString *imageURL = snapshot.data[@"imageURL"];
        
        [docRef deleteDocumentWithCompletion:^(NSError * _Nullable deleteError) {
            if (!deleteError && [imageURL isKindOfClass:NSString.class] && imageURL.length > 0) {
                [PPFunc pp_deleteStorageImagesForURLs:@[imageURL]];
            }
            if (completion) completion(deleteError);
        }];
    }];
}

#pragma mark - Listener: All Services

- (void)listenToAllServicesWithCompletion:(void (^)(NSArray<ServiceModel *> *, NSError * _Nullable))completion {
    FIRFirestore *db = [FIRFirestore firestore];
    
    if (_allServicesListener) {
        [_allServicesListener remove];
    }
    
    _allServicesListener = [[db collectionWithPath:@"serviceOffers"]
        addSnapshotListener:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
            if (error) {
                if (completion) completion(@[], error);
                return;
            }
            
            NSMutableArray *results = [NSMutableArray array];
            for (FIRDocumentSnapshot *doc in snapshot.documents) {
                ServiceModel *model = [[ServiceModel alloc] initWithDictionary:doc.data documentID:doc.documentID];
                if (model && model.isLive) {
                    [results addObject:model];
                }
            }
            if (completion) completion(results, nil);
        }];
}

- (id<FIRListenerRegistration>)listenToServicesForOwnerID:(NSString *)ownerID
                                               completion:(void (^)(NSArray<ServiceModel *> *services, NSError * _Nullable error))completion {
    FIRFirestore *db = [FIRFirestore firestore];
    FIRQuery *query = [[db collectionWithPath:@"serviceOffers"] queryWhereField:@"serviceOwnerID" isEqualTo:ownerID];
    return [query addSnapshotListener:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
        if (error) {
            if (completion) completion(@[], error);
            return;
        }
        NSMutableArray<ServiceModel *> *results = [NSMutableArray arrayWithCapacity:snapshot.documents.count];
        for (FIRDocumentSnapshot *doc in snapshot.documents) {
            ServiceModel *model = [[ServiceModel alloc] initWithDictionary:doc.data documentID:doc.documentID];
            if (model) {
                [results addObject:model];
            }
        }
        NSArray<ServiceModel *> *sorted = [results sortedArrayUsingComparator:^NSComparisonResult(ServiceModel *a, ServiceModel *b) {
            NSDate *dateA = a.updatedAt ?: a.createdAt ?: a.timestamp ?: a.availableDate ?: [NSDate distantPast];
            NSDate *dateB = b.updatedAt ?: b.createdAt ?: b.timestamp ?: b.availableDate ?: [NSDate distantPast];
            return [dateB compare:dateA];
        }];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(sorted, nil);
        });
    }];
}

#pragma mark - Listener: By petMainKindID & Multi-Category

- (void)listenToServicesForPetMainKindID:(NSInteger)kindID
                              completion:(void (^)(NSArray<ServiceModel *> *, NSError * _Nullable))completion {
    FIRFirestore *db = [FIRFirestore firestore];

    // Remove previous listeners to prevent stacking
    [_kindServicesListener remove];
    _kindServicesListener = nil;
    for (id<FIRListenerRegistration> reg in _multiKindListeners) {
        [reg remove];
    }
    _multiKindListeners = [NSMutableArray array];

    if (kindID <= 0) {
        [self listenToAllServicesWithCompletion:completion];
        return;
    }

    FIRCollectionReference *coll = [db collectionWithPath:@"serviceOffers"];
    NSArray<FIRQuery *> *queries = @[
        [coll queryWhereField:@"petMainKindID" isEqualTo:@(kindID)],
        [coll queryWhereField:@"petMainCategoryIDs" arrayContains:@(kindID)],
        [coll queryWhereField:@"isAllCategories" isEqualTo:@(YES)],
        [coll queryWhereField:@"petMainKindID" isEqualTo:@(0)]
    ];

    NSMutableArray<NSMutableDictionary<NSString *, ServiceModel *> *> *queryBuckets = [NSMutableArray arrayWithCapacity:queries.count];
    for (NSUInteger i = 0; i < queries.count; i++) {
        [queryBuckets addObject:[NSMutableDictionary dictionary]];
    }
    NSLock *mapLock = [[NSLock alloc] init];

    void (^emitCombined)(void) = ^{
        [mapLock lock];
        NSMutableDictionary<NSString *, ServiceModel *> *combinedMap = [NSMutableDictionary dictionary];
        for (NSDictionary<NSString *, ServiceModel *> *bucket in queryBuckets) {
            [combinedMap addEntriesFromDictionary:bucket];
        }
        NSArray<ServiceModel *> *sorted = [combinedMap.allValues sortedArrayUsingComparator:^NSComparisonResult(ServiceModel *a, ServiceModel *b) {
            NSDate *dateA = a.updatedAt ?: a.createdAt ?: a.timestamp ?: a.availableDate ?: [NSDate distantPast];
            NSDate *dateB = b.updatedAt ?: b.createdAt ?: b.timestamp ?: b.availableDate ?: [NSDate distantPast];
            return [dateB compare:dateA];
        }];
        [mapLock unlock];

        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(sorted, nil);
        });
    };

    for (NSUInteger idx = 0; idx < queries.count; idx++) {
        FIRQuery *q = queries[idx];
        id<FIRListenerRegistration> reg = [q addSnapshotListener:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
            if (error) {
                return;
            }
            if (snapshot) {
                NSMutableDictionary<NSString *, ServiceModel *> *freshBucket = [NSMutableDictionary dictionaryWithCapacity:snapshot.documents.count];
                for (FIRDocumentSnapshot *doc in snapshot.documents) {
                    ServiceModel *model = [[ServiceModel alloc] initWithDictionary:doc.data documentID:doc.documentID];
                    if (model && model.isLive) {
                        freshBucket[doc.documentID] = model;
                    }
                }
                [mapLock lock];
                queryBuckets[idx] = freshBucket;
                [mapLock unlock];
                emitCombined();
            }
        }];
        if (reg) {
            [_multiKindListeners addObject:reg];
        }
    }
}

- (void)fetchServicesForPetMainKindID:(NSInteger)kindID
                           completion:(void (^)(NSArray<ServiceModel *> *services, NSError * _Nullable error))completion
{
    if (kindID <= 0) {
        [self fetchServicesForAllMainKinds:completion];
        return;
    }

    FIRFirestore *db = [FIRFirestore firestore];
    FIRCollectionReference *coll = [db collectionWithPath:@"serviceOffers"];

    NSArray<FIRQuery *> *queries = @[
        [coll queryWhereField:@"petMainKindID" isEqualTo:@(kindID)],
        [coll queryWhereField:@"petMainCategoryIDs" arrayContains:@(kindID)],
        [coll queryWhereField:@"isAllCategories" isEqualTo:@(YES)],
        [coll queryWhereField:@"petMainKindID" isEqualTo:@(0)]
    ];

    dispatch_group_t group = dispatch_group_create();
    NSMutableDictionary<NSString *, ServiceModel *> *uniqueMap = [NSMutableDictionary dictionary];
    NSLock *lock = [[NSLock alloc] init];
    __block NSError *lastError = nil;

    for (FIRQuery *query in queries) {
        dispatch_group_enter(group);
        [query getDocumentsWithCompletion:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
            if (error) {
                [lock lock];
                lastError = error;
                [lock unlock];
            } else if (snapshot) {
                [lock lock];
                for (FIRDocumentSnapshot *doc in snapshot.documents) {
                    if (!uniqueMap[doc.documentID]) {
                        ServiceModel *model = [[ServiceModel alloc] initWithDictionary:doc.data documentID:doc.documentID];
                        if (model && model.isLive) {
                            uniqueMap[doc.documentID] = model;
                        }
                    }
                }
                [lock unlock];
            }
            dispatch_group_leave(group);
        }];
    }

    dispatch_group_notify(group, dispatch_get_global_queue(QOS_CLASS_BACKGROUND, 0), ^{
        [lock lock];
        NSArray<ServiceModel *> *allModels = [uniqueMap.allValues sortedArrayUsingComparator:^NSComparisonResult(ServiceModel *a, ServiceModel *b) {
            NSDate *dateA = a.updatedAt ?: a.createdAt ?: a.timestamp ?: a.availableDate ?: [NSDate distantPast];
            NSDate *dateB = b.updatedAt ?: b.createdAt ?: b.timestamp ?: b.availableDate ?: [NSDate distantPast];
            return [dateB compare:dateA];
        }];
        [lock unlock];

        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) {
                completion(allModels, (allModels.count == 0 && lastError) ? lastError : nil);
            }
        });
    });
}



#pragma mark - Global Services Fetching

- (void)fetchPublicServicesForSearchWithCompletion:(void (^)(NSArray<ServiceModel *> *, NSError * _Nullable))completion
{
    // The public search index must not inherit the discovery preview's limit or
    // availableDate order, which would omit otherwise valid modern service offers.
    FIRQuery *query = [[FIRFirestore firestore] collectionWithPath:@"serviceOffers"];
    [query getDocumentsWithCompletion:^(FIRQuerySnapshot *snapshot, NSError *error) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSMutableArray<ServiceModel *> *services = [NSMutableArray array];
            for (FIRDocumentSnapshot *doc in snapshot.documents ?: @[]) {
                ServiceModel *model = [[ServiceModel alloc] initWithDictionary:doc.data documentID:doc.documentID];
                if (model.isLive) [services addObject:model];
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(services.copy, error);
            });
        });
    }];
}


- (void)fetchServicesForAllMainKinds:(void (^)(NSArray<ServiceModel *> *services,
                                               NSError * _Nullable error))completion
{
    FIRFirestore *db = [FIRFirestore firestore];

    FIRQuery *query =
    [[db collectionWithPath:@"serviceOffers"]
     queryOrderedByField:@"updatedAt"
     descending:YES];

    query = [query queryLimitedTo:100];

    [query getDocumentsWithCompletion:^(FIRQuerySnapshot * _Nullable snapshot,
                                        NSError * _Nullable error)
    {
        if (error || !snapshot) {
            NSLog(@"❌ fetchServicesForAllMainKinds error: %@",
                  error.localizedDescription);
            if (completion) {
                completion(@[], error);
            }
            return;
        }

        dispatch_async(dispatch_get_global_queue(QOS_CLASS_BACKGROUND, 0), ^{

            NSMutableArray<ServiceModel *> *results =
            [NSMutableArray arrayWithCapacity:snapshot.documents.count];

            for (FIRDocumentSnapshot *doc in snapshot.documents) {
                ServiceModel *model =
                [[ServiceModel alloc] initWithDictionary:doc.data
                                              documentID:doc.documentID];
                if (model && model.isLive) {
                    [results addObject:model];
                }
            }

            NSArray<ServiceModel *> *trimmed = results.count > 50
                ? [results subarrayWithRange:NSMakeRange(0, 50)]
                : results.copy;

            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) {
                    completion(trimmed, nil);
                }
            });
        });
    }];
}

#pragma mark - Fetch Latest Services (One-shot)

- (void)fetchLatestServicesWithLimit:(NSInteger)limit
                          completion:(void (^)(NSArray<ServiceModel *> *services,
                                               NSError * _Nullable error))completion
{
    FIRFirestore *db = [FIRFirestore firestore];

    FIRQuery *query = [[db collectionWithPath:@"serviceOffers"]
                       queryOrderedByField:@"updatedAt"
                       descending:YES];

    if (limit > 0) {
        NSInteger fetchLimit = MIN(limit * 3, 150);
        query = [query queryLimitedTo:fetchLimit];
    }

    [query getDocumentsWithCompletion:^(FIRQuerySnapshot * _Nullable snapshot,
                                        NSError * _Nullable error)
    {
        if (error || !snapshot) {
            if (completion) {
                completion(@[], error);
            }
            return;
        }

        NSMutableArray<ServiceModel *> *results = [NSMutableArray array];
        for (FIRDocumentSnapshot *doc in snapshot.documents) {
            ServiceModel *model =
            [[ServiceModel alloc] initWithDictionary:doc.data
                                          documentID:doc.documentID];
            if (model && model.isLive) {
                [results addObject:model];
                if (limit > 0 && (NSInteger)results.count >= limit) {
                    break;
                }
            }
        }

        if (completion) {
            completion(results, nil);
        }
    }];
}

#pragma mark - Search Services (Prefix)

- (void)searchServicesWithText:(NSString *)query
                    completion:(void (^)(NSArray<ServiceModel *> *services))completion
{
    if (query.length == 0) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(@[]);
        });
        return;
    }

    NSString *normalizedQuery = [ArabicNormalizer normalize:query];
    FIRFirestore *db = [FIRFirestore firestore];

    FIRQuery *fsQuery =
    [[[[db collectionWithPath:@"serviceOffers"]
       queryOrderedByField:@"searchTitle"]
      queryStartingAtValues:@[normalizedQuery]]
     queryEndingAtValues:@[[normalizedQuery stringByAppendingString:@"\uf8ff"]]];

    [fsQuery getDocumentsWithCompletion:^(FIRQuerySnapshot * _Nullable snapshot,
                                         NSError * _Nullable error)
    {
        if (error || !snapshot) {
            NSLog(@"❌ searchServicesWithText error: %@", error.localizedDescription);
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(@[]);
            });
            return;
        }

        NSMutableArray<ServiceModel *> *results =
        [NSMutableArray arrayWithCapacity:snapshot.documents.count];

        for (FIRDocumentSnapshot *doc in snapshot.documents) {
            ServiceModel *model =
            [[ServiceModel alloc] initWithDictionary:doc.data
                                          documentID:doc.documentID];

            // 🔒 Safety fallback for old docs
            NSString *normalizedTitle =
                [ArabicNormalizer normalize:model.title ?: @""];

            if (model && model.isLive && [normalizedTitle containsString:normalizedQuery]) {
                [results addObject:model];
            }
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            NSLog(@"✅ Services matched = %lu", (unsigned long)results.count);
            if (completion) completion(results);
        });
    }];
}



#pragma mark - Migration (searchTitle)

- (void)migrateSearchTitleForExistingServices
{
    NSLog(@"ℹ️ migrateSearchTitleForExistingServices is deprecated; searchTitle is maintained server-side.");
}

- (void)stopAllListeners {
    [_allServicesListener remove];
    _allServicesListener = nil;
    [_kindServicesListener remove];
    _kindServicesListener = nil;
    for (id<FIRListenerRegistration> reg in _multiKindListeners) {
        [reg remove];
    }
    [_multiKindListeners removeAllObjects];
}

#pragma mark - Service Requests (Firecore Pipeline)

- (nullable NSString *)currentAuthenticatedUserID {
    return [FIRAuth auth].currentUser.uid;
}

static BOOL PPServiceRequestIsFunctionsError(NSError *error) {
    return [error.domain isEqualToString:@"com.firebase.functions"] ||
        [error.domain isEqualToString:@"FIRFunctionsErrorDomain"];
}

static BOOL PPServiceRequestNeedsCredentialRetry(NSError *error) {
    return PPServiceRequestIsFunctionsError(error) && error.code == FIRFunctionsErrorCodeUnauthenticated;
}

static NSError *PPServiceRequestPublicError(NSError *error) {
    if ([error.domain isEqualToString:@"ServicesManager"] ||
        [error.domain isEqualToString:PPFirebaseSessionBridgeErrorDomain] ||
        PPServiceRequestNeedsCredentialRetry(error)) {
        return [error.domain isEqualToString:@"ServicesManager"] ? error :
            [PPFirebaseSessionBridge publicErrorForError:error fallbackKey:@"service_request_failed"];
    }
    if (PPServiceRequestIsFunctionsError(error) && error.code == FIRFunctionsErrorCodePermissionDenied) {
        return PPServiceWriteError(error.code, @"service_request_permission");
    }
    return PPServiceWriteError(error.code, @"service_request_failed");
}

- (void)sendServiceRequestEnvelope:(NSDictionary *)envelope
                               uid:(NSString *)uid
                refreshCredentials:(BOOL)refreshCredentials
                        completion:(void (^)(NSDictionary * _Nullable, NSError * _Nullable))completion {
    [PPFirebaseSessionBridge ensureFreshAuthSessionForcingRefresh:refreshCredentials completion:^(NSError *authError) {
        void (^send)(void) = ^{
            dispatch_async(dispatch_get_main_queue(), ^{
                if (![[self currentAuthenticatedUserID] isEqualToString:uid]) {
                    completion(nil, PPServiceWriteError(-41, @"service_request_account_changed"));
                    return;
                }
                FIRHTTPSCallable *callable = [[FIRFunctions functionsForRegion:@"us-central1"] HTTPSCallableWithName:@"serviceRequestCommand"];
                [callable callWithObject:envelope completion:^(FIRHTTPSCallableResult *result, NSError *error) {
                    dispatch_async(dispatch_get_main_queue(), ^{
                        if (![[self currentAuthenticatedUserID] isEqualToString:uid]) {
                            completion(nil, PPServiceWriteError(-41, @"service_request_account_changed"));
                        } else if (!refreshCredentials && PPServiceRequestNeedsCredentialRetry(error)) {
                            // The server deduplicates by commandID. Retry the identical request.
                            [self sendServiceRequestEnvelope:envelope uid:uid refreshCredentials:YES completion:completion];
                        } else if (error) {
                            completion(nil, PPServiceRequestPublicError(error));
                        } else {
                            NSDictionary *data = [result.data isKindOfClass:NSDictionary.class] ? result.data : nil;
                            completion(data, data ? nil : PPServiceWriteError(-42, @"service_request_failed"));
                        }
                    });
                }];
            });
        };

        if (authError) {
            completion(nil, [PPFirebaseSessionBridge publicErrorForError:authError fallbackKey:@"service_request_failed"]);
            return;
        }
#if PP_SERVICE_HAS_APP_CHECK
        if (refreshCredentials) {
            [[FIRAppCheck appCheck] tokenForcingRefresh:YES completion:^(FIRAppCheckToken *token, NSError *appCheckError) {
                if (appCheckError || !token.token.length) {
                    dispatch_async(dispatch_get_main_queue(), ^{
                        completion(nil, PPServiceWriteError(-43, @"pp_app_check_unavailable"));
                    });
                } else {
                    send();
                }
            }];
            return;
        }
#endif
        send();
    }];
}

- (void)createServiceRequestForServiceID:(NSString *)serviceID
                                 petName:(nullable NSString *)petName
                                   notes:(nullable NSString *)notes
                              completion:(void (^)(NSString * _Nullable, NSError * _Nullable))completion {
    [self createServiceRequestForServiceID:serviceID petName:petName notes:notes
                                commandID:NSUUID.UUID.UUIDString completion:completion];
}

- (void)createServiceRequestForServiceID:(NSString *)serviceID
                                 petName:(nullable NSString *)petName
                                   notes:(nullable NSString *)notes
                               commandID:(NSString *)commandID
                              completion:(void (^)(NSString * _Nullable, NSError * _Nullable))completion {
    NSString *uid = [self currentAuthenticatedUserID];
    if (!uid.length) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(nil, PPServiceWriteError(-41, @"service_request_sign_in"));
        });
        return;
    }
    NSCharacterSet *whitespace = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    NSString *trimmedServiceID = [serviceID stringByTrimmingCharactersInSet:whitespace] ?: @"";
    NSString *trimmedPetName = [(petName ?: @"") stringByTrimmingCharactersInSet:whitespace];
    NSString *trimmedNotes = [(notes ?: @"") stringByTrimmingCharactersInSet:whitespace];
    NSDictionary *envelope = @{
        @"operation": @"create",
        @"commandID": commandID,
        @"payload": @{@"serviceId": trimmedServiceID, @"petName": trimmedPetName, @"notes": trimmedNotes}
    };
    [self sendServiceRequestEnvelope:envelope uid:uid refreshCredentials:NO completion:^(NSDictionary *data, NSError *error) {
        NSString *requestID = [data[@"requestId"] isKindOfClass:NSString.class] ? data[@"requestId"] : nil;
        if (completion) completion(requestID, error ?: (requestID.length ? nil : PPServiceWriteError(-42, @"service_request_failed")));
    }];
}

- (void)transitionServiceRequestID:(NSString *)requestID
                         operation:(NSString *)operation
                  expectedRevision:(NSInteger)expectedRevision
                            reason:(nullable NSString *)reason
                        completion:(void (^)(NSDictionary<NSString *, id> * _Nullable result, NSError * _Nullable error))completion {
    NSString *uid = [FIRAuth auth].currentUser.uid ?: @"";
    if (uid.length == 0) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(nil, PPServiceWriteError(-41, @"service_request_sign_in"));
        });
        return;
    }
    NSString *trimmedReason = [(reason ?: @"") stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSDictionary *envelope = @{
        @"operation": operation ?: @"",
        @"commandID": [[NSUUID UUID] UUIDString],
        @"requestId": requestID ?: @"",
        @"expectedRevision": @(expectedRevision),
        @"payload": @{
            @"reason": trimmedReason
        }
    };

    [self sendServiceRequestEnvelope:envelope uid:uid refreshCredentials:NO completion:^(NSDictionary *result, NSError *error) {
        if (completion) completion(result, error);
    }];
}

- (nullable id)listenServiceRequestsForServiceID:(NSString *)serviceID
                                      asProvider:(BOOL)asProvider
                                      completion:(void (^)(NSArray<NSDictionary<NSString *, id> *> *requests, NSError * _Nullable error))completion {
    NSString *uid = [FIRAuth auth].currentUser.uid ?: @"";
    if (uid.length == 0 || serviceID.length == 0) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(@[], nil);
        });
        return nil;
    }
    NSString *field = asProvider ? @"providerUid" : @"customerUid";
    FIRQuery *query = [[[FIRFirestore firestore] collectionWithPath:@"serviceRequests"] queryWhereField:field isEqualTo:uid];
    return [query addSnapshotListener:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
        if (error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(@[], error);
            });
            return;
        }
        NSMutableArray<NSDictionary<NSString *, id> *> *items = [NSMutableArray array];
        for (FIRDocumentSnapshot *doc in snapshot.documents) {
            NSDictionary *d = doc.data ?: @{};
            NSString *docServiceID = [d[@"serviceId"] isKindOfClass:NSString.class] ? d[@"serviceId"] : @"";
            if (![docServiceID isEqualToString:serviceID]) continue;
            double updatedMs = 0;
            id rawUpdated = d[@"updatedAt"] ?: d[@"createdAt"];
            if ([rawUpdated isKindOfClass:FIRTimestamp.class]) {
                updatedMs = [(FIRTimestamp *)rawUpdated dateValue].timeIntervalSince1970 * 1000.0;
            } else if ([rawUpdated isKindOfClass:NSNumber.class]) {
                updatedMs = [(NSNumber *)rawUpdated doubleValue];
            }
            NSDictionary *normalized = @{
                @"requestId": [d[@"requestId"] isKindOfClass:NSString.class] ? d[@"requestId"] : doc.documentID,
                @"serviceId": docServiceID,
                @"serviceTitle": [d[@"serviceTitle"] isKindOfClass:NSString.class] ? d[@"serviceTitle"] : @"",
                @"customerUid": [d[@"customerUid"] isKindOfClass:NSString.class] ? d[@"customerUid"] : @"",
                @"customerName": [d[@"customerName"] isKindOfClass:NSString.class] ? d[@"customerName"] : @"",
                @"providerUid": [d[@"providerUid"] isKindOfClass:NSString.class] ? d[@"providerUid"] : @"",
                @"providerName": [d[@"providerName"] isKindOfClass:NSString.class] ? d[@"providerName"] : @"",
                @"petName": [d[@"petName"] isKindOfClass:NSString.class] ? d[@"petName"] : @"",
                @"notes": [d[@"notes"] isKindOfClass:NSString.class] ? d[@"notes"] : @"",
                @"status": [d[@"status"] isKindOfClass:NSString.class] ? d[@"status"] : @"requested",
                @"revision": [d[@"revision"] isKindOfClass:NSNumber.class] ? d[@"revision"] : @1,
                @"statusReason": [d[@"statusReason"] isKindOfClass:NSString.class] ? d[@"statusReason"] : @"",
                @"disputeReason": [d[@"disputeReason"] isKindOfClass:NSString.class] ? d[@"disputeReason"] : @"",
                @"resolutionNote": [d[@"resolutionNote"] isKindOfClass:NSString.class] ? d[@"resolutionNote"] : @"",
                @"updatedAtMs": @(updatedMs)
            };
            [items addObject:normalized];
        }
        [items sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            return [(NSNumber *)b[@"updatedAtMs"] compare:(NSNumber *)a[@"updatedAtMs"]];
        }];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(items.copy, nil);
        });
    }];
}

- (void)stopServiceRequestsListener:(nullable id)listener {
    if ([listener conformsToProtocol:@protocol(FIRListenerRegistration)]) {
        [(id<FIRListenerRegistration>)listener remove];
    }
}

- (void)dealloc {
    [self stopAllListeners];
}

@end
