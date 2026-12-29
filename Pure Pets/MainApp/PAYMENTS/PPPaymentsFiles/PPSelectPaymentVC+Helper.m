//
//  PPPaymentSelectionViewController+PPPaymentHelper.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 02/11/2025.
//

#import <Pure_Pets-Swift.h>
#import "PPSelectPaymentVC+Helper.h"
#import "UserPaymentInstrumentManager.h"
#import "CartManager.h"
#import "CartViewController.h"
#import "PPPaymentMethodCell.h"
#import "PPCommerceFeedbackManager.h"
#import "PPAlertHelper.h"
@import FirebaseAuth;

#define PPORDERLog(fmt, ...) NSLog((@"PPBackend > SELECT_PAYMENT : " fmt), ##__VA_ARGS__)

@interface PPSelectPaymentVC (PPPaymentFlowBridge)
- (void)finishPayments;
@end

static NSString * const kPPBuiltInQIBInstrumentID = @"builtin_qib_gateway";
static NSString * const kPPBuiltInCashInstrumentID = @"builtin_cash_on_delivery";

static NSString *PPPaymentSelectionNormalizedMethodID(NSString *methodID)
{
    if (![methodID isKindOfClass:NSString.class]) return @"";
    NSString *normalized = [[methodID ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString copy];
    if ([normalized isEqualToString:@"cash"] ||
        [normalized isEqualToString:@"cod"] ||
        [normalized isEqualToString:@"cash_on_delivery"]) {
        return @"cash";
    }
    return normalized;
}

// The sheet uses the same cells and the exact same eligibility source as checkout.
// A captured uid and an identity lookup prevent a stale row from changing the selection.
@interface PPCheckoutMethodList : UIViewController
@property (nonatomic, copy) NSString *ownerID;
@property (nonatomic, strong) UICollectionView *list;
@property (nonatomic, weak) PPSelectPaymentVC *owner;
@end

@implementation PPCheckoutMethodList
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    self.view.backgroundColor = AppBackgroundClr;

    UILabel *title = [UILabel new];
    title.text = kLang(@"checkout_payment_question");
    title.accessibilityTraits = UIAccessibilityTraitHeader;
    title.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleTitle2] scaledFontForFont:[GM boldFontWithSize:PPFontTitle2]];
    title.adjustsFontForContentSizeCategory = YES;
    title.textAlignment = Language.alignmentForCurrentLanguage;
    title.numberOfLines = 0;
    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    [close setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
    close.tintColor = AppPrimaryTextClr;
    close.backgroundColor = AppSurfColor;
    close.accessibilityLabel = kLang(@"checkout_user_close");
    PPApplyContinuousCorners(close, PPTouchTargetMin / 2.0);
    [close addTarget:self action:@selector(closeList) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *top = [[UIStackView alloc] initWithArrangedSubviews:@[title, close]];
    top.translatesAutoresizingMaskIntoConstraints = NO;
    top.spacing = PPSpaceSM;
    top.alignment = UIStackViewAlignmentCenter;
    top.semanticContentAttribute = self.view.semanticContentAttribute;
    [self.view addSubview:top];

    UICollectionViewFlowLayout *layout = [UICollectionViewFlowLayout new];
    layout.minimumLineSpacing = 0;
    layout.minimumInteritemSpacing = 0;
    layout.sectionInset = UIEdgeInsetsMake(0, PPScreenMargin, PPSpaceBase, PPScreenMargin);
    self.list = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    self.list.translatesAutoresizingMaskIntoConstraints = NO;
    self.list.backgroundColor = UIColor.clearColor;
    self.list.accessibilityIdentifier = @"checkout.allMethods";
    self.list.semanticContentAttribute = self.view.semanticContentAttribute;
    [self.list registerClass:PPPaymentMethodCell.class forCellWithReuseIdentifier:@"PaymentMethodCell"];
    [self.list registerClass:UICollectionReusableView.class forSupplementaryViewOfKind:UICollectionElementKindSectionFooter
          withReuseIdentifier:@"CheckoutMethodNote"];
    self.list.delegate = self.owner;
    self.list.dataSource = self.owner;
    [self.view addSubview:self.list];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [close.widthAnchor constraintEqualToConstant:PPTouchTargetMin],
        [close.heightAnchor constraintEqualToConstant:PPTouchTargetMin],
        [top.topAnchor constraintEqualToAnchor:safe.topAnchor constant:PPSpaceLG],
        [top.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:PPScreenMargin],
        [top.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-PPScreenMargin],
        [self.list.topAnchor constraintEqualToAnchor:top.bottomAnchor constant:PPSpaceBase],
        [self.list.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [self.list.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [self.list.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor]
    ]];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UICollectionViewFlowLayout *layout = (UICollectionViewFlowLayout *)self.list.collectionViewLayout;
    CGFloat inset = MAX(PPScreenMargin, (CGRectGetWidth(self.list.bounds) - 680.0) / 2);
    if (fabs(layout.sectionInset.left - inset) > 0.5) {
        layout.sectionInset = UIEdgeInsetsMake(0, inset, PPSpaceBase, inset);
    }
}
- (void)closeList {
    [self dismissViewControllerAnimated:YES completion:nil];
}
@end

@implementation PPSelectPaymentVC (PPPaymentHelper)
#pragma mark - TableView DataSource

- (BOOL)pp_isBuiltInInstrument:(UserPaymentInstrument *)instrument
{
    if (!instrument.instrumentID.length) {
        return NO;
    }
    return [instrument.instrumentID hasPrefix:@"builtin_"] || [instrument.instrumentID hasPrefix:@"built_in_"];
}

- (UserPaymentInstrument *)pp_makeBuiltInInstrumentWithID:(NSString *)instrumentID
                                                    method:(PaymentMethod *)method
                                                  subtitle:(NSString *)subtitle
{
    UserPaymentInstrument *instrument = [UserPaymentInstrument new];
    instrument.instrumentID = instrumentID;
    instrument.userID = PPCurrentUser.ID ?: @"";
    instrument.methodID = method.methodID ?: @"";
    instrument.method = method;
    instrument.maskedDetails = subtitle ?: @"";
    instrument.metaData = @{};
    instrument.originalData = @{};
    return instrument;
}

- (NSArray<UserPaymentInstrument *> *)pp_displayedInstruments
{
    PaymentMethod *qibMethod = [self methodForID:@"qib"] ?: [self methodForID:@"card"];
    PaymentMethod *applePayMethod = [self methodForID:@"applepay"];
    PaymentMethod *ooredooMethod = [self methodForID:@"ooredoo"];
    PaymentMethod *napsMethod = [self methodForID:@"naps"];
    PaymentMethod *cashMethod = [self methodForID:@"cash"];

    NSMutableArray<UserPaymentInstrument *> *result = [NSMutableArray array];
    
    // Built-in Cards / QIB
    if (qibMethod && [CartManager sharedManager].onlinePaymentEnabled) {
        NSString *qibSubtitle = qibMethod.methodDescription.length > 0
        ? qibMethod.methodDescription
        : kLang(@"payment_qib_gateway_desc");
        [result addObject:[self pp_makeBuiltInInstrumentWithID:kPPBuiltInQIBInstrumentID
                                                        method:qibMethod
                                                      subtitle:qibSubtitle]];
    }
    
    // Apple Pay
    if (applePayMethod && [CartManager sharedManager].applePayEnabled) {
        [result addObject:[self pp_makeBuiltInInstrumentWithID:@"built_in_applepay"
                                                        method:applePayMethod
                                                      subtitle:applePayMethod.methodDescription]];
    }
    
    // Ooredoo Money
    if (ooredooMethod && [CartManager sharedManager].ooredooMoneyEnabled) {
        [result addObject:[self pp_makeBuiltInInstrumentWithID:@"built_in_ooredoo"
                                                        method:ooredooMethod
                                                      subtitle:ooredooMethod.methodDescription]];
    }
    
    // NAPS
    if (napsMethod && [CartManager sharedManager].napsEnabled) {
        [result addObject:[self pp_makeBuiltInInstrumentWithID:@"built_in_naps"
                                                        method:napsMethod
                                                      subtitle:napsMethod.methodDescription]];
    }

    // Cash on Delivery
    if (cashMethod && [CartManager sharedManager].cashOnDeliveryEnabled) {
        NSString *cashSubtitle = cashMethod.methodDescription.length > 0
        ? cashMethod.methodDescription
        : kLang(@"payment_cash_delivery_desc");
        [result addObject:[self pp_makeBuiltInInstrumentWithID:kPPBuiltInCashInstrumentID
                                                        method:cashMethod
                                                      subtitle:cashSubtitle]];
    }

    for (UserPaymentInstrument *instrument in self.userInstruments) {
        if (!instrument.instrumentID.length) { continue; }
        if ([self pp_isBuiltInInstrument:instrument]) { continue; }
        
        NSString *normalizedMethodID = PPPaymentSelectionNormalizedMethodID(instrument.methodID);
        // A malformed saved method cannot become an actionable fallback card.
        if (normalizedMethodID.length == 0) { continue; }
        
        if ([normalizedMethodID isEqualToString:@"cash"] && ![CartManager sharedManager].cashOnDeliveryEnabled) {
            continue;
        }
        if ([normalizedMethodID isEqualToString:@"applepay"] && ![CartManager sharedManager].applePayEnabled) {
            continue;
        }
        if ([normalizedMethodID isEqualToString:@"ooredoo"] && ![CartManager sharedManager].ooredooMoneyEnabled) {
            continue;
        }
        if ([normalizedMethodID isEqualToString:@"naps"] && ![CartManager sharedManager].napsEnabled) {
            continue;
        }
        if (![normalizedMethodID isEqualToString:@"cash"] && ![CartManager sharedManager].onlinePaymentEnabled) {
            // General online payment block for cards/etc
            continue;
        }
        
        [result addObject:instrument];
    }
    return result;
}

- (void)pp_applyDefaultSelectionIfNeeded
{
    NSArray<UserPaymentInstrument *> *displayed = [self pp_displayedInstruments];
    if (displayed.count == 0) {
        PPCurrentUser.SelectedInstrument = nil;
        [self pp_refreshCheckoutCallToAction];
        return;
    }

    NSString *selectedID = self.paymentSelectionWasExplicit
        ? PPCurrentUser.SelectedInstrument.instrumentID : self.initialPaymentSelectionID;
    UserPaymentInstrument *resolved = nil;
    if (selectedID.length > 0) {
        for (UserPaymentInstrument *instrument in displayed) {
            if ([instrument.instrumentID isEqualToString:selectedID]) {
                resolved = instrument;
                break;
            }
        }
    }

    if (!resolved && !self.paymentSelectionWasExplicit) {
        for (UserPaymentInstrument *instrument in displayed) {
            if (instrument.isDefault) {
                resolved = instrument;
                break;
            }
        }
    }

    if (!resolved && !self.paymentSelectionWasExplicit) {
        resolved = displayed.firstObject; // Default to built-in QIB
    }

    PPCurrentUser.SelectedInstrument = resolved;
    [self pp_refreshCheckoutCallToAction];
}

- (void)pp_updateVisibleSelectionForInstrumentID:(NSString *)instrumentID animated:(BOOL)animated
{
    NSString *selectedID = instrumentID ?: @"";
    for (PPPaymentMethodCell *visibleCell in self.paymentCollection.visibleCells) {
        if (![visibleCell isKindOfClass:[PPPaymentMethodCell class]]) {
            continue;
        }

        // The disclosure opens all methods without changing the current selection.
        if (!visibleCell.instrument.instrumentID.length) {
            [visibleCell updateSelectionState:NO animated:NO];
            continue;
        }

        BOOL isCurrent =
        (selectedID.length > 0 &&
         [visibleCell.instrument.instrumentID isEqualToString:selectedID]);
        [visibleCell updateSelectionState:isCurrent animated:animated];
    }
}

- (UserPaymentInstrument *)pp_resolvedSelectedInstrument
{
    NSArray<UserPaymentInstrument *> *displayed = [self pp_displayedInstruments];
    if (displayed.count == 0) {
        return nil;
    }

    NSString *selectedID = PPCurrentUser.SelectedInstrument.instrumentID ?: @"";
    if (selectedID.length > 0) {
        for (UserPaymentInstrument *instrument in displayed) {
            if ([instrument.instrumentID isEqualToString:selectedID]) {
                return instrument;
            }
        }
    }

    return nil;
}

- (NSString *)pp_selectedCheckoutPaymentMethodID
{
    UserPaymentInstrument *instrument = [self pp_resolvedSelectedInstrument];
    return PPPaymentSelectionNormalizedMethodID(instrument.methodID);
}

- (void)pp_refreshCheckoutCallToAction
{
    NSString *paymentMethodID = [self pp_selectedCheckoutPaymentMethodID];
    BOOL isCash = [paymentMethodID isEqualToString:@"cash"];
    NSString *requiredAction = [self pp_checkoutRequiredActionTitle];
    NSString *title = requiredAction ?: (isCash ? kLang(@"payment_place_order") : kLang(@"payment_pay_now"));
    [self.summaryView setPaymentActionIncludesAmount:(!isCash && paymentMethodID.length > 0 && !requiredAction.length)];
    NSString *symbolName = isCash ? @"shippingbox.fill" : @"creditcard.fill";
    UIImage *icon = [UIImage pp_symbolNamed:symbolName
                                  pointSize:18
                                     weight:UIImageSymbolWeightSemibold
                                      scale:UIImageSymbolScaleLarge
                                    palette:@[AppForgroundColr, AppForgroundColr]
                               makeTemplate:NO];
    [self.summaryView setCheckoutBTNTitle:title image:icon];
}

- (UILabel *)pp_methodNote {
    UILabel *label = [UILabel new];
    label.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleCallout] scaledFontForFont:[GM MidFontWithSize:PPFontCallout]];
    label.numberOfLines = 0;
    label.adjustsFontForContentSizeCategory = YES;
    label.text = kLang(@"checkout_user_wallet");
    label.textColor = AppSecondaryTextClr;
    label.textAlignment = NSTextAlignmentCenter;
    return label;
}

- (UICollectionReusableView *)collectionView:(UICollectionView *)collectionView
           viewForSupplementaryElementOfKind:(NSString *)kind
                                 atIndexPath:(NSIndexPath *)indexPath {
    if (collectionView != self.paymentCollection) {
        UICollectionReusableView *note = [collectionView dequeueReusableSupplementaryViewOfKind:kind
            withReuseIdentifier:@"CheckoutMethodNote" forIndexPath:indexPath];
        if (!note.subviews.count) {
            UILabel *label = [self pp_methodNote];
            label.translatesAutoresizingMaskIntoConstraints = NO;
            [note addSubview:label];
            [NSLayoutConstraint activateConstraints:@[
                [label.topAnchor constraintEqualToAnchor:note.topAnchor],
                [label.centerXAnchor constraintEqualToAnchor:note.centerXAnchor],
                [label.widthAnchor constraintLessThanOrEqualToAnchor:note.widthAnchor constant:-2 * PPScreenMargin],
                [label.widthAnchor constraintLessThanOrEqualToConstant:680]
            ]];
        }
        return note;
    }
    NSString *identifier = [kind isEqualToString:UICollectionElementKindSectionHeader]
        ? @"PPPaymentSectionHeaderView" : @"FooterView";
    UICollectionReusableView *view = [collectionView dequeueReusableSupplementaryViewOfKind:kind
                                                                        withReuseIdentifier:identifier
                                                                               forIndexPath:indexPath];
    [self pp_configurePaymentSection:view ofKind:kind];
    return view;
}

- (CGSize)collectionView:(UICollectionView *)collectionView
                  layout:(UICollectionViewLayout *)collectionViewLayout
referenceSizeForFooterInSection:(NSInteger)section {
    if (collectionView != self.paymentCollection) {
        for (UserPaymentInstrument *item in [self pp_displayedInstruments]) {
            if ([PPPaymentSelectionNormalizedMethodID(item.methodID) isEqualToString:@"cash"]) continue;
            CGFloat available = CGRectGetWidth(collectionView.bounds);
            CGFloat textWidth = MAX(1, MIN(680, available - 2 * PPScreenMargin));
            CGFloat noteHeight = [[self pp_methodNote] sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)].height;
            return CGSizeMake(available, ceil(noteHeight) + PPSpaceBase);
        }
        return CGSizeZero;
    }
    (void)collectionViewLayout;
    (void)section;
    CGFloat width = CGRectGetWidth(collectionView.bounds);
    return CGSizeMake(width, [self pp_paymentSectionHeightForKind:UICollectionElementKindSectionFooter width:width]);
}

#pragma mark - Section Header

- (CGSize)collectionView:(UICollectionView *)collectionView
                  layout:(UICollectionViewLayout *)collectionViewLayout
referenceSizeForHeaderInSection:(NSInteger)section {
    if (collectionView != self.paymentCollection) return CGSizeZero;
    (void)collectionViewLayout;
    (void)section;
    CGFloat width = collectionView.bounds.size.width;
    return CGSizeMake(width, [self pp_paymentSectionHeightForKind:UICollectionElementKindSectionHeader width:width]);
}

#pragma mark - CollectionView Data Source

- (void)pp_showMethodList {
    if ([self pp_checkoutInteractionLocked] || self.presentedViewController) return;
    if (![self pp_displayedInstruments].count) {
        [self fetchUserPaymentInstruments];
        return;
    }
    PPCheckoutMethodList *picker = [PPCheckoutMethodList new];
    picker.ownerID = [FIRAuth auth].currentUser.uid ?: @"";
    picker.owner = self;
    picker.modalPresentationStyle = UIModalPresentationPageSheet;
    UISheetPresentationController *sheet = picker.sheetPresentationController;
    sheet.prefersGrabberVisible = YES;
    sheet.preferredCornerRadius = PPCornerHero;
    sheet.detents = @[UISheetPresentationControllerDetent.largeDetent];
    if (@available(iOS 16.0, *)) {
        __weak PPCheckoutMethodList *weakPicker = picker;
        UISheetPresentationControllerDetent *fit =
            [UISheetPresentationControllerDetent customDetentWithIdentifier:@"checkout.methods"
                resolver:^CGFloat(id<UISheetPresentationControllerDetentResolutionContext> context) {
            CGFloat maxHeight = context.maximumDetentValue;
            if (UIContentSizeCategoryIsAccessibilityCategory(weakPicker.traitCollection.preferredContentSizeCategory)) return maxHeight;
            return MIN(maxHeight, MAX(320.0, 136.0 + 76.0 * [weakPicker.owner pp_displayedInstruments].count));
        }];
        sheet.detents = @[fit, UISheetPresentationControllerDetent.largeDetent];
    }
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)pp_refreshMethodList {
    if (![self.presentedViewController isKindOfClass:PPCheckoutMethodList.class]) return;
    PPCheckoutMethodList *picker = (PPCheckoutMethodList *)self.presentedViewController;
    if (!picker.ownerID.length || ![[FIRAuth auth].currentUser.uid isEqualToString:picker.ownerID] || ![self pp_displayedInstruments].count) {
        [picker dismissViewControllerAnimated:NO completion:nil];
        return;
    }
    [picker.list reloadData];
    if (@available(iOS 16.0, *)) [picker.sheetPresentationController invalidateDetents];
}

// Keep the two core routes directly accessible. A selected alternative stays named,
// with its masked instrument, rather than falling behind a generic disclosure.
- (NSArray<UserPaymentInstrument *> *)pp_rowsForCollection:(UICollectionView *)collection
                                            hasDisclosure:(BOOL *)hasDisclosure {
    NSArray<UserPaymentInstrument *> *eligible = [self pp_displayedInstruments];
    if (hasDisclosure) *hasDisclosure = NO;
    if (collection != self.paymentCollection) {
        // Match the two leading shortcuts without changing default-resolution order.
        NSMutableArray *sorted = [NSMutableArray arrayWithCapacity:eligible.count];
        for (UserPaymentInstrument *item in eligible) {
            if ([item.instrumentID isEqualToString:kPPBuiltInCashInstrumentID]) {
                [sorted insertObject:item atIndex:[eligible.firstObject.instrumentID isEqualToString:kPPBuiltInQIBInstrumentID] ? 1 : 0];
            } else {
                [sorted addObject:item];
            }
        }
        return sorted;
    }
    NSMutableArray *primary = [NSMutableArray array];
    UserPaymentInstrument *current = nil;
    for (UserPaymentInstrument *instrument in eligible) {
        if ([instrument.instrumentID isEqualToString:kPPBuiltInQIBInstrumentID] ||
            [instrument.instrumentID isEqualToString:kPPBuiltInCashInstrumentID]) {
            [primary addObject:instrument];
        } else if ([instrument.instrumentID isEqualToString:PPCurrentUser.SelectedInstrument.instrumentID]) {
            current = instrument;
        }
    }
    if (current) [primary addObject:current];
    if (!primary.count && eligible.firstObject) [primary addObject:eligible.firstObject];
    if (hasDisclosure) *hasDisclosure = eligible.count > primary.count;
    return primary;
}

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    BOOL more = NO;
    NSArray *rows = [self pp_rowsForCollection:collectionView hasDisclosure:&more];
    return rows.count + (more ? 1 : 0);
}

- (__kindof UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    PPPaymentMethodCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"PaymentMethodCell" forIndexPath:indexPath];
    BOOL more = NO;
    NSArray<UserPaymentInstrument *> *rows = [self pp_rowsForCollection:collectionView hasDisclosure:&more];
    UserPaymentInstrument *item = indexPath.item < rows.count ? rows[indexPath.item] : nil;
    cell.delegate = self;
    cell.showsMethodDetails = collectionView != self.paymentCollection;
    [cell configureWithInstrument:item method:item ? [self pp_displayMethodForInstrument:item] : nil indexPath:indexPath];
    [cell groupFirst:indexPath.item == 0 last:indexPath.item + 1 == rows.count + (more ? 1 : 0)];
    [cell updateSelectionState:[item.instrumentID isEqualToString:PPCurrentUser.SelectedInstrument.instrumentID] animated:NO];
    return cell;
}

#pragma mark - Helper Methods

- (PaymentMethod *)pp_displayMethodForInstrument:(UserPaymentInstrument *)instrument
{
    PaymentMethod *method = [self methodForID:instrument.methodID];
    if (!method && [self pp_isBuiltInInstrument:instrument]) {
        method = [instrument.instrumentID isEqualToString:kPPBuiltInCashInstrumentID]
        ? [self methodForID:@"cash"]
        : ([self methodForID:@"qib"] ?: [self methodForID:@"card"]);
    }
    if (!method) {
        method = [self methodForID:@"card"] ?: self.availableMethods.firstObject;
    }
    return method;
}

- (PaymentMethod *)methodForID:(NSString *)methodID {
    for (PaymentMethod *m in self.availableMethods) {
        if ([m.methodID isEqualToString:methodID]) return m;
    }
    return nil;
}

- (void)pp_triggerCheckoutCTAHaloAnimationForMethodID:(NSString *)methodID
{
    PaymentMethod *method = [self methodForID:methodID];
    UIColor *accent = [PPPaymentMethodCell accentColorForMethod:method];
    [self.summaryView triggerPaymentMethodChangeFeedbackWithAccent:accent];
}

#pragma mark - CollectionView Delegate
- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    [collectionView deselectItemAtIndexPath:indexPath animated:NO];
    if ([self pp_checkoutInteractionLocked]) return;
    PPPaymentMethodCell *cell = (PPPaymentMethodCell *)[collectionView cellForItemAtIndexPath:indexPath];
    if (!cell) return;
    if (!cell.instrument) {
        if (collectionView == self.paymentCollection) [self pp_showMethodList];
        return;
    }
    PPCheckoutMethodList *picker = nil;
    if (collectionView != self.paymentCollection) {
        if (![self.presentedViewController isKindOfClass:PPCheckoutMethodList.class]) return;
        picker = (PPCheckoutMethodList *)self.presentedViewController;
        if (picker.list != collectionView || ![picker.ownerID isEqualToString:[FIRAuth auth].currentUser.uid] || picker.isBeingDismissed) return;
    }
    UserPaymentInstrument *selected = nil;
    for (UserPaymentInstrument *item in [self pp_displayedInstruments]) {
        if ([item.instrumentID isEqualToString:cell.instrument.instrumentID] &&
            [item.methodID isEqualToString:cell.instrument.methodID]) {
            selected = item;
            break;
        }
    }
    if (selected) {
        [self paymentMethodCellDidRequestDefault:cell instrument:selected method:[self pp_displayMethodForInstrument:selected]];
    }
    [self.paymentCollection reloadData];
    if (picker) [picker dismissViewControllerAnimated:YES completion:nil];
}

- (BOOL)pp_usesPairedPocketsInCollection:(UICollectionView *)collection count:(NSUInteger)count {
    // Checkout has one full-width row per choice, regardless of the number of methods.
    return NO;
}

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)collectionViewLayout
  sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    UIEdgeInsets insets = ((UICollectionViewFlowLayout *)collectionViewLayout).sectionInset;
    CGFloat width = MAX(1.0, CGRectGetWidth(collectionView.bounds) - insets.left - insets.right);
    NSArray *rows = [self pp_rowsForCollection:collectionView hasDisclosure:NULL];
    UserPaymentInstrument *item = indexPath.item < rows.count ? rows[indexPath.item] : nil;
    if (!self.methodSizingCell) self.methodSizingCell = [[PPPaymentMethodCell alloc] initWithFrame:CGRectZero];
    self.methodSizingCell.showsMethodDetails = collectionView != self.paymentCollection;
    CGFloat height = [self.methodSizingCell heightForInstrument:item
                                                        method:item ? [self pp_displayMethodForInstrument:item] : nil
                                                         width:width
                                               traitCollection:collectionView.traitCollection];
    return CGSizeMake(width, height);
}




-(void)paymentMethodCellDidRequestDelete:(PPPaymentMethodCell *)cell instrument:(nonnull UserPaymentInstrument *)instrument method:(nonnull PaymentMethod *)method
{
    if ([self pp_checkoutInteractionLocked]) return;
    if ([self pp_isBuiltInInstrument:instrument]) {
        [PPHUD showInfo:kLang(@"payment_builtin_remove_blocked")];
        return;
    }

    [PPAlertHelper showConfirmationIn:self
                                title:kLang(@"DeletePaymentMethodTitle")
                             subtitle:kLang(@"DeletePaymentMethodSubtitle")

                        confirmButton:kLang(@"ConfirmDeleteButton")
                         cancelButton:kLang(@"CancelButton")
                                 icon:nil
                         confirmBlock:^(NSString * _Nullable text, BOOL didConfirm) {
        if(!didConfirm || [self pp_checkoutInteractionLocked]) return;
        [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentAction];
        // ✅ User confirmed deletion
        [self.instrumentManager deleteInstrument:instrument
                                         forUser:PPCurrentUser.ID
                                      completion:^(BOOL success, NSError * _Nullable error) {
            if (success) {
                [PPHUD showSuccess:kLang(@"PaymentMethodDeletedSuccess")];
                [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentSuccess];
                [self fetchUserPaymentInstruments];
            } else {
                [PPHUD showError:kLang(@"PaymentMethodDeletedFailed")];
                [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentFailure];
            }
        }];
    } cancelBlock:^{
        // ❌ User canceled
        // [GM triggerHapticFeedbackLight];
        [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentAction];
    }];
    
    
}

- (void)paymentMethodCellDidRequestDefault:(PPPaymentMethodCell *)cell
                                instrument:(UserPaymentInstrument *)instrument
                                    method:(PaymentMethod *)method
{
    (void)cell;
    if ([self pp_checkoutInteractionLocked]) return;
    if (!instrument || !instrument.instrumentID) {
        [PPHUD showError:kLang(@"UnableToSetDefaultMethod")];
        [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentFailure];
        return;
    }

    [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentAction];

    self.paymentSelectionWasExplicit = YES;
    if ([self pp_isBuiltInInstrument:instrument]) {
        PPCurrentUser.SelectedInstrument = instrument;
        [self pp_updateVisibleSelectionForInstrumentID:instrument.instrumentID animated:YES];
        [self pp_updateCheckoutReview];
        [self pp_triggerCheckoutCTAHaloAnimationForMethodID:instrument.methodID];
        [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentSuccess];
        return;
    }
    
    PPCurrentUser.SelectedInstrument = instrument;
    [self pp_updateVisibleSelectionForInstrumentID:instrument.instrumentID animated:YES];
    [self pp_updateCheckoutReview];
    [self pp_triggerCheckoutCTAHaloAnimationForMethodID:instrument.methodID];
    
    NSString *ownerUID = [FIRAuth auth].currentUser.uid;
    __weak typeof(self) weakSelf = self;
    [[UserPaymentInstrumentManager sharedManager] setDefaultInstrument:instrument
                                                               forUser:PPCurrentUser.ID
                                                            completion:^(BOOL success, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!weakSelf || ![ownerUID isEqualToString:[FIRAuth auth].currentUser.uid] ||
                ![instrument.instrumentID isEqualToString:PPCurrentUser.SelectedInstrument.instrumentID]) return;
            if (success) {
                for (UserPaymentInstrument *model in weakSelf.userInstruments) {
                    model.isDefault = [model.instrumentID isEqualToString:instrument.instrumentID];
                }
                [weakSelf.paymentCollection reloadData];
                [weakSelf pp_refreshMethodList];
                [weakSelf pp_refreshCheckoutCallToAction];
                [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentSuccess];
            } else {
                [PPHUD showError:kLang(@"FailedToUpdateDefault")];
                [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentFailure];
                DLog(@"❌ Failed to set default: %@", error);
                [weakSelf.paymentCollection reloadData];
                [weakSelf pp_refreshCheckoutCallToAction];
            }
            
        });
    }];
}



-(void)paymentMethodCellDidRequestEdit:(PPPaymentMethodCell *)cell instrument:(UserPaymentInstrument *)instrument method:(PaymentMethod *)method
{
    if ([self pp_checkoutInteractionLocked]) return;
    (void)cell;
    (void)method;
    if ([self pp_isBuiltInInstrument:instrument]) {
        [PPHUD showInfo:kLang(@"payment_builtin_edit_blocked")];
        [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentFailure];
        return;
    }

    PPPaymentFormViewController *paymentFormVC = [[PPPaymentFormViewController alloc] initForEditingInstrument:instrument];
    paymentFormVC.mode = PPPaymentFormModeEdit;
    paymentFormVC.isEditingExisting = YES;
    paymentFormVC.editingInstrument = instrument;
    self.paymentFormVC = paymentFormVC;
    [self.navigationController pushViewController:paymentFormVC animated:YES];
}


























#pragma mark - Public Interface

/// Presents the bottom confirmation sheet when user selects a payment option
- (void)pp_showPaymentConfirmationForMethod:(NSString *)methodName {
    NSLog(@"💳 [PPPaymentHelper] Preparing confirmation for payment method: %@", methodName);
    
    PPBottomAlertSheet *sheet = [PPBottomAlertSheet new];
    sheet.sheetTitle = kLang(@"payment_confirm_title");
    sheet.message = [NSString stringWithFormat:kLang(@"payment_confirm_message_format"), methodName ?: @""];
    
    __weak typeof(self) weakSelf = self;
    sheet.onConfirm = ^{
        __strong typeof(weakSelf) self = weakSelf;
        [self pp_processPaymentForMethod:methodName];
    };
    sheet.onCancel = ^{
        NSLog(@"❌ [PPPaymentHelper] Payment cancelled for %@", methodName);
        [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentAction];
    };
    
    [sheet presentIn:self];
}

/// Handles payment process by delegating to the real checkout pipeline.
- (void)pp_processPaymentForMethod:(NSString *)methodName {
    NSLog(@"🚀 [PPPaymentHelper] Starting real payment process for %@", methodName);
    [self finishPayments];
}

/// Displays success confirmation alert
- (void)pp_showPaymentSuccessForMethod:(NSString *)methodName {
    [PPAlertHelper showSuccessIn:self
                           title:kLang(@"payment_success_title")
                        subtitle:[NSString stringWithFormat:kLang(@"payment_success_message_format"), methodName ?: @""]
                        OKAction:nil];
}

#pragma mark - Example Integration with PPPaymentTabBar
/// Called when user selects a tab in PPPaymentTabBar
- (void)pp_handleTabSelection:(PPPaymentTab)tab {
    NSString *methodName = @"";
    switch (tab) {
        case PPPaymentTabCard:
            methodName = kLang(@"payment_method_name_card");
            break;
            
        case PPPaymentTabOoredooMoney:
            methodName = kLang(@"payment_method_name_ooredoo");
            break;
            
        case PPPaymentTabPayPal:
            methodName = kLang(@"payment_method_name_paypal");
            break;
            
        case PPPaymentTabFawry:
            methodName = kLang(@"payment_method_name_fawry");
            break;
            
        case PPPaymentTabQNB:
            methodName = kLang(@"payment_method_name_qnb");
            break;
            
        case PPPaymentTabCash:
            methodName = kLang(@"payment_method_name_cash");
            break;
            
        default:
            methodName = kLang(@"payment_method_name_unknown");
            break;
    }
    
    NSLog(@"💰 [PPPaymentHelper] User selected payment method: %@", methodName);
    
    [[PPCommerceFeedbackManager shared] playEvent:PPCommerceFeedbackEventPaymentAction];
    [self pp_showPaymentConfirmationForMethod:methodName];
}




#pragma mark - Data
/*
 
 typedef NS_ENUM(NSInteger, PaymentMethodType) {
 PaymentMethodTypeCard = 0,
 PaymentMethodTypeOoredoo,
 PaymentMethodTypeQNB,
 PaymentMethodTypeApplePay,
 paymentMethodTypeFawryQatar,
 PaymentMethodTypeCash
 };
 
 PaymentMethod *paymentMethodTypeCard = [self method:@"Pay" icon:@"logo" color:UIColor.blackColor];
 PaymentMethod *paymentMethodTypeOoredoo = [self method:@"Pay" icon:@"logo" color:UIColor.blackColor];
 PaymentMethod *paymentMethodTypeQNB = [self method:@"Pay" icon:@"logo" color:UIColor.blackColor];
 PaymentMethod *paymentMethodTypeApplePay = [self method:@"Pay" icon:@"logo" color:UIColor.blackColor];
 PaymentMethod *paymentMethodTypeFawryQatar= [self method:@"Pay" icon:@"logo" color:UIColor.blackColor];
 PaymentMethod *paymentMethodTypeCash = [self method:@"Pay" icon:@"logo" color:UIColor.blackColor];
 
 */

- (PaymentMethod *)method:(NSString *)title icon:(NSString *)icon color:(UIColor *)color {
    PaymentMethod *m = [PaymentMethod new];
    m.displayName = title;
    m.methodDescription = kLang(@"payment_method_tap_to_choose");
    m.iconName = icon;
    m.tintColor = color;
    return m;
}


#pragma mark - Update Payment Sheet Height
-(void)updatePaymentHeight:(CGFloat)newHeight animated:(BOOL)animated
{
    //[self updatePaymentSheetHeight:newHeight animated:animated];
}


- (void)expandToLargeDetent:(BOOL)animated {
    
    NSLog(@"- (void)expandToLargeDetent:(BOOL)animated ");
    
    if (@available(iOS 17.0, *)) {
        UIViewController *vc = self.presentedViewController;
        UISheetPresentationController *sheet = vc.sheetPresentationController;
        
        CGFloat newHeight = self.view.hx_h * 0.9;
        
        UISheetPresentationControllerDetent *newDetent =
        [UISheetPresentationControllerDetent customDetentWithIdentifier:@"dynamic"
                                                               resolver:^CGFloat(id<UISheetPresentationControllerDetentResolutionContext>  _Nonnull context) {
            return newHeight;
        }];
        
        [sheet animateChanges:^{
            sheet.detents = @[newDetent];
            sheet.selectedDetentIdentifier = @"dynamic";
        }];
    }
    
    else
    {
        [UIView animateWithDuration:0.35
                              delay:0
                            options:UIViewAnimationOptionCurveEaseInOut
                         animations:^{
            self.paymentFormVC.sheetPresentationController.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierLarge;
            [self.paymentFormVC.view layoutIfNeeded];
        } completion:nil];
    }
    
}
 
#pragma mark - UISheetPresentationControllerDelegate
- (void)presentationController:(UIPresentationController *)presentationController
didChangeSelectedDetentIdentifier:(UISheetPresentationControllerDetentIdentifier)selectedDetentIdentifier {
    // 🎚 Fade overlay depending on sheet position
   
}





- (void)toggleEditing {
    
}
#pragma mark - Action

- (void)onSelectPayment:(UIButton *)sender {
    PaymentMethod *method = self.availableMethods[sender.tag];
    NSLog(@"💳 Selected Payment Method: %@", method.displayName);
    
    // Optional selection animation
    [UIView animateWithDuration:0.2 animations:^{
        sender.transform = CGAffineTransformMakeScale(0.95, 0.95);
    } completion:^(BOOL finished) {
        [UIView animateWithDuration:0.25 animations:^{
            sender.transform = CGAffineTransformIdentity;
        }];
    }];
}





@end






/*
 
 PPPaymentTabBar *tabBar = [[PPPaymentTabBar alloc] init];
 [self.view addSubview:tabBar];
 
 [NSLayoutConstraint activateConstraints:@[
 [tabBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
 [tabBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
 [tabBar.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:12],
 [tabBar.heightAnchor constraintEqualToConstant:90]
 ]];
 
 tabBar.onSelect = ^(PPPaymentTab selectedTab) {
 switch (selectedTab) {
 case PPPaymentTabCard:
 NSLog(@"💳 Card selected");
 break;
 case PPPaymentTabOoredooMoney:
 NSLog(@"💰 Ooredoo Money selected");
 break;
 case PPPaymentTabPayPal:
 NSLog(@"🅿️ PayPal selected");
 break;
 }
 };
 */

/*
 
 PPPaymentTabBar *tabBar = [[PPPaymentTabBar alloc] init];
 [self.view addSubview:tabBar];
 
 [NSLayoutConstraint activateConstraints:@[
 [tabBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
 [tabBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
 [tabBar.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:12],
 [tabBar.heightAnchor constraintEqualToConstant:90]
 ]];
 
 tabBar.onSelect = ^(PPPaymentTab selectedTab) {
 switch (selectedTab) {
 case PPPaymentTabCard:
 NSLog(@"💳 Card selected");
 break;
 case PPPaymentTabOoredooMoney:
 NSLog(@"💰 Ooredoo Money selected");
 break;
 case PPPaymentTabPayPal:
 NSLog(@"🅿️ PayPal selected");
 break;
 }
 };
 */
// Content is owned by PPSelectPaymentVC so the introductory layout and its sizing agree.
@implementation PPPaymentSectionHeaderView
@end
