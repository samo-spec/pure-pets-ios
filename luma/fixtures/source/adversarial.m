#import <UIKit/UIKit.h>

@implementation LegacyCard

- (void)configureButton:(UIButton *)button parent:(UIView *)parent {
    [button setImage:[UIImage imageNamed:@"camera"] forState:UIControlStateNormal];
    [button addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:NSSelectorFromString(@"legacyTap:")]];
    [button.rightAnchor constraintEqualToAnchor:parent.rightAnchor].active = YES;
    [self performSelector:NSSelectorFromString(@"legacyTap:")];
    NSData *data = [NSData dataWithContentsOfURL:[NSURL URLWithString:@"https://example.invalid"]];
    (void)data;
}

@end
