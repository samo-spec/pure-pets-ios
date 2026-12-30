//
//  CartItem.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 29/06/2025.
//


#import "CartItem.h"
#import "PetAccessory.h"
#import "PetAccessoryManager.h"
#import "PPAccessoryViewerLegacyBridge.h"
#import "Language.h"
#import <math.h>

static NSString *PPCartItemString(id value)
{
    if ([value isKindOfClass:NSString.class]) {
        return [(NSString *)value stringByTrimmingCharactersInSet:
                NSCharacterSet.whitespaceAndNewlineCharacterSet];
    }
    return @"";
}

static BOOL PPCartItemContainsArabicScript(NSString *text)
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

static BOOL PPCartItemContainsLatinLetters(NSString *text)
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

static BOOL PPCartItemIsUniversalOptionToken(NSString *value)
{
    NSString *trimmed = PPCartItemString(value);
    if (trimmed.length == 0) return NO;
    NSString *upper = [trimmed uppercaseString];
    NSSet<NSString *> *codes = [NSSet setWithArray:@[
        @"XXS", @"XS", @"S", @"M", @"L", @"XL", @"XXL", @"XXXL",
        @"2XL", @"3XL", @"4XL", @"5XL"
    ]];
    if ([codes containsObject:upper]) return YES;
    NSRegularExpression *regex = [NSRegularExpression
        regularExpressionWithPattern:@"^[0-9٠-٩.,\\s×xX/*+-]+(?:\\s*(?:G|GM|KG|MG|ML|L|CM|MM|OZ|LB|LBS|PCS|PC))?$"
                             options:0
                               error:nil];
    return [regex numberOfMatchesInString:upper options:0 range:NSMakeRange(0, upper.length)] > 0;
}

static NSString *PPCartItemScriptSafeToken(NSString *rawValue, BOOL isRTL)
{
    NSString *trimmed = PPCartItemString(rawValue);
    if (trimmed.length == 0) return @"";
    NSString *lower = [trimmed lowercaseString];
    if ([lower isEqualToString:@"small"] || [trimmed isEqualToString:@"صغير"]) {
        return isRTL ? @"صغير" : @"Small";
    }
    if ([lower isEqualToString:@"medium"] || [trimmed isEqualToString:@"وسط"] || [trimmed isEqualToString:@"متوسط"]) {
        return isRTL ? @"متوسط" : @"Medium";
    }
    if ([lower isEqualToString:@"large"] || [trimmed isEqualToString:@"كبير"]) {
        return isRTL ? @"كبير" : @"Large";
    }
    if ([lower isEqualToString:@"extra large"] || [trimmed isEqualToString:@"كبير جدا"] || [trimmed isEqualToString:@"كبير جداً"]) {
        return isRTL ? @"كبير جداً" : @"Extra Large";
    }
    if (PPCartItemIsUniversalOptionToken(trimmed)) {
        return trimmed;
    }
    BOOL hasAr = PPCartItemContainsArabicScript(trimmed);
    BOOL hasEn = PPCartItemContainsLatinLetters(trimmed);
    if (isRTL && !hasAr && hasEn) return @"";
    if (!isRTL && hasAr) return @"";
    return trimmed;
}

static void PPCartItemSplitBilingualPair(NSString *rawPrimary,
                                         NSString *rawAr,
                                         NSString *rawEn,
                                         NSString **outAr,
                                         NSString **outEn)
{
    NSString *ar = PPCartItemString(rawAr);
    NSString *en = PPCartItemString(rawEn);
    NSString *primary = PPCartItemString(rawPrimary);

    if (ar.length > 0 && !PPCartItemContainsArabicScript(ar) && PPCartItemContainsLatinLetters(ar)) {
        if (en.length == 0) en = ar;
        ar = @"";
    }
    if (en.length > 0 && PPCartItemContainsArabicScript(en)) {
        if (ar.length == 0) ar = en;
        en = @"";
    }
    if (primary.length > 0) {
        BOOL primaryHasAr = PPCartItemContainsArabicScript(primary);
        BOOL primaryHasEn = PPCartItemContainsLatinLetters(primary);
        if (primaryHasAr) {
            if (ar.length == 0) ar = primary;
        } else if (primaryHasEn) {
            if (en.length == 0) en = primary;
        } else {
            if (ar.length == 0) ar = primary;
            if (en.length == 0) en = primary;
        }
    }
    if (outAr) *outAr = ar ?: @"";
    if (outEn) *outEn = en ?: @"";
}

static NSDictionary<NSString *, NSString *> *PPCartItemSanitizedOptions(id value)
{
    if (![value isKindOfClass:NSDictionary.class]) {
        return nil;
    }
    NSMutableDictionary<NSString *, NSString *> *options = [NSMutableDictionary dictionary];
    NSDictionary *source = (NSDictionary *)value;
    for (id key in source) {
        if (![key isKindOfClass:NSString.class]) { continue; }
        id entry = source[key];
        if ([entry isKindOfClass:NSString.class]) {
            options[key] = entry;
        } else if ([entry isKindOfClass:NSNumber.class]) {
            options[key] = [(NSNumber *)entry stringValue];
        }
    }
    return options.count > 0 ? [options copy] : nil;
}

static NSArray<NSDictionary *> *PPCartItemSanitizedOptionsSnapshot(id value)
{
    if (![value isKindOfClass:NSArray.class]) {
        return nil;
    }
    NSMutableArray<NSDictionary *> *snapshot = [NSMutableArray array];
    for (id entry in (NSArray *)value) {
        if (![entry isKindOfClass:NSDictionary.class]) continue;
        NSMutableDictionary *cleanEntry = [NSMutableDictionary dictionary];
        NSDictionary *sourceEntry = (NSDictionary *)entry;
        for (id key in sourceEntry) {
            if (![key isKindOfClass:NSString.class]) continue;
            id val = sourceEntry[key];
            if ([val isKindOfClass:NSString.class]) {
                cleanEntry[key] = val;
            } else if ([val isKindOfClass:NSNumber.class]) {
                cleanEntry[key] = [(NSNumber *)val stringValue];
            } else if ([val isKindOfClass:NSDictionary.class]) {
                NSDictionary<NSString *, NSString *> *nested = PPCartItemSanitizedOptions(val);
                if (nested.count > 0) {
                    cleanEntry[key] = nested;
                }
            }
        }
        if (cleanEntry.count > 0) {
            [snapshot addObject:[cleanEntry copy]];
        }
    }
    return snapshot.count > 0 ? [snapshot copy] : nil;
}

static double PPCartItemRoundMoney(double value)
{
    return isfinite(value) ? round(value * 100.0) / 100.0 : 0.0;
}

@implementation CartItem {
    NSString *_rawName;
}

#pragma mark - Bilingual Name & Options Accessors

- (void)setName:(NSString *)name
{
    NSString *trimmed = PPCartItemString(name);
    _rawName = [trimmed copy];
    if (trimmed.length == 0) {
        return;
    }
    if (PPCartItemContainsArabicScript(trimmed)) {
        _nameAr = [trimmed copy];
    } else if (PPCartItemContainsLatinLetters(trimmed)) {
        _nameEn = [trimmed copy];
    } else {
        if (_nameAr.length == 0) _nameAr = [trimmed copy];
        if (_nameEn.length == 0) _nameEn = [trimmed copy];
    }
}

- (NSString *)name
{
    BOOL isRTL = Language.isRTL;
    NSString *candidate = isRTL ? _nameAr : _nameEn;
    if (candidate.length > 0) {
        return candidate;
    }
    if (_itemID.length > 0) {
        PetAccessory *cached = [[PetAccessoryManager sharedManager] cachedAccessoryForID:_itemID];
        if (cached) {
            if (_nameAr.length == 0 && cached.nameAr.length > 0) {
                _nameAr = [cached.nameAr copy];
            }
            if (_nameEn.length == 0 && cached.nameEn.length > 0) {
                _nameEn = [cached.nameEn copy];
            }
            candidate = isRTL ? _nameAr : _nameEn;
            if (candidate.length > 0) {
                return candidate;
            }
        }
    }
    return @"";
}

- (NSString *)localizedSizeText
{
    if (_itemID.length > 0) {
        PetAccessory *cached = [[PetAccessoryManager sharedManager] cachedAccessoryForID:_itemID];
        if (cached) {
            NSString *bridgeSize = [PPAccessoryViewerLegacyBridge sizeTextForAccessory:cached];
            if (bridgeSize.length > 0) return bridgeSize;
        }
    }
    return PPCartItemScriptSafeToken(_size, Language.isRTL);
}

- (NSString *)localizedOptionsSummary
{
    BOOL isRTL = Language.isRTL;
    NSString *langKey = isRTL ? @"ar" : @"en";
    NSMutableArray<NSString *> *parts = [NSMutableArray array];

    if ([_selectedOptionsSnapshot isKindOfClass:NSArray.class] && _selectedOptionsSnapshot.count > 0) {
        for (id raw in _selectedOptionsSnapshot) {
            if (![raw isKindOfClass:NSDictionary.class]) continue;
            NSDictionary *entry = (NSDictionary *)raw;
            NSString *optName = @"";
            if ([entry[@"optionName"] isKindOfClass:NSDictionary.class]) {
                optName = PPCartItemScriptSafeToken(entry[@"optionName"][langKey], isRTL);
            } else if ([entry[@"optionName"] isKindOfClass:NSString.class]) {
                optName = PPCartItemScriptSafeToken(entry[@"optionName"], isRTL);
            }
            if (optName.length == 0) {
                NSString *optId = [PPCartItemString(entry[@"optionId"]) lowercaseString];
                if ([optId isEqualToString:@"color"]) optName = kLang(@"Color");
                else if ([optId isEqualToString:@"size"]) optName = kLang(@"Size");
            }

            NSString *valName = @"";
            if ([entry[@"valueName"] isKindOfClass:NSDictionary.class]) {
                valName = PPCartItemScriptSafeToken(entry[@"valueName"][langKey], isRTL);
                if (valName.length == 0) {
                    NSString *other = PPCartItemString(entry[@"valueName"][isRTL ? @"en" : @"ar"]);
                    if (PPCartItemIsUniversalOptionToken(other)) {
                        valName = other;
                    }
                }
            } else if ([entry[@"valueName"] isKindOfClass:NSString.class]) {
                valName = PPCartItemScriptSafeToken(entry[@"valueName"], isRTL);
            }

            if (valName.length > 0) {
                [parts addObject:optName.length > 0
                    ? [NSString stringWithFormat:@"%@: %@", optName, valName]
                    : valName];
            }
        }
        if (parts.count > 0) {
            return [parts componentsJoinedByString:@" · "];
        }
    }

    if ([_selectedOptions isKindOfClass:NSDictionary.class] && _selectedOptions.count > 0) {
        NSArray *sortedKeys = [_selectedOptions.allKeys sortedArrayUsingSelector:@selector(compare:)];
        for (id rawKey in sortedKeys) {
            if (![rawKey isKindOfClass:NSString.class]) continue;
            NSString *key = (NSString *)rawKey;
            NSString *safeVal = PPCartItemScriptSafeToken(_selectedOptions[key], isRTL);
            if (safeVal.length == 0) continue;
            NSString *localizedKey = [key.lowercaseString isEqualToString:@"color"] ? kLang(@"Color") :
                                     [key.lowercaseString isEqualToString:@"size"] ? kLang(@"Size") :
                                     PPCartItemScriptSafeToken(key.capitalizedString, isRTL);
            [parts addObject:localizedKey.length > 0
                ? [NSString stringWithFormat:@"%@: %@", localizedKey, safeVal]
                : safeVal];
        }
        if (parts.count > 0) {
            return [parts componentsJoinedByString:@" · "];
        }
    }

    if (_itemID.length > 0) {
        PetAccessory *cached = [[PetAccessoryManager sharedManager] cachedAccessoryForID:_itemID];
        if (cached) {
            if (cached.colorName.length > 0) {
                [parts addObject:[NSString stringWithFormat:@"%@: %@", kLang(@"Color"), cached.colorName]];
            }
            NSString *sizeText = [PPAccessoryViewerLegacyBridge sizeTextForAccessory:cached];
            if (sizeText.length > 0) {
                [parts addObject:[NSString stringWithFormat:@"%@: %@", kLang(@"Size"), sizeText]];
            }
            if (parts.count > 0) {
                return [parts componentsJoinedByString:@" · "];
            }
        }
    }

    NSString *safeSummary = PPCartItemScriptSafeToken(_optionsSummary, isRTL);
    if (safeSummary.length > 0) {
        return safeSummary;
    }
    NSString *safeSize = [self localizedSizeText];
    if (safeSize.length > 0) {
        return [NSString stringWithFormat:@"%@: %@", kLang(@"Size"), safeSize];
    }
    return @"";
}

#pragma mark - Computed Properties

- (BOOL)hasDiscount
{
    return self.originalPrice > 0.0f && self.originalPrice > self.price + 0.009f;
}

- (double)discountPerUnit
{
    return self.hasDiscount ? PPCartItemRoundMoney(self.originalPrice - self.price) : 0.0;
}

- (double)lineSubtotal
{
    return PPCartItemRoundMoney(self.price * (double)MAX(self.quantity, 0));
}

- (double)lineSubtotalBeforeDiscount
{
    double base = self.hasDiscount ? self.originalPrice : self.price;
    return PPCartItemRoundMoney(base * (double)MAX(self.quantity, 0));
}

- (double)lineDiscountTotal
{
    return self.hasDiscount ? PPCartItemRoundMoney(self.discountPerUnit * (double)MAX(self.quantity, 0)) : 0.0;
}

#pragma mark - Init from Accessory

- (instancetype)initWithAccessory:(PetAccessory *)accessory quantity:(NSInteger)qty {
    self = [super init];
    if (self) {
        _itemID = PPCartItemString(accessory.accessoryID);
        _nameAr = PPCartItemString(accessory.nameAr);
        _nameEn = PPCartItemString(accessory.nameEn);
        _rawName = _nameAr.length > 0 ? [_nameAr copy] : [_nameEn copy];

        double basePrice = [accessory.price respondsToSelector:@selector(doubleValue)] ? [accessory.price doubleValue] : 0.0;
        double finalPrice = [accessory.finalPrice respondsToSelector:@selector(doubleValue)] ? [accessory.finalPrice doubleValue] : 0.0;
        if (!isfinite(basePrice) || basePrice < 0.0) { basePrice = 0.0; }
        if (!isfinite(finalPrice) || finalPrice < 0.0) { finalPrice = 0.0; }

        // effectivePrice = finalPrice if a discount exists, otherwise basePrice
        if (finalPrice > 0.0f && finalPrice < basePrice - 0.009f) {
            _price = finalPrice;
            _originalPrice = basePrice;
        } else {
            _price = basePrice;
            _originalPrice = basePrice;
        }

        _quantity = MAX(qty, 0);
        _stockQuantity = MAX(accessory.quantity, 0);

        NSString *firstImage = @"";
        if ([accessory.imageURLsArray isKindOfClass:NSArray.class] &&
            accessory.imageURLsArray.count > 0 &&
            [accessory.imageURLsArray.firstObject isKindOfClass:NSString.class]) {
            firstImage = accessory.imageURLsArray.firstObject ?: @"";
        }
        _imageURL = firstImage;
        _providerID = PPCartItemString(accessory.ownerID);
        _size = PPCartItemString(accessory.size);

        _sellableUnitId = accessory.sellableUnitId.length > 0 ? accessory.sellableUnitId : _itemID;
        _variantId = accessory.variantId.length > 0 ? accessory.variantId : (_sellableUnitId ?: accessory.colorID);
        _variantCombinationKey = PPCartItemString(accessory.variantCombinationKey);
        _productFamilyId = PPCartItemString(accessory.productFamilyId);
        _sku = PPCartItemString(accessory.sku);
        _barcode = PPCartItemString(accessory.barcode);
        _isVariant = accessory.isVariant || (_variantCombinationKey.length > 0);
        _selectedOptions = PPCartItemSanitizedOptions(accessory.selectedOptions);

        NSMutableArray<NSDictionary *> *autoSnapshot = [NSMutableArray array];
        if (accessory.colorNameAr.length > 0 || accessory.colorNameEn.length > 0) {
            [autoSnapshot addObject:@{
                @"optionId": @"color",
                @"optionName": @{@"ar": @"اللون", @"en": @"Color"},
                @"valueName": @{
                    @"ar": PPCartItemString(accessory.colorNameAr),
                    @"en": PPCartItemString(accessory.colorNameEn)
                }
            }];
        }
        NSString *rawSize = PPCartItemString(accessory.size);
        if (rawSize.length > 0) {
            [autoSnapshot addObject:@{
                @"optionId": @"size",
                @"optionName": @{@"ar": @"المقاس", @"en": @"Size"},
                @"valueName": @{
                    @"ar": PPCartItemScriptSafeToken(rawSize, YES),
                    @"en": PPCartItemScriptSafeToken(rawSize, NO)
                }
            }];
        }
        if (autoSnapshot.count > 0) {
            _selectedOptionsSnapshot = [autoSnapshot copy];
        }

        _optionsSummary = [self localizedOptionsSummary];

        NSLog(@"[CartItem] Created | id=%@ | sellableId=%@ | variantKey=%@ | options=%@ | basePrice=%.2f | finalPrice=%.2f | effectivePrice=%.2f | discount=%@ | qty=%ld",
              _itemID, _sellableUnitId, _variantCombinationKey, _optionsSummary,
              basePrice, finalPrice, _price,
              self.hasDiscount ? @"YES" : @"NO", (long)_quantity);
    }
    return self;
}

#pragma mark - Firestore

- (NSDictionary *)firestoreDictionary
{
    double safePrice = PPCartItemRoundMoney(self.price >= 0.0 ? self.price : 0.0);
    double safeOriginalPrice = PPCartItemRoundMoney(self.originalPrice >= 0.0 ? self.originalPrice : safePrice);
    NSString *persistedName = _nameAr.length > 0
        ? _nameAr
        : (_nameEn.length > 0 ? _nameEn : PPCartItemString(_rawName));
    NSMutableDictionary *dict = [@{
        @"id": PPCartItemString(self.itemID),
        @"itemID": PPCartItemString(self.itemID),
        @"type": PPCartItemString(self.type),
        @"name": PPCartItemString(persistedName),
        @"price": @(safePrice),
        @"originalPrice": @(safeOriginalPrice),
        @"qty": @(MAX(self.quantity, 0)),
        @"quantity": @(MAX(self.quantity, 0))
    } mutableCopy];
    if (_nameAr.length > 0) {
        dict[@"nameAr"] = _nameAr;
    }
    if (_nameEn.length > 0) {
        dict[@"nameEn"] = _nameEn;
    }
    if (self.size.length > 0) {
        dict[@"size"] = self.size;
    }
    if (self.sellableUnitId.length > 0) {
        dict[@"sellableUnitId"] = self.sellableUnitId;
    }
    if (self.variantId.length > 0) {
        dict[@"variantId"] = self.variantId;
    }
    if (self.variantCombinationKey.length > 0) {
        dict[@"variantCombinationKey"] = self.variantCombinationKey;
    }
    if (self.productFamilyId.length > 0) {
        dict[@"productFamilyId"] = self.productFamilyId;
    }
    if (self.sku.length > 0) {
        dict[@"sku"] = self.sku;
    }
    if (self.barcode.length > 0) {
        dict[@"barcode"] = self.barcode;
    }
    if (self.isVariant) {
        dict[@"isVariant"] = @(YES);
    }
    NSDictionary<NSString *, NSString *> *safeSelectedOptions = PPCartItemSanitizedOptions(self.selectedOptions);
    if (safeSelectedOptions.count > 0) {
        dict[@"selectedOptions"] = safeSelectedOptions;
    }
    NSArray<NSDictionary *> *safeOptionsSnapshot = PPCartItemSanitizedOptionsSnapshot(self.selectedOptionsSnapshot);
    if (safeOptionsSnapshot.count > 0) {
        dict[@"selectedOptionsSnapshot"] = safeOptionsSnapshot;
    }
    if (self.optionsSummary.length > 0) {
        dict[@"optionsSummary"] = self.optionsSummary;
    }
    if (self.imageURL.length > 0) {
        dict[@"imageURL"] = self.imageURL;
    }
    if (self.providerID.length > 0) {
        dict[@"providerID"] = self.providerID;
    }
    // F-25: `stockQuantity` is deliberately NOT persisted.
    //
    // It used to be written into `UsersCol/{uid}/cartItems/{id}` and read back, so
    // a cart opened days later rendered availability from a frozen snapshot taken
    // at add-to-cart time. The stored number only ever aged, never corrected
    // itself, and it fed the add-to-cart ceiling — so a customer could be shown,
    // and allowed to increase, stock that no longer existed.
    //
    // The field remains an in-memory hint resolved from the live catalogue; a
    // restored cart starts with `NSNotFound` ("unknown"), which the add-to-cart
    // guard already treats as fail-closed (`CartManager.m:395-410`).
    if (self.hasDiscount) {
        dict[@"discountPerUnit"] = @(self.discountPerUnit);
        dict[@"lineDiscount"] = @(self.lineDiscountTotal);
    }
    return dict;
}

#pragma mark - Init from Dictionary (local persistence / Firestore snapshot)

- (instancetype)initWithDictionary:(NSDictionary *)dict {
    self = [super init];
    if (self) {
        if (![dict isKindOfClass:NSDictionary.class]) { dict = @{}; }
        _itemID = PPCartItemString(dict[@"itemID"]);
        if (_itemID.length == 0) { _itemID = PPCartItemString(dict[@"id"]); }
        NSString *parsedAr = nil;
        NSString *parsedEn = nil;
        PPCartItemSplitBilingualPair(PPCartItemString(dict[@"name"]),
                                     PPCartItemString(dict[@"nameAr"] ?: dict[@"titleAr"]),
                                     PPCartItemString(dict[@"nameEn"] ?: dict[@"titleEn"]),
                                     &parsedAr,
                                     &parsedEn);
        _nameAr = [parsedAr copy];
        _nameEn = [parsedEn copy];
        _rawName = PPCartItemString(dict[@"name"]);
        _type = PPCartItemString(dict[@"type"]);
        _size = PPCartItemString(dict[@"size"]);
        id quantity = [dict[@"quantity"] respondsToSelector:@selector(integerValue)]
            ? dict[@"quantity"] : dict[@"qty"];
        _quantity = [quantity respondsToSelector:@selector(integerValue)]
            ? MAX(0, [quantity integerValue]) : 0;
        // F-25: a persisted `stockQuantity` from an older build is ignored rather
        // than trusted. Stock is re-resolved from the live catalogue; until then it
        // is explicitly unknown, which the add-to-cart guard fails closed on.
        _stockQuantity = NSNotFound;
        _price = [dict[@"price"] respondsToSelector:@selector(doubleValue)]
            ? [dict[@"price"] doubleValue] : 0.0;
        if (!isfinite(_price) || _price < 0.0) { _price = 0.0; }

        // Restore originalPrice if present; fallback to price for pre-migration data
        if ([dict[@"originalPrice"] respondsToSelector:@selector(doubleValue)]) {
            double stored = [dict[@"originalPrice"] doubleValue];
            _originalPrice = isfinite(stored) && stored > 0.0f ? stored : _price;
        } else {
            _originalPrice = _price;
        }

        _imageURL = PPCartItemString(dict[@"imageURL"]);
        _providerID = PPCartItemString(dict[@"providerID"]);

        _sellableUnitId = PPCartItemString(dict[@"sellableUnitId"]);
        if (_sellableUnitId.length == 0) { _sellableUnitId = _itemID; }
        _variantId = PPCartItemString(dict[@"variantId"]);
        if (_variantId.length == 0) { _variantId = _sellableUnitId; }
        _variantCombinationKey = PPCartItemString(dict[@"variantCombinationKey"]);
        _productFamilyId = PPCartItemString(dict[@"productFamilyId"]);
        _sku = PPCartItemString(dict[@"sku"]);
        _barcode = PPCartItemString(dict[@"barcode"]);
        _isVariant = ([dict[@"isVariant"] respondsToSelector:@selector(boolValue)] &&
                      [dict[@"isVariant"] boolValue]) || (_variantCombinationKey.length > 0);
        if ([dict[@"selectedOptions"] isKindOfClass:NSDictionary.class]) {
            NSMutableDictionary *options = [NSMutableDictionary dictionary];
            for (id key in dict[@"selectedOptions"]) {
                id value = dict[@"selectedOptions"][key];
                if ([key isKindOfClass:NSString.class] && [value isKindOfClass:NSString.class]) {
                    options[key] = value;
                }
            }
            _selectedOptions = [options copy];
        }
        if ([dict[@"selectedOptionsSnapshot"] isKindOfClass:NSArray.class]) {
            _selectedOptionsSnapshot = [dict[@"selectedOptionsSnapshot"] copy];
        }
        _optionsSummary = PPCartItemString(dict[@"optionsSummary"]);
        if (_optionsSummary.length == 0) {
            NSMutableArray<NSString *> *parts = [NSMutableArray array];
            if (_selectedOptions.count > 0) {
                NSArray *sortedKeys = [_selectedOptions.allKeys sortedArrayUsingSelector:@selector(compare:)];
                for (NSString *key in sortedKeys) {
                    NSString *val = [NSString stringWithFormat:@"%@", _selectedOptions[key]];
                    if (val.length > 0) {
                        NSString *localizedKey = [key.lowercaseString isEqualToString:@"color"] ? kLang(@"Color") :
                                                 [key.lowercaseString isEqualToString:@"size"] ? kLang(@"Size") : key.capitalizedString;
                        [parts addObject:[NSString stringWithFormat:@"%@: %@", localizedKey, val]];
                    }
                }
            } else if (_size.length > 0) {
                [parts addObject:[NSString stringWithFormat:@"%@: %@", kLang(@"Size"), _size]];
            }
            _optionsSummary = [parts componentsJoinedByString:@" · "];
        }
    }
    return self;
}


// ORDER



// In your implementation file (.m)
+ (NSString *)stringFromOrderStatus:(OrderStatus)status {
    switch (status) {
        case OrderStatusPending: return kLang(@"Pending");
        case OrderStatusShipped: return kLang(@"Shipped");
        case OrderStatusDelivered: return kLang(@"Delivered");
        case OrderStatusApproved: return kLang(@"Approved");
        case OrderStatusRejected: return kLang(@"Rejected");
        default: return kLang(@"Unknown");
    }
}

@end
