//
//  VetManager.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 15/07/2025.
//

#import "VetManager.h"
#import "PPStoreBranchManager.h"
#import "VetModel.h"
@import Firebase;
@import FirebaseAuth;
@import FirebaseFirestore;
@import FirebaseStorage;
@import FirebaseFirestore;
static NSString *PPVetManagerSafeString(id value) {
    if ([value isKindOfClass:NSString.class]) {
        return [(NSString *)value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }
    if ([value respondsToSelector:@selector(stringValue)]) {
        return [[[value stringValue] ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] copy];
    }
    return @"";
}

static NSArray<NSString *> *PPVetManagerStringArray(id value) {
    if (![value isKindOfClass:NSArray.class]) {
        return @[];
    }
    NSMutableArray<NSString *> *items = [NSMutableArray array];
    for (id entry in (NSArray *)value) {
        NSString *safeEntry = PPVetManagerSafeString(entry);
        if (safeEntry.length > 0) {
            [items addObject:safeEntry];
        }
    }
    return items.copy;
}

static NSDate * _Nullable PPVetManagerDateFromValue(id value) {
    if ([value isKindOfClass:[NSDate class]]) {
        return value;
    }
    if ([value isKindOfClass:FIRTimestamp.class]) {
        return [(FIRTimestamp *)value dateValue];
    }
    return nil;
}

static NSInteger const PPVetMedicineAccessKindType = 4;

static BOOL PPVetManagerBoolFromValue(id value) {
    if ([value respondsToSelector:@selector(boolValue)]) {
        return [value boolValue];
    }
    if ([value isKindOfClass:NSString.class]) {
        NSString *normalized = [[(NSString *)value lowercaseString] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        return [normalized isEqualToString:@"true"] || [normalized isEqualToString:@"yes"] || [normalized isEqualToString:@"1"];
    }
    return NO;
}

static NSError *PPVetManagerMissingPetMainKindError(void) {
    return [NSError errorWithDomain:@"VetManager"
                               code:-1003
                           userInfo:@{
        NSLocalizedDescriptionKey: @"A positive pet main kind is required."
    }];
}

/// Mirrors the public eligibility contract used by the consumer Pet Care
/// surface. A profile with no legacy verification field remains listable;
/// explicitly pending, rejected, or disabled profiles never surface in a
/// public count.
static BOOL PPVetManagerVetIsPubliclyListable(VetModel *vet) {
    if (![vet isKindOfClass:VetModel.class] || vet.isDisabled) {
        return NO;
    }

    NSString *verificationStatus =
        [PPVetManagerSafeString(vet.verificationStatus) lowercaseString];
    if (verificationStatus.length == 0) {
        return YES;
    }

    static NSSet<NSString *> *approvedStatuses = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        approvedStatuses = [NSSet setWithArray:@[
            @"approved", @"active", @"verified"
        ]];
    });
    return [approvedStatuses containsObject:verificationStatus];
}

static NSString *PPVetManagerFirstImageURL(id value) {
    if ([value isKindOfClass:NSString.class]) {
        return PPVetManagerSafeString(value);
    }
    if ([value isKindOfClass:NSArray.class]) {
        for (id entry in (NSArray *)value) {
            NSString *url = PPVetManagerFirstImageURL(entry);
            if (url.length > 0) {
                return url;
            }
        }
    }
    if ([value isKindOfClass:NSDictionary.class]) {
        return PPVetManagerFirstImageURL(((NSDictionary *)value)[@"url"]);
    }
    return @"";
}

static BOOL PPVetManagerIsMedicineDocument(NSDictionary *dict) {
    NSInteger accessKindType = [dict[@"accessKindType"] respondsToSelector:@selector(integerValue)] ? [dict[@"accessKindType"] integerValue] : 0;
    NSInteger legacyType = [dict[@"type"] respondsToSelector:@selector(integerValue)] ? [dict[@"type"] integerValue] : 0;
    return accessKindType == PPVetMedicineAccessKindType || legacyType == PPVetMedicineAccessKindType;
}

static NSString *PPVetManagerOwnerIdentifierForDocument(NSDictionary *dict) {
    for (NSString *key in @[@"ownerID", @"ownerId", @"userId", @"userID", @"providerId", @"providerID"]) {
        NSString *candidate = PPVetManagerSafeString(dict[key]);
        if (candidate.length > 0) {
            return candidate;
        }
    }
    return @"";
}

static void PPVetManagerGetDocumentsServerThenCache(FIRQuery *query,
                                                    NSString *logContext,
                                                    void (^completion)(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error)) {
    [query getDocumentsWithSource:FIRFirestoreSourceServer
                       completion:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
        if (!error && snapshot) {
            if (completion) completion(snapshot, nil);
            return;
        }

        NSLog(@"[VetManager] %@ server fetch failed, trying cache: %@",
              logContext ?: @"query",
              error.localizedDescription ?: @"Unknown error");

        [query getDocumentsWithSource:FIRFirestoreSourceCache
                           completion:^(FIRQuerySnapshot * _Nullable cacheSnapshot, NSError * _Nullable cacheError) {
            if (cacheSnapshot) {
                if (completion) completion(cacheSnapshot, nil);
                return;
            }

            if (completion) completion(nil, cacheError ?: error);
        }];
    }];
}

@implementation VetMedicineModel {
    NSString *_explicitTitle;
    NSString *_explicitMedicineDescription;
}

@dynamic title, medicineDescription;

static BOOL PPVetMedicineContainsArabicScript(NSString *text) {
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

static BOOL PPVetMedicineContainsLatinLetters(NSString *text) {
    if (![text isKindOfClass:NSString.class] || text.length == 0) return NO;
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar ch = [text characterAtIndex:i];
        if ((ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z')) {
            return YES;
        }
    }
    return NO;
}

static void PPVetMedicineSplitBilingualPair(NSString *explicitAr,
                                            NSString *explicitEn,
                                            NSString *genericPrimary,
                                            NSString * __autoreleasing *outAr,
                                            NSString * __autoreleasing *outEn) {
    NSString *ar = [explicitAr ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSString *en = [explicitEn ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSString *primary = [genericPrimary ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];

    if (ar.length == 0 && primary.length > 0) {
        if (PPVetMedicineContainsArabicScript(primary) || !PPVetMedicineContainsLatinLetters(primary)) {
            ar = primary;
        }
    }
    if (en.length == 0 && primary.length > 0 && !PPVetMedicineContainsArabicScript(primary)) {
        en = primary;
    }
    if (ar.length > 0 && !PPVetMedicineContainsArabicScript(ar) && PPVetMedicineContainsLatinLetters(ar) && en.length > 0 && [ar isEqualToString:en]) {
        ar = @"";
    }
    if (en.length > 0 && PPVetMedicineContainsArabicScript(en)) {
        if (ar.length == 0) ar = en;
        en = @"";
    }

    if (outAr) *outAr = ar ?: @"";
    if (outEn) *outEn = en ?: @"";
}

- (NSString *)title {
    if (_explicitTitle != nil) return _explicitTitle;
    return Language.isRTL ? (_titleAr ?: @"") : (_titleEn ?: @"");
}

- (void)setTitle:(NSString *)title {
    _explicitTitle = [title copy];
}

- (NSString *)medicineDescription {
    if (_explicitMedicineDescription != nil) return _explicitMedicineDescription;
    return Language.isRTL ? (_medicineDescriptionAr ?: @"") : (_medicineDescriptionEn ?: @"");
}

- (void)setMedicineDescription:(NSString *)medicineDescription {
    _explicitMedicineDescription = [medicineDescription copy];
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _medicineID = @"";
        _titleAr = @"";
        _titleEn = @"";
        _medicineDescriptionAr = @"";
        _medicineDescriptionEn = @"";
        _imageUrl = @"";
        _blurHash = @"";
        _vetId = @"";
        _userId = @"";
        _animalTypes = @[];
        _category = @"";
        _accessoryCategoryID = @"";
        _productType = @"";
        _currency = @"QAR";
        _storeBranchId = @"";
        _isAvailable = YES;
        _isPublished = YES;
    }
    return self;
}

- (BOOL)isAvailable {
    return _isAvailable && self.isPublished && !self.isDisabled && self.stockQuantity > 0 &&
        (!self.storeBranchId.length || [self.storeBranchId isEqual:[PPStoreBranchManager sharedManager].currentBranchId]);
}

- (BOOL)isCareProduct {
    NSString *pType = [self.productType lowercaseString] ?: @"";
    if ([pType isEqualToString:@"care"]) {
        return YES;
    }
    if ([pType isEqualToString:@"medicine"]) {
        return NO;
    }

    NSString *catID = [(self.accessoryCategoryID.length > 0 ? self.accessoryCategoryID : self.category) lowercaseString] ?: @"";
    if ([catID hasPrefix:@"care_"]) {
        return YES;
    }
    if ([catID hasPrefix:@"med_"]) {
        return NO;
    }

    static NSSet<NSString *> *careCatIDs = nil;
    static dispatch_once_t onceCareToken;
    dispatch_once(&onceCareToken, ^{
        careCatIDs = [NSSet setWithObjects:
            @"care_shampoo", @"care_dental", @"care_paw_nail", @"care_grooming",
            @"care_ear_eye", @"care_deodorant", @"care_pads_diapers",
            @"care_habitat_clean", @"care_nursing", @"care_general", nil];
    });
    if ([careCatIDs containsObject:catID]) {
        return YES;
    }

    static NSSet<NSString *> *medCatIDs = nil;
    static dispatch_once_t onceMedToken;
    dispatch_once(&onceMedToken, ^{
        medCatIDs = [NSSet setWithObjects:
            @"med_antibiotics", @"med_dewormers", @"med_flea_tick", @"med_vitamins",
            @"med_anti_inflammatory", @"med_digestive", @"med_eyes_ears",
            @"med_dermatology", @"med_respiratory", @"med_antiseptic",
            @"med_calming", @"med_general", nil];
    });
    if ([medCatIDs containsObject:catID]) {
        return NO;
    }

    NSString *title = [[NSString stringWithFormat:@"%@ %@ %@",
                        _explicitTitle ?: @"", _titleAr ?: @"", _titleEn ?: @""] lowercaseString];
    NSString *desc = [[NSString stringWithFormat:@"%@ %@ %@",
                       _explicitMedicineDescription ?: @"", _medicineDescriptionAr ?: @"", _medicineDescriptionEn ?: @""] lowercaseString];

    // Definite medical indicators take precedence
    if ([title containsString:@"مضاد"] || [title containsString:@"دواء"] ||
        [title containsString:@"علاج"] || [title containsString:@"فيتامين"] ||
        [title containsString:@"لقاح"] || [title containsString:@"مرهم طبي"] ||
        [title containsString:@"تحصين"] || [title containsString:@"antibiotic"] ||
        [title containsString:@"medicine"] || [title containsString:@"vitamin"]) {
        return NO;
    }

    // Care indicators
    if ([catID containsString:@"shampoo"] || [catID containsString:@"groom"] ||
        [catID containsString:@"dental"] || [catID containsString:@"hygiene"] ||
        [catID containsString:@"deodorant"] || [catID containsString:@"diaper"] ||
        [catID containsString:@"pad"] || [catID containsString:@"clean"] ||
        [title containsString:@"شامبو"] || [title containsString:@"نظافة"] ||
        [title containsString:@"عناية"] || [title containsString:@"حفاض"] ||
        [title containsString:@"حفاضات"] || [title containsString:@"معطر"] ||
        [title containsString:@"مشط"] || [title containsString:@"فرشاة"] ||
        [title containsString:@"أظافر"] || [title containsString:@"shampoo"] ||
        [title containsString:@"grooming"] || [title containsString:@"deodorant"] ||
        [title containsString:@"wipes"] || [title containsString:@"مناديل"] ||
        [desc containsString:@"شامبو"] || [desc containsString:@"حفاضات"] ||
        [desc containsString:@"معطر"]) {
        return YES;
    }

    return NO;
}

- (BOOL)isMedicine {
    return ![self isCareProduct];
}

- (NSString *)title_lowercase {
    return [[NSString stringWithFormat:@"%@ %@ %@",
             _explicitTitle ?: @"", _titleAr ?: @"", _titleEn ?: @""]
            stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].lowercaseString ?: @"";
}

- (NSDictionary *)toDictionary {
    NSString *arTitle = _explicitTitle ?: (_titleAr.length > 0 ? _titleAr : (_titleEn ?: @""));
    NSString *enTitle = _titleEn.length > 0 ? _titleEn : arTitle;
    NSString *arDesc = _explicitMedicineDescription ?: (_medicineDescriptionAr.length > 0 ? _medicineDescriptionAr : (_medicineDescriptionEn ?: @""));
    NSString *enDesc = _medicineDescriptionEn.length > 0 ? _medicineDescriptionEn : arDesc;
    NSString *ownerID = self.userId ?: @"";
    NSInteger quantity = MAX(0, self.stockQuantity);
    NSMutableArray<NSString *> *imageURLs = [NSMutableArray array];
    if (self.imageUrl.length > 0) {
        [imageURLs addObject:self.imageUrl];
    }
    NSMutableDictionary *dict = [@{
        @"accessKindType": @(PPVetMedicineAccessKindType),
        @"type": @(PPVetMedicineAccessKindType),
        @"name": arTitle,
        @"nameEn": enTitle,
        @"title": arTitle,
        @"title_lowercase": self.title_lowercase,
        @"searchTitle": self.title_lowercase,
        @"desc": arDesc,
        @"descEn": enDesc,
        @"description": arDesc,
        @"imageUrl": self.imageUrl ?: @"",
        @"imageURLsArray": imageURLs.copy,
        @"blurHash": self.blurHash ?: @"",
        @"vetId": self.vetId ?: @"",
        @"userId": ownerID,
        @"ownerID": ownerID,
        @"animalTypes": self.animalTypes ?: @[],
        @"category": self.category ?: @"",
        @"price": @(self.price),
        @"finalPrice": @(self.price),
        @"currency": self.currency.length > 0 ? self.currency : @"QAR",
        @"stockQuantity": @(quantity),
        @"storeBranchId": self.storeBranchId ?: @"",
        @"quantity": @(quantity),
        @"noStock": @(quantity <= 0),
        @"isAvailable": @(self.isAvailable && quantity > 0),
        @"isPublished": @(self.isPublished),
        @"isDisabled": @(self.isDisabled),
        @"isNew": @(self.isNew),
        @"condition": @(1),
    } mutableCopy];
    if (self.createdAt) dict[@"createdAt"] = self.createdAt;
    if (self.updatedAt) dict[@"updatedAt"] = self.updatedAt;
    return dict.copy;
}

+ (instancetype)fromDictionary:(NSDictionary *)dict withID:(NSString *)medicineID {
    VetMedicineModel *model = [[VetMedicineModel alloc] init];
    model.medicineID = medicineID ?: @"";
    NSString *explicitArTitle = PPVetManagerSafeString(dict[@"nameAr"]).length > 0
        ? PPVetManagerSafeString(dict[@"nameAr"])
        : PPVetManagerSafeString(dict[@"titleAr"]);
    NSString *explicitEnTitle = PPVetManagerSafeString(dict[@"nameEn"]).length > 0
        ? PPVetManagerSafeString(dict[@"nameEn"])
        : PPVetManagerSafeString(dict[@"titleEn"]);
    NSString *genericTitle = PPVetManagerSafeString(dict[@"name"]).length > 0
        ? PPVetManagerSafeString(dict[@"name"])
        : PPVetManagerSafeString(dict[@"title"]);
    NSString *parsedTitleAr = @"";
    NSString *parsedTitleEn = @"";
    PPVetMedicineSplitBilingualPair(explicitArTitle, explicitEnTitle, genericTitle, &parsedTitleAr, &parsedTitleEn);
    model.titleAr = parsedTitleAr;
    model.titleEn = parsedTitleEn;

    NSString *explicitArDesc = PPVetManagerSafeString(dict[@"descAr"]).length > 0
        ? PPVetManagerSafeString(dict[@"descAr"])
        : PPVetManagerSafeString(dict[@"descriptionAr"]);
    NSString *explicitEnDesc = PPVetManagerSafeString(dict[@"descEn"]).length > 0
        ? PPVetManagerSafeString(dict[@"descEn"])
        : PPVetManagerSafeString(dict[@"descriptionEn"]);
    NSString *genericDesc = PPVetManagerSafeString(dict[@"desc"]).length > 0
        ? PPVetManagerSafeString(dict[@"desc"])
        : PPVetManagerSafeString(dict[@"description"]);
    NSString *parsedDescAr = @"";
    NSString *parsedDescEn = @"";
    PPVetMedicineSplitBilingualPair(explicitArDesc, explicitEnDesc, genericDesc, &parsedDescAr, &parsedDescEn);
    model.medicineDescriptionAr = parsedDescAr;
    model.medicineDescriptionEn = parsedDescEn;
    NSString *imageUrl = PPVetManagerFirstImageURL(dict[@"imageUrl"]);
    if (imageUrl.length == 0) {
        imageUrl = PPVetManagerFirstImageURL(dict[@"imageURLsArray"]);
    }
    model.imageUrl = imageUrl;
    model.blurHash = PPVetManagerSafeString(dict[@"blurHash"]);
    model.vetId = PPVetManagerSafeString(dict[@"vetId"]);
    NSString *ownerID = PPVetManagerOwnerIdentifierForDocument(dict);
    NSString *userId = PPVetManagerSafeString(dict[@"userId"]);
    model.userId = userId.length > 0 ? userId : ownerID;
    model.animalTypes = PPVetManagerStringArray(dict[@"animalTypes"]);
    NSString *categoryID = @"";
    for (NSString *key in @[@"AccessoryCategoryID", @"accessoryCategoryID", @"accessoryCategory", @"AccessoryCategory", @"categoryID", @"categoryId", @"category"]) {
        NSString *val = PPVetManagerSafeString(dict[key]);
        if (val.length > 0) {
            categoryID = val;
            break;
        }
    }
    model.accessoryCategoryID = categoryID;
    NSString *legacyCat = PPVetManagerSafeString(dict[@"category"]);
    model.category = legacyCat.length > 0 ? legacyCat : categoryID;

    NSString *productType = @"";
    for (NSString *key in @[@"medicineCareProductType", @"productType", @"product_type"]) {
        NSString *val = PPVetManagerSafeString(dict[key]);
        if (val.length > 0) {
            productType = val;
            break;
        }
    }
    model.productType = productType;
    model.price = [dict[@"price"] respondsToSelector:@selector(doubleValue)] ? [dict[@"price"] doubleValue] : ([dict[@"finalPrice"] respondsToSelector:@selector(doubleValue)] ? [dict[@"finalPrice"] doubleValue] : 0.0);
    model.currency = PPVetManagerSafeString(dict[@"currency"]).length > 0 ? PPVetManagerSafeString(dict[@"currency"]) : @"QAR";
    model.storeBranchId = PPVetManagerSafeString(dict[@"storeBranchId"]) ?: @"";
    id stock = dict[@"quantity"] ?: dict[@"stockQuantity"];
    model.stockQuantity = [stock respondsToSelector:@selector(integerValue)] ? MAX(0, [stock integerValue]) : 0;
    BOOL disabled = [dict[@"active"] isEqual:@NO] || [dict[@"isActive"] isEqual:@NO] ||
        [dict[@"showInAppMarket"] isEqual:@NO] || [dict[@"isPublished"] isEqual:@NO];
    for (NSString *key in @[@"isBlocked", @"blocked", @"isDeleted", @"deleted", @"isArchived",
                            @"archived", @"variantIsArchived", @"isDisabled"]) {
        if (PPVetManagerBoolFromValue(dict[key])) disabled = YES;
    }
    model.isPublished = !disabled;
    model.isDisabled = disabled;
    model.isAvailable = !PPVetManagerBoolFromValue(dict[@"noStock"]) && ![dict[@"isAvailable"] isEqual:@NO];
    model.createdAt = PPVetManagerDateFromValue(dict[@"createdAt"]);
    model.updatedAt = PPVetManagerDateFromValue(dict[@"updatedAt"]);
    BOOL isNewFlag = NO;
    if (dict[@"isNew"] != nil) {
        isNewFlag = PPVetManagerBoolFromValue(dict[@"isNew"]);
    } else if (dict[@"condition"] != nil) {
        NSInteger cond = [dict[@"condition"] respondsToSelector:@selector(integerValue)] ? [dict[@"condition"] integerValue] : 0;
        isNewFlag = (cond == 1);
    }
    if (!isNewFlag && model.createdAt) {
        isNewFlag = [model.createdAt timeIntervalSinceNow] >= -(30.0 * 24.0 * 60.0 * 60.0);
    }
    model.isNew = isNewFlag;
    return model;
}

@end

@interface VetManager ()
@property (nonatomic, strong) id<FIRListenerRegistration> listener;
@end

@implementation VetManager

+ (instancetype)sharedManager {
    static VetManager *sharedInstance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        sharedInstance = [[VetManager alloc] init];
    });
    return sharedInstance;
}

- (FIRCollectionReference *)vetsCollection {
    return [[FIRFirestore firestore] collectionWithPath:@"veterinarians"];
}

- (FIRCollectionReference *)petAccessoriesCollection {
    return [[FIRFirestore firestore] collectionWithPath:@"petAccessories"];
}

- (void)addVet:(VetModel *)vet image:(UIImage *)image completion:(void (^)(NSError * _Nullable))completion {
    NSString *docID = [[NSUUID UUID] UUIDString];
    vet.vetID = docID;
    if (vet.userID.length == 0) {
        vet.userID = [FIRAuth auth].currentUser.uid ?: @"";
    }
    if (!vet.createdAt) {
        vet.createdAt = [NSDate date];
    }
    vet.updatedAt = [NSDate date];
    if (vet.verificationStatus.length == 0) {
        vet.verificationStatus = @"pending";
    }
    vet.readyToContact = vet.readyToContact || vet.phone.length > 0 || vet.whatsapp.length > 0;
    
    void (^saveBlock)(NSString *) = ^(NSString *logoURL) {
        vet.logoURL = logoURL;
        [[[self vetsCollection] documentWithPath:docID]  setData:[vet toDictionary]  completion:completion];
    };
    
    if (image) {
        [self uploadImage:image vetID:docID completion:saveBlock];
    } else {
        saveBlock(@"");
    }
}

- (void)updateVet:(VetModel *)vet image:(UIImage *)image completion:(void (^)(NSError * _Nullable))completion {
    vet.updatedAt = [NSDate date];
    if (vet.verificationStatus.length == 0) {
        vet.verificationStatus = @"pending";
    }
    vet.readyToContact = vet.readyToContact || vet.phone.length > 0 || vet.whatsapp.length > 0;
    void (^updateBlock)(NSString *) = ^(NSString *logoURL) {
        vet.logoURL = logoURL.length ? logoURL : vet.logoURL;
        [[[self vetsCollection] documentWithPath:vet.vetID]  setData:[vet toDictionary]  completion:completion];
    };
    
    if (image) {
        [self uploadImage:image vetID:vet.vetID completion:updateBlock];
    } else {
        updateBlock(@"");
    }
}

- (void)deleteVet:(VetModel *)vet completion:(void (^)(NSError * _Nullable))completion {
    [[[self vetsCollection] documentWithPath:vet.vetID] deleteDocumentWithCompletion:completion];
}

- (void)getVetsForUser:(NSString *)userID completion:(void (^)(NSArray<VetModel *> *, NSError * _Nullable))completion {
    NSString *safeUserID = userID ?: @"";
    if (safeUserID.length == 0) {
        if (completion) completion(@[], nil);
        return;
    }

    [[[self vetsCollection] queryWhereField:@"userId" isEqualTo:safeUserID]
     getDocumentsWithCompletion:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
        if (error) {
            if (completion) completion(nil, error);
            return;
        }

        NSArray<FIRDocumentSnapshot *> *documents = snapshot.documents;
        if (documents.count == 0) {
            [[[self vetsCollection] queryWhereField:@"userID" isEqualTo:safeUserID]
             getDocumentsWithCompletion:^(FIRQuerySnapshot * _Nullable legacySnapshot, NSError * _Nullable legacyError) {
                NSMutableArray *legacyResult = [NSMutableArray array];
                for (FIRDocumentSnapshot *doc in legacySnapshot.documents) {
                    VetModel *vet = [VetModel fromDictionary:doc.data withID:doc.documentID];
                    [legacyResult addObject:vet];
                }
                if (completion) completion(legacyResult.copy, legacyError);
            }];
            return;
        }

        NSMutableArray *result = [NSMutableArray array];
        for (FIRDocumentSnapshot *doc in documents) {
            VetModel *vet = [VetModel fromDictionary:doc.data withID:doc.documentID];
            [result addObject:vet];
        }
        if (completion) completion(result.copy, nil);
    }];
}

- (void)fetchAllVetsWithCompletion:(void (^)(NSArray<VetModel *> *vetsArray, NSError * _Nullable error))completion {
    PPVetManagerGetDocumentsServerThenCache([self vetsCollection], @"fetchAllVets", ^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
        NSMutableArray *vets = [NSMutableArray array];
        for (FIRDocumentSnapshot *doc in snapshot.documents) {
            VetModel *vet = [VetModel fromDictionary:doc.data withID:doc.documentID];
            [vets addObject:vet];
        }
        if (completion) completion(vets.copy, error);
    });
}

- (void)fetchAllPetMedicinesWithCompletion:(void (^)(NSArray<VetMedicineModel *> *medicinesArray, NSError * _Nullable error))completion {
    NSArray<FIRQuery *> *queries = @[
        [self.petAccessoriesCollection queryWhereField:@"accessKindType" isEqualTo:@(PPVetMedicineAccessKindType)],
        [self.petAccessoriesCollection queryWhereField:@"type" isEqualTo:@(PPVetMedicineAccessKindType)]
    ];

    dispatch_group_t group = dispatch_group_create();
    dispatch_queue_t syncQueue = dispatch_queue_create("com.purepets.vetmanager.medicines", DISPATCH_QUEUE_SERIAL);
    __block NSMutableDictionary<NSString *, VetMedicineModel *> *medicinesByID = [NSMutableDictionary dictionary];
    __block NSError *firstError = nil;

    [queries enumerateObjectsUsingBlock:^(FIRQuery * _Nonnull query, NSUInteger idx, BOOL * _Nonnull stop) {
        dispatch_group_enter(group);
        NSString *logContext = idx == 0 ? @"fetchAllPetMedicines:accessKindType" : @"fetchAllPetMedicines:type";
        PPVetManagerGetDocumentsServerThenCache(query, logContext, ^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
            if (snapshot) {
                for (FIRDocumentSnapshot *doc in snapshot.documents) {
                    NSDictionary *data = doc.data ?: @{};
                    if (!PPVetManagerIsMedicineDocument(data)) {
                        continue;
                    }
                    VetMedicineModel *medicine = [VetMedicineModel fromDictionary:data withID:doc.documentID];
                    if (!medicine || !medicine.isPublished || medicine.isDisabled) {
                        continue;
                    }
                    dispatch_sync(syncQueue, ^{
                        medicinesByID[doc.documentID] = medicine;
                    });
                }
            } else if (error) {
                dispatch_sync(syncQueue, ^{
                    if (!firstError) {
                        firstError = error;
                    }
                });
            }
            dispatch_group_leave(group);
        });
    }];

    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        NSArray<VetMedicineModel *> *medicines = medicinesByID.allValues ?: @[];
        if (completion) {
            completion(medicines, medicines.count > 0 ? nil : firstError);
        }
    });
}

- (void)addVetsListenerWithCompletion:(void (^)(NSArray<VetModel *> *vets))onChange {
    if (self.listener) {
        [self.listener remove];
    }

    self.listener = [[self vetsCollection] addSnapshotListener:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
        if (error || !snapshot) return;

        NSMutableArray *vets = [NSMutableArray array];
        for (FIRDocumentSnapshot *doc in snapshot.documents) {
            VetModel *vet = [VetModel fromDictionary:doc.data withID:doc.documentID];
            [vets addObject:vet];
        }
        onChange(vets);
    }];
}

- (void)uploadImage:(UIImage *)image vetID:(NSString *)vetID completion:(void(^)(NSString *imageURL))completion {
    NSData *imageData = UIImageJPEGRepresentation(image, 0.8);
    NSString *path = [NSString stringWithFormat:@"vets/%@.jpg", vetID];
    FIRStorageReference *ref = [[[FIRStorage storage] reference] child:path];
    
    FIRStorageMetadata *metadata = [[FIRStorageMetadata alloc] init];
    metadata.contentType = @"image/jpeg";
    metadata.customMetadata = @{
        @"uploaded_by": [FIRAuth auth].currentUser.uid ?: @"",
        @"entity_type": @"veterinarian",
        @"entity_id": vetID ?: @""
    };

    [ref putData:imageData metadata:metadata completion:^(FIRStorageMetadata * _Nullable metadata, NSError * _Nullable error) {
        if (error) {
            completion(@"");
        } else {
            [ref downloadURLWithCompletion:^(NSURL * _Nullable URL, NSError * _Nullable error) {
                completion(URL.absoluteString ?: @"");
            }];
        }
    }];
}


- (void)getVetsForPetMainKindID:(NSInteger)kindID completion:(void (^)(NSArray<VetModel *> *vets, NSError * _Nullable error))completion {
    [[[self vetsCollection] queryWhereField:@"petMainKindID" isEqualTo:@(kindID)]
     getDocumentsWithCompletion:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
        NSMutableArray *vets = [NSMutableArray array];
        for (FIRDocumentSnapshot *doc in snapshot.documents) {
            VetModel *vet = [VetModel fromDictionary:doc.data withID:doc.documentID];
            [vets addObject:vet];
        }
        completion(vets, error);
    }];
}

- (void)fetchPublicVeterinarianCountForPetMainKindID:(NSInteger)kindID
                                          completion:(void (^)(NSInteger count, NSError * _Nullable error))completion
{
    if (kindID <= 0) {
        if (completion) {
            completion(0, PPVetManagerMissingPetMainKindError());
        }
        return;
    }

    [self getVetsForPetMainKindID:kindID
                       completion:^(NSArray<VetModel *> *vets, NSError * _Nullable error) {
        if (error) {
            if (completion) {
                completion(0, error);
            }
            return;
        }

        NSUInteger publicCount =
            [(vets ?: @[]) filteredArrayUsingPredicate:
                [NSPredicate predicateWithBlock:^BOOL(VetModel *vet,
                                                     __unused NSDictionary *bindings) {
                    return PPVetManagerVetIsPubliclyListable(vet);
                }]].count;
        if (completion) {
            completion((NSInteger)publicCount, nil);
        }
    }];
}


@end
