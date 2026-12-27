#import "PPAvatarPhotoActionSheet.h"
#import "PPPermissionHelper.h"
#import "GM.h"
#import "Language.h"
#import "PPThemeRefresh.h"
#import <Pure_Pets-Swift.h>

@implementation PPAvatarPhotoActionSheet

+ (BOOL)canPresentFrom:(UIViewController<PPAvatarPhotoActionDelegate> *)presenter
{
    return presenter.viewIfLoaded.window && !presenter.presentedViewController &&
        !presenter.isBeingDismissed && !presenter.isMovingFromParentViewController &&
        [presenter pp_canChooseAvatarPhoto];
}

+ (void)openCameraFrom:(UIViewController<PPAvatarPhotoActionDelegate> *)presenter
{
    if (![self canPresentFrom:presenter] ||
        ![UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeCamera]) return;

    __weak UIViewController<PPAvatarPhotoActionDelegate> *weakPresenter = presenter;
    [PPPermissionHelper requestCameraPermissionFromViewController:presenter completion:^(BOOL granted) {
        UIViewController<PPAvatarPhotoActionDelegate> *owner = weakPresenter;
        if (!granted || ![self canPresentFrom:owner]) return;
        UIImagePickerController *picker = [UIImagePickerController new];
        picker.delegate = owner;
        picker.sourceType = UIImagePickerControllerSourceTypeCamera;
        [owner presentViewController:picker animated:YES completion:nil];
    }];
}

+ (void)openPhotoPickerFrom:(UIViewController<PPAvatarPhotoActionDelegate> *)presenter
{
    if (![self canPresentFrom:presenter]) return;
    if (@available(iOS 14.0, *)) {
        PHPickerConfiguration *config = [PHPickerConfiguration new];
        config.filter = [PHPickerFilter imagesFilter];
        config.selectionLimit = 1;
        PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:config];
        picker.delegate = presenter;
        [presenter presentViewController:picker animated:YES completion:nil];
    } else {
        __weak UIViewController<PPAvatarPhotoActionDelegate> *weakPresenter = presenter;
        [PPPermissionHelper requestPhotoLibraryPermissionFromViewController:presenter completion:^(BOOL granted) {
            UIViewController<PPAvatarPhotoActionDelegate> *owner = weakPresenter;
            if (!granted || ![self canPresentFrom:owner]) return;
            UIImagePickerController *picker = [UIImagePickerController new];
            picker.delegate = owner;
            picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
            [owner presentViewController:picker animated:YES completion:nil];
        }];
    }
}

+ (UIButton *)pp_avatarActionButtonWithTitle:(NSString *)title
                                       symbol:(NSString *)symbol
                                         tint:(UIColor *)tint
                                         tile:(BOOL)tile
                                      handler:(dispatch_block_t)handler
{
    UIButtonConfiguration *config = [UIButtonConfiguration plainButtonConfiguration];
    config.title = title;
    config.image = [UIImage systemImageNamed:symbol withConfiguration:
        [UIImageSymbolConfiguration configurationWithPointSize:(tile ? 27 : 17) weight:(tile ? UIImageSymbolWeightMedium : UIImageSymbolWeightSemibold)]];
    config.imagePlacement = tile ? NSDirectionalRectEdgeTop : NSDirectionalRectEdgeLeading;
    config.titleAlignment = UIButtonConfigurationTitleAlignmentCenter;
    config.imagePadding = 10;
    config.baseForegroundColor = tint;
    config.contentInsets = tile ? NSDirectionalEdgeInsetsMake(16, 10, 16, 10) : NSDirectionalEdgeInsetsMake(14, 16, 14, 16);
    config.titleLineBreakMode = NSLineBreakByWordWrapping;
    config.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey,id> *(NSDictionary<NSAttributedStringKey,id> *attributes) {
        NSMutableDictionary *result = [attributes mutableCopy];
        result[NSFontAttributeName] = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody]
            scaledFontForFont:([GM boldFontWithSize:(tile ? 17 : 16)] ?: [UIFont boldSystemFontOfSize:(tile ? 17 : 16)])];
        result[NSForegroundColorAttributeName] = tint;
        return result;
    };
    config.cornerStyle = UIButtonConfigurationCornerStyleFixed;
    config.background.backgroundColor = [tint colorWithAlphaComponent:0.08];
    config.background.cornerRadius = tile ? 18 : 16;
    config.background.strokeColor = tile ? UIColor.ppSurfaceBorder : [tint colorWithAlphaComponent:0.20];
    config.background.strokeWidth = 1.0 / UIScreen.mainScreen.scale;
    UIButton *button = [UIButton buttonWithConfiguration:config primaryAction:
        [UIAction actionWithHandler:^(__unused UIAction *action) { if (handler) handler(); }]];
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter;
    button.titleLabel.numberOfLines = 0;
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    button.configurationUpdateHandler = ^(UIButton *btn) {
        UIButtonConfiguration *updated = btn.configuration;
        updated.baseForegroundColor = tint;
        updated.background.backgroundColor = [tint colorWithAlphaComponent:(btn.highlighted ? 0.14 : 0.08)];
        btn.configuration = updated;
        btn.alpha = btn.enabled ? 1.0 : 0.42;
    };
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:(tile ? 100 : 52)].active = YES;
    return button;
}

+ (void)presentFrom:(UIViewController<PPAvatarPhotoActionDelegate> *)presenter
            subject:(PPAvatarPhotoSubject)subject
       previewImage:(UIImage *)image
    placeholderName:(NSString *)name
           hasPhoto:(BOOL)hasPhoto
{
    if (![self canPresentFrom:presenter]) return;
    [presenter.view endEditing:YES];
    BOOL isPet = subject == PPAvatarPhotoSubjectPet;
    UIViewController *sheet = [UIViewController new];
    sheet.modalPresentationStyle = UIModalPresentationPageSheet;
    sheet.view.backgroundColor = [UIColor ppSurface];
    sheet.view.semanticContentAttribute = PPProfileCurrentSemanticAttribute();
    sheet.view.accessibilityIdentifier = @"profile.photo.actions.sheet";
    sheet.view.accessibilityViewIsModal = YES;
    UIScrollView *scroll = [UIScrollView new];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.alwaysBounceVertical = NO;
    [sheet.view addSubview:scroll];

    UIStackView *content = [UIStackView new];
    content.axis = UILayoutConstraintAxisVertical;
    content.spacing = 16;
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:content];
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:sheet.view.safeAreaLayoutGuide.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:sheet.view.safeAreaLayoutGuide.bottomAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:sheet.view.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:sheet.view.trailingAnchor],
        [content.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:22],
        [content.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-20],
        [content.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:20],
        [content.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor constant:-20],
        [content.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-40]
    ]];

    UILabel *title = [UILabel new];
    title.text = kLang(isPet ? @"pet_photo_actions_title" : @"profile_photo_actions_title");
    title.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleTitle2] scaledFontForFont:([GM boldFontWithSize:24] ?: [UIFont boldSystemFontOfSize:24])];
    title.adjustsFontForContentSizeCategory = YES;
    title.textColor = UIColor.labelColor;
    title.numberOfLines = 0;
    title.textAlignment = Language.alignmentForCurrentLanguage;
    title.accessibilityTraits = UIAccessibilityTraitHeader;

    UILabel *subtitle = [UILabel new];
    subtitle.text = kLang(isPet ? @"pet_photo_actions_subtitle" : @"profile_photo_actions_subtitle");
    subtitle.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline] scaledFontForFont:([GM MidFontWithSize:15] ?: [UIFont systemFontOfSize:15])];
    subtitle.adjustsFontForContentSizeCategory = YES;
    subtitle.textColor = UIColor.secondaryLabelColor;
    subtitle.numberOfLines = 0;
    subtitle.textAlignment = Language.alignmentForCurrentLanguage;

    __weak UIViewController<PPAvatarPhotoActionDelegate> *weakPresenter = presenter;
    __weak UIViewController *weakSheet = sheet;
    BOOL accessibility = UIContentSizeCategoryIsAccessibilityCategory(presenter.traitCollection.preferredContentSizeCategory);
    BOOL stacked = accessibility || CGRectGetWidth(presenter.view.bounds) < 340.0;
    UIStackView *identity = [[UIStackView alloc] initWithArrangedSubviews:@[title, subtitle]];
    identity.axis = UILayoutConstraintAxisVertical;
    identity.spacing = 3;
    [identity setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

    UIButtonConfiguration *closeConfig = [UIButtonConfiguration plainButtonConfiguration];
    closeConfig.image = [UIImage systemImageNamed:@"xmark" withConfiguration:
        [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightSemibold]];
    closeConfig.baseForegroundColor = UIColor.ppTextSecondary;
    closeConfig.background.backgroundColor = UIColor.ppBackground;
    closeConfig.cornerStyle = UIButtonConfigurationCornerStyleFixed;
    closeConfig.background.cornerRadius = 22;
    UIButton *close = [UIButton buttonWithConfiguration:closeConfig primaryAction:
        [UIAction actionWithHandler:^(__unused UIAction *action) {
            [weakSheet dismissViewControllerAnimated:YES completion:nil];
        }]];
    close.accessibilityLabel = kLang(@"Cancel");
    close.accessibilityIdentifier = @"profile.photo.actions.close";
    [close.widthAnchor constraintEqualToConstant:44].active = YES;
    [close.heightAnchor constraintEqualToConstant:44].active = YES;

    UIStackView *header = [UIStackView new];
    header.axis = UILayoutConstraintAxisHorizontal;
    header.alignment = UIStackViewAlignmentCenter;
    header.spacing = 12;
    if (!stacked) {
        UIView *previewView = nil;
        if (image || !isPet) {
            UIImageView *preview = [[UIImageView alloc] initWithImage:image ?: [UIImage imageNamed:@"UserAvatarBerry"]];
            preview.contentMode = UIViewContentModeScaleAspectFill;
            previewView = preview;
        } else {
            PPPeekabooAvatarView *peekabooPreview = [[PPPeekabooAvatarView alloc] initWithName:name];
            previewView = peekabooPreview;
        }
        previewView.translatesAutoresizingMaskIntoConstraints = NO;
        previewView.clipsToBounds = YES;
        previewView.layer.cornerRadius = 28;
        previewView.layer.borderWidth = 1.0 / UIScreen.mainScreen.scale;
        [previewView pp_setBorderColor:UIColor.ppSurfaceBorder];
        previewView.isAccessibilityElement = NO;
        [previewView.widthAnchor constraintEqualToConstant:56].active = YES;
        [previewView.heightAnchor constraintEqualToConstant:56].active = YES;
        [header addArrangedSubview:previewView];
    }
    [header addArrangedSubview:identity];
    [header addArrangedSubview:close];
    [content addArrangedSubview:header];

    if (!isPet && [presenter respondsToSelector:@selector(pp_chooseUserAvatar)]) {
        UIButton *presets = [self pp_avatarActionButtonWithTitle:kLang(@"profile_avatar_gallery_action")
                                                         symbol:@"pawprint.fill" tint:UIColor.ppAccentText tile:NO handler:^{
            [weakSheet dismissViewControllerAnimated:!UIAccessibilityIsReduceMotionEnabled() completion:^{
                UIViewController<PPAvatarPhotoActionDelegate> *owner = weakPresenter;
                if ([self canPresentFrom:owner]) [owner pp_chooseUserAvatar];
            }];
        }];
        presets.accessibilityIdentifier = @"profile.photo.actions.presets";
        [content addArrangedSubview:presets];
    }

    UIStackView *sources = [UIStackView new];
    sources.axis = stacked ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    sources.distribution = UIStackViewDistributionFillEqually;
    sources.alignment = UIStackViewAlignmentFill;
    sources.spacing = 10;
    sources.accessibilityIdentifier = @"profile.photo.actions.sources";
    if ([UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeCamera]) {
        UIButton *camera = [self pp_avatarActionButtonWithTitle:kLang(@"Camera") symbol:@"camera" tint:UIColor.ppAccentText tile:!stacked handler:^{
            [weakSheet dismissViewControllerAnimated:YES completion:^{ [self openCameraFrom:weakPresenter]; }];
        }];
        camera.accessibilityIdentifier = @"profile.photo.actions.camera";
        [sources addArrangedSubview:camera];
    }
    UIButton *album = [self pp_avatarActionButtonWithTitle:kLang(@"Photo_Library") symbol:@"photo.on.rectangle" tint:UIColor.ppInfo tile:!stacked handler:^{
        [weakSheet dismissViewControllerAnimated:YES completion:^{ [self openPhotoPickerFrom:weakPresenter]; }];
    }];
    album.accessibilityIdentifier = @"profile.photo.actions.album";
    [sources addArrangedSubview:album];
    [content addArrangedSubview:sources];

    [content setCustomSpacing:12 afterView:sources];
    UIButton *remove = [self pp_avatarActionButtonWithTitle:kLang(isPet ? @"pet_photo_remove" : @"profile_photo_remove") symbol:@"trash" tint:UIColor.systemRedColor tile:NO handler:^{
        if (!hasPhoto) return;
        [weakSheet dismissViewControllerAnimated:YES completion:^{
            if ([self canPresentFrom:weakPresenter]) [weakPresenter pp_confirmAvatarRemoval];
        }];
    }];
    remove.accessibilityIdentifier = @"profile.photo.actions.remove";
    remove.enabled = hasPhoto;
    [content addArrangedSubview:remove];

    UISheetPresentationController *presentation = sheet.sheetPresentationController;
    if (presentation) {
        if (accessibility) {
            presentation.detents = @[[UISheetPresentationControllerDetent largeDetent]];
        } else if (@available(iOS 16.0, *)) {
            CGFloat width = MAX(280, MIN(CGRectGetWidth(presenter.view.bounds), 540) - 40);
            CGFloat measured = [content systemLayoutSizeFittingSize:CGSizeMake(width, UILayoutFittingCompressedSize.height)
                withHorizontalFittingPriority:UILayoutPriorityRequired
                verticalFittingPriority:UILayoutPriorityFittingSizeLevel].height + 52;
            CGFloat desired = MAX(316.0, measured);
            presentation.detents = @[
                [UISheetPresentationControllerDetent customDetentWithIdentifier:@"pp.profile.photo.content"
                    resolver:^CGFloat(id<UISheetPresentationControllerDetentResolutionContext> context) {
                        return MIN(desired, context.maximumDetentValue * 0.90);
                    }],
                [UISheetPresentationControllerDetent largeDetent]
            ];
            presentation.selectedDetentIdentifier = @"pp.profile.photo.content";
        } else {
            presentation.detents = @[[UISheetPresentationControllerDetent mediumDetent], [UISheetPresentationControllerDetent largeDetent]];
        }
        presentation.prefersScrollingExpandsWhenScrolledToEdge = YES;
        presentation.prefersGrabberVisible = YES;
        presentation.preferredCornerRadius = 28;
    }
    [presenter presentViewController:sheet animated:YES completion:nil];
}

@end
