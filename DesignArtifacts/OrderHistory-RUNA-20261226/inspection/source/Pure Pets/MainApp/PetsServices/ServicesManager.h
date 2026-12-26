//
//  ServicesManager.h
//  Pure Pets
//
//  Created by Mohammed Ahmed on 14/07/2025.
//



#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@class ServiceModel;
@protocol FIRListenerRegistration;

NS_ASSUME_NONNULL_BEGIN

@interface ServicesManager : NSObject

+ (instancetype)sharedInstance;
- (void)searchServicesWithText:(NSString *)query
                    completion:(void (^)(NSArray<ServiceModel *> *services))completion;
// Add service with image
- (void)addService:(ServiceModel *)service
             image:(nullable UIImage *)image
        completion:(void (^)(NSError * _Nullable error))completion;

// Update existing service
- (void)updateService:(NSString *)documentID
            withModel:(ServiceModel *)service
           completion:(void (^)(NSError * _Nullable error))completion;

// Delete service by ID
- (void)deleteService:(NSString *)documentID
           completion:(void (^)(NSError * _Nullable error))completion;

// Real-time listener to all live public services
- (void)listenToAllServicesWithCompletion:(void (^)(NSArray<ServiceModel *> *services, NSError * _Nullable error))completion;

// Real-time listener to all services owned by a specific provider (includes disabled/blocked)
- (id<FIRListenerRegistration>)listenToServicesForOwnerID:(NSString *)ownerID
                                               completion:(void (^)(NSArray<ServiceModel *> *services, NSError * _Nullable error))completion;

// Real-time listener to services for specific petMainKindID
- (void)listenToServicesForPetMainKindID:(NSInteger)kindID
                              completion:(void (^)(NSArray<ServiceModel *> *services, NSError * _Nullable error))completion;

// One-shot fetch by petMainKindID (no live listener retained).
- (void)fetchServicesForPetMainKindID:(NSInteger)kindID
                           completion:(void (^)(NSArray<ServiceModel *> *services, NSError * _Nullable error))completion;

- (void)fetchLatestServicesWithLimit:(NSInteger)limit
                          completion:(void (^)(NSArray<ServiceModel *> *services,
                                               NSError * _Nullable error))completion;
- (void)migrateSearchTitleForExistingServices;

- (void)fetchServicesForAllMainKinds:(void (^)(NSArray<ServiceModel *> *services,
                                               NSError * _Nullable error))completion;

/// Public search source, not the 50-item discovery preview.
- (void)fetchPublicServicesForSearchWithCompletion:(void (^)(NSArray<ServiceModel *> *services,
                                                            NSError * _Nullable error))completion;

/// Removes all active Firestore listeners. Call on logout or when listeners are no longer needed.
- (void)stopAllListeners;

#pragma mark - Service Requests (Firecore Pipeline)

- (nullable NSString *)currentAuthenticatedUserID;

- (void)createServiceRequestForServiceID:(NSString *)serviceID
                                 petName:(nullable NSString *)petName
                                   notes:(nullable NSString *)notes
                              completion:(void (^)(NSString * _Nullable requestID, NSError * _Nullable error))completion;

- (void)createServiceRequestForServiceID:(NSString *)serviceID
                                 petName:(nullable NSString *)petName
                                   notes:(nullable NSString *)notes
                               commandID:(NSString *)commandID
                              completion:(void (^)(NSString * _Nullable requestID, NSError * _Nullable error))completion
    NS_SWIFT_NAME(createServiceRequest(forServiceID:petName:notes:commandID:completion:));

- (void)previewCareRequest:(NSString *)serviceID provider:(NSString *)providerUID
                completion:(void (^)(NSDictionary<NSString *, id> * _Nullable, NSError * _Nullable))completion
    NS_SWIFT_NAME(previewCareRequest(_:provider:completion:));

- (void)submitCareRequest:(NSString *)serviceID provider:(NSString *)providerUID
                    petID:(NSString *)petID name:(NSString *)petName notes:(NSString *)notes
              preferredMs:(nullable NSNumber *)preferredMs quoteID:(NSString *)quoteID commandID:(NSString *)commandID
               completion:(void (^)(NSString * _Nullable, NSError * _Nullable))completion
    NS_SWIFT_NAME(submitCareRequest(_:provider:petID:name:notes:preferredMs:quoteID:commandID:completion:));

- (void)submitCareRequest:(NSString *)serviceID provider:(NSString *)providerUID
                addressID:(NSString *)addressID addressFingerprint:(NSString *)addressFingerprint
                    petID:(NSString *)petID name:(NSString *)petName notes:(NSString *)notes
              preferredMs:(nullable NSNumber *)preferredMs quoteID:(NSString *)quoteID commandID:(NSString *)commandID
               completion:(void (^)(NSString * _Nullable, NSError * _Nullable))completion
    NS_SWIFT_NAME(submitCareRequest(_:provider:addressID:addressFingerprint:petID:name:notes:preferredMs:quoteID:commandID:completion:));

- (nullable id)listenCustomerHistory:(NSInteger)limit requestID:(nullable NSString *)requestID completion:(void (^)(NSArray<NSDictionary<NSString *, id> *> *, NSError * _Nullable))completion
    NS_SWIFT_NAME(listenCustomerHistory(_:requestID:completion:));

/// Same customer-scoped read, including cache-to-server transitions for the combined history.
- (nullable id)listenCustomerHistoryWithMetadata:(NSInteger)limit
                                       snapshot:(void (^)(NSArray<NSDictionary<NSString *, id> *> *requests, BOOL fromCache, NSError * _Nullable error))snapshot
    NS_SWIFT_NAME(listenCustomerHistoryWithMetadata(_:snapshot:));

- (void)transitionServiceRequestID:(NSString *)requestID
                         operation:(NSString *)operation
                  expectedRevision:(NSInteger)expectedRevision
                            reason:(nullable NSString *)reason
                        completion:(void (^)(NSDictionary<NSString *, id> * _Nullable result, NSError * _Nullable error))completion;

- (nullable id)listenServiceRequestsForServiceID:(NSString *)serviceID
                                      asProvider:(BOOL)asProvider
                                      completion:(void (^)(NSArray<NSDictionary<NSString *, id> *> *requests, NSError * _Nullable error))completion;

- (void)stopServiceRequestsListener:(nullable id)listener;
@end

NS_ASSUME_NONNULL_END
