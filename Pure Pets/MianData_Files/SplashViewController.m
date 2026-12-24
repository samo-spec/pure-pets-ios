//
//  SplashViewController.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 01/10/2025.
//

#import "SplashViewController.h"
#import <QuartzCore/QuartzCore.h>
#import "SceneDelegate.h"

@import FirebaseFirestore;

typedef NS_ENUM(NSInteger, PPSplashLoadingPhase) {
    PPSplashLoadingPhaseBootstrapping = 0,
    PPSplashLoadingPhasePreparingContent,
    PPSplashLoadingPhaseReady
};

#pragma mark - Launch illustration

static UIColor *PPGreetingColor(NSUInteger rgb) {
    return [UIColor colorWithRed:((rgb >> 16) & 255) / 255.0
                           green:((rgb >> 8) & 255) / 255.0
                            blue:(rgb & 255) / 255.0 alpha:1];
}

static void PPGreetingGradient(CGContextRef ctx, CGRect rect, UIColor *top, UIColor *bottom) {
    NSArray *colors = @[(__bridge id)top.CGColor, (__bridge id)bottom.CGColor];
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, NULL);
    CGContextDrawLinearGradient(ctx, gradient, CGPointMake(0, CGRectGetMinY(rect)),
                                CGPointMake(0, CGRectGetMaxY(rect)), kCGGradientDrawsAfterEndLocation);
    CGGradientRelease(gradient);
    CGColorSpaceRelease(space);
}

static void PPGreetingHill(CGContextRef ctx, CGPoint start, CGPoint bend, CGPoint middle,
                           CGPoint secondBend, CGPoint end, UIColor *color) {
    CGContextBeginPath(ctx);
    CGContextMoveToPoint(ctx, start.x, start.y);
    CGContextAddQuadCurveToPoint(ctx, bend.x, bend.y, middle.x, middle.y);
    CGContextAddQuadCurveToPoint(ctx, secondBend.x, secondBend.y, end.x, end.y);
    CGContextAddLineToPoint(ctx, end.x, 1200);
    CGContextAddLineToPoint(ctx, start.x, 1200);
    CGContextClosePath(ctx);
    CGContextSetFillColorWithColor(ctx, color.CGColor);
    CGContextFillPath(ctx);
}

@interface PPSplashLandscape : UIView
@property (nonatomic) CGFloat sunY;
@property (nonatomic) CGFloat groundY;
@property (nonatomic) CGFloat sunRadius;
@end

@implementation PPSplashLandscape
- (void)drawRect:(CGRect)rect {
    BOOL night = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    CGFloat radius = self.sunRadius, center = w * 0.5, y = self.sunY, floor = self.groundY;
    UIColor *paper = PPGreetingColor(night ? 0x1a1726 : 0xfffaf1);
    [paper setFill];
    UIRectFill(self.bounds);
    if (floor <= 0 || w <= 0) return;
    CGContextSaveGState(ctx);
    CGContextClipToRect(ctx, CGRectMake(0, 0, w, floor + 1));
    PPGreetingGradient(ctx, CGRectMake(0, 0, w, floor),
                       PPGreetingColor(night ? 0x191729 : 0xfffcf6), PPGreetingColor(night ? 0x734250 : 0xffdfb0));
    for (NSInteger i = 2; i > 0; i--) {
        CGFloat r = radius * (1 + i * .23);
        CGContextSetFillColorWithColor(ctx, [UIColor.whiteColor colorWithAlphaComponent:night ? .035 : .14].CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(center-r, y-r, r*2, r*2));
    }
    CGRect sun = CGRectMake(center-radius, y-radius, radius*2, radius*2);
    CGContextSaveGState(ctx);
    CGContextAddEllipseInRect(ctx,sun);
    CGContextClip(ctx);
    PPGreetingGradient(ctx,sun,PPGreetingColor(night ? 0xffdad4 : 0xfff9e6),PPGreetingColor(night ? 0xfbd39b : 0xffe3a0));
    CGContextRestoreGState(ctx);
    if (night) {
        const CGPoint stars[] = {{.09,.30},{.20,.74},{.86,.44},{.94,.63},{.68,.21}};
        [PPGreetingColor(0xffdfad) setFill];
        for (NSUInteger i = 0; i < sizeof(stars)/sizeof(stars[0]); i++)
            CGContextFillEllipseInRect(ctx, CGRectMake(w*stars[i].x, y*stars[i].y, 2.6, 2.6));
    }
    CGContextTranslateCTM(ctx,0,floor);
    CGContextScaleCTM(ctx,w/390.,MIN((CGFloat)1.3, MAX((CGFloat).25,(floor-y)/272.)));
    PPGreetingHill(ctx,CGPointMake(0,-140),CGPointMake(56,-184),CGPointMake(212,-104),
                   CGPointMake(330,-171),CGPointMake(390,-190),PPGreetingColor(night ? 0x514064 : 0xf7cf95));
    PPGreetingHill(ctx,CGPointMake(0,-117),CGPointMake(95,-98),CGPointMake(166,-43),
                   CGPointMake(278,-103),CGPointMake(390,-125),PPGreetingColor(night ? 0x382e50 : 0xefad68));
    PPGreetingHill(ctx,CGPointMake(0,-29),CGPointMake(106,-10),CGPointMake(196,-14),
                   CGPointMake(290,-14),CGPointMake(390,-32),paper);
    CGContextSetFillColorWithColor(ctx, [PPGreetingColor(0x784538) colorWithAlphaComponent:.12].CGColor);
    CGContextFillEllipseInRect(ctx,CGRectMake(35,-13,320,13));
    CGContextRestoreGState(ctx);
    (void)h;
}
@end

@interface PPSplashGreeting : UIView
- (void)showPhase:(PPSplashLoadingPhase)phase fallback:(BOOL)fallback;
@end

@implementation PPSplashGreeting {
    UIScrollView *_canvas;
    PPSplashLandscape *_land;
    UIImageView *_logo, *_pets, *_heart, *_cloudWest, *_cloudEast;
    UILabel *_brand, *_promise, *_title, *_detail, *_footer;
    PPSplashLoadingPhase _phase;
    BOOL _fallback;
    BOOL _didGreet;
}

- (UILabel *)label {
    UILabel *label = [UILabel new];
    label.numberOfLines = 0;
    label.textAlignment = NSTextAlignmentCenter;
    [_canvas addSubview:label];
    return label;
}

- (UIImageView *)image:(UIImage *)image {
    UIImageView *view = [[UIImageView alloc] initWithImage:image];
    view.contentMode = UIViewContentModeScaleAspectFit;
    view.isAccessibilityElement = NO;
    [_canvas addSubview:view];
    return view;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.accessibilityViewIsModal = YES;
    _canvas = [[UIScrollView alloc] initWithFrame:self.bounds];
    _canvas.autoresizingMask = self.autoresizingMask;
    _canvas.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self addSubview:_canvas];
    _land = [PPSplashLandscape new];
    _land.contentMode = UIViewContentModeRedraw;
    [_canvas addSubview:_land];
    UIImage *cloud = [UIImage systemImageNamed:@"cloud.fill"];
    _cloudWest = [self image:cloud];
    _cloudEast = [self image:cloud];
    _logo = [self image:[UIImage imageNamed:@"logo-new"]];
    _pets = [self image:[UIImage imageNamed:@"PPAuthPaperWelcome"]];
    _heart = [self image:[UIImage systemImageNamed:@"heart.fill"]];
    _brand = [self label]; _brand.text = kLang(@"AppName");
    _promise = [self label]; _promise.text = kLang(@"splash_product_promise");
    _title = [self label];
    _detail = [self label];
    _footer = [self label];
    NSInteger year = [[NSCalendar currentCalendar] component:NSCalendarUnitYear fromDate:NSDate.date];
    _footer.text = [NSString localizedStringWithFormat:kLang(@"splash_footer_format"),(long)year];
    [self updateAppearance];
    [self showPhase:PPSplashLoadingPhaseBootstrapping fallback:NO];
    return self;
}

- (void)updateAppearance {
    BOOL night = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    self.backgroundColor = PPGreetingColor(night ? 0x1a1726 : 0xfffaf1);
    _brand.textColor = _title.textColor = PPGreetingColor(night ? 0xfff6fa : 0x302125);
    _detail.textColor = _promise.textColor = _footer.textColor = PPGreetingColor(night ? 0xd7c0c9 : 0x705b56);
    _heart.tintColor = PPGreetingColor(night ? 0xff7096 : 0xcb2654);
    _cloudWest.tintColor = _cloudEast.tintColor = [UIColor.whiteColor colorWithAlphaComponent:night ? .12 : .82];
    NSArray *labels = @[_brand,_promise,_title,_detail,_footer];
    NSArray *styles = @[UIFontTextStyleTitle1,UIFontTextStyleSubheadline,UIFontTextStyleTitle2,UIFontTextStyleSubheadline,UIFontTextStyleCaption2];
    NSArray *fonts = @[[GM boldFontWithSize:32],[GM MidFontWithSize:17],[GM boldFontWithSize:25],[GM MidFontWithSize:17],[GM MidFontWithSize:12]];
    for (NSUInteger i=0; i<labels.count; i++) {
        UILabel *label = labels[i];
        label.font = [[UIFontMetrics metricsForTextStyle:styles[i]] scaledFontForFont:fonts[i] compatibleWithTraitCollection:self.traitCollection];
    }
    [_land setNeedsDisplay];
    [self setNeedsLayout];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if (_footer) [self updateAppearance];
}

- (void)showPhase:(PPSplashLoadingPhase)phase fallback:(BOOL)fallback {
    _phase = phase; _fallback = fallback;
    BOOL terminal = phase == PPSplashLoadingPhaseReady;
    NSString *titleKey = terminal ? (fallback ? @"splash_continue_title" : @"splash_ready_title") : @"splash_loading_title";
    NSString *detailKey = terminal ? (fallback ? @"splash_loading_fallback" : @"splash_opening_home") :
        (phase == PPSplashLoadingPhaseBootstrapping ? @"splash_loading_boot" : @"splash_loading_categories");
    _title.text = kLang(titleKey); _detail.text = kLang(detailKey);
    _title.accessibilityLabel = [NSString localizedStringWithFormat:kLang(@"splash_loading_accessibility_format"),_title.text,_detail.text];
    _detail.isAccessibilityElement = NO;
    _heart.hidden = fallback;
    [self setNeedsLayout];
    [self updateMotion];
}

- (CGFloat)heightFor:(UILabel *)label width:(CGFloat)width {
    return ceil([label sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    if (w < 1 || h < 1) return;
    UIEdgeInsets safe = self.safeAreaInsets;
    CGFloat top = safe.top + 12, left = MAX(safe.left, safe.right) + 20;
    CGFloat tw = MIN(580,MAX(1,w-2*left)), x=(w-tw)/2;
    CGFloat brandH=[self heightFor:_brand width:tw], promiseH=[self heightFor:_promise width:tw];
    CGFloat titleH=[self heightFor:_title width:tw], detailH=[self heightFor:_detail width:tw], footH=[self heightFor:_footer width:tw];
    CGFloat bottom=h-safe.bottom-12;
    CGFloat statusH=titleH+4+detailH, logoY=h*.5-110;
    BOOL compact = logoY-78 < top+brandH+promiseH+16 || bottom-logoY < statusH+footH+170;
    CGFloat petWidth = MIN(440,MIN(w*.88,MAX(120,(bottom-logoY-statusH-footH-95)*1.55)));
    CGFloat petHeight=petWidth*492./1024.;
    CGFloat brandY = MAX(top,logoY-178);
    if (compact) {
        brandY=top;
        petWidth=MIN(petWidth,240); petHeight=petWidth*492./1024.;
        logoY=brandY+brandH+promiseH+78;
    } else {
        brandY=MIN(brandY,logoY-86-promiseH-brandH-4);
    }
    CGFloat sunR=compact ? 55 : 78;
    CGFloat ground=logoY+sunR+(compact ? 14 : 30)+petHeight;
    CGFloat titleY=compact ? ground+10 : MAX(ground+16,(ground+bottom-footH-statusH)/2);
    CGFloat footY=MAX(bottom-footH,titleY+statusH+16);
    CGFloat canvasH=MAX(h,footY+footH+safe.bottom+12);
    _canvas.contentSize=CGSizeMake(w,canvasH);
    _canvas.scrollEnabled=canvasH>h+1;
    _land.frame=CGRectMake(0,0,w,canvasH);
    if (_land.sunY!=logoY || _land.groundY!=ground || _land.sunRadius!=sunR) {
        _land.sunY=logoY; _land.groundY=ground; _land.sunRadius=sunR; [_land setNeedsDisplay];
    }
    _cloudWest.frame=CGRectMake(-18,logoY-38,MIN(136,w*.32),54);
    _cloudEast.frame=CGRectMake(w-MIN(110,w*.27)+14,logoY+8,MIN(110,w*.27),45);
    _logo.frame=CGRectMake((w-92)/2,logoY-46,92,92);
    _pets.frame=CGRectMake((w-petWidth)/2,ground-petHeight,petWidth,petHeight);
    _heart.bounds=CGRectMake(0,0,22,21);
    _heart.center=CGPointMake(CGRectGetMinX(_pets.frame)+petWidth*.43,ground-petHeight*.77-18);
    _brand.frame=CGRectMake(x,brandY,tw,brandH);
    _promise.frame=CGRectMake(x,CGRectGetMaxY(_brand.frame)+4,tw,promiseH);
    _title.frame=CGRectMake(x,titleY,tw,titleH);
    _detail.frame=CGRectMake(x,titleY+titleH+4,tw,detailH);
    _footer.frame=CGRectMake(x,footY,tw,footH);
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center removeObserver:self];
    if (self.window) {
        NSArray *names = @[UIAccessibilityReduceMotionStatusDidChangeNotification,NSProcessInfoPowerStateDidChangeNotification,
                           NSProcessInfoThermalStateDidChangeNotification,UISceneDidActivateNotification,UISceneWillDeactivateNotification,
                           UIApplicationDidBecomeActiveNotification,UIApplicationDidEnterBackgroundNotification];
        for (NSNotificationName name in names)
            [center addObserver:self selector:@selector(environmentChanged:) name:name object:nil];
    }
    [self updateMotion];
}

- (void)environmentChanged:(NSNotification *)note {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self environmentChanged:note]; });
        return;
    }
    if ([note.object isKindOfClass:UIScene.class] && note.object != self.window.windowScene) return;
    if ([note.name isEqual:UISceneWillDeactivateNotification] || [note.name isEqual:UIApplicationDidEnterBackgroundNotification]) {
        [self stopMotion];
    } else {
        [self updateMotion];
    }
}

- (void)stopMotion {
    for (UIImageView *item in @[_cloudWest,_cloudEast,_heart]) [item.layer removeAllAnimations];
}

- (void)updateMotion {
    [self stopMotion];
    NSProcessInfo *process = NSProcessInfo.processInfo;
    if (!self.window || self.window.windowScene.activationState != UISceneActivationStateForegroundActive ||
        UIAccessibilityIsReduceMotionEnabled() || process.lowPowerModeEnabled || process.thermalState >= NSProcessInfoThermalStateSerious) return;
    for (UIImageView *cloud in @[_cloudWest,_cloudEast]) {
        CABasicAnimation *drift=[CABasicAnimation animationWithKeyPath:@"transform.translation.x"];
        drift.fromValue=@0; drift.toValue=cloud==_cloudWest ? @10 : @(-8);
        drift.duration=cloud==_cloudWest ? 4.6 : 5.8; drift.autoreverses=YES; drift.repeatCount=HUGE_VALF;
        drift.timingFunction=[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [cloud.layer addAnimation:drift forKey:@"drift"];
    }
    if (!_fallback && !_didGreet && _phase == PPSplashLoadingPhaseReady) {
        _didGreet = YES;
        CAKeyframeAnimation *pulse=[CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
        pulse.values=@[@1,@1.16,@1]; pulse.duration=.55;
        [ _heart.layer addAnimation:pulse forKey:@"greeting"];
    }
}
@end

@interface SplashViewController ()
@property (nonatomic) BOOL didShowMainVC;
@property (nonatomic) BOOL didStartInitialDataLoad;
@property (nonatomic) BOOL didLoadMainKinds;
@property (nonatomic) BOOL didUseFallbackLaunch;
@property (nonatomic, copy) dispatch_block_t launchTimeoutBlock;
@property (nonatomic, strong) PPSplashGreeting *greeting;
@end

@implementation SplashViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.greeting = [[PPSplashGreeting alloc] initWithFrame:self.view.bounds];
    [self.view addSubview:self.greeting];
}

- (void)pp_refreshLoadingProgressPresentation {
    if (!self.didShowMainVC)
        [self.greeting showPhase:PPSplashLoadingPhasePreparingContent fallback:NO];
}


- (void)pp_scheduleLaunchTimeout {
    [self pp_cancelLaunchTimeout];
    __weak typeof(self) weakSelf = self;
    dispatch_block_t timeout = dispatch_block_create(0, ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || self.didShowMainVC) return;
        NSLog(@"[Splash] Launch timeout reached. Proceeding with available data.");
        [self pp_completeLaunchIfNeededForced:YES];
    });
    self.launchTimeoutBlock = timeout;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), timeout);
}

- (void)pp_cancelLaunchTimeout {
    if (!self.launchTimeoutBlock) return;
    dispatch_block_cancel(self.launchTimeoutBlock);
    self.launchTimeoutBlock = nil;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self startInitialDataLoad];
}

- (void)startInitialDataLoad {
    if (self.didShowMainVC || self.didStartInitialDataLoad) return;
    self.didStartInitialDataLoad = YES;
    [self.greeting showPhase:PPSplashLoadingPhasePreparingContent fallback:NO];
    [self pp_scheduleLaunchTimeout];

    dispatch_group_t group = dispatch_group_create();
    __block BOOL didLeaveKindsGroup = NO;
    dispatch_group_enter(group);
    [PPMainKindsManager loadMainDataCompletionHandler:^(int result) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (didLeaveKindsGroup) return;
            didLeaveKindsGroup = YES;
            self.didLoadMainKinds = result != 0;
            dispatch_group_leave(group);
        });
    }];
    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        [self pp_completeLaunchIfNeededForced:NO];
    });
}

- (void)pp_completeLaunchIfNeededForced:(BOOL)forced {
    if (self.didShowMainVC) return;
    self.didShowMainVC = YES;
    self.didUseFallbackLaunch = forced || !self.didLoadMainKinds;
    [self pp_cancelLaunchTimeout];
    [self.greeting showPhase:PPSplashLoadingPhaseReady fallback:self.didUseFallbackLaunch];
    // Home's existing tagged-cover gate removes the live greeting after its first usable render.
    [self transitionToMainApp];
}

- (void)transitionToMainApp {
    [[NSUserDefaults standardUserDefaults] setInteger:LastBootOneUI forKey:@"lastBoot"];
    PPRootTabBarController *rootVC = [[PPRootTabBarController alloc] init];
    rootVC.view.semanticContentAttribute = GM.setSemantic;
    UIWindow *window = [self pp_transitionWindow];
    if (!window) {
        self.didShowMainVC = NO;
        return;
    }

    PPSplashGreeting *coverView = self.greeting;
    coverView.tag = 99182;
    coverView.frame = window.bounds;
    coverView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    coverView.opaque = YES;
    coverView.userInteractionEnabled = YES;
    coverView.isAccessibilityElement = NO;
    coverView.accessibilityViewIsModal = YES;
    [self pp_swapRootViewController:rootVC onWindow:window];
    id sceneDelegate = window.windowScene.delegate;
    if ([sceneDelegate isKindOfClass:SceneDelegate.class])
        [(SceneDelegate *)sceneDelegate notificationRoutingRootDidBecomeReady];
    UIView *previousCover = [window viewWithTag:99182];
    if (previousCover && previousCover != coverView) [previousCover removeFromSuperview];
    coverView.frame = window.bounds;
    [window addSubview:coverView];
    [window bringSubviewToFront:coverView];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self pp_cancelLaunchTimeout];
    [PPHUD dismiss];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self pp_cancelLaunchTimeout];
    [PPHUD dismiss];
}

- (void)normalizeArchivesIsDeleted
{
    FIRFirestore *db = [FIRFirestore firestore];

    NSLog(@"🚀 Starting ArchiveCol isDeleted normalization");

    [[db collectionWithPath:@"ArchiveCol"]
     getDocumentsWithCompletion:^(FIRQuerySnapshot * _Nullable snapshot,
                                  NSError * _Nullable error)
    {
        if (error) {
            NSLog(@"❌ Failed to fetch ArchiveCol: %@", error);
            return;
        }

        NSArray<FIRDocumentSnapshot *> *docs = snapshot.documents;
        if (docs.count == 0) {
            NSLog(@"ℹ️ No archive documents found");
            return;
        }

        const NSInteger batchLimit = 450; // safe margin
        NSInteger totalUpdated = 0;

        for (NSInteger i = 0; i < docs.count; i += batchLimit) {

            FIRWriteBatch *batch = [db batch];
            NSRange range = NSMakeRange(i, MIN(batchLimit, docs.count - i));
            NSArray *chunk = [docs subarrayWithRange:range];

            for (FIRDocumentSnapshot *doc in chunk) {

                NSNumber *isDeleted = doc.data[@"isDeleted"];

                // Skip if already correct
                if ([isDeleted isKindOfClass:NSNumber.class] &&
                    isDeleted.integerValue == 0) {
                    continue;
                }

                FIRDocumentReference *ref =
                [[db collectionWithPath:@"ArchiveCol"]
                 documentWithPath:doc.documentID];

                [batch setData:@{ @"isDeleted": @0 }
                    forDocument:ref
                          merge:YES];

                totalUpdated++;
            }

            [batch commitWithCompletion:^(NSError * _Nullable error) {

                if (error) {
                    NSLog(@"❌ Batch commit failed: %@", error);
                } else {
                    NSLog(@"✅ Batch committed (%lu docs)",
                          (unsigned long)chunk.count);
                }
            }];
        }

        NSLog(@"🎯 ArchiveCol normalization completed. Updated: %ld",
              (long)totalUpdated);
    }];
}


- (void)migrateChildsArrayToSubcollectionOnce
{
    FIRFirestore *db = [FIRFirestore firestore];

    NSLog(@"🚀 Starting ChildsArray → ChildsCol migration");

    [[db collectionWithPath:@"CagesCol"]
     getDocumentsWithCompletion:^(FIRQuerySnapshot * _Nullable snapshot,
                                  NSError * _Nullable error)
    {
        if (error) {
            NSLog(@"❌ Failed fetching cages: %@", error);
            return;
        }

        for (FIRDocumentSnapshot *cageDoc in snapshot.documents) {

            NSDictionary *cageData = cageDoc.data;
            NSArray *childsArray = cageData[@"ChildsArray"];

            if (![childsArray isKindOfClass:[NSArray class]] ||
                childsArray.count == 0) {
                continue;
            }

            FIRWriteBatch *batch = [db batch];
            NSInteger migratedCount = 0;

            for (NSDictionary *childDict in childsArray) {

                if (![childDict isKindOfClass:[NSDictionary class]]) continue;

                NSString *childID =
                childDict[@"ID"] ?: [[NSUUID UUID] UUIDString];

                FIRDocumentReference *childRef =
                [[[[db collectionWithPath:@"CagesCol"]
                   documentWithPath:cageDoc.documentID]
                  collectionWithPath:@"ChildsCol"]
                 documentWithPath:childID];

                NSMutableDictionary *safeData = [NSMutableDictionary dictionary];

                // Required
                safeData[@"ID"] = childID;
                safeData[@"CageID"] = childDict[@"CageID"] ?: cageDoc.documentID;
                safeData[@"CardID"] = childDict[@"CardID"] ?: @"";
                safeData[@"ChildRingID"] = childDict[@"ChildRingID"] ?: @"";
                safeData[@"UserID"] = cageData[@"UserID"] ?: @"";

                // Dates
                safeData[@"addingDate"] =
                childDict[@"addingDate"] ?: [NSDate date];

                safeData[@"lastUpdated"] =
                childDict[@"lastUpdated"] ?: [NSDate date];

                // Status
                safeData[@"isDeleted"] =
                childDict[@"isDeleted"] ?: @0;

                safeData[@"isSold"] =
                childDict[@"isSold"] ?: @0;

                // Archive (normalize)
                NSString *archiveID = childDict[@"archiveID"];
                safeData[@"archiveID"] =
                archiveID.length ? archiveID : @"";

                NSString *masterArchiveID = childDict[@"masterArchiveID"];
                safeData[@"masterArchiveID"] =
                masterArchiveID.length ? masterArchiveID : @"";

                // Movement defaults
                safeData[@"childBox"] =
                childDict[@"childBox"] ?: @(0);

                safeData[@"childBoxID"] =
                childDict[@"childBoxID"] ?: @"";

                safeData[@"cameFrom"] =
                childDict[@"cameFrom"] ?: @(0);

                // UPSERT (merge)
                [batch setData:safeData
                    forDocument:childRef
                          merge:YES];

                migratedCount++;
            }

            // Update childsCount ONLY from migrated data
            FIRDocumentReference *cageRef =
            [[db collectionWithPath:@"CagesCol"]
             documentWithPath:cageDoc.documentID];

            [batch updateData:@{
                @"childsCount": @(migratedCount)
            } forDocument:cageRef];

            // COMMIT PER CAGE
            [batch commitWithCompletion:^(NSError * _Nullable error) {

                if (error) {
                    NSLog(@"❌ Migration failed for cage %@: %@",
                          cageDoc.documentID, error);
                } else {
                    NSLog(@"✅ Cage %@ migrated (%ld childs)",
                          cageDoc.documentID, (long)migratedCount);
                }
            }];
        }
    }];
}


- (void)migrateArchiveDetails_Safe_NoDelete
{
    FIRFirestore *db = [FIRFirestore firestore];

    NSLog(@"🚨 STARTING SAFE ARCHIVE DETAILS MIGRATION (NO DELETE)");

    [[db collectionWithPath:@"ArchiveCol"]
     getDocumentsWithCompletion:^(FIRQuerySnapshot * _Nullable snapshot,
                                  NSError * _Nullable error)
    {
        if (error) {
            NSLog(@"❌ Failed to fetch ArchiveCol: %@", error);
            return;
        }

        for (FIRDocumentSnapshot *archiveDoc in snapshot.documents)
        {
            NSDictionary *data = archiveDoc.data ?: @{};
            NSArray *oldDetails = data[@"archiveDetails"];

            if (![oldDetails isKindOfClass:[NSArray class]] || oldDetails.count == 0) {
                continue; // nothing to migrate
            }

            NSString *archiveID = archiveDoc.documentID;
            NSLog(@"🔄 Migrating archive (SAFE) %@", archiveID);

            FIRWriteBatch *batch = [db batch];
            NSInteger migratedCount = 0;

            for (NSDictionary *oldDetail in oldDetails)
            {
                if (![oldDetail isKindOfClass:[NSDictionary class]]) continue;

                NSString *detailID =
                oldDetail[@"ID"] ?: [NSUUID UUID].UUIDString;

                FIRDocumentReference *detailRef =
                [[archiveDoc.reference
                  collectionWithPath:@"ArchiveDetailsCol"]
                 documentWithPath:detailID];

                NSMutableDictionary *newDetail = [NSMutableDictionary dictionary];

                // ========= REQUIRED =========
                newDetail[@"ID"] = detailID;
                newDetail[@"masterArchiveID"] = archiveID;

                // ========= SAFE COPY =========
                if (oldDetail[@"CardID"])
                    newDetail[@"CardID"] = oldDetail[@"CardID"];

                if (oldDetail[@"UserID"])
                    newDetail[@"UserID"] = oldDetail[@"UserID"];

                if (oldDetail[@"CageID"])
                    newDetail[@"CageID"] = oldDetail[@"CageID"];

                // ========= FLAGS =========
                newDetail[@"CardInfo"] =
                oldDetail[@"CardInfo"] ?: @0;

                newDetail[@"isDeleted"] =
                oldDetail[@"isDeleted"] ?: @0;

                newDetail[@"isSold"] =
                oldDetail[@"isSold"] ?: @0;

                // ========= DATES =========
                NSDate *cardArchiveDate = nil;

                id oldDate = oldDetail[@"cardArchiveDate"];
                if ([oldDate isKindOfClass:[NSDate class]]) {
                    cardArchiveDate = oldDate;
                } else if ([oldDate isKindOfClass:[FIRTimestamp class]]) {
                    cardArchiveDate = [(FIRTimestamp *)oldDate dateValue];
                } else if ([data[@"archiveDate"] isKindOfClass:[NSDate class]]) {
                    cardArchiveDate = data[@"archiveDate"];
                } else {
                    cardArchiveDate = [NSDate date];
                }

                newDetail[@"cardArchiveDate"] =
                [FIRTimestamp timestampWithDate:cardArchiveDate];

                // lastUpdated — only add if missing
                newDetail[@"lastUpdated"] =
                [FIRTimestamp timestampWithDate:[NSDate date]];

                // ========= MERGE (CRITICAL) =========
                [batch setData:newDetail
                     forDocument:detailRef
                         merge:YES];

                migratedCount++;
            }

            // ========= UPDATE METADATA (NO DELETE) =========
            [batch updateData:@{
                @"detailsCount": @(migratedCount),
                @"lastUpdated": [FIRTimestamp timestampWithDate:[NSDate date]]
            } forDocument:archiveDoc.reference];

            // ========= COMMIT =========
            [batch commitWithCompletion:^(NSError * _Nullable error) {

                if (error) {
                    NSLog(@"❌ SAFE MIGRATION FAILED for %@: %@",
                          archiveID, error);
                } else {
                    NSLog(@"✅ SAFE MIGRATION DONE for %@ (%ld details)",
                          archiveID, (long)migratedCount);
                }
            }];
        }

        NSLog(@"🚨 SAFE MIGRATION LOOP FINISHED");
    }];
}

- (void)duplicateUserDocToCustomID {
    /*
    NSString *targetUID = @"wFiEt8lUWCQkcJE1K4DBHmUMZaD2";
    FIRFirestore *db = [FIRFirestore firestore];
    FIRCollectionReference *usersCol = [db collectionWithPath:@"UsersCol"];

    // 1️⃣ Find the existing document where uid == targetUID
    FIRQuery *query = [usersCol queryWhereField:@"uid" isEqualTo:targetUID];

    [query getDocumentsWithCompletion:^(FIRQuerySnapshot * _Nullable snapshot, NSError * _Nullable error) {
        if (error) {
            NSLog(@"❌ Error fetching documents: %@", error.localizedDescription);
            return;
        }

        if (snapshot.documents.count == 0) {
            NSLog(@"⚠️ No document found for uid %@", targetUID);
            return;
        }

        NSLog(@"✅ Found %lu document(s) to duplicate", (unsigned long)snapshot.documents.count);

        // 2️⃣ Take the first document (assuming UID is unique)
        FIRDocumentSnapshot *sourceDoc = snapshot.documents.firstObject;
        NSDictionary *data = sourceDoc.data;

        // 3️⃣ Add or update a new document with custom ID = targetUID
        FIRDocumentReference *newDocRef = [usersCol documentWithPath:targetUID];
        [newDocRef setData:data completion:^(NSError * _Nullable err) {
            if (err) {
                NSLog(@"❌ Failed to create new document: %@", err.localizedDescription);
            } else {
                NSLog(@"Successfully created new document with ID %@", targetUID);
            }
        }];
    }]; */
}


- (nullable UIWindow *)pp_transitionWindow
{
    UIWindow *window = self.view.window;
    if (window) {
        return window;
    }

    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class]) {
                continue;
            }

            UIWindowScene *windowScene = (UIWindowScene *)scene;
            if (windowScene.activationState != UISceneActivationStateForegroundActive &&
                windowScene.activationState != UISceneActivationStateForegroundInactive) {
                continue;
            }

            for (UIWindow *candidate in windowScene.windows) {
                if (candidate.isKeyWindow) {
                    return candidate;
                }
            }

            if (windowScene.windows.firstObject) {
                return windowScene.windows.firstObject;
            }
        }
    }

    for (UIWindow *candidate in UIApplication.sharedApplication.windows) {
        if (candidate.isKeyWindow) {
            return candidate;
        }
    }

    UIWindow *fallback = UIApplication.sharedApplication.windows.firstObject;
    if (!fallback) {
        NSLog(@"❌ SplashVC: no UIWindow available");
    }
    return fallback;
}

- (void)pp_swapRootViewController:(UIViewController *)rootViewController
                         onWindow:(UIWindow *)window
{
    window.semanticContentAttribute = GM.setSemantic;

    // Swap root view controller instantly without transitions to avoid cross-dissolving
    // while Home is in an unbootstrapped/empty state.
    BOOL previousAnimationState = [UIView areAnimationsEnabled];
    [UIView setAnimationsEnabled:NO];
    window.rootViewController = rootViewController;
    [window makeKeyAndVisible];
    [window layoutIfNeeded];
    [UIView setAnimationsEnabled:previousAnimationState];
}


@end
