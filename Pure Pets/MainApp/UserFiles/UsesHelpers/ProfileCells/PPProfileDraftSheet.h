#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// A local field editor or change list. Actions run after dismissal so ProfileVC
/// can open the next sheet (including verification) from the same presenter.
@interface PPProfileDraftSheet : UIViewController <UITextFieldDelegate>
@property (nonatomic, strong, readonly) UIStackView *body;
@property (nonatomic, weak, nullable) UIView *initialInput;
@property (nonatomic, copy, nullable) BOOL (^canConfirm)(void);
@property (nonatomic, copy, nullable) dispatch_block_t undoAction;
- (instancetype)initWithTitle:(NSString *)title primaryTitle:(NSString *)primaryTitle
                       action:(dispatch_block_t)action;
- (void)addChange:(NSString *)title before:(NSString *)before after:(NSString *)after
             edit:(dispatch_block_t)edit;
- (void)addPhotoFrom:(UIImageView *)before to:(UIImage *)after edit:(dispatch_block_t)edit;
- (void)presentFrom:(UIViewController *)presenter;
@end

NS_ASSUME_NONNULL_END
