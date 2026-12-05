#import <UIKit/UIKit.h>
// AION: distinct deferred-purchase identity, with separate text and solid-fill roles.
static inline UIColor *PPSavedCartAccent(void) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *trait) {
        return trait.userInterfaceStyle == UIUserInterfaceStyleDark
            ? [UIColor colorWithRed:0.48 green:0.83 blue:0.78 alpha:1]
            : [UIColor colorWithRed:0.10 green:0.39 blue:0.36 alpha:1];
    }];
}
static inline UIColor *PPSavedCartActionFill(void) {
    return [UIColor colorWithRed:0.10 green:0.39 blue:0.36 alpha:1];
}
