#import "AddNewAd.h"
#import "PPImageCollection.h"
#import "PPMenuHelper.h"
#import "LocationPickerViewController.h"
#import "PPSelectOptionViewController.h"
#import <Pure_Pets-Swift.h>
#import <ImageIO/ImageIO.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>
#import <float.h>
@import PhotosUI;
@import FirebaseAuth;
@import FirebaseFirestore;
@import FirebaseStorage;

static NSString * const PPAddNewAdUploadErrorDomain = @"PPAddNewAdUploadErrorDomain";
static NSString * const PPAddNewAdLanguageDidChangeNotification = @"LanguageDidChangeNotification";
static NSString * const PPAddNewAdDraftDefaultsPrefix = @"pp.add_pet_ad.draft";
static NSString * const PPAddNewAdDraftFormDataKey = @"formData";
static NSString * const PPAddNewAdDraftImagePathsKey = @"imagePaths";
static NSString * const PPAddNewAdDraftMediaMutatedKey = @"didMutateMedia";
static NSString * const PPAdGenderDraftKey = @"gender";
static NSString * const PPAdGenderValueMale = @"male";
static NSString * const PPAdGenderValueFemale = @"female";
static NSString * const PPAdGenderValueUndefined = @"undefined";
static CGFloat const PPAddNewAdDraftImageMaxPixelSize = 1800.0;

static inline BOOL PPIsValidAdCoordinate(CLLocationCoordinate2D coordinate) {
    if (!isfinite(coordinate.latitude) || !isfinite(coordinate.longitude)) return NO;
    if (coordinate.latitude < -90.0 || coordinate.latitude > 90.0) return NO;
    if (coordinate.longitude < -180.0 || coordinate.longitude > 180.0) return NO;
    if (fabs(coordinate.latitude) < DBL_EPSILON && fabs(coordinate.longitude) < DBL_EPSILON) return NO;
    return YES;
}

static inline UISemanticContentAttribute PPAdCurrentSemanticAttribute(void) {
    return Language.isRTL
        ? UISemanticContentAttributeForceRightToLeft
        : UISemanticContentAttributeForceLeftToRight;
}

@interface PPAdFormField : NSObject
@property (nonatomic, strong) id value;
@end
@implementation PPAdFormField
@end

#pragma mark - PPAdGenderOption

@interface PPAdGenderOption : NSObject
@property (nonatomic, copy, readonly) NSString *storageValue;
@property (nonatomic, copy, readonly) NSString *localizedTitle;
@property (nonatomic, copy, readonly) NSString *systemImageName;
+ (instancetype)optionWithStorageValue:(NSString *)storageValue
                        localizedTitle:(NSString *)localizedTitle
                        systemImageName:(NSString *)systemImageName;
- (NSString *)formDisplayText;
@end

@implementation PPAdGenderOption

+ (instancetype)optionWithStorageValue:(NSString *)storageValue
                        localizedTitle:(NSString *)localizedTitle
                        systemImageName:(NSString *)systemImageName
{
    PPAdGenderOption *option = [PPAdGenderOption new];
    option->_storageValue = [storageValue ?: @"" copy];
    option->_localizedTitle = [localizedTitle ?: @"" copy];
    option->_systemImageName = [systemImageName ?: @"" copy];
    return option;
}

- (NSString *)formDisplayText
{
    return self.localizedTitle ?: @"";
}

- (NSString *)description
{
    return self.formDisplayText;
}

- (BOOL)isEqual:(id)object
{
    if (self == object) return YES;
    if (![object isKindOfClass:PPAdGenderOption.class]) return NO;
    PPAdGenderOption *other = (PPAdGenderOption *)object;
    return [self.storageValue isEqualToString:other.storageValue];
}

- (NSUInteger)hash
{
    return self.storageValue.hash;
}

@end

@interface AddNewAd () <PPAdSaleGuideActions, PPImageCollectionDelegate, PHPickerViewControllerDelegate>
@property (nonatomic, strong) PPAdSaleGuide *saleGuide;
@property (nonatomic, copy) NSString *draftKey;
@property (nonatomic, strong) PetAd *adModel;
@property (nonatomic, strong) MainKindsModel *selectedKind;
@property (nonatomic, strong) FileUploadManager *uploadManager;
@property (nonatomic, strong) PPPhotoBrowserBridge *photoBrowserBridge;
@property (nonatomic, strong) NSArray<PetImageItem *> *finalImageItems;
@property (nonatomic, assign) BOOL isSubmittingAd;
@property (nonatomic, assign) BOOL isPrefillInProgress;
@property (nonatomic, copy) NSString *createFlowAdID;
@property (nonatomic, assign) BOOL didMutateMediaAfterPrefill;
@property (nonatomic, assign) BOOL hasUserModifiedForm;
@property (nonatomic, assign) BOOL isHydratingFormData;
@property (nonatomic, assign) BOOL isHydratingMedia;
@property (nonatomic, assign) BOOL loadingTypes;
@property (nonatomic, assign) NSInteger pendingReplacement;
@property (nonatomic, copy) dispatch_block_t undoSelection;
@property (nonatomic, assign) BOOL undoWasMutated;
- (nullable PPAdGenderOption *)pp_genderOptionForAdModel;
- (void)pp_applyGenderSelectionToAdModel:(id _Nullable)value;
- (nullable PPAdFormField *)fieldForTag:(NSString *)tag;
- (void)pp_refreshSaleMedia;
- (void)pp_refreshSaleFields;
- (void)pp_refreshSaleActivity;
@end

@implementation AddNewAd

- (void)initBase {
    if (!self.editingAd && self.initialAd) {
        self.editingAd = self.initialAd;
    }

    if (self.editingAd) {
        self.mode = AdEditorModeEdit;
    }

    if (!self.adModel) {
        if (self.mode == AdEditorModeEdit && self.editingAd) {
            self.adModel = [[PetAd alloc] initWithDictionary:[self.editingAd toFirestoreDictionary]
                                                  documentID:self.editingAd.adID];
            self.adModel.adID = self.editingAd.adID;
            self.adModel.ownerID = self.editingAd.ownerID;
            self.adModel.postedDate = self.editingAd.postedDate;
            if (self.adModel.status == 0) {
                self.adModel.status = self.editingAd.status;
            }
            if (self.adModel.visibility == 0) {
                self.adModel.visibility = self.editingAd.visibility;
            }
        } else {
            self.adModel = [[PetAd alloc] init];
            self.adModel.gender = PPAdGenderValueUndefined;
        }
    }

    if (self.selectedMainKind) {
        self.selectedKind = self.selectedMainKind;
        self.adModel.category = self.selectedMainKind.ID;
    } else if (!self.selectedKind && self.adModel.category > 0) {
        self.selectedKind = [MKM mainKindForID:self.adModel.category];
    }

    if (!self.uploadManager) {
        self.uploadManager = [[FileUploadManager alloc] init];
    }
}

- (instancetype)initWithCoordinator:(id)coordinator {
      self = [super init];
      if (self) {
          _coordinator = coordinator;
      }
      return self;
  }

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.isHydratingFormData = YES;
    self.view.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    [self initBase];
    self.draftKey = [self draftStorageKey];
    [self setupImageCollection];
    self.saleGuide = [[PPAdSaleGuide alloc] initWithActions:self
                                                   editing:self.mode == AdEditorModeEdit
                                               allowsVideo:self.imageCollection.allowsVideoSelection
                                                     limit:self.imageCollection.maxImageCount
                                              fixedSpecies:self.selectedMainKind != nil];
    UIViewController *host = [self.saleGuide makeController];
    [self addChildViewController:host];
    host.view.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:host.view];
    [NSLayoutConstraint activateConstraints:@[
        [host.view.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [host.view.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [host.view.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [host.view.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];
    [host didMoveToParentViewController:self];
    self.photoBrowserBridge = [PPPhotoBrowserBridge new];
    self.photoBrowserBridge.useArabic = Language.isRTL;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pp_handleLanguageDidChange:)
                                                 name:PPAddNewAdLanguageDidChangeNotification
                                               object:nil];
    if (![PPLanguageDidChangeNotification isEqualToString:PPAddNewAdLanguageDidChangeNotification]) {
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(pp_handleLanguageDidChange:)
                                                     name:PPLanguageDidChangeNotification
                                                   object:nil];
    }
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pp_handleMainKindsUpdated:)
                                                 name:PPMainKindsUpdatedNotification
                                               object:nil];
    [self pp_refreshMediaLocalizedText];
    if (![self restoreDraftIfNeeded]) {
        [self configureForEditingIfNeeded];
    }
    self.isHydratingFormData = NO;
    [self.saleGuide loadTitle:self.adModel.adTitle ?: @""
                          age:self.adModel.petAgeMonths.stringValue ?: @""
                        price:self.adModel.price.stringValue ?: @""
                      details:self.adModel.adDescription ?: @""];
    [self pp_refreshSaleFields];
    [self pp_refreshSaleMedia];
    [self pp_refreshSaleActivity];
}

- (void)pp_refreshSaleFields {
    SubKindModel *breed = [self.selectedKind subKindForID:self.adModel.subcategory];
    [self.saleGuide updateSpecies:[self pp_localizedKindDisplayName:self.selectedKind]
                           breed:[self pp_localizedSubKindDisplayName:breed]
                       hasBreeds:self.selectedKind.SubKindsArray.count > 0
                          gender:[self pp_genderOptionForAdModel].storageValue ?: PPAdGenderValueUndefined
                        location:self.selectedAdLocationName ?: @""
                             rtl:Language.isRTL];
}

- (void)pp_refreshSaleActivity {
    BOOL waiting = self.isHydratingMedia || self.isPrefillInProgress || self.loadingTypes;
    [self.saleGuide setLoading:waiting uploading:self.isSubmittingAd];
    self.imageCollection.userInteractionEnabled = !waiting && !self.isSubmittingAd;
    self.modalInPresentation = waiting || self.isSubmittingAd || [self pp_shouldPromptForDraftOptions];
    if (self.navigationController.viewControllers.firstObject == self && self.navigationController.presentingViewController) {
        self.navigationController.modalInPresentation = self.modalInPresentation;
    }
}

- (void)pp_refreshSaleMedia {
    NSMutableIndexSet *videos = [NSMutableIndexSet indexSet];
    NSArray *images = [self.imageCollection guideThumbnailsWithVideoIndexes:videos];
    [self.saleGuide updateImages:images videos:videos canUndo:self.undoSelection != nil];
}

- (void)pp_updateCircularUploadProgress:(CGFloat)progress {
    dispatch_async(dispatch_get_main_queue(), ^{ [self.saleGuide setTransferProgress:progress]; });
}

- (void)pp_handleLanguageDidChange:(NSNotification *)note {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self pp_handleLanguageDidChange:note]; });
        return;
    }
    self.view.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    [self pp_refreshSaleFields];
    [self pp_refreshMediaLocalizedText];
}

- (NSString *)pp_localizedStringForKey:(NSString *)key fallback:(NSString *)fallback
{
    if (key.length == 0) {
        return fallback ?: @"";
    }
    static NSString * const PPMissingLocalizationSentinel = @"__PP_MISSING__";
    NSString *value = [Language get:key alter:PPMissingLocalizationSentinel];
    if (![value isKindOfClass:NSString.class] || value.length == 0 || [value isEqualToString:PPMissingLocalizationSentinel]) {
        return fallback ?: @"";
    }
    return value;
}

- (NSString *)pp_localizedKindDisplayName:(nullable MainKindsModel *)kind
{
    if (!kind) return @"";
    NSString *primary = Language.isRTL ? kind.KindNameAr : kind.KindNameEn;
    NSString *secondary = Language.isRTL ? kind.KindNameEn : kind.KindNameAr;
    NSString *resolved = primary.length > 0 ? primary : (secondary.length > 0 ? secondary : kind.KindName);
    return [PPSafeString(resolved) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

- (NSString *)pp_localizedSubKindDisplayName:(nullable SubKindModel *)subKind
{
    if (!subKind) return @"";
    NSString *primary = Language.isRTL ? subKind.SubKindNameAr : subKind.SubKindNameEn;
    NSString *secondary = Language.isRTL ? subKind.SubKindNameEn : subKind.SubKindNameAr;
    NSString *resolved = primary.length > 0 ? primary : (secondary.length > 0 ? secondary : subKind.SubKindName);
    return [PPSafeString(resolved) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

- (void)pp_refreshMediaLocalizedText
{
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self pp_refreshMediaLocalizedText];
        });
        return;
    }

    self.photoBrowserBridge.useArabic = Language.isRTL;
    self.imageCollection.useArabic = Language.isRTL;
    self.imageCollection.semanticContentAttribute = PPAdCurrentSemanticAttribute();
    NSString *title = [self pp_localizedStringForKey:@"add.images.here"
                                             fallback:@"Add images here"];
    [self.imageCollection setTitle:title icon:nil];
}

- (void)pp_handleMainKindsUpdated:(NSNotification *)note
{
    (void)note;
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self pp_handleMainKindsUpdated:note];
        });
        return;
    }

    NSArray<MainKindsModel *> *kinds = [MKM visibleMainKindsSnapshot];
    if (kinds.count == 0) {
        kinds = [MKM.MainKindsArray copy];
    }
    if (self.adModel.category > 0) {
        MainKindsModel *refreshedKind = [MKM mainKindForID:self.adModel.category];
        if (!refreshedKind) {
            for (MainKindsModel *candidate in kinds) {
                if ([candidate isKindOfClass:MainKindsModel.class] && candidate.ID == self.adModel.category) {
                    refreshedKind = candidate;
                    break;
                }
            }
        }
        if (refreshedKind) {
            self.selectedKind = refreshedKind;

            [self pp_refreshSaleFields];
        }
    }
}

- (NSArray<UIImage *> *)safeMediaOutputArray {
    return [self.imageCollection allImages] ?: @[];
}

- (NSInteger)safeMediaOutputCount {
    return [self.imageCollection imageCount];
}

- (NSString *)pp_authenticatedFirebaseUID
{
    return PPSafeString([FIRAuth auth].currentUser.uid);
}

- (NSString *)pp_submitOwnerID
{
    NSString *authUID = [self pp_authenticatedFirebaseUID];
    if (authUID.length > 0) {
        return authUID;
    }
    return PPSafeString(UserManager.sharedManager.currentUser.ID);
}

- (BOOL)pp_ensureAuthenticatedSessionForSubmit
{
    if ([self pp_authenticatedFirebaseUID].length > 0) {
        return YES;
    }

    NSString *title = [self pp_localizedStringForKey:@"sign_in_required"
                                             fallback:@"Sign in required"];
    NSString *subtitle =
        [self pp_localizedStringForKey:@"ad_submit_session_required"
                              fallback:@"Please sign in again before posting your ad."];
    [PPAlertHelper showErrorIn:self title:title subtitle:subtitle];
    return NO;
}

- (NSString *)pp_storagePathForAdID:(NSString *)adID index:(NSInteger)index
{
    NSString *fileName = [self pp_storageFileNameForAdID:adID index:index];
    return [NSString stringWithFormat:@"pet_ads/%@", fileName];
}

- (NSString *)pp_userFacingSubmitMessageForError:(NSError * _Nullable)error
                                        fallback:(NSString *)fallback
{
    if (![error isKindOfClass:NSError.class]) {
        return fallback;
    }

    if ([error.domain isEqualToString:PPAddNewAdUploadErrorDomain]) {
        return [self pp_localizedStringForKey:@"ad_upload_failed_retry"
                                     fallback:@"We couldn't upload your ad photos right now. Please try again."];
    }

    if ([error.domain isEqualToString:FIRStorageErrorCodeDomain]) {
        if (error.code == FIRStorageErrorCodeUnauthenticated) {
            return [self pp_localizedStringForKey:@"ad_submit_session_required"
                                         fallback:@"Please sign in again before posting your ad."];
        }

        if (error.code == FIRStorageErrorCodeUnauthorized) {
            return [self pp_localizedStringForKey:@"ad_upload_failed_retry"
                                         fallback:@"We couldn't upload your ad photos right now. Please try again."];
        }
    }

    if ([error.domain isEqualToString:FIRFirestoreErrorDomain] &&
        error.code == FIRFirestoreErrorCodePermissionDenied) {
        return [self pp_localizedStringForKey:@"ad_save_failed_retry"
                                     fallback:@"We couldn't save your ad right now. Please try again."];
    }

    NSString *lowerDescription = [[error.localizedDescription ?: @"" lowercaseString] copy];
    if ([lowerDescription containsString:@"permission"] ||
        [lowerDescription containsString:@"unauthorized"]) {
        return [self pp_localizedStringForKey:@"ad_upload_failed_retry"
                                     fallback:@"We couldn't upload your ad photos right now. Please try again."];
    }

    if ([lowerDescription containsString:@"unauthenticated"] ||
        [lowerDescription containsString:@"sign in"]) {
        return [self pp_localizedStringForKey:@"ad_submit_session_required"
                                     fallback:@"Please sign in again before posting your ad."];
    }

    return error.localizedDescription.length ? error.localizedDescription : fallback;
}

#pragma mark - Sale guide actions

- (void)pp_markSaleChanged {
    if (!self.isHydratingFormData && !self.hasUserModifiedForm) {
        self.hasUserModifiedForm = YES;
        [self pp_refreshSaleActivity];
    }
}

- (void)saleClose { [self pp_handleBackNavigation]; }
- (void)saleDraft {
    [self.view endEditing:YES];
    if (!self.isSubmittingAd && !self.isHydratingMedia && !self.isPrefillInProgress) {
        [self presentUnsavedChangesPrompt];
    }
}

- (void)saleTitle:(NSString *)value {
    self.adModel.adTitle = value;
    [self pp_markSaleChanged];
}

- (void)saleAge:(NSInteger)months {
    self.adModel.petAgeMonths = months > 0 ? @(months) : nil;
    [self pp_markSaleChanged];
}

- (void)salePrice:(NSString *)value {
    self.adModel.price = [GM moneyNumberFromInput:value];
    [self pp_markSaleChanged];
}

- (void)saleDescription:(NSString *)value {
    self.adModel.adDescription = value;
    [self pp_markSaleChanged];
}

- (void)saleGender:(NSString *)value {
    [self pp_applyGenderSelectionToAdModel:value];
    [self pp_markSaleChanged];
    [self pp_refreshSaleFields];
}

- (void)saleLocation { [self pp_presentAdLocationPicker]; }

- (NSString *)saleIssueForStep:(NSInteger)step {
    NSCharacterSet *whitespace = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    switch (step) {
        case 0:
            if ((self.mode != AdEditorModeEdit || self.didMutateMediaAfterPrefill) && self.safeMediaOutputCount < 1) {
                return self.imageCollection.allowsVideoSelection ? kLang(@"pp.guide.sale.noMedia") : kLang(@"ad_advice_add_photo");
            }
            if (self.didMutateMediaAfterPrefill && !self.imageCollection.hasSelectedVideos) {
                for (UIImage *image in self.safeMediaOutputArray) {
                    if (image.size.width <= 0 || image.size.height <= 0) return kLang(@"pp.guide.sale.unavailableMedia");
                }
            }
            if (![self.adModel.adTitle stringByTrimmingCharactersInSet:whitespace].length) return kLang(@"ad_advice_enter_title");
            break;
        case 1:
            if (self.adModel.category <= 0) return kLang(@"ad_advice_select_species");
            if (self.adModel.subcategory <= 0 || ![self.selectedKind subKindForID:self.adModel.subcategory]) {
                return kLang(@"ad_advice_select_breed");
            }
            if (self.adModel.petAgeMonths.integerValue <= 0) return kLang(@"ad_advice_enter_age");
            break;
        case 2:
            if (self.adModel.price.doubleValue <= 0.0 || !isfinite(self.adModel.price.doubleValue)) return kLang(@"ad_advice_enter_price");
            if (![self.adModel.adDescription stringByTrimmingCharactersInSet:whitespace].length) return kLang(@"ad_advice_enter_description");
            break;
        case 3:
            if (!self.hasSelectedAdCoordinate || !PPIsValidAdCoordinate(self.selectedAdCoordinate)) return kLang(@"ad_advice_select_location");
            break;
    }
    return nil;
}

- (void)saleSubmit {
    if (self.isSubmittingAd || self.isHydratingMedia || self.isPrefillInProgress) return;
    for (NSInteger i = 0; i < 4; i++) {
        NSString *error = [self saleIssueForStep:i];
        if (error.length) {
            [PPAlertHelper showErrorIn:self title:kLang(@"error") subtitle:error];
            return;
        }
    }
    [self saveFormData:nil];
}

#pragma mark - Ordered media

- (void)saleAdd {
    self.undoSelection = nil;
    [self pp_refreshSaleMedia];
    [self imageCollectionDidRequestAddImage:self.imageCollection];
}

- (BOOL)pp_canChangeMediaAtIndex:(NSInteger)index {
    return !self.isSubmittingAd && !self.isHydratingMedia && !self.isPrefillInProgress &&
           index >= 0 && index < self.safeMediaOutputCount;
}

- (void)saleOpen:(NSInteger)index {
    if (![self pp_canChangeMediaAtIndex:index]) return;
    self.undoSelection = nil;
    [self pp_refreshSaleMedia];
    [self.imageCollection handleImageTapAtIndex:index];
}

- (void)pp_rememberSelection {
    self.undoSelection = [self.imageCollection guideSelectionUndo];
    self.undoWasMutated = self.didMutateMediaAfterPrefill;
}

- (void)saleUndo {
    if (!self.undoSelection || self.isSubmittingAd || self.isHydratingMedia || self.isPrefillInProgress) return;
    dispatch_block_t undo = self.undoSelection;
    self.undoSelection = nil;
    undo();
    self.didMutateMediaAfterPrefill = self.undoWasMutated;
    [self pp_refreshSaleMedia];
}

- (void)saleRemove:(NSInteger)index {
    if (![self pp_canChangeMediaAtIndex:index]) return;
    [self pp_rememberSelection];
    [self.imageCollection removeImageAtIndex:index];
}

- (void)saleMove:(NSInteger)source to:(NSInteger)target {
    if (![self pp_canChangeMediaAtIndex:source] || ![self pp_canChangeMediaAtIndex:target] || source == target) return;
    [self pp_rememberSelection];
    [self.imageCollection collectionView:self.imageCollection.collectionView
                      moveItemAtIndexPath:[NSIndexPath indexPathForItem:source inSection:0]
                              toIndexPath:[NSIndexPath indexPathForItem:target inSection:0]];
}

- (void)saleReplace:(NSInteger)index {
    if (![self pp_canChangeMediaAtIndex:index] || self.presentedViewController) return;
    self.pendingReplacement = index;
    PHPickerConfiguration *config = [PHPickerConfiguration new];
    config.filter = PHPickerFilter.imagesFilter;
    config.selectionLimit = 1;
    PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:config];
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    NSInteger index = self.pendingReplacement;
    NSItemProvider *provider = results.firstObject.itemProvider;
    if (!provider || ![self pp_canChangeMediaAtIndex:index]) {
        [picker dismissViewControllerAnimated:YES completion:nil];
        return;
    }
    self.isHydratingMedia = YES;
    [self pp_refreshSaleActivity];
    __weak typeof(self) weakSelf = self;
    [picker dismissViewControllerAnimated:YES completion:^{
        [provider loadObjectOfClass:UIImage.class completionHandler:^(__kindof id<NSItemProviderReading> object, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!self) return;
                self.isHydratingMedia = NO;
                [self pp_refreshSaleActivity];
                if (error || ![object isKindOfClass:UIImage.class]) {
                    [PPAlertHelper showErrorIn:self title:kLang(@"error") subtitle:kLang(@"pp.guide.sale.badPhoto")];
                    return;
                }
                if (![self pp_canChangeMediaAtIndex:index]) return;
                [self pp_rememberSelection];
                [self.imageCollection replaceImageAtIndex:index withImage:(UIImage *)object];
            });
        }];
    }];
}

- (void)openImagePreviewAtIndex:(NSInteger)index
{
    NSArray<UIImage *> *images = [self.imageCollection guideThumbnailsWithVideoIndexes:[NSMutableIndexSet indexSet]];
    if (images.count == 0 || index < 0 || index >= images.count) return;

    self.photoBrowserBridge.useArabic = Language.isRTL;
    [self.photoBrowserBridge showBrowserFrom:self
                                      images:images
                                  startIndex:index];
}

#pragma mark - PPImageCollectionDelegate

- (void)imageCollection:(PPImageCollection *)collection didUpdateImages:(NSArray<UIImage *> *)images {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self imageCollection:collection didUpdateImages:images];
        });
        return;
    }

    NSLog(@"[PPImages] Updated images count=%ld", (long)images.count);
    if (!self.isHydratingFormData && !self.isHydratingMedia && !self.isPrefillInProgress) {
        self.hasUserModifiedForm = YES;
    }
    if (self.mode == AdEditorModeEdit && !self.isPrefillInProgress && !self.isHydratingMedia) {
        self.didMutateMediaAfterPrefill = YES;
    }
    [self pp_refreshMediaLocalizedText];
    [self pp_refreshSaleMedia];
    [self pp_refreshSaleActivity];
}

- (void)imageCollection:(PPImageCollection *)collection
         didSelectImage:(nonnull UIImage *)selectedImage
                AtIndex:(NSInteger)index
{
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.presentedViewController) {
            return;
        }

        UIView *anchorView = self.view;

        NSString *previewTitle = [self pp_localizedStringForKey:@"preview" fallback:@"Preview"];
        NSString *editTitle = [self pp_localizedStringForKey:@"edit" fallback:@"Edit"];
        NSArray<NSString *> *titles = @[previewTitle, editTitle];
        NSArray<UIImage *> *icons = @[
            [UIImage systemImageNamed:@"eye"],
            [UIImage systemImageNamed:@"slider.horizontal.3"]
        ];

        __weak typeof(self) weakSelf = self;
        [PPMenuHelper presentActionSheetFromViewController:self
                                                sourceView:anchorView
                                                    titles:titles
                                                    images:icons
                                              destructive:nil
                                                  handler:^(NSInteger menuIndex, NSString *title) {
            if (menuIndex == 0) {
                [weakSelf openImagePreviewAtIndex:index];
            } else if (menuIndex == 1) {
                [collection presentEditorForImageAtIndex:index fromViewController:weakSelf];
            }
        }];
    });
}

- (void)imageCollectionDidRequestAddImage:(PPImageCollection *)collection {
    dispatch_async(dispatch_get_main_queue(), ^{
        if ([self safeMediaOutputCount] >= collection.maxImageCount) {
            NSString *title = [self pp_localizedStringForKey:@"max_images_reached"
                                                     fallback:@"Maximum images reached"];
            NSString *subtitle = [NSString stringWithFormat:@"%@ %ld",
                                  [self pp_localizedStringForKey:@"max_images_hint" fallback:@"You can upload up to"],
                                  (long)collection.maxImageCount];
            [PPAlertHelper showErrorIn:self title:title subtitle:subtitle];
            return;
        }
        [collection presentPickerFromViewController:self];
    });
}

#pragma mark - Prefill for Editing

- (void)pp_finishPrefillFlow
{
    dispatch_async(dispatch_get_main_queue(), ^{
        self.isPrefillInProgress = NO;
        [self pp_refreshSaleActivity];
    });
}

- (void)prefillPhotosForEdit
{
    self.isPrefillInProgress = YES;
    [self pp_refreshSaleActivity];

    NSArray<NSDictionary *> *mediaMetadata = [self.adModel.imageItemsRaw isKindOfClass:NSArray.class] ? self.adModel.imageItemsRaw : @[];
    if (mediaMetadata.count == 0 && self.adModel.imageItems.count > 0) {
        NSMutableArray<NSDictionary *> *legacyItems = [NSMutableArray arrayWithCapacity:self.adModel.imageItems.count];
        for (PetImageItem *item in self.adModel.imageItems) {
            NSDictionary *dict = [item toDictionary];
            if (dict) {
                [legacyItems addObject:dict];
            }
        }
        mediaMetadata = legacyItems.copy;
    }

    if (mediaMetadata.count == 0) {
        [self pp_finishPrefillFlow];
        return;
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        self.imageCollection.userInteractionEnabled = NO;
    });

    [self.imageCollection preloadMediaMetadata:mediaMetadata completion:^{
        dispatch_async(dispatch_get_main_queue(), ^{
            NSLog(@"Prefilled %ld media item(s) for editing", (long)mediaMetadata.count);
            [self pp_refreshSaleMedia];
            [self pp_refreshMediaLocalizedText];
        });
        [self pp_finishPrefillFlow];
    }];
}

#pragma mark - Upload Handling (Fixed)

- (NSError *)pp_uploadErrorWithCode:(NSInteger)code description:(NSString *)description
{
    NSString *message = description.length ? description : @"Image upload failed.";
    return [NSError errorWithDomain:PPAddNewAdUploadErrorDomain
                               code:code
                           userInfo:@{NSLocalizedDescriptionKey: message}];
}

- (void)pp_cleanupFailedCreatedAd:(PetAd *)ad
                    originalError:(NSError *)error
{
    if (ad.adID.length == 0) {
        [self pp_handleSubmitFailure:error];
        return;
    }

    [[PetAdManager sharedManager] deletePetAd:ad completion:^(NSError *cleanupError) {
        if (cleanupError) {
            NSLog(@"⚠️ [CreateAd] Failed to rollback ad %@ after submit error: %@",
                  ad.adID,
                  cleanupError.localizedDescription ?: @"Unknown cleanup error");
        }
        [self pp_handleSubmitFailure:error];
    }];
}

- (BOOL)pp_validateCreateHasAtLeastOneImage
{
    if ([self safeMediaOutputCount] > 0) {
        return YES;
    }

    NSString *title = [self pp_localizedStringForKey:@"add_images_required"
                                             fallback:@"Add at least one image"];
    NSString *subtitle = [self pp_localizedStringForKey:@"add_images_required_desc"
                                                fallback:@"Please add at least one image before posting your ad."];
    [PPAlertHelper showErrorIn:self title:title subtitle:subtitle];
    return NO;
}

- (UIImage *)pp_normalizedImageForUpload:(UIImage *)image
{
    if (!image) return nil;
    if (image.size.width <= 0.0 || image.size.height <= 0.0) return nil;

    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.opaque = NO;
    format.scale = image.scale > 0 ? image.scale : UIScreen.mainScreen.scale;

    UIGraphicsImageRenderer *renderer =
        [[UIGraphicsImageRenderer alloc] initWithSize:image.size format:format];
    UIImage *normalized = [renderer imageWithActions:^(UIGraphicsImageRendererContext * _Nonnull rendererContext) {
        [image drawInRect:CGRectMake(0, 0, image.size.width, image.size.height)];
    }];
    return normalized ?: image;
}

- (void)uploadUIImages:(NSArray<UIImage *> *)images
                 forAd:(PetAd *)ad
            completion:(void (^)(PetAd *_Nullable updatedAd, NSError *_Nullable error))completion
{
    NSLog(@"🟢 [uploadUIImages] START | adID=%@ | images=%lu",
          ad.adID, (unsigned long)images.count);

    if (ad.adID.length == 0) {
        if (completion) completion(nil, [self pp_uploadErrorWithCode:400 description:@"Missing adID for image upload."]);
        return;
    }

    if (images.count == 0) {
        NSLog(@"⚠️ [uploadUIImages] No images, returning immediately");
        ad.imageItems = @[];
        self.finalImageItems = @[];
        if (completion) completion(ad, nil);
        return;
    }

    NSMutableArray<UIImage *> *normalizedImages = [NSMutableArray arrayWithCapacity:images.count];
    for (NSInteger idx = 0; idx < images.count; idx++) {
        UIImage *normalized = [self pp_normalizedImageForUpload:images[idx]];
        if (!normalized) {
            if (completion) completion(nil, [self pp_uploadErrorWithCode:401
                                                             description:[NSString stringWithFormat:@"Failed to prepare image at index %ld.", (long)idx]]);
            return;
        }
        [normalizedImages addObject:normalized];
    }

    FIRStorage *storage = [FIRStorage storage];
    FIRStorageReference *rootRef = storage.reference;

    dispatch_group_t group = dispatch_group_create();
    NSMutableArray *items = [NSMutableArray arrayWithCapacity:normalizedImages.count];
    dispatch_queue_t stateQueue = dispatch_queue_create("com.purepets.addnewad.upload", DISPATCH_QUEUE_SERIAL);
    __block NSMutableDictionary<NSNumber *, NSNumber *> *progressByIndex = [NSMutableDictionary dictionaryWithCapacity:normalizedImages.count];
    __block NSError *firstError = nil;

    for (NSInteger i = 0; i < normalizedImages.count; i++) {
        [items addObject:[NSNull null]];
        progressByIndex[@(i)] = @(0.0);
    }
    [self pp_updateCircularUploadProgress:0.0];

    for (NSInteger idx = 0; idx < normalizedImages.count; idx++) {

        UIImage *img = normalizedImages[idx];
        if (!img) {
            NSLog(@"❌ [uploadUIImages] Image at index %ld is nil", (long)idx);
            dispatch_sync(stateQueue, ^{
                if (!firstError) {
                    firstError = [self pp_uploadErrorWithCode:402
                                                   description:[NSString stringWithFormat:@"Image at index %ld is empty.", (long)idx]];
                }
            });
            continue;
        }

        NSLog(@"⬆️ [uploadUIImages] Uploading image %ld/%lu",
              (long)(idx + 1), (unsigned long)normalizedImages.count);

        dispatch_group_enter(group);

        NSData *data = UIImageJPEGRepresentation(img, 0.75);
        if (!data) {
            NSLog(@"❌ [uploadUIImages] Failed to encode image at index %ld", (long)idx);
            dispatch_sync(stateQueue, ^{
                if (!firstError) {
                    firstError = [self pp_uploadErrorWithCode:403
                                                   description:[NSString stringWithFormat:@"Failed to encode image at index %ld.", (long)idx]];
                }
            });
            dispatch_group_leave(group);
            continue;
        }

        NSString *storagePath = [self pp_storagePathForAdID:ad.adID index:idx];
        FIRStorageMetadata *metadata = [[FIRStorageMetadata alloc] init];
        metadata.contentType = @"image/jpeg";
        metadata.customMetadata = @{
            @"uploaded_by": [self pp_submitOwnerID] ?: @"",
            @"entity_type": @"ads",
            @"entity_id": ad.adID ?: @""
        };

        FIRStorageReference *ref =
        [rootRef child:storagePath];

        FIRStorageUploadTask *uploadTask =
            [ref putData:data metadata:metadata completion:^(FIRStorageMetadata *meta, NSError *error) {

            if (error) {
                NSLog(@"❌ [uploadUIImages] Upload failed idx=%ld | %@",
                      (long)idx, error.localizedDescription);
                dispatch_sync(stateQueue, ^{
                    if (!firstError) {
                        firstError = error;
                    }
                    progressByIndex[@(idx)] = @(1.0);
                });
                __block CGFloat overallProgress = 0.0;
                dispatch_sync(stateQueue, ^{
                    double total = 0.0;
                    for (NSNumber *value in progressByIndex.allValues) {
                        total += value.doubleValue;
                    }
                    overallProgress = (CGFloat)(total / (double)normalizedImages.count);
                });
                [self pp_updateCircularUploadProgress:overallProgress];
                dispatch_group_leave(group);
                return;
            }

            NSLog(@"✅ [uploadUIImages] Upload success idx=%ld", (long)idx);

            [ref downloadURLWithCompletion:^(NSURL *url, NSError *error2) {

                if (!url) {
                    NSLog(@"❌ [uploadUIImages] URL fetch failed idx=%ld | %@",
                          (long)idx, error2.localizedDescription);
                    dispatch_sync(stateQueue, ^{
                        if (!firstError) {
                            firstError = error2 ?: [self pp_uploadErrorWithCode:404 description:@"Failed to fetch uploaded image URL."];
                        }
                    });
                    dispatch_group_leave(group);
                    return;
                }

                NSLog(@"🔗 [uploadUIImages] Got download URL idx=%ld", (long)idx);

                // 🔥 BlurHash generation happens HERE
                [PPBlurHashGenerator generateBlurHashFromImage:img
                                                     completion:^(NSString *hash) {

                    NSLog(@"🎨 [uploadUIImages] BlurHash generated idx=%ld | %@",
                          (long)idx, hash.length > 0 ? @"YES" : @"NO");

                    PetImageItem *item =
                    [PetImageItem itemWithURL:url.absoluteString
                                        width:img.size.width
                                       height:img.size.height
                                     blurHash:hash];

                    dispatch_sync(stateQueue, ^{
                        items[idx] = item ?: [NSNull null];
                        progressByIndex[@(idx)] = @(1.0);
                    });

                    __block CGFloat overallProgress = 0.0;
                    dispatch_sync(stateQueue, ^{
                        double total = 0.0;
                        for (NSNumber *value in progressByIndex.allValues) {
                            total += value.doubleValue;
                        }
                        overallProgress = (CGFloat)(total / (double)normalizedImages.count);
                    });
                    [self pp_updateCircularUploadProgress:overallProgress];

                    NSLog(@"📦 [uploadUIImages] ImageItem ready idx=%ld", (long)idx);

                    dispatch_group_leave(group);
                }];
            }];
        }];

        [uploadTask observeStatus:FIRStorageTaskStatusProgress handler:^(FIRStorageTaskSnapshot *snapshot) {
            NSProgress *taskProgress = snapshot.progress;
            if (!taskProgress) {
                return;
            }
            double current = 0.0;
            if (taskProgress.totalUnitCount > 0) {
                current = (double)taskProgress.completedUnitCount / (double)taskProgress.totalUnitCount;
            }
            current = MIN(1.0, MAX(0.0, current));

            __block CGFloat overallProgress = 0.0;
            dispatch_sync(stateQueue, ^{
                progressByIndex[@(idx)] = @(current);
                double total = 0.0;
                for (NSNumber *value in progressByIndex.allValues) {
                    total += value.doubleValue;
                }
                overallProgress = (CGFloat)(total / (double)normalizedImages.count);
            });
            [self pp_updateCircularUploadProgress:overallProgress];
        }];
    }

    dispatch_group_notify(group, dispatch_get_main_queue(), ^{

        NSMutableArray<PetImageItem *> *finalItems = [NSMutableArray array];
        for (id obj in [items copy]) {
            if ([obj isKindOfClass:PetImageItem.class]) {
                [finalItems addObject:obj];
            }
        }

        NSLog(@"🏁 [uploadUIImages] FINISHED | validItems=%lu",
              (unsigned long)finalItems.count);

        if (firstError) {
            if (completion) completion(nil, firstError);
            return;
        }

        if (finalItems.count != normalizedImages.count) {
            if (completion) completion(nil, [self pp_uploadErrorWithCode:405
                                                             description:@"Not all images were uploaded successfully."]);
            return;
        }

        // 🔑 SINGLE SOURCE OF TRUTH
        self.finalImageItems = finalItems;
        ad.imageItems = finalItems;
        [self pp_refreshSaleMedia];
        [self pp_updateCircularUploadProgress:1.0];

        NSLog(@"🧠 [uploadUIImages] Assigned imageItems to adID=%@",
              ad.adID);

        // ✅ Upload finished — images are now on the model
        if (completion) completion(ad, nil);
    });
}

- (NSString *)pp_storageFileNameForAdID:(NSString *)adID index:(NSInteger)index
{
    NSString *safeAdID = adID.length ? adID : @"ad";
    NSString *token = [NSUUID.UUID.UUIDString lowercaseString];
    return [NSString stringWithFormat:@"%@_%03ld_%@.jpg", safeAdID, (long)index, token];
}

#pragma mark - Cleanup

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    BOOL exiting = self.isMovingFromParentViewController || self.isBeingDismissed || self.navigationController.isBeingDismissed;
    if (exiting) {
        [self.navigationController setNavigationBarHidden:NO animated:animated];
        [self pp_setPremiumTabDockHidden:NO animated:animated];
    }
    NSLog(@"[PPImages] viewWillDisappear - preserving media state");
}

- (void)viewDidDisappear:(BOOL)animated
{
    [super viewDidDisappear:animated];
}

- (NSString *)draftStorageKey
{
    if (self.draftKey.length) return self.draftKey;
    NSString *currentUserID = PPSafeString(UserManager.sharedManager.currentUser.ID);
    if (!currentUserID.length) currentUserID = [self pp_authenticatedFirebaseUID];
    if (!currentUserID.length) currentUserID = NSUUID.UUID.UUIDString;
    if (self.mode == AdEditorModeEdit && self.editingAd.adID.length) {
        return [NSString stringWithFormat:@"%@.edit.%@.%@",
                PPAddNewAdDraftDefaultsPrefix,
                self.editingAd.adID,
                currentUserID];
    }

    // A free-form entry must reopen the same draft after species selection.
    NSInteger kindID = self.selectedMainKind.ID;
    return [NSString stringWithFormat:@"%@.create.%ld.%@",
            PPAddNewAdDraftDefaultsPrefix,
            (long)kindID,
            currentUserID];
}

- (NSString *)draftDirectoryPath
{
    NSString *draftID = [[[self draftStorageKey]
                          stringByReplacingOccurrencesOfString:@"." withString:@"_"]
                         stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
    NSString *store = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject;
    NSString *root = [store stringByAppendingPathComponent:@"pp_form_drafts"];
    return [root stringByAppendingPathComponent:draftID];
}

- (BOOL)hasSavedDraft
{
    return [[[NSUserDefaults standardUserDefaults] objectForKey:[self draftStorageKey]] isKindOfClass:NSDictionary.class];
}

- (NSData *)archivedDraftDataForObject:(id)object
{
    if (!object) return nil;

    if (@available(iOS 11.0, *)) {
        return [NSKeyedArchiver archivedDataWithRootObject:object
                                     requiringSecureCoding:NO
                                                     error:nil];
    }

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return [NSKeyedArchiver archivedDataWithRootObject:object];
#pragma clang diagnostic pop
}

- (id)unarchivedDraftObjectFromData:(NSData *)data
{
    if (![data isKindOfClass:NSData.class] || data.length == 0) return nil;

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return [NSKeyedUnarchiver unarchiveObjectWithData:data];
#pragma clang diagnostic pop
}

- (NSDictionary *)draftFormDataSnapshot
{
    NSMutableDictionary *snapshot = [NSMutableDictionary dictionary];

    NSString *title = [PPSafeString([self fieldForTag:@"adTitle"].value) stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (title.length) {
        snapshot[@"adTitle"] = title;
    }

    MainKindsModel *mainKind = self.selectedMainKind;
    if (!mainKind && [[self fieldForTag:kcategory].value isKindOfClass:MainKindsModel.class]) {
        mainKind = (MainKindsModel *)[self fieldForTag:kcategory].value;
    }
    if (!mainKind) {
        mainKind = self.selectedKind;
    }
    if (mainKind.ID > 0) {
        snapshot[@"categoryID"] = @(mainKind.ID);
    }

    SubKindModel *subKind = [[self fieldForTag:ksubcategory].value isKindOfClass:SubKindModel.class]
        ? (SubKindModel *)[self fieldForTag:ksubcategory].value
        : nil;
    if (subKind.ID > 0) {
        snapshot[@"subcategoryID"] = @(subKind.ID);
    }

    PPAdGenderOption *genderOption = [self pp_genderOptionFromValue:[self fieldForTag:@"isFemale"].value];
    if (genderOption.storageValue.length > 0) {
        snapshot[PPAdGenderDraftKey] = genderOption.storageValue;
        if ([genderOption.storageValue isEqualToString:PPAdGenderValueFemale] ||
            [genderOption.storageValue isEqualToString:PPAdGenderValueMale]) {
            snapshot[@"isFemale"] = @([genderOption.storageValue isEqualToString:PPAdGenderValueFemale]);
        }
    }

    if ([[self fieldForTag:kpetAge].value respondsToSelector:@selector(integerValue)]) {
        NSInteger age = [[self fieldForTag:kpetAge].value integerValue];
        if (age > 0) {
            snapshot[@"petAgeMonths"] = @(age);
        }
    }

    NSNumber *snapshotPrice = [GM moneyNumberFromInput:[self fieldForTag:kprice].value];
    if (snapshotPrice.doubleValue > 0.0) {
        snapshot[@"price"] = snapshotPrice;
    }

    NSString *desc = [PPSafeString([self fieldForTag:kdesc].value) stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (desc.length) {
        snapshot[@"desc"] = desc;
    }

    NSString *locationName = PPSafeString(self.selectedAdLocationName.length ? self.selectedAdLocationName : [self fieldForTag:kadLocation].value);
    if (locationName.length) {
        snapshot[@"locationName"] = locationName;
    }

    if (self.hasSelectedAdCoordinate && PPIsValidAdCoordinate(self.selectedAdCoordinate)) {
        snapshot[@"latitude"] = @(self.selectedAdCoordinate.latitude);
        snapshot[@"longitude"] = @(self.selectedAdCoordinate.longitude);
    }

    snapshot[@"guideStep"] = @(self.saleGuide.draftStep);
    snapshot[PPAddNewAdDraftMediaMutatedKey] = @(self.didMutateMediaAfterPrefill);
    return snapshot.copy;
}

- (NSString *)writeDraftImage:(UIImage *)image
                        named:(NSString *)fileName
                    directory:(NSString *)directory
{
    if (!image || fileName.length == 0 || directory.length == 0) return nil;

    NSData *imageData = UIImageJPEGRepresentation(image, 0.88);
    if (!imageData) {
        imageData = UIImagePNGRepresentation(image);
    }
    if (!imageData) return nil;

    NSString *path = [directory stringByAppendingPathComponent:fileName];
    return [imageData writeToFile:path atomically:YES] ? path : nil;
}

- (NSArray<UIImage *> *)imagesFromDraftPaths:(NSArray<NSString *> *)paths
{
    NSMutableArray<UIImage *> *images = [NSMutableArray array];
    for (NSString *path in paths) {
        if (![path isKindOfClass:NSString.class] || path.length == 0) continue;
        UIImage *image = [self pp_downsampledDraftImageAtPath:path maxPixelSize:PPAddNewAdDraftImageMaxPixelSize];
        if (image) {
            [images addObject:image];
        }
    }
    return images.copy;
}

- (UIImage *)pp_downsampledDraftImageAtPath:(NSString *)path
                               maxPixelSize:(CGFloat)maxPixelSize
{
    if (![path isKindOfClass:NSString.class] || path.length == 0) {
        return nil;
    }

    NSURL *fileURL = [NSURL fileURLWithPath:path];
    NSDictionary *sourceOptions = @{
        (NSString *)kCGImageSourceShouldCache : @NO
    };
    CGImageSourceRef source =
        CGImageSourceCreateWithURL((__bridge CFURLRef)fileURL, (__bridge CFDictionaryRef)sourceOptions);
    if (!source) {
        return [UIImage imageWithContentsOfFile:path];
    }

    NSDictionary *thumbnailOptions = @{
        (NSString *)kCGImageSourceCreateThumbnailFromImageAlways : @YES,
        (NSString *)kCGImageSourceCreateThumbnailWithTransform : @YES,
        (NSString *)kCGImageSourceShouldCacheImmediately : @NO,
        (NSString *)kCGImageSourceThumbnailMaxPixelSize : @((NSInteger)MAX(1.0, maxPixelSize))
    };
    CGImageRef thumbnail =
        CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)thumbnailOptions);
    CFRelease(source);

    if (!thumbnail) {
        return [UIImage imageWithContentsOfFile:path];
    }

    UIImage *image =
        [UIImage imageWithCGImage:thumbnail
                            scale:1.0
                      orientation:UIImageOrientationUp];
    CGImageRelease(thumbnail);
    return image;
}

- (void)pp_restoreDraftImagesFromPaths:(NSArray<NSString *> *)paths
{
    NSArray<NSString *> *imagePaths =
        [paths isKindOfClass:NSArray.class] ? [paths copy] : @[];

    self.isHydratingMedia = YES;
    [self.imageCollection clearAllImages];

    if (imagePaths.count == 0) {
        self.isHydratingMedia = NO;
        [self pp_refreshSaleActivity];
        return;
    }

    [self pp_refreshSaleActivity];

    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) {
            return;
        }

        NSArray<UIImage *> *draftImages = [self imagesFromDraftPaths:imagePaths];
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) {
                return;
            }

            if (draftImages.count > 0) {
                [strongSelf.imageCollection addImages:draftImages];
            }
            strongSelf.isHydratingMedia = NO;
            [strongSelf pp_refreshSaleMedia];
            [strongSelf pp_refreshSaleActivity];
        });
    });
}

- (void)clearSavedDraft
{
    [[NSFileManager defaultManager] removeItemAtPath:[self draftDirectoryPath] error:nil];
    NSUserDefaults *prefs = [NSUserDefaults standardUserDefaults];
    [prefs removeObjectForKey:[self draftStorageKey]];
    [prefs synchronize];
}


- (void)pp_loadGuidedFiles:(NSArray<NSDictionary *> *)files folder:(NSString *)folder {
    self.isHydratingMedia = YES;
    [self pp_refreshSaleActivity];
    NSString *root = [[self draftDirectoryPath] stringByAppendingPathComponent:folder.lastPathComponent];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSMutableArray *entries = [NSMutableArray array];
        for (NSDictionary *file in files) {
            NSMutableDictionary *entry = [file mutableCopy];
            NSString *name = file[@"poster"];
            if (![name isKindOfClass:NSString.class]) break;
            NSString *path = [root stringByAppendingPathComponent:name.lastPathComponent];
            UIImage *image = [self pp_downsampledDraftImageAtPath:path maxPixelSize:PPAddNewAdDraftImageMaxPixelSize];
            if (!image) break;
            entry[@"image"] = image;
            NSString *movie = file[@"movie"];
            if ([movie isKindOfClass:NSString.class]) {
                NSString *moviePath = [root stringByAppendingPathComponent:movie.lastPathComponent];
                if (![NSFileManager.defaultManager fileExistsAtPath:moviePath]) break;
                entry[@"video_url"] = [NSURL fileURLWithPath:moviePath];
            }
            [entries addObject:entry.copy];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            BOOL restored = entries.count == files.count && [self.imageCollection restoreGuidedEntries:entries];
            self.isHydratingMedia = NO;
            [self pp_refreshSaleActivity];
            if (!restored) {
                self.saleGuide.draftStep = 0;
                if (self.editingAd) {
                    self.didMutateMediaAfterPrefill = NO;
                    [self prefillPhotosForEdit];
                }
                [PPAlertHelper showErrorIn:self title:kLang(@"error") subtitle:kLang(@"pp.guide.sale.unavailable")];
            }
        });
    });
}

- (void)saveDraftForLater
{
    if (self.isHydratingMedia || self.isSubmittingAd) return;
    NSString *key = self.draftKey;
    NSString *root = [self draftDirectoryPath];
    NSString *folder = NSUUID.UUID.UUIDString;
    NSString *directory = [root stringByAppendingPathComponent:folder];
    NSMutableDictionary *snapshot = [self.draftFormDataSnapshot mutableCopy];
    NSArray<NSDictionary *> *entries = [self.imageCollection pp_selectedMediaEntriesSnapshot];
    NSInteger count = self.safeMediaOutputCount;
    if (self.editingAd && !self.didMutateMediaAfterPrefill) {
        entries = @[];
        count = 0;
    }
    self.isHydratingMedia = YES;
    [self pp_refreshSaleActivity];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSFileManager *fm = NSFileManager.defaultManager;
        NSMutableArray *files = [NSMutableArray array];
        BOOL ready = [fm createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:nil];
        for (NSDictionary *item in entries) {
            @autoreleasepool {
                NSString *name = [NSString stringWithFormat:@"media_%lu.jpg", (unsigned long)files.count];
                if (![self writeDraftImage:item[@"image"] named:name directory:directory]) break;
                NSMutableDictionary *file = [@{@"poster": name, @"media_type": item[@"media_type"]} mutableCopy];
                if (item[@"existing_metadata"]) file[@"existing_metadata"] = item[@"existing_metadata"];
                NSURL *source = item[@"video_url"];
                if (source.isFileURL) {
                    NSString *movie = [NSString stringWithFormat:@"clip_%lu.%@", (unsigned long)files.count,
                                       source.pathExtension.length ? source.pathExtension : @"mov"];
                    NSString *target = [directory stringByAppendingPathComponent:movie];
                    if (![fm copyItemAtPath:source.path toPath:target error:nil]) break;
                    file[@"movie"] = movie;
                } else if ([item[@"media_type"] isEqual:@"video"] && !item[@"existing_metadata"]) {
                    break;
                }
                [files addObject:file.copy];
            }
        }
        snapshot[@"guideMedia"] = files.copy;
        NSData *form = ready && files.count == count ? [self archivedDraftDataForObject:snapshot] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            self.isHydratingMedia = NO;
            [self pp_refreshSaleActivity];
            if (!form) {
                [fm removeItemAtPath:directory error:nil];
                [PPAlertHelper showErrorIn:self title:kLang(@"error") subtitle:kLang(@"ad_save_failed_retry")];
                return;
            }
            NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
            NSString *previous = [prefs dictionaryForKey:key][@"guideFolder"];
            [prefs setObject:@{PPAddNewAdDraftFormDataKey:form, @"guideFolder":folder} forKey:key];
            if ([previous isKindOfClass:NSString.class] && [[NSUUID alloc] initWithUUIDString:previous]) {
                dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
                    [fm removeItemAtPath:[root stringByAppendingPathComponent:previous] error:nil];
                });
            }
            [self pp_dismissForm];
        });
    });
}
- (nullable PPAdGenderOption *)pp_genderOptionForStorageValue:(NSString *)storageValue
{
    NSArray<PPAdGenderOption *> *options = [self pp_genderSelectorOptions];
    NSString *normalized = [[PPSafeString(storageValue) lowercaseString] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (normalized.length == 0) return nil;
    for (PPAdGenderOption *option in options) {
        if ([option.storageValue isEqualToString:normalized]) {
            return option;
        }
    }
    return nil;
}

- (nullable PPAdGenderOption *)pp_genderOptionForLegacyFemaleValue:(BOOL)isFemale
{
    return [self pp_genderOptionForStorageValue:(isFemale ? PPAdGenderValueFemale : PPAdGenderValueMale)];
}

- (NSArray<PPAdGenderOption *> *)pp_genderSelectorOptions
{
    return @[
        [PPAdGenderOption optionWithStorageValue:PPAdGenderValueMale
                                  localizedTitle:[self pp_localizedStringForKey:@"Male" fallback:@"Male"]
                                 systemImageName:@"male"],
        [PPAdGenderOption optionWithStorageValue:PPAdGenderValueFemale
                                  localizedTitle:[self pp_localizedStringForKey:@"Female" fallback:@"Female"]
                                 systemImageName:@"female"],
        [PPAdGenderOption optionWithStorageValue:PPAdGenderValueUndefined
                                  localizedTitle:[self pp_localizedStringForKey:@"ad_gender_unspecified" fallback:@"Unspecified"]
                                 systemImageName:@"questionmark.circle"]
    ];
}

- (nullable PPAdGenderOption *)pp_genderOptionFromValue:(id)value
{
    if ([value isKindOfClass:PPAdGenderOption.class]) {
        return value;
    }

    if ([value isKindOfClass:NSNumber.class]) {
        return [self pp_genderOptionForLegacyFemaleValue:[value boolValue]];
    }

    if ([value isKindOfClass:NSString.class]) {
        NSString *normalized =
            [[[PPSafeString(value) lowercaseString] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]
                stringByReplacingOccurrencesOfString:@" " withString:@"_"];
        PPAdGenderOption *storageOption = [self pp_genderOptionForStorageValue:normalized];
        if (storageOption) return storageOption;

        NSString *raw = PPSafeString(value);
        for (PPAdGenderOption *option in [self pp_genderSelectorOptions]) {
            if ([raw isEqualToString:option.localizedTitle] ||
                [normalized isEqualToString:[[option.localizedTitle lowercaseString] stringByReplacingOccurrencesOfString:@" " withString:@"_"]]) {
                return option;
            }
        }
    }

    if ([value respondsToSelector:@selector(formDisplayText)]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        NSString *display = [value performSelector:@selector(formDisplayText)];
#pragma clang diagnostic pop
        return [self pp_genderOptionFromValue:display];
    }

    return nil;
}

- (nullable PPAdGenderOption *)pp_genderOptionForAdModel
{
    PPAdGenderOption *stored = [self pp_genderOptionForStorageValue:self.adModel.gender];
    if (stored) return stored;

    if (self.mode == AdEditorModeEdit || self.editingAd) {
        return [self pp_genderOptionForLegacyFemaleValue:self.adModel.isFemale];
    }

    return nil;
}

- (void)pp_applyGenderSelectionToAdModel:(id)value
{
    PPAdGenderOption *option = [self pp_genderOptionFromValue:value];
    if (!option) return;

    self.adModel.gender = option.storageValue;
    if ([option.storageValue isEqualToString:PPAdGenderValueFemale]) {
        self.adModel.isFemale = YES;
    } else {
        self.adModel.isFemale = NO;
    }
}

- (nullable PPAdFormField *)fieldForTag:(NSString *)tag
{
    PPAdFormField *f = [PPAdFormField new];
    if ([tag isEqualToString:@"adTitle"]) {
        f.value = self.adModel.adTitle;
    } else if ([tag isEqualToString:kcategory]) {
        f.value = self.selectedKind;
    } else if ([tag isEqualToString:ksubcategory]) {
        f.value = [self.selectedKind subKindForID:self.adModel.subcategory];
    } else if ([tag isEqualToString:kpetAge]) {
        f.value = self.adModel.petAgeMonths;
    } else if ([tag isEqualToString:@"isFemale"]) {
        f.value = [self pp_genderOptionForAdModel];
    } else if ([tag isEqualToString:kprice]) {
        f.value = self.adModel.price;
    } else if ([tag isEqualToString:kadLocation]) {
        f.value = self.selectedAdLocationName;
    } else if ([tag isEqualToString:kdesc]) {
        f.value = self.adModel.adDescription;
    }
    return f;
}

- (BOOL)restoreDraftIfNeeded
{
    NSDictionary *payload = [[NSUserDefaults standardUserDefaults] objectForKey:[self draftStorageKey]];
    if (![payload isKindOfClass:NSDictionary.class]) {
        return NO;
    }

    NSDictionary *storedValues = [self unarchivedDraftObjectFromData:payload[PPAddNewAdDraftFormDataKey]];
    if (![storedValues isKindOfClass:NSDictionary.class]) {
        [self clearSavedDraft];
        return NO;
    }

    self.isHydratingFormData = YES;

    NSString *title = PPSafeString(storedValues[@"adTitle"]);
    if (title.length) {
        self.adModel.adTitle = title;
    }

    MainKindsModel *mainKind = self.selectedMainKind;
    NSNumber *mainKindID = storedValues[@"categoryID"];
    if (!mainKind && [mainKindID respondsToSelector:@selector(integerValue)]) {
        mainKind = [MKM mainKindForID:mainKindID.integerValue];
    }

    if (mainKind) {
        self.selectedKind = mainKind;
        self.adModel.category = mainKind.ID;
    }

    NSNumber *subKindID = storedValues[@"subcategoryID"];
    if ([subKindID respondsToSelector:@selector(integerValue)] && self.selectedKind) {
        SubKindModel *subKind = nil;
        for (SubKindModel *candidate in self.selectedKind.SubKindsArray) {
            if (candidate.ID == subKindID.integerValue) {
                subKind = candidate;
                break;
            }
        }
        if (subKind) {
            self.adModel.subcategory = subKind.ID;
        }
    }

    PPAdGenderOption *storedGenderOption = [self pp_genderOptionForStorageValue:storedValues[PPAdGenderDraftKey]];
    if (storedGenderOption) {
        [self pp_applyGenderSelectionToAdModel:storedGenderOption];
    } else if (storedValues[@"isFemale"] != nil) {
        PPAdGenderOption *legacyGenderOption = [self pp_genderOptionForLegacyFemaleValue:[storedValues[@"isFemale"] boolValue]];
        if (legacyGenderOption) {
            [self pp_applyGenderSelectionToAdModel:legacyGenderOption];
        }
    }

    if ([storedValues[@"petAgeMonths"] respondsToSelector:@selector(integerValue)]) {
        self.adModel.petAgeMonths = storedValues[@"petAgeMonths"];
    }

    NSNumber *restoredPrice = [GM moneyNumberFromInput:storedValues[@"price"]];
    if (restoredPrice) {
        self.adModel.price = restoredPrice;
    }

    NSString *desc = PPSafeString(storedValues[@"desc"]);
    if (desc.length) {
        self.adModel.adDescription = desc;
    }

    NSString *locationName = PPSafeString(storedValues[@"locationName"]);
    NSNumber *latitude = storedValues[@"latitude"];
    NSNumber *longitude = storedValues[@"longitude"];
    if (locationName.length) {
        self.selectedAdLocationName = locationName;
        self.adModel.locationName = locationName;
    }
    if ([latitude respondsToSelector:@selector(doubleValue)] &&
        [longitude respondsToSelector:@selector(doubleValue)]) {
        CLLocationCoordinate2D coordinate =
        CLLocationCoordinate2DMake(latitude.doubleValue, longitude.doubleValue);
        if (PPIsValidAdCoordinate(coordinate)) {
            self.selectedAdCoordinate = coordinate;
            self.hasSelectedAdCoordinate = YES;
            self.adModel.latitude = coordinate.latitude;
            self.adModel.longitude = coordinate.longitude;
        }
    }

    self.saleGuide.draftStep = [storedValues[@"guideStep"] integerValue];
    self.didMutateMediaAfterPrefill = [storedValues[PPAddNewAdDraftMediaMutatedKey] boolValue];
    self.hasUserModifiedForm = NO;
    self.isHydratingFormData = NO;
    // Preserve the original media metadata (including videos) when only text was edited.
    if (self.mode == AdEditorModeEdit && !self.didMutateMediaAfterPrefill) {
        [self prefillPhotosForEdit];
    } else if ([storedValues[@"guideMedia"] isKindOfClass:NSArray.class] &&
               [payload[@"guideFolder"] isKindOfClass:NSString.class] &&
               [[NSUUID alloc] initWithUUIDString:payload[@"guideFolder"]]) {
        [self pp_loadGuidedFiles:storedValues[@"guideMedia"] folder:payload[@"guideFolder"]];
    } else {
        [self pp_restoreDraftImagesFromPaths:payload[PPAddNewAdDraftImagePathsKey]];
    }
    return YES;
}

- (BOOL)pp_shouldPromptForDraftOptions
{
    return self.hasUserModifiedForm || [self hasSavedDraft];
}

- (void)pp_dismissForm
{
    BOOL isRootOfPresentedNav = (self.navigationController.presentingViewController != nil &&
                                 self.navigationController.viewControllers.firstObject == self);
    if (isRootOfPresentedNav) {
        [self.navigationController dismissViewControllerAnimated:YES completion:nil];
        return;
    }

    if (self.presentingViewController) {
        [self dismissViewControllerAnimated:YES completion:nil];
        return;
    }

    [self.navigationController popViewControllerAnimated:YES];
}

- (void)presentUnsavedChangesPrompt
{
    __weak typeof(self) weakSelf = self;
    [PPAlertHelper showThreeActionConfirmationIn:self
                                           title:[self pp_localizedStringForKey:@"form_draft_prompt_title" fallback:@"Save your progress?"]
                                        subtitle:[self pp_localizedStringForKey:@"form_draft_prompt_message" fallback:@"Save to return later. Exiting without saving deletes any saved draft for this form."]
                                   primaryButton:[self pp_localizedStringForKey:@"form_draft_save_and_close" fallback:@"Save and close"]
                                    primaryStyle:UIAlertActionStyleDefault
                                 secondaryButton:[self pp_localizedStringForKey:@"form_draft_discard" fallback:@"Exit without saving"]
                                  secondaryStyle:UIAlertActionStyleDestructive
                                  tertiaryButton:[self pp_localizedStringForKey:@"form_draft_keep_editing" fallback:@"Keep editing"]
                                   tertiaryStyle:UIAlertActionStyleCancel
                                    primaryBlock:^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf saveDraftForLater];
    } secondaryBlock:^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf clearSavedDraft];
        [strongSelf pp_dismissForm];
    } tertiaryBlock:^{
    }];
}

- (void)pp_handleBackNavigation
{
    if (self.isSubmittingAd || self.isHydratingMedia || self.isPrefillInProgress) return;
    [self.view endEditing:YES];
    if ([self pp_shouldPromptForDraftOptions]) {
        [self presentUnsavedChangesPrompt];
        return;
    }

    [self pp_dismissForm];
}

- (void)setupImageCollection {
    self.imageCollection =
        [[PPImageCollection alloc] initWithFrame:CGRectZero
                                   maxImageCount:8
                                       useArabic:Language.isRTL];
    self.imageCollection.delegate = self;
    self.imageCollection.allowsEditing = YES;
    self.imageCollection.allowsVideoSelection = PPReusableVideoMediaEnabled();
    self.imageCollection.useArabic = Language.isRTL;
    self.imageCollection.headerContentInsets = UIEdgeInsetsMake(0.0, 16.0, 0.0, 16.0);
    self.imageCollection.backgroundColor = UIColor.clearColor;
    [self pp_refreshMediaLocalizedText];

    self.imageCollection.translatesAutoresizingMaskIntoConstraints = NO;
    self.imageCollection.hidden = YES;
    [self.view addSubview:self.imageCollection];

    [NSLayoutConstraint activateConstraints:@[
        [self.imageCollection.widthAnchor constraintEqualToConstant:1.0],
        [self.imageCollection.heightAnchor constraintEqualToConstant:1.0],
        [self.imageCollection.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.imageCollection.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor]
    ]];
}

- (void)pp_presentAdLocationPicker
{
    LocationPickerViewController *picker = [[LocationPickerViewController alloc] init];
    if (self.hasSelectedAdCoordinate && PPIsValidAdCoordinate(self.selectedAdCoordinate)) {
        picker.initialCoordinate = self.selectedAdCoordinate;
    }
    __weak typeof(self) weakSelf = self;
    void (^applyCoordinate)(CLLocationCoordinate2D, NSString *) =
    ^(CLLocationCoordinate2D coordinate, NSString *title) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || !PPIsValidAdCoordinate(coordinate)) {
            return;
        }
        self.selectedAdCoordinate = coordinate;
        self.hasSelectedAdCoordinate = YES;
        self.selectedAdLocationName = PPSafeString(title);
        if (self.selectedAdLocationName.length == 0) {
            self.selectedAdLocationName = [NSString stringWithFormat:@"%.6f, %.6f",
                                           coordinate.latitude, coordinate.longitude];
        }
        self.adModel.latitude = coordinate.latitude;
        self.adModel.longitude = coordinate.longitude;
        self.adModel.locationName = self.selectedAdLocationName;
        [self pp_refreshSaleFields];

        if (!self.isHydratingFormData) {
            self.hasUserModifiedForm = YES;
        }
        [self pp_refreshSaleActivity];
    };
    picker.onLocationConfirmed = ^(GMSAddress *gmsAddress) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || !gmsAddress) return;

        CLLocationCoordinate2D coordinate = gmsAddress.coordinate;
        if (!PPIsValidAdCoordinate(coordinate)) {
            [PPAlertHelper showErrorIn:self
                                 title:[self pp_localizedStringForKey:@"Location" fallback:@"Location"]
                              subtitle:[self pp_localizedStringForKey:@"location_invalid"
                                                              fallback:@"Please choose a valid location from the map."]];
            return;
        }

        NSString *resolvedTitle = [LocationPickerViewController titleFromAddress:gmsAddress];
        if (resolvedTitle.length == 0 && gmsAddress.country.length > 0) {
            resolvedTitle = gmsAddress.country;
        }
        applyCoordinate(coordinate, resolvedTitle);
    };
    picker.onCoordinateConfirmed = ^(CLLocationCoordinate2D coordinate, NSString *locationTitle) {
        applyCoordinate(coordinate, locationTitle);
    };
    [self.navigationController pushViewController:picker animated:YES];
}

- (void)saleSpecies {
    NSArray<MainKindsModel *> *options = [MKM visibleMainKindsSnapshot];
    if (options.count == 0) {
        options = [MKM.MainKindsArray copy];
    }
    if (options.count == 0) {
        if (self.loadingTypes) return;
        self.loadingTypes = YES;
        [self pp_refreshSaleActivity];
        __weak typeof(self) weakSelf = self;
        [MKM loadMainDataCompletionHandler:^(int result) {
            (void)result;
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) strongSelf = weakSelf;
                if (!strongSelf) return;
                strongSelf.loadingTypes = NO;
                [strongSelf pp_refreshSaleActivity];
                if (!strongSelf.view.window) return;
                NSArray<MainKindsModel *> *reloaded = [MKM visibleMainKindsSnapshot];
                if (reloaded.count == 0) reloaded = [MKM.MainKindsArray copy];
                if (reloaded.count > 0) {
                    [strongSelf saleSpecies];
                } else {
                    [PPAlertHelper showErrorIn:strongSelf title:kLang(@"error") subtitle:kLang(@"pp.guide.sale.loadSpecies")];
                }
            });
        }];
        return;
    }

    __weak typeof(self) weakSelf = self;
    PPSelectOptionViewController *vc = [[PPSelectOptionViewController alloc]
        initWithOptions:options
                  title:kLang(@"ad_species_field_title")
                    row:nil
       presentationStyle:PPSelectOptionPresentationSheet
             completion:^(id _Nullable selectedObject) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            if (![selectedObject isKindOfClass:[MainKindsModel class]]) {
                strongSelf.selectedKind = nil;
                strongSelf.adModel.category = 0;
                strongSelf.adModel.subcategory = 0;
            } else {
                MainKindsModel *kind = (MainKindsModel *)selectedObject;
                BOOL changedKind = (strongSelf.adModel.category != kind.ID);
                strongSelf.selectedKind = kind;
                strongSelf.adModel.category = kind.ID;
                if (changedKind) {
                    strongSelf.adModel.subcategory = 0;
                }
            }
            if (!strongSelf.isHydratingFormData) {
                strongSelf.hasUserModifiedForm = YES;
            }
            [strongSelf pp_refreshSaleFields];
            [strongSelf pp_refreshSaleActivity];
        });
    }];
    vc.selectedOption = self.selectedKind;
    vc.optionTitleProvider = ^NSString * _Nonnull(id option) {
        if ([option isKindOfClass:[MainKindsModel class]]) {
            return [weakSelf pp_localizedKindDisplayName:(MainKindsModel *)option] ?: @"";
        }
        return @"";
    };
    vc.modalPresentationStyle = UIModalPresentationPageSheet;
    [PPFunc presentSheetFrom:self sheetVC:vc detentStyle:PPSheetDetentStyle80];
}

- (void)saleBreed {
    if (!self.selectedKind.SubKindsArray.count) {
        [PPAlertHelper showErrorIn:self title:kLang(@"error") subtitle:kLang(@"pp.guide.sale.loadBreed")];
        return;
    }
    __weak typeof(self) weakSelf = self;
    PPSelectOptionViewController *vc = [[PPSelectOptionViewController alloc]
        initWithOptions:self.selectedKind.SubKindsArray
                  title:kLang(@"Breed")
                    row:nil
       presentationStyle:PPSelectOptionPresentationSheet
             completion:^(id _Nullable selectedObject) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            if (![selectedObject isKindOfClass:[SubKindModel class]]) return;
            SubKindModel *sub = (SubKindModel *)selectedObject;
            strongSelf.adModel.subcategory = sub.ID;
            if (!strongSelf.isHydratingFormData) {
                strongSelf.hasUserModifiedForm = YES;
            }
            [strongSelf pp_refreshSaleFields];
            [strongSelf pp_refreshSaleActivity];
        });
    }];
    SubKindModel *currentSub = nil;
    if (self.adModel.subcategory > 0) {
        currentSub = [self.selectedKind subKindForID:self.adModel.subcategory];
    }
    vc.selectedOption = currentSub;
    vc.optionTitleProvider = ^NSString * _Nonnull(id option) {
        if ([option isKindOfClass:[SubKindModel class]]) {
            return [weakSelf pp_localizedSubKindDisplayName:(SubKindModel *)option] ?: @"";
        }
        return @"";
    };
    vc.modalPresentationStyle = UIModalPresentationPageSheet;
    [PPFunc presentSheetFrom:self sheetVC:vc detentStyle:PPSheetDetentStyle80];
}

#pragma mark - Prefill when Editing

- (void)configureForEditingIfNeeded {
    if (self.mode != AdEditorModeEdit || !self.editingAd) return;

    self.adModel =
    [[PetAd alloc] initWithDictionary:[self.editingAd toFirestoreDictionary]
                            documentID:self.editingAd.adID];
    self.adModel.adID = self.editingAd.adID;
    self.adModel.ownerID = self.editingAd.ownerID;
    self.adModel.postedDate = self.editingAd.postedDate;

    if (self.adModel.status == 0) {
        self.adModel.status = self.editingAd.status;
    }

    MainKindsModel *kind = [MKM mainKindForID:self.adModel.category];
    if (kind) {
        self.selectedKind = kind;
    }

    NSString *prefillLocation = self.adModel.locationName;
    if (prefillLocation.length == 0 && self.adModel.adLocation > 0) {
        prefillLocation = [CitiesManager.shared cityNameForID:self.adModel.adLocation];
    }
    self.selectedAdLocationName = prefillLocation;
    self.selectedAdCoordinate = CLLocationCoordinate2DMake(self.adModel.latitude, self.adModel.longitude);
    self.hasSelectedAdCoordinate = PPIsValidAdCoordinate(self.selectedAdCoordinate);

    self.didMutateMediaAfterPrefill = NO;
    [self prefillPhotosForEdit];
}

#pragma mark - Search Metadata

- (void)prepareSearchMetadataForAd:(PetAd *)ad {
    ad.name_lowercase = ad.adTitle.lowercaseString ?: @"";
    NSMutableSet *keys = [NSMutableSet set];

    if (ad.adTitle.length) {
        [[ad.adTitle.lowercaseString componentsSeparatedByCharactersInSet:
          NSCharacterSet.whitespaceAndNewlineCharacterSet]
         enumerateObjectsUsingBlock:^(NSString *obj, NSUInteger idx, BOOL *stop) {
            if (obj.length > 1) [keys addObject:obj];
        }];
    }

    SubKindModel *subKind = [self.selectedKind subKindForID:self.adModel.subcategory];
    if (subKind.SubKindName.length) {
        NSString *sub = [subKind.SubKindName lowercaseString];
        if (sub.length) [keys addObject:sub];
    }

    if (self.selectedKind.KindName.length) {
        [keys addObject:self.selectedKind.KindName.lowercaseString];
    }

    ad.keywords = keys.allObjects;
}

- (void)saveFormData:(UIBarButtonItem *)sender {
    if (self.isSubmittingAd) {
        return;
    }

    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];

    if (self.mode == AdEditorModeEdit && self.isPrefillInProgress) {
        NSString *title = [self pp_localizedStringForKey:@"loading_images" fallback:@"Loading images..."];
        NSString *subtitle = [self pp_localizedStringForKey:@"please_wait_prefill"
                                                    fallback:@"Please wait until images finish loading."];
        [PPAlertHelper showErrorIn:self title:title subtitle:subtitle];
        return;
    }

    if (self.mode == AdEditorModeEdit) {
        [self updateAdFlow];
    } else {
        [self createAdFlow];
    }

}

#pragma mark - Submit flows
#pragma mark - Unified Submit Handler
- (void)pp_handleAdSubmitIsEditing:(BOOL)isEditing {
    if (self.isSubmittingAd) {
        return;
    }
    [PPHUD dismiss];

    if (isEditing && self.isPrefillInProgress) {
        NSString *title = [self pp_localizedStringForKey:@"loading_images" fallback:@"Loading images..."];
        NSString *subtitle = [self pp_localizedStringForKey:@"please_wait_prefill"
                                                    fallback:@"Please wait until images finish loading."];
        [PPAlertHelper showErrorIn:self title:title subtitle:subtitle];
        return;
    }
    if (!isEditing && ![self pp_validateCreateHasAtLeastOneImage]) {
        return;
    }

    if (![self pp_validateAdLocationBeforeSubmit]) {
        return;
    }

    if (![self pp_ensureAuthenticatedSessionForSubmit]) {
        return;
    }

    [self pp_applyGenderSelectionToAdModel:[self fieldForTag:@"isFemale"].value];

    // 2️⃣ Prepare the ad model
    if (!isEditing) {
        if (self.createFlowAdID.length == 0) {
            self.createFlowAdID = NSUUID.UUID.UUIDString;
        }
        self.adModel.adID = self.createFlowAdID;
        if (!self.adModel.postedDate) {
            self.adModel.postedDate = NSDate.date;
        }
        self.adModel.ownerID = [self pp_submitOwnerID];

        // 🔥 New production defaults
        self.adModel.status = PetAdStatusActive;
        self.adModel.visibility = PetAdVisibilityPublic;

        self.adModel.favoritesCount = @(0);
        self.adModel.sharesCount = @(0);

        self.adModel.rankScore = @(0);
        self.adModel.priorityScore = @(0);

        self.adModel.isMine = YES;
        self.adModel.isFavorite = NO;
        self.adModel.isApproved = YES;
        self.adModel.isDeleted = NO;
        self.adModel.isBlocked = NO;
    }

    [self prepareSearchMetadataForAd:self.adModel];

    // 3️⃣ Upload media + save on server
    [self sendFormDataToServerIsEditing:isEditing];
}
#pragma mark - Create / Update Entry Points
- (void)createAdFlow {
    [self pp_handleAdSubmitIsEditing:NO];
}

- (void)updateAdFlow {
    [self pp_handleAdSubmitIsEditing:YES];
}

- (BOOL)pp_validateAdLocationBeforeSubmit
{
    if (!self.hasSelectedAdCoordinate || !PPIsValidAdCoordinate(self.selectedAdCoordinate)) {
        NSString *title = [self pp_localizedStringForKey:@"Location" fallback:@"Location"];
        NSString *subtitle = [self pp_localizedStringForKey:@"location_invalid"
                                                    fallback:@"Please choose a valid location from the map."];
        [PPAlertHelper showErrorIn:self title:title subtitle:subtitle];
        return NO;
    }

    self.adModel.latitude = self.selectedAdCoordinate.latitude;
    self.adModel.longitude = self.selectedAdCoordinate.longitude;
    self.adModel.locationName = self.selectedAdLocationName.length
        ? self.selectedAdLocationName
        : ([self fieldForTag:kadLocation].value ?: @"");

    return [self.adModel hasValidGeoLocation];
}

#pragma mark - Submit to Server (Refactored)
- (void)sendFormDataToServerIsEditing:(BOOL)isEditing
{
    NSArray<UIImage *> *imagesToUpload = [self safeMediaOutputArray];
    self.isSubmittingAd = YES;
    [self pp_refreshSaleActivity];
    [self pp_updateCircularUploadProgress:0.0];

    if (isEditing) {
        [self pp_updateExistingAdWithImages:imagesToUpload];
    } else {
        [self pp_createNewAdWithImages:imagesToUpload];
    }
}
- (void)pp_createNewAdWithImages:(NSArray<UIImage *> *)images
{
    if (self.adModel.adID.length == 0) {
        [self pp_handleSubmitFailure:[self pp_uploadErrorWithCode:406 description:@"Missing adID before create flow."]];
        return;
    }

    self.adModel.imageItems = @[];
    [self prepareSearchMetadataForAd:self.adModel];

    __weak typeof(self) weakSelf = self;
    [[PetAdManager sharedManager] addPetAd:self.adModel
                                completion:^(NSError *error)
    {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) {
            return;
        }

        if (error) {
            [self pp_handleSubmitFailure:error];
            return;
        }

        if ([self.imageCollection hasSelectedVideos]) {
            [self pp_uploadReusableMediaForAd:self.adModel
                                   completion:^(PetAd *updatedAd, NSError *uploadError)
            {
                if (uploadError) {
                    [self pp_cleanupFailedCreatedAd:self.adModel originalError:uploadError];
                    return;
                }

                [self prepareSearchMetadataForAd:updatedAd];
                [[PetAdManager sharedManager] updatePetAd:updatedAd
                                               completion:^(NSError *updateError)
                {
                    if (updateError) {
                        [self pp_cleanupFailedCreatedAd:updatedAd originalError:updateError];
                        return;
                    }

                    self.adModel = updatedAd;
                    [self pp_finishCreateSuccess];
                }];
            }];
            return;
        }

        if (images.count == 0) {
            [self pp_finishCreateSuccess];
            return;
        }

        [self uploadUIImages:images
                       forAd:self.adModel
                   completion:^(PetAd *updatedAd, NSError *uploadError)
        {
            if (uploadError) {
                [self pp_cleanupFailedCreatedAd:self.adModel originalError:uploadError];
                return;
            }

            [self prepareSearchMetadataForAd:updatedAd];
            [[PetAdManager sharedManager] updatePetAd:updatedAd
                                           completion:^(NSError *updateError)
            {
                if (updateError) {
                    [self pp_cleanupFailedCreatedAd:updatedAd originalError:updateError];
                    return;
                }

                self.adModel = updatedAd;
                [self pp_finishCreateSuccess];
            }];
        }];
    }];
}

- (void)pp_updateExistingAdWithImages:(NSArray<UIImage *> *)images
{

    NSArray *originalMediaMetadata = [self.editingAd.imageItemsRaw isKindOfClass:NSArray.class] ? self.editingAd.imageItemsRaw : @[];
    if (originalMediaMetadata.count == 0 && self.editingAd.imageItems.count > 0) {
        NSMutableArray<NSDictionary *> *legacyItems = [NSMutableArray arrayWithCapacity:self.editingAd.imageItems.count];
        for (PetImageItem *item in self.editingAd.imageItems) {
            NSDictionary *dict = [item toDictionary];
            if (dict) {
                [legacyItems addObject:dict];
            }
        }
        originalMediaMetadata = legacyItems.copy;
    }


    void (^performUpdate)(void) = ^{
        [self prepareSearchMetadataForAd:self.adModel];
        [[PetAdManager sharedManager] updatePetAd:self.adModel
                                       completion:^(NSError *error)
        {
            if (error) {
                NSLog(@"❌ [UpdateAd] Firestore update failed: %@", error);
                [self pp_handleSubmitFailure:error];
                return;
            }
            [self pp_finishUpdateSuccess];
        }];
    };

    if (!self.didMutateMediaAfterPrefill) {
        self.adModel.imageItemsRaw = originalMediaMetadata;
        performUpdate();
        return;
    }


    if ([self.imageCollection hasSelectedVideos]) {
        [self pp_uploadReusableMediaForAd:self.adModel
                               completion:^(PetAd *updatedAd, NSError *error)
        {
            if (error) {
                NSLog(@"❌ [UpdateAd] Media upload failed: %@", error);
                [self pp_handleSubmitFailure:error];
                return;
            }

            self.adModel = updatedAd;
            performUpdate();
        }];
        return;
    }

    // An empty array is omitted by the merge serializer. Never report a
    // successful cover change while leaving the previous media live.
    if (images.count == 0) {
        NSString *reason = self.imageCollection.allowsVideoSelection
            ? kLang(@"pp.guide.sale.noMedia") : kLang(@"ad_advice_add_photo");
        [self pp_handleSubmitFailure:[self pp_uploadErrorWithCode:405 description:reason]];
        return;
    }

    // Upload images first
    [self uploadUIImages:images
                   forAd:self.adModel
               completion:^(PetAd *updatedAd, NSError *error)
    {
        if (error) {
            NSLog(@"❌ [UpdateAd] Image upload failed: %@", error);
            [self pp_handleSubmitFailure:error];
            return;
        }

        self.adModel = updatedAd;
        performUpdate();
    }];
}

- (void)pp_uploadReusableMediaForAd:(PetAd *)ad
                         completion:(void (^)(PetAd *updatedAd, NSError * _Nullable error))completion
{
    if (!ad || ad.adID.length == 0) {
        if (completion) {
            completion(ad, [self pp_uploadErrorWithCode:406 description:@"Missing adID before media upload."]);
        }
        return;
    }

    NSString *ownerID = [self pp_submitOwnerID];
    __weak typeof(self) weakSelf = self;
    [self.imageCollection uploadSelectedMediaWithStorageFolder:@"ads"
                                                       ownerID:ownerID
                                                     contextID:ad.adID
                                                    completion:^(PPMediaUploadResult * _Nullable result, NSError * _Nullable error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;

        if (error || !result) {
            if (completion) {
                completion(ad, error ?: [self pp_uploadErrorWithCode:407
                                                          description:[self pp_localizedStringForKey:@"media_upload_failed_message"
                                                                                            fallback:@"Media upload failed. Please try again."]]);
            }
            return;
        }

        ad.imageItemsRaw = result.mixedMetadata ?: @[];
        if (completion) {
            completion(ad, nil);
        }
    }];
}

- (void)pp_finishCreateSuccess
{
    dispatch_async(dispatch_get_main_queue(), ^{
        [[[UINotificationFeedbackGenerator alloc] init] notificationOccurred:UINotificationFeedbackTypeSuccess];
        self.createFlowAdID = nil;
        [[NSNotificationCenter defaultCenter]
         postNotificationName:PPAdDidFinishUploadNotification
         object:nil
         userInfo:@{
            @"ad": self.adModel,
            @"isEditing": @(NO)
         }];

        if ([self.delegate respondsToSelector:@selector(addNewAd:didCreateAd:)]) {
            [self.delegate addNewAd:self didCreateAd:self.adModel];
        }

        [self clearSavedDraft];
        [self pp_finishSubmitUI];
        [self closeAfterSuccess:NO];
    });
}

- (void)pp_finishUpdateSuccess
{
    dispatch_async(dispatch_get_main_queue(), ^{
        [[[UINotificationFeedbackGenerator alloc] init] notificationOccurred:UINotificationFeedbackTypeSuccess];
        self.didMutateMediaAfterPrefill = NO;
        [[NSNotificationCenter defaultCenter]
         postNotificationName:PPAdDidFinishUploadNotification
         object:nil
         userInfo:@{
            @"ad": self.adModel,
            @"isEditing": @(YES)
         }];

        if ([self.delegate respondsToSelector:@selector(addNewAd:didUpdateAd:)]) {
            [self.delegate addNewAd:self didUpdateAd:self.adModel];
        }

        [self clearSavedDraft];
        [self pp_finishSubmitUI];
        [self closeAfterSuccess:YES];
    });
}

- (void)pp_handleSubmitFailure:(NSError *)error
{
    NSString *title = [self pp_localizedStringForKey:@"error" fallback:@"Error"];
    NSString *fallbackSubtitle =
        [self pp_localizedStringForKey:@"submit_failed"
                              fallback:@"Unable to save your ad right now. Please try again."];
    NSLog(@"❌ [AdSubmit] Failure | domain=%@ | code=%ld | message=%@",
          error.domain ?: @"",
          (long)error.code,
          error.localizedDescription ?: @"");
    NSString *subtitle = [self pp_userFacingSubmitMessageForError:error
                                                         fallback:fallbackSubtitle];
    dispatch_async(dispatch_get_main_queue(), ^{
        [PPAlertHelper showErrorIn:self title:title subtitle:subtitle];
        [self pp_finishSubmitUI];
    });
}

- (void)pp_finishSubmitUI {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.isSubmittingAd = NO;
        [self pp_refreshSaleActivity];
    });
}

- (void)closeAfterSuccess:(BOOL)isEditing {
    // Success alert
    NSString *title = isEditing
        ? [self pp_localizedStringForKey:@"adUpdatedTitle" fallback:@"Ad updated"]
        : [self pp_localizedStringForKey:@"adDoneTitle" fallback:@"Ad posted"];
    NSString *msg = isEditing
        ? [self pp_localizedStringForKey:@"adUpdatedDesc" fallback:@"Your ad was updated successfully."]
        : [self pp_localizedStringForKey:@"adDoneDesc" fallback:@"Your ad was posted successfully."];

    __weak typeof(self) weakSelf = self;
    [PPAlertHelper showSuccessIn:self title:title subtitle:msg confirmAction:^(NSString * _Nullable text, BOOL didConfirm) {
        if(!didConfirm) return;
        [weakSelf pp_dismissForm];
    } cancelAction:^{

    }];


}

#pragma mark - Close / nav

- (void)closeForm:(UIBarButtonItem *)sender {
    (void)sender;
    [self pp_handleBackNavigation];
}

- (void)onBack
{
    [self pp_handleBackNavigation];
}

- (void)onBack:(id)sender
{
    (void)sender;
    [self pp_handleBackNavigation];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:animated];
    [self pp_setPremiumTabDockHidden:YES animated:animated];
    self.view.semanticContentAttribute = PPAdCurrentSemanticAttribute();

    [self pp_refreshMediaLocalizedText];
    [self pp_refreshSaleMedia];
    [self pp_refreshSaleActivity];
}

- (void)pp_setPremiumTabDockHidden:(BOOL)hidden animated:(BOOL)animated
{
    if ([self.tabBarController respondsToSelector:@selector(setPremiumTabDockViewHidden:animation:)]) {
        [(id)self.tabBarController setPremiumTabDockViewHidden:hidden animation:animated];
    }
}

@end
