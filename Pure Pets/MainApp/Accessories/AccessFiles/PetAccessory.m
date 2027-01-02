#import "PetAccessory.h"
#import "PPStoreBranchInventoryManager.h"
#import "PPStoreBranchManager.h"
#import "ArabicNormalizer.h"
#import "GM.h"

#import "PetAccessory.h"

// AppConfig.m
#ifdef DEBUG
BOOL const isPPDebugMode = YES;
#else
BOOL const isPPDebugMode = NO;
#endif

static NSString *PPAccessoryTrimmedString(id value)
{
    if ([value isKindOfClass:[NSNull class]] || value == nil) {
        return @"";
    }

    NSString *string = nil;
    if ([value isKindOfClass:[NSString class]]) {
        string = (NSString *)value;
    } else if ([value isKindOfClass:[NSNumber class]]) {
        string = [(NSNumber *)value stringValue];
    }

    return [string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
}

static NSString *PPAccessoryStringValueForKeys(NSDictionary *dict, NSArray<NSString *> *keys)
{
    for (NSString *key in keys) {
        NSString *value = PPAccessoryTrimmedString(dict[key]);
        if (value.length > 0) {
            return value;
        }
    }
    return @"";
}

static NSNumber *PPAccessoryNumberValueForKeys(NSDictionary *dict, NSArray<NSString *> *keys)
{
    static NSNumberFormatter *formatter;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        formatter = [[NSNumberFormatter alloc] init];
        formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        formatter.numberStyle = NSNumberFormatterDecimalStyle;
    });

    for (NSString *key in keys) {
        id value = dict[key];
        if ([value isKindOfClass:[NSNumber class]]) {
            return value;
        }
        NSString *string = PPAccessoryTrimmedString(value);
        if (string.length > 0) {
            NSNumber *number = [formatter numberFromString:string];
            if (number) {
                return number;
            }
        }
    }
    return nil;
}







static BOOL PPAccessorySafeBool(id value)
{
    return value != nil && ![value isKindOfClass:[NSNull class]] &&
        [value respondsToSelector:@selector(boolValue)] && [value boolValue];
}

static NSInteger PPAccessorySafeInteger(id value)
{
    if (value == nil || [value isKindOfClass:[NSNull class]] ||
        ![value respondsToSelector:@selector(integerValue)]) {
        return 0;
    }
    return [value integerValue];
}

static NSNumber *PPAccessorySafeNumber(id value)
{
    if ([value isKindOfClass:[NSNumber class]]) {
        double numeric = [(NSNumber *)value doubleValue];
        return isfinite(numeric) ? (NSNumber *)value : nil;
    }
    if (value != nil && ![value isKindOfClass:[NSNull class]] &&
        [value respondsToSelector:@selector(doubleValue)]) {
        double numeric = [value doubleValue];
        return isfinite(numeric) ? @(numeric) : nil;
    }
    return nil;
}

static NSString *PPAccessorySafeString(id value)
{
    if ([value isKindOfClass:[NSString class]]) {
        return (NSString *)value;
    }
    if ([value isKindOfClass:[NSNumber class]]) {
        return [(NSNumber *)value stringValue];
    }
    return @"";
}

static BOOL PPAccessoryContainsArabicScript(NSString *text)
{
    if (![text isKindOfClass:NSString.class] || text.length == 0) return NO;
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar ch = [text characterAtIndex:i];
        if ((ch >= 0x0600 && ch <= 0x06FF) ||
            (ch >= 0x0750 && ch <= 0x077F) ||
            (ch >= 0x08A0 && ch <= 0x08FF) ||
            (ch >= 0xFB50 && ch <= 0xFDFF) ||
            (ch >= 0xFE70 && ch <= 0xFEFF)) {
            return YES;
        }
    }
    return NO;
}

static BOOL PPAccessoryContainsLatinLetters(NSString *text)
{
    if (![text isKindOfClass:NSString.class] || text.length == 0) return NO;
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar ch = [text characterAtIndex:i];
        if ((ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z')) {
            return YES;
        }
    }
    return NO;
}

static void PPAccessorySplitBilingualPair(NSString *explicitAr,
                                          NSString *explicitEn,
                                          NSString *genericPrimary,
                                          NSString * __autoreleasing *outAr,
                                          NSString * __autoreleasing *outEn)
{
    NSString *ar = PPAccessoryTrimmedString(explicitAr);
    NSString *en = PPAccessoryTrimmedString(explicitEn);
    NSString *primary = PPAccessoryTrimmedString(genericPrimary);

    if (ar.length == 0 && primary.length > 0) {
        if (PPAccessoryContainsArabicScript(primary) || !PPAccessoryContainsLatinLetters(primary)) {
            ar = primary;
        }
    }
    if (en.length == 0 && primary.length > 0 && !PPAccessoryContainsArabicScript(primary)) {
        en = primary;
    }
    if (ar.length > 0 && !PPAccessoryContainsArabicScript(ar) && PPAccessoryContainsLatinLetters(ar) && en.length > 0 && [ar isEqualToString:en]) {
        ar = @"";
    }
    if (en.length > 0 && PPAccessoryContainsArabicScript(en)) {
        if (ar.length == 0) ar = en;
        en = @"";
    }

    if (outAr) *outAr = ar ?: @"";
    if (outEn) *outEn = en ?: @"";
}

static NSDictionary *PPAccessorySanitizedSelectedOptions(id value)
{
    if (![value isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    NSMutableDictionary *sanitized = [NSMutableDictionary dictionary];
    NSDictionary *source = (NSDictionary *)value;
    for (id key in source) {
        if (![key isKindOfClass:[NSString class]]) {
            continue;
        }
        id entry = source[key];
        if ([entry isKindOfClass:[NSString class]]) {
            sanitized[key] = entry;
        } else if ([entry isKindOfClass:[NSNumber class]]) {
            sanitized[key] = [(NSNumber *)entry stringValue];
        }
    }
    return sanitized.count > 0 ? [sanitized copy] : nil;
}

static NSArray<NSNumber *> *PPAccessoryIntegerArray(id value) {
    if (![value isKindOfClass:NSArray.class]) return @[];
    NSMutableArray<NSNumber *> *numbers = [NSMutableArray array];
    for (id item in (NSArray *)value) {
        if ([item respondsToSelector:@selector(integerValue)]) {
            NSInteger val = [item integerValue];
            if (val > 0) {
                [numbers addObject:@(val)];
            }
        }
    }
    return [numbers copy];
}

// MARK: - Private interface for searchTitle storage

@interface PetAccessory ()
@property (nonatomic, copy) NSString *searchTitle;
@end


@implementation PetAccessory {
    NSString *_explicitName;
    NSString *_explicitDesc;
    NSString *_explicitColorName;
}

@dynamic name, desc, colorName;

- (NSString *)name {
    if (_explicitName != nil) return _explicitName;
    return Language.isRTL ? (_nameAr ?: @"") : (_nameEn ?: @"");
}

- (void)setName:(NSString *)name {
    _explicitName = [name copy];
}

- (NSString *)desc {
    if (_explicitDesc != nil) return _explicitDesc;
    return Language.isRTL ? (_descAr ?: @"") : (_descEn ?: @"");
}

- (void)setDesc:(NSString *)desc {
    _explicitDesc = [desc copy];
}

- (NSString *)colorName {
    if (_explicitColorName != nil) return _explicitColorName;
    NSString *resolved = Language.isRTL ? _colorNameAr : _colorNameEn;
    return resolved.length > 0 ? resolved : nil;
}

- (void)setColorName:(NSString *)colorName {
    _explicitColorName = [colorName copy];
}

- (NSDictionary *)toFirestoreDictionary {
    NSMutableDictionary *dict = [NSMutableDictionary dictionary];
    
    // Basic info
    NSString *persistedArName = _explicitName ?: (_nameAr.length > 0 ? _nameAr : _nameEn);
    if (persistedArName.length > 0)
    {
        dict[@"name"] = persistedArName;
    }
    if (_nameEn.length > 0) {
        dict[@"nameEn"] = _nameEn;
    }
    dict[@"searchTitle"] = [ArabicNormalizer normalize:persistedArName ?: @""];
    NSString *persistedArDesc = _explicitDesc ?: (_descAr.length > 0 ? _descAr : _descEn);
    if (persistedArDesc) dict[@"desc"] = persistedArDesc;
    if (_descEn.length > 0) dict[@"descEn"] = _descEn;
    if (self.price) dict[@"price"] = self.price;
    
    // Discount fields
    if (self.discountPercent) dict[@"discountPercent"] = self.discountPercent;
    if (self.discountAmount) dict[@"discountAmount"] = self.discountAmount;
    if (self.weightText.length > 0) {
        dict[@"weightText"] = self.weightText;
        dict[@"weight"] = self.weightText; // Keep sync with console field name
    }
    if (self.weight) dict[@"weight"] = self.weight;
    if (self.weightUnit.length > 0) dict[@"weightUnit"] = self.weightUnit;
    if (self.size.length > 0) dict[@"size"] = self.size;
    
    // Images
    if (self.imageURLsArray) dict[@"imageURLsArray"] = self.imageURLsArray;
    if (self.imageMeta) dict[@"imageMeta"] = self.imageMeta;
    if (self.blurHash) dict[@"blurHash"] = self.blurHash;

    // Categories
    dict[@"petMainCategoryID"] = @(self.petMainCategoryID);
    dict[@"petSubCategoryID"] = @(self.petSubCategoryID);
    if (self.petMainCategoryIDs.count > 0) {
        dict[@"petMainCategoryIDs"] = self.petMainCategoryIDs;
    } else if (self.petMainCategoryID > 0) {
        dict[@"petMainCategoryIDs"] = @[@(self.petMainCategoryID)];
    }
    if (self.petSubCategoryIDs.count > 0) {
        dict[@"petSubCategoryIDs"] = self.petSubCategoryIDs;
    } else if (self.petSubCategoryID > 0) {
        dict[@"petSubCategoryIDs"] = @[@(self.petSubCategoryID)];
    }
    dict[@"isAllCategories"] = @(self.isAllCategories);
    dict[@"isAllSubCategories"] = @(self.isAllSubCategories);
    if (self.AccessoryCategoryID) dict[@"AccessoryCategoryID"] = self.AccessoryCategoryID;
    dict[@"cityID"] = @(self.cityID);
    
    // Dates and ownership
    if (self.createdAt) {
        dict[@"createdAt"] = [FIRTimestamp timestampWithDate:self.createdAt];
    }
    if (self.ownerID) dict[@"ownerID"] = self.ownerID;
    
    // Enums
    dict[@"accessKindType"] = @(self.accessKindType);
    dict[@"condition"] = @(self.condition);
    
    // Stock and status
    dict[@"quantity"] = @(self.quantity);
    dict[@"isNew"] = @(self.isNew);
    dict[@"hasOffer"] = @(self.hasOffer);
    dict[@"showInAppMarket"] = @(self.showInAppMarket);
    dict[@"isBlocked"] = @(self.isBlocked);
    dict[@"isDeleted"] = @(self.isDeleted);
    dict[@"isDisabled"] = @(self.isDisabled);
    
    // Calculate and include final price
    NSNumber *finalPrice = [self calculateFinalPrice];
    if (finalPrice) dict[@"finalPrice"] = finalPrice;
    
    // Expiry date
    if (self.expiryDate) {
        dict[@"expiryDate"] = [FIRTimestamp timestampWithDate:self.expiryDate];
    }

    // Add timestamps for Firestore
    dict[@"updatedAt"] = [FIRTimestamp timestampWithDate:[NSDate date]];
    
    return [dict copy];
}

- (NSNumber *)calculateFinalPrice {
    // The consumer catalogue is the price authority; never apply its discounts
    // a second time to a branch inventory selling price.
    NSNumber *effectiveBasePrice = PPAccessorySafeNumber(self.price);
    if (!effectiveBasePrice) return nil;
    
    double basePrice = [effectiveBasePrice doubleValue];
    double finalPrice = basePrice;
    
    // Apply percentage discount first
    NSNumber *discountPercent = PPAccessorySafeNumber(self.discountPercent);
    if (discountPercent && [discountPercent doubleValue] > 0) {
        double discount = (basePrice * [discountPercent doubleValue]) / 100.0;
        finalPrice = basePrice - discount;
    }
    
    // Apply absolute discount
    NSNumber *discountAmount = PPAccessorySafeNumber(self.discountAmount);
    if (discountAmount && [discountAmount doubleValue] > 0) {
        finalPrice = finalPrice - [discountAmount doubleValue];
    }
    
    // Ensure price doesn't go negative
    if (finalPrice < 0) finalPrice = 0;
    
    return @(finalPrice);
}

- (BOOL)pp_isBranchProjectionUnavailableForCurrentBranch {
    if (self.storeBranchId.length == 0) return NO;

    NSString *currentBranchID = [PPStoreBranchManager sharedManager].currentBranchId ?: @"";
    if (currentBranchID.length == 0 || ![self.storeBranchId isEqualToString:currentBranchID]) return YES;

    PPStoreBranchInventoryManager *inventoryManager = [PPStoreBranchInventoryManager sharedManager];
    return !inventoryManager.isListening ||
        !inventoryManager.isServerConfirmed ||
        ![inventoryManager.activeBranchId isEqualToString:currentBranchID];
}

- (NSInteger)quantity {
    if ([self pp_isBranchProjectionUnavailableForCurrentBranch]) return 0;
    PPStoreBranchInventoryManager *inventoryManager = [PPStoreBranchInventoryManager sharedManager];
    PPStoreBranchInventoryRecord *record = [inventoryManager inventoryRecordForProductId:self.accessoryID];
    if (record) return MAX(0, record.availableQuantity);
    return self.storeBranchId.length > 0 ? 0 : _quantity;
}

- (BOOL)isOutOfStock {
    // Branch-managed stock is usable only after a server-confirmed snapshot for
    // the currently selected branch. Never fall back to stale cached quantities.
    if ([self pp_isBranchProjectionUnavailableForCurrentBranch]) return YES;

    PPStoreBranchInventoryManager *inventoryManager = [PPStoreBranchInventoryManager sharedManager];
    PPStoreBranchInventoryRecord *record = [inventoryManager inventoryRecordForProductId:self.accessoryID];
    if (record) return record.noStock || record.availableQuantity <= 0;
    if (self.storeBranchId.length > 0) return YES;
    return self.serverMarkedNoStock || _quantity <= 0;
}

- (BOOL)isPurchasable {
    return !self.isOutOfStock
        && !self.isBlocked
        && !self.isDeleted
        && !self.isDisabled
        && !self.variantIsArchived;
}

- (NSString *)stockStatusText {
    if (self.isOutOfStock) {
        return kLang(@"Out of stock");
    } else if (self.quantity <= 5) {
        return [NSString stringWithFormat:@"%@ %ld %@",
                kLang(@"Only"),
                (long)self.quantity,
                kLang(@"leftInStock")];
    } else {
        return kLang(@"inStock");
    }
}

- (BOOL)matchesMainCategoryID:(NSInteger)categoryID {
    if (categoryID <= 0) return YES;
    if (self.isAllCategories) return YES;
    if (self.petMainCategoryID == categoryID) return YES;
    for (NSNumber *num in self.petMainCategoryIDs) {
        if (num.integerValue == categoryID) return YES;
    }
    return NO;
}

- (BOOL)matchesSubCategoryID:(NSInteger)subCategoryID {
    if (subCategoryID <= 0) return YES;
    if (self.isAllSubCategories) return YES;
    if (self.petSubCategoryID == subCategoryID) return YES;
    for (NSNumber *num in self.petSubCategoryIDs) {
        if (num.integerValue == subCategoryID) return YES;
    }
    return NO;
}

- (NSArray<PetImageItem *> *)imageItems {
    NSMutableArray<PetImageItem *> *items = [NSMutableArray array];

    // imageMeta is the ordered mixed-media source of truth. imageURLsArray is
    // only the legacy image projection and must never be used as the loop bound
    // for videos, or an image→video record silently loses its final item.
    if (self.imageMeta.count > 0) {
        NSInteger imageIndex = 0;
        for (NSDictionary *rawMeta in self.imageMeta) {
            NSDictionary *meta = [rawMeta isKindOfClass:NSDictionary.class] ? rawMeta : nil;
            if (!meta) continue;
            NSString *mediaType = [[PPAccessoryTrimmedString(meta[@"media_type"] ?: meta[@"mediaType"]) lowercaseString] copy];
            BOOL isVideo = [mediaType isEqualToString:@"video"];
            NSMutableDictionary *normalizedMeta = [meta mutableCopy];
            NSString *url = PPAccessoryTrimmedString(meta[@"url"]);
            if (url.length == 0 && isVideo) url = PPAccessoryTrimmedString(meta[@"video_url"]);
            if (url.length == 0 && !isVideo && imageIndex < self.imageURLsArray.count) {
                url = PPAccessoryTrimmedString(self.imageURLsArray[imageIndex]);
            }
            if (!isVideo) imageIndex += 1;
            if (url.length == 0) continue;
            normalizedMeta[@"url"] = url;
            normalizedMeta[@"media_type"] = isVideo ? @"video" : @"image";
            if (isVideo && !normalizedMeta[@"video_url"]) normalizedMeta[@"video_url"] = url;
            PetImageItem *mediaItem = [PetImageItem itemWithMediaMetadata:normalizedMeta];
            if (mediaItem) [items addObject:mediaItem];
        }
    }

    NSMutableSet<NSString *> *mediaURLs = [NSMutableSet set];
    for (NSDictionary *meta in self.imageMeta) {
        for (NSString *key in @[@"url", @"video_url", @"thumbnail_url"]) {
            NSString *value = PPAccessoryTrimmedString(meta[key]);
            if (value.length > 0) [mediaURLs addObject:value];
        }
    }
    NSMutableSet<NSString *> *representedImageURLs = [NSMutableSet set];
    for (PetImageItem *item in items) {
        if (!item.isVideoMedia && item.url.length > 0) [representedImageURLs addObject:item.url];
    }
    for (NSString *rawURL in self.imageURLsArray) {
        NSString *url = PPAccessoryTrimmedString(rawURL);
        if (url.length == 0 || [mediaURLs containsObject:url] || [representedImageURLs containsObject:url]) continue;
        PetImageItem *item = [[PetImageItem alloc] initWithURL:url width:0 height:0 blurHash:nil];
        [items addObject:item];
        [representedImageURLs addObject:url];
    }
    return [items copy];
}


/*
 
 
 #pragma mark - 🎯 Weighted Random Discount Generator (Realistic Testing)

 - (void)applyRandomTestDiscount {
     // 0–99 random number for probability weighting
     int roll = arc4random_uniform(100);
     
     // Default (no discount)
     self.discountPercent = nil;
     self.discountAmount = nil;
     
     if (roll < 60) {
         // 60% chance — no discount
         //self.hasOffer = NO;
         return;
     }
     
     // Randomly decide between percentage or fixed
     BOOL usePercent = arc4random_uniform(2) == 0;
     
     if (usePercent) {
         if (roll < 85) {
             // 25% chance total — small 10% discount
             self.discountPercent = @(10);
         } else {
             // 15% chance — big 50% discount
             self.discountPercent = @(50);
         }
     } else {
         if (roll < 85) {
             // 25% chance total — small absolute discount
             NSArray *smallAmounts = @[@10, @20];
             self.discountAmount = smallAmounts[arc4random_uniform((uint32_t)smallAmounts.count)];
         } else {
             // 15% chance — large absolute discount
             NSArray *bigAmounts = @[@70, @100];
             self.discountAmount = bigAmounts[arc4random_uniform((uint32_t)bigAmounts.count)];
         }
     }
     
     // Mark as having offer
     //self.hasOffer = YES;
 }

 */

- (NSNumber *)finalPrice {
    return [self calculateFinalPrice];
}

- (BOOL)isLivePet {
    return self.accessKindType == AccessTypeLivePet;
}

- (BOOL)isFood {
    return self.accessKindType == AccessTypeFood;
}

- (BOOL)isPetMedicine {
    return self.accessKindType == AccessTypePetMedicine;
}

- (instancetype)initWithDictionary:(NSDictionary *)dict documentID:(NSString *)docID {
    
    if (self = [super init]) {
        if (![dict isKindOfClass:[NSDictionary class]]) {
            dict = @{};
        }
        _accessoryID = PPAccessorySafeString(docID);
        NSString *parsedNameAr = @"";
        NSString *parsedNameEn = @"";
        PPAccessorySplitBilingualPair(
            PPAccessoryStringValueForKeys(dict, @[@"nameAr", @"name_ar", @"titleAr", @"title_ar"]),
            PPAccessoryStringValueForKeys(dict, @[@"nameEn", @"name_en", @"titleEn", @"title_en"]),
            PPAccessoryStringValueForKeys(dict, @[@"name", @"title"]),
            &parsedNameAr,
            &parsedNameEn
        );
        _nameAr = parsedNameAr;
        _nameEn = parsedNameEn;

        NSString *parsedDescAr = @"";
        NSString *parsedDescEn = @"";
        PPAccessorySplitBilingualPair(
            PPAccessoryStringValueForKeys(dict, @[@"descAr", @"desc_ar", @"descriptionAr", @"description_ar"]),
            PPAccessoryStringValueForKeys(dict, @[@"descEn", @"desc_en", @"descriptionEn", @"description_en"]),
            PPAccessoryStringValueForKeys(dict, @[@"desc", @"description"]),
            &parsedDescAr,
            &parsedDescEn
        );
        _descAr = parsedDescAr;
        _descEn = parsedDescEn;
        _price = PPAccessorySafeNumber(dict[@"price"]) ?: @(0);
        NSNumber *finalPriceValue = PPAccessorySafeNumber(dict[@"finalPrice"]);
        if (finalPriceValue != nil &&
            [_price doubleValue] <= 0.0 &&
            [finalPriceValue doubleValue] > 0.0) {
            _price = @([finalPriceValue doubleValue]);
        }
        _discountPercent = PPAccessorySafeNumber(dict[@"discountPercent"]);
        _discountAmount = PPAccessorySafeNumber(dict[@"discountAmount"]);
        _weightText = PPAccessoryStringValueForKeys(dict, (@[
            @"weight",
            @"weightText",
            @"weightLabel",
            @"packageWeightText",
            @"netWeightText",
            @"itemWeightText"
        ]));
        _weight = PPAccessoryNumberValueForKeys(dict, (@[
            @"weight",
            @"packageWeight",
            @"netWeight",
            @"itemWeight",
            @"unitWeight"
        ]));
        _weightUnit = PPAccessoryStringValueForKeys(dict, (@[
            @"weightUnit",
            @"unit",
            @"packageUnit",
            @"measurementUnit",
            @"weight_unit"
        ]));
        _size = PPAccessoryStringValueForKeys(dict, (@[
            @"size",
            @"itemSize",
            @"accessorySize"
        ]));
        _imageURLsArray = [dict[@"imageURLsArray"] isKindOfClass:[NSArray class]] ? dict[@"imageURLsArray"] : @[];
        _imageMeta = [dict[@"imageMeta"] isKindOfClass:[NSArray class]] ? dict[@"imageMeta"] : nil;
        _petMainCategoryID = PPAccessorySafeInteger(dict[@"petMainCategoryID"]);
        _petSubCategoryID = PPAccessorySafeInteger(dict[@"petSubCategoryID"]);
        _petMainCategoryIDs = PPAccessoryIntegerArray(dict[@"petMainCategoryIDs"]);
        _petSubCategoryIDs = PPAccessoryIntegerArray(dict[@"petSubCategoryIDs"]);
        _isAllCategories = PPAccessorySafeBool(dict[@"isAllCategories"]);
        _isAllSubCategories = PPAccessorySafeBool(dict[@"isAllSubCategories"]);

        if (_petMainCategoryIDs.count == 0 && _petMainCategoryID > 0) {
            _petMainCategoryIDs = @[@(_petMainCategoryID)];
        } else if (_petMainCategoryID <= 0 && _petMainCategoryIDs.count > 0) {
            _petMainCategoryID = [_petMainCategoryIDs.firstObject integerValue];
        }
        if (_petSubCategoryIDs.count == 0 && _petSubCategoryID > 0) {
            _petSubCategoryIDs = @[@(_petSubCategoryID)];
        } else if (_petSubCategoryID <= 0 && _petSubCategoryIDs.count > 0) {
            _petSubCategoryID = [_petSubCategoryIDs.firstObject integerValue];
        }
        NSString *catVal = PPAccessoryStringValueForKeys(dict, (@[@"AccessoryCategoryID", @"accessoryCategoryID", @"categoryID", @"categoryId"]));
        _AccessoryCategoryID = catVal.length > 0 ? catVal : nil;
        _cityID = PPAccessorySafeInteger(dict[@"cityID"]);
        id createdVal = dict[@"createdAt"];
        if ([createdVal isKindOfClass:[FIRTimestamp class]]) {
            _createdAt = [(FIRTimestamp *)createdVal dateValue];
        } else if ([createdVal isKindOfClass:[NSDate class]]) {
            _createdAt = (NSDate *)createdVal;
        } else {
            _createdAt = [NSDate date];
        }

        // Expiry date — nil if missing/null (not all items expire)
        id expiryVal = dict[@"expiryDate"];
        if (expiryVal && ![expiryVal isKindOfClass:[NSNull class]]) {
            if ([expiryVal isKindOfClass:[NSDate class]]) {
                _expiryDate = (NSDate *)expiryVal;
            } else if ([expiryVal isKindOfClass:[FIRTimestamp class]]) {
                _expiryDate = [(FIRTimestamp *)expiryVal dateValue];
            }
        }

        _ownerID = PPAccessoryStringValueForKeys(dict, (@[
            @"ownerID", @"ownerId", @"userID", @"userId", @"sellerID", @"sellerId",
            @"providerID", @"providerId", @"user_id", @"owner_id"
        ]));
        NSString *projectedBranchID = PPAccessoryStringValueForKeys(dict, @[@"storeBranchId"]);
        _storeBranchId = projectedBranchID.length > 0 ? projectedBranchID : nil;
        _ownerType = [dict[@"ownerType"] isKindOfClass:NSString.class] ? dict[@"ownerType"] : nil;
        _source = [dict[@"source"] isKindOfClass:NSString.class] ? dict[@"source"] : nil;
        _blurHash = PPAccessorySafeString(dict[@"blurHash"]);
        _accessKindType = ({
            NSInteger rawKind = PPAccessorySafeInteger(dict[@"accessKindType"]);
            AccessKindType parsed;
            switch (rawKind) {
                case AccessTypeFood:     parsed = AccessTypeFood;     break;
                case AccessTypeLivePet:  parsed = AccessTypeLivePet;  break;
                case AccessTypePetMedicine: parsed = AccessTypePetMedicine; break;
                default:                 parsed = AccessTypeAccessory; break;
            }
            // Backward compat: old docs with product_type == "live" but no accessKindType 3
            if (parsed == AccessTypeAccessory) {
                NSString *productType = dict[@"product_type"];
                if ([productType isKindOfClass:[NSString class]] &&
                    [productType caseInsensitiveCompare:@"live"] == NSOrderedSame) {
                    parsed = AccessTypeLivePet;
                }
            }
            parsed;
        });
        _condition = PPAccessorySafeInteger(dict[@"condition"]);
        _isNew = PPAccessorySafeBool(dict[@"isNew"]);
        
        // Ensure consistency between isNew and condition
        if (_condition == AccessConditionsUsed || !_isNew) {
            _condition = AccessConditionsUsed;
            _isNew = NO;
        } else {
            _condition = AccessConditionsNew;
            _isNew = YES;
        }
        
        _hasOffer = PPAccessorySafeBool(dict[@"hasOffer"]);
        BOOL hasVisibility = dict[@"showInAppMarket"] != nil;
        _showInAppMarket = hasVisibility ? PPAccessorySafeBool(dict[@"showInAppMarket"]) :
            (_accessKindType == AccessTypePetMedicine && PPAccessorySafeBool(dict[@"isPublished"]));
        BOOL familyOption = PPAccessorySafeBool(dict[@"isVariant"]) && [dict[@"isDefaultVariant"] isEqual:@NO] &&
            PPAccessorySafeString(dict[@"productFamilyId"]).length > 0;
        _isBlocked = PPAccessorySafeBool(dict[@"isBlocked"]) || PPAccessorySafeBool(dict[@"blocked"]);
        _isDeleted = PPAccessorySafeBool(dict[@"isDeleted"]) || PPAccessorySafeBool(dict[@"deleted"]);
        _isDisabled = PPAccessorySafeBool(dict[@"isDisabled"]) || PPAccessorySafeBool(dict[@"isArchived"]) ||
            PPAccessorySafeBool(dict[@"archived"]) || [dict[@"active"] isEqual:@NO] ||
            [dict[@"isActive"] isEqual:@NO] || [dict[@"isAvailable"] isEqual:@NO] ||
            (hasVisibility && !_showInAppMarket && !familyOption) ||
            [@[@"disabled", @"archived", @"inactive", @"deleted", @"blocked"]
                containsObject:PPAccessorySafeString(dict[@"status"]).lowercaseString];

        // Colour-variant grouping. Absence means standalone, so an empty string is
        // normalized back to nil rather than kept — callers branch on nil.
        NSString *resolvedFamilyID = PPAccessoryStringValueForKeys(dict, @[@"productFamilyId"]);
        _productFamilyId = resolvedFamilyID.length > 0 ? resolvedFamilyID : nil;

        _selectedOptions = PPAccessorySanitizedSelectedOptions(dict[@"selectedOptions"]);
        NSString *combKey = PPAccessoryStringValueForKeys(dict, @[@"variantCombinationKey"]);
        _variantCombinationKey = combKey.length > 0 ? combKey : nil;
        NSString *unitId = PPAccessoryStringValueForKeys(dict, @[@"sellableUnitId"]);
        _sellableUnitId = unitId.length > 0 ? unitId : nil;
        _isVariant = PPAccessorySafeBool(dict[@"isVariant"]);
        _isDefaultVariant = PPAccessorySafeBool(dict[@"isDefaultVariant"]);
        _variantIsArchived = PPAccessorySafeBool(dict[@"variantIsArchived"]);
        _variantSortOrder = PPAccessorySafeInteger(dict[@"variantSortOrder"]);

        // Line-identity projections. `variantId` falls back to `sellableUnitId`
        // because the server treats them as the same identity on an order line.
        NSString *variantIdentity = PPAccessoryStringValueForKeys(dict, @[@"variantId", @"sellableUnitId"]);
        _variantId = variantIdentity.length > 0 ? variantIdentity : nil;
        NSString *colorIdentity = PPAccessoryStringValueForKeys(dict, @[@"variantColorId", @"colorID", @"colorId"]);
        _colorID = colorIdentity.length > 0 ? colorIdentity : nil;
        NSString *parsedColorAr = @"";
        NSString *parsedColorEn = @"";
        PPAccessorySplitBilingualPair(
            PPAccessoryStringValueForKeys(dict, @[@"variantColorNameAr", @"colorNameAr"]),
            PPAccessoryStringValueForKeys(dict, @[@"variantColorNameEn", @"colorNameEn"]),
            PPAccessoryStringValueForKeys(dict, @[@"variantColorName", @"colorName"]),
            &parsedColorAr,
            &parsedColorEn
        );
        _colorNameAr = parsedColorAr.length > 0 ? parsedColorAr : nil;
        _colorNameEn = parsedColorEn.length > 0 ? parsedColorEn : nil;
        NSString *skuValue = PPAccessoryStringValueForKeys(dict, @[@"sku"]);
        _sku = skuValue.length > 0 ? skuValue : nil;
        NSString *barcodeValue = PPAccessoryStringValueForKeys(dict, @[@"barcode"]);
        _barcode = barcodeValue.length > 0 ? barcodeValue : nil;

        NSNumber *minPriceValue = PPAccessorySafeNumber(dict[@"minPrice"]);
        if (minPriceValue) {
            _minPrice = minPriceValue;
        }
        NSNumber *maxPriceValue = PPAccessorySafeNumber(dict[@"maxPrice"]);
        if (maxPriceValue) {
            _maxPrice = maxPriceValue;
        }
        _hasVariablePrice = PPAccessorySafeBool(dict[@"hasVariablePrice"]);
        _totalAvailableStock = PPAccessorySafeInteger(dict[@"totalAvailableStock"]);
        _hasInStockVariants = PPAccessorySafeBool(dict[@"hasInStockVariants"]);
        if ([dict[@"availableColors"] isKindOfClass:NSArray.class]) {
            _availableColors = [dict[@"availableColors"] copy];
        }
        if ([dict[@"availableSizes"] isKindOfClass:NSArray.class]) {
            _availableSizes = [dict[@"availableSizes"] copy];
        }
        if ([dict[@"searchTokens"] isKindOfClass:NSArray.class]) {
            _searchTokens = [dict[@"searchTokens"] copy];
        }
        if ([dict[@"colorCount"] respondsToSelector:@selector(integerValue)]) {
            _colorCount = PPAccessorySafeInteger(dict[@"colorCount"]);
        }
        if ([dict[@"variantCount"] respondsToSelector:@selector(integerValue)]) {
            _variantCount = PPAccessorySafeInteger(dict[@"variantCount"]);
        }

        _quantity = PPAccessorySafeInteger(dict[@"quantity"]);
        // F-22: the server's own verdict. A document that predates the flag has no
        // key at all, so absence must fall back to the quantity rather than to
        // `false` — defaulting a missing flag to "in stock" is the fail-open
        // behaviour this fix removes.
        id noStockValue = dict[@"noStock"];
        if (noStockValue != nil && ![noStockValue isKindOfClass:[NSNull class]] &&
            [noStockValue respondsToSelector:@selector(boolValue)]) {
            _serverMarkedNoStock = [noStockValue boolValue];
        } else {
            _serverMarkedNoStock = (_quantity <= 0);
        }
        _searchTitle = [dict[@"searchTitle"] isKindOfClass:[NSString class]] ? dict[@"searchTitle"] : nil;
        if(isPPDebugMode)
        {
            //[self applyRandomTestDiscount];
            //_desc = kLang(@"tempDesc");
            //_quantity = arc4random_uniform(15); // random quantity for testing
        }
        
        
    }
    return self;
}

// PetAccessory.m
+ (instancetype)deepCopyFrom:(PetAccessory *)source {
    PetAccessory *copy = [[PetAccessory alloc] init];
    copy.accessoryID = [source.accessoryID copy];
    copy->_explicitName = [source->_explicitName copy];
    copy.nameAr = [source.nameAr copy];
    copy.nameEn = [source.nameEn copy];
    copy.price = [source.price copy];
    copy.discountPercent = [source.discountPercent copy];
    copy.discountAmount = [source.discountAmount copy];
    copy.weightText = [source.weightText copy];
    copy.weight = [source.weight copy];
    copy.weightUnit = [source.weightUnit copy];
    copy.size = [source.size copy];
    copy->_explicitDesc = [source->_explicitDesc copy];
    copy.descAr = [source.descAr copy];
    copy.descEn = [source.descEn copy];
    copy.blurHash = [source.blurHash copy];
    copy.petMainCategoryID = source.petMainCategoryID;
    copy.petSubCategoryID = source.petSubCategoryID;
    copy.petMainCategoryIDs = [source.petMainCategoryIDs copy];
    copy.petSubCategoryIDs = [source.petSubCategoryIDs copy];
    copy.isAllCategories = source.isAllCategories;
    copy.isAllSubCategories = source.isAllSubCategories;
    copy.AccessoryCategoryID = [source.AccessoryCategoryID copy];
    copy.cityID = source.cityID;
    copy.condition = source.condition;
    copy.accessKindType = source.accessKindType;
    copy.imageURLsArray = [source.imageURLsArray copy];
    copy.imageMeta = [source.imageMeta copy];
    copy.ownerID = [source.ownerID copy];
    copy.storeBranchId = [source.storeBranchId copy];
    copy.createdAt = [source.createdAt copy];
    copy.expiryDate = [source.expiryDate copy];
    copy.quantity = source.quantity;
    copy.serverMarkedNoStock = source.serverMarkedNoStock;
    copy.isNew = source.isNew;
    copy.hasOffer = source.hasOffer;
    copy.showInAppMarket = source.showInAppMarket;
    copy.isBlocked = source.isBlocked;
    copy.isDeleted = source.isDeleted;
    copy.isDisabled = source.isDisabled;
    copy.productFamilyId = [source.productFamilyId copy];
    copy.selectedOptions = [source.selectedOptions copy];
    copy.variantCombinationKey = [source.variantCombinationKey copy];
    copy.sellableUnitId = [source.sellableUnitId copy];
    copy.isVariant = source.isVariant;
    copy.isDefaultVariant = source.isDefaultVariant;
    copy.variantIsArchived = source.variantIsArchived;
    copy.variantSortOrder = source.variantSortOrder;
    copy.variantId = [source.variantId copy];
    copy.colorID = [source.colorID copy];
    copy->_explicitColorName = [source->_explicitColorName copy];
    copy.colorNameAr = [source.colorNameAr copy];
    copy.colorNameEn = [source.colorNameEn copy];
    copy.sku = [source.sku copy];
    copy.barcode = [source.barcode copy];
    copy.minPrice = [source.minPrice copy];
    copy.maxPrice = [source.maxPrice copy];
    copy.hasVariablePrice = source.hasVariablePrice;
    copy.totalAvailableStock = source.totalAvailableStock;
    copy.hasInStockVariants = source.hasInStockVariants;
    copy.availableColors = [source.availableColors copy];
    copy.availableSizes = [source.availableSizes copy];
    copy.searchTokens = [source.searchTokens copy];
    copy.colorCount = source.colorCount;
    copy.variantCount = source.variantCount;
    return copy;
}

- (NSInteger)distinctColorCount {
    if (self.colorCount > 0) {
        return self.colorCount;
    }
    if (self.availableColors.count == 0) {
        return 0;
    }
    // Predefined color library for canonical deduplication of bilingual color entries
    static NSDictionary<NSString *, NSString *> *canonicalColorMap = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        canonicalColorMap = @{
            @"black": @"black", @"أسود": @"black",
            @"white": @"white", @"أبيض": @"white",
            @"grey": @"grey", @"gray": @"grey", @"رمادي": @"grey",
            @"beige": @"beige", @"بيج": @"beige",
            @"brown": @"brown", @"بني": @"brown",
            @"crimson-red": @"red", @"red": @"red", @"أحمر": @"red",
            @"rose-pink": @"pink", @"pink": @"pink", @"وردي": @"pink",
            @"amber-orange": @"orange", @"orange": @"orange", @"برتقالي": @"orange",
            @"sun-yellow": @"yellow", @"yellow": @"yellow", @"أصفر": @"yellow",
            @"forest-green": @"green", @"green": @"green", @"أخضر": @"green",
            @"teal": @"teal", @"أزرق مخضر": @"teal",
            @"ocean-blue": @"blue", @"blue": @"blue", @"أزرق": @"blue",
            @"navy": @"navy", @"كحلي": @"navy",
            @"violet": @"violet", @"purple": @"violet", @"بنفسجي": @"violet"
        };
    });
    
    NSMutableSet<NSString *> *distinct = [NSMutableSet set];
    NSInteger arabicCount = 0;
    NSInteger latinCount = 0;
    for (NSString *c in self.availableColors) {
        if (![c isKindOfClass:[NSString class]]) continue;
        NSString *trimmed = [c stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString;
        if (trimmed.length == 0) continue;
        NSString *canonical = canonicalColorMap[trimmed];
        if (canonical) {
            [distinct addObject:canonical];
        } else {
            BOOL isArabic = NO;
            for (NSUInteger i = 0; i < trimmed.length; i++) {
                unichar ch = [trimmed characterAtIndex:i];
                if (ch >= 0x0600 && ch <= 0x06FF) {
                    isArabic = YES;
                    break;
                }
            }
            if (isArabic) arabicCount++;
            else latinCount++;
            [distinct addObject:trimmed];
        }
    }
    if (distinct.count > 0 && distinct.count < self.availableColors.count) {
        return distinct.count;
    }
    if (arabicCount > 0 && latinCount > 0) {
        return MAX(arabicCount, latinCount);
    }
    return self.availableColors.count;
}







#pragma mark - Sharing

+ (void)sharePetAccessory:(PetAccessory *)accessory fromViewController:(UIViewController *)vc {
    [self sharePetAccessory:accessory fromViewController:vc sourceView:nil];
}

+ (void)sharePetAccessory:(PetAccessory *)accessory
       fromViewController:(UIViewController *)vc
               sourceView:(nullable UIView *)sourceView {
    
    // Create the share message
    NSString *message = [self shareMessageForAccessory:accessory];
    
    // Prepare share items
    NSMutableArray *items = [NSMutableArray arrayWithObject:message];
    
    // Add first image if available
    NSURL *imageURL = [self firstImageURLForAccessory:accessory];
    if (imageURL) {
        [items addObject:imageURL];
    }
    
    // Create activity view controller
    UIActivityViewController *activityVC = [[UIActivityViewController alloc]
                                            initWithActivityItems:items
                                            applicationActivities:nil];
    
    // Exclude certain activities if needed
    // activityVC.excludedActivityTypes = @[UIActivityTypeAirDrop, UIActivityTypeAddToReadingList];
    
    // For iPad, configure popover
    if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad) {
        activityVC.popoverPresentationController.sourceView = sourceView ?: vc.view;
        
        if (sourceView) {
            activityVC.popoverPresentationController.sourceRect = sourceView.bounds;
        } else {
            // Default to center of view
            activityVC.popoverPresentationController.sourceRect = CGRectMake(
                vc.view.bounds.size.width / 2,
                vc.view.bounds.size.height / 2,
                1, 1
            );
        }
    }
    
    // Present the share sheet
    [PPFunc presentSheetFrom:AppMgr.topViewController sheetVC:activityVC detentStyle:PPSheetDetentStyleMediumOnly];
}

#pragma mark - Share Content Generation

+ (NSString *)shareMessageForAccessory:(PetAccessory *)accessory {
    NSMutableString *message = [NSMutableString string];
    
    // Title/Introduction
    [message appendFormat:@"%@\n\n", kLang(@"Check out this pet accessory!")];
    
    // Name
    if (accessory.name.length > 0) {
        [message appendFormat:@"%@: %@\n", kLang(@"Name"), accessory.name];
    }
    
    // Description (truncated if too long)
    if (accessory.desc.length > 0) {
        NSString *shortDesc = accessory.desc;
        if (shortDesc.length > 100) {
            shortDesc = [[shortDesc substringToIndex:100] stringByAppendingString:@"..."];
        }
        [message appendFormat:@"%@: %@\n", kLang(@"Description"), shortDesc];
    }
    
    // Category Information
    if (accessory.isAllCategories) {
        [message appendFormat:@"%@: %@\n", kLang(@"Category"), kLang(@"All Categories")];
    } else if (accessory.petMainCategoryIDs.count > 1) {
        NSMutableArray<NSString *> *names = [NSMutableArray array];
        for (NSNumber *catID in accessory.petMainCategoryIDs) {
            NSString *n = [MainKindsModel kindNameForID:catID.integerValue];
            if (n.length > 0 && ![names containsObject:n]) {
                [names addObject:n];
            }
        }
        if (names.count > 0) {
            [message appendFormat:@"%@: %@\n", kLang(@"Category"), [names componentsJoinedByString:Language.isRTL ? @"، " : @", "]];
        }
    } else if (accessory.petMainCategoryID > 0) {
        NSString *mainCategoryName = [MainKindsModel kindNameForID:accessory.petMainCategoryID];
        if (mainCategoryName) {
            [message appendFormat:@"%@: %@\n", kLang(@"Category"), mainCategoryName];
        }
    }
    
    if (accessory.isAllSubCategories) {
        [message appendFormat:@"%@: %@\n", kLang(@"Subcategory"), kLang(@"All Subcategories")];
    } else if (accessory.petSubCategoryIDs.count > 1) {
        NSMutableArray<NSString *> *subNames = [NSMutableArray array];
        NSArray *subKinds = [MKM getSubKindArray:accessory.petMainCategoryID];
        for (NSNumber *subID in accessory.petSubCategoryIDs) {
            NSString *name = [SubKindModel getSubKindName:subID.integerValue subKindsArrayLocal:subKinds];
            if (name.length > 0 && ![subNames containsObject:name]) {
                [subNames addObject:name];
            }
        }
        if (subNames.count > 0) {
            [message appendFormat:@"%@: %@\n", kLang(@"Subcategory"), [subNames componentsJoinedByString:Language.isRTL ? @"، " : @", "]];
        }
    } else if (accessory.petSubCategoryID > 0) {
        NSArray *subKinds = [MKM getSubKindArray:accessory.petMainCategoryID];
        NSString *subCategoryName = [SubKindModel getSubKindName:accessory.petSubCategoryID
                                                  subKindsArrayLocal:subKinds];
        if (subCategoryName) {
            [message appendFormat:@"%@: %@\n", kLang(@"Subcategory"), subCategoryName];
        }
    }
    
    // Price Information
    if (accessory.finalPrice) {
        NSString *priceString = [self formattedPrice:accessory.finalPrice
                                          originalPrice:accessory.price
                                        discountPercent:accessory.discountPercent];
        [message appendFormat:@"%@: %@\n", kLang(@"Price"), priceString];
    }
    
    // Condition
    NSString *conditionText = [self conditionTextForAccessory:accessory];
    if (conditionText) {
        [message appendFormat:@"%@: %@\n", kLang(@"Condition"), conditionText];
    }
    
    // Stock status
    NSString *stockText = [accessory stockStatusText];
    if (stockText) {
        [message appendFormat:@"%@: %@\n", kLang(@"Availability"), stockText];
    }
    
    // Type
    NSString *typeText = [self typeTextForAccessory:accessory];
    if (typeText) {
        [message appendFormat:@"%@: %@", kLang(@"Type"), typeText];
    }

    NSURL *shareURL = [self shareableLinkForAccessory:accessory];
    if (shareURL.absoluteString.length > 0) {
        [message appendFormat:@"\n\n%@", shareURL.absoluteString];
    }
    
    return [message copy];
}

+ (NSString *)formattedPrice:(NSNumber *)finalPrice
               originalPrice:(NSNumber *)originalPrice
             discountPercent:(NSNumber *)discountPercent {
    if (!finalPrice) return @"";
    return [self formatCurrency:finalPrice];
}

+ (NSString *)formatCurrency:(NSNumber *)amount {
    if (!amount) return @"";
    return [GM formatPrice:amount currencyCode:kLang(@"Rials")];
}

+ (NSString *)formattedPriceRangeForAccessory:(PetAccessory *)accessory {
    if (!accessory) return @"";
    if (accessory.hasVariablePrice && accessory.minPrice != nil && accessory.maxPrice != nil && accessory.minPrice.doubleValue > 0 && accessory.maxPrice.doubleValue > 0) {
        NSString *minFormatted = [self formatCurrency:accessory.minPrice];
        NSString *maxFormatted = [self formatCurrency:accessory.maxPrice];
        if (Language.isRTL) {
            return [NSString stringWithFormat:@"من %@ إلى %@", minFormatted, maxFormatted];
        } else {
            return [NSString stringWithFormat:@"%@ - %@", minFormatted, maxFormatted];
        }
    }
    NSNumber *price = [accessory calculateFinalPrice];
    return [self formatCurrency:price];
}

+ (NSString *)conditionTextForAccessory:(PetAccessory *)accessory {
    switch (accessory.condition) {
        case AccessConditionsNew:
            return kLang(@"New");
        case AccessConditionsUsed:
            return kLang(@"Used");
        case AccessConditionsNone:
        default:
            return kLang(@"Not specified");
    }
}

+ (NSString *)typeTextForAccessory:(PetAccessory *)accessory {
    switch (accessory.accessKindType) {
        case AccessTypeAccessory:
            return kLang(@"Accessory");
        case AccessTypeFood:
            return kLang(@"Food");
        case AccessTypeLivePet:
            return kLang(@"Live Pet");
        case AccessTypePetMedicine:
            return kLang(@"PetMedicine");
        default:
            return kLang(@"Unknown");
    }
}

+ (nullable NSURL *)firstImageURLForAccessory:(PetAccessory *)accessory {
    if (accessory.imageURLsArray.count > 0) {
        NSString *firstImageURL = accessory.imageURLsArray.firstObject;
        if (firstImageURL.length > 0) {
            return [NSURL URLWithString:firstImageURL];
        }
    }
    return nil;
}

#pragma mark - Instance Method for Sharing

- (void)shareFromViewController:(UIViewController *)vc {
    [PetAccessory sharePetAccessory:self fromViewController:vc];
}

- (void)shareFromViewController:(UIViewController *)vc sourceView:(nullable UIView *)sourceView {
    [PetAccessory sharePetAccessory:self fromViewController:vc sourceView:sourceView];
}

#pragma mark - Share Link Generation

+ (nullable NSURL *)shareableLinkForAccessory:(PetAccessory *)accessory {
    NSString *accessoryID = [accessory.accessoryID
        stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (accessoryID.length == 0) return nil;

    NSURLComponents *components = [NSURLComponents componentsWithString:@"https://pure-pets.net/share"];
    if (!components) return nil;

    components.queryItems = @[
        [NSURLQueryItem queryItemWithName:@"type" value:@"accessory"],
        [NSURLQueryItem queryItemWithName:@"id" value:accessoryID]
    ];
    return components.URL;
}

#pragma mark - Social Media Specific Sharing (Optional)

+ (void)shareToFacebook:(PetAccessory *)accessory fromViewController:(UIViewController *)vc {
    // Facebook-specific sharing implementation
    // You might want to use Facebook SDK or a custom implementation
    
    NSString *message = [self shareMessageForAccessory:accessory];
    
    // For Facebook, you might want to use:
    // - FBSDKShareLinkContent for link sharing
    // - FBSDKSharePhotoContent for photo sharing
    // - FBSDKShareDialog to present the share dialog
    
    NSLog(@"Facebook sharing not implemented. Message: %@", message);
}

+ (void)shareToInstagram:(PetAccessory *)accessory fromViewController:(UIViewController *)vc {
    // Instagram sharing typically requires image or video content
    // You can share via Instagram's URL scheme
    
    NSURL *imageURL = [self firstImageURLForAccessory:accessory];
    if (imageURL) {
        // Save image locally first, then share to Instagram
        [self downloadAndShareToInstagram:imageURL
                         withCaption:accessory.name
                  fromViewController:vc];
    }
}

+ (void)downloadAndShareToInstagram:(NSURL *)imageURL
                       withCaption:(NSString *)caption
                fromViewController:(UIViewController *)vc {
    
    // Implementation for downloading image and sharing to Instagram
    // This would typically involve:
    // 1. Downloading the image
    // 2. Saving to photo library or documents directory
    // 3. Using Instagram's URL scheme: instagram://library?AssetPath=...
    
    NSLog(@"Instagram sharing not fully implemented");
}

#pragma mark - Export Methods (Optional)

+ (void)exportAsPDF:(PetAccessory *)accessory fromViewController:(UIViewController *)vc {
    // Generate and share as PDF
    // This is useful for creating printable listings
    
    NSData *pdfData = [self generatePDFForAccessory:accessory];
    
    if (pdfData) {
        // Save to temporary file
        NSString *safePDFName = accessory.name.length > 0 ? accessory.name : @"accessory";
        NSString *tempPath = [NSTemporaryDirectory() stringByAppendingFormat:@"%@.pdf", safePDFName];
        [pdfData writeToFile:tempPath atomically:YES];
        
        // Share the file
        NSURL *fileURL = [NSURL fileURLWithPath:tempPath];
        UIActivityViewController *activityVC = [[UIActivityViewController alloc]
                                                initWithActivityItems:@[fileURL]
                                                applicationActivities:nil];
        if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad) {
            activityVC.popoverPresentationController.sourceView = vc.view;
            activityVC.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(vc.view.bounds),
                                                                             CGRectGetMidY(vc.view.bounds),
                                                                             0, 0);
            activityVC.popoverPresentationController.permittedArrowDirections = 0;
        }
        [vc presentViewController:activityVC animated:YES completion:nil];
    }
}

+ (NSData *)generatePDFForAccessory:(PetAccessory *)accessory {
    // Implement PDF generation using Core Graphics
    // This would create a nicely formatted PDF of the accessory details
    
    // Placeholder implementation
    return nil;
}

#pragma mark - Copy to Clipboard

+ (void)copyToClipboard:(PetAccessory *)accessory {
    NSString *message = [self shareMessageForAccessory:accessory];
    [UIPasteboard generalPasteboard].string = message;
    
    // Optional: Show feedback to user
    // [self showToast:@"Copied to clipboard!"];
}



@end
