// In PPSelectOptionViewController.h
#import <UIKit/UIKit.h>
#import "PPS.h"




@class XLFormViewController, XLFormRowDescriptor;
//NS_ASSUME_NONNULL_BEGIN
//NS_ASSUME_NONNULL_END
// Simple selection callback
NS_ASSUME_NONNULL_BEGIN
typedef void(^PPSelectOptionBlock)(id _Nullable selectedObject);
typedef NSString * _Nonnull (^PPSelectOptionTitleProvider)(id option);

// Presentation style
typedef NS_ENUM(NSInteger, PPSelectOptionPresentationStyle) {
    PPSelectOptionPresentationSheet = 0,
    PPSelectOptionPresentationPush  = 1,
    PPSelectOptionPresentationMain = 2
};



@interface PPSelectOptionViewController : UITableViewController <UISearchBarDelegate>

/// ✅ You MUST set these when presenting from an XLForm controller
@property (nonatomic,
           weak) UIViewController *parentForm;   // used by updateRowValue:
@property (nonatomic, weak) XLFormRowDescriptor *rowDescriptor; // the row to update
@property (nonatomic, assign) BOOL  imageLoaded;
/// Data
@property (nonatomic, copy)   NSArray *allOptions;
@property (nonatomic, copy)   NSArray *filteredOptions;
@property (nonatomic, strong) id selectedOption;

/// UI/behavior
@property (nonatomic, assign) BOOL showSearchBar; // default YES
@property (nonatomic, assign) PPSelectOptionPresentationStyle presentationStyle; // default .Sheet
@property (nonatomic, strong) UIView *searchContainer;
@property (nonatomic, strong, nullable) UIColor *optionCellBackgroundColor;
@property (nonatomic, assign) BOOL isGenderSelector; // for smaller icon size
@property (nonatomic, assign) BOOL usesCompactOptionIcons;
@property (nonatomic, assign) BOOL usesCompactPremiumHero;
@property (nonatomic, assign) BOOL useUsersOption;
@property (nonatomic, assign) CGFloat preferredMainDetentHeight;
@property (nonatomic, assign) CGFloat preferredPremiumDetentFraction;
@property (nonatomic, copy, nullable) NSString *premiumHeroEyebrow;
@property (nonatomic, copy, nullable) NSString *premiumHeroTitle;
@property (nonatomic, copy, nullable) NSString *premiumHeroSubtitle;
@property (nonatomic, copy, nullable) NSString *premiumHeroSymbolName;
@property (nonatomic, copy, nullable) NSString *premiumHeroBadgeText;
@property (nonatomic, strong, nullable) UIColor *premiumHeroAccentColor;
@property (nonatomic, copy, nullable) PPSelectOptionTitleProvider optionTitleProvider;

/// Callback when a row is picked (returns your original model)
@property (nonatomic, copy) PPSelectOptionBlock onSelectOption;
/// Optional callback invoked once when the picker sheet is dismissed (via swipe, close button, or selection).
@property (nonatomic, copy, nullable) dispatch_block_t onDismiss;

/// Designated initializer
- (instancetype)initWithOptions:(NSArray *)options
                          title:(NSString *)title
                            row:(XLFormRowDescriptor *_Nullable)row
               presentationStyle:(PPSelectOptionPresentationStyle)style
                     completion:(PPSelectOptionBlock _Nullable)completion;

/// ✅ Convenience initializer you’re calling
- (instancetype)initWithCompletion:(PPSelectOptionBlock _Nullable)completion;
- (instancetype)initWithOptions:(NSArray *)options
                          title:(NSString *)title
                          row:(XLFormRowDescriptor *_Nullable)row
               presentationStyle:(PPSelectOptionPresentationStyle)style
                  showSearchBar:(BOOL)showSearchBar
                     completion:(PPSelectOptionBlock)completion;
- (void)configurePremiumHeroWithEyebrow:(nullable NSString *)eyebrow
                                  title:(nullable NSString *)title
                               subtitle:(nullable NSString *)subtitle
                             symbolName:(nullable NSString *)symbolName
                              badgeText:(nullable NSString *)badgeText;
@end
NS_ASSUME_NONNULL_END
