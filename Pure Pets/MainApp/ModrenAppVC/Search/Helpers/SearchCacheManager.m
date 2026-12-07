#import "SearchCacheManager.h"
#import "PetAdManager.h"
#import "PetAd.h"
#import "PetAccessoryManager.h"
#import "PetAccessory.h"
#import "ServicesManager.h"
#import "ServiceModel.h"
#import "VetManager.h"
#import "VetModel.h"
#import "PPSearchHelper.h"

@interface SearchCacheManager ()
@property (atomic, copy) NSArray *snapshot;
@property (atomic, readwrite) BOOL hasPartialResults;
// Warm-up state and completions are main-queue owned.
@property (nonatomic) BOOL didWarmUp;
@property (nonatomic) BOOL isWarmingUp;
@property (nonatomic) NSUInteger generation;
@property (nonatomic, strong) NSMutableArray<SearchCacheCompletion> *waiters;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSArray *> *sourceSnapshots;
@property (nonatomic, strong) NSMutableSet<NSString *> *failedSources;
@end

@implementation SearchCacheManager

+ (instancetype)shared {
    static SearchCacheManager *manager;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ manager = [SearchCacheManager new]; });
    return manager;
}

- (void)warmUpCacheIfNeeded:(SearchCacheCompletion)completion {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.didWarmUp) {
            if (completion) completion();
            return;
        }
        if (!self.waiters) self.waiters = [NSMutableArray array];
        if (completion) [self.waiters addObject:[completion copy]];
        if (self.isWarmingUp) return;
        [self beginWarmUp];
    });
}

- (void)beginWarmUp {
    self.isWarmingUp = YES;
    NSUInteger generation = self.generation;
    if (!self.sourceSnapshots) self.sourceSnapshots = [NSMutableDictionary dictionary];
    if (!self.failedSources) self.failedSources = [NSMutableSet set];
    NSArray<NSString *> *sources = @[@"ads", @"accessories", @"food", @"pharmacy", @"services", @"vets"];
    NSSet *requested = self.sourceSnapshots.count > 0 && self.failedSources.count > 0
        ? self.failedSources.copy : [NSSet setWithArray:sources];
    dispatch_group_t group = dispatch_group_create();
    void (^finish)(NSString *, NSArray *, NSError *) = ^(NSString *source, NSArray *items, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (generation == self.generation) {
                if (error) [self.failedSources addObject:source];
                else [self.failedSources removeObject:source];
                // Preserve a successful previous snapshot if a retry fails.
                if (!error || items.count > 0 || !self.sourceSnapshots[source]) {
                    self.sourceSnapshots[source] = items ?: @[];
                }
            }
            dispatch_group_leave(group);
        });
    };
    if ([requested containsObject:@"ads"]) {
        dispatch_group_enter(group);
        [[PetAdManager sharedManager] fetchPublicAdsForSearchWithCompletion:^(NSArray<PetAd *> *ads, NSError *error) {
            finish(@"ads", ads, error);
        }];
    }
    if ([requested containsObject:@"accessories"]) {
        dispatch_group_enter(group);
        [PetAccessoryManager fetchPublicMarketSearchItemsOfKind:AccessTypeAccessory completion:^(NSArray<PetAccessory *> *items, NSError *error) {
            finish(@"accessories", items, error);
        }];
    }
    if ([requested containsObject:@"food"]) {
        dispatch_group_enter(group);
        [PetAccessoryManager fetchPublicMarketSearchItemsOfKind:AccessTypeFood completion:^(NSArray<PetAccessory *> *items, NSError *error) {
            finish(@"food", items, error);
        }];
    }
    if ([requested containsObject:@"pharmacy"]) {
        dispatch_group_enter(group);
        [PetAccessoryManager fetchPublicPharmacyAccessoriesWithCompletion:^(NSArray<PetAccessory *> *items, NSError *error) {
            finish(@"pharmacy", items, error);
        }];
    }
    if ([requested containsObject:@"services"]) {
        dispatch_group_enter(group);
        [[ServicesManager sharedInstance] fetchPublicServicesForSearchWithCompletion:^(NSArray<ServiceModel *> *items, NSError *error) {
            finish(@"services", items, error);
        }];
    }
    if ([requested containsObject:@"vets"]) {
        dispatch_group_enter(group);
        [[VetManager sharedManager] fetchAllVetsWithCompletion:^(NSArray<VetModel *> *items, NSError *error) {
            NSMutableArray *publicVets = [NSMutableArray array];
            for (VetModel *vet in items ?: @[]) {
                NSString *status = [[vet.verificationStatus ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] lowercaseString];
                // Match VetManager's public-listability predicate, including legacy profiles.
                if (!vet.isDisabled && (status.length == 0 || [@[@"approved", @"active", @"verified"] containsObject:status])) {
                    [publicVets addObject:vet];
                }
            }
            finish(@"vets", publicVets.copy, error);
        }];
    }
    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        if (generation != self.generation) return;
        NSMutableArray *all = [NSMutableArray array];
        for (NSString *source in sources) [all addObjectsFromArray:self.sourceSnapshots[source] ?: @[]];
        self.snapshot = all.copy;
        self.hasPartialResults = self.failedSources.count > 0;
        self.didWarmUp = YES;
        self.isWarmingUp = NO;
        NSArray<SearchCacheCompletion> *callbacks = self.waiters.copy;
        [self.waiters removeAllObjects];
        for (SearchCacheCompletion callback in callbacks) callback();
    });
}

- (void)retryIncompleteCacheWithCompletion:(SearchCacheCompletion)completion {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.isWarmingUp && self.hasPartialResults) self.didWarmUp = NO;
        [self warmUpCacheIfNeeded:completion];
    });
}

- (NSArray *)cachedSearchableItems {
    return self.snapshot ?: @[];
}

+ (NSString *)searchableTextForObject:(id)object {
    NSMutableArray<NSString *> *fields = [NSMutableArray array];
    void (^add)(id) = ^(id value) {
        if ([value isKindOfClass:NSString.class] && [value length] > 0) [fields addObject:value];
    };
    if ([object isKindOfClass:PetAd.class]) {
        PetAd *ad = object;
        add(ad.searchTitle); add(ad.adTitle);
        for (NSString *keyword in ad.keywords) add(keyword);
    } else if ([object isKindOfClass:PetAccessory.class]) {
        PetAccessory *item = object;
        add(item.searchTitle); add(item.name);
        for (NSString *token in item.searchTokens) add(token);
    } else if ([object isKindOfClass:ServiceModel.class]) {
        ServiceModel *service = object;
        add(service.searchTitle); add(service.title); add(service.category);
        add(service.serviceTypeText); add(service.localizedTypeName); add(service.desc);
        for (NSString *category in service.categories) add(category);
        for (NSString *category in service.targetCategories) add(category);
    } else if ([object isKindOfClass:VetModel.class]) {
        VetModel *vet = object;
        add(vet.title); add(vet.name_lowercase); add(vet.cityName);
        add(vet.descriptionText);
        for (NSString *animal in vet.animalTypes) add(animal);
        for (NSString *area in vet.workingAreas) add(area);
    }
    return [fields componentsJoinedByString:@" "];
}

- (NSArray *)searchWithQuery:(NSString *)query {
    NSString *normalized = [PPSearchHelper pp_normalizedSearchString:query];
    if (normalized.length == 0) return @[];
    NSMutableArray *results = [NSMutableArray array];
    for (id object in self.cachedSearchableItems) {
        PPSearchScore score = [PPSearchHelper pp_scoreForText:[SearchCacheManager searchableTextForObject:object] normalizedQuery:normalized];
        if (score.matched) [results addObject:object];
    }
    return results.copy;
}

- (void)clearCache {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.generation += 1;
        self.snapshot = @[];
        self.hasPartialResults = NO;
        self.didWarmUp = NO;
        self.isWarmingUp = NO;
        [self.sourceSnapshots removeAllObjects];
        [self.failedSources removeAllObjects];
        // Drop callbacks from the invalidated session; never publish old data.
        [self.waiters removeAllObjects];
    });
}
@end
