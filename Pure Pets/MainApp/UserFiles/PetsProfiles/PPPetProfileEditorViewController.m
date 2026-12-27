//
//  PPPetProfileEditorViewController.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 4/7/26.
//  Native pet-profile coordinator. The existing SwiftUI host renders the
//  portrait-led editor; this owner keeps navigation, media, and persistence.
//

#import "PPPetProfileEditorViewController.h"
#import "PPPetProfile.h"
#import "PPFormEngine.h"
#import "MainKindsModel.h"
#import "MainKindsArrayManager.h"
@import FirebaseFirestore;
#import "PPSelectOptionViewController.h"
#import "PPModernAvatarRenderer.h"
#import "PPAvatarPhotoActionSheet.h"
#import "PPFunc.h"
#import "PPFunc+Haptics.h"
#import "PPVaccinationEditorSheet.h"
#import "PPPetProfileManager.h"
#import "PPPetCareViewController.h"
#import "PPPetRemindersViewController.h"
#import "PPNovaChatViewController.h"
#import "PPDataViewInput.h"
#import "PPHomeHelper.h"
#import "UserManager.h"
#import "Language.h"
#import "GM.h"
#import "PPImageLoaderManager.h"
#import "PPPetAdViewerLegacyBridge.h"
#import "PPRootTabBarController.h"
#import <Pure_Pets-Swift.h>
@import PhotosUI;
@import FirebaseAuth;
#import <ImageIO/ImageIO.h>

static NSString * _Nullable PPEditorCurrentUID(void) {
    // Storage and Firestore both authorize the active Firebase identity.
    return [FIRAuth auth].currentUser.uid;
}

static BOOL PPEditorMatchesOwner(NSString *ownerUID) {
    NSString *currentUID = PPEditorCurrentUID();
    return ownerUID.length > 0 && currentUID.length > 0 && [ownerUID isEqualToString:currentUID];
}

// ─── Shared Image Loader ──────────────────────────────────

static void PPEditorLoadImage(UIImageView *iv, NSString *url, UIImage *ph) {
    if (!iv) return;
    [[PPImageLoaderManager shared] setImageOnImageView:iv
                                                   url:url
                                           placeholder:ph
                                       transitionStyle:PPImageTransitionStyleFade
                                            complation:nil];
}

// ─── Constants (matches ProfileVC.m exactly) ──────────────

static const CGFloat kPPEditorCellHorizontalInset = 20.0;
static const CGFloat kPPEditorCellVerticalInset   = 10.0;

static inline UISemanticContentAttribute PPEditorSemanticAttr(void) {
    return PPPetsCurrentSemanticAttribute();
}

// Accept the number keyboards used by both app languages without silently
// turning Arabic digits, pasted fractions, or overflowing values into zero.
static BOOL PPEditorParseAge(NSString *text, NSInteger *months) {
    NSString *value = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSInteger result = 0;
    for (NSUInteger index = 0; index < value.length; index++) {
        unichar character = [value characterAtIndex:index];
        NSInteger digit;
        if (character >= '0' && character <= '9') digit = character - '0';
        else if (character >= 0x0660 && character <= 0x0669) digit = character - 0x0660;
        else if (character >= 0x06F0 && character <= 0x06F9) digit = character - 0x06F0;
        else return NO;
        if (result > (NSIntegerMax - digit) / 10) return NO;
        result = result * 10 + digit;
    }
    if (result > 3600) return NO; // broad corruption guard; species-specific guidance belongs in the editor
    if (months) *months = result;
    return YES;
}

// ─── Section / Row Enums ──────────────────────────────────

typedef NS_ENUM(NSInteger, PPEditorSection) {
    PPEditorSectionPhoto = 0,
    PPEditorSectionInfo,
    PPEditorSectionSettings,
    PPEditorSectionVaccinations,
    PPEditorSectionCount
};

typedef NS_ENUM(NSInteger, PPEditorInfoRow) {
    PPEditorInfoRowName = 0,
    PPEditorInfoRowBreed,
    PPEditorInfoRowAge,
    PPEditorInfoRowCount
};

typedef NS_ENUM(NSInteger, PPEditorFieldKind) {
    PPEditorFieldName  = 100,
    PPEditorFieldBreed = 101,
    PPEditorFieldAge   = 102
};


// ─── Base Cell (ProfileVC inset pattern) ──────────────────

@interface PPPetEditorBaseCell : UITableViewCell
@end

@implementation PPPetEditorBaseCell

- (void)setFrame:(CGRect)frame {
    frame.origin.x    = kPPEditorCellHorizontalInset;
    frame.size.width -= kPPEditorCellHorizontalInset * 2.0;
    frame.origin.y   += kPPEditorCellVerticalInset * 0.5;
    frame.size.height -= kPPEditorCellVerticalInset;
    if (frame.size.width  < 0.0) frame.size.width  = 0.0;
    if (frame.size.height < 0.0) frame.size.height = 0.0;
    [super setFrame:frame];
}

@end

// (PPPetEditorFieldCell removed in favor of PPFormEngineView)

// ─── Vaccine Card Cell ────────────────────────────────────

@interface PPPetEditorVaccineCell : PPPetEditorBaseCell
@property (nonatomic, strong) UILabel  *nameLabel;
@property (nonatomic, strong) UILabel  *notesLabel;
@property (nonatomic, strong) UILabel  *dateLabel;
@property (nonatomic, strong) UIButton *deleteButton;
@property (nonatomic, copy)   void (^onDelete)(void);
@end

@implementation PPPetEditorVaccineCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    self = [super initWithStyle:style reuseIdentifier:rid];
    if (!self) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    self.semanticContentAttribute = PPEditorSemanticAttr();
    self.contentView.semanticContentAttribute = PPEditorSemanticAttr();

    _nameLabel = [UILabel new];
    _nameLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _nameLabel.font      = [GM boldFontWithSize:14.0] ?: [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
    _nameLabel.textColor = AppPrimaryTextClr;
    [self.contentView addSubview:_nameLabel];

    _notesLabel = [UILabel new];
    _notesLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _notesLabel.font          = [GM MidFontWithSize:12.0] ?: [UIFont systemFontOfSize:12.0 weight:UIFontWeightMedium];
    _notesLabel.textColor     = PPPetsUISecondaryTextColor();
    _notesLabel.numberOfLines = 2;
    [self.contentView addSubview:_notesLabel];

    _dateLabel = [UILabel new];
    _dateLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _dateLabel.font      = [GM MidFontWithSize:11.0] ?: [UIFont systemFontOfSize:11.0 weight:UIFontWeightMedium];
    _dateLabel.textColor = PPPetsUIBrandColor();
    [self.contentView addSubview:_dateLabel];

    _deleteButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _deleteButton.translatesAutoresizingMaskIntoConstraints = NO;
    [_deleteButton setImage:[UIImage systemImageNamed:@"trash.circle.fill"] forState:UIControlStateNormal];
    _deleteButton.tintColor = UIColor.systemRedColor;
    [_deleteButton addTarget:self action:@selector(pp_del) forControlEvents:UIControlEventTouchUpInside];
    [self.contentView addSubview:_deleteButton];

    [NSLayoutConstraint activateConstraints:@[
        [_deleteButton.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-18.0],
        [_deleteButton.centerYAnchor  constraintEqualToAnchor:self.contentView.centerYAnchor],
        [_deleteButton.widthAnchor    constraintEqualToConstant:PPTouchTargetMin],
        [_deleteButton.heightAnchor   constraintEqualToConstant:PPTouchTargetMin],

        [_nameLabel.topAnchor      constraintEqualToAnchor:self.contentView.topAnchor     constant:14.0],
        [_nameLabel.leadingAnchor  constraintEqualToAnchor:self.contentView.leadingAnchor constant:18.0],
        [_nameLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_deleteButton.leadingAnchor constant:-8.0],

        [_notesLabel.topAnchor     constraintEqualToAnchor:_nameLabel.bottomAnchor constant:4.0],
        [_notesLabel.leadingAnchor constraintEqualToAnchor:_nameLabel.leadingAnchor],
        [_notesLabel.trailingAnchor constraintEqualToAnchor:_nameLabel.trailingAnchor],

        [_dateLabel.topAnchor      constraintEqualToAnchor:_notesLabel.bottomAnchor constant:4.0],
        [_dateLabel.leadingAnchor  constraintEqualToAnchor:_nameLabel.leadingAnchor],
        [_dateLabel.bottomAnchor   constraintEqualToAnchor:self.contentView.bottomAnchor constant:-14.0],
    ]];
    return self;
}

- (void)configureWithRecord:(PPPetVaccinationRecord *)rec {
    self.nameLabel.text  = rec.name.length ? rec.name : (kLang(@"pet_vaccine_name") ?: @"Unnamed Vaccine");
    self.notesLabel.text = rec.notes.length ? rec.notes : (kLang(@"pet_vaccine_no_notes") ?: @"No notes");

    NSMutableArray *dateParts = [NSMutableArray array];
    if (rec.appliedAt) {
        [dateParts addObject:[NSString stringWithFormat:@"%@: %@",
                              kLang(@"pet_vaccine_applied") ?: @"Given",
                              [GM formattedDate:rec.appliedAt]]];
    }
    if (rec.nextDueDate) {
        [dateParts addObject:[NSString stringWithFormat:@"%@: %@",
                              kLang(@"pet_vaccine_next_due") ?: @"Next",
                              [GM formattedDate:rec.nextDueDate]]];
    }
    self.dateLabel.text = dateParts.count ? [dateParts componentsJoinedByString:@"  ·  "]
                                         : (kLang(@"pet_vaccine_no_date") ?: @"No date");

    self.nameLabel.textAlignment  = Language.alignmentForCurrentLanguage;
    self.notesLabel.textAlignment = Language.alignmentForCurrentLanguage;
    self.dateLabel.textAlignment  = Language.alignmentForCurrentLanguage;
}

- (void)pp_del { if (self.onDelete) self.onDelete(); }

@end

// ─── Settings / Add Button Cell (with BaseCell insets) ────

@interface PPPetEditorActionCell : PPPetEditorBaseCell
@end

@implementation PPPetEditorActionCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    self = [super initWithStyle:style reuseIdentifier:rid];
    if (self) {
        [self.contentView.heightAnchor constraintGreaterThanOrEqualToConstant:48.0].active = YES;
    }
    return self;
}

@end

// ─── View Controller ──────────────────────────────────────

@interface PPPetProfileEditorViewController () <UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate, PPAvatarPhotoActionDelegate, TOCropViewControllerDelegate>
@property (nonatomic, strong) PPPetProfile *pet;
@property (nonatomic, strong) PPPetProfile *originalPet;
@property (nonatomic, copy) NSString *ownerUID;
@property (nonatomic, strong) UITableView  *tableView;
@property (nonatomic, strong) NSMutableArray<PPPetVaccinationRecord *> *records;
@property (nonatomic, strong) UIImage      *selectedImage;
@property (nonatomic, strong) UIImageView  *heroImageView;
@property (nonatomic, strong) UIView       *headerRoot;
@property (nonatomic, strong) UIView       *headerCardView;
@property (nonatomic, strong) PPInsetLabel *heroEyebrowLabel;
@property (nonatomic, strong) UILabel      *heroTitleLabel;
@property (nonatomic, strong) UILabel      *heroSubtitleLabel;
@property (nonatomic, strong) PPInsetLabel *heroMetaLabel;
@property (nonatomic, strong) UIButton     *heroPhotoButton;
@property (nonatomic, strong) PPFormEngineView *infoFormView;
@property (nonatomic, strong) UISwitch     *defaultSwitch;
@property (nonatomic, assign) BOOL isSaving;
@property (nonatomic, assign) BOOL isLoadingPhoto;
@property (nonatomic, assign) NSUInteger photoRequestID;
@property (nonatomic, strong) NSProgress *photoLoadProgress;
@property (nonatomic, assign) BOOL didAnimateEntrance;
@property (nonatomic, strong) UIView       *backgroundGlowViewTop;
@property (nonatomic, strong) UIView       *backgroundGlowViewBottom;
@property (nonatomic, strong) NSArray<UIView *> *floatingCircles;
@property (nonatomic, strong) PPPetProfileEditorSwiftUIHostingController *swiftUIHost;
@property (nonatomic, copy) NSString *swiftUIName;
@property (nonatomic, copy) NSString *swiftUIBreed;
@property (nonatomic, copy) NSString *actualBreed;
@property (nonatomic, strong) PPPureLensHostPresenter *passportLensPresenter;
@property (nonatomic, assign) BOOL passportLoading;
@property (nonatomic, copy) NSString *swiftUIAge;
@property (nonatomic, assign) BOOL swiftUIDefault;
@property (nonatomic, assign) BOOL swiftUISaveSucceeded;
@property (nonatomic, strong) UIImage *swiftUIRemoteImage;
@property (nonatomic, assign) BOOL previousNavigationBarHidden;
@end

@implementation PPPetProfileEditorViewController

#pragma mark - Init

- (instancetype)initWithPet:(PPPetProfile *)pet {
    self = [super init];
    if (self) {
        // A cancelled editor must not leak category/vaccination edits into the
        // Home or profiles-list model before the server accepts a save.
        _originalPet = pet;
        _ownerUID = [PPEditorCurrentUID() copy];
        _pet = pet ? [[PPPetProfile alloc] initWithDictionary:pet.toDictionary] : [PPPetProfile new];
        _pet.createdAt = pet.createdAt;
        _pet.updatedAt = pet.updatedAt;
        _records = [(_pet.vaccinations ?: @[]) mutableCopy] ?: [NSMutableArray array];
    }
    return self;
}

#pragma mark - SwiftUI Surface

- (void)pp_buildSwiftUI {
    self.swiftUIName = self.pet.name ?: @"";
    self.swiftUIBreed = self.pet.categoryName ?: @"";
    self.actualBreed = [self.pet.breed isEqualToString:self.pet.categoryName] ? @"" : (self.pet.breed ?: @"");
    self.swiftUIAge = self.pet.ageInMonths > 0 ? [@(self.pet.ageInMonths) stringValue] : @"";
    self.swiftUIDefault = self.pet.isDefaultPet;
    self.swiftUISaveSucceeded = NO;

    __weak typeof(self) weakSelf = self;
    self.swiftUIHost = [[PPPetProfileEditorSwiftUIHostingController alloc]
        initWithName:self.swiftUIName ?: @""
        breed:self.swiftUIBreed ?: @""
        age:self.swiftUIAge ?: @""
        isDefault:self.swiftUIDefault
        vaccinations:self.records ?: @[]
        selectedImage:self.selectedImage
        remoteImage:self.swiftUIRemoteImage
        isSaving:(self.isSaving || self.isLoadingPhoto)
        saveSucceeded:self.swiftUISaveSucceeded
        isEditing:(self.pet.petID.length > 0)
        onBack:^{ [weakSelf pp_handleBack]; }
        onSave:^{ [weakSelf pp_save]; }
        onPhoto:^{ [weakSelf pp_pickPhoto]; }
        onBreed:^{ [weakSelf pp_presentCategoryPicker]; }
        onNameChanged:^(NSString *value) { weakSelf.swiftUIName = value ?: @""; }
        onAgeChanged:^(NSString *value) { weakSelf.swiftUIAge = value ?: @""; }
        onDefaultChanged:^(BOOL value) { weakSelf.swiftUIDefault = value; }
        onAddVaccination:^{ [weakSelf pp_addVaccination]; }
        onEditVaccination:^(NSInteger index) { [weakSelf pp_editVaccineAtIndex:index]; }
        onDeleteVaccination:^(NSInteger index) { [weakSelf pp_deleteVaccineAtIndex:index]; }];

    [self.swiftUIHost configurePassportWithActualBreed:self.actualBreed
        onBreedChanged:^(NSString *value) { weakSelf.actualBreed = value; }
        onFieldsChanged:^(NSDictionary<NSString *, NSString *> *fields) {
            if (PPEditorMatchesOwner(weakSelf.ownerUID)) weakSelf.pet.ownerPassport = [fields isEqualToDictionary:weakSelf.pet.ownerPassportBaseline ?: @{}] ? nil : fields;
        }
        onRetry:^{ [weakSelf pp_loadOwnerPassport]; }
        onDestination:^(NSString *destination) { [weakSelf pp_openPassportDestination:destination]; }];
    [self pp_loadSwiftUIRemoteImage];
    [self.swiftUIHost setActualBreedPicker:^{ [weakSelf pp_presentBreedPicker]; }];
    [self.swiftUIHost setPassportContextWithOwnerUID:self.ownerUID ?: @"" petID:self.pet.petID ?: @""];
    [self pp_loadOwnerPassport];

    [self addChildViewController:self.swiftUIHost];
    UIView *hostedView = self.swiftUIHost.view;
    hostedView.translatesAutoresizingMaskIntoConstraints = NO;
    hostedView.backgroundColor = UIColor.clearColor;
    [self.view addSubview:hostedView];
    [NSLayoutConstraint activateConstraints:@[
        [hostedView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [hostedView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [hostedView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [hostedView.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor],
    ]];
    [self.swiftUIHost didMoveToParentViewController:self];
}

- (void)pp_loadOwnerPassport {
    if (self.passportLoading || !PPEditorMatchesOwner(self.ownerUID)) return;
    if (self.pet.petID.length == 0) {
        self.pet.ownerPassportBaseline = @{};
        [self.swiftUIHost setPassportFields:@{} error:NO];
        return;
    }
    self.passportLoading = YES;
    [self.swiftUIHost beginPassportLoad];
    __weak typeof(self) weakSelf = self;
    [[PPPetProfileManager sharedManager] fetchOwnerPassportForPetID:self.pet.petID completion:^(NSDictionary *fields, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            self.passportLoading = NO;
            if (!PPEditorMatchesOwner(self.ownerUID)) return;
            if (!error) self.pet.ownerPassportBaseline = fields ?: @{};
            else NSLog(@"[PetPassport] Owner read failed (domain=%@ code=%ld)", error.domain, (long)error.code);
            [self.swiftUIHost setPassportFields:fields ?: @{} error:(error != nil)];
        });
    }];
}

- (void)pp_openPassportDestination:(NSString *)destination {
    if (self.isSaving || self.isLoadingPhoto || !PPEditorMatchesOwner(self.ownerUID)) return;
    if ([destination isEqualToString:@"lens"]) {
        if (@available(iOS 16.0, *)) {
            if (!self.passportLensPresenter) self.passportLensPresenter = [PPPureLensHostPresenter new];
            [self.passportLensPresenter presentFromViewController:self];
        }
        return;
    }
    if ([destination isEqualToString:@"nova"]) {
        NSString *name = self.originalPet.name ?: @"";
        NSString *draft = name.length ? [NSString stringWithFormat:kLang(@"passport_nova_draft"), name] : nil;
        [PPNovaChatViewController presentNovaFromViewController:self initialDraft:draft];
        return;
    }
    UIViewController *next = nil;
    if ([destination isEqualToString:@"marketplace"]) {
        MainKindsModel *kind = nil;
        for (MainKindsModel *candidate in MKM.MainKindsArray) {
            if (candidate.ID == self.originalPet.categoryId) { kind = candidate; break; }
        }
        if (kind) {
            PPDataViewInput *input = [PPDataViewInput inputWithMainKind:kind sourceTarget:PPDeepLinkTargetAccessories source:PPInputSourceHomeAccessoriesSection];
            if (input) {
                input.mainKindsArr = MKM.MainKindsArray;
                input.initialSectionOverride = @([PPHomeHelper sectionFromSourceTarget:PPDeepLinkTargetAccessories]);
                next = [[PPMarketplaceDataViewController alloc] initWithInput:input];
            }
        }
        if (!next) {
            ProviderCompaniesListVC *market = [ProviderCompaniesListVC new];
            market.selectedProviderCategoryIdentifier = @"marketplace";
            market.selectedProviderCategoryTitleKey = @"provider_marketplace_title";
            market.selectedProviderCategorySubtitleKey = @"provider_marketplace_subtitle";
            next = market;
        }
    } else if ([destination isEqualToString:@"reminders"]) {
        PPPetRemindersViewController *reminders = [PPPetRemindersViewController new];
        reminders.scopedPetID = self.originalPet.petID;
        next = reminders;
    } else if ([destination isEqualToString:@"care"] || [destination isEqualToString:@"vets"]) {
        MainKindsModel *kind = nil;
        for (MainKindsModel *candidate in MKM.MainKindsArray) {
            if (candidate.ID == self.originalPet.categoryId) { kind = candidate; break; }
        }
        PPPetCareInitialSection section = [destination isEqualToString:@"vets"] ? PPPetCareInitialSectionVeterinarians : PPPetCareInitialSectionClinics;
        next = [[PPPetCareViewController alloc] initWithInitialSection:section mainKind:kind];
    }
    if (next && self.navigationController) {
        next.hidesBottomBarWhenPushed = YES;
        [self.navigationController pushViewController:next animated:YES];
    }
}

- (void)pp_loadSwiftUIRemoteImage {
    self.swiftUIRemoteImage = nil;
    NSString *urlString = self.pet.imageURL ?: @"";
    if (urlString.length == 0) return;

    [self.swiftUIHost setRemoteImageLoading:YES];
    __weak typeof(self) weakSelf = self;
    [[PPImageLoaderManager shared] fetchImageWithURL:urlString completion:^(UIImage * _Nullable image) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            [self.swiftUIHost setRemoteImageLoading:NO];
            if (!image || ![self.pet.imageURL isEqualToString:urlString] || !PPEditorMatchesOwner(self.ownerUID)) return;
            self.swiftUIRemoteImage = image;
            [self pp_updateSwiftUIEditorHost];
        });
    }];
}

- (void)pp_updateSwiftUIEditorHost {
    if (!self.swiftUIHost) return;
    [self.swiftUIHost updateName:self.swiftUIName ?: @""
                            breed:self.swiftUIBreed ?: @""
                              age:self.swiftUIAge ?: @""
                        isDefault:self.swiftUIDefault
                     vaccinations:self.records ?: @[]
                    selectedImage:self.selectedImage
                      remoteImage:self.swiftUIRemoteImage
                         isSaving:(self.isSaving || self.isLoadingPhoto)
                    saveSucceeded:self.swiftUISaveSucceeded];
}

#pragma mark - Lifecycle

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.pet.petID.length > 0
        ? (kLang(@"pet_edit_title") ?: @"Edit Pet")
        : (kLang(@"pet_add_title") ?: @"Add Pet");
    [self pp_buildSwiftUI];
}

- (void)dealloc {
    [self.photoLoadProgress cancel];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - Appearance

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.view.semanticContentAttribute = PPEditorSemanticAttr();
    self.previousNavigationBarHidden = self.navigationController.isNavigationBarHidden;
    [self.navigationController setNavigationBarHidden:YES animated:animated];
    [self pp_updateSwiftUIEditorHost];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    if (!self.previousNavigationBarHidden) {
        [self.navigationController setNavigationBarHidden:NO animated:animated];
    }
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    PPPetsBeginFloatingAnimations(self.backgroundGlowViewTop, self.backgroundGlowViewBottom, self.floatingCircles);
    [self pp_animateEntranceIfNeeded];
}

- (void)pp_animateEntranceIfNeeded {
    if (self.didAnimateEntrance) {
        return;
    }
    self.didAnimateEntrance = YES;

    if (UIAccessibilityIsReduceMotionEnabled()) {
        self.headerCardView.alpha = 1.0;
        self.headerCardView.transform = CGAffineTransformIdentity;
        return;
    }

    self.headerCardView.alpha = 0.0;
    CGAffineTransform transform = CGAffineTransformMakeTranslation(0.0, 22.0);
    transform = CGAffineTransformScale(transform, 0.96, 0.96);
    self.headerCardView.transform = transform;

    [UIView animateWithDuration:0.60
                          delay:0.04
         usingSpringWithDamping:0.82
          initialSpringVelocity:0.18
                        options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
        self.headerCardView.alpha = 1.0;
        self.headerCardView.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.swiftUIHost) {
        UIEdgeInsets insets = self.additionalSafeAreaInsets;
        // The dock clearance is measured from the screen edge, not from our
        // already-inset safe area. Reserve only the uncovered overlap.
        CGFloat naturalBottomInset = MAX(0.0, self.view.safeAreaInsets.bottom - insets.bottom);
        CGFloat naturalSafeBottomY = CGRectGetMaxY(self.view.bounds) - naturalBottomInset;
        UITabBarController *tabs = self.tabBarController;
        UIView *anchor = [tabs isKindOfClass:PPRootTabBarController.class]
            ? [(PPRootTabBarController *)tabs pp_novaAmbientBottomNavigationAnchorView] : nil;
        CGFloat clearance = 0.0;
        if (anchor.window && anchor.window == self.view.window && !CGRectIsEmpty(anchor.bounds)) {
            CGFloat dockTopY = CGRectGetMinY([anchor convertRect:anchor.bounds toView:self.view]);
            clearance = MAX(0.0, naturalSafeBottomY - dockTopY);
        } else {
            // During dock transitions, the shared measurement is a fallback.
            // UIKit already protects the system safe area (and native tab bar).
            CGFloat measured = [PPPetAdViewerLegacyBridge bottomNavigationClearanceFromViewController:self];
            clearance = MAX(0.0, measured - naturalBottomInset);
        }
        if (fabs(insets.bottom - clearance) > 0.5) {
            insets.bottom = clearance;
            self.additionalSafeAreaInsets = insets;
        }
        return;
    }
    [self pp_applyCanvasBackground];
    self.backgroundGlowViewTop.layer.cornerRadius = CGRectGetWidth(self.backgroundGlowViewTop.bounds) * 0.5;
    self.backgroundGlowViewBottom.layer.cornerRadius = CGRectGetWidth(self.backgroundGlowViewBottom.bounds) * 0.5;
    [self.view sendSubviewToBack:self.backgroundGlowViewBottom];
    [self.view sendSubviewToBack:self.backgroundGlowViewTop];
    [self pp_updateHeaderLayout];
}

- (void)pp_applyCanvasBackground {
    PPPetsApplyCanvasBackground(self, nil);
    self.tableView.backgroundColor = UIColor.clearColor;
}

- (void)pp_setupBackdrop {
    if (self.backgroundGlowViewTop || self.backgroundGlowViewBottom) {
        return;
    }

    UIView *topGlow = PPPetsBuildGlowView(PPPetsGlowFill(0.93, 0.80, 0.69, 0.12),
                                          PPPetsGlowFill(0.98, 0.82, 0.60, 1.0),
                                          0.10,
                                          64.0);
    UIView *bottomGlow = PPPetsBuildGlowView(PPPetsGlowFill(0.72, 0.45, 0.42, 0.06),
                                             PPPetsGlowFill(0.68, 0.27, 0.33, 1.0),
                                             0.08,
                                             72.0);

    [self.view insertSubview:topGlow belowSubview:self.tableView];
    [self.view insertSubview:bottomGlow belowSubview:self.tableView];

    [NSLayoutConstraint activateConstraints:@[
        [topGlow.widthAnchor constraintEqualToConstant:220.0],
        [topGlow.heightAnchor constraintEqualToConstant:220.0],
        [topGlow.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:-72.0],
        [topGlow.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:84.0],

        [bottomGlow.widthAnchor constraintEqualToConstant:200.0],
        [bottomGlow.heightAnchor constraintEqualToConstant:200.0],
        [bottomGlow.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor constant:48.0],
        [bottomGlow.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:-64.0],
    ]];

    self.backgroundGlowViewTop = topGlow;
    self.backgroundGlowViewBottom = bottomGlow;

    self.floatingCircles = PPPetsBuildFloatingCircles(self.view);
}

#pragma mark - Hero Header

- (void)pp_buildHeroHeader {
    self.headerRoot = [[UIView alloc] init];
    self.headerRoot.backgroundColor = UIColor.clearColor;

    UIView *cardView = [[UIView alloc] init];
    cardView.translatesAutoresizingMaskIntoConstraints = NO;
    PPPetsApplySurfaceStyle(cardView, 34.0);
    [self.headerRoot addSubview:cardView];

    UIView *tintView = [[UIView alloc] init];
    tintView.translatesAutoresizingMaskIntoConstraints = NO;
    tintView.backgroundColor = PPPetsUISurfaceTintColor();
    tintView.layer.cornerRadius = 34.0;
    tintView.layer.masksToBounds = YES;
    [cardView addSubview:tintView];

    UIView *ambientGlow = PPPetsBuildGlowView([PPPetsUIBrandColor() colorWithAlphaComponent:0.16],
                                              [PPPetsUIBrandColor() colorWithAlphaComponent:0.50],
                                              0.16,
                                              42.0);
    ambientGlow.layer.cornerRadius = 94.0;
    [cardView addSubview:ambientGlow];

    UIView *secondaryGlow = PPPetsBuildGlowView(PPPetsCardOverlay(0.40),
                                                PPPetsCardOverlay(0.45),
                                                0.20,
                                                22.0);
    secondaryGlow.layer.cornerRadius = 58.0;
    [cardView addSubview:secondaryGlow];

    UIView *accentBar = [[UIView alloc] init];
    accentBar.translatesAutoresizingMaskIntoConstraints = NO;
    accentBar.backgroundColor = PPPetsUIBrandColor();
    accentBar.layer.cornerRadius = 2.0;
    [cardView addSubview:accentBar];

    UIView *eyebrowPill = [[UIView alloc] init];
    eyebrowPill.translatesAutoresizingMaskIntoConstraints = NO;
    eyebrowPill.backgroundColor = PPPetsCardOverlay(0.74);
    eyebrowPill.layer.cornerRadius = 13.0;
    eyebrowPill.layer.borderWidth = 1.0;
    [eyebrowPill pp_setBorderColor:[PPPetsUIBrandColor() colorWithAlphaComponent:0.10]];
    eyebrowPill.layer.masksToBounds = YES;
    [cardView addSubview:eyebrowPill];

    PPInsetLabel *eyebrowLabel = [[PPInsetLabel alloc] init];
    eyebrowLabel.translatesAutoresizingMaskIntoConstraints = NO;
    eyebrowLabel.font = [GM boldFontWithSize:11.0] ?: [UIFont systemFontOfSize:11.0 weight:UIFontWeightSemibold];
    eyebrowLabel.textColor = [PPPetsUIBrandColor() colorWithAlphaComponent:0.92];
    eyebrowLabel.textAlignment = NSTextAlignmentCenter;
    eyebrowLabel.textInsets = UIEdgeInsetsMake(2.0, 2.0, 2.0, 2.0);
    [eyebrowPill addSubview:eyebrowLabel];

    UIView *avatarHalo = [[UIView alloc] init];
    avatarHalo.translatesAutoresizingMaskIntoConstraints = NO;
    avatarHalo.backgroundColor = [PPPetsUIBrandColor() colorWithAlphaComponent:0.12];
    avatarHalo.layer.cornerRadius = 28.0;
    avatarHalo.layer.borderWidth = 0.0;
    [avatarHalo pp_setBorderColor:PPPetsCardOverlay(0.48)];
    [avatarHalo pp_setShadowColor:[PPPetsUIBrandColor() colorWithAlphaComponent:0.30]];
    avatarHalo.layer.shadowOpacity = 0.12;
    avatarHalo.layer.shadowRadius = 12.0;
    avatarHalo.layer.shadowOffset = CGSizeMake(0.0, 6.0);
    [cardView addSubview:avatarHalo];

    self.heroImageView = [[UIImageView alloc] init];
    self.heroImageView.translatesAutoresizingMaskIntoConstraints = NO;
    self.heroImageView.contentMode = UIViewContentModeScaleAspectFill;
    self.heroImageView.clipsToBounds = YES;
    self.heroImageView.layer.cornerRadius = 22.0;
    self.heroImageView.layer.borderWidth = 3.0;
    [self.heroImageView pp_setBorderColor:PPPetsCardOverlay(0.86)];
    self.heroImageView.backgroundColor = UIColor.clearColor;
    self.heroImageView.tintColor = PPPetsUIBrandColor();
    self.heroImageView.userInteractionEnabled = YES;
    [avatarHalo addSubview:self.heroImageView];

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    titleLabel.font = [GM boldFontWithSize:21.0] ?: [UIFont systemFontOfSize:21.0 weight:UIFontWeightBold];
    titleLabel.textColor = AppPrimaryTextClr;
    titleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    titleLabel.numberOfLines = 2;
    [cardView addSubview:titleLabel];

    UILabel *subtitleLabel = [[UILabel alloc] init];
    subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    subtitleLabel.font = [GM MidFontWithSize:14.0] ?: [UIFont systemFontOfSize:14.0 weight:UIFontWeightMedium];
    subtitleLabel.textColor = PPPetsUISecondaryTextColor();
    subtitleLabel.textAlignment = Language.alignmentForCurrentLanguage;
    subtitleLabel.numberOfLines = 2;
    [cardView addSubview:subtitleLabel];

    PPInsetLabel *metaLabel = [[PPInsetLabel alloc] init];
    metaLabel.translatesAutoresizingMaskIntoConstraints = NO;
    metaLabel.font = [GM MidFontWithSize:12.0] ?: [UIFont systemFontOfSize:12.0 weight:UIFontWeightMedium];
    metaLabel.textColor = [PPPetsUIBrandColor() colorWithAlphaComponent:0.92];
    metaLabel.textAlignment = Language.alignmentForCurrentLanguage;
    metaLabel.numberOfLines = 2;
    metaLabel.backgroundColor = PPPetsCardOverlay(0.78);
    metaLabel.layer.cornerRadius = 17.0;
    metaLabel.layer.borderWidth = 1.0;
    [metaLabel pp_setBorderColor:[PPPetsUIBrandColor() colorWithAlphaComponent:0.10]];
    metaLabel.layer.masksToBounds = YES;
    metaLabel.textInsets = UIEdgeInsetsMake(6.0, 12.0, 6.0, 12.0);
    [cardView addSubview:metaLabel];

    // Pencil edit badge on avatar corner
    UIButton *photoButton = [UIButton buttonWithType:UIButtonTypeSystem];
    photoButton.translatesAutoresizingMaskIntoConstraints = NO;
    UIImageSymbolConfiguration *pencilCfg = [UIImageSymbolConfiguration configurationWithPointSize:11.0 weight:UIImageSymbolWeightSemibold];
    [photoButton setImage:[[UIImage systemImageNamed:@"pencil" withConfiguration:pencilCfg] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] forState:UIControlStateNormal];
    photoButton.tintColor = UIColor.whiteColor;
    photoButton.backgroundColor = PPPetsUIBrandColor();
    photoButton.layer.cornerRadius = 11.0;
    photoButton.layer.borderWidth = 2.5;
    [photoButton pp_setBorderColor:UIColor.whiteColor];
    [photoButton pp_setShadowColor:[UIColor colorWithWhite:0.0 alpha:1.0]];
    photoButton.layer.shadowOpacity = 0.18;
    photoButton.layer.shadowRadius = 6.0;
    photoButton.layer.shadowOffset = CGSizeMake(0.0, 2.0);
    [photoButton addTarget:self action:@selector(pp_pickPhoto) forControlEvents:UIControlEventTouchUpInside];
    [avatarHalo addSubview:photoButton];

    [NSLayoutConstraint activateConstraints:@[
        [cardView.topAnchor constraintEqualToAnchor:self.headerRoot.topAnchor constant:10.0],
        [cardView.leadingAnchor constraintEqualToAnchor:self.headerRoot.leadingAnchor constant:20.0],
        [cardView.trailingAnchor constraintEqualToAnchor:self.headerRoot.trailingAnchor constant:-20.0],
        [cardView.bottomAnchor constraintEqualToAnchor:self.headerRoot.bottomAnchor constant:-14.0],

        [tintView.topAnchor constraintEqualToAnchor:cardView.topAnchor],
        [tintView.leadingAnchor constraintEqualToAnchor:cardView.leadingAnchor],
        [tintView.trailingAnchor constraintEqualToAnchor:cardView.trailingAnchor],
        [tintView.bottomAnchor constraintEqualToAnchor:cardView.bottomAnchor],

        [ambientGlow.widthAnchor constraintEqualToConstant:188.0],
        [ambientGlow.heightAnchor constraintEqualToConstant:188.0],
        [ambientGlow.topAnchor constraintEqualToAnchor:cardView.topAnchor constant:-82.0],
        [ambientGlow.trailingAnchor constraintEqualToAnchor:cardView.trailingAnchor constant:82.0],

        [secondaryGlow.widthAnchor constraintEqualToConstant:116.0],
        [secondaryGlow.heightAnchor constraintEqualToConstant:116.0],
        [secondaryGlow.bottomAnchor constraintEqualToAnchor:cardView.bottomAnchor constant:42.0],
        [secondaryGlow.leadingAnchor constraintEqualToAnchor:cardView.leadingAnchor constant:-34.0],

        [accentBar.topAnchor constraintEqualToAnchor:cardView.topAnchor constant:14.0],
        [accentBar.leadingAnchor constraintEqualToAnchor:cardView.leadingAnchor constant:24.0],
        [accentBar.widthAnchor constraintEqualToConstant:56.0],
        [accentBar.heightAnchor constraintEqualToConstant:4.0],

        [eyebrowPill.topAnchor constraintEqualToAnchor:accentBar.bottomAnchor constant:8.0],
        [eyebrowPill.leadingAnchor constraintEqualToAnchor:cardView.leadingAnchor constant:24.0],
        [eyebrowPill.trailingAnchor constraintLessThanOrEqualToAnchor:cardView.trailingAnchor constant:-24.0],
        [eyebrowPill.heightAnchor constraintGreaterThanOrEqualToConstant:26.0],

        [eyebrowLabel.topAnchor constraintEqualToAnchor:eyebrowPill.topAnchor constant:6.0],
        [eyebrowLabel.leadingAnchor constraintEqualToAnchor:eyebrowPill.leadingAnchor constant:12.0],
        [eyebrowLabel.trailingAnchor constraintEqualToAnchor:eyebrowPill.trailingAnchor constant:-12.0],
        [eyebrowLabel.bottomAnchor constraintEqualToAnchor:eyebrowPill.bottomAnchor constant:-6.0],

        [avatarHalo.leadingAnchor constraintEqualToAnchor:cardView.leadingAnchor constant:24.0],
        [avatarHalo.topAnchor constraintEqualToAnchor:eyebrowPill.bottomAnchor constant:12.0],
        [avatarHalo.widthAnchor constraintEqualToConstant:56.0],
        [avatarHalo.heightAnchor constraintEqualToConstant:56.0],

        [self.heroImageView.centerXAnchor constraintEqualToAnchor:avatarHalo.centerXAnchor],
        [self.heroImageView.centerYAnchor constraintEqualToAnchor:avatarHalo.centerYAnchor],
        [self.heroImageView.widthAnchor constraintEqualToConstant:44.0],
        [self.heroImageView.heightAnchor constraintEqualToConstant:44.0],

        [titleLabel.topAnchor constraintEqualToAnchor:avatarHalo.topAnchor constant:0.0],
        [titleLabel.leadingAnchor constraintEqualToAnchor:avatarHalo.trailingAnchor constant:14.0],
        [titleLabel.trailingAnchor constraintEqualToAnchor:cardView.trailingAnchor constant:-24.0],

        [subtitleLabel.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:4.0],
        [subtitleLabel.leadingAnchor constraintEqualToAnchor:titleLabel.leadingAnchor],
        [subtitleLabel.trailingAnchor constraintEqualToAnchor:titleLabel.trailingAnchor],

        [metaLabel.topAnchor constraintEqualToAnchor:subtitleLabel.bottomAnchor constant:8.0],
        [metaLabel.leadingAnchor constraintEqualToAnchor:titleLabel.leadingAnchor],
        [metaLabel.trailingAnchor constraintLessThanOrEqualToAnchor:cardView.trailingAnchor constant:-34.0],
        [metaLabel.bottomAnchor constraintEqualToAnchor:cardView.bottomAnchor constant:-16.0],
        [avatarHalo.bottomAnchor constraintLessThanOrEqualToAnchor:cardView.bottomAnchor constant:-18.0],

        [photoButton.widthAnchor constraintEqualToConstant:22.0],
        [photoButton.heightAnchor constraintEqualToConstant:22.0],
        [photoButton.trailingAnchor constraintEqualToAnchor:avatarHalo.trailingAnchor constant:-1.0],
        [photoButton.bottomAnchor constraintEqualToAnchor:avatarHalo.bottomAnchor constant:-1.0],
    ]];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(pp_pickPhoto)];
    [self.heroImageView addGestureRecognizer:tap];

    self.headerCardView = cardView;
    self.heroEyebrowLabel = eyebrowLabel;
    self.heroTitleLabel = titleLabel;
    self.heroSubtitleLabel = subtitleLabel;
    self.heroMetaLabel = metaLabel;
    self.heroPhotoButton = photoButton;
    self.tableView.tableHeaderView = self.headerRoot;
}

- (void)pp_refreshHeroHeader {
    NSString *name = [[self.infoFormView valueForIdentifier:@"name"] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (name.length == 0) {
        name = self.pet.name.length ? self.pet.name : (kLang(@"pet_add_title") ?: @"Add Pet");
    }

    NSString *breed = [[self.infoFormView valueForIdentifier:@"breed"] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (breed.length == 0) {
        breed = self.pet.breed ?: @"";
    }

    NSString *ageValue = [[self.infoFormView valueForIdentifier:@"age"] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSInteger months = ageValue.length ? ageValue.integerValue : self.pet.ageInMonths;
    PPPetProfile *previewPet = [PPPetProfile new];
    previewPet.name = name ?: @"";
    previewPet.ageInMonths = MAX(0, months);
    NSString *ageText = months > 0 ? [previewPet displayAgeText] : @"";

    NSMutableArray<NSString *> *subtitleParts = [NSMutableArray array];
    if (breed.length) [subtitleParts addObject:breed];
    if (ageText.length) [subtitleParts addObject:ageText];

    self.heroEyebrowLabel.text = self.pet.petID.length > 0
        ? (kLang(@"pet_edit_title") ?: @"Edit Pet")
        : (kLang(@"pet_add_title") ?: @"Add Pet");
    self.heroTitleLabel.text = name.length ? name : (kLang(@"pet_name_placeholder") ?: @"Your pet");
    self.heroSubtitleLabel.text = subtitleParts.count
        ? [subtitleParts componentsJoinedByString:@" · "]
        : (kLang(@"pet_profiles_empty_subtitle") ?: @"Shape your pet profile with a clear identity, photo, and vaccine history.");

    BOOL isDefault = self.defaultSwitch ? self.defaultSwitch.isOn : self.pet.isDefaultPet;
    NSString *defaultText = isDefault ? (kLang(@"pet_default_action") ?: @"Default pet") : (kLang(@"pet_section_vaccinations") ?: @"Vaccinations");
    self.heroMetaLabel.text = [NSString stringWithFormat:@"%ld %@ · %@",
                               (long)self.records.count,
                               (kLang(@"pet_vaccines_short") ?: @"vaccines"),
                               defaultText];

    UIImage *placeholder = [PPModernAvatarRenderer avatarImageForName:(name ?: @"") size:44];
    if (self.selectedImage) {
        self.heroImageView.image = self.selectedImage;
    } else {
        PPEditorLoadImage(self.heroImageView, self.pet.imageURL, placeholder);
    }

    [self pp_updateHeaderLayout];
}

- (void)pp_updateHeaderLayout {
    if (!self.headerRoot) {
        return;
    }

    CGFloat headerWidth = CGRectGetWidth(self.tableView.bounds);
    if (headerWidth <= 0.0) {
        headerWidth = CGRectGetWidth(self.view.bounds);
    }

    CGRect bounds = self.headerRoot.bounds;
    if (ABS(bounds.size.width - headerWidth) > 0.5) {
        bounds.size.width = headerWidth;
        self.headerRoot.bounds = bounds;
    }

    [self.headerRoot setNeedsLayout];
    [self.headerRoot layoutIfNeeded];
    CGFloat headerHeight = [self.headerRoot systemLayoutSizeFittingSize:CGSizeMake(headerWidth, UILayoutFittingCompressedSize.height)
                                         withHorizontalFittingPriority:UILayoutPriorityRequired
                                               verticalFittingPriority:UILayoutPriorityFittingSizeLevel].height;
    CGRect frame = self.headerRoot.frame;
    frame.size.width = headerWidth;
    frame.size.height = headerHeight;
    self.headerRoot.frame = frame;
    self.tableView.tableHeaderView = self.headerRoot;
}

#pragma mark - Photo Picker

- (void)pp_handleBack {
    if (self.isSaving || self.isLoadingPhoto) return;
    BOOL photoChanged = self.selectedImage != nil || (self.originalPet.imageURL.length && !self.pet.imageURL.length);
    if (!self.swiftUISaveSucceeded && (photoChanged || [self.swiftUIHost hasUnsavedPassportChanges])) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:kLang(@"passport_discard_profile")
          message:nil preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:kLang(@"passport_keep_editing") style:UIAlertActionStyleCancel handler:nil]];
        __weak typeof(self) weakSelf = self;
        [alert addAction:[UIAlertAction actionWithTitle:kLang(@"passport_discard_action") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            [weakSelf pp_leavePassportEditor];
        }]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    [self pp_leavePassportEditor];
}

- (void)pp_leavePassportEditor {
    if (self.navigationController.viewControllers.count > 1) {
        [self.navigationController popViewControllerAnimated:YES];
    } else {
        [self dismissViewControllerAnimated:YES completion:nil];
    }
}

- (BOOL)pp_canChooseAvatarPhoto {
    if (self.isSaving || self.isLoadingPhoto || self.swiftUISaveSucceeded) return NO;
    if (!PPEditorMatchesOwner(self.ownerUID)) {
        [self pp_rejectChangedOwner];
        return NO;
    }
    return YES;
}

- (void)pp_pickPhoto {
    UIImage *preview = self.selectedImage ?: self.swiftUIRemoteImage;
    [PPAvatarPhotoActionSheet presentFrom:self
                                subject:PPAvatarPhotoSubjectPet
                           previewImage:preview
                        placeholderName:self.swiftUIName ?: self.pet.name ?: @""
                               hasPhoto:(preview != nil || self.pet.imageURL.length > 0)];
}

- (void)pp_confirmAvatarRemoval {
    BOOL hasStoredPhoto = self.pet.imageURL.length > 0;
    if (!hasStoredPhoto && !self.selectedImage && !self.swiftUIRemoteImage) return;
    UIAlertController *confirmation = [UIAlertController alertControllerWithTitle:kLang(@"pet_photo_remove")
        message:kLang(hasStoredPhoto ? @"pet_photo_remove_confirm" : @"profile_photo_discard_confirm")
        preferredStyle:UIAlertControllerStyleAlert];
    [confirmation addAction:[UIAlertAction actionWithTitle:kLang(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [confirmation addAction:[UIAlertAction actionWithTitle:kLang(@"pet_photo_remove") style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
        __strong typeof(weakSelf) self = weakSelf;
        if (![self pp_canChooseAvatarPhoto]) return;
        // Clear only the working copy. A late remote fetch also checks this URL.
        self.pet.imageURL = @"";
        self.swiftUIRemoteImage = nil;
        [self.swiftUIHost setRemoteImageLoading:NO];
        [self pp_updatePhotoDraft:nil];
    }]];
    [self presentViewController:confirmation animated:YES completion:nil];
}

- (void)pp_updatePhotoDraft:(UIImage *)image {
    self.selectedImage = image;
    if (self.swiftUIHost) {
        [self pp_updateSwiftUIEditorHost];
    } else {
        [self pp_refreshHeroHeader];
    }
}

- (void)pp_cropPetPhoto:(UIImage *)image {
    if (!self.viewIfLoaded.window || self.presentedViewController || ![self pp_canChooseAvatarPhoto]) return;
    if (![image isKindOfClass:UIImage.class] || image.size.width <= 0 || image.size.height <= 0) {
        [PPHUD showError:kLang(@"pet_editor_photo_error_title") subtitle:kLang(@"pet_editor_photo_load_error")];
        return;
    }
    [UIImage pp_presentCircularCropperWithImage:image fromController:self];
}

// Use the square behind the circular guide so the pet's opaque JPEG retains
// the corners needed by the rounded-square portrait in Companion Passport.
- (void)cropViewController:(TOCropViewController *)cropViewController
            didCropToImage:(UIImage *)image
                  withRect:(CGRect)cropRect
                     angle:(NSInteger)angle {
    if (!cropViewController.viewIfLoaded.window || cropViewController.navigationController.isBeingDismissed) return;
    [cropViewController dismissViewControllerAnimated:YES completion:^{
        if (!self.viewIfLoaded.window || ![self pp_canChooseAvatarPhoto]) return;
        if (!image) {
            [PPHUD showError:kLang(@"pet_editor_photo_error_title") subtitle:kLang(@"pet_editor_photo_load_error")];
            return;
        }
        [self pp_updatePhotoDraft:image];
        [PPFunc triggerLightHaptic];
    }];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
    [picker dismissViewControllerAnimated:YES completion:nil];
}

- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary<NSString *, id> *)info {
    UIImage *image = info[UIImagePickerControllerOriginalImage];
    [picker dismissViewControllerAnimated:YES completion:^{
        [self pp_cropPetPhoto:image];
    }];
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    NSItemProvider *provider = results.firstObject.itemProvider;
    [picker dismissViewControllerAnimated:YES completion:^{
        if (provider && self.viewIfLoaded.window && [self pp_canChooseAvatarPhoto]) {
            [self pp_loadPetPhotoFromProvider:provider];
        }
    }];
}

- (void)pp_finishPetPhotoLoad {
    self.photoLoadProgress = nil;
    self.isLoadingPhoto = NO;
    [self.swiftUIHost setPhotoLoadCancellation:nil];
    [self pp_updateSwiftUIEditorHost];
}

- (void)pp_cancelPetPhotoLoad {
    if (!self.isLoadingPhoto) return;
    // Invalidate first so a provider completing during cancellation cannot reopen the cropper.
    self.photoRequestID++;
    [self.photoLoadProgress cancel];
    [self pp_finishPetPhotoLoad];
}

- (void)pp_loadPetPhotoFromProvider:(NSItemProvider *)provider {
    self.isLoadingPhoto = YES;
    NSUInteger requestID = ++self.photoRequestID;
    __weak typeof(self) ws = self;
    [self.swiftUIHost setPhotoLoadCancellation:^{
        if (ws.photoRequestID == requestID) [ws pp_cancelPetPhotoLoad];
    }];
    [self pp_updateSwiftUIEditorHost];
    // Recover even if the iCloud provider never calls its completion handler.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 45 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        __strong typeof(ws) self = ws;
        if (!self || !self.isLoadingPhoto || requestID != self.photoRequestID) return;
        [self pp_cancelPetPhotoLoad];
        if (self.viewIfLoaded.window && [self pp_canChooseAvatarPhoto]) {
            [PPHUD showError:kLang(@"pet_editor_photo_error_title") subtitle:kLang(@"pet_editor_photo_timeout")];
        }
    });
    void (^finish)(UIImage *, NSError *) = ^(UIImage *image, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(ws) self = ws;
            if (!self || !self.isLoadingPhoto || requestID != self.photoRequestID) return;
            [self pp_finishPetPhotoLoad];
            [self pp_cropPetPhoto:error ? nil : image];
        });
    };
    if ([provider hasItemConformingToTypeIdentifier:@"public.image"]) {
        self.photoLoadProgress = [provider loadDataRepresentationForTypeIdentifier:@"public.image" completionHandler:^(NSData *data, NSError *error) {
            UIImage *image = nil;
            if (data.length) {
                CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
                if (source) {
                    NSDictionary *options = @{
                        (__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                        (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform: @YES,
                        (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize: @1600
                    };
                    CGImageRef thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
                    if (thumbnail) {
                        image = [UIImage imageWithCGImage:thumbnail];
                        CGImageRelease(thumbnail);
                    }
                    CFRelease(source);
                }
            }
            if (image) { finish(image, nil); return; }
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(ws) self = ws;
                if (!self || requestID != self.photoRequestID) return;
                if (![provider canLoadObjectOfClass:UIImage.class]) { finish(nil, error); return; }
                self.photoLoadProgress = [provider loadObjectOfClass:UIImage.class completionHandler:^(UIImage *fallback, NSError *fallbackError) {
                    finish(fallback, fallbackError);
                }];
            });
        }];
    } else if ([provider canLoadObjectOfClass:UIImage.class]) {
        self.photoLoadProgress = [provider loadObjectOfClass:UIImage.class completionHandler:^(UIImage *image, NSError *error) {
            finish(image, error);
        }];
    } else {
        finish(nil, nil);
    }
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return PPEditorSectionCount;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (indexPath.section == PPEditorSectionSettings || indexPath.section == PPEditorSectionVaccinations) {
            return 60.0;
    }
    if (indexPath.section == PPEditorSectionInfo) {
            return UITableViewAutomaticDimension;
    }
    return UITableViewAutomaticDimension;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case PPEditorSectionPhoto:        return 0;
        case PPEditorSectionInfo:         return 1;
        case PPEditorSectionSettings:     return 1;
        case PPEditorSectionVaccinations: return (NSInteger)self.records.count + 1;
        default: return 0;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return nil; // Custom header views used instead
}

#pragma mark - Section Header (ProfileVC accent-bar pattern)

- (UIView *)pp_sectionHeaderWithTitle:(NSString *)title subtitle:(NSString *)subtitle {
    return PPPetsBuildSectionHeaderView(title, subtitle);
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    switch (section) {
        case PPEditorSectionInfo:
            return [self pp_sectionHeaderWithTitle:(kLang(@"pet_section_info") ?: @"Basic Info")
                                         subtitle:(kLang(@"pet_section_info_hint") ?: @"Name, breed, and age help the profile feel complete at a glance.")];
        case PPEditorSectionSettings:
            return [self pp_sectionHeaderWithTitle:(kLang(@"pet_section_settings") ?: @"Settings")
                                         subtitle:(kLang(@"pet_section_settings_hint") ?: @"Choose whether this profile should lead the rest of the pet experience.")];
        case PPEditorSectionVaccinations:
            return [self pp_sectionHeaderWithTitle:(kLang(@"pet_section_vaccinations") ?: @"Vaccinations")
                                         subtitle:(kLang(@"pet_section_vaccinations_hint") ?: @"Keep quick history notes so reminders and care decisions stay easy to scan.")];
        default:
            return [UIView new];
    }
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    switch (section) {
        case PPEditorSectionInfo:
        case PPEditorSectionSettings:
        case PPEditorSectionVaccinations:
            return 76.0;
        default:
            return 0.000001;
    }
}

- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section {
    return 0.000001;
}

- (UIView *)tableView:(UITableView *)tableView viewForFooterInSection:(NSInteger)section {
    return [UIView new];
}

- (CGFloat)tableView:(UITableView *)tableView estimatedHeightForHeaderInSection:(NSInteger)section {
    return [self tableView:tableView heightForHeaderInSection:section];
}

- (CGFloat)tableView:(UITableView *)tableView estimatedHeightForFooterInSection:(NSInteger)section {
    return 0.000001;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    switch (indexPath.section) {

        case PPEditorSectionInfo: {
            UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"form_cell" forIndexPath:indexPath];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            cell.backgroundColor = UIColor.clearColor;
            cell.contentView.backgroundColor = UIColor.clearColor;
            
            if (![cell.contentView.subviews containsObject:self.infoFormView]) {
                [cell.contentView addSubview:self.infoFormView];
                [NSLayoutConstraint activateConstraints:@[
                    [self.infoFormView.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:0.0],
                    [self.infoFormView.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:20.0],
                    [self.infoFormView.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-20.0],
                    [self.infoFormView.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:0.0],
                ]];
            }
            return cell;
        }

        case PPEditorSectionSettings: {
            PPPetEditorActionCell *cell = [tableView dequeueReusableCellWithIdentifier:@"toggle" forIndexPath:indexPath];
            cell.textLabel.text          = kLang(@"pet_default_toggle") ?: @"Set as default pet";
            cell.textLabel.font          = [GM MidFontWithSize:16.0] ?: [UIFont systemFontOfSize:PPFontBody weight:UIFontWeightMedium];
            cell.textLabel.textColor     = AppPrimaryTextClr;
            cell.textLabel.textAlignment = Language.alignmentForCurrentLanguage;
            cell.selectionStyle          = UITableViewCellSelectionStyleNone;
            cell.imageView.image         = [[UIImage systemImageNamed:@"star.circle"] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
            cell.imageView.tintColor     = UIColor.systemYellowColor;

            if (!self.defaultSwitch) {
                self.defaultSwitch = [UISwitch new];
                self.defaultSwitch.onTintColor = PPPetsUIBrandColor();
                self.defaultSwitch.on = self.pet.isDefaultPet;
                [self.defaultSwitch addTarget:self action:@selector(pp_defaultSwitchChanged:) forControlEvents:UIControlEventValueChanged];
            }
            cell.accessoryView = self.defaultSwitch;
            return cell;
        }

        case PPEditorSectionVaccinations: {
            if (indexPath.row < (NSInteger)self.records.count) {
                PPPetEditorVaccineCell *cell = [tableView dequeueReusableCellWithIdentifier:@"vaccine" forIndexPath:indexPath];
                [cell configureWithRecord:self.records[indexPath.row]];
                __weak typeof(self) ws = self;
                NSInteger idx = indexPath.row;
                cell.onDelete = ^{ [ws pp_deleteVaccineAtIndex:idx]; };
                return cell;
            } else {
                PPPetEditorActionCell *cell = [tableView dequeueReusableCellWithIdentifier:@"addBtn" forIndexPath:indexPath];
                cell.textLabel.text          = kLang(@"pet_vaccine_add") ?: @"Add Vaccination Record";
                cell.textLabel.font          = [GM boldFontWithSize:14.0] ?: [UIFont systemFontOfSize:PPFontBody weight:UIFontWeightMedium];
                cell.textLabel.textColor     = PPPetsUIBrandColor();
                cell.textLabel.textAlignment = Language.alignmentForCurrentLanguage;
                cell.imageView.image         = [[UIImage systemImageNamed:@"plus.circle.fill"] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
                cell.imageView.tintColor     = PPPetsUIBrandColor();
                return cell;
            }
        }

        default: return [UITableViewCell new];
    }
}

#pragma mark - UITableViewDelegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == PPEditorSectionInfo && indexPath.row == PPEditorInfoRowBreed) {
        [self pp_presentCategoryPicker];
        return;
    }
    if (indexPath.section == PPEditorSectionVaccinations) {
        if (indexPath.row >= (NSInteger)self.records.count) {
            [self pp_addVaccination];
        } else {
            [self pp_editVaccineAtIndex:indexPath.row];
        }
    }
}

- (void)pp_applyCellChrome:(UITableViewCell *)cell
               atIndexPath:(NSIndexPath *)indexPath
{
    if (indexPath.section == PPEditorSectionInfo) {
        cell.backgroundColor = UIColor.clearColor;
        cell.contentView.backgroundColor = UIColor.clearColor;
        cell.layer.shadowOpacity = 0.0f;
        cell.layer.shadowRadius = 0.0f;
        cell.layer.shadowOffset = CGSizeZero;
        cell.layer.shadowColor = UIColor.clearColor.CGColor;
        cell.layer.masksToBounds = NO;
        cell.contentView.layer.cornerRadius = 0.0;
        cell.contentView.layer.borderWidth = 0.0;
        cell.contentView.layer.borderColor = UIColor.clearColor.CGColor;
        cell.contentView.layer.masksToBounds = NO;
        return;
    }

    PPPetsApplySurfaceCellStyle(cell, 20.0);
}

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
    [self pp_applyCellChrome:cell atIndexPath:indexPath];
}

#pragma mark - Category Picker

- (void)pp_presentCategoryPicker {
    [self.view endEditing:YES];
    NSArray *options = [[MainKindsArrayManager shared] visibleMainKindsSnapshot];
    if (options.count == 0) {
        [PPHUD showError:kLang(@"address_no_options_available") subtitle:kLang(@"passport_retry")];
        [[MainKindsArrayManager shared] loadMainDataCompletionHandler:nil];
        return;
    }
    
    __weak typeof(self) ws = self;
    PPSelectOptionViewController *vc = [[PPSelectOptionViewController alloc]
        initWithOptions:options
                  title:kLang(@"selectSpecies")
                    row:nil
       presentationStyle:PPSelectOptionPresentationSheet
             completion:^(id _Nullable selectedObject) {
        if (![selectedObject isKindOfClass:MainKindsModel.class]) return;
        MainKindsModel *kind = (MainKindsModel *)selectedObject;
        // Compare stable identifiers rather than localized names.
        BOOL speciesChanged = ws.pet.categoryId != kind.ID;
        ws.pet.categoryId = kind.ID;
        ws.pet.categoryName = kind.KindName;
        if (speciesChanged) {
            ws.actualBreed = @"";
            [ws.swiftUIHost setActualBreed:@""];
        }
        if (ws.swiftUIHost) {
            ws.swiftUIBreed = kind.KindName ?: @"";
            [ws pp_updateSwiftUIEditorHost];
        } else {
            [ws.infoFormView setValue:kind.KindName forIdentifier:@"breed"];
            [ws pp_refreshHeroHeader];
        }
        }];
    vc.selectedOption = [[MainKindsArrayManager shared] mainKindForID:self.pet.categoryId];
    [self presentViewController:vc animated:YES completion:nil];
}

- (void)pp_presentBreedPicker {
    [self.view endEditing:YES];
    MainKindsModel *kind = [[MainKindsArrayManager shared] mainKindForID:self.pet.categoryId];
    if (!kind || self.pet.categoryId <= 0) {
        [PPHUD showError:kLang(@"adopt_form_select_species_first") subtitle:nil];
        return;
    }
    NSArray<SubKindModel *> *options = [kind.SubKindsArray copy] ?: @[];
    if (!options.count) {
        [PPHUD showError:kLang(@"adopt_form_no_breeds_available") subtitle:nil];
        [[MainKindsArrayManager shared] loadMainDataCompletionHandler:nil];
        return;
    }
    NSInteger selectedKindID = kind.ID;
    __weak typeof(self) weakSelf = self;
    PPSelectOptionViewController *vc = [[PPSelectOptionViewController alloc]
        initWithOptions:options
                  title:kLang(@"adopt_form_select_breed")
                    row:nil
       presentationStyle:PPSelectOptionPresentationSheet
             completion:^(id selectedObject) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || self.pet.categoryId != selectedKindID ||
            ![selectedObject isKindOfClass:SubKindModel.class]) return;
        SubKindModel *sub = selectedObject;
        MainKindsModel *currentKind = [[MainKindsArrayManager shared] mainKindForID:selectedKindID];
        SubKindModel *current = [currentKind subKindForID:sub.ID];
        if (!current) return;
        self.actualBreed = current.SubKindName ?: @"";
        [self.swiftUIHost setActualBreed:self.actualBreed];
    }];
    for (SubKindModel *sub in options) {
        if ([self.actualBreed isEqualToString:sub.SubKindName] ||
            [self.actualBreed isEqualToString:sub.SubKindNameAr] ||
            [self.actualBreed isEqualToString:sub.SubKindNameEn]) {
            vc.selectedOption = sub;
            break;
        }
    }
    [self presentViewController:vc animated:YES completion:nil];
}

#pragma mark - Vaccinations

- (void)pp_addVaccination {
    __weak typeof(self) ws = self;
    [PPVaccinationEditorSheet presentFromViewController:self
                                             withRecord:nil
                                             completion:^(PPPetVaccinationRecord *rec, BOOL saved) {
        if (!saved || !rec) return;
        [ws.records addObject:rec];
        if (ws.swiftUIHost) {
            [ws pp_updateSwiftUIEditorHost];
            return;
        }
        CGPoint savedOffset = ws.tableView.contentOffset;
        [UIView performWithoutAnimation:^{
            [ws.tableView reloadSections:[NSIndexSet indexSetWithIndex:PPEditorSectionVaccinations]
                        withRowAnimation:UITableViewRowAnimationNone];
        }];
        [ws.tableView layoutIfNeeded];
        ws.tableView.contentOffset = savedOffset;
        [ws pp_refreshHeroHeader];
    }];
}

- (void)pp_editVaccineAtIndex:(NSInteger)idx {
    if (idx < 0 || idx >= (NSInteger)self.records.count) return;
    PPPetVaccinationRecord *rec = self.records[idx];

    __weak typeof(self) ws = self;
    [PPVaccinationEditorSheet presentFromViewController:self
                                             withRecord:rec
                                             completion:^(PPPetVaccinationRecord *updatedRec, BOOL saved) {
        if (!saved) return;
        if (ws.swiftUIHost) {
            [ws pp_updateSwiftUIEditorHost];
            return;
        }
        CGPoint savedOffset = ws.tableView.contentOffset;
        [UIView performWithoutAnimation:^{
            [ws.tableView reloadSections:[NSIndexSet indexSetWithIndex:PPEditorSectionVaccinations]
                        withRowAnimation:UITableViewRowAnimationNone];
        }];
        [ws.tableView layoutIfNeeded];
        ws.tableView.contentOffset = savedOffset;
        [ws pp_refreshHeroHeader];
    }];
}

- (void)pp_deleteVaccineAtIndex:(NSInteger)idx {
    if (idx < 0 || idx >= (NSInteger)self.records.count) return;
    [self.records removeObjectAtIndex:idx];
    if (self.swiftUIHost) {
        [self pp_updateSwiftUIEditorHost];
        return;
    }
    CGPoint savedOffset = self.tableView.contentOffset;
    [UIView performWithoutAnimation:^{
        [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:PPEditorSectionVaccinations]
                      withRowAnimation:UITableViewRowAnimationNone];
    }];
    [self.tableView layoutIfNeeded];
    self.tableView.contentOffset = savedOffset;
    [self pp_refreshHeroHeader];
}

#pragma mark - Save

- (void)pp_rejectChangedOwner {
    self.isSaving = NO;
    self.swiftUISaveSucceeded = NO;
    [self pp_updateSwiftUIEditorHost];
    if (self.view.window) {
        [PPHUD showError:kLang(self.ownerUID.length ? @"pet_editor_session_changed_title" : @"login_required_title")
                subtitle:kLang(self.ownerUID.length ? @"pet_editor_session_changed_message" : @"login_required_message")];
    }
}

- (void)pp_save {
    if (self.isSaving || self.isLoadingPhoto || self.swiftUISaveSucceeded) return;
    if (!PPEditorMatchesOwner(self.ownerUID)) { [self pp_rejectChangedOwner]; return; }

    NSString *nameSource = self.swiftUIHost
        ? (self.swiftUIName ?: @"")
        : ([self.infoFormView valueForIdentifier:@"name"] ?: @"");
    NSString *name = [nameSource stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (name.length == 0) {
        PPFormFieldRowView *row = [self.infoFormView rowForIdentifier:@"name"];
        if (row) {
            CAKeyframeAnimation *shake = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
            shake.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
            shake.duration = 0.4;
            shake.values   = @[@(-8), @(8), @(-6), @(6), @(-4), @(4), @0];
            [row.layer addAnimation:shake forKey:@"shake"];
        }

        [PPHUD showError:(kLang(@"pet_name_required") ?: @"Name Required")
                subtitle:(kLang(@"pet_name_required_msg") ?: @"Please enter your pet's name")];
        return;
    }

    NSString *ageSource = self.swiftUIHost
        ? (self.swiftUIAge ?: @"")
        : ([self.infoFormView valueForIdentifier:@"age"] ?: @"");
    NSInteger ageInMonths = 0;
    if (!PPEditorParseAge(ageSource, &ageInMonths)) {
        [PPHUD showError:kLang(@"pet_editor_age_error_title") subtitle:kLang(@"passport_legacy_age")];
        return;
    }

    self.isSaving = YES;
    self.swiftUISaveSucceeded = NO;
    self.pet.name = name;
    self.pet.breed = self.swiftUIHost
        ? ([self.actualBreed stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"")
        : (self.pet.breed ?: @"");
    self.pet.ageInMonths = ageInMonths;
    self.pet.isDefaultPet = self.swiftUIHost ? self.swiftUIDefault : self.defaultSwitch.isOn;
    self.pet.vaccinations = self.records.copy;
    [self pp_updateSwiftUIEditorHost];

    [PPHUD showIndeterminateIn:self.view title:(kLang(@"please_wait") ?: @"Saving…") subtitle:nil];

    // The operation owns its snapshot until completion; navigation owns only UI.
    PPPetProfile *savedPet = self.pet;
    PPPetProfile *originalPet = self.originalPet;
    NSString *ownerUID = self.ownerUID;
    __weak typeof(self) ws = self;
    void (^persist)(void) = ^{
        // A photo upload may finish after sign-out or an account switch.
        if (!PPEditorMatchesOwner(ownerUID)) { [ws pp_rejectChangedOwner]; return; }
        [[UserManager sharedManager] savePetProfile:savedPet completion:^(NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(ws) self = ws;
                self.isSaving = NO;
                if (!PPEditorMatchesOwner(ownerUID)) { [self pp_rejectChangedOwner]; return; }
                if (error) {
                    self.swiftUISaveSucceeded = NO;
                    [self pp_updateSwiftUIEditorHost];
                    if (self.view.window) {
                        [PPHUD showError:(kLang(@"SomethingWentWrong") ?: @"Error") subtitle:error.localizedDescription];
                    }
                } else {
                    // Refresh the caller's in-memory object only after persistence.
                    originalPet.petID = savedPet.petID;
                    originalPet.name = savedPet.name;
                    originalPet.breed = savedPet.breed;
                    originalPet.categoryId = savedPet.categoryId;
                    originalPet.categoryName = savedPet.categoryName;
                    originalPet.ageInMonths = savedPet.ageInMonths;
                    originalPet.imageURL = savedPet.imageURL;
                    originalPet.isDefaultPet = savedPet.isDefaultPet;
                    originalPet.vaccinations = savedPet.vaccinations;
                    originalPet.createdAt = savedPet.createdAt;
                    originalPet.updatedAt = savedPet.updatedAt;
                    self.swiftUISaveSucceeded = YES;
                    [self pp_updateSwiftUIEditorHost];
                    if (!self.view.window) return;
                    [PPHUD showSuccess:(kLang(@"Done") ?: @"Saved") subtitle:nil];
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        // Do not pop a different route if the user left during I/O.
                        if (ws.navigationController.topViewController == ws) {
                            [ws pp_handleBack];
                        } else if (!ws.navigationController && ws.presentingViewController) {
                            [ws pp_handleBack];
                        }
                    });
                }
            });
        }];
    };

    if (self.selectedImage) {
        NSString *petID = self.pet.petID.length ? self.pet.petID : [NSUUID UUID].UUIDString;
        self.pet.petID = petID;
        [[UserManager sharedManager] uploadPetImage:self.selectedImage petID:petID completion:^(NSString *imageURL, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(ws) self = ws;
                if (error || imageURL.length == 0) {
                    NSLog(@"[PetProfileEditor] Pet image upload failed (code=%ld)", (long)error.code);
                    self.isSaving = NO;
                    self.swiftUISaveSucceeded = NO;
                    [self pp_updateSwiftUIEditorHost];
                    if (self.view.window) {
                        [PPHUD showError:kLang(@"pet_editor_photo_error_title") subtitle:kLang(@"pet_editor_photo_upload_error")];
                    }
                    return;
                }
                savedPet.imageURL = imageURL;
                persist();
            });
        }];
    } else {
        persist();
    }
}

#pragma mark - UITextFieldDelegate

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void)pp_initForm {
    PPFormStyle *style = [PPFormStyle defaultStyle];
    UIColor *formAccentColor = PPPetsUIBrandColor();
    style.cardBackgroundColor = UIColor.clearColor;
    style.accentColor = formAccentColor;
    style.fieldBackgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark
            ? [UIColor colorWithWhite:1.0 alpha:0.06]
            : [UIColor colorWithWhite:0.0 alpha:0.035];
    }];
    style.fieldBorderColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark
            ? [formAccentColor colorWithAlphaComponent:0.18]
            : [formAccentColor colorWithAlphaComponent:0.12];
    }];
    style.primaryTextColor = AppPrimaryTextClr;
    style.secondaryTextColor = UIColor.secondaryLabelColor;
    style.titleFont = [GM boldFontWithSize:13.0] ?: [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    style.inputFont = [GM MidFontWithSize:16.0] ?: [UIFont systemFontOfSize:16.0 weight:UIFontWeightMedium];
    style.placeholderFont = [GM MidFontWithSize:15.0] ?: [UIFont systemFontOfSize:15.0 weight:UIFontWeightMedium];
    style.fieldCornerRadius = 14.0;
    style.stackSpacing = 12.0;

    self.infoFormView = [[PPFormEngineView alloc] initWithStyle:style];
    self.infoFormView.translatesAutoresizingMaskIntoConstraints = NO;
    self.infoFormView.semanticContentAttribute = PPEditorSemanticAttr();

    PPFormFieldConfig *nameField = [PPFormFieldConfig fieldWithIdentifier:@"name"
                                                                    title:(kLang(@"pet_field_name") ?: @"Pet Name")
                                                              placeholder:(kLang(@"pet_name_placeholder") ?: @"Enter pet name")
                                                                inputType:PPFormInputTypeText];
    nameField.value = self.pet.name ?: @"";
    __weak typeof(self) weakSelf = self;
    nameField.textChangeBlock = ^(PPFormFieldConfig *config, NSString *value) {
        __strong typeof(weakSelf) self = weakSelf;
        [self pp_refreshHeroHeader];
    };

    PPFormFieldConfig *breedField = [PPFormFieldConfig fieldWithIdentifier:@"breed"
                                                                     title:(kLang(@"pet_field_breed") ?: @"Breed")
                                                               placeholder:(kLang(@"pet_breed_placeholder") ?: @"Enter breed")
                                                                 inputType:PPFormInputTypePicker];
    breedField.value = (self.pet.categoryName.length > 0 ? self.pet.categoryName : self.pet.breed) ?: @"";
    breedField.pickerTapBlock = ^(PPFormFieldConfig *config, PPFormFieldRowView *row) {
        __strong typeof(weakSelf) self = weakSelf;
        [self pp_presentCategoryPicker];
    };

    PPFormFieldConfig *ageField = [PPFormFieldConfig fieldWithIdentifier:@"age"
                                                                   title:(kLang(@"pet_field_age") ?: @"Age (months)")
                                                             placeholder:(kLang(@"pet_age_months_placeholder") ?: @"Age in months")
                                                               inputType:PPFormInputTypeNumber];
    ageField.keyboardType = UIKeyboardTypeNumberPad;
    ageField.value = self.pet.ageInMonths > 0 ? [@(self.pet.ageInMonths) stringValue] : @"";
    ageField.textChangeBlock = ^(PPFormFieldConfig *config, NSString *value) {
        __strong typeof(weakSelf) self = weakSelf;
        [self pp_refreshHeroHeader];
    };

    [self.infoFormView setFields:@[nameField, breedField, ageField]];
}

- (void)pp_defaultSwitchChanged:(UISwitch *)sender {
    [self pp_refreshHeroHeader];
}

#pragma mark - Keyboard

- (void)pp_kbChange:(NSNotification *)note {
    CGRect frame       = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGFloat duration   = [note.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    CGFloat bottomGap  = self.view.bounds.size.height - frame.origin.y;

    [UIView animateWithDuration:duration animations:^{
        self.tableView.contentInset          = UIEdgeInsetsMake(6.0, 0.0, MAX(24.0, bottomGap), 0.0);
        self.tableView.scrollIndicatorInsets = self.tableView.contentInset;
    }];
}

#pragma mark - Dark Mode

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
        PPPetsApplyCanvasBackground(self, self.tableView);
        for (UITableViewCell *cell in self.tableView.visibleCells) {
            NSIndexPath *indexPath = [self.tableView indexPathForCell:cell];
            if (indexPath) {
                [self pp_applyCellChrome:cell atIndexPath:indexPath];
            }
        }
    }
}

@end
