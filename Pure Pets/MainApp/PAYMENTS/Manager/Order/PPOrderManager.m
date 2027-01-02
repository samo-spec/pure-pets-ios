//
//  PPOrderManager.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 02/02/2026.
//


#import "PPOrderManager.h"
#import "PPFulfillmentOrder.h"
#import <FirebaseFirestore/FirebaseFirestore.h>
#import <FirebaseAuth/FirebaseAuth.h>
@import FirebaseAuth;
@import FirebaseFunctions;
@import FirebaseStorage;
#import <math.h>
#import "PPAddressModel.h"
#import "CountryModel.h"
#import "CitiesManager.h"
#import "PPFirebaseSessionBridge.h"

#if DEBUG
#define PPORDERLog(fmt, ...) NSLog((@"[PPORDER] " fmt), ##__VA_ARGS__)
#else
#define PPORDERLog(...)
#endif

static NSString *const PPOrderInventoryErrorDomain = @"PPOrderInventory";
static NSString *const PPOrderSupportErrorDomain = @"PPOrderSupport";

static NSString *const PPOrderRequestStatusPendingReview = @"pending_review";
static NSString *const PPOrderRequestStatusApproved = @"approved";
static NSString *const PPOrderRequestStatusRejected = @"rejected";
static NSString *const PPOrderRequestStatusCompleted = @"completed";
static NSString *const PPOrderRequestStatusRefunded = @"refunded";
static NSString *const PPOrderRequestStatusPartiallyRefunded = @"partially_refunded";
static NSString *const PPOrderRequestStatusCancelled = @"cancelled";
static NSString *const PPOrderRequestStatusClosed = @"closed";

static NSInteger const PPOrderReturnWindowDays = 7;
static NSInteger const PPOrderReplacementWindowDays = 7;
static NSInteger const PPOrderRefundWindowDays = 14;
static NSInteger const PPOrderComplaintWindowDays = 30;
static NSInteger const PPOrderSupportMaxAttachmentCount = 4;
static NSInteger const PPOrderSupportAttachmentMaxKB = 900;

static NSString *PPOrderNormalizedPaymentMethodKey(NSString *paymentMethodID, NSString *paymentProvider);

static NSString *PPOrderItemsSignature(NSArray<NSDictionary *> *items) {
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    for (NSDictionary *item in items ?: @[]) {
        NSString *itemId = item[@"id"] ?: item[@"itemID"] ?: @"";
        NSInteger qty = [item[@"qty"] ?: item[@"quantity"] integerValue];
        double price = [item[@"price"] doubleValue];
        [parts addObject:[NSString stringWithFormat:@"%@|%ld|%.2f",
                          itemId,
                          (long)qty,
                          price]];
    }
    [parts sortUsingSelector:@selector(compare:)];
    return [parts componentsJoinedByString:@"#"];
}

static BOOL PPOrderMatchesCart(PPOrder *order, NSArray<NSDictionary *> *items, double amount, NSString *addressID) {
    if (!order) return NO;
    if (fabs([PPOrder roundMoney:order.amount] - [PPOrder roundMoney:amount]) > 0.005) return NO;
    if (addressID.length > 0 && ![order.shippingAddressId isEqualToString:addressID]) return NO;
    NSString *candidateSignature = PPOrderItemsSignature(order.items);
    NSString *targetSignature = PPOrderItemsSignature(items);
    return [candidateSignature isEqualToString:targetSignature];
}

static BOOL PPOrderMatchesCartForPaymentMethod(PPOrder *order, NSArray<NSDictionary *> *items, double amount, NSString *addressID, NSString *paymentMethodID) {
    if (!PPOrderMatchesCart(order, items, amount, addressID)) {
        return NO;
    }
    NSString *expectedMethod = PPOrderNormalizedPaymentMethodKey(paymentMethodID, nil);
    NSString *actualMethod = PPOrderNormalizedPaymentMethodKey(order.paymentMethodId, order.paymentProvider);
    return [expectedMethod isEqualToString:actualMethod];
}

static BOOL PPOrderIsRecent(PPOrder *order, NSTimeInterval now, NSTimeInterval maxAge) {
    NSTimeInterval createdTime = order.createdAt.timeIntervalSince1970;
    if (createdTime <= 0) return NO;
    return ((now - createdTime) <= maxAge);
}

static NSString *PPOrderItemIDFromDict(NSDictionary *item) {
    if (![item isKindOfClass:NSDictionary.class]) return @"";
    NSString *itemID = item[@"id"];
    if (![itemID isKindOfClass:NSString.class] || itemID.length == 0) {
        itemID = item[@"itemID"];
    }
    return [itemID isKindOfClass:NSString.class] ? itemID : @"";
}

static NSInteger PPOrderItemQtyFromDict(NSDictionary *item) {
    if (![item isKindOfClass:NSDictionary.class]) return 0;
    id rawQty = item[@"qty"] ?: item[@"quantity"];
    if (![rawQty respondsToSelector:@selector(integerValue)]) return 0;
    return MAX(0, [rawQty integerValue]);
}

static NSString *PPOrderItemNameFromDict(NSDictionary *item) {
    if (![item isKindOfClass:NSDictionary.class]) return @"";
    NSString *name = item[@"name"];
    return [name isKindOfClass:NSString.class] ? name : @"";
}

static NSString *PPOrderTrimmedString(NSString *value) {
    if (![value isKindOfClass:NSString.class]) return @"";
    return [value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static NSString *PPOrderNormalizedStatusString(id value) {
    NSString *normalized = [[PPOrderTrimmedString(value) lowercaseString] copy];
    if (normalized.length == 0) return @"";
    normalized = [normalized stringByReplacingOccurrencesOfString:@" " withString:@"_"];
    normalized = [normalized stringByReplacingOccurrencesOfString:@"-" withString:@"_"];
    while ([normalized containsString:@"__"]) {
        normalized = [normalized stringByReplacingOccurrencesOfString:@"__" withString:@"_"];
    }
    return normalized;
}

static BOOL PPOrderStatusContainsToken(NSString *status, NSString *token) {
    if (status.length == 0 || token.length == 0) return NO;
    NSString *wrappedStatus = [NSString stringWithFormat:@"_%@_", status];
    NSString *wrappedToken = [NSString stringWithFormat:@"_%@_", token];
    return [wrappedStatus containsString:wrappedToken];
}

static BOOL PPOrderIsPaidLikeStatus(NSString *status) {
    return PPOrderStatusContainsToken(status, @"paid") ||
           PPOrderStatusContainsToken(status, @"success") ||
           PPOrderStatusContainsToken(status, @"succeeded") ||
           PPOrderStatusContainsToken(status, @"captured") ||
           PPOrderStatusContainsToken(status, @"authorized") ||
           PPOrderStatusContainsToken(status, @"completed");
}

static NSString *PPOrderNormalizedPaymentMethodKey(NSString *paymentMethodID, NSString *paymentProvider) {
    return [PPOrder normalizedPaymentMethodFromRawValue:paymentMethodID provider:paymentProvider];
}

static BOOL PPOrderHasCapturedPayment(PPOrder *order) {
    return [order hasCapturedPayment];
}

static NSString *PPOrderResolvedPaymentProviderForMethod(NSString *paymentMethodID) {
    return [PPOrderNormalizedPaymentMethodKey(paymentMethodID, nil) isEqualToString:@"cash"] ? @"CASH" : @"QIB";
}

static FIRFunctions *PPOrderFunctionsClient(void) {
    NSString *customDomain = PPOrderTrimmedString([[NSBundle mainBundle] objectForInfoDictionaryKey:@"PPQIBFunctionsCustomDomain"]);
    if (customDomain.length > 0) {
        return [FIRFunctions functionsForCustomDomain:customDomain];
    } else {
        NSString *region = PPOrderTrimmedString([[NSBundle mainBundle] objectForInfoDictionaryKey:@"PPQIBFunctionsRegion"]);
        if (region.length == 0) {
            region = @"us-central1";
        }
        return [FIRFunctions functionsForRegion:region];
    }
}

static FIRFunctions *PPOrderDefaultFunctionsClient(void) {
    return PPOrderFunctionsClient();
}

// Error details are structured metadata, never a source of arbitrary display strings.
static NSString *PPOrderFunctionsMessageCandidate(id value, NSInteger depth) {
    if (depth > 4 || ![value isKindOfClass:NSDictionary.class]) return @"";
    NSDictionary *dictionary = value;
    for (NSString *key in @[@"message", @"reason", NSLocalizedFailureReasonErrorKey, NSLocalizedDescriptionKey]) {
        NSString *message = PPOrderTrimmedString(dictionary[key]);
        if (message.length > 0) return message;
    }
    for (NSString *key in @[@"error", @"details"]) {
        NSString *message = PPOrderFunctionsMessageCandidate(dictionary[key], depth + 1);
        if (message.length > 0) return message;
    }
    return @"";
}

// Firebase SDK versions use different details keys. Only extract the typed
// domainCode from dictionaries, never a product identifier or arbitrary value.
static NSString *PPOrderCheckoutDomainCode(NSDictionary *info) {
    NSString *code = PPOrderTrimmedString(info[@"domainCode"]);
    if (code.length > 0) return code.uppercaseString;
    for (id value in info.allValues) {
        if (![value isKindOfClass:NSDictionary.class]) continue;
        code = PPOrderTrimmedString(value[@"domainCode"]);
        if (code.length > 0) return code.uppercaseString;
    }
    return @"";
}

static NSString *PPOrderCheckoutMessageForDomainCode(NSString *code) {
    if ([code isEqualToString:@"PRICE_CHANGED"]) return kLang(@"checkout_delivery_fee_changed");
    if ([code hasPrefix:@"BRANCH_STOCK_"] ||
        [code isEqualToString:@"CONSUMER_BRANCH_CONTEXT_REQUIRED"] ||
        [code isEqualToString:@"PARTNER_SUBSCRIPTION_UNAVAILABLE"]) {
        return kLang(@"checkout_items_unavailable_review_cart");
    }
    if ([code isEqualToString:@"ORDER_RETRY_ITEMS_UNAVAILABLE"]) return kLang(@"order_retry_lines_unavailable");
    if ([code isEqualToString:@"CONSUMER_BRANCH_VERIFICATION_UNAVAILABLE"] ||
        [code isEqualToString:@"CONSUMER_STOCK_SYNC_IN_PROGRESS"] ||
        [code isEqualToString:@"CONSUMER_BRANCH_CHANGED"] ||
        [code isEqualToString:@"CONSUMER_BRANCH_UNAVAILABLE"]) {
        return kLang(@"checkout_store_stock_refresh_required");
    }
    return @"";
}

static NSString *PPOrderLocalizedKnownBackendMessage(NSString *message) {
    NSString *trimmed = PPOrderTrimmedString(message);
    if (trimmed.length == 0) return @"";

    NSString *lowercase = trimmed.lowercaseString;
    if (([lowercase containsString:@"item "] || [lowercase containsString:@"cart item"]) &&
        ([lowercase containsString:@"unavailable"] ||
         [lowercase containsString:@"not available"] ||
         [lowercase containsString:@"no longer available"] ||
         [lowercase containsString:@"out of stock"])) {
        return kLang(@"checkout_item_unavailable_review_cart");
    }
    if ([lowercase containsString:@"inventory"] || [lowercase containsString:@"stock"]) {
        return kLang(@"checkout_items_unavailable_review_cart");
    }
    if ([lowercase containsString:@"must be a positive number"] ||
        [lowercase containsString:@"invalid price"]) {
        return kLang(@"checkout_item_price_invalid");
    }
    if ([lowercase containsString:@"order not found"]) {
        return kLang(@"payment_backend_order_not_found");
    }
    if ([lowercase containsString:@"order is no longer pending"]) {
        return kLang(@"payment_backend_order_not_pending");
    }
    if ([lowercase containsString:@"requested amount does not match the order total"]) {
        return kLang(@"payment_backend_amount_changed");
    }
    if ([lowercase containsString:@"delivery fee has changed"] ||
        [lowercase containsString:@"price_changed"]) {
        return kLang(@"checkout_delivery_fee_changed");
    }
    if ([lowercase containsString:@"online payment is currently unavailable"]) {
        return kLang(@"payment_backend_online_payment_disabled");
    }
    return trimmed;
}

static NSString *PPOrderFunctionsServerMessageFromError(NSError *error) {
    if (!error) return @"";

    NSString *domainMessage = PPOrderCheckoutMessageForDomainCode(PPOrderCheckoutDomainCode(error.userInfo));
    if (domainMessage.length > 0) return domainMessage;

    NSString *candidate = PPOrderFunctionsMessageCandidate(error.userInfo, 0);
    if (candidate.length == 0) {
        candidate = PPOrderTrimmedString(error.localizedFailureReason);
    }
    if (candidate.length == 0) {
        candidate = PPOrderTrimmedString(error.localizedDescription);
    }
    return PPOrderLocalizedKnownBackendMessage(candidate);
}

static BOOL PPOrderTextContainsAnyToken(NSString *text, NSArray<NSString *> *tokens) {
    NSString *lowercase = [PPOrderTrimmedString(text).lowercaseString copy];
    if (lowercase.length == 0) return NO;
    for (NSString *token in tokens ?: @[]) {
        if (![token isKindOfClass:NSString.class] || token.length == 0) continue;
        if ([lowercase containsString:token.lowercaseString]) {
            return YES;
        }
    }
    return NO;
}

static BOOL PPOrderErrorLooksLikeAppCheck(NSError *error, NSString *serverMessage) {
    NSString *combined = [NSString stringWithFormat:@"%@ %@ %@ %@",
                          error.domain ?: @"",
                          error.localizedDescription ?: @"",
                          error.localizedFailureReason ?: @"",
                          serverMessage ?: @""];
    return PPOrderTextContainsAnyToken(combined, @[
        @"app check", @"appcheck", @"app attest", @"appattest", @"devicecheck"
    ]);
}

static BOOL PPOrderErrorLooksLikeAuth(NSError *error, NSString *serverMessage) {
    NSString *combined = [NSString stringWithFormat:@"%@ %@ %@ %@",
                          error.domain ?: @"",
                          error.localizedDescription ?: @"",
                          error.localizedFailureReason ?: @"",
                          serverMessage ?: @""];
    return PPOrderTextContainsAnyToken(combined, @[
        @"unauthenticated", @"auth token", @"id token", @"refresh your session"
    ]);
}

static BOOL PPOrderErrorLooksLikeUnsafeInternal(NSError *error, NSString *serverMessage) {
    NSString *combined = [NSString stringWithFormat:@"%@ %@ %@ %@",
                          error.domain ?: @"",
                          error.localizedDescription ?: @"",
                          error.localizedFailureReason ?: @"",
                          serverMessage ?: @""];
    return PPOrderTextContainsAnyToken(combined, @[
        @"internal error", @"print and inspect", @"firebasefunctions"
    ]);
}

static NSString *PPOrderFriendlyFunctionsErrorMessage(NSError *error) {
    if (!error) return @"";

    NSString *domain = [PPOrderTrimmedString(error.domain).lowercaseString copy];
    BOOL isFunctionsError = [domain containsString:@"functions"];
    NSString *serverMessage = PPOrderFunctionsServerMessageFromError(error);
    if (PPOrderErrorLooksLikeAppCheck(error, serverMessage)) {
        return kLang(@"pp_app_check_unavailable");
    }
    if (PPOrderErrorLooksLikeAuth(error, serverMessage)) {
        return kLang(@"pp_auth_session_refresh_failed");
    }
    if (PPOrderErrorLooksLikeUnsafeInternal(error, serverMessage)) {
        return kLang(@"payment_backend_unreachable");
    }
    if (!isFunctionsError) {
        return serverMessage;
    }

    switch ((FIRFunctionsErrorCode)error.code) {
        case FIRFunctionsErrorCodeUnimplemented:
            return kLang(@"payment_backend_unavailable");
        case FIRFunctionsErrorCodeNotFound:
            return serverMessage.length > 0 ? serverMessage : kLang(@"payment_backend_order_not_found");
        case FIRFunctionsErrorCodeUnauthenticated:
            return kLang(@"auth_register_required_title");
        case FIRFunctionsErrorCodePermissionDenied:
            return kLang(@"payment_backend_permission_denied");
        case FIRFunctionsErrorCodeDeadlineExceeded:
        case FIRFunctionsErrorCodeUnavailable:
            return kLang(@"payment_backend_unreachable");
        case FIRFunctionsErrorCodeFailedPrecondition:
            return serverMessage.length > 0 ? serverMessage : kLang(@"payment_backend_setup_incomplete");
        case FIRFunctionsErrorCodeInternal:
            // Cloud Run returned a non-Firebase-formatted error (e.g. IAM 401) or an
            // unhandled exception. The raw message ("An internal error has occurred,
            // print and inspect...") is never user-safe — show the generic unreachable
            // message and let the caller offer a retry.
            return kLang(@"payment_backend_unreachable");
        default:
            return serverMessage.length > 0 ? serverMessage : kLang(@"payment_backend_unreachable");
    }
}

static NSError *PPOrderWrappedCallableError(NSError *error) {
    if (!error) return nil;
    NSString *friendlyMessage = PPOrderFriendlyFunctionsErrorMessage(error);
    NSString *domainCode = PPOrderCheckoutDomainCode(error.userInfo);
    if (friendlyMessage.length == 0 && domainCode.length == 0) return error;

    NSMutableDictionary *userInfo = [error.userInfo mutableCopy] ?: [NSMutableDictionary dictionary];
    if (friendlyMessage.length > 0) userInfo[NSLocalizedDescriptionKey] = friendlyMessage;
    if (domainCode.length > 0) userInfo[@"domainCode"] = domainCode;
    return [NSError errorWithDomain:error.domain code:error.code userInfo:userInfo];
}

static BOOL PPOrderIsSupportedCheckoutCurrency(NSString *currencyCode) {
    NSString *normalized = [PPOrderTrimmedString(currencyCode).uppercaseString copy];
    if (normalized.length != 3) {
        return NO;
    }

    static NSSet<NSString *> *supportedCurrencies;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        supportedCurrencies = [NSSet setWithArray:@[@"QAR", @"USD", @"EUR", @"GBP", @"SAR", @"AED", @"KWD", @"BHD", @"OMR"]];
    });
    return [supportedCurrencies containsObject:normalized];
}

static NSString *PPOrderCheckoutCurrencyOrDefault(NSString *currencyCode) {
    NSString *normalized = [PPOrderTrimmedString(currencyCode).uppercaseString copy];
    return PPOrderIsSupportedCheckoutCurrency(normalized) ? normalized : @"QAR";
}

NSString *PPOrderResolvedCurrencyCode(void) {
    return PPOrderCheckoutCurrencyOrDefault([CountryModel safeCurrentCurrencyCode]);
}

static NSString *PPOrderAddressEffectiveID(PPAddressModel *address) {
    if (!address) return @"";
    NSString *effectiveID = address.documentID.length > 0 ? address.documentID : address.addressID;
    if (effectiveID.length == 0) return @"";
    if (address.documentID.length == 0) {
        address.documentID = effectiveID;
    }
    if (address.addressID.length == 0) {
        address.addressID = effectiveID;
    }
    return effectiveID;
}

static BOOL PPOrderAddressHasMinimumData(PPAddressModel *address) {
    if (!address) return NO;
    if (PPOrderAddressEffectiveID(address).length == 0) return NO;

    // Mirror the server-side hasValidShippingSnapshot requirements exactly so
    // we reject incomplete addresses on the client before the server does.
    // Server requires: fullName, addressLine1, postalCode all non-empty;
    //                  cityID > 0; stateID > 0.
    if (PPOrderTrimmedString(address.fullName).length == 0) return NO;
    if (PPOrderTrimmedString(address.addressLine1).length == 0) return NO;
    if (PPOrderTrimmedString(address.postalCode).length == 0) return NO;
    if (address.cityID <= 0) return NO;
    if (address.stateID <= 0) return NO;
    return YES;
}

static NSDictionary *PPOrderShippingSnapshotFromAddress(PPAddressModel *address, NSString *expectedUserID) {
    NSString *effectiveID = PPOrderAddressEffectiveID(address);
    if (!address || !PPOrderAddressHasMinimumData(address) || effectiveID.length == 0) {
        return nil;
    }
    NSString *ownerUID = expectedUserID ?: @"";
    if (ownerUID.length == 0) {
        ownerUID = address.userID ?: @"";
    }
    if (ownerUID.length == 0) {
        ownerUID = [FIRAuth auth].currentUser.uid ?: @"";
    }
    if (ownerUID.length == 0) {
        return nil;
    }
    NSMutableDictionary *snapshot = [[address toDictionary] mutableCopy];
    snapshot[@"addressID"] = effectiveID;
    snapshot[@"userID"] = ownerUID ?: @"";
    snapshot[@"displayName"] = address.displayName ?: @"";
    NSString *addressPhone = PPOrderTrimmedString(address.phoneNumber);
    snapshot[@"phoneNumber"] = addressPhone ?: @"";
    snapshot[@"phone"] = addressPhone ?: @"";
    return snapshot.copy;
}

static NSMutableDictionary<NSString *, NSMutableDictionary *> *PPAggregateRequestedItems(NSArray<NSDictionary *> *items) {
    NSMutableDictionary<NSString *, NSMutableDictionary *> *aggregated = [NSMutableDictionary dictionary];
    for (NSDictionary *item in items ?: @[]) {
        NSString *itemID = PPOrderItemIDFromDict(item);
        NSInteger qty = PPOrderItemQtyFromDict(item);
        if (itemID.length == 0 || qty <= 0) continue;

        NSMutableDictionary *entry = aggregated[itemID];
        if (!entry) {
            entry = [@{
                @"itemID": itemID,
                @"name": PPOrderItemNameFromDict(item) ?: @"",
                @"requestedQty": @(0)
            } mutableCopy];
            aggregated[itemID] = entry;
        }

        NSInteger currentQty = [entry[@"requestedQty"] integerValue];
        entry[@"requestedQty"] = @(currentQty + qty);

        NSString *existingName = entry[@"name"];
        if (existingName.length == 0) {
            entry[@"name"] = PPOrderItemNameFromDict(item) ?: @"";
        }
    }
    return aggregated;
}

static NSString *PPOrderSupportSafeString(id value) {
    if (![value isKindOfClass:NSString.class]) return @"";
    return [(NSString *)value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static NSString *const PPOrderCallableAuthTokenKey = @"__ppAuthToken";
static NSString *const PPOrderCallablePlainAuthTokenKey = @"ppAuthToken";

static NSDictionary *PPOrderCallablePayloadByAddingAuthToken(NSDictionary *payload, NSString *idToken) {
    NSMutableDictionary *result = [payload isKindOfClass:NSDictionary.class]
        ? [payload mutableCopy]
        : [NSMutableDictionary dictionary];
    NSString *safeToken = PPOrderSupportSafeString(idToken);
    if (safeToken.length > 0) {
        result[PPOrderCallableAuthTokenKey] = safeToken;
        result[PPOrderCallablePlainAuthTokenKey] = safeToken;
    }
    return result.copy;
}

static NSDate *PPOrderSupportDateFromValue(id value) {
    if ([value isKindOfClass:FIRTimestamp.class]) {
        return ((FIRTimestamp *)value).dateValue;
    }
    if ([value isKindOfClass:NSDate.class]) {
        return (NSDate *)value;
    }
    return nil;
}

static NSArray<NSString *> *PPOrderSupportStringArray(id value) {
    if (![value isKindOfClass:NSArray.class]) return @[];
    NSMutableArray<NSString *> *result = [NSMutableArray array];
    for (id entry in (NSArray *)value) {
        NSString *string = PPOrderSupportSafeString(entry);
        if (string.length > 0) [result addObject:string];
    }
    return result.copy;
}

static BOOL PPOrderStatusMatchesAnyKeyword(NSString *statusKey, NSArray<NSString *> *keywords) {
    if (statusKey.length == 0) return NO;
    NSString *wrappedStatus = [NSString stringWithFormat:@"_%@_", statusKey];
    for (NSString *keyword in keywords ?: @[]) {
        NSString *normalizedKeyword = PPOrderNormalizedStatusString(keyword);
        if (normalizedKeyword.length == 0) continue;
        if ([statusKey isEqualToString:normalizedKeyword]) return YES;
        if ([wrappedStatus containsString:[NSString stringWithFormat:@"_%@_", normalizedKeyword]]) return YES;
        if ([statusKey containsString:normalizedKeyword]) return YES;
    }
    return NO;
}

static BOOL PPOrderStatusIsCancelledLike(NSString *statusKey) {
    return PPOrderStatusMatchesAnyKeyword(statusKey, @[@"cancelled", @"canceled"]);
}

static BOOL PPOrderStatusIsPendingLike(NSString *statusKey) {
    return PPOrderStatusMatchesAnyKeyword(statusKey, @[@"pending", @"placed", @"new", @"waiting"]);
}

static BOOL PPOrderStatusIsDeliveredLike(NSString *statusKey) {
    return PPOrderStatusMatchesAnyKeyword(statusKey, @[@"delivered", @"completed", @"fulfilled"]);
}

static BOOL PPOrderStatusIsShippedLike(NSString *statusKey) {
    return PPOrderStatusMatchesAnyKeyword(statusKey, @[@"shipped", @"shipping", @"in_transit", @"out_for_delivery", @"picked_up", @"handed_over", @"delivery_assigned", @"awaiting_handover"]);
}

static BOOL PPOrderStatusIsPackingLike(NSString *statusKey) {
    return PPOrderStatusMatchesAnyKeyword(statusKey, @[@"processing", @"preparing", @"packed", @"confirmed"]);
}

static BOOL PPOrderStatusIsPaidLike(NSString *statusKey) {
    return PPOrderStatusMatchesAnyKeyword(statusKey, @[@"paid", @"success", @"approved", @"verified", @"captured", @"authorized", @"processing", @"preparing", @"packed", @"shipped", @"delivered", @"fulfilled"]);
}

static BOOL PPOrderStatusIsFailureLike(NSString *statusKey) {
    return PPOrderStatusMatchesAnyKeyword(statusKey, @[@"failed", @"delivery_failed", @"rejected", @"cancelled", @"canceled", @"expired", @"error", @"voided", @"returned", @"returned_to_store"]);
}

static BOOL PPOrderRequestStatusIsOpen(NSString *statusKey) {
    NSString *normalized = PPOrderNormalizedStatusString(statusKey);
    if (normalized.length == 0) return YES;
    return ![@[
        PPOrderRequestStatusRejected,
        PPOrderRequestStatusCompleted,
        PPOrderRequestStatusRefunded,
        PPOrderRequestStatusPartiallyRefunded,
        PPOrderRequestStatusCancelled,
        PPOrderRequestStatusClosed
    ] containsObject:normalized];
}

static NSString *PPOrderRequestTypeForAction(PPOrderCustomerActionType actionType) {
    switch (actionType) {
        case PPOrderCustomerActionTypeCancel: return @"cancel";
        case PPOrderCustomerActionTypeReturn: return @"return";
        case PPOrderCustomerActionTypeRefund: return @"refund";
        case PPOrderCustomerActionTypeReplacement: return @"replacement";
        case PPOrderCustomerActionTypeComplaint: return @"complaint";
        case PPOrderCustomerActionTypeSupport: return @"support";
        case PPOrderCustomerActionTypeTrack: return @"track";
    }
    return @"support";
}

static NSDate *PPOrderSupportBestDate(NSArray<NSDate *> *candidates) {
    for (NSDate *candidate in candidates ?: @[]) {
        if ([candidate isKindOfClass:NSDate.class]) return candidate;
    }
    return nil;
}

static NSInteger PPOrderSupportElapsedDaysSince(NSDate *anchor, NSDate *referenceDate) {
    if (![anchor isKindOfClass:NSDate.class] || ![referenceDate isKindOfClass:NSDate.class]) {
        return NSIntegerMax;
    }
    NSTimeInterval seconds = [referenceDate timeIntervalSinceDate:anchor];
    if (seconds <= 0) return 0;
    return (NSInteger)floor(seconds / (60.0 * 60.0 * 24.0));
}

static BOOL PPOrderSupportHasOpenRequestForType(NSArray<PPOrderSupportRequest *> *requests, NSString *requestType) {
    NSString *normalizedType = PPOrderNormalizedStatusString(requestType);
    for (PPOrderSupportRequest *request in requests ?: @[]) {
        if ([[PPOrderNormalizedStatusString(request.type) copy] isEqualToString:normalizedType] &&
            PPOrderRequestStatusIsOpen(request.status)) {
            return YES;
        }
    }
    return NO;
}

static NSDictionary *PPOrderReasonOption(NSString *code, NSString *title, NSString *subtitle, BOOL requiresItemSelection) {
    return @{
        @"code": code ?: @"",
        @"title": title ?: @"",
        @"subtitle": subtitle ?: @"",
        @"requiresItemSelection": @(requiresItemSelection)
    };
}

static NSData *PPOrderCompressedJPEGData(UIImage *image, NSInteger maxSizeKB) {
    if (![image isKindOfClass:UIImage.class]) return nil;
    CGFloat compression = 0.82;
    NSData *data = UIImageJPEGRepresentation(image, compression);
    NSInteger maxBytes = MAX(100, maxSizeKB) * 1024;
    while (data.length > maxBytes && compression > 0.3) {
        compression -= 0.08;
        data = UIImageJPEGRepresentation(image, compression);
    }
    return data;
}

@implementation PPOrderSupportAttachment

+ (instancetype)attachmentFromDictionary:(NSDictionary *)dictionary
{
    PPOrderSupportAttachment *attachment = [PPOrderSupportAttachment new];
    attachment.attachmentURL = PPOrderSupportSafeString(dictionary[@"url"] ?: dictionary[@"attachmentURL"]);
    attachment.storagePath = PPOrderSupportSafeString(dictionary[@"storagePath"]);
    attachment.mimeType = PPOrderSupportSafeString(dictionary[@"mimeType"]);
    attachment.fileName = PPOrderSupportSafeString(dictionary[@"fileName"]);
    attachment.sizeBytes = [dictionary[@"sizeBytes"] respondsToSelector:@selector(integerValue)] ? [dictionary[@"sizeBytes"] integerValue] : 0;
    return attachment;
}

- (NSDictionary *)dictionaryValue
{
    return @{
        @"url": self.attachmentURL ?: @"",
        @"storagePath": self.storagePath ?: @"",
        @"mimeType": self.mimeType ?: @"image/jpeg",
        @"fileName": self.fileName ?: @"evidence.jpg",
        @"sizeBytes": @(MAX(0, self.sizeBytes))
    };
}

@end

@implementation PPOrderSupportRequest

+ (instancetype)requestFromSnapshot:(FIRDocumentSnapshot *)snapshot
{
    return [self requestFromDictionary:snapshot.data ?: @{} documentID:snapshot.documentID];
}

+ (instancetype)requestFromDictionary:(NSDictionary *)dictionary documentID:(NSString *)documentID
{
    PPOrderSupportRequest *request = [PPOrderSupportRequest new];
    request.requestId = PPOrderSupportSafeString(dictionary[@"requestId"]);
    if (request.requestId.length == 0) request.requestId = PPOrderSupportSafeString(documentID);
    request.orderId = PPOrderSupportSafeString(dictionary[@"orderId"]);
    request.userId = PPOrderSupportSafeString(dictionary[@"userId"]);
    request.type = PPOrderNormalizedStatusString(dictionary[@"type"]);
    request.reasonCode = PPOrderNormalizedStatusString(dictionary[@"reasonCode"]);
    request.reasonTitle = PPOrderSupportSafeString(dictionary[@"reasonTitle"]);
    request.issueCategory = PPOrderNormalizedStatusString(dictionary[@"issueCategory"]);
    request.subject = PPOrderSupportSafeString(dictionary[@"subject"]);
    request.notes = PPOrderSupportSafeString(dictionary[@"notes"]);
    request.status = PPOrderNormalizedStatusString(dictionary[@"status"]);
    request.finalResolution = PPOrderNormalizedStatusString(dictionary[@"finalResolution"]);
    request.dedupeKey = PPOrderSupportSafeString(dictionary[@"dedupeKey"]);
    request.orderCancelled = [dictionary[@"orderCancelled"] boolValue];
    request.refundRequired = [dictionary[@"refundRequired"] isEqual:@YES];
    request.fulfillmentV1 = [dictionary[@"fulfillmentV1"] boolValue];
    request.cancellationDisposition = PPOrderNormalizedStatusString(dictionary[@"cancellationDisposition"]);
    request.itemIDs = PPOrderSupportStringArray(dictionary[@"itemIDs"]);
    request.itemSnapshots = [dictionary[@"itemSnapshots"] isKindOfClass:NSArray.class] ? dictionary[@"itemSnapshots"] : @[];

    NSMutableArray<PPOrderSupportAttachment *> *attachments = [NSMutableArray array];
    for (NSDictionary *rawAttachment in ([dictionary[@"attachments"] isKindOfClass:NSArray.class] ? dictionary[@"attachments"] : @[])) {
        if (![rawAttachment isKindOfClass:NSDictionary.class]) continue;
        [attachments addObject:[PPOrderSupportAttachment attachmentFromDictionary:rawAttachment]];
    }
    request.attachments = attachments.copy;

    request.resolutionMetadata = [dictionary[@"resolution"] isKindOfClass:NSDictionary.class] ? dictionary[@"resolution"] : nil;
    request.adminReview = [dictionary[@"adminReview"] isKindOfClass:NSDictionary.class] ? dictionary[@"adminReview"] : nil;
    request.submittedAt = PPOrderSupportDateFromValue(dictionary[@"submittedAt"]);
    request.resolvedAt = PPOrderSupportDateFromValue(dictionary[@"resolvedAt"]);
    request.createdAt = PPOrderSupportDateFromValue(dictionary[@"createdAt"]) ?: [NSDate date];
    request.updatedAt = PPOrderSupportDateFromValue(dictionary[@"updatedAt"]) ?: request.createdAt;
    return request;
}

@end

@implementation PPOrderTimelineEvent

+ (instancetype)eventFromSnapshot:(FIRDocumentSnapshot *)snapshot
{
    return [self eventFromDictionary:snapshot.data ?: @{} documentID:snapshot.documentID];
}

+ (instancetype)eventFromDictionary:(NSDictionary *)dictionary documentID:(NSString *)documentID
{
    PPOrderTimelineEvent *event = [PPOrderTimelineEvent new];
    event.eventId = PPOrderSupportSafeString(dictionary[@"eventId"]);
    if (event.eventId.length == 0) event.eventId = PPOrderSupportSafeString(documentID);
    event.type = PPOrderNormalizedStatusString(dictionary[@"type"]);
    event.status = PPOrderNormalizedStatusString(dictionary[@"status"]);
    event.actorType = PPOrderNormalizedStatusString(dictionary[@"actorType"]);
    event.summary = PPOrderSupportSafeString(dictionary[@"summary"]);
    event.metadata = [dictionary[@"metadata"] isKindOfClass:NSDictionary.class] ? dictionary[@"metadata"] : nil;
    event.createdAt = PPOrderSupportDateFromValue(dictionary[@"createdAt"]) ?: [NSDate date];
    return event;
}

@end

@implementation PPOrderEligibilityDecision
@end

@implementation PPOrderSupportDraft
@end

@implementation PPOrderManager

+ (instancetype)shared
{
    static PPOrderManager *mgr;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        mgr = [PPOrderManager new];
    });
    return mgr;
}

+ (NSString *)displayTitleForActionType:(PPOrderCustomerActionType)actionType
{
    switch (actionType) {
        case PPOrderCustomerActionTypeTrack: return kLang(@"order_action_track");
        case PPOrderCustomerActionTypeCancel: return kLang(@"order_action_cancel");
        case PPOrderCustomerActionTypeReturn: return kLang(@"order_action_return");
        case PPOrderCustomerActionTypeRefund: return kLang(@"order_action_refund");
        case PPOrderCustomerActionTypeReplacement: return kLang(@"order_action_replacement");
        case PPOrderCustomerActionTypeComplaint: return kLang(@"order_action_report_issue");
        case PPOrderCustomerActionTypeSupport: return kLang(@"order_action_support_case");
    }
    return kLang(@"order_action_support_case");
}

+ (NSString *)displayTitleForRequestType:(NSString *)requestType
{
    NSString *normalized = PPOrderNormalizedStatusString(requestType);
    if ([normalized isEqualToString:@"cancel"]) return kLang(@"order_action_cancel");
    if ([normalized isEqualToString:@"return"]) return kLang(@"order_action_return");
    if ([normalized isEqualToString:@"refund"]) return kLang(@"order_action_refund");
    if ([normalized isEqualToString:@"replacement"]) return kLang(@"order_action_replacement");
    if ([normalized isEqualToString:@"complaint"]) return kLang(@"order_action_report_issue");
    return kLang(@"order_action_support_case");
}

+ (NSString *)displayTitleForRequestStatus:(NSString *)status
{
    NSString *normalized = PPOrderNormalizedStatusString(status);
    if ([normalized isEqualToString:PPOrderRequestStatusPendingReview]) return kLang(@"order_request_status_pending_review");
    if ([normalized isEqualToString:PPOrderRequestStatusApproved]) return kLang(@"order_request_status_approved");
    if ([normalized isEqualToString:PPOrderRequestStatusRejected]) return kLang(@"order_request_status_rejected");
    if ([normalized isEqualToString:PPOrderRequestStatusCompleted]) return kLang(@"order_request_status_completed");
    if ([normalized isEqualToString:PPOrderRequestStatusRefunded]) return kLang(@"order_request_status_refunded");
    if ([normalized isEqualToString:PPOrderRequestStatusPartiallyRefunded]) return kLang(@"order_request_status_partially_refunded");
    if ([normalized isEqualToString:@"pending_settlement"]) return kLang(@"order_request_status_pending_settlement");
    if ([normalized isEqualToString:@"settlement_retryable"]) return kLang(@"order_request_status_settlement_retryable");
    if ([normalized isEqualToString:@"settlement_failed"]) return kLang(@"order_request_status_settlement_failed");
    if ([normalized isEqualToString:PPOrderRequestStatusCancelled]) return kLang(@"order_request_status_cancelled");
    if ([normalized isEqualToString:PPOrderRequestStatusClosed]) return kLang(@"order_request_status_closed");
    return kLang(@"order_request_status_pending_review");
}

- (void)createPendingOrderWithItems:(NSArray<NSDictionary *> *)items
                              amount:(double)amount
                            address:(PPAddressModel * _Nullable)address
                           completion:(void (^)(PPOrder *, NSError *))completion
{
    [self createPendingOrderWithItems:items
                               amount:amount
                             address:address
                     paymentMethodId:nil
                           completion:completion];
}

- (void)createPendingOrderWithItems:(NSArray<NSDictionary *> *)items
                              amount:(double)amount
                            address:(PPAddressModel * _Nullable)address
                    paymentMethodId:(NSString *)paymentMethodId
                          completion:(void (^)(PPOrder *, NSError *))completion
{
    [self createPendingOrderWithItems:items
                               amount:amount
                              address:address
                      paymentMethodId:paymentMethodId
                       idempotencyKey:NSUUID.UUID.UUIDString
                           completion:completion];
}

- (void)createPendingOrderWithItems:(NSArray<NSDictionary *> *)items
                              amount:(double)amount
                            address:(PPAddressModel * _Nullable)address
                    paymentMethodId:(NSString *)paymentMethodId
                     idempotencyKey:(NSString *)idempotencyKey
                          completion:(void (^)(PPOrder *, NSError *))completion
{
    [self createPendingOrderWithItems:items
                               amount:amount
                              address:address
                      paymentMethodId:paymentMethodId
                       idempotencyKey:idempotencyKey
                  expectedDeliveryFee:nil
                           completion:completion];
}

- (void)createPendingOrderWithItems:(NSArray<NSDictionary *> *)items
                              amount:(double)amount
                            address:(PPAddressModel * _Nullable)address
                    paymentMethodId:(NSString *)paymentMethodId
                     idempotencyKey:(NSString *)idempotencyKey
                expectedDeliveryFee:(nullable NSNumber *)expectedDeliveryFee
                          completion:(void (^)(PPOrder *, NSError *))completion
{
    NSString *userId = [FIRAuth auth].currentUser.uid ?: @"";
    if (userId.length == 0) {
        NSError *error = [NSError errorWithDomain:@"PPOrder"
                                             code:401
                                         userInfo:@{NSLocalizedDescriptionKey: kLang(@"auth_register_required_subtitle")}];
        if (completion) completion(nil, error);
        return;
    }
    if (address.userID.length > 0 && ![address.userID isEqualToString:userId]) {
        NSError *ownershipError = [NSError errorWithDomain:@"PPOrder"
                                                      code:403
                                                  userInfo:@{NSLocalizedDescriptionKey: kLang(@"checkout_invalid_address")}];
        if (completion) completion(nil, ownershipError);
        return;
    }
    NSMutableDictionary *shippingSnapshot = [PPOrderShippingSnapshotFromAddress(address, userId) mutableCopy];
    if (!shippingSnapshot) {
        NSError *addressError = [NSError errorWithDomain:@"PPOrder"
                                                    code:422
                                                userInfo:@{NSLocalizedDescriptionKey: kLang(@"checkout_invalid_address")}];
        if (completion) completion(nil, addressError);
        return;
    }
    NSString *shippingAddressID = PPOrderAddressEffectiveID(address);
    NSString *resolvedPaymentMethodID = PPOrderNormalizedPaymentMethodKey(paymentMethodId, nil);
    NSString *resolvedPaymentProvider = PPOrderResolvedPaymentProviderForMethod(resolvedPaymentMethodID);
    NSString *resolvedIdempotencyKey = PPOrderTrimmedString(idempotencyKey);
    if (resolvedIdempotencyKey.length == 0) {
        resolvedIdempotencyKey = NSUUID.UUID.UUIDString;
    }

    FIRFunctions *functions = PPOrderFunctionsClient();
    NSMutableDictionary *payload = [@{
        @"items": items ?: @[],
        @"shippingAddressId": shippingAddressID ?: @"",
        @"currency": PPOrderResolvedCurrencyCode(),
        @"paymentProvider": resolvedPaymentProvider,
        @"paymentMethodId": resolvedPaymentMethodID
    } mutableCopy];
    payload[@"idempotencyKey"] = resolvedIdempotencyKey;
    NSNumber *resolvedDeliveryFee = expectedDeliveryFee;
    if (resolvedDeliveryFee == nil) {
        double fee = (items.count > 0) ? MAX(0.0, [CartManager sharedManager].deliveryFee) : 0.0;
        resolvedDeliveryFee = @(fee);
    }
    payload[@"expectedDeliveryFee"] = resolvedDeliveryFee;
    NSLog(@"PPLAB createPendingOrder route | addressId=%@ paymentMethod=%@ keyPresent=1",
          shippingAddressID ?: @"",
          resolvedPaymentMethodID ?: @"");

    PPORDERLog(@"Create pending order | items=%lu | amount=%.2f | addressId=%@ | paymentMethod=%@ | provider=%@",
               (unsigned long)items.count,
               amount,
               shippingAddressID ?: @"",
               resolvedPaymentMethodID ?: @"",
               resolvedPaymentProvider ?: @"");

    [PPFirebaseSessionBridge ensureFreshAuthSessionForcingRefresh:NO completion:^(NSError * _Nullable authError) {
        if (authError) {
            PPORDERLog(@"Create pending order auth preflight failed | paymentMethod=%@ | error=%@",
                       resolvedPaymentMethodID ?: @"",
                       authError.localizedDescription ?: @"Unknown");
            if (completion) completion(nil, authError);
            return;
        }

        [[functions HTTPSCallableWithName:@"createPendingOrder"]
         callWithObject:payload
         completion:^(FIRHTTPSCallableResult * _Nullable result, NSError * _Nullable error) {
            if (error || ![result.data isKindOfClass:NSDictionary.class]) {
                NSString *serverReason = PPOrderFunctionsServerMessageFromError(error);
                NSError *resolvedError = PPOrderWrappedCallableError(error);
                NSError *finalError = resolvedError ?: [NSError errorWithDomain:@"PPOrder"
                                                                           code:500
                                                                       userInfo:@{NSLocalizedDescriptionKey: kLang(@"checkout_generic_error")}];
                PPORDERLog(@"Create pending order failed | paymentMethod=%@ | functionsCode=%ld | serverReason=%@ | error=%@",
                           resolvedPaymentMethodID ?: @"",
                           (long)error.code,
                           serverReason.length > 0 ? serverReason : @"(not supplied)",
                           finalError.localizedDescription ?: @"Unknown");
                if (completion) completion(nil, finalError);
                return;
            }

            NSDictionary *root = (NSDictionary *)result.data;
            NSDictionary *orderDict = [root[@"order"] isKindOfClass:NSDictionary.class] ? root[@"order"] : root;
            NSString *orderId = PPOrderTrimmedString(root[@"orderId"]);
            if (orderId.length == 0) {
                orderId = PPOrderTrimmedString(orderDict[@"orderId"]);
            }

            PPOrder *order = [PPOrder new];
            order.orderId = orderId ?: @"";
            NSString *orderNumber = PPOrderTrimmedString(root[@"orderNumber"]);
            if (orderNumber.length == 0) {
                orderNumber = PPOrderTrimmedString(orderDict[@"orderNumber"]);
            }
            if (orderNumber.length == 0) {
                orderNumber = PPOrderTrimmedString(root[@"displayOrderNumber"]);
            }
            if (orderNumber.length == 0) {
                orderNumber = PPOrderTrimmedString(orderDict[@"displayOrderNumber"]);
            }
            order.orderNumber = orderNumber.length > 0 ? orderNumber.uppercaseString : nil;
            order.userId = userId;
            order.status = PPOrderStatusPending;
            order.rawStatus = @"pending";
            order.amount = [orderDict[@"amount"] respondsToSelector:@selector(doubleValue)] ? [PPOrder roundMoney:[orderDict[@"amount"] doubleValue]] : [PPOrder roundMoney:amount];
            order.shippingFee = [orderDict[@"shippingFee"] respondsToSelector:@selector(doubleValue)] ? [PPOrder roundMoney:[orderDict[@"shippingFee"] doubleValue]] : 0.0;
            double totalAmount = [orderDict[@"totalAmount"] respondsToSelector:@selector(doubleValue)] ? [PPOrder roundMoney:[orderDict[@"totalAmount"] doubleValue]] : order.amount;
            order.totalAmount = totalAmount > 0 ? totalAmount : order.amount;
            NSString *currency = PPOrderTrimmedString(orderDict[@"currency"]);
            order.currency = currency.length > 0 ? currency : PPOrderResolvedCurrencyCode();
            order.paymentMethodId = [PPOrder normalizedPaymentMethodFromRawValue:orderDict[@"paymentMethodId"]
                                                                        provider:orderDict[@"paymentProvider"]];
            order.paymentStatus = [PPOrder normalizedPaymentStatusFromRawValue:orderDict[@"paymentStatus"]
                                                                 paymentMethod:order.paymentMethodId
                                                                        status:order.rawStatus
                                                                   transaction:nil
                                                                        paidAt:nil
                                                             paymentCollectedAt:nil];
            NSString *provider = PPOrderTrimmedString(orderDict[@"paymentProvider"]);
            order.paymentProvider = provider.length > 0 ? provider : resolvedPaymentProvider;
            NSString *verificationStatus = PPOrderTrimmedString(orderDict[@"verificationStatus"]);
            order.verificationStatus = verificationStatus.length > 0
            ? PPOrderNormalizedStatusString(verificationStatus)
            : ([order isCashOnDelivery] ? @"not_applicable" : @"pending");
            order.items = [orderDict[@"items"] isKindOfClass:NSArray.class] ? orderDict[@"items"] : (items ?: @[]);
            NSString *resolvedShippingID = PPOrderTrimmedString(orderDict[@"shippingAddressId"]);
            order.shippingAddressId = resolvedShippingID.length > 0 ? resolvedShippingID : (shippingAddressID ?: @"");
            order.shippingAddressSnapshot = [orderDict[@"shippingAddressSnapshot"] isKindOfClass:NSDictionary.class] ? orderDict[@"shippingAddressSnapshot"] : shippingSnapshot.copy;

            NSNumber *createdAtMillis = [orderDict[@"createdAtMillis"] respondsToSelector:@selector(doubleValue)] ? orderDict[@"createdAtMillis"] : nil;
            NSDate *createdAt = createdAtMillis ? [NSDate dateWithTimeIntervalSince1970:(createdAtMillis.doubleValue / 1000.0)] : NSDate.date;
            NSNumber *updatedAtMillis = [orderDict[@"updatedAtMillis"] respondsToSelector:@selector(doubleValue)] ? orderDict[@"updatedAtMillis"] : nil;
            NSDate *updatedAt = updatedAtMillis ? [NSDate dateWithTimeIntervalSince1970:(updatedAtMillis.doubleValue / 1000.0)] : createdAt;
            order.createdAt = createdAt;
            order.updatedAt = updatedAt;

            PPORDERLog(@"Create pending order resolved | orderId=%@ | orderNumber=%@ | paymentMethod=%@ | paymentStatus=%@",
                       order.orderId ?: @"",
                       order.orderNumber ?: @"",
                       order.paymentMethodId ?: @"",
                       order.paymentStatus ?: @"");

            if (completion) completion(order, nil);
        }];
    }];
}

- (void)fetchOrCreatePendingOrderWithItems:(NSArray<NSDictionary *> *)items
                                     amount:(double)amount
                                    address:(PPAddressModel * _Nullable)address
                                  completion:(void (^)(PPOrder * _Nullable order, NSError * _Nullable error))completion
{
    [self fetchOrCreatePendingOrderWithItems:items
                                      amount:amount
                                     address:address
                             paymentMethodId:nil
                                   completion:completion];
}

- (void)fetchOrCreatePendingOrderWithItems:(NSArray<NSDictionary *> *)items
                                     amount:(double)amount
                                    address:(PPAddressModel * _Nullable)address
                            paymentMethodId:(NSString *)paymentMethodId
                                  completion:(void (^)(PPOrder * _Nullable order, NSError * _Nullable error))completion
{
    [self fetchOrCreatePendingOrderWithItems:items
                                      amount:amount
                                     address:address
                             paymentMethodId:paymentMethodId
                              idempotencyKey:NSUUID.UUID.UUIDString
                                   completion:completion];
}

- (void)fetchOrCreatePendingOrderWithItems:(NSArray<NSDictionary *> *)items
                                     amount:(double)amount
                                    address:(PPAddressModel * _Nullable)address
                            paymentMethodId:(NSString *)paymentMethodId
                             idempotencyKey:(NSString *)idempotencyKey
                                  completion:(void (^)(PPOrder * _Nullable order, NSError * _Nullable error))completion
{
    [self fetchOrCreatePendingOrderWithItems:items
                                      amount:amount
                                     address:address
                             paymentMethodId:paymentMethodId
                              idempotencyKey:idempotencyKey
                         expectedDeliveryFee:nil
                                  completion:completion];
}

- (void)fetchOrCreatePendingOrderWithItems:(NSArray<NSDictionary *> *)items
                                     amount:(double)amount
                                    address:(PPAddressModel * _Nullable)address
                            paymentMethodId:(NSString *)paymentMethodId
                             idempotencyKey:(NSString *)idempotencyKey
                        expectedDeliveryFee:(nullable NSNumber *)expectedDeliveryFee
                                  completion:(void (^)(PPOrder * _Nullable order, NSError * _Nullable error))completion
{
    NSString *userId = [FIRAuth auth].currentUser.uid ?: @"";
    if (userId.length == 0) {
        NSError *error = [NSError errorWithDomain:@"PPOrder"
                                             code:401
                                         userInfo:@{NSLocalizedDescriptionKey: kLang(@"auth_register_required_subtitle")}];
        if (completion) completion(nil, error);
        return;
    }
    if (address.userID.length > 0 && ![address.userID isEqualToString:userId]) {
        NSError *ownershipError = [NSError errorWithDomain:@"PPOrder"
                                                      code:403
                                                  userInfo:@{NSLocalizedDescriptionKey: kLang(@"checkout_invalid_address")}];
        if (completion) completion(nil, ownershipError);
        return;
    }
    NSMutableDictionary *shippingSnapshot = [PPOrderShippingSnapshotFromAddress(address, userId) mutableCopy];
    if (!shippingSnapshot) {
        NSError *addressError = [NSError errorWithDomain:@"PPOrder"
                                                    code:422
                                                userInfo:@{NSLocalizedDescriptionKey: kLang(@"checkout_invalid_address")}];
        if (completion) completion(nil, addressError);
        return;
    }
    NSString *shippingAddressID = PPOrderAddressEffectiveID(address);
    NSString *resolvedPaymentMethodID = PPOrderNormalizedPaymentMethodKey(paymentMethodId, nil);

    PPORDERLog(@"Fetch or create pending order | items=%lu | amount=%.2f | addressId=%@ | paymentMethod=%@",
               (unsigned long)items.count,
               amount,
               shippingAddressID ?: @"",
               resolvedPaymentMethodID ?: @"");

    FIRFirestore *db = FIRFirestore.firestore;
    FIRCollectionReference *ordersRef = [db collectionWithPath:@"Orders"];
    FIRQuery *pendingQuery = [[ordersRef queryWhereField:@"userId" isEqualTo:userId]
                              queryWhereField:@"status" in:@[@"pending", @"failed", @"cancelled", @"abandoned"]];

    [pendingQuery getDocumentsWithCompletion:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
        if (error || !snapshot) {
            if (completion) completion(nil, error ?: [NSError errorWithDomain:@"PPOrder"
                                                                         code:500
                                                                     userInfo:@{NSLocalizedDescriptionKey: kLang(@"checkout_generic_error")}]);
            return;
        }

        PPOrder *bestMatch = nil;
        NSTimeInterval newestTime = 0;
        NSTimeInterval now = NSDate.date.timeIntervalSince1970;
        NSTimeInterval maxAge = 24 * 60 * 60; // Reuse orders for 24h

        for (FIRDocumentSnapshot *doc in snapshot.documents) {
            PPOrder *candidate = [PPOrder orderFromSnapshot:doc];
            if (!candidate) continue;
            // Match cart irrespective of payment method
            if (!PPOrderMatchesCart(candidate, items, amount, shippingAddressID ?: @"")) continue;
            if (!PPOrderIsRecent(candidate, now, maxAge)) continue;

            NSTimeInterval createdTime = candidate.createdAt.timeIntervalSince1970;
            if (createdTime > newestTime) {
                newestTime = createdTime;
                bestMatch = candidate;
            }
        }

        if (bestMatch) {
            NSString *actualMethod = PPOrderNormalizedPaymentMethodKey(bestMatch.paymentMethodId, bestMatch.paymentProvider);
            BOOL needsMethodUpdate = ![resolvedPaymentMethodID isEqualToString:actualMethod];
            BOOL needsStatusUpdate = ![bestMatch.rawStatus isEqualToString:@"pending"];

            if (!needsMethodUpdate && !needsStatusUpdate) {
                PPORDERLog(@"Reusing pending order directly | orderId=%@ | paymentMethod=%@",
                           bestMatch.orderId ?: @"",
                           bestMatch.paymentMethodId ?: @"");
                if (completion) completion(bestMatch, nil);
                return;
            }

            PPORDERLog(@"Preparing existing order for reuse/retry | orderId=%@ | oldStatus=%@ | paymentMethod=%@",
                       bestMatch.orderId ?: @"",
                       bestMatch.rawStatus ?: @"",
                       resolvedPaymentMethodID ?: @"");

            FIRFunctions *functions = PPOrderFunctionsClient();
            NSDictionary *payload = @{
                @"orderId": bestMatch.orderId ?: @"",
                @"shippingAddressId": shippingAddressID ?: @"",
                @"paymentMethodId": resolvedPaymentMethodID ?: @"",
                @"shippingAddressSnapshot": shippingSnapshot.copy ?: @{}
            };

            [[functions HTTPSCallableWithName:@"prepareOrderForRetry"]
             callWithObject:payload
             completion:^(FIRHTTPSCallableResult * _Nullable result, NSError * _Nullable callableError) {
                if (callableError || ![result.data isKindOfClass:NSDictionary.class]) {
                    NSDictionary *details = [callableError.userInfo[@"details"] isKindOfClass:NSDictionary.class]
                        ? callableError.userInfo[@"details"] : nil;
                    NSString *reason = PPOrderTrimmedString(details[@"reason"]);
                    if ([reason isEqualToString:@"address_changed"] || [reason isEqualToString:@"order_in_delivery"]) {
                        NSString *message = [reason isEqualToString:@"address_changed"]
                            ? kLang(@"order_mission_address_changed_elsewhere") : kLang(@"payment_backend_order_not_pending");
                        if (completion) completion(nil, [NSError errorWithDomain:@"PPOrder" code:409
                            userInfo:@{NSLocalizedDescriptionKey: message}]);
                        return;
                    }
                    // Fallback path: if callable is unavailable, create a new pending order.
                    PPORDERLog(@"prepareOrderForRetry unavailable, creating new pending order | orderId=%@ | error=%@",
                               bestMatch.orderId ?: @"",
                               callableError.localizedDescription ?: @"Invalid response");
                    [self createPendingOrderWithItems:items amount:amount address:address paymentMethodId:resolvedPaymentMethodID idempotencyKey:idempotencyKey expectedDeliveryFee:expectedDeliveryFee completion:completion];
                    return;
                }

                bestMatch.status = PPOrderStatusPending;
                bestMatch.rawStatus = @"pending";
                bestMatch.paymentMethodId = resolvedPaymentMethodID;
                if ([resolvedPaymentMethodID isEqualToString:@"cash"]) {
                    bestMatch.paymentStatus = @"pending_collection";
                    bestMatch.paymentProvider = @"CASH";
                    bestMatch.verificationStatus = @"not_applicable";
                } else {
                    bestMatch.paymentStatus = @"pending";
                    bestMatch.paymentProvider = @"QIB";
                    bestMatch.verificationStatus = @"pending";
                }
                bestMatch.failureReason = nil;
                bestMatch.transactionId = nil;
                bestMatch.paymentResponse = nil;
                NSDictionary *confirmed = [result.data[@"shippingAddressSnapshot"] isKindOfClass:NSDictionary.class]
                    ? result.data[@"shippingAddressSnapshot"] : nil;
                bestMatch.shippingAddressId = shippingAddressID ?: @"";
                bestMatch.shippingAddressSnapshot = [confirmed[@"addressID"] isEqual:shippingAddressID] &&
                    [confirmed[@"userID"] isEqual:userId] ? confirmed : shippingSnapshot.copy;
                bestMatch.updatedAt = NSDate.date;
                PPORDERLog(@"Order updated via prepareOrderForRetry | orderId=%@ | paymentMethod=%@",
                           bestMatch.orderId ?: @"",
                           bestMatch.paymentMethodId ?: @"");
                if (completion) completion(bestMatch, nil);
            }];
            return;
        }

        // ── No match found: Create new order ──────────
        [self createPendingOrderWithItems:items amount:amount address:address paymentMethodId:resolvedPaymentMethodID idempotencyKey:idempotencyKey expectedDeliveryFee:expectedDeliveryFee completion:completion];
    }];
}

- (void)validateInventoryForItems:(NSArray<NSDictionary *> *)items
                       completion:(void (^)(BOOL inStock,
                                            NSArray<NSDictionary *> *issues,
                                            NSError * _Nullable error))completion
{
    NSMutableDictionary<NSString *, NSMutableDictionary *> *aggregated = PPAggregateRequestedItems(items);
    if (aggregated.count == 0) {
        NSError *error = [NSError errorWithDomain:PPOrderInventoryErrorDomain
                                             code:100
                                         userInfo:@{NSLocalizedDescriptionKey: kLang(@"checkout_items_unavailable_fallback")}];
        if (completion) completion(NO, @[], error);
        return;
    }

    FIRFirestore *db = FIRFirestore.firestore;
    dispatch_group_t group = dispatch_group_create();
    dispatch_queue_t syncQueue = dispatch_queue_create("com.purepets.order.inventory.validation", DISPATCH_QUEUE_SERIAL);

    NSMutableArray<NSDictionary *> *issues = [NSMutableArray array];
    __block NSError *firstError = nil;

    for (NSString *itemID in aggregated.allKeys) {
        NSMutableDictionary *entry = aggregated[itemID];
        NSInteger requestedQty = [entry[@"requestedQty"] integerValue];
        NSString *name = entry[@"name"] ?: @"";
        if (requestedQty <= 0) continue;
        if (itemID.length == 0 || [itemID containsString:@"/"] ||
            [itemID isEqualToString:@"."] || [itemID isEqualToString:@".."]) {
            dispatch_group_enter(group);
            dispatch_async(syncQueue, ^{
                [issues addObject:@{
                    @"itemID": itemID ?: @"",
                    @"name": name ?: @"",
                    @"requestedQty": @(requestedQty),
                    @"availableQty": @0
                }];
                dispatch_group_leave(group);
            });
            continue;
        }

        dispatch_group_enter(group);
        FIRDocumentReference *ref = [[db collectionWithPath:@"petAccessories"] documentWithPath:itemID];
        [ref getDocumentWithSource:FIRFirestoreSourceServer completion:^(FIRDocumentSnapshot * _Nullable snapshot, NSError * _Nullable error) {
            dispatch_async(syncQueue, ^{
                if (error) {
                    if (!firstError) firstError = error;
                    dispatch_group_leave(group);
                    return;
                }

                NSInteger availableQty = 0;
                BOOL serverMarkedNoStock = NO;
                BOOL requiresExactUnitSelection = NO;
                if (snapshot.exists) {
                    id rawQty = snapshot.data[@"quantity"];
                    if ([rawQty respondsToSelector:@selector(integerValue)]) {
                        availableQty = MAX(0, [rawQty integerValue]);
                    }
                    // F-22: `noStock` is the server's companion flag to `quantity`
                    // (derived as `availableQuantity <= 0`). This pre-flight read
                    // only `quantity`, so a product the server had explicitly
                    // marked unavailable still passed whenever the two disagreed.
                    id rawNoStock = snapshot.data[@"noStock"];
                    if ([rawNoStock respondsToSelector:@selector(boolValue)]) {
                        serverMarkedNoStock = [rawNoStock boolValue];
                    }
                    // F-22: an individually tracked live animal cannot be bought by
                    // quantity — `qibPayment.js` rejects it with a raw
                    // `failed-precondition` that this client had no localized copy
                    // for, so the customer hit an untranslated server error at the
                    // payment step. Detecting it here surfaces proper copy before
                    // any payment is attempted.
                    id rawMode = snapshot.data[@"inventoryMode"];
                    if ([rawMode isKindOfClass:[NSString class]]) {
                        requiresExactUnitSelection = [rawMode isEqualToString:@"INDIVIDUAL_TRACKED"];
                    }
                }

                if (!snapshot.exists || serverMarkedNoStock || requiresExactUnitSelection || availableQty < requestedQty) {
                    NSMutableDictionary *issue = [@{
                        @"itemID": itemID ?: @"",
                        @"name": name ?: @"",
                        @"requestedQty": @(requestedQty),
                        @"availableQty": @(serverMarkedNoStock ? 0 : availableQty)
                    } mutableCopy];
                    if (requiresExactUnitSelection) {
                        issue[@"requiresExactUnitSelection"] = @YES;
                    }
                    [issues addObject:issue];
                }
                dispatch_group_leave(group);
            });
        }];
    }

    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        if (issues.count > 0) {
            if (completion) completion(NO, issues.copy, nil);
            return;
        }

        if (firstError) {
            NSError *wrapped = [NSError errorWithDomain:PPOrderInventoryErrorDomain
                                                   code:101
                                               userInfo:@{
                NSLocalizedDescriptionKey: kLang(@"checkout_generic_error"),
                NSUnderlyingErrorKey: firstError
            }];
            if (completion) completion(NO, @[], wrapped);
            return;
        }

        if (completion) completion(YES, @[], nil);
    });
}

+ (BOOL)canUserCancelOrder:(PPOrder *)order
{
    return [self cancellationBlockedReasonForOrder:order] == nil;
}

+ (nullable NSString *)cancellationBlockedReasonForOrder:(PPOrder *)order
{
    if (!order) return kLang(@"order_support_unavailable_no_order");

    NSString *statusKey = PPOrderNormalizedStatusString(order.rawStatus.length > 0 ? order.rawStatus : @"pending");
    NSLog(@"PPLAB PPOrderManager cancel eligibility start | orderId=%@ status=%@ deliveryStatus=%@",
          order.orderId ?: @"",
          statusKey ?: @"",
          order.deliveryStatus ?: @"");

    BOOL isUncapturedCheckoutFailure =
        PPOrderStatusIsFailureLike(statusKey) &&
        ![order isCashOnDelivery] &&
        ![order hasCapturedPayment] &&
        [statusKey isEqualToString:@"failed"];
    if (PPOrderStatusIsCancelledLike(statusKey) ||
        (PPOrderStatusIsFailureLike(statusKey) && !isUncapturedCheckoutFailure)) {
        return kLang(@"order_action_cancel_unavailable_closed");
    }

    if (order.fulfillmentVersion == 1) {
        // Fulfillment-v1 cancellation is arbitrated by the server against every
        // child. Pre-custody children remain cancellable through
        // `awaiting_handover`; later/unknown combinations become a support
        // review rather than a client-invented cancellation.
        NSString *deliveryStatus = PPOrderNormalizedStatusString([order effectiveDeliveryStatus]);
        BOOL custodyTransferred = PPOrderStatusMatchesAnyKeyword(deliveryStatus, @[
            @"picked_up", @"in_transit", @"shipped", @"out_for_delivery",
            @"delivered", @"completed", @"returned_to_store"
        ]);
        if (custodyTransferred || order.customerArrivedParcelCount > 0 || PPOrderStatusIsDeliveredLike(statusKey)) {
            return kLang(@"order_action_cancel_unavailable_fulfillment");
        }
    } else {
        if (PPOrderStatusIsPackingLike(statusKey)) {
            return kLang(@"order_action_cancel_unavailable_preparing");
        }

        if (PPOrderStatusIsShippedLike(statusKey) || PPOrderStatusIsDeliveredLike(statusKey)) {
            return kLang(@"order_action_cancel_unavailable_fulfillment");
        }
    }

    if (![order isCashOnDelivery] && ![order hasCapturedPayment]) {
        // Checkout-pending QIB orders are abandoned through the dedicated,
        // server-authoritative callable rather than a support-request detour.
        if ([statusKey isEqualToString:@"pending"] ||
            [statusKey isEqualToString:@"failed"]) {
            return nil;
        }
        return kLang(@"order_action_cancel_unavailable_payment_pending");
    }

    // For paid or COD orders, direct cancellation is only available before fulfillment begins.
    // An unknown or unrecognized backend status must fail closed and never trigger cancellation.
    BOOL isCancellablePreFulfillment = PPOrderStatusMatchesAnyKeyword(statusKey, @[
        @"pending", @"created", @"placed", @"confirmed", @"paid", @"waiting"
    ]);
    if (!isCancellablePreFulfillment) {
        return kLang(@"order_action_unavailable_generic");
    }

    return nil;
}

- (void)pp_cancelPendingCheckoutOrder:(PPOrder *)order
                  forceSessionRefresh:(BOOL)forceSessionRefresh
                         didRetryAuth:(BOOL)didRetryAuth
                           completion:(void (^)(BOOL success,
                                                BOOL alreadyCancelled,
                                                NSError * _Nullable error))completion
{
    NSString *orderID = PPOrderSupportSafeString(order.orderId);
    NSLog(@"PPLAB checkout cancellation start orderId=%@ forceRefresh=%d retry=%d", orderID, forceSessionRefresh, didRetryAuth);
    if (orderID.length == 0) {
        NSError *error = [NSError errorWithDomain:PPOrderSupportErrorDomain
                                             code:400
                                         userInfo:@{NSLocalizedDescriptionKey: kLang(@"order_missing_id")}];
        if (completion) completion(NO, NO, error);
        return;
    }

    [PPFirebaseSessionBridge ensureFreshAuthSessionForcingRefresh:forceSessionRefresh
                                                        completion:^(NSError * _Nullable sessionError) {
        NSLog(@"PPLAB checkout cancellation auth result orderId=%@ code=%ld retry=%d", orderID, (long)sessionError.code, didRetryAuth);
        if (sessionError) {
            if (!didRetryAuth) {
                NSLog(@"PPLAB checkout cancellation auth retry orderId=%@", orderID);
                [self pp_cancelPendingCheckoutOrder:order
                                forceSessionRefresh:YES
                                       didRetryAuth:YES
                                         completion:completion];
                return;
            }
            NSError *publicError = [PPFirebaseSessionBridge publicErrorForError:sessionError
                                                                      fallbackKey:@"order_cancel_checkout_failed"];
            NSLog(@"PPLAB checkout cancellation auth failed orderId=%@ code=%ld", orderID, (long)publicError.code);
            if (completion) completion(NO, NO, publicError);
            return;
        }

        FIRUser *user = [FIRAuth auth].currentUser;
        if (!user.uid.length) {
            NSError *error = [NSError errorWithDomain:PPOrderSupportErrorDomain
                                                 code:401
                                             userInfo:@{NSLocalizedDescriptionKey: kLang(@"pp_auth_sign_in_required")}];
            NSError *publicError = [PPFirebaseSessionBridge publicErrorForError:error
                                                                      fallbackKey:@"order_cancel_checkout_failed"];
            if (completion) completion(NO, NO, publicError);
            return;
        }

        [user getIDTokenForcingRefresh:NO completion:^(NSString * _Nullable idToken,
                                                       NSError * _Nullable tokenError) {
            if (tokenError || idToken.length == 0) {
                NSLog(@"PPLAB checkout cancellation token failed orderId=%@ code=%ld retry=%d",
                      orderID,
                      (long)tokenError.code,
                      didRetryAuth);
                if (!didRetryAuth) {
                    [self pp_cancelPendingCheckoutOrder:order
                                    forceSessionRefresh:YES
                                           didRetryAuth:YES
                                             completion:completion];
                    return;
                }

                NSError *resolvedTokenError = tokenError ?: [NSError
                    errorWithDomain:PPOrderSupportErrorDomain
                               code:401
                           userInfo:@{NSLocalizedDescriptionKey: kLang(@"pp_auth_session_refresh_failed")}];
                NSError *publicError = [PPFirebaseSessionBridge publicErrorForError:resolvedTokenError
                                                                          fallbackKey:@"order_cancel_checkout_failed"];
                if (completion) completion(NO, NO, publicError);
                return;
            }

            NSDictionary *payload = PPOrderCallablePayloadByAddingAuthToken(
                @{ @"orderId": orderID },
                idToken
            );
            NSLog(@"PPLAB checkout cancellation route=callable orderId=%@ tokenFallback=1", orderID);
            [[PPOrderFunctionsClient() HTTPSCallableWithName:@"cancelOrderCheckout"]
             callWithObject:payload
             completion:^(FIRHTTPSCallableResult * _Nullable result, NSError * _Nullable error) {
                NSLog(@"PPLAB checkout cancellation response orderId=%@ code=%ld retry=%d", orderID, (long)error.code, didRetryAuth);
                if (error && !didRetryAuth && [PPFirebaseSessionBridge isAuthOrAppCheckError:error]) {
                    NSLog(@"PPLAB checkout cancellation callable auth retry orderId=%@", orderID);
                    [self pp_cancelPendingCheckoutOrder:order
                                    forceSessionRefresh:YES
                                           didRetryAuth:YES
                                             completion:completion];
                    return;
                }

                if (error) {
                    PPORDERLog(@"Cancel pending checkout failed | orderId=%@ | error=%@",
                               orderID,
                               error.localizedDescription ?: @"Unknown");
                    NSError *publicError = [PPFirebaseSessionBridge publicErrorForError:error
                                                                              fallbackKey:@"order_cancel_checkout_failed"];
                    NSLog(@"PPLAB checkout cancellation failed orderId=%@ code=%ld", orderID, (long)publicError.code);
                    if (completion) completion(NO, NO, publicError);
                    return;
                }

                NSDictionary *data = [result.data isKindOfClass:NSDictionary.class]
                    ? (NSDictionary *)result.data
                    : @{};
                NSLog(@"PPLAB checkout cancellation accepted orderId=%@ alreadyCancelled=%d", orderID, [data[@"alreadyCancelled"] boolValue]);
                if (completion) {
                    completion(YES, [data[@"alreadyCancelled"] boolValue], nil);
                }
            }];
        }];
    }];
}

- (void)cancelPendingCheckoutOrder:(PPOrder *)order
                        completion:(void (^)(BOOL success,
                                             BOOL alreadyCancelled,
                                             NSError * _Nullable error))completion
{
    [self pp_cancelPendingCheckoutOrder:order
                    forceSessionRefresh:NO
                           didRetryAuth:NO
                             completion:completion];
}

- (PPOrderEligibilityDecision *)eligibilityForAction:(PPOrderCustomerActionType)actionType
                                                order:(PPOrder *)order
                                             requests:(NSArray<PPOrderSupportRequest *> *)requests
                                        referenceDate:(NSDate *)referenceDate
{
    PPOrderEligibilityDecision *decision = [PPOrderEligibilityDecision new];
    decision.actionType = actionType;
    decision.actionTitle = [PPOrderManager displayTitleForActionType:actionType];

    if (!order) {
        decision.eligible = NO;
        decision.message = kLang(@"order_support_unavailable_no_order");
        return decision;
    }

    NSString *statusKey = PPOrderNormalizedStatusString(order.rawStatus.length > 0 ? order.rawStatus : @"pending");
    BOOL hasCapturedPayment = PPOrderHasCapturedPayment(order);
    decision.statusKey = statusKey;
    NSDate *now = referenceDate ?: [NSDate date];
    NSMutableArray<NSDate *> *paymentCandidates = [NSMutableArray array];
    if (order.paymentCollectedAt) [paymentCandidates addObject:order.paymentCollectedAt];
    if (order.paidAt) [paymentCandidates addObject:order.paidAt];
    if (order.statusUpdatedAt) [paymentCandidates addObject:order.statusUpdatedAt];
    if (order.updatedAt) [paymentCandidates addObject:order.updatedAt];
    if (order.createdAt) [paymentCandidates addObject:order.createdAt];

    NSMutableArray<NSDate *> *deliveryCandidates = [NSMutableArray array];
    if (order.deliveredAt) [deliveryCandidates addObject:order.deliveredAt];
    if (order.statusUpdatedAt) [deliveryCandidates addObject:order.statusUpdatedAt];
    if (order.updatedAt) [deliveryCandidates addObject:order.updatedAt];
    if (order.createdAt) [deliveryCandidates addObject:order.createdAt];

    NSDate *paymentDate = PPOrderSupportBestDate(paymentCandidates.copy);
    NSDate *deliveryDate = PPOrderSupportBestDate(deliveryCandidates.copy);
    NSInteger daysSincePayment = PPOrderSupportElapsedDaysSince(paymentDate, now);
    NSInteger daysSinceDelivery = PPOrderSupportElapsedDaysSince(deliveryDate, now);
    NSString *requestType = PPOrderRequestTypeForAction(actionType);

    if (PPOrderSupportHasOpenRequestForType(requests, requestType)) {
        decision.eligible = NO;
        decision.message = [NSString stringWithFormat:kLang(@"order_action_existing_request_message"), decision.actionTitle];
        return decision;
    }

    switch (actionType) {
        case PPOrderCustomerActionTypeTrack:
            decision.eligible = YES;
            decision.message = kLang(@"order_action_track_hint");
            break;

        case PPOrderCustomerActionTypeCancel: {
            NSString *blockedReason = [[self class] cancellationBlockedReasonForOrder:order];
            if (blockedReason) {
                decision.eligible = NO;
                decision.message = blockedReason;
            } else {
                decision.eligible = YES;
                decision.message = kLang(@"order_action_cancel_hint");
            }
            break;
        }

        case PPOrderCustomerActionTypeReturn:
            if (!PPOrderStatusIsDeliveredLike(statusKey)) {
                decision.eligible = NO;
                decision.message = kLang(@"order_action_return_unavailable_not_delivered");
            } else if (daysSinceDelivery > PPOrderReturnWindowDays) {
                decision.eligible = NO;
                decision.message = [NSString stringWithFormat:kLang(@"order_action_return_unavailable_window"), (long)PPOrderReturnWindowDays];
            } else {
                decision.eligible = YES;
                decision.message = [NSString stringWithFormat:kLang(@"order_action_return_hint"), (long)PPOrderReturnWindowDays];
            }
            break;

        case PPOrderCustomerActionTypeRefund:
            if (!(hasCapturedPayment || PPOrderStatusIsCancelledLike(statusKey))) {
                decision.eligible = NO;
                decision.message = kLang(@"order_action_refund_unavailable_unpaid");
            } else if (PPOrderStatusIsShippedLike(statusKey)) {
                decision.eligible = NO;
                decision.message = kLang(@"order_action_refund_unavailable_after_shipment");
            } else if (daysSincePayment > PPOrderRefundWindowDays) {
                decision.eligible = NO;
                decision.message = [NSString stringWithFormat:kLang(@"order_action_refund_unavailable_window"), (long)PPOrderRefundWindowDays];
            } else {
                decision.eligible = YES;
                decision.message = [NSString stringWithFormat:kLang(@"order_action_refund_hint"), (long)PPOrderRefundWindowDays];
            }
            break;

        case PPOrderCustomerActionTypeReplacement:
            if (!PPOrderStatusIsDeliveredLike(statusKey)) {
                decision.eligible = NO;
                decision.message = kLang(@"order_action_replacement_unavailable_not_delivered");
            } else if (daysSinceDelivery > PPOrderReplacementWindowDays) {
                decision.eligible = NO;
                decision.message = [NSString stringWithFormat:kLang(@"order_action_replacement_unavailable_window"), (long)PPOrderReplacementWindowDays];
            } else {
                decision.eligible = YES;
                decision.message = [NSString stringWithFormat:kLang(@"order_action_replacement_hint"), (long)PPOrderReplacementWindowDays];
            }
            break;

        case PPOrderCustomerActionTypeComplaint:
            if (!(order.createdAt || PPOrderStatusIsFailureLike(statusKey) || PPOrderStatusIsCancelledLike(statusKey) || hasCapturedPayment || [order.paymentStatus isEqualToString:@"pending_collection"])) {
                decision.eligible = NO;
                decision.message = kLang(@"order_action_complaint_unavailable_not_started");
            } else if (daysSincePayment > PPOrderComplaintWindowDays) {
                decision.eligible = NO;
                decision.message = [NSString stringWithFormat:kLang(@"order_action_complaint_unavailable_window"), (long)PPOrderComplaintWindowDays];
            } else {
                decision.eligible = YES;
                decision.message = [NSString stringWithFormat:kLang(@"order_action_complaint_hint"), (long)PPOrderComplaintWindowDays];
            }
            break;

        case PPOrderCustomerActionTypeSupport:
            decision.eligible = YES;
            decision.message = kLang(@"order_action_support_hint");
            break;
    }

    return decision;
}

- (NSArray<PPOrderEligibilityDecision *> *)eligibilityDecisionsForOrder:(PPOrder *)order
                                                               requests:(NSArray<PPOrderSupportRequest *> *)requests
                                                          referenceDate:(NSDate *)referenceDate
{
    NSMutableArray<PPOrderEligibilityDecision *> *decisions = [NSMutableArray array];
    NSArray<NSNumber *> *actions = @[
        @(PPOrderCustomerActionTypeTrack),
        @(PPOrderCustomerActionTypeCancel),
        @(PPOrderCustomerActionTypeReturn),
        @(PPOrderCustomerActionTypeRefund),
        @(PPOrderCustomerActionTypeReplacement),
        @(PPOrderCustomerActionTypeComplaint),
        @(PPOrderCustomerActionTypeSupport)
    ];
    for (NSNumber *actionNumber in actions) {
        [decisions addObject:[self eligibilityForAction:actionNumber.integerValue
                                                  order:order
                                               requests:requests
                                          referenceDate:referenceDate ?: [NSDate date]]];
    }
    return decisions.copy;
}

- (NSArray<NSDictionary *> *)reasonOptionsForAction:(PPOrderCustomerActionType)actionType
{
    switch (actionType) {
        case PPOrderCustomerActionTypeCancel:
            return @[
                PPOrderReasonOption(@"ordered_by_mistake", kLang(@"order_reason_cancel_mistake_title"), kLang(@"order_reason_cancel_mistake_subtitle"), NO),
                PPOrderReasonOption(@"changed_mind", kLang(@"order_reason_changed_mind_title"), kLang(@"order_reason_changed_mind_subtitle"), NO),
                PPOrderReasonOption(@"wrong_address", kLang(@"order_reason_wrong_address_title"), kLang(@"order_reason_wrong_address_subtitle"), NO),
                PPOrderReasonOption(@"found_alternative", kLang(@"order_reason_found_alternative_title"), kLang(@"order_reason_found_alternative_subtitle"), NO)
            ];
        case PPOrderCustomerActionTypeReturn:
            return @[
                PPOrderReasonOption(@"item_not_as_described", kLang(@"order_reason_not_as_described_title"), kLang(@"order_reason_not_as_described_subtitle"), YES),
                PPOrderReasonOption(@"changed_mind", kLang(@"order_reason_changed_mind_title"), kLang(@"order_reason_changed_mind_subtitle"), YES),
                PPOrderReasonOption(@"quality_issue", kLang(@"order_reason_quality_issue_title"), kLang(@"order_reason_quality_issue_subtitle"), YES),
                PPOrderReasonOption(@"arrived_damaged", kLang(@"order_reason_arrived_damaged_title"), kLang(@"order_reason_arrived_damaged_subtitle"), YES)
            ];
        case PPOrderCustomerActionTypeRefund:
            return @[
                PPOrderReasonOption(@"duplicate_payment", kLang(@"order_reason_duplicate_payment_title"), kLang(@"order_reason_duplicate_payment_subtitle"), NO),
                PPOrderReasonOption(@"payment_issue", kLang(@"order_reason_payment_issue_title"), kLang(@"order_reason_payment_issue_subtitle"), NO),
                PPOrderReasonOption(@"cancelled_but_charged", kLang(@"order_reason_cancelled_but_charged_title"), kLang(@"order_reason_cancelled_but_charged_subtitle"), NO),
                PPOrderReasonOption(@"missing_item", kLang(@"order_reason_missing_item_title"), kLang(@"order_reason_missing_item_subtitle"), YES)
            ];
        case PPOrderCustomerActionTypeReplacement:
            return @[
                PPOrderReasonOption(@"damaged_item", kLang(@"order_reason_damaged_item_title"), kLang(@"order_reason_damaged_item_subtitle"), YES),
                PPOrderReasonOption(@"wrong_item", kLang(@"order_reason_wrong_item_title"), kLang(@"order_reason_wrong_item_subtitle"), YES),
                PPOrderReasonOption(@"defective_item", kLang(@"order_reason_defective_item_title"), kLang(@"order_reason_defective_item_subtitle"), YES)
            ];
        case PPOrderCustomerActionTypeComplaint:
            return @[
                PPOrderReasonOption(@"damaged_item", kLang(@"order_reason_damaged_item_title"), kLang(@"order_reason_damaged_item_subtitle"), YES),
                PPOrderReasonOption(@"wrong_item", kLang(@"order_reason_wrong_item_title"), kLang(@"order_reason_wrong_item_subtitle"), YES),
                PPOrderReasonOption(@"missing_item", kLang(@"order_reason_missing_item_title"), kLang(@"order_reason_missing_item_subtitle"), YES),
                PPOrderReasonOption(@"late_delivery", kLang(@"order_reason_late_delivery_title"), kLang(@"order_reason_late_delivery_subtitle"), NO),
                PPOrderReasonOption(@"duplicate_payment", kLang(@"order_reason_duplicate_payment_title"), kLang(@"order_reason_duplicate_payment_subtitle"), NO),
                PPOrderReasonOption(@"payment_issue", kLang(@"order_reason_payment_issue_title"), kLang(@"order_reason_payment_issue_subtitle"), NO)
            ];
        case PPOrderCustomerActionTypeSupport:
            return @[
                PPOrderReasonOption(@"order_question", kLang(@"order_reason_order_question_title"), kLang(@"order_reason_order_question_subtitle"), NO),
                PPOrderReasonOption(@"delivery_update", kLang(@"order_reason_delivery_update_title"), kLang(@"order_reason_delivery_update_subtitle"), NO),
                PPOrderReasonOption(@"billing_question", kLang(@"order_reason_billing_question_title"), kLang(@"order_reason_billing_question_subtitle"), NO),
                PPOrderReasonOption(@"other", kLang(@"order_reason_other_title"), kLang(@"order_reason_other_subtitle"), NO)
            ];
        case PPOrderCustomerActionTypeTrack:
            return @[];
    }
    return @[];
}

- (FIRCollectionReference *)pp_requestsCollectionForOrderID:(NSString *)orderID
{
    return [[[[FIRFirestore firestore] collectionWithPath:@"Orders"] documentWithPath:orderID] collectionWithPath:@"requests"];
}

- (FIRCollectionReference *)pp_eventsCollectionForOrderID:(NSString *)orderID
{
    return [[[[FIRFirestore firestore] collectionWithPath:@"Orders"] documentWithPath:orderID] collectionWithPath:@"events"];
}

- (NSArray<PPOrderTimelineEvent *> *)pp_fallbackTimelineForOrder:(PPOrder *)order
{
    NSMutableArray<PPOrderTimelineEvent *> *events = [NSMutableArray array];

    if (order.createdAt) {
        PPOrderTimelineEvent *created = [PPOrderTimelineEvent new];
        created.eventId = @"local_created";
        created.type = @"order_created";
        created.status = @"pending";
        created.actorType = @"system";
        created.summary = kLang(@"order_timeline_created_summary");
        created.createdAt = order.createdAt;
        [events addObject:created];
    }

    if (order.paidAt || order.paymentCollectedAt || [order.paymentStatus isEqualToString:@"paid"] || (!order.isCashOnDelivery && PPOrderStatusIsPaidLike(PPOrderNormalizedStatusString(order.rawStatus)))) {
        PPOrderTimelineEvent *paid = [PPOrderTimelineEvent new];
        paid.eventId = [order isCashOnDelivery] ? @"local_payment_collected" : @"local_paid";
        paid.type = [order isCashOnDelivery] ? @"payment_collected" : @"payment_verified";
        paid.status = @"paid";
        paid.actorType = @"system";
        paid.summary = [order isCashOnDelivery] ? kLang(@"order_timeline_payment_collected_title") : kLang(@"order_timeline_paid_summary");
        paid.createdAt = order.paymentCollectedAt ?: order.paidAt ?: order.statusUpdatedAt ?: order.updatedAt ?: order.createdAt ?: [NSDate date];
        [events addObject:paid];
    }

    if (order.processedAt || PPOrderStatusIsPackingLike(PPOrderNormalizedStatusString(order.rawStatus))) {
        PPOrderTimelineEvent *processing = [PPOrderTimelineEvent new];
        processing.eventId = @"local_processing";
        processing.type = @"fulfillment_processing";
        processing.status = @"processing";
        processing.actorType = @"system";
        processing.summary = kLang(@"order_timeline_processing_summary");
        processing.createdAt = order.processedAt ?: order.statusUpdatedAt ?: order.updatedAt ?: [NSDate date];
        [events addObject:processing];
    }

    if (order.shippedAt || PPOrderStatusIsShippedLike(PPOrderNormalizedStatusString(order.rawStatus))) {
        PPOrderTimelineEvent *shipped = [PPOrderTimelineEvent new];
        shipped.eventId = @"local_shipped";
        shipped.type = @"fulfillment_shipped";
        shipped.status = @"shipped";
        shipped.actorType = @"system";
        shipped.summary = kLang(@"order_timeline_shipped_summary");
        shipped.createdAt = order.shippedAt ?: order.statusUpdatedAt ?: order.updatedAt ?: [NSDate date];
        [events addObject:shipped];
    }

    if (order.deliveredAt || PPOrderStatusIsDeliveredLike(PPOrderNormalizedStatusString(order.rawStatus))) {
        PPOrderTimelineEvent *delivered = [PPOrderTimelineEvent new];
        delivered.eventId = @"local_delivered";
        delivered.type = @"fulfillment_delivered";
        delivered.status = @"delivered";
        delivered.actorType = @"system";
        delivered.summary = kLang(@"order_timeline_delivered_summary");
        delivered.createdAt = order.deliveredAt ?: order.statusUpdatedAt ?: order.updatedAt ?: [NSDate date];
        [events addObject:delivered];
    }

    if (order.cancelledAt || PPOrderStatusIsCancelledLike(PPOrderNormalizedStatusString(order.rawStatus))) {
        PPOrderTimelineEvent *cancelled = [PPOrderTimelineEvent new];
        cancelled.eventId = @"local_cancelled";
        cancelled.type = @"order_cancelled";
        cancelled.status = @"cancelled";
        cancelled.actorType = @"customer";
        cancelled.summary = kLang(@"order_timeline_cancelled_summary");
        cancelled.createdAt = order.cancelledAt ?: order.statusUpdatedAt ?: order.updatedAt ?: [NSDate date];
        [events addObject:cancelled];
    }

    return [events sortedArrayUsingComparator:^NSComparisonResult(PPOrderTimelineEvent * _Nonnull left, PPOrderTimelineEvent * _Nonnull right) {
        return [left.createdAt compare:right.createdAt];
    }];
}

- (NSArray<PPOrderTimelineEvent *> *)pp_fallbackRequestEventsForRequest:(PPOrderSupportRequest *)request
{
    NSMutableArray<PPOrderTimelineEvent *> *events = [NSMutableArray array];

    PPOrderTimelineEvent *submitted = [PPOrderTimelineEvent new];
    submitted.eventId = @"local_request_submitted";
    submitted.type = @"request_submitted";
    submitted.status = PPOrderRequestStatusPendingReview;
    submitted.actorType = @"customer";
    submitted.summary = kLang(@"order_request_timeline_submitted");
    submitted.createdAt = request.submittedAt ?: request.createdAt ?: [NSDate date];
    [events addObject:submitted];

    if (request.status.length > 0 &&
        ![PPOrderNormalizedStatusString(request.status) isEqualToString:PPOrderRequestStatusPendingReview]) {
        PPOrderTimelineEvent *state = [PPOrderTimelineEvent new];
        state.eventId = @"local_request_state";
        state.type = @"request_status_updated";
        state.status = request.status;
        state.actorType = @"system";
        state.summary = [PPOrderManager displayTitleForRequestStatus:request.status];
        state.createdAt = request.updatedAt ?: request.createdAt ?: [NSDate date];
        [events addObject:state];
    }

    return [events sortedArrayUsingComparator:^NSComparisonResult(PPOrderTimelineEvent * _Nonnull left, PPOrderTimelineEvent * _Nonnull right) {
        return [left.createdAt compare:right.createdAt];
    }];
}

- (id<FIRListenerRegistration>)listenToSupportRequestsForOrderID:(NSString *)orderID
                                                          update:(void (^)(NSArray<PPOrderSupportRequest *> *requests, NSError * _Nullable error))update
{
    return [self listenToSupportRequestsForOrderID:orderID
                                    metadataUpdate:^(NSArray<PPOrderSupportRequest *> *requests,
                                                     BOOL isFromCache,
                                                     NSError * _Nullable error) {
        (void)isFromCache;
        if (update) update(requests, error);
    }];
}

- (id<FIRListenerRegistration>)listenToSupportRequestsForOrderID:(NSString *)orderID
                                                  metadataUpdate:(void (^)(NSArray<PPOrderSupportRequest *> *requests,
                                                                           BOOL isFromCache,
                                                                           NSError * _Nullable error))update
{
    if (orderID.length == 0) return nil;
    FIRQuery *query = [[self pp_requestsCollectionForOrderID:orderID] queryOrderedByField:@"createdAt" descending:YES];
    return [query addSnapshotListenerWithIncludeMetadataChanges:YES
                                                       listener:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
        if (error) {
            if (update) update(@[], NO, error);
            return;
        }
        NSMutableArray<PPOrderSupportRequest *> *requests = [NSMutableArray array];
        for (FIRDocumentSnapshot *doc in snapshot.documents) {
            [requests addObject:[PPOrderSupportRequest requestFromSnapshot:doc]];
        }
        if (update) update(requests.copy, snapshot.metadata.isFromCache, nil);
    }];
}

- (void)fetchSupportRequestsForOrderID:(NSString *)orderID
                            completion:(void (^)(NSArray<PPOrderSupportRequest *> *requests, NSError * _Nullable error))completion
{
    if (orderID.length == 0) {
        if (completion) completion(@[], nil);
        return;
    }
    FIRQuery *query = [[self pp_requestsCollectionForOrderID:orderID] queryOrderedByField:@"createdAt" descending:YES];
    [query getDocumentsWithCompletion:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
        NSMutableArray<PPOrderSupportRequest *> *requests = [NSMutableArray array];
        for (FIRDocumentSnapshot *doc in snapshot.documents ?: @[]) {
            [requests addObject:[PPOrderSupportRequest requestFromSnapshot:doc]];
        }
        if (completion) completion(requests.copy, error);
    }];
}

- (id<FIRListenerRegistration>)listenToTimelineEventsForOrder:(PPOrder *)order
                                                       update:(void (^)(NSArray<PPOrderTimelineEvent *> *events, NSError * _Nullable error))update
{
    return [self listenToTimelineEventsForOrder:order
                                 metadataUpdate:^(NSArray<PPOrderTimelineEvent *> *events,
                                                  BOOL isFromCache,
                                                  NSError * _Nullable error) {
        (void)isFromCache;
        if (update) update(events, error);
    }];
}

- (id<FIRListenerRegistration>)listenToTimelineEventsForOrder:(PPOrder *)order
                                               metadataUpdate:(void (^)(NSArray<PPOrderTimelineEvent *> *events,
                                                                        BOOL isFromCache,
                                                                        NSError * _Nullable error))update
{
    if (!order.orderId.length) return nil;
    FIRQuery *query = [[self pp_eventsCollectionForOrderID:order.orderId] queryOrderedByField:@"createdAt" descending:NO];
    return [query addSnapshotListenerWithIncludeMetadataChanges:YES
                                                       listener:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
        if (error) {
            if (update) update([self pp_fallbackTimelineForOrder:order], NO, error);
            return;
        }
        NSMutableArray<PPOrderTimelineEvent *> *events = [NSMutableArray array];
        for (FIRDocumentSnapshot *doc in snapshot.documents) {
            [events addObject:[PPOrderTimelineEvent eventFromSnapshot:doc]];
        }
        if (events.count == 0) {
            events = [[self pp_fallbackTimelineForOrder:order] mutableCopy];
        }
        if (update) update(events.copy, snapshot.metadata.isFromCache, nil);
    }];
}

- (void)fetchTimelineEventsForOrder:(PPOrder *)order
                         completion:(void (^)(NSArray<PPOrderTimelineEvent *> *events, NSError * _Nullable error))completion
{
    if (!order.orderId.length) {
        if (completion) completion([self pp_fallbackTimelineForOrder:order], nil);
        return;
    }
    FIRQuery *query = [[self pp_eventsCollectionForOrderID:order.orderId] queryOrderedByField:@"createdAt" descending:NO];
    [query getDocumentsWithCompletion:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
        NSMutableArray<PPOrderTimelineEvent *> *events = [NSMutableArray array];
        for (FIRDocumentSnapshot *doc in snapshot.documents ?: @[]) {
            [events addObject:[PPOrderTimelineEvent eventFromSnapshot:doc]];
        }
        if (events.count == 0) {
            events = [[self pp_fallbackTimelineForOrder:order] mutableCopy];
        }
        if (completion) completion(events.copy, error);
    }];
}

- (id<FIRListenerRegistration>)listenToRequestEventsForOrderID:(NSString *)orderID
                                                      requestID:(NSString *)requestID
                                                         update:(void (^)(NSArray<PPOrderTimelineEvent *> *events, NSError * _Nullable error))update
{
    if (orderID.length == 0 || requestID.length == 0) return nil;
    FIRQuery *query = [[[[self pp_requestsCollectionForOrderID:orderID] documentWithPath:requestID] collectionWithPath:@"events"] queryOrderedByField:@"createdAt" descending:NO];
    return [query addSnapshotListener:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
        if (error) {
            if (update) update(@[], error);
            return;
        }
        NSMutableArray<PPOrderTimelineEvent *> *events = [NSMutableArray array];
        for (FIRDocumentSnapshot *doc in snapshot.documents ?: @[]) {
            [events addObject:[PPOrderTimelineEvent eventFromSnapshot:doc]];
        }
        if (update) update(events.copy, nil);
    }];
}

- (void)fetchRequestEventsForOrderID:(NSString *)orderID
                            requestID:(NSString *)requestID
                           completion:(void (^)(NSArray<PPOrderTimelineEvent *> *events, NSError * _Nullable error))completion
{
    if (orderID.length == 0 || requestID.length == 0) {
        if (completion) completion(@[], nil);
        return;
    }
    FIRQuery *query = [[[[self pp_requestsCollectionForOrderID:orderID] documentWithPath:requestID] collectionWithPath:@"events"] queryOrderedByField:@"createdAt" descending:NO];
    [query getDocumentsWithCompletion:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
        NSMutableArray<PPOrderTimelineEvent *> *events = [NSMutableArray array];
        for (FIRDocumentSnapshot *doc in snapshot.documents ?: @[]) {
            [events addObject:[PPOrderTimelineEvent eventFromSnapshot:doc]];
        }
        if (completion) completion(events.copy, error);
    }];
}

- (void)pp_callCreateOrderSupportRequestWithPayload:(NSDictionary *)payload
                                             draft:(PPOrderSupportDraft *)draft
                                             order:(PPOrder *)order
                                       requestType:(NSString *)requestType
                            forceCredentialRefresh:(BOOL)forceCredentialRefresh
                                      didRetryAuth:(BOOL)didRetryAuth
                                        completion:(void (^)(PPOrderSupportRequest * _Nullable request, BOOL deduplicated, NSError * _Nullable error))completion
{
    NSLog(@"PPLAB order request start orderId=%@ type=%@ forceRefresh=%d retry=%d", order.orderId, requestType, forceCredentialRefresh, didRetryAuth);
    void (^finishWithData)(NSDictionary *) = ^(NSDictionary *data) {
        NSString *requestID = PPOrderSupportSafeString(data[@"requestId"]);
        BOOL deduplicated = [data[@"deduplicated"] boolValue];
        NSLog(@"PPLAB order request accepted orderId=%@ requestId=%@ type=%@ deduplicated=%d", order.orderId, requestID, requestType, deduplicated);

        if (deduplicated && requestID.length > 0) {
            FIRDocumentReference *requestReference =
                [[self pp_requestsCollectionForOrderID:order.orderId]
                 documentWithPath:requestID];
            [requestReference getDocumentWithCompletion:^(
                FIRDocumentSnapshot * _Nullable snapshot,
                NSError * _Nullable error
            ) {
                PPOrderSupportRequest *existingRequest = snapshot.exists
                    ? [PPOrderSupportRequest requestFromSnapshot:snapshot]
                    : nil;
                if (!existingRequest) {
                    NSError *truthError = error ?: [NSError
                        errorWithDomain:PPOrderSupportErrorDomain
                                   code:404
                               userInfo:@{
                        NSLocalizedDescriptionKey:
                            kLang(@"pp_order_support_submit_failed")
                    }];
                    if (completion) {
                        completion(
                            nil,
                            YES,
                            [PPFirebaseSessionBridge
                                publicErrorForError:truthError
                                fallbackKey:@"pp_order_support_submit_failed"]
                        );
                    }
                    return;
                }
                if (completion) completion(existingRequest, YES, nil);
            }];
            return;
        }

        PPOrderSupportRequest *request = nil;
        if (requestID.length > 0) {
            request = [PPOrderSupportRequest requestFromDictionary:@{
                @"requestId": requestID,
                @"orderId": order.orderId ?: @"",
                @"userId": [FIRAuth auth].currentUser.uid ?: @"",
                @"type": requestType ?: @"support",
                @"reasonCode": draft.reasonCode ?: @"other",
                @"reasonTitle": draft.reasonTitle ?: @"",
                @"issueCategory": draft.issueCategory ?: @"",
                @"subject": draft.subject ?: @"",
                @"notes": draft.notes ?: @"",
                @"itemIDs": draft.selectedItemIDs ?: @[],
                @"attachments": [[draft.attachments valueForKey:@"dictionaryValue"] isKindOfClass:NSArray.class] ? [draft.attachments valueForKey:@"dictionaryValue"] : @[],
                @"status": data[@"status"] ?: PPOrderRequestStatusPendingReview,
                @"finalResolution": data[@"finalResolution"] ?: PPOrderRequestStatusPendingReview,
                @"orderCancelled": @([data[@"orderCancelled"] boolValue]),
                @"refundRequired": @([data[@"refundRequired"] isEqual:@YES]),
                @"fulfillmentV1": @([data[@"fulfillmentV1"] boolValue]),
                @"cancellationDisposition": data[@"cancellationDisposition"] ?: @"",
                @"createdAt": [NSDate date],
                @"updatedAt": [NSDate date]
            } documentID:requestID];
        }

        if (completion) completion(request, deduplicated, nil);
    };

    void (^callCreateRequest)(NSDictionary *) = ^(NSDictionary *callPayload) {
        NSLog(@"PPLAB order request route=callable orderId=%@ type=%@ keyPresent=%d", order.orderId, requestType, payload[@"idempotencyKey"] != nil);
        [[PPOrderFunctionsClient() HTTPSCallableWithName:@"createOrderSupportRequest"]
         callWithObject:callPayload ?: @{}
         completion:^(FIRHTTPSCallableResult * _Nullable result, NSError * _Nullable error) {
            NSLog(@"PPLAB order request response orderId=%@ type=%@ code=%ld retry=%d", order.orderId, requestType, (long)error.code, didRetryAuth);
            if (error) {
                if (!didRetryAuth && [PPFirebaseSessionBridge isAuthOrAppCheckError:error]) {
                    NSLog(@"PPLAB order request callable auth retry orderId=%@ type=%@", order.orderId, requestType);
                    [self pp_callCreateOrderSupportRequestWithPayload:payload
                                                                draft:draft
                                                                order:order
                                                          requestType:requestType
                                               forceCredentialRefresh:YES
                                                         didRetryAuth:YES
                                                           completion:completion];
                    return;
                }
                if (completion) {
                    completion(nil, NO, PPOrderWrappedCallableError(error) ?: error);
                }
                return;
            }

            NSDictionary *data = [result.data isKindOfClass:NSDictionary.class] ? (NSDictionary *)result.data : @{};
            finishWithData(data);
        }];
    };

    void (^failWithAuthError)(NSError * _Nullable, NSError * _Nullable) = ^(NSError * _Nullable primaryError, NSError * _Nullable secondaryError) {
        if (!completion) return;
        NSError *error = primaryError ?: secondaryError ?: [NSError errorWithDomain:PPOrderSupportErrorDomain
                                                                               code:401
                                                                           userInfo:@{NSLocalizedDescriptionKey: kLang(@"pp_auth_session_refresh_failed")}];
        completion(nil, NO, [PPFirebaseSessionBridge publicErrorForError:error
                                                             fallbackKey:@"pp_order_support_submit_failed"]);
    };

    void (^fetchTokenAndCall)(BOOL, NSError * _Nullable) = ^(BOOL shouldForceTokenRefresh, NSError * _Nullable preflightError) {
        FIRUser *user = [FIRAuth auth].currentUser;
        if (!user.uid.length) {
            NSError *error = [NSError errorWithDomain:PPOrderSupportErrorDomain
                                                 code:401
                                             userInfo:@{NSLocalizedDescriptionKey: kLang(@"pp_auth_sign_in_required")}];
            failWithAuthError(error, preflightError);
            return;
        }

        void (^callWithToken)(NSString *) = ^(NSString *idToken) {
            NSDictionary *authenticatedPayload = PPOrderCallablePayloadByAddingAuthToken(payload, idToken);
            NSLog(@"PPLAB order request token fallback orderId=%@ type=%@ forceRefresh=%d", order.orderId, requestType, shouldForceTokenRefresh);
            callCreateRequest(authenticatedPayload);
        };

        void (^retryOrFail)(NSError * _Nullable, NSError * _Nullable) = ^(NSError * _Nullable tokenError, NSError * _Nullable cachedError) {
            if (!didRetryAuth) {
                NSLog(@"PPLAB order request token retry orderId=%@ type=%@ preflightCode=%ld tokenCode=%ld cachedCode=%ld", order.orderId, requestType, (long)preflightError.code, (long)tokenError.code, (long)cachedError.code);
                [self pp_callCreateOrderSupportRequestWithPayload:payload
                                                            draft:draft
                                                            order:order
                                                      requestType:requestType
                                           forceCredentialRefresh:YES
                                                     didRetryAuth:YES
                                                       completion:completion];
                return;
            }
            failWithAuthError(preflightError ?: tokenError, cachedError);
        };

        [user getIDTokenForcingRefresh:shouldForceTokenRefresh completion:^(NSString * _Nullable idToken, NSError * _Nullable tokenError) {
            if (!tokenError && idToken.length > 0) {
                callWithToken(idToken);
                return;
            }

            if (tokenError) {
                NSLog(@"PPLAB order request token failed orderId=%@ type=%@ forceRefresh=%d code=%ld", order.orderId, requestType, shouldForceTokenRefresh, (long)tokenError.code);
            } else {
                NSLog(@"PPLAB order request token empty orderId=%@ type=%@ forceRefresh=%d", order.orderId, requestType, shouldForceTokenRefresh);
            }

            if (shouldForceTokenRefresh) {
                FIRUser *currentUser = [FIRAuth auth].currentUser;
                if (currentUser.uid.length > 0 && [currentUser.uid isEqualToString:user.uid]) {
                    [currentUser getIDTokenForcingRefresh:NO completion:^(NSString * _Nullable cachedToken, NSError * _Nullable cachedError) {
                        if (!cachedError && cachedToken.length > 0) {
                            NSLog(@"PPLAB order request cached token fallback orderId=%@ type=%@", order.orderId, requestType);
                            callWithToken(cachedToken);
                            return;
                        }
                        retryOrFail(tokenError, cachedError);
                    }];
                    return;
                }
            }

            retryOrFail(tokenError, nil);
        }];
    };

    NSLog(@"PPLAB order request auth preflight orderId=%@ type=%@ forceRefresh=%d", order.orderId, requestType, forceCredentialRefresh);
    [PPFirebaseSessionBridge ensureFreshAuthSessionForcingRefresh:forceCredentialRefresh completion:^(NSError * _Nullable authError) {
        NSLog(@"PPLAB order request auth result orderId=%@ type=%@ code=%ld", order.orderId, requestType, (long)authError.code);
        if (authError) {
            NSLog(@"PPLAB order request auth fallback orderId=%@ type=%@", order.orderId, requestType);
            fetchTokenAndCall(NO, authError);
            return;
        }

        fetchTokenAndCall(forceCredentialRefresh, nil);
    }];
}

- (void)submitSupportDraft:(PPOrderSupportDraft *)draft
                  forOrder:(PPOrder *)order
                completion:(void (^)(PPOrderSupportRequest * _Nullable request, BOOL deduplicated, NSError * _Nullable error))completion
{
    NSLog(@"PPLAB order request prepare orderId=%@ action=%ld", order.orderId, (long)draft.actionType);
    if (!order.orderId.length) {
        NSError *error = [NSError errorWithDomain:PPOrderSupportErrorDomain
                                             code:400
                                         userInfo:@{NSLocalizedDescriptionKey: kLang(@"order_missing_id")}];
        if (completion) completion(nil, NO, error);
        return;
    }

    NSString *requestType = PPOrderRequestTypeForAction(draft.actionType);
    if (draft.idempotencyKey.length == 0) {
        draft.idempotencyKey = NSUUID.UUID.UUIDString;
    }
    NSMutableDictionary *payload = [@{
        @"orderId": order.orderId ?: @"",
        @"requestType": requestType ?: @"support",
        @"reasonCode": draft.reasonCode ?: @"other",
        @"reasonTitle": draft.reasonTitle ?: @"",
        @"issueCategory": draft.issueCategory ?: @"",
        @"subject": draft.subject ?: @"",
        @"notes": draft.notes ?: @"",
        @"itemIDs": draft.selectedItemIDs ?: @[],
        @"attachments": [[draft.attachments valueForKey:@"dictionaryValue"] isKindOfClass:NSArray.class] ? [draft.attachments valueForKey:@"dictionaryValue"] : @[]
    } mutableCopy];
    if (draft.idempotencyKey.length > 0) {
        payload[@"idempotencyKey"] = draft.idempotencyKey;
    }

    // Race safety: for cancel requests, verify current order status before submitting
    if (draft.actionType == PPOrderCustomerActionTypeCancel) {
        __weak typeof(self) weakSelf = self;
        NSLog(@"PPLAB order cancellation preflight orderId=%@", order.orderId);
        FIRDocumentReference *orderRef = [[[FIRFirestore firestore] collectionWithPath:@"Orders"] documentWithPath:order.orderId];
        [orderRef getDocumentWithCompletion:^(FIRDocumentSnapshot *snapshot, NSError *fetchError) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;

            NSLog(@"PPLAB order cancellation preflight result orderId=%@ code=%ld exists=%d", order.orderId, (long)fetchError.code, snapshot.exists);
            if (fetchError) {
                if (completion) completion(nil, NO, fetchError);
                return;
            }

            PPOrder *freshOrder = [PPOrder orderFromSnapshot:snapshot];
            NSString *blockedReason = [PPOrderManager cancellationBlockedReasonForOrder:freshOrder ?: order];
            NSLog(@"PPLAB order cancellation eligibility orderId=%@ status=%@ allowed=%d", order.orderId, freshOrder.rawStatus, blockedReason == nil);
            if (blockedReason) {
                NSError *stateError = [NSError errorWithDomain:PPOrderSupportErrorDomain
                                                         code:409
                                                     userInfo:@{NSLocalizedDescriptionKey: blockedReason}];
                if (completion) completion(nil, NO, stateError);
                return;
            }

            NSLog(@"PPLAB order cancellation route=callable orderId=%@ fulfillmentVersion=%ld", order.orderId, (long)(freshOrder ?: order).fulfillmentVersion);
            [strongSelf pp_callCreateOrderSupportRequestWithPayload:payload
                                                             draft:draft
                                                             order:order
                                                       requestType:requestType
                                            forceCredentialRefresh:NO
                                                      didRetryAuth:NO
                                                        completion:completion];
        }];
        return;
    }

    [self pp_callCreateOrderSupportRequestWithPayload:payload
                                                draft:draft
                                                order:order
                                          requestType:requestType
                               forceCredentialRefresh:NO
                                         didRetryAuth:NO
                                           completion:completion];
}

- (void)uploadEvidenceImages:(NSArray<UIImage *> *)images
                    forOrder:(PPOrder *)order
             draftIdentifier:(NSString *)draftIdentifier
                    progress:(void (^)(double progress))progress
                  completion:(void (^)(NSArray<PPOrderSupportAttachment *> *attachments, NSError * _Nullable error))completion
{
    if (images.count == 0) {
        if (completion) completion(@[], nil);
        return;
    }
    if (images.count > PPOrderSupportMaxAttachmentCount) {
        NSError *error = [NSError errorWithDomain:PPOrderSupportErrorDomain
                                             code:401
                                         userInfo:@{NSLocalizedDescriptionKey: kLang(@"order_support_too_many_photos")}];
        if (completion) completion(@[], error);
        return;
    }

    NSString *uid = [FIRAuth auth].currentUser.uid ?: @"";
    if (uid.length == 0) {
        NSError *error = [NSError errorWithDomain:PPOrderSupportErrorDomain
                                             code:402
                                         userInfo:@{NSLocalizedDescriptionKey: kLang(@"auth_register_required_subtitle")}];
        if (completion) completion(@[], error);
        return;
    }

    NSString *folderID = draftIdentifier.length > 0 ? draftIdentifier : NSUUID.UUID.UUIDString;
    [PPFirebaseSessionBridge ensureFreshAuthSessionForcingRefresh:NO completion:^(NSError * _Nullable authError) {
        if (authError) {
            NSLog(@"PPLAB order support upload auth preflight failed orderId=%@ code=%ld", order.orderId, (long)authError.code);
            NSError *publicError = [PPFirebaseSessionBridge publicErrorForError:authError
                                                                    fallbackKey:@"order_support_upload_failed"];
            if (completion) completion(@[], publicError);
            return;
        }

        FIRStorageReference *rootRef = [FIRStorage storage].reference;
        NSMutableArray<PPOrderSupportAttachment *> *attachments = [NSMutableArray array];

        __block NSInteger currentIndex = 0;
        __weak typeof(self) weakSelf = self;
        __block void (^uploadNext)(void) = ^{
            if (currentIndex >= (NSInteger)images.count) {
                if (completion) completion(attachments.copy, nil);
                return;
            }

            UIImage *image = images[currentIndex];
            NSData *jpeg = PPOrderCompressedJPEGData(image, PPOrderSupportAttachmentMaxKB);
            if (!jpeg) {
                NSError *error = [NSError errorWithDomain:PPOrderSupportErrorDomain
                                                     code:403
                                                 userInfo:@{NSLocalizedDescriptionKey: kLang(@"order_support_upload_failed")}];
                if (completion) completion(@[], error);
                return;
            }

            NSString *fileName = [NSString stringWithFormat:@"%@.jpg", NSUUID.UUID.UUIDString.lowercaseString];
            NSString *storagePath = [NSString stringWithFormat:@"orderSupport/%@/%@/%@/%@", uid, order.orderId ?: @"unknown_order", folderID, fileName];
            FIRStorageReference *ref = [rootRef child:storagePath];
            FIRStorageMetadata *metadata = [FIRStorageMetadata new];
            metadata.contentType = @"image/jpeg";

            FIRStorageUploadTask *task = [ref putData:jpeg metadata:metadata completion:^(FIRStorageMetadata * _Nullable __unused meta, NSError * _Nullable error) {
                if (error) {
                    NSLog(@"PPLAB order support upload failed orderId=%@ path=%@ domain=%@ code=%ld desc=%@",
                          order.orderId, storagePath, error.domain, (long)error.code, error.localizedDescription);
                    NSError *publicError = [PPFirebaseSessionBridge publicErrorForError:error
                                                                            fallbackKey:@"order_support_upload_failed"];
                    if (completion) completion(@[], publicError);
                    return;
                }

                [ref downloadURLWithCompletion:^(NSURL * _Nullable URL, NSError * _Nullable urlError) {
                    if (urlError || !URL) {
                        NSLog(@"PPLAB order support downloadURL failed orderId=%@ path=%@ domain=%@ code=%ld",
                              order.orderId, storagePath, urlError.domain, (long)urlError.code);
                        NSError *wrapped = urlError
                            ? [PPFirebaseSessionBridge publicErrorForError:urlError fallbackKey:@"order_support_upload_failed"]
                            : [NSError errorWithDomain:PPOrderSupportErrorDomain
                                                  code:404
                                              userInfo:@{NSLocalizedDescriptionKey: kLang(@"order_support_upload_failed")}];
                        if (completion) completion(@[], wrapped);
                        return;
                    }

                    PPOrderSupportAttachment *attachment = [PPOrderSupportAttachment new];
                    attachment.attachmentURL = URL.absoluteString ?: @"";
                    attachment.storagePath = storagePath ?: @"";
                    attachment.mimeType = @"image/jpeg";
                    attachment.fileName = fileName ?: @"evidence.jpg";
                    attachment.sizeBytes = jpeg.length;
                    [attachments addObject:attachment];

                    currentIndex += 1;
                    if (progress) {
                        progress((double)currentIndex / (double)MAX(1, images.count));
                    }
                    uploadNext();
                }];
            }];

            [task observeStatus:FIRStorageTaskStatusProgress handler:^(__unused FIRStorageTaskSnapshot *snapshot) {
                if (!progress) return;
                double base = (double)currentIndex / (double)MAX(1, images.count);
                double partial = snapshot.progress.totalUnitCount > 0
                    ? ((double)snapshot.progress.completedUnitCount / (double)snapshot.progress.totalUnitCount) / (double)MAX(1, images.count)
                    : 0.0;
                progress(MIN(0.99, base + partial));
            }];
            (void)weakSelf;
        };
        uploadNext();
    }];
}

#pragma mark - Fulfillment (Phase 15 — read-only, customer-side)

- (void)fetchFulfillmentOrdersWithIDs:(NSArray<NSString *> *)fulfillmentIDs
                           completion:(void (^)(NSArray<PPFulfillmentOrder *> *orders, NSError * _Nullable error))completion
{
    NSString *requestUID = [FIRAuth auth].currentUser.uid ?: @"";
    if (requestUID.length == 0 || [FIRAuth auth].currentUser.isAnonymous) {
        if (completion) completion(@[], [NSError errorWithDomain:@"PPOrderFulfillment" code:401
            userInfo:@{NSLocalizedDescriptionKey: kLang(@"order_mission_permission_denied")}]);
        return;
    }
    NSMutableOrderedSet<NSString *> *identifiers = [NSMutableOrderedSet orderedSet];
    for (id value in fulfillmentIDs) {
        if ([value isKindOfClass:NSString.class] && [value length] > 0 && ![value containsString:@"/"]) {
            [identifiers addObject:value];
        }
    }
    if (identifiers.count != fulfillmentIDs.count) {
        // Duplicate IDs are harmless, but malformed IDs must not become a silent partial result.
        for (id value in fulfillmentIDs) {
            if (![value isKindOfClass:NSString.class] || [value length] == 0 || [value containsString:@"/"]) {
                if (completion) completion(@[], [NSError errorWithDomain:@"PPOrderFulfillment" code:400
                    userInfo:@{NSLocalizedDescriptionKey: kLang(@"order_mission_fulfillment_load_error")}]);
                return;
            }
        }
    }
    FIRFirestore *db = [FIRFirestore firestore];
    dispatch_group_t group = dispatch_group_create();
    NSMutableDictionary<NSString *, PPFulfillmentOrder *> *results = [NSMutableDictionary dictionary];
    __block NSError *readError = nil;
    for (NSString *fid in identifiers) {
        dispatch_group_enter(group);
        [[[db collectionWithPath:@"FulfillmentOrders"] documentWithPath:fid]
         getDocumentWithCompletion:^(FIRDocumentSnapshot *snap, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                NSString *owner = [snap.data[@"parentUserId"] isKindOfClass:NSString.class]
                    ? snap.data[@"parentUserId"] : snap.data[@"customerID"];
                if (error || !snap.exists || ![owner isEqualToString:requestUID]) {
                    readError = readError ?: error ?: [NSError errorWithDomain:@"PPOrderFulfillment" code:404
                        userInfo:@{NSLocalizedDescriptionKey: kLang(@"order_mission_fulfillment_load_error")}];
                } else {
                    results[fid] = [PPFulfillmentOrder fromDictionary:snap.data fulfillmentID:snap.documentID];
                }
                dispatch_group_leave(group);
            });
        }];
    }
    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        if (![[FIRAuth auth].currentUser.uid isEqualToString:requestUID]) {
            if (completion) completion(@[], [NSError errorWithDomain:@"PPOrderFulfillment" code:401
                userInfo:@{NSLocalizedDescriptionKey: kLang(@"order_mission_permission_denied")}]);
            return;
        }
        NSMutableArray *ordered = [NSMutableArray array];
        for (NSString *fid in identifiers) if (results[fid]) [ordered addObject:results[fid]];
        if (completion) completion(ordered.copy, readError);
    });
}

- (id<FIRListenerRegistration>)observeFulfillmentEventsForFulfillmentID:(NSString *)fulfillmentID
                                                               onChange:(void (^)(NSArray<NSDictionary *> *events, NSError * _Nullable error))onChange
{
    if (!onChange) return nil;
    NSString *listenerUID = [FIRAuth auth].currentUser.uid ?: @"";
    if (fulfillmentID.length == 0 || [fulfillmentID containsString:@"/"] || listenerUID.length == 0 ||
        [FIRAuth auth].currentUser.isAnonymous) {
        onChange(@[], [NSError errorWithDomain:@"PPOrderFulfillment" code:401
            userInfo:@{NSLocalizedDescriptionKey: kLang(@"order_mission_permission_denied")}]);
        return nil;
    }
    FIRFirestore *db = [FIRFirestore firestore];
    FIRQuery *q = [[[[db collectionWithPath:@"FulfillmentOrders"] documentWithPath:fulfillmentID]
                    collectionWithPath:@"events"] queryOrderedByField:@"createdAt" descending:YES];
    q = [q queryLimitedTo:30];
    return [q addSnapshotListener:^(FIRQuerySnapshot *snap, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (![[FIRAuth auth].currentUser.uid isEqualToString:listenerUID]) {
                onChange(@[], [NSError errorWithDomain:@"PPOrderFulfillment" code:401
                    userInfo:@{NSLocalizedDescriptionKey: kLang(@"order_mission_permission_denied")}]);
                return;
            }
            if (error || !snap) {
                onChange(@[], error ?: [NSError errorWithDomain:@"PPOrderFulfillment" code:503
                    userInfo:@{NSLocalizedDescriptionKey: kLang(@"order_mission_fulfillment_load_error")}]);
                return;
            }
            NSMutableArray<NSDictionary *> *events = [NSMutableArray array];
            for (FIRDocumentSnapshot *doc in snap.documents) {
                NSMutableDictionary *entry = [doc.data mutableCopy] ?: [NSMutableDictionary dictionary];
                entry[@"eventId"] = doc.documentID;
                [events addObject:entry.copy];
            }
            onChange(events.copy, nil);
        });
    }];
}

@end
