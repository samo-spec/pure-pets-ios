//
//  PPPetProfileManager.m
//  Pure Pets
//
//  Extracted from UserManager (Phase 2B) — owns all pet-profile and pet-reminder
//  Firestore operations for the current user.
//

#import "PPPetProfileManager.h"
#import "PPPetProfile.h"
#import "PPPetReminder.h"
#import "PPAuditLogger.h"
#import <math.h>

@import FirebaseAuth;
@import FirebaseFirestore;
@import FirebaseStorage;

static NSString *const kPPPetProfilesCollection = @"petProfiles";
static NSString *const kPPPetRemindersCollection = @"petReminders";

NSNotificationName const PPPetProfileManagerDidChangeNotification =
    @"PPPetProfileManagerDidChangeNotification";

@implementation PPPetProfileManager

// MARK: - Singleton

+ (instancetype)sharedManager {
    static PPPetProfileManager *shared;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[PPPetProfileManager alloc] init];
    });
    return shared;
}

// MARK: - Private Helpers

/// Resolve the current user's Firestore document reference.
/// Uses `currentUserUID` (set by UserManager) with fallback to FIRAuth.
- (nullable FIRDocumentReference *)pp_currentUserDocumentReference {
    NSString *uid = [FIRAuth auth].currentUser.uid;
    if (uid.length == 0) {
        uid = self.currentUserUID;
    }
    if (uid.length == 0) { return nil; }
    return [[[FIRFirestore firestore] collectionWithPath:@"UsersCol"] documentWithPath:uid];
}

/// Resolve the raw UID string (for Storage paths).
/// Always prefer the active FIRAuth UID so Storage Security Rules match request.auth.uid.
- (nullable NSString *)pp_resolvedUID {
    NSString *authUID = [FIRAuth auth].currentUser.uid;
    if (authUID.length > 0) {
        return authUID;
    }
    return self.currentUserUID.length > 0 ? self.currentUserUID : nil;
}

/// Public accessor — delegates to the private helper.
- (nullable NSString *)resolvedUID {
    return [self pp_resolvedUID];
}

// MARK: - Pet Profiles

- (void)fetchPetProfilesForCurrentUserWithCompletion:(void (^)(NSArray<PPPetProfile *> * _Nullable pets,
                                                               NSError * _Nullable error))completion
{
    FIRDocumentReference *userRef = [self pp_currentUserDocumentReference];
    if (!userRef) {
        if (completion) completion(@[], [NSError errorWithDomain:@"PPPetProfileManager"
                                                           code:401
                                                       userInfo:@{NSLocalizedDescriptionKey: @"Missing authenticated user"}]);
        return;
    }

    [[[userRef collectionWithPath:kPPPetProfilesCollection] queryOrderedByField:@"createdAt" descending:NO]
     getDocumentsWithCompletion:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
        NSMutableArray<PPPetProfile *> *items = [NSMutableArray array];
        for (FIRDocumentSnapshot *doc in snapshot.documents) {
            PPPetProfile *pet = [[PPPetProfile alloc] initWithSnapshot:doc];
            if (pet && ![pet.source isEqualToString:@"community_adoption"]) {
                [items addObject:pet];
            }
        }
        if (completion) completion(items.copy, error);
    }];
}

- (void)fetchOwnerPassportForPetID:(NSString *)petID
                        completion:(void (^)(NSDictionary<NSString *, NSString *> *, NSError *))completion {
    FIRDocumentReference *userRef = [self pp_currentUserDocumentReference];
    if (!userRef || petID.length == 0) {
        if (completion) completion(nil, [NSError errorWithDomain:@"PPPetProfileManager" code:400 userInfo:nil]);
        return;
    }
    FIRDocumentReference *ref = [[[[userRef collectionWithPath:kPPPetProfilesCollection] documentWithPath:petID]
                                  collectionWithPath:@"privatePassport"] documentWithPath:@"owner"];
    [ref getDocumentWithSource:FIRFirestoreSourceServer completion:^(FIRDocumentSnapshot *snapshot, NSError *error) {
        if (error) { if (completion) completion(nil, error); return; }
        id raw = snapshot.data[@"ownerReportedFields"];
        NSMutableDictionary *fields = [NSMutableDictionary dictionary];
        if ([raw isKindOfClass:NSDictionary.class]) {
            [(NSDictionary *)raw enumerateKeysAndObjectsUsingBlock:^(id key, id value, BOOL *stop) {
                if ([key isKindOfClass:NSString.class] && [value isKindOfClass:NSString.class]) fields[key] = value;
            }];
        }
        if (completion) completion(fields.copy, nil);
    }];
}

- (void)savePetProfile:(PPPetProfile *)pet completion:(void (^)(NSError * _Nullable error))completion
{
    FIRDocumentReference *userRef = [self pp_currentUserDocumentReference];
    if (!userRef) {
        if (completion) completion([NSError errorWithDomain:@"PPPetProfileManager"
                                                      code:401
                                                  userInfo:@{NSLocalizedDescriptionKey: @"Missing authenticated user"}]);
        return;
    }

    NSString *petID = pet.petID.length ? pet.petID : [NSUUID UUID].UUIDString;
    pet.petID = petID;
    pet.updatedAt = [NSDate date];
    if (!pet.createdAt) pet.createdAt = pet.updatedAt;

    FIRDocumentReference *petRef = [[userRef collectionWithPath:kPPPetProfilesCollection] documentWithPath:petID];
    NSDictionary *data = [pet toDictionary];
    NSDictionary *baseline = [pet.ownerPassportBaseline copy] ?: @{};
    NSDictionary *ownerFields = [pet.ownerPassport copy]; // nil: untouched; never overwrite an unloaded passport
    FIRDocumentReference *ownerRef = [[petRef collectionWithPath:@"privatePassport"] documentWithPath:@"owner"];

    [[FIRFirestore firestore] runTransactionWithBlock:^id _Nullable(FIRTransaction * _Nonnull transaction,
                                                                     NSError *__autoreleasing  _Nullable * _Nullable errorPointer) {

        FIRDocumentSnapshot *userSnap = [transaction getDocument:userRef error:errorPointer];
        if (*errorPointer) {
            return nil;
        }

        if (ownerFields) {
            FIRDocumentSnapshot *ownerSnap = [transaction getDocument:ownerRef error:errorPointer];
            if (*errorPointer) return nil;
            id raw = ownerSnap.data[@"ownerReportedFields"];
            NSDictionary *latest = [raw isKindOfClass:NSDictionary.class] ? raw : @{};
            if (![latest isEqualToDictionary:baseline]) {
                *errorPointer = [NSError errorWithDomain:@"PPPetProfileManager" code:409
                    userInfo:@{NSLocalizedDescriptionKey: kLang(@"passport_conflict") ?: @"Passport changed on another device. Reopen and try again."}];
                return nil;
            }
        }
        NSString *oldDefaultPetID = [userSnap.data[@"defaultPetProfileID"] isKindOfClass:NSString.class]
            ? userSnap.data[@"defaultPetProfileID"]
            : nil;

        if (pet.isDefaultPet) {
            if (oldDefaultPetID.length && ![oldDefaultPetID isEqualToString:petID]) {
                FIRDocumentReference *oldPetRef =
                    [[userRef collectionWithPath:kPPPetProfilesCollection] documentWithPath:oldDefaultPetID];

                FIRDocumentSnapshot *oldPetSnap = [transaction getDocument:oldPetRef error:errorPointer];
                if (*errorPointer) return nil;

                if (oldPetSnap.exists) {
                    [transaction updateData:@{@"isDefaultPet": @NO, @"updatedAt": [FIRFieldValue fieldValueForServerTimestamp]} forDocument:oldPetRef];
                }
            }

            [transaction setData:@{
                @"defaultPetProfileID": petID,
                @"updatedAt": [FIRFieldValue fieldValueForServerTimestamp]
            } forDocument:userRef merge:YES];
        }

        [transaction setData:data forDocument:petRef merge:YES];
        if (ownerFields) {
            [transaction setData:@{@"ownerReportedFields": ownerFields,
                                   @"schemaVersion": @1,
                                   @"updatedAt": [FIRFieldValue fieldValueForServerTimestamp]}
                     forDocument:ownerRef];
        }
        return nil;

    } completion:^(id _Nullable result, NSError * _Nullable error) {
        if (completion) completion(error);
    }];
}

- (void)deletePetProfileWithID:(NSString *)petID completion:(void (^)(NSError * _Nullable error))completion
{
    FIRDocumentReference *userRef = [self pp_currentUserDocumentReference];
    if (!userRef || petID.length == 0) {
        if (completion) completion([NSError errorWithDomain:@"PPPetProfileManager"
                                                      code:400
                                                  userInfo:@{NSLocalizedDescriptionKey: @"Invalid pet id"}]);
        return;
    }

    [[[userRef collectionWithPath:kPPPetProfilesCollection] documentWithPath:petID] deleteDocumentWithCompletion:^(NSError * _Nullable error) {
        if (!error) {
            [PPAuditLogger writeAuditLogForAction:@"deletePetProfile" collection:kPPPetProfilesCollection documentId:petID data:nil];
        }
        if (completion) completion(error);
    }];
}

- (void)setDefaultPetProfileID:(NSString *)petID completion:(void (^)(NSError * _Nullable error))completion
{
    FIRDocumentReference *userRef = [self pp_currentUserDocumentReference];
    if (!userRef || petID.length == 0) {
        if (completion) completion([NSError errorWithDomain:@"PPPetProfileManager"
                                                      code:400
                                                  userInfo:@{NSLocalizedDescriptionKey: @"Invalid pet id"}]);
        return;
    }

    [self fetchPetProfilesForCurrentUserWithCompletion:^(NSArray<PPPetProfile *> * _Nullable pets, NSError * _Nullable error) {
        if (error) { if (completion) completion(error); return; }

        FIRWriteBatch *batch = [[FIRFirestore firestore] batch];
        for (PPPetProfile *pet in pets) {
            FIRDocumentReference *ref = [[userRef collectionWithPath:kPPPetProfilesCollection] documentWithPath:pet.petID];
            pet.isDefaultPet = [pet.petID isEqualToString:petID];
            [batch updateData:@{@"isDefaultPet": @(pet.isDefaultPet), @"updatedAt": [FIRFieldValue fieldValueForServerTimestamp]} forDocument:ref];
        }
        [batch setData:@{ @"defaultPetProfileID": petID,
                          @"updatedAt": [FIRFieldValue fieldValueForServerTimestamp] }
           forDocument:userRef
                merge:YES];
        [batch commitWithCompletion:^(NSError * _Nullable error) {
            if (!error) {
                [[NSNotificationCenter defaultCenter]
                    postNotificationName:PPPetProfileManagerDidChangeNotification
                                  object:self
                                userInfo:@{ @"defaultPetProfileID": petID }];
            }
            if (completion) {
                completion(error);
            }
        }];
    }];
}

- (void)uploadPetImage:(UIImage *)image petID:(NSString *)petID completion:(void (^)(NSString * _Nullable imageURL, NSError * _Nullable error))completion
{
    NSString *uid = [FIRAuth auth].currentUser.uid;
    if (uid.length == 0 || petID.length == 0 || !image || [petID containsString:@"/"]) {
        if (completion) completion(nil, [NSError errorWithDomain:@"PPPetProfileManager" code:400 userInfo:nil]);
        return;
    }

    // Encode a bounded, correctly oriented JPEG away from the main thread.
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        CGFloat longest = MAX(image.size.width, image.size.height);
        if (!isfinite(longest) || longest <= 0 || image.size.width <= 0 || image.size.height <= 0) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(nil, [NSError errorWithDomain:@"PPPetProfileManager" code:422 userInfo:nil]);
            });
            return;
        }
        CGFloat ratio = MIN(1.0, 1600.0 / longest);
        CGSize size = CGSizeMake(MAX(1, floor(image.size.width * ratio)), MAX(1, floor(image.size.height * ratio)));
        UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
        format.scale = 1;
        format.opaque = YES;
        UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size format:format];
        UIImage *normalized = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
            [UIColor.whiteColor setFill];
            UIRectFill(CGRectMake(0, 0, size.width, size.height));
            [image drawInRect:CGRectMake(0, 0, size.width, size.height)];
        }];
        NSData *data = [GM compressImageToMaxSize:normalized maxSizeKB:600];
        if (!data.length || data.length > 10 * 1024 * 1024) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(nil, [NSError errorWithDomain:@"PPPetProfileManager" code:422 userInfo:nil]);
            });
            return;
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (![[FIRAuth auth].currentUser.uid isEqualToString:uid]) {
                if (completion) completion(nil, [NSError errorWithDomain:@"PPPetProfileManager" code:401 userInfo:nil]);
                return;
            }
            FIRStorageReference *ref = [[[[[FIRStorage storage] reference] child:@"users"] child:uid]
                                        child:[NSString stringWithFormat:@"pets/%@/avatar.jpg", petID]];
            FIRStorageMetadata *meta = [FIRStorageMetadata new];
            meta.contentType = @"image/jpeg";
            meta.cacheControl = @"private, max-age=0, must-revalidate";

            [ref putData:data metadata:meta completion:^(FIRStorageMetadata *metadata, NSError *error) {
                if (error || ![[FIRAuth auth].currentUser.uid isEqualToString:uid]) {
                    if (completion) completion(nil, error ?: [NSError errorWithDomain:@"PPPetProfileManager" code:401 userInfo:nil]);
                    return;
                }
                [ref downloadURLWithCompletion:^(NSURL *URL, NSError *urlError) {
                    if (urlError || !URL || ![[FIRAuth auth].currentUser.uid isEqualToString:uid]) {
                        if (completion) completion(nil, urlError ?: [NSError errorWithDomain:@"PPPetProfileManager" code:422 userInfo:nil]);
                        return;
                    }
                    // Keep existing Firebase alt/token parameters intact; each replacement
                    // receives its own URL cache key across the profile, home and editor.
                    NSURLComponents *components = [NSURLComponents componentsWithURL:URL resolvingAgainstBaseURL:NO];
                    NSMutableArray<NSURLQueryItem *> *items = [components.queryItems mutableCopy] ?: [NSMutableArray array];
                    [items addObject:[NSURLQueryItem queryItemWithName:@"ppv" value:NSUUID.UUID.UUIDString]];
                    components.queryItems = items;
                    NSString *versionedURL = components.URL.absoluteString;
                    if (completion) completion(versionedURL, versionedURL.length ? nil : [NSError errorWithDomain:@"PPPetProfileManager" code:422 userInfo:nil]);
                }];
            }];
        });
    });
}

// MARK: - Pet Reminders

- (void)fetchPetRemindersForCurrentUserWithCompletion:(void (^)(NSArray<PPPetReminder *> * _Nullable reminders,
                                                                NSError * _Nullable error))completion
{
    FIRDocumentReference *userRef = [self pp_currentUserDocumentReference];
    if (!userRef) {
        if (completion) completion(@[], [NSError errorWithDomain:@"PPPetProfileManager"
                                                           code:401
                                                       userInfo:@{NSLocalizedDescriptionKey: @"Missing authenticated user"}]);
        return;
    }

    [[[userRef collectionWithPath:kPPPetRemindersCollection] queryOrderedByField:@"fireDate" descending:NO]
     getDocumentsWithCompletion:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
        NSMutableArray<PPPetReminder *> *items = [NSMutableArray array];
        for (FIRDocumentSnapshot *doc in snapshot.documents) {
            PPPetReminder *reminder = [[PPPetReminder alloc] initWithSnapshot:doc];
            if (reminder) [items addObject:reminder];
        }
        if (completion) completion(items.copy, error);
    }];
}

- (void)savePetReminder:(PPPetReminder *)reminder completion:(void (^)(NSError * _Nullable error))completion
{
    FIRDocumentReference *userRef = [self pp_currentUserDocumentReference];
    if (!userRef) {
        if (completion) completion([NSError errorWithDomain:@"PPPetProfileManager"
                                                      code:401
                                                  userInfo:@{NSLocalizedDescriptionKey: @"Missing authenticated user"}]);
        return;
    }

    NSString *identifier = reminder.reminderID.length ? reminder.reminderID : [NSUUID UUID].UUIDString;
    reminder.reminderID = identifier;
    reminder.updatedAt = [NSDate date];
    if (!reminder.createdAt) reminder.createdAt = reminder.updatedAt;

    FIRDocumentReference *ref = [[userRef collectionWithPath:kPPPetRemindersCollection] documentWithPath:identifier];
    [ref setData:[reminder toDictionary] merge:YES completion:^(NSError * _Nullable error) {
        if (!error) {
            [PPAuditLogger writeAuditLogForAction:@"savePetReminder" collection:kPPPetRemindersCollection documentId:identifier data:[reminder toDictionary]];
        }
        if (completion) completion(error);
    }];
}

- (void)deletePetReminderWithID:(NSString *)reminderID completion:(void (^)(NSError * _Nullable error))completion
{
    FIRDocumentReference *userRef = [self pp_currentUserDocumentReference];
    if (!userRef || reminderID.length == 0) {
        if (completion) completion([NSError errorWithDomain:@"PPPetProfileManager"
                                                      code:400
                                                  userInfo:@{NSLocalizedDescriptionKey: @"Invalid reminder id"}]);
        return;
    }

    [[[userRef collectionWithPath:kPPPetRemindersCollection] documentWithPath:reminderID] deleteDocumentWithCompletion:completion];
}

@end
