#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Profile-only presentation. The controller owns navigation, drafts and all writes.
FOUNDATION_EXPORT UILabel *PPPortraitLabel(CGFloat size, BOOL bold, UIFontTextStyle style);
FOUNDATION_EXPORT UIStackView *PPPortraitStack(NSArray<UIView *> *items, UILayoutConstraintAxis axis, CGFloat spacing);
FOUNDATION_EXPORT UIButton *PPPortraitPrimaryButton(NSString *title);
FOUNDATION_EXPORT UIImageView *PPPortraitSymbol(NSString *name, CGFloat size, UIColor *tint);
FOUNDATION_EXPORT UIColor *PPPortraitInk(void);

/// The shared linen draws the hem. This layer adds the portrait stitching and ornaments.
@interface PPProfilePortraitArt : UIView
@end

@interface PPProfileShortcut : UIControl
- (instancetype)initWithSymbol:(NSString *)symbol tint:(UIColor *)color;
- (void)setTitle:(NSString *)title detail:(NSString *)detail;
@end

@interface PPProfilePortraitCell : UITableViewCell
- (void)showField:(NSString *)title value:(NSString *)value placeholder:(NSString *)placeholder
           picker:(BOOL)picker stacked:(BOOL)stacked;
- (void)showDestination:(NSString *)title detail:(NSString *)detail
               passport:(BOOL)passport isDefault:(BOOL)isDefault;
- (void)showAction:(NSString *)title logout:(BOOL)logout;
- (void)roundFirst:(BOOL)first last:(BOOL)last;
@end

NS_ASSUME_NONNULL_END
