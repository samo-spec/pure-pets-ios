//  FullscreenImageViewController.m

#import "FullscreenImageViewController.h"
#import "PPAuthScaffoldView.h"
#import "PPAlertHelper.h"
#import <UIKit/UIKit.h>

@interface FullscreenImageViewController () <UIScrollViewDelegate,UIPrintInteractionControllerDelegate>
@property (nonatomic, strong) UIView *ContainerView;
@property (nonatomic, strong) UIImageView *imageView;
@property (nonatomic, strong) UIButton *printButton;
@property (nonatomic, strong) UIButton *close;
@property (nonatomic, strong) UILabel *titleLabel;
@end

@implementation FullscreenImageViewController

- (instancetype)initWithImage:(UIImage *)image {
    self = [super init];
    if (self) {
        _image = image;
    }
    return self;
}

-(void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    self.ContainerView.hx_y = 0;
    self.ContainerView.hx_h = self.view.frame.size.height - 50;
    self.imageView.hx_y =  90;
    
    self.imageView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.imageView.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor].active = YES;
    [self.imageView.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor].active = YES;
    [self.imageView.widthAnchor constraintEqualToConstant:300].active = YES;
    [self.imageView.heightAnchor constraintEqualToConstant:300].active = YES;
    [self.view sendSubviewToBack:self.ContainerView];
    
}
- (void)viewDidLoad {
    [super viewDidLoad];
    
    self.view.backgroundColor = PPIOS26() ? [UIColor clearColor] : AppBackgroundClr;
    
    // Setup ScrollView for swipe-down dismissal
    self.ContainerView = [[UIView alloc] init];
    self.ContainerView.backgroundColor = [UIColor clearColor];
    self.ContainerView.hx_h = self.view.frame.size.height ;
    self.ContainerView.hx_w = self.view.frame.size.width - 0;
    self.ContainerView.hx_x = 0;
    self.ContainerView.hx_y = 0;
    self.ContainerView.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleTopMargin;
    self.ContainerView.layer.cornerRadius = 20;
    self.ContainerView.clipsToBounds = YES;
    [self.view addSubview:self.ContainerView];
    
    
    self.imageView = [[UIImageView alloc] init];
    self.imageView.contentMode = UIViewContentModeScaleAspectFill;
    
    
    // self.imageView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.imageView.image = self.image;
    [self.ContainerView addSubview:self.imageView];
    
    // Print button setup (as before)
    self.printButton = [self pp_ButtonWithSystemName:@"printer.filled.and.paper" action:@selector(printImage:)];
    self.printButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.printButton];

    UITapGestureRecognizer *tapRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)];
    [self.view addGestureRecognizer:tapRecognizer];
    
    self.view.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage;
    self.close = [PPAuthScaffoldView installSheetBackButtonInView:self.view target:self action:@selector(close:)];
    [NSLayoutConstraint activateConstraints:@[
        [self.printButton.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-PPScreenMargin],
        [self.printButton.centerYAnchor constraintEqualToAnchor:self.close.centerYAnchor],
        [self.printButton.widthAnchor constraintEqualToConstant:50],
        [self.printButton.heightAnchor constraintEqualToConstant:50]
    ]];
    
    _titleLabel = [[UILabel alloc] init];
    _titleLabel.backgroundColor = [UIColor colorWithHexString:@"#F4F4F4"];
    _titleLabel.text = @"تم إنشاء باركود للقفص بنجاح";
    _titleLabel.font = [GM boldFontWithSize:16];
    _titleLabel.textAlignment = NSTextAlignmentCenter;
    _titleLabel.textColor = GM.appPrimaryColor;
    [self.ContainerView addSubview:_titleLabel];
}

- (void)close:(UIButton *)sender
{
    [self dismissViewControllerAnimated:YES completion:nil];
}


#pragma mark - Other Methods (Tap, Print, etc.)
- (void)handleTap:(UITapGestureRecognizer *)recognizer {
    [self dismissViewControllerAnimated:YES completion:nil];
}


- (void)printImage:(UIButton *)sender {
    UIPrintInteractionController *pic = [UIPrintInteractionController sharedPrintController];
    if (pic && [UIPrintInteractionController canPrintData:UIImagePNGRepresentation(self.image)]) {
        pic.delegate = self;

        UIPrintInfo *printInfo = [UIPrintInfo printInfo];
        printInfo.outputType = UIPrintInfoOutputGeneral;
        printInfo.jobName = [NSString stringWithFormat:@"Image Print"];
        pic.printInfo = printInfo;
        pic.showsPageRange = NO;

        pic.printingItem = self.image;

        [pic presentAnimated:YES completionHandler:^(UIPrintInteractionController *printInteractionController, BOOL completed, NSError *error) {
            if (!completed && error) {
                NSLog(@"Printing failed: %@", error);
                [PPAlertHelper showErrorIn:self
                                     title:kLang(@"Error") ?: @"Print Error"
                                  subtitle:[NSString stringWithFormat:@"Failed to print: %@", error.localizedDescription]];
            }
        }];
    } else {
        NSLog(@"Printing is not available.");
        [PPAlertHelper showErrorIn:self
                             title:kLang(@"Error") ?: @"Print Error"
                          subtitle:@"Printing is not available on this device."];
    }
}

@end
