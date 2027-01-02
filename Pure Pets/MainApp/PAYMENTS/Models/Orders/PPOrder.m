//
//  PPOrder.m
//  Pure Pets
//
//  Production-ready Order Model
//

#import "PPOrder.h"
#import "CountryModel.h"
#import "Language.h"
@import FirebaseFirestore;

static BOOL PPOrderStatusContainsToken(NSString *status, NSString *token);

static NSString *PPOrderTrimmedString(id value)
{
    if ([value isKindOfClass:NSString.class]) {
        return [(NSString *)value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }
    return @"";
}

static double PPOrderRoundMoney(double value)
{
    return isfinite(value) ? round(value * 100.0) / 100.0 : 0.0;
}

static NSString *PPOrderResolvedDefaultCurrencyCode(void)
{
    return @"QAR";
}

static NSString *PPOrderNormalizedStatusString(id value)
{
    NSString *normalized = [[PPOrderTrimmedString(value) lowercaseString] copy];
    if (normalized.length == 0) return @"";
    normalized = [normalized stringByReplacingOccurrencesOfString:@" " withString:@"_"];
    normalized = [normalized stringByReplacingOccurrencesOfString:@"-" withString:@"_"];
    while ([normalized containsString:@"__"]) {
        normalized = [normalized stringByReplacingOccurrencesOfString:@"__" withString:@"_"];
    }
    return normalized;
}

static NSString *PPOrderNormalizedDeliveryStatusString(id value)
{
    NSString *normalized = PPOrderNormalizedStatusString(value);
    if (normalized.length == 0) return @"";

    if (PPOrderStatusContainsToken(normalized, @"cancelled") ||
        PPOrderStatusContainsToken(normalized, @"canceled")) {
        return @"delivery_cancelled";
    }
    if (PPOrderStatusContainsToken(normalized, @"returned_to_store")) {
        return @"returned_to_store";
    }
    if (PPOrderStatusContainsToken(normalized, @"failed") ||
        PPOrderStatusContainsToken(normalized, @"rejected") ||
        PPOrderStatusContainsToken(normalized, @"declined") ||
        PPOrderStatusContainsToken(normalized, @"expired") ||
        PPOrderStatusContainsToken(normalized, @"voided") ||
        PPOrderStatusContainsToken(normalized, @"error")) {
        return @"delivery_failed";
    }
    if (PPOrderStatusContainsToken(normalized, @"completed") ||
        PPOrderStatusContainsToken(normalized, @"fulfilled")) {
        return @"completed";
    }
    if (PPOrderStatusContainsToken(normalized, @"delivered")) {
        return @"delivered";
    }
    if ([normalized isEqualToString:@"payment_pending"] ||
        [normalized isEqualToString:@"payment_confirmed"]) {
        return normalized;
    }
    if ([normalized isEqualToString:@"picked_up"]) {
        return @"picked_up";
    }
    if ([normalized isEqualToString:@"handed_over"]) {
        return @"picked_up";
    }
    if ([normalized isEqualToString:@"in_transit"] ||
        [normalized isEqualToString:@"out_for_delivery"] ||
        PPOrderStatusContainsToken(normalized, @"shipped") ||
        PPOrderStatusContainsToken(normalized, @"shipping")) {
        return @"in_transit";
    }
    if ([normalized isEqualToString:@"delivery_assigned"] ||
        [normalized isEqualToString:@"awaiting_handover"]) {
        return normalized;
    }
    if ([normalized isEqualToString:@"ready_to_ship"] ||
        [normalized isEqualToString:@"ready_for_pickup"] ||
        [normalized isEqualToString:@"delivery_requested"] ||
        [normalized isEqualToString:@"delivery_reassigned"]) {
        return normalized;
    }
    if ([normalized isEqualToString:@"ready_for_delivery"] ||
        [normalized isEqualToString:@"ready"]) {
        return @"ready_for_delivery";
    }
    return @"";
}

static NSString *PPOrderDeliveryStatusFromFulfillmentSummary(NSDictionary *summary)
{
    if (![summary isKindOfClass:NSDictionary.class] || summary.count == 0) {
        return @"";
    }
    NSDictionary *byStatus = [summary[@"byStatus"] isKindOfClass:NSDictionary.class] ? summary[@"byStatus"] : @{};
    NSInteger total = [summary[@"total"] respondsToSelector:@selector(integerValue)]
        ? [summary[@"total"] integerValue]
        : ([summary[@"totalCount"] respondsToSelector:@selector(integerValue)] ? [summary[@"totalCount"] integerValue] : 0);

    NSInteger (^countFor)(NSArray<NSString *> *) = ^NSInteger(NSArray<NSString *> *statuses) {
        NSInteger sum = 0;
        for (NSString *s in statuses) {
            id val = byStatus[s];
            if ([val respondsToSelector:@selector(integerValue)]) {
                sum += [val integerValue];
            } else if ([s isEqualToString:@"new_request"] && [summary[@"pendingCount"] respondsToSelector:@selector(integerValue)]) {
                sum += [summary[@"pendingCount"] integerValue];
            } else if ([s isEqualToString:@"accepted"] && [summary[@"acceptedCount"] respondsToSelector:@selector(integerValue)]) {
                sum += [summary[@"acceptedCount"] integerValue];
            } else if ([s isEqualToString:@"preparing"] && [summary[@"preparingCount"] respondsToSelector:@selector(integerValue)]) {
                sum += [summary[@"preparingCount"] integerValue];
            } else if ([s isEqualToString:@"ready_for_pickup"] && [summary[@"readyForDeliveryCount"] respondsToSelector:@selector(integerValue)]) {
                sum += [summary[@"readyForDeliveryCount"] integerValue];
            } else if ([s isEqualToString:@"in_transit"] && [summary[@"inDeliveryCount"] respondsToSelector:@selector(integerValue)]) {
                sum += [summary[@"inDeliveryCount"] integerValue];
            } else if ([s isEqualToString:@"completed"] && [summary[@"completedCount"] respondsToSelector:@selector(integerValue)]) {
                sum += [summary[@"completedCount"] integerValue];
            } else if ([s isEqualToString:@"cancelled"] && [summary[@"cancelledCount"] respondsToSelector:@selector(integerValue)]) {
                sum += [summary[@"cancelledCount"] integerValue];
            } else if ([s isEqualToString:@"rejected"] && [summary[@"rejectedCount"] respondsToSelector:@selector(integerValue)]) {
                sum += [summary[@"rejectedCount"] integerValue];
            } else if ([s isEqualToString:@"failed"] && [summary[@"failedCount"] respondsToSelector:@selector(integerValue)]) {
                sum += [summary[@"failedCount"] integerValue];
            } else if ([s isEqualToString:@"returned"] && [summary[@"returnedCount"] respondsToSelector:@selector(integerValue)]) {
                sum += [summary[@"returnedCount"] integerValue];
            }
        }
        return sum;
    };

    NSInteger completed = countFor(@[@"completed"]);
    NSInteger cancelled = countFor(@[@"cancelled", @"rejected"]);
    if (completed > 0 && completed + cancelled == total) return @"completed";
    if (total > 0 && cancelled == total) return @"delivery_cancelled";
    if (countFor(@[@"failed"]) > 0) return @"delivery_failed";
    if (countFor(@[@"returned"]) > 0) return @"returned_to_store";
    NSInteger remaining = total - completed - cancelled;
    if (remaining > 0 && countFor(@[@"delivered", @"payment_pending", @"payment_confirmed"]) == remaining) {
        if (countFor(@[@"payment_pending"]) > 0) return @"payment_pending";
        if (countFor(@[@"payment_confirmed"]) > 0) return @"payment_confirmed";
        return @"delivered";
    }
    if (countFor(@[@"in_transit"]) > 0) return @"in_transit";
    if (countFor(@[@"handed_over"]) > 0) return @"picked_up";
    if (countFor(@[@"awaiting_handover"]) > 0) return @"awaiting_handover";
    if (countFor(@[@"delivery_assigned"]) > 0) return @"delivery_assigned";
    if (countFor(@[@"delivery_requested"]) > 0) return @"delivery_requested";
    if (countFor(@[@"ready_for_pickup"]) > 0) return @"ready_to_ship";

    return @"";
}

static NSString *PPOrderParentStatusFromFulfillmentSummary(NSDictionary *summary)
{
    if (![summary isKindOfClass:NSDictionary.class] || summary.count == 0) {
        return @"pending";
    }
    NSDictionary *byStatus = [summary[@"byStatus"] isKindOfClass:NSDictionary.class] ? summary[@"byStatus"] : @{};
    NSInteger total = [summary[@"total"] respondsToSelector:@selector(integerValue)]
        ? [summary[@"total"] integerValue]
        : ([summary[@"totalCount"] respondsToSelector:@selector(integerValue)] ? [summary[@"totalCount"] integerValue] : 0);
    if (total <= 0) return @"pending";

    NSInteger (^countFor)(NSArray<NSString *> *) = ^NSInteger(NSArray<NSString *> *statuses) {
        NSInteger sum = 0;
        for (NSString *s in statuses) {
            id val = byStatus[s];
            if ([val respondsToSelector:@selector(integerValue)]) {
                sum += [val integerValue];
            } else if ([s isEqualToString:@"new_request"] && [summary[@"pendingCount"] respondsToSelector:@selector(integerValue)]) {
                sum += [summary[@"pendingCount"] integerValue];
            } else if ([s isEqualToString:@"accepted"] && [summary[@"acceptedCount"] respondsToSelector:@selector(integerValue)]) {
                sum += [summary[@"acceptedCount"] integerValue];
            } else if ([s isEqualToString:@"preparing"] && [summary[@"preparingCount"] respondsToSelector:@selector(integerValue)]) {
                sum += [summary[@"preparingCount"] integerValue];
            } else if ([s isEqualToString:@"ready_for_pickup"] && [summary[@"readyForDeliveryCount"] respondsToSelector:@selector(integerValue)]) {
                sum += [summary[@"readyForDeliveryCount"] integerValue];
            } else if ([s isEqualToString:@"in_transit"] && [summary[@"inDeliveryCount"] respondsToSelector:@selector(integerValue)]) {
                sum += [summary[@"inDeliveryCount"] integerValue];
            } else if ([s isEqualToString:@"completed"] && [summary[@"completedCount"] respondsToSelector:@selector(integerValue)]) {
                sum += [summary[@"completedCount"] integerValue];
            } else if ([s isEqualToString:@"cancelled"] && [summary[@"cancelledCount"] respondsToSelector:@selector(integerValue)]) {
                sum += [summary[@"cancelledCount"] integerValue];
            } else if ([s isEqualToString:@"rejected"] && [summary[@"rejectedCount"] respondsToSelector:@selector(integerValue)]) {
                sum += [summary[@"rejectedCount"] integerValue];
            } else if ([s isEqualToString:@"failed"] && [summary[@"failedCount"] respondsToSelector:@selector(integerValue)]) {
                sum += [summary[@"failedCount"] integerValue];
            } else if ([s isEqualToString:@"returned"] && [summary[@"returnedCount"] respondsToSelector:@selector(integerValue)]) {
                sum += [summary[@"returnedCount"] integerValue];
            }
        }
        return sum;
    };

    NSInteger pending = countFor(@[@"new_request"]);
    NSInteger processing = countFor(@[@"accepted", @"preparing"]);
    NSInteger ready = countFor(@[@"ready_for_pickup", @"delivery_requested"]);
    NSInteger delivery = countFor(@[@"delivery_assigned", @"awaiting_handover", @"handed_over", @"in_transit"]);
    NSInteger delivered = countFor(@[@"delivered", @"payment_pending", @"payment_confirmed"]);
    NSInteger completed = countFor(@[@"completed"]);
    NSInteger cancelled = countFor(@[@"cancelled", @"rejected"]);
    NSInteger failed = countFor(@[@"failed", @"returned"]);

    if (completed > 0 && completed + cancelled == total) return @"completed";
    if (cancelled == total) return @"cancelled";
    if (failed > 0) return @"failed";
    if (delivered > 0 && delivered + completed + cancelled == total) return @"delivered";
    if (delivery > 0) return @"in_transit";
    if (ready > 0) return @"ready";
    if (processing > 0) return @"processing";
    if (pending == total) return @"pending";
    return @"processing";
}

static BOOL PPOrderStatusContainsToken(NSString *status, NSString *token)
{
    if (status.length == 0 || token.length == 0) return NO;
    if ([status isEqualToString:token]) return YES;
    NSString *wrapped = [NSString stringWithFormat:@"_%@_", status];
    return [wrapped containsString:[NSString stringWithFormat:@"_%@_", token]] || [status containsString:token];
}

static BOOL PPOrderStatusExplicitlyIndicatesCapturedPayment(NSString *status)
{
    if (status.length == 0) return NO;
    static NSSet<NSString *> *capturedStatuses;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        capturedStatuses = [NSSet setWithArray:@[
            @"paid", @"captured", @"success", @"succeeded", @"approved", @"verified",
            @"payment_paid", @"payment_captured", @"payment_success", @"payment_succeeded",
            @"payment_approved", @"payment_verified"
        ]];
    });
    return [capturedStatuses containsObject:status];
}

static PPOrderStatus PPOrderStatusFromRawValue(id value)
{
    if ([value isKindOfClass:NSString.class]) {
        NSString *normalized = PPOrderNormalizedStatusString(value);
        if (PPOrderStatusContainsToken(normalized, @"abandoned")) {
            return PPOrderStatusAbandoned;
        }
        if (PPOrderStatusContainsToken(normalized, @"cancelled") || PPOrderStatusContainsToken(normalized, @"canceled")) {
            return PPOrderStatusCancelled;
        }
        if (PPOrderStatusContainsToken(normalized, @"failed") ||
            PPOrderStatusContainsToken(normalized, @"rejected") ||
            PPOrderStatusContainsToken(normalized, @"error") ||
            PPOrderStatusContainsToken(normalized, @"declined") ||
            PPOrderStatusContainsToken(normalized, @"returned_to_store") ||
            PPOrderStatusContainsToken(normalized, @"returned")) {
            return PPOrderStatusFailed;
        }
        if (PPOrderStatusExplicitlyIndicatesCapturedPayment(normalized)) {
            return PPOrderStatusPaid;
        }
    }
    return PPOrderStatusPending;
}

static NSString *PPOrderNormalizedPaymentMethodString(id value, id fallbackProvider)
{
    NSString *raw = PPOrderTrimmedString(value).lowercaseString;
    if (raw.length == 0) raw = PPOrderTrimmedString(fallbackProvider).lowercaseString;
    if ([raw containsString:@"cash"] || [raw containsString:@"cod"]) return @"cash";
    if ([raw containsString:@"qib"] || [raw containsString:@"card"] || [raw containsString:@"online"]) return @"qib";
    if ([raw containsString:@"apple"]) return @"apple_pay";
    return @"qib";
}

static NSString *PPOrderNormalizedPaymentStatusString(id value, id paymentMethodId, id legacyStatus, id transactionId, id paidAt, id paymentCollectedAt)
{
    (void)transactionId;
    NSString *raw = PPOrderTrimmedString(value).lowercaseString;
    NSString *normalizedMethod = PPOrderNormalizedPaymentMethodString(paymentMethodId, nil);

    if (PPOrderStatusExplicitlyIndicatesCapturedPayment(PPOrderNormalizedStatusString(raw))) {
        return @"paid";
    }

    if ([raw containsString:@"failed"] || [raw containsString:@"declined"] || [raw containsString:@"rejected"] || [raw containsString:@"error"]) {
        return @"failed";
    }
    
    if ([raw containsString:@"cancel"] || [raw containsString:@"abandoned"]) {
        return @"cancelled";
    }

    if (paidAt != nil || paymentCollectedAt != nil) return @"paid";

    NSString *legacyRaw = PPOrderNormalizedStatusString(legacyStatus);
    if ([legacyRaw isEqualToString:@"paid"] || [legacyRaw isEqualToString:@"completed"]) {
        return @"paid";
    }

    if ([normalizedMethod isEqualToString:@"cash"]) {
        return @"pending_collection";
    }

    return @"pending";
}

static NSString *PPOrderCanonicalV1PaymentStatusString(id value, id paymentMethodId)
{
    NSString *raw = PPOrderNormalizedStatusString(value);
    static NSSet<NSString *> *canonicalStatuses;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        canonicalStatuses = [NSSet setWithArray:@[@"pending", @"pending_collection", @"paid", @"failed", @"cancelled"]];
    });
    if ([canonicalStatuses containsObject:raw]) return raw;
    return [PPOrderNormalizedPaymentMethodString(paymentMethodId, nil) isEqualToString:@"cash"]
        ? @"pending_collection"
        : @"pending";
}

static NSString *PPOrderNormalizedVerificationStatusString(id value, id paymentMethodId, id transactionId)
{
    (void)transactionId;
    NSString *raw = PPOrderTrimmedString(value).lowercaseString;
    NSString *normalizedMethod = PPOrderNormalizedPaymentMethodString(paymentMethodId, nil);

    if ([raw isEqualToString:@"verified"] ||
        [raw isEqualToString:@"success"] ||
        [raw isEqualToString:@"succeeded"] ||
        [raw isEqualToString:@"approved"] ||
        [raw isEqualToString:@"payment_verified"] ||
        [raw isEqualToString:@"payment_success"] ||
        [raw isEqualToString:@"payment_succeeded"] ||
        [raw isEqualToString:@"payment_approved"]) {
        return @"verified";
    }

    if ([raw containsString:@"failed"] || [raw containsString:@"error"] || [raw containsString:@"rejected"]) {
        return @"failed";
    }

    if ([normalizedMethod isEqualToString:@"cash"]) {
        return @"not_applicable";
    }

    return @"pending";
}

/// A QIB hosted-session binding is concrete evidence that a pending order is a
/// payment attempt, not an order that has reached provider fulfillment. Keep
/// this narrower than `paymentMethodId == qib`: older documents normalize an
/// omitted method to QIB for compatibility.
static BOOL PPOrderHasActiveQIBCheckoutBinding(PPOrder *order)
{
    if (!order || [order isCashOnDelivery] || [order hasCapturedPayment]) return NO;
    BOOL usesQIB = [order.paymentMethodId isEqualToString:@"qib"] ||
        [order.paymentProvider.lowercaseString containsString:@"qib"];
    if (!usesQIB) return NO;
    // createPendingOrder locks provider activation before a hosted session exists.
    return [order.providerActivationStatus isEqualToString:@"payment_pending"] ||
        order.qibSessionId.length > 0 || order.paymentAttemptId.length > 0;
}

static BOOL PPOrderIsUncapturedQIBCheckoutPending(PPOrder *order)
{
    if (!PPOrderHasActiveQIBCheckoutBinding(order)) return NO;
    NSString *raw = PPOrderNormalizedStatusString(order.rawStatus);
    return [order.paymentStatus isEqualToString:@"pending"] &&
        (PPOrderStatusContainsToken(raw, @"pending") ||
         PPOrderStatusContainsToken(raw, @"created") ||
         PPOrderStatusContainsToken(raw, @"waiting"));
}

static BOOL PPOrderIsUncapturedQIBCheckoutFailure(PPOrder *order)
{
    if (!PPOrderHasActiveQIBCheckoutBinding(order)) return NO;
    NSString *raw = PPOrderNormalizedStatusString(order.rawStatus);
    return [order.paymentStatus isEqualToString:@"failed"] ||
        [order.verificationStatus isEqualToString:@"failed"] ||
        PPOrderStatusContainsToken(raw, @"failed") ||
        PPOrderStatusContainsToken(raw, @"declined") ||
        PPOrderStatusContainsToken(raw, @"rejected") ||
        PPOrderStatusContainsToken(raw, @"error");
}

static BOOL PPOrderIsUncapturedQIBCheckoutCancellation(PPOrder *order)
{
    if (!order || [order isCashOnDelivery] || [order hasCapturedPayment]) return NO;
    BOOL usesQIB = [order.paymentMethodId isEqualToString:@"qib"] ||
        [order.paymentProvider.lowercaseString containsString:@"qib"];
    if (!usesQIB) return NO;
    NSString *raw = PPOrderNormalizedStatusString(order.rawStatus);
    return [order.paymentStatus isEqualToString:@"cancelled"] ||
        PPOrderStatusContainsToken(raw, @"abandoned");
}

@implementation PPOrder

+ (nullable instancetype)orderFromSnapshot:(FIRDocumentSnapshot *)snapshot
{
    if (!snapshot || !snapshot.exists || ![snapshot.data isKindOfClass:NSDictionary.class]) {
        return nil;
    }
    return [self orderFromDictionary:snapshot.data documentID:snapshot.documentID];
}

+ (instancetype)orderFromDictionary:(NSDictionary *)data documentID:(NSString *)documentID
{
    if (![data isKindOfClass:NSDictionary.class]) return nil;
    PPOrder *order = [[PPOrder alloc] init];

    order.orderId = documentID ?: PPOrderTrimmedString(data[@"orderId"]);
    order.orderNumber = PPOrderTrimmedString(data[@"orderNumber"]);
    order.userId = PPOrderTrimmedString(data[@"userId"]);

    order.rawStatus = PPOrderTrimmedString(data[@"status"]);
    order.status = PPOrderStatusFromRawValue(data[@"status"]);
    if (order.rawStatus.length == 0) {
        if (order.status == PPOrderStatusPaid) order.rawStatus = @"paid";
        else if (order.status == PPOrderStatusFailed) order.rawStatus = @"failed";
        else order.rawStatus = @"pending";
    }

    double amount = [data[@"amount"] respondsToSelector:@selector(doubleValue)] ? PPOrderRoundMoney([data[@"amount"] doubleValue]) : 0.0;
    double shippingFee = [data[@"shippingFee"] respondsToSelector:@selector(doubleValue)] ? PPOrderRoundMoney([data[@"shippingFee"] doubleValue]) : 0.0;
    double totalAmount = [data[@"totalAmount"] respondsToSelector:@selector(doubleValue)] ? PPOrderRoundMoney([data[@"totalAmount"] doubleValue]) : 0.0;
    if (totalAmount <= 0.0 && amount > 0.0) totalAmount = PPOrderRoundMoney(amount + MAX(0.0, shippingFee));
    if (amount <= 0.0 && totalAmount > 0.0) amount = totalAmount;
    order.amount = MAX(0.0, amount);
    order.shippingFee = MAX(0.0, shippingFee);
    order.totalAmount = MAX(0.0, totalAmount);
    NSDictionary *review = [data[@"itemReview"] isKindOfClass:NSDictionary.class] ? data[@"itemReview"] : nil;
    if ([review[@"revisedTotal"] isKindOfClass:NSNumber.class] &&
        [review[@"revisedSubtotal"] isKindOfClass:NSNumber.class] &&
        [review[@"revisedShippingFee"] isKindOfClass:NSNumber.class] &&
        [review[@"changes"] isKindOfClass:NSArray.class]) {
        order.itemReview = review;
    }
    order.reviewRefundStatus = PPOrderTrimmedString(data[@"refundSettlementStatus"]);
    if (!order.reviewRefundStatus.length) order.reviewRefundStatus = PPOrderTrimmedString(data[@"refundStatus"]);
    order.refundRequired = [data[@"refundRequired"] isEqual:@YES];
    order.refundReasonCode = PPOrderTrimmedString(data[@"refundReasonCode"]);
    order.reviewSettledAmount = [data[@"refundSettledAmount"] isKindOfClass:NSNumber.class]
        ? MAX(0.0, [data[@"refundSettledAmount"] doubleValue]) : 0;
    order.reservedRefundAmount = [data[@"refundReservedAmount"] isKindOfClass:NSNumber.class]
        ? MAX(0.0, [data[@"refundReservedAmount"] doubleValue]) : 0;

    NSString *currency = PPOrderTrimmedString(data[@"currency"]);
    order.currency = currency.length > 0 ? currency : PPOrderResolvedDefaultCurrencyCode();

    // Parse authority before money normalization so Fulfillment V1 never
    // inherits paid state from legacy status/timestamp evidence.
    order.fulfillmentVersion = [data[@"fulfillmentVersion"] respondsToSelector:@selector(integerValue)]
        ? [data[@"fulfillmentVersion"] integerValue]
        : 0;

    order.paymentMethodId = [self normalizedPaymentMethodFromRawValue:data[@"paymentMethodId"]
                                                             provider:data[@"paymentProvider"]];
    order.paymentStatus = order.fulfillmentVersion == 1
        ? PPOrderCanonicalV1PaymentStatusString(data[@"paymentStatus"], order.paymentMethodId)
        : [self normalizedPaymentStatusFromRawValue:data[@"paymentStatus"]
                                     paymentMethod:order.paymentMethodId
                                            status:data[@"status"]
                                       transaction:data[@"transactionId"]
                                            paidAt:data[@"paidAt"]
                                paymentCollectedAt:data[@"paymentCollectedAt"]];
    order.paymentProvider = PPOrderTrimmedString(data[@"paymentProvider"]);
    order.providerActivationStatus = PPOrderNormalizedStatusString(data[@"providerActivationStatus"]);
    order.verificationStatus = [self normalizedVerificationStatusFromRawValue:data[@"verificationStatus"]
                                                                paymentMethod:order.paymentMethodId
                                                                  transaction:data[@"transactionId"]];

    order.transactionId = PPOrderTrimmedString(data[@"transactionId"]);
    order.qibSessionId = PPOrderTrimmedString(data[@"qibSessionId"]);
    order.paymentAttemptId = PPOrderTrimmedString(data[@"paymentAttemptId"]);
    if ([data[@"paymentResponse"] isKindOfClass:NSDictionary.class]) {
        order.paymentResponse = data[@"paymentResponse"];
    }

    if ([data[@"items"] isKindOfClass:NSArray.class]) {
        order.items = data[@"items"];
    } else {
        order.items = @[];
    }

    order.shippingAddressId = PPOrderTrimmedString(data[@"shippingAddressId"]);
    if ([data[@"shippingAddressSnapshot"] isKindOfClass:NSDictionary.class]) {
        order.shippingAddressSnapshot = data[@"shippingAddressSnapshot"];
    }

    order.failureReason = PPOrderTrimmedString(data[@"failureReason"]);

    order.createdAt = [self parseDateFromValue:data[@"createdAt"]];
    order.updatedAt = [self parseDateFromValue:data[@"updatedAt"]];
    order.statusUpdatedAt = [self parseDateFromValue:data[@"statusUpdatedAt"]];
    order.paidAt = [self parseDateFromValue:data[@"paidAt"]];
    order.processedAt = [self parseDateFromValue:data[@"processedAt"]];
    order.readyAt = [self parseDateFromValue:data[@"readyAt"]];
    order.readyToShipAt = [self parseDateFromValue:data[@"readyToShipAt"]];
    order.deliveryRequestedAt = [self parseDateFromValue:data[@"deliveryRequestedAt"]];
    order.deliveryAcceptedAt = [self parseDateFromValue:data[@"deliveryAcceptedAt"]];
    order.pickedUpAt = [self parseDateFromValue:data[@"pickedUpAt"]];
    order.inTransitAt = [self parseDateFromValue:data[@"inTransitAt"]];
    order.shippedAt = [self parseDateFromValue:data[@"shippedAt"]];
    order.deliveredAt = [self parseDateFromValue:data[@"deliveredAt"]];
    order.deliveryAddressLockedAt = [self parseDateFromValue:data[@"deliveryAddressLockedAt"]];
    order.paymentPendingAt = [self parseDateFromValue:data[@"paymentPendingAt"]];
    order.paymentConfirmedAt = [self parseDateFromValue:data[@"paymentConfirmedAt"]];
    order.completedAt = [self parseDateFromValue:data[@"completedAt"]];
    order.deliveryFailedAt = [self parseDateFromValue:data[@"deliveryFailedAt"]];
    order.returnedToStoreAt = [self parseDateFromValue:data[@"returnedToStoreAt"]];
    order.cancelledAt = [self parseDateFromValue:data[@"cancelledAt"] ?: data[@"canceledAt"]];
    order.paymentCollectedAt = [self parseDateFromValue:data[@"paymentCollectedAt"]];
    order.estimatedDeliveryAt = [self parseDateFromValue:data[@"estimatedDeliveryAt"]];

    order.deliveryStatus = PPOrderTrimmedString(data[@"deliveryStatus"]);
    order.deliveryUserId = PPOrderTrimmedString(data[@"deliveryUserId"] ?: data[@"deliveryAssignedDriverUid"] ?: data[@"assignedDriverUid"] ?: data[@"deliveryUid"]);
    order.deliveryOtp = PPOrderTrimmedString(data[@"deliveryOtp"] ?: data[@"customerOtp"] ?: data[@"expectedOtp"] ?: data[@"otp"]);
    order.deliveryDriverName = PPOrderTrimmedString(data[@"deliveryDriverName"] ?: data[@"deliveryUserName"] ?: data[@"driverName"] ?: data[@"courierName"]);
    order.deliveryDriverPhone = PPOrderTrimmedString(data[@"deliveryDriverPhone"] ?: data[@"deliveryUserPhone"] ?: data[@"driverPhone"] ?: data[@"courierPhone"]);
    NSString *rawDriverAvatarURL = PPOrderTrimmedString(
        data[@"deliveryDriverAvatarURL"]
            ?: data[@"deliveryDriverPhotoURL"]
            ?: data[@"deliveryUserPhotoURL"]
            ?: data[@"deliveryDriverPhoto"]
            ?: data[@"deliveryUserImageUrl"]
            ?: data[@"driverPhotoURL"]
            ?: data[@"driverAvatarURL"]
    );
    NSURL *parsedDriverAvatarURL = rawDriverAvatarURL.length > 0 ? [NSURL URLWithString:rawDriverAvatarURL] : nil;
    NSString *driverAvatarScheme = parsedDriverAvatarURL.scheme.lowercaseString;
    if ([driverAvatarScheme isEqualToString:@"https"] || [driverAvatarScheme isEqualToString:@"http"]) {
        order.deliveryDriverAvatarURL = rawDriverAvatarURL;
    }
    if ((order.deliveryUserId.length == 0 || order.deliveryDriverName.length == 0 || order.deliveryDriverPhone.length == 0) &&
        [data[@"deliveryAssignmentsByFulfillment"] isKindOfClass:NSDictionary.class]) {
        NSDictionary *assignments = data[@"deliveryAssignmentsByFulfillment"];
        if (assignments.count == 1) {
            id entry = assignments.allValues.firstObject;
            if ([entry isKindOfClass:NSDictionary.class]) {
                if (order.deliveryUserId.length == 0) {
                    order.deliveryUserId = PPOrderTrimmedString(entry[@"deliveryUserId"] ?: entry[@"assignedDriverUid"]);
                }
                if (order.deliveryDriverName.length == 0) {
                    order.deliveryDriverName = PPOrderTrimmedString(entry[@"deliveryUserName"] ?: entry[@"deliveryDriverName"] ?: entry[@"assignedDriverName"]);
                }
                if (order.deliveryDriverPhone.length == 0) {
                    order.deliveryDriverPhone = PPOrderTrimmedString(entry[@"deliveryUserPhone"] ?: entry[@"deliveryDriverPhone"]);
                }
            }
        }
    }
    order.deliveryCompanyName = PPOrderTrimmedString(data[@"deliveryCompanyName"] ?: data[@"companyName"] ?: data[@"carrierName"]);
    NSLog(@"PPLAB PPOrder parse start | orderId=%@ rawStatus=%@ deliveryStatus=%@ fulfillmentVersion=%@",
          order.orderId ?: @"",
          order.rawStatus ?: @"",
          order.deliveryStatus ?: @"",
          data[@"fulfillmentVersion"] ?: @"");

    // Per-owner fulfillment fields (Phase 15 — additive, backward-compatible)
    if ([data[@"fulfillmentOrderIDs"] isKindOfClass:NSArray.class]) {
        order.fulfillmentOrderIDs = data[@"fulfillmentOrderIDs"];
    } else {
        order.fulfillmentOrderIDs = @[];
    }
    if ([data[@"fulfillmentSummary"] isKindOfClass:NSDictionary.class]) {
        order.fulfillmentSummary = data[@"fulfillmentSummary"];
    } else {
        order.fulfillmentSummary = @{};
    }

    return order;
}

- (BOOL)hasFulfillmentOrders
{
    return self.fulfillmentOrderIDs.count > 0;
}

- (NSDictionary<NSString *, id> *)exportToDictionary
{
    NSString *statusString = @"pending";
    if (self.rawStatus.length > 0) {
        statusString = self.rawStatus;
    } else {
        if (self.status == PPOrderStatusPaid) statusString = @"paid";
        else if (self.status == PPOrderStatusFailed) statusString = @"failed";
        else if (self.status == PPOrderStatusCancelled) statusString = @"cancelled";
        else if (self.status == PPOrderStatusAbandoned) statusString = @"abandoned";
    }

    NSMutableDictionary *dict = [@{
        @"orderId": self.orderId ?: @"",
        @"orderNumber": self.orderNumber.length > 0 ? self.orderNumber : [self displayOrderReference],
        @"userId": self.userId ?: @"",
        @"status": statusString,
        @"deliveryStatus": self.deliveryStatus.length > 0 ? self.deliveryStatus : [self effectiveDeliveryStatus],
        @"amount": @(self.amount),
        @"shippingFee": @(MAX(0.0, self.shippingFee)),
        @"totalAmount": @(self.totalAmount),
        @"currency": self.currency ?: PPOrderResolvedDefaultCurrencyCode(),
        @"paymentMethodId": self.paymentMethodId.length > 0 ? self.paymentMethodId : @"qib",
        @"paymentStatus": self.paymentStatus.length > 0 ? self.paymentStatus : ([self isCashOnDelivery] ? @"pending_collection" : @"pending"),
        @"paymentProvider": self.paymentProvider ?: @"QIB",
        @"verificationStatus": self.verificationStatus.length > 0 ? self.verificationStatus : ([self isCashOnDelivery] ? @"not_applicable" : @"pending"),
        @"items": self.items ?: @[],
        @"shippingAddressId": self.shippingAddressId ?: @"",
        @"shippingAddressSnapshot": self.shippingAddressSnapshot ?: @{},
        @"createdAt": self.createdAt ?: [FIRTimestamp timestamp],
        @"updatedAt": self.updatedAt ?: [FIRTimestamp timestamp],
        @"statusUpdatedAt": self.statusUpdatedAt ?: [FIRTimestamp timestamp],
        @"paidAt": self.paidAt ?: [NSNull null],
        @"paymentCollectedAt": self.paymentCollectedAt ?: [NSNull null],
        @"transactionId": self.transactionId ?: @"",
        @"qibSessionId": self.qibSessionId ?: @"",
        @"paymentAttemptId": self.paymentAttemptId ?: @"",
        @"paymentResponse": self.paymentResponse ?: @{},
        @"failureReason": self.failureReason ?: @"",
        @"fulfillmentVersion": @(self.fulfillmentVersion),
        @"fulfillmentOrderIDs": self.fulfillmentOrderIDs ?: @[],
        @"fulfillmentSummary": self.fulfillmentSummary ?: @{}
    } mutableCopy];
    if (self.providerActivationStatus.length) dict[@"providerActivationStatus"] = self.providerActivationStatus;
    if (self.itemReview) dict[@"itemReview"] = self.itemReview;
    if (self.reviewRefundStatus.length) dict[@"refundSettlementStatus"] = self.reviewRefundStatus;
    dict[@"refundSettledAmount"] = @(self.reviewSettledAmount);
    dict[@"refundReservedAmount"] = @(self.reservedRefundAmount);
    dict[@"refundRequired"] = @(self.refundRequired);
    if (self.refundReasonCode.length) dict[@"refundReasonCode"] = self.refundReasonCode;

    if (self.deliveryUserId.length > 0) dict[@"deliveryUserId"] = self.deliveryUserId;
    if (self.deliveryOtp.length > 0) dict[@"deliveryOtp"] = self.deliveryOtp;
    if (self.deliveryDriverName.length > 0) dict[@"deliveryDriverName"] = self.deliveryDriverName;
    if (self.deliveryDriverPhone.length > 0) dict[@"deliveryDriverPhone"] = self.deliveryDriverPhone;
    if (self.deliveryDriverAvatarURL.length > 0) dict[@"deliveryDriverAvatarURL"] = self.deliveryDriverAvatarURL;
    if (self.deliveryCompanyName.length > 0) dict[@"deliveryCompanyName"] = self.deliveryCompanyName;

    return dict.copy;
}

- (NSDictionary *)firestoreData
{
    return [self exportToDictionary];
}

- (BOOL)hasCapturedPayment
{
    if ([self.paymentStatus isEqualToString:@"paid"]) return YES;
    if (self.fulfillmentVersion == 1) return NO;
    if (self.paidAt != nil) return YES;
    
    NSString *raw = self.rawStatus.lowercaseString;
    if (PPOrderStatusExplicitlyIndicatesCapturedPayment(PPOrderNormalizedStatusString(raw))) {
        return YES;
    }
    return NO;
}

- (BOOL)isCashOnDelivery
{
    return [self.paymentMethodId isEqualToString:@"cash"];
}

- (BOOL)requiresPostDeliveryPaymentConfirmation
{
    return [self isCashOnDelivery] && ![self hasCapturedPayment];
}

- (NSString *)displayOrderReference
{
    if (self.orderNumber.length > 0) {
        return self.orderNumber;
    }
    if (self.orderId.length > 0) {
        return [self.orderId substringToIndex:MIN((NSUInteger)8, self.orderId.length)];
    }
    return @"—";
}

- (NSString *)effectiveDeliveryStatus
{
    NSString *explicitStatus = PPOrderNormalizedDeliveryStatusString(self.deliveryStatus);
    if (explicitStatus.length > 0) {
        return explicitStatus;
    }

    NSString *raw = PPOrderNormalizedStatusString(self.rawStatus);
    if (PPOrderStatusContainsToken(raw, @"cancelled") ||
        PPOrderStatusContainsToken(raw, @"canceled")) {
        return @"delivery_cancelled";
    }

    if (self.fulfillmentVersion == 1 && [self.fulfillmentSummary isKindOfClass:NSDictionary.class] && self.fulfillmentSummary.count > 0) {
        NSString *derived = PPOrderDeliveryStatusFromFulfillmentSummary(self.fulfillmentSummary);
        if (derived.length > 0) {
            return derived;
        }
        return @"preparing_for_shipment";
    }

    if (PPOrderStatusContainsToken(raw, @"returned_to_store")) {
        return @"returned_to_store";
    }
    if (PPOrderStatusContainsToken(raw, @"failed") ||
        PPOrderStatusContainsToken(raw, @"rejected") ||
        PPOrderStatusContainsToken(raw, @"declined") ||
        PPOrderStatusContainsToken(raw, @"expired") ||
        PPOrderStatusContainsToken(raw, @"voided") ||
        PPOrderStatusContainsToken(raw, @"error")) {
        return @"delivery_failed";
    }
    if (PPOrderStatusContainsToken(raw, @"completed") ||
        PPOrderStatusContainsToken(raw, @"fulfilled")) {
        return @"completed";
    }
    if (PPOrderStatusContainsToken(raw, @"delivered")) {
        return [self requiresPostDeliveryPaymentConfirmation] ? @"payment_pending" : @"delivered";
    }
    if (PPOrderStatusContainsToken(raw, @"shipped") ||
        PPOrderStatusContainsToken(raw, @"shipping") ||
        PPOrderStatusContainsToken(raw, @"out_for_delivery") ||
        PPOrderStatusContainsToken(raw, @"in_transit")) {
        return self.inTransitAt ? @"in_transit" : @"picked_up";
    }
    if (PPOrderStatusContainsToken(raw, @"ready")) {
        return (self.deliveryUserId.length > 0 || self.deliveryAcceptedAt != nil)
            ? @"awaiting_handover"
            : @"delivery_requested";
    }
    if (PPOrderStatusContainsToken(raw, @"packed")) {
        return @"ready_to_ship";
    }
    if (PPOrderStatusContainsToken(raw, @"processing") ||
        PPOrderStatusContainsToken(raw, @"preparing") ||
        PPOrderStatusContainsToken(raw, @"confirmed") ||
        PPOrderStatusContainsToken(raw, @"paid") ||
        PPOrderStatusContainsToken(raw, @"success") ||
        PPOrderStatusContainsToken(raw, @"approved") ||
        PPOrderStatusContainsToken(raw, @"verified")) {
        return @"preparing_for_shipment";
    }

    if (self.status == PPOrderStatusFailed || self.status == PPOrderStatusCancelled || self.status == PPOrderStatusAbandoned) {
        return @"delivery_failed";
    }
    return @"preparing_for_shipment";
}

// Count each parcel exactly once. A COD payment transition or completion
// changes the child state without undoing an earlier delivery.
- (NSInteger)customerParcelCount
{
    NSDictionary *summary = self.fulfillmentSummary;
    id total = summary[@"total"] ?: summary[@"totalCount"];
    NSInteger count = [total respondsToSelector:@selector(integerValue)] ? [total integerValue] : 0;
    return MAX(count, (NSInteger)self.fulfillmentOrderIDs.count);
}

- (NSInteger)parcelCountInStates:(NSArray<NSString *> *)states
{
    NSDictionary *counts = self.fulfillmentSummary[@"byStatus"];
    if (![counts isKindOfClass:NSDictionary.class]) return 0;
    NSInteger count = 0;
    for (NSString *key in states) {
        id value = counts[key];
        if ([value isKindOfClass:NSNumber.class]) count += MAX(0, [value integerValue]);
    }
    return count;
}

- (NSInteger)customerArrivedParcelCount
{
    return [self parcelCountInStates:@[@"delivered", @"payment_pending", @"payment_confirmed", @"completed"]];
}

- (BOOL)hasOpenParcels
{
    NSInteger exceptions = [self parcelCountInStates:@[@"cancelled", @"rejected", @"returned", @"failed"]];
    return self.customerArrivedParcelCount + exceptions < self.customerParcelCount;
}

- (NSString *)partialDeliveryTitle
{
    return [NSString stringWithFormat:kLang(@"order_parcels_delivered_format"),
            (long)self.customerArrivedParcelCount, (long)self.customerParcelCount];
}

- (double)customerDisplayTotal
{
    id revised = self.itemReview[@"revisedTotal"];
    if ([revised isKindOfClass:NSNumber.class]) return MAX(0, PPOrderRoundMoney([revised doubleValue]));
    return self.totalAmount > 0 ? self.totalAmount : MAX(0, self.amount) + MAX(0, self.shippingFee);
}

- (double)reviewRefundDue
{
    id due = self.itemReview[@"refundDue"];
    return [due isKindOfClass:NSNumber.class] ? MAX(0, PPOrderRoundMoney([due doubleValue])) : 0;
}

- (double)reviewRefundRemaining
{
    return MAX(0, PPOrderRoundMoney(self.reviewRefundDue - MAX(0, self.reviewSettledAmount)));
}

- (NSString *)reviewRefundTextWithFormatter:(NSString *(^)(double))format
{
    BOOL fullReturn = self.refundRequired && ([self.refundReasonCode isEqual:@"return"] ||
        [@[@"cancelled", @"canceled"] containsObject:self.rawStatus.lowercaseString ?: @""]);
    double due = fullReturn ? self.totalAmount : self.reviewRefundDue;
    NSString *status = self.reviewRefundStatus.lowercaseString ?: @"";
    BOOL failed = [@[@"failed", @"rejected", @"refund_failed", @"settlement_failed", @"settlement_retryable"] containsObject:status];
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    if (self.reviewSettledAmount > 0) {
        [parts addObject:[NSString stringWithFormat:@"%@  %@", kLang(@"order_review_refunded"), format(self.reviewSettledAmount)]];
    }
    if (self.reservedRefundAmount > 0) {
        NSString *held = failed ? kLang(@"order_review_refund_check") : kLang(@"order_refund_in_progress");
        [parts addObject:[NSString stringWithFormat:@"%@  %@", held, format(self.reservedRefundAmount)]];
    }
    double remaining = MAX(0.0, due - self.reviewSettledAmount - self.reservedRefundAmount);
    NSString *label = failed ? kLang(@"order_review_refund_check") : kLang(@"order_review_pending");
    if (remaining > 0.0005) {
        [parts addObject:[NSString stringWithFormat:@"%@  %@", label, format(remaining)]];
    } else if ((self.refundRequired || failed) && self.reservedRefundAmount <= 0) {
        [parts addObject:label];
    }
    return [parts componentsJoinedByString:@" · "];
}

- (NSString *)reviewSummaryWithFormatter:(NSString *(^)(double))format
{
    if (!self.itemReview) return [self reviewRefundTextWithFormatter:format];
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    id original = self.itemReview[@"originalTotal"];
    if ([original isKindOfClass:NSNumber.class]) {
        NSString *label = self.reviewRefundDue > 0 ? kLang(@"order_review_captured") : kLang(@"order_review_original");
        [parts addObject:[NSString stringWithFormat:@"%@  %@", label, format([original doubleValue])]];
    }
    [parts addObject:[NSString stringWithFormat:@"%@  %@", kLang(@"order_review_revised"), format(self.customerDisplayTotal)]];
    NSString *refund = [self reviewRefundTextWithFormatter:format];
    if (refund.length) [parts addObject:refund];
    return [parts componentsJoinedByString:@" · "];
}

- (NSString *)customerVisibleStatusKey
{
    NSString *delivery = [self effectiveDeliveryStatus];
    NSString *rawDelivery = PPOrderNormalizedStatusString(self.deliveryStatus);
    NSString *explicitDelivery = PPOrderNormalizedDeliveryStatusString(self.deliveryStatus);
    NSString *raw = PPOrderNormalizedStatusString(self.rawStatus);

    // QIB creates a payment-gated parent record before a provider can see or
    // accept it. Never present that record as a provider order until payment
    // is captured and the backend advances the fulfillment state.
    if (PPOrderIsUncapturedQIBCheckoutCancellation(self)) {
        return @"checkout_card_payment_cancelled";
    }
    if (PPOrderIsUncapturedQIBCheckoutFailure(self)) {
        return @"checkout_card_payment_failed";
    }
    if (PPOrderIsUncapturedQIBCheckoutPending(self)) {
        return @"checkout_card_payment_pending";
    }

    // Old parent snapshots can still say "delivered" for one advanced child.
    // A failed, returned or cancelled sibling also prevents whole-order success.
    NSInteger total = self.customerParcelCount;
    if (total > 1) {
        NSInteger arrived = self.customerArrivedParcelCount;
        if (arrived > 0 && arrived < total) return @"partial_delivery";
        if (arrived == total) {
            return [self parcelCountInStates:@[@"completed"]] == total ? @"completed" : @"delivered";
        }
    }

    if (self.fulfillmentVersion == 1 && [self.fulfillmentSummary isKindOfClass:NSDictionary.class] && self.fulfillmentSummary.count > 0) {
        NSString *canonicalParentStatus = PPOrderParentStatusFromFulfillmentSummary(self.fulfillmentSummary);
        if (canonicalParentStatus.length > 0) {
            raw = canonicalParentStatus;
        }
        if (total > 1 && [self.fulfillmentSummary[@"byStatus"] isKindOfClass:NSDictionary.class] &&
            [(NSDictionary *)self.fulfillmentSummary[@"byStatus"] count] > 0) {
            // Reversals must also clear a stale deliveryStatus from the parent.
            delivery = PPOrderDeliveryStatusFromFulfillmentSummary(self.fulfillmentSummary);
            explicitDelivery = rawDelivery = delivery;
        }
    }

    if ([delivery isEqualToString:@"delivery_cancelled"] ||
        PPOrderStatusContainsToken(raw, @"cancelled") ||
        PPOrderStatusContainsToken(raw, @"canceled")) {
        return @"delivery_cancelled";
    }
    if ([delivery isEqualToString:@"returned_to_store"] ||
        PPOrderStatusContainsToken(raw, @"returned_to_store") ||
        PPOrderStatusContainsToken(raw, @"returned")) {
        return @"returned_to_store";
    }
    if ([delivery isEqualToString:@"delivery_failed"] ||
        PPOrderStatusContainsToken(raw, @"failed") ||
        PPOrderStatusContainsToken(raw, @"rejected") ||
        PPOrderStatusContainsToken(raw, @"declined") ||
        PPOrderStatusContainsToken(raw, @"expired") ||
        PPOrderStatusContainsToken(raw, @"voided") ||
        PPOrderStatusContainsToken(raw, @"error")) {
        return @"delivery_failed";
    }
    if ([delivery isEqualToString:@"completed"] ||
        PPOrderStatusContainsToken(raw, @"completed") ||
        PPOrderStatusContainsToken(raw, @"fulfilled")) {
        return @"completed";
    }
    if ([delivery isEqualToString:@"delivered"] ||
        [delivery isEqualToString:@"payment_pending"] ||
        [delivery isEqualToString:@"payment_confirmed"] ||
        PPOrderStatusContainsToken(raw, @"delivered")) {
        return @"delivered";
    }
    if ([delivery isEqualToString:@"delivery_assigned"] ||
        [delivery isEqualToString:@"awaiting_handover"] ||
        (self.deliveryAcceptedAt != nil && ![delivery isEqualToString:@"picked_up"] && ![delivery isEqualToString:@"in_transit"])) {
        return @"delivery_partner_assigned";
    }
    if ([delivery isEqualToString:@"picked_up"] ||
        [delivery isEqualToString:@"in_transit"] ||
        PPOrderStatusContainsToken(raw, @"shipped") ||
        PPOrderStatusContainsToken(raw, @"shipping") ||
        PPOrderStatusContainsToken(raw, @"out_for_delivery") ||
        PPOrderStatusContainsToken(raw, @"in_transit")) {
        return @"on_the_way";
    }
    if ([delivery isEqualToString:@"ready_to_ship"] ||
        [delivery isEqualToString:@"ready_for_pickup"] ||
        [delivery isEqualToString:@"delivery_requested"] ||
        [delivery isEqualToString:@"delivery_reassigned"] ||
        self.deliveryRequestedAt != nil) {
        return @"ready_for_delivery";
    }
    if (PPOrderStatusContainsToken(raw, @"pending") ||
        PPOrderStatusContainsToken(raw, @"created") ||
        PPOrderStatusContainsToken(raw, @"placed") ||
        PPOrderStatusContainsToken(raw, @"waiting")) {
        return @"pending";
    }
    if ([explicitDelivery isEqualToString:@"preparing_for_shipment"] ||
        PPOrderStatusContainsToken(rawDelivery, @"processing") ||
        PPOrderStatusContainsToken(rawDelivery, @"preparing") ||
        PPOrderStatusContainsToken(raw, @"processing") ||
        PPOrderStatusContainsToken(raw, @"preparing") ||
        PPOrderStatusContainsToken(raw, @"confirmed") ||
        self.fulfillmentVersion != 1 &&
        PPOrderStatusExplicitlyIndicatesCapturedPayment(raw)) {
        return @"preparing_for_shipment";
    }
    if (rawDelivery.length == 0 && raw.length == 0) {
        return @"preparing_for_shipment";
    }
    return @"unknown";
}

+ (NSDate *)parseDateFromValue:(id)value
{
    if ([value isKindOfClass:FIRTimestamp.class]) {
        return [(FIRTimestamp *)value dateValue];
    }
    if ([value isKindOfClass:NSDate.class]) {
        return (NSDate *)value;
    }
    if ([value isKindOfClass:NSNumber.class]) {
        NSTimeInterval interval = [value doubleValue];
        if (interval > 1e10) { 
            interval /= 1000.0;
        }
        return [NSDate dateWithTimeIntervalSince1970:interval];
    }
    if ([value isKindOfClass:NSString.class]) {
        static NSISO8601DateFormatter *formatter = nil;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^{
            formatter = [[NSISO8601DateFormatter alloc] init];
            formatter.formatOptions = NSISO8601DateFormatWithInternetDateTime | NSISO8601DateFormatWithFractionalSeconds;
        });
        NSDate *date;
        @synchronized (formatter) {
            date = [formatter dateFromString:value];
        }
        if (!date) {
            static NSISO8601DateFormatter *fallbackFormatter = nil;
            static dispatch_once_t fallbackOnceToken;
            dispatch_once(&fallbackOnceToken, ^{
                fallbackFormatter = [[NSISO8601DateFormatter alloc] init];
                fallbackFormatter.formatOptions = NSISO8601DateFormatWithInternetDateTime;
            });
            @synchronized (fallbackFormatter) {
                date = [fallbackFormatter dateFromString:value];
            }
        }
        return date;
    }
    return nil;
}

+ (PPOrderStatus)statusFromRawValue:(id)value
{
    return PPOrderStatusFromRawValue(value);
}

+ (NSString *)normalizedStatusFromRawValue:(id)value
{
    return PPOrderNormalizedStatusString(value);
}

+ (NSString *)normalizedPaymentMethodFromRawValue:(id)value provider:(id)provider
{
    return PPOrderNormalizedPaymentMethodString(value, provider);
}

+ (NSString *)normalizedPaymentStatusFromRawValue:(id)value
                                    paymentMethod:(id)paymentMethod
                                           status:(id)status
                                      transaction:(id)transactionId
                                           paidAt:(id)paidAt
                                paymentCollectedAt:(id)paymentCollectedAt
{
    return PPOrderNormalizedPaymentStatusString(value, paymentMethod, status, transactionId, paidAt, paymentCollectedAt);
}

+ (NSString *)normalizedVerificationStatusFromRawValue:(id)value
                                         paymentMethod:(id)paymentMethod
                                           transaction:(id)transactionId
{
    return PPOrderNormalizedVerificationStatusString(value, paymentMethod, transactionId);
}

+ (NSString *)deliveryStatusFromFulfillmentSummary:(nullable NSDictionary *)summary
{
    return PPOrderDeliveryStatusFromFulfillmentSummary(summary);
}

+ (NSString *)parentStatusFromFulfillmentSummary:(nullable NSDictionary *)summary
{
    return PPOrderParentStatusFromFulfillmentSummary(summary);
}

+ (double)roundMoney:(double)amount
{
    return PPOrderRoundMoney(amount);
}

@end
