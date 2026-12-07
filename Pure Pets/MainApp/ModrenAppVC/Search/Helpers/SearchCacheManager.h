//
//  SearchCacheManager.h
//  Pure Pets
//
//  Created by Mohammed Ahmed on 12/01/2026.
//


#import <Foundation/Foundation.h>

@class PetAd;
@class PetAccessory;
@class ServiceModel;

NS_ASSUME_NONNULL_BEGIN

typedef void(^SearchCacheCompletion)(void);

@interface SearchCacheManager : NSObject

+ (instancetype)shared;

/// Load public ads, market products, pharmacy products, services and veterinarians.
@property (atomic, readonly) BOOL hasPartialResults;
/// The immutable snapshot used by the controller's single ranking pass.
- (NSArray *)cachedSearchableItems;
+ (NSString *)searchableTextForObject:(id)object;
/// Retry the missing sources through the same cache owner.
- (void)retryIncompleteCacheWithCompletion:(nullable SearchCacheCompletion)completion;
/// Load ALL supported searchable data once.
- (void)warmUpCacheIfNeeded:(nullable SearchCacheCompletion)completion;

/// Search locally (contains / prefix / end)
- (NSArray *)searchWithQuery:(NSString *)query;

/// Clear cache manually (logout / memory warning)
- (void)clearCache;

@end

NS_ASSUME_NONNULL_END
