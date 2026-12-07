//
//  PPAuthStepIndicatorView.m
//  Pure Pets
//

#import "PPAuthStepIndicatorView.h"
#import "Language.h"

static NSString * const PPAuthStepDotMotionKey = @"pp_auth_step_dot_breath";
static NSString * const PPAuthStepHaloScaleKey = @"pp_auth_step_halo_scale";
static NSString * const PPAuthStepHaloOpacityKey = @"pp_auth_step_halo_opacity";

@interface PPAuthStepIndicatorView ()
@property (nonatomic, copy) NSArray<NSString *> *stepTitles;
@property (nonatomic, strong) NSMutableArray<UIView *> *haloViews;
@property (nonatomic, strong) NSMutableArray<UIView *> *dotViews;
@property (nonatomic, strong) NSMutableArray<UIImageView *> *iconViews;
@property (nonatomic, strong) NSMutableArray<UILabel *> *labelViews;
@property (nonatomic, strong) NSMutableArray<UIView *> *connectorViews;
@property (nonatomic, assign) NSInteger currentStepIndex;
@property (nonatomic, assign) NSInteger completedStepIndex;
@end

@implementation PPAuthStepIndicatorView

- (NSArray<UIColor *> *)pp_appStepAnimationPalette
{
    UIColor *primaryColor = AppPrimaryClr ?: [GM appPrimaryColor];
    UIColor *pageColor = AppBackgroundClr;
    UIColor *lighterColor = AppPrimaryClrShiner ?: [GM AppPrimaryColorShainer];

    primaryColor = primaryColor ?: lighterColor ?: pageColor;
    lighterColor = lighterColor ?: primaryColor ?: pageColor;
    pageColor = pageColor ?: lighterColor ?: primaryColor;

    return @[primaryColor, pageColor, lighterColor];
}

- (UIColor *)pp_primaryColorForStepIndex:(NSInteger)stepIndex
{
    NSArray<UIColor *> *colors = [self pp_appStepAnimationPalette];
    UIColor *primaryColor = colors.firstObject;
    UIColor *lighterColor = colors.count > 2 ? colors[2] : primaryColor;
    return (stepIndex % 2 == 0) ? primaryColor : lighterColor;
}

- (UIColor *)pp_companionColorForStepIndex:(NSInteger)stepIndex
{
    NSArray<UIColor *> *colors = [self pp_appStepAnimationPalette];
    UIColor *primaryColor = colors.firstObject;
    UIColor *lighterColor = colors.count > 2 ? colors[2] : primaryColor;
    return (stepIndex % 2 == 0) ? lighterColor : primaryColor;
}

- (instancetype)initWithStepTitles:(NSArray<NSString *> *)stepTitles {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        _stepTitles = [stepTitles copy] ?: @[];
        _currentStepIndex = 0;
        _completedStepIndex = -1;
        _haloViews = [NSMutableArray array];
        _dotViews = [NSMutableArray array];
        _iconViews = [NSMutableArray array];
        _labelViews = [NSMutableArray array];
        _connectorViews = [NSMutableArray array];
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.backgroundColor = UIColor.clearColor;
        self.clipsToBounds = NO;
        [self setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
        [self setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(pp_applicationDidBecomeActive)
                                                     name:UIApplicationDidBecomeActiveNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(pp_reduceMotionStatusDidChange)
                                                     name:UIAccessibilityReduceMotionStatusDidChangeNotification
                                                   object:nil];
        [self pp_rebuildViews];
        [self updateCurrentStepIndex:0 completedStepIndex:-1 animated:NO];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (CGSize)intrinsicContentSize {
    return CGSizeMake(UIViewNoIntrinsicMetric, 38.0);
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) {
        [self pp_stopCurrentStepMotion];
        return;
    }
    [self setNeedsLayout];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self restartCurrentStepMotionIfNeeded];
    });
}

- (void)restartCurrentStepMotionIfNeeded {
    if (!self.window || UIAccessibilityIsReduceMotionEnabled()) {
        return;
    }
    [self setNeedsLayout];
    [self layoutIfNeeded];
}

- (void)stopCurrentStepMotion {
    [self pp_stopCurrentStepMotion];
}

- (void)pp_applicationDidBecomeActive {
    [self restartCurrentStepMotionIfNeeded];
}

- (void)pp_reduceMotionStatusDidChange {
    if (UIAccessibilityIsReduceMotionEnabled()) {
        [self pp_stopCurrentStepMotion];
        return;
    }
    [self restartCurrentStepMotionIfNeeded];
}

- (void)pp_rebuildViews {
    for (UIView *view in self.haloViews) [view removeFromSuperview];
    for (UIView *view in self.dotViews) [view removeFromSuperview];
    for (UIImageView *view in self.iconViews) [view removeFromSuperview];
    for (UILabel *view in self.labelViews) [view removeFromSuperview];
    for (UIView *view in self.connectorViews) [view removeFromSuperview];
    [self.haloViews removeAllObjects];
    [self.dotViews removeAllObjects];
    [self.iconViews removeAllObjects];
    [self.labelViews removeAllObjects];
    [self.connectorViews removeAllObjects];

    for (NSString *title in self.stepTitles) {
        UIView *halo = [[UIView alloc] initWithFrame:CGRectZero];
        halo.hidden = YES;
        halo.layer.masksToBounds = NO;
        [self addSubview:halo];
        [self.haloViews addObject:halo];

        UIView *dot = [[UIView alloc] initWithFrame:CGRectZero];
        dot.layer.masksToBounds = YES;
        dot.layer.borderWidth = 1.0;
        [self addSubview:dot];
        [self.dotViews addObject:dot];

        UIImageView *icon = [[UIImageView alloc] initWithFrame:CGRectZero];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        if (@available(iOS 13.0, *)) {
            icon.preferredSymbolConfiguration =
            [UIImageSymbolConfiguration configurationWithPointSize:12.0
                                                            weight:UIImageSymbolWeightBold
                                                             scale:UIImageSymbolScaleMedium];
        }
        [dot addSubview:icon];
        [self.iconViews addObject:icon];

        UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
        label.text = title ?: @"";
        label.font = [GM MidFontWithSize:11.0] ?: [UIFont systemFontOfSize:11.0 weight:UIFontWeightMedium];
        label.textAlignment = NSTextAlignmentCenter;
        label.numberOfLines = 2;
        label.adjustsFontSizeToFitWidth = YES;
        label.minimumScaleFactor = 0.72;
        label.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:label];
        [self.labelViews addObject:label];
    }

    for (NSInteger index = 0; index < MAX(0, (NSInteger)self.stepTitles.count - 1); index++) {
        UIView *connector = [[UIView alloc] initWithFrame:CGRectZero];
        connector.layer.cornerRadius = 1.0;
        connector.layer.masksToBounds = YES;
        [self insertSubview:connector atIndex:0];
        [self.connectorViews addObject:connector];
    }
}

- (void)updateCurrentStepIndex:(NSInteger)currentStepIndex
            completedStepIndex:(NSInteger)completedStepIndex
                       animated:(BOOL)animated {
    NSInteger maxIndex = MAX(0, (NSInteger)self.stepTitles.count - 1);
    self.currentStepIndex = MAX(0, MIN(currentStepIndex, maxIndex));
    self.completedStepIndex = completedStepIndex;
    [self pp_stopCurrentStepMotion];

    if (!animated || UIAccessibilityIsReduceMotionEnabled()) {
        [self setNeedsLayout];
        return;
    }

    [UIView animateWithDuration:0.38
                          delay:0.0
         usingSpringWithDamping:0.88
          initialSpringVelocity:0.16
                        options:UIViewAnimationOptionCurveEaseInOut | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        [self setNeedsLayout];
        [self layoutIfNeeded];
    } completion:nil];
}

- (NSInteger)pp_visualIndexForLogicalIndex:(NSInteger)logicalIndex {
    if ([Language isRTL]) {
        return MAX(0, (NSInteger)self.stepTitles.count - 1 - logicalIndex);
    }
    return logicalIndex;
}

- (CGFloat)pp_centerXForVisualIndex:(NSInteger)visualIndex {
    NSInteger count = self.stepTitles.count;
    CGFloat maxDotSize = 32.0;
    CGFloat sideInset = 12.0;
    CGFloat minCenter = sideInset + (maxDotSize * 0.5);
    CGFloat maxCenter = MAX(minCenter, CGRectGetWidth(self.bounds) - sideInset - (maxDotSize * 0.5));
    if (count <= 1) return (minCenter + maxCenter) * 0.5;
    CGFloat progress = (CGFloat)visualIndex / (CGFloat)(count - 1);
    return minCenter + ((maxCenter - minCenter) * progress);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    NSInteger count = self.stepTitles.count;
    if (count <= 0) return;
    CGFloat total = CGRectGetWidth(self.bounds);
    CGFloat marker = 22.0;
    CGFloat gap = 7.0;
    CGFloat cluster = count * marker + (count - 1) * gap;
    BOOL rtl = [Language isRTL];
    UIColor *brand = AppPrimaryClr ?: UIColor.labelColor;
    for (NSInteger index = 0; index < count; index++) {
        NSInteger visualIndex = [self pp_visualIndexForLogicalIndex:index];
        BOOL completed = index <= self.completedStepIndex;
        BOOL current = index == self.currentStepIndex;
        UIView *segment = self.dotViews[index];
        UIView *halo = self.haloViews[index];
        UILabel *label = self.labelViews[index];
        UIImageView *icon = self.iconViews[index];
        [self pp_removeMotionFromDot:segment halo:halo];
        halo.hidden = YES;
        CGFloat start = rtl ? 0 : total - cluster;
        segment.frame = CGRectMake(start + visualIndex * (marker + gap), (CGRectGetHeight(self.bounds)-marker)/2, marker, marker);
        segment.layer.cornerRadius = marker/2;
        segment.layer.borderWidth = current ? 1.5 : 0.0;
        segment.layer.borderColor = brand.CGColor;
        segment.backgroundColor = completed ? brand : (current ? [brand colorWithAlphaComponent:0.10] : UIColor.tertiarySystemFillColor);
        icon.hidden = !completed && !current;
        icon.image = [UIImage systemImageNamed:completed ? @"checkmark" : @"circle.fill"];
        icon.tintColor = completed ? UIColor.whiteColor : brand;
        icon.frame = CGRectInset(segment.bounds, 5.0, 5.0);
        segment.isAccessibilityElement = NO;
        label.hidden = !current;
        label.frame = CGRectMake(rtl ? cluster + 12.0 : 0, 0, MAX(0, total-cluster-12.0), CGRectGetHeight(self.bounds));
        label.font = [GM boldFontWithSize:15.0] ?: [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
        label.textAlignment = rtl ? NSTextAlignmentRight : NSTextAlignmentLeft;
        label.text = self.stepTitles[index];
        label.textColor = UIColor.labelColor;
        label.isAccessibilityElement = current;
        label.accessibilityTraits = UIAccessibilityTraitStaticText | UIAccessibilityTraitSelected;
        label.accessibilityLabel = [NSString stringWithFormat:@"%@ · %ld / %ld", self.stepTitles[index], (long)(index+1), (long)count];
    }
    for (UIView *connector in self.connectorViews) connector.hidden = YES;
}

- (void)pp_stopCurrentStepMotion {
    NSInteger count = MIN(self.dotViews.count, self.haloViews.count);
    for (NSInteger index = 0; index < count; index++) {
        [self pp_removeMotionFromDot:self.dotViews[index]
                                halo:self.haloViews[index]];
    }
}

- (void)pp_removeMotionFromDot:(UIView *)dot halo:(UIView *)halo {
    [dot.layer removeAnimationForKey:PPAuthStepDotMotionKey];
    [halo.layer removeAnimationForKey:PPAuthStepHaloScaleKey];
    [halo.layer removeAnimationForKey:PPAuthStepHaloOpacityKey];
}

- (void)pp_applyScalePulseToLayer:(CALayer *)layer key:(NSString *)key from:(CGFloat)fromScale to:(CGFloat)toScale duration:(CFTimeInterval)duration delay:(CFTimeInterval)delay {
    if (!layer || [layer animationForKey:key]) return;
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
    animation.fromValue = @(fromScale);
    animation.toValue = @(toScale);
    animation.duration = duration;
    animation.autoreverses = YES;
    animation.repeatCount = HUGE_VALF;
    animation.beginTime = CACurrentMediaTime() + delay;
    animation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [layer addAnimation:animation forKey:key];
}

- (void)pp_applyOpacityPulseToLayer:(CALayer *)layer key:(NSString *)key from:(CGFloat)fromValue to:(CGFloat)toValue duration:(CFTimeInterval)duration delay:(CFTimeInterval)delay {
    if (!layer || [layer animationForKey:key]) return;
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"opacity"];
    animation.fromValue = @(fromValue);
    animation.toValue = @(toValue);
    animation.duration = duration;
    animation.autoreverses = YES;
    animation.repeatCount = HUGE_VALF;
    animation.beginTime = CACurrentMediaTime() + delay;
    animation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [layer addAnimation:animation forKey:key];
}

- (void)pp_applyCurrentMotionToDot:(UIView *)dot
                              halo:(UIView *)halo
{
    [self pp_applyScalePulseToLayer:dot.layer
                                key:PPAuthStepDotMotionKey
                          from:1.0
                            to:1.018
                      duration:2.8
                         delay:0.0];
    [self pp_applyScalePulseToLayer:halo.layer
                                key:PPAuthStepHaloScaleKey
                          from:1.0
                            to:1.06
                      duration:2.8
                         delay:0.04];
    [self pp_applyOpacityPulseToLayer:halo.layer
                                  key:PPAuthStepHaloOpacityKey
                                 from:0.52
                                   to:0.70
                             duration:2.8
                                delay:0.04];
}

@end
