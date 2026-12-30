//
//  PPAuthScaffoldView.h
//  Pure Pets
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface PPAuthScaffoldView : UIView

@property (nonatomic, strong, readonly) UIView *topAccentView;
@property (nonatomic, strong, readonly) UIView *bottomAccentView;

+ (UIColor *)identityCanvasColor;

// Full-screen sign-in only. Other callers retain the existing scaffold styles.
+ (void)configureOnboardingNavigation:(UIViewController *)controller step:(NSInteger)step;
+ (UIView *)onboardingProgressForStep:(NSInteger)step;
+ (UIColor *)onboardingTint;
+ (UIImageView *)onboardingArtwork:(NSString *)asset;
+ (UILabel *)onboardingLabel:(NSString *)text size:(CGFloat)size bold:(BOOL)bold;
+ (void)styleOnboardingAction:(UIButton *)button title:(NSString *)title enabled:(BOOL)enabled loading:(BOOL)loading;
+ (void)styleOnboardingLink:(UIButton *)button;
+ (NSString *)displayPhone:(NSString *)phone;
+ (UIFont *)titleFontWithSize:(CGFloat)size textStyle:(UIFontTextStyle)textStyle;
+ (void)applyNavigationTitleTypographyToBar:(UINavigationBar *)navigationBar;
+ (NSArray<NSString *> *)defaultStepTitles;
+ (UIStackView *)headerStackWithTitle:(NSString *)title
                              subtitle:(NSString *)subtitle
                               eyebrow:(nullable NSString *)eyebrow;
+ (void)applyPremiumCardStyleToView:(UIView *)view;
+ (void)applyPrimaryButtonStyleToButton:(UIButton *)button enabled:(BOOL)enabled loading:(BOOL)loading;
+ (void)applySecondaryButtonStyleToButton:(UIButton *)button;
+ (void)applyNavigationButtonStyleToButton:(UIButton *)button;
+ (UIButton *)navigationBackButton NS_SWIFT_NAME(navigationBackButton());
+ (UIBarButtonItem *)sheetBackItemWithTarget:(id)target action:(SEL)action NS_SWIFT_NAME(sheetBackItem(target:action:));
+ (UIButton *)installSheetBackButtonInView:(UIView *)view target:(id)target action:(SEL)action;
+ (UIBarButtonItem *)standaloneNavigationItemWithButton:(UIButton *)button;
+ (void)applyInputStyleToView:(UIView *)view;
+ (void)applyFocusStyleToInputView:(UIView *)view focused:(BOOL)focused;
+ (void)applyValidationStyleToInputView:(UIView *)view focused:(BOOL)focused isError:(BOOL)isError;
+ (void)addPressMotionToControl:(UIControl *)control;
+ (void)animateEntranceForViews:(NSArray<UIView *> *)views
                    inContainer:(UIView *)container;

@end

NS_ASSUME_NONNULL_END
