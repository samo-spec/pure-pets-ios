//
//  PPImageLoaderManager.m
//  Pure Pets
//
//  Created by Mohammed Ahmed on 12/01/2026.
//

//
//  PPImageLoaderManager.m
//  PurePets
//

#import "PPImageLoaderManager.h"
#import <SDWebImage/SDWebImage.h>
#import <os/signpost.h>
#import <objc/runtime.h>
#import <Pure_Pets-Swift.h>

static const void *PPImageRequestIdentityKey = &PPImageRequestIdentityKey;
static const void *PPImagePeekabooOverlayKey = &PPImagePeekabooOverlayKey;

static void PPImageRemovePeekabooOverlay(UIImageView *imageView) {
    if (!imageView) return;
    UIView *existing = objc_getAssociatedObject(imageView, PPImagePeekabooOverlayKey);
    if (existing) {
        [existing removeFromSuperview];
        objc_setAssociatedObject(imageView, PPImagePeekabooOverlayKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static void PPImageAttachPeekabooOverlay(UIImageView *imageView, UIView *overlay) {
    if (!imageView || !overlay) return;
    PPImageRemovePeekabooOverlay(imageView);
    overlay.frame = imageView.bounds;
    overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [imageView addSubview:overlay];
    objc_setAssociatedObject(imageView, PPImagePeekabooOverlayKey, overlay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static os_log_t PPImagePerformanceLog(void) {
    static os_log_t log;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        log = os_log_create("com.purepets", "DataView");
    });
    return log;
}

@implementation PPImageLoaderManager

+ (instancetype)shared {
    static PPImageLoaderManager *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[PPImageLoaderManager alloc] init];
        [instance configureGlobalCache];
    });
    return instance;
}

#pragma mark - Global Configuration (ONE TIME)

- (void)configureGlobalCache {
    SDImageCacheConfig *config = SDImageCache.sharedImageCache.config;
    config.shouldCacheImagesInMemory = YES;
    config.shouldUseWeakMemoryCache = NO;
    config.maxMemoryCost = 50 * 1024 * 1024; // 50 MB
    config.diskCacheExpireType = SDImageCacheConfigExpireTypeAccessDate;
    config.maxDiskAge = 60 * 60 * 24 * 14; // 14 days
    config.maxDiskSize = 150 * 1024 * 1024; // 150 MB

    SDWebImageDownloader.sharedDownloader.config.downloadTimeout = 20;
    SDWebImageDownloader.sharedDownloader.config.executionOrder =
        SDWebImageDownloaderFIFOExecutionOrder;
}

#pragma mark - Public API

- (void)fetchImageWithURL:(nullable NSString *)urlString
               completion:(void (^)(UIImage * _Nullable image))completion
{
    if (urlString.length == 0) {
        if (completion) completion(nil);
        return;
    }

    if ([urlString hasPrefix:@"purepets://support-logo"] || [urlString isEqualToString:@"purepets://support-logo"]) {
        UIImage *supportLogo = [UIImage imageNamed:@"newlogo"];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(supportLogo);
        });
        return;
    }

    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) {
        if (completion) completion(nil);
        return;
    }

    SDWebImageOptions options =
        SDWebImageRetryFailed |
        SDWebImageHighPriority |
        SDWebImageScaleDownLargeImages;

    [[SDWebImageManager sharedManager]
        loadImageWithURL:url
                 options:options
                progress:nil
               completed:^(UIImage * _Nullable image,
                           NSData * _Nullable data,
                           NSError * _Nullable error,
                           SDImageCacheType cacheType,
                           BOOL finished,
                           NSURL * _Nullable imageURL)
    {
        if (!finished || error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(nil);
            });
            return;
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(image);
        });
    }];
}

- (void)setImageOnImageView:(UIImageView *)imageView
                        url:(nullable NSString *)urlString
                placeholder:(nullable UIImage *)placeholder
           transitionStyle:(PPImageTransitionStyle)transitionStyle
                 complation:(nullable PPImageLoaderManagerComplation)complation {
    [self pp_loadOnImageView:imageView
                         url:urlString
                 placeholder:placeholder
             transitionStyle:transitionStyle
                  avatarName:nil
               useAvatarMode:NO
        suppressPhotoOverlay:NO
                  complation:complation];
}

- (void)setAvatarOnImageView:(UIImageView *)imageView
                         url:(nullable NSString *)urlString
                        name:(nullable NSString *)name
                 placeholder:(nullable UIImage *)placeholder
             transitionStyle:(PPImageTransitionStyle)transitionStyle
                  complation:(nullable PPImageLoaderManagerComplation)complation {
    [self pp_loadOnImageView:imageView
                         url:urlString
                 placeholder:placeholder
             transitionStyle:transitionStyle
                  avatarName:name
               useAvatarMode:YES
        suppressPhotoOverlay:NO
                  complation:complation];
}

- (void)pp_loadOnImageView:(UIImageView *)imageView
                       url:(nullable NSString *)urlString
               placeholder:(nullable UIImage *)placeholder
           transitionStyle:(PPImageTransitionStyle)transitionStyle
                avatarName:(nullable NSString *)avatarName
             useAvatarMode:(BOOL)useAvatarMode
      suppressPhotoOverlay:(BOOL)suppressPhotoOverlay
                complation:(nullable PPImageLoaderManagerComplation)complation {

    if (!imageView) return;
    imageView.layer.actions = @{
        @"contents": [NSNull null]
    };
    [self cancelImageLoadForImageView:imageView];
    NSObject *requestIdentity = [NSObject new];
    objc_setAssociatedObject(imageView, PPImageRequestIdentityKey, requestIdentity, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    if (urlString.length == 0) {
        imageView.image = placeholder;
        if (complation) {
            complation(nil, nil);
        }
        return;
    }

    if ([urlString hasPrefix:@"purepets://support-logo"] || [urlString isEqualToString:@"purepets://support-logo"]) {
        UIImage *supportLogo = [UIImage imageNamed:@"newlogo"] ?: placeholder;
        imageView.image = supportLogo;
        if (complation) {
            complation(supportLogo, nil);
        }
        return;
    }

    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) {
        imageView.image = placeholder;
        if (complation) {
            complation(nil, nil);
        }
        return;
    }

    NSString *cacheKey = [[SDWebImageManager sharedManager] cacheKeyForURL:url];
    BOOL inMemory = cacheKey.length > 0 && [[SDImageCache sharedImageCache] imageFromMemoryCacheForKey:cacheKey] != nil;
    if (!inMemory && imageView.superview != nil && !suppressPhotoOverlay) {
        UIView *overlay = useAvatarMode
            ? [[PPPeekabooAvatarView alloc] initWithName:avatarName]
            : [[PPPeekabooPhotoLoadingView alloc] initWithFrame:imageView.bounds];
        PPImageAttachPeekabooOverlay(imageView, overlay);
    }

    os_log_t log = PPImagePerformanceLog();
    os_signpost_id_t imageSignpostID = os_signpost_id_generate(log);
    os_signpost_interval_begin(log, imageSignpostID, "image.fetch");

    SDWebImageOptions options =
        SDWebImageRetryFailed |
        SDWebImageHighPriority |
        SDWebImageScaleDownLargeImages |
        SDWebImageAvoidAutoSetImage;

    __weak UIImageView *weakImageView = imageView;

    [imageView sd_setImageWithURL:url
                  placeholderImage:placeholder
                           options:options
                         completed:^(UIImage * _Nullable image,
                                     NSError * _Nullable error,
                                     SDImageCacheType cacheType,
                                     NSURL * _Nullable imageURL) {

        os_signpost_interval_end(log, imageSignpostID, "image.fetch", "cached=%d error=%d", (cacheType != SDImageCacheTypeNone), (error != nil));
        NSString *completedURLString = imageURL.absoluteString ?: urlString;

        dispatch_async(dispatch_get_main_queue(), ^{
            UIImageView *boundView = weakImageView;
            if (!boundView || objc_getAssociatedObject(boundView, PPImageRequestIdentityKey) != requestIdentity) return;
            PPImageRemovePeekabooOverlay(boundView);
            if (!image) {
                if (complation) complation(nil, completedURLString);
                return;
            }
            os_signpost_id_t displaySignpostID = os_signpost_id_generate(log);
            os_signpost_interval_begin(log, displaySignpostID, "image.display", "width=%f height=%f", image.size.width, image.size.height);
            [self applyImage:image toImageView:boundView transitionStyle:transitionStyle
                   fromCache:(cacheType != SDImageCacheTypeNone)];
            os_signpost_interval_end(log, displaySignpostID, "image.display");
            if (complation) complation(image, completedURLString);
        });
    }];
}

- (void)setImageOnImageView:(UIImageView *)imageView
                        url:(nullable NSString *)urlString
                   blurHash:(nullable NSString *)blurHash
           transitionStyle:(PPImageTransitionStyle)transitionStyle
                 complation:(nullable PPImageLoaderManagerComplation)complation
{
    if (!imageView) return;

    [self cancelImageLoadForImageView:imageView];

    // 1️⃣ BlurHash placeholder (instant, lightweight)
    BOOL hasBlurHash = blurHash.length > 0;
    if (hasBlurHash) {
        [PPBlurHashBridge setImageFrom:blurHash into:imageView size:imageView.size duration:0.0];
    }

    // 2️⃣ Continue with normal image loading pipeline
    [self pp_loadOnImageView:imageView
                         url:urlString
                 placeholder:hasBlurHash ? nil : PPImage(@"placeholder")
             transitionStyle:transitionStyle
                  avatarName:nil
               useAvatarMode:NO
        suppressPhotoOverlay:hasBlurHash
                  complation:complation];
}

- (void)cancelImageLoadForImageView:(UIImageView *)imageView {
    objc_setAssociatedObject(imageView, PPImageRequestIdentityKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    PPImageRemovePeekabooOverlay(imageView);
    [imageView sd_cancelCurrentImageLoad];
}

#pragma mark - Prefetching

- (void)prefetchURLs:(NSArray<NSString *> *)urlStrings {
    [self prefetchURLsReturningToken:urlStrings];
}

- (SDWebImagePrefetchToken *)prefetchURLsReturningToken:(NSArray<NSString *> *)urlStrings {
    return [self prefetchURLsReturningToken:urlStrings completion:nil];
}

- (SDWebImagePrefetchToken *)prefetchURLsReturningToken:(NSArray<NSString *> *)urlStrings
                                               completion:(dispatch_block_t)completion {
    NSMutableArray<NSURL *> *urls = [NSMutableArray array];
    for (NSString *string in urlStrings) {
        if ([string hasPrefix:@"purepets://"]) continue;
        NSURL *url = [NSURL URLWithString:string];
        if (url) [urls addObject:url];
    }

    if (urls.count == 0) return nil;

    return [[SDWebImagePrefetcher sharedImagePrefetcher]
            prefetchURLs:urls
                progress:nil
               completed:^(__unused NSUInteger finishedCount, __unused NSUInteger skippedCount) {
        if (completion) {
            completion();
        }
    }];
}

- (void)cancelPrefetchToken:(SDWebImagePrefetchToken *)token {
    [token cancel];
}

- (void)cancelAllPrefetching {
    [[SDWebImagePrefetcher sharedImagePrefetcher] cancelPrefetching];
}

#pragma mark - Cache Control

- (void)clearMemoryCache {
    [SDImageCache.sharedImageCache clearMemory];
}

- (void)clearDiskCache {
    [SDImageCache.sharedImageCache clearDiskOnCompletion:nil];
}

#pragma mark - Animation

- (void)applyImage:(UIImage *)image
       toImageView:(UIImageView *)imageView
     transitionStyle:(PPImageTransitionStyle)transitionStyle
           fromCache:(BOOL)fromCache {

    // Never animate cached images (best practice)
    if (fromCache || transitionStyle == PPImageTransitionStyleNone) {
        imageView.image = image;
        return;
    }

    switch (transitionStyle) {
        case PPImageTransitionStyleFade: {
            imageView.alpha = 0.0;
            imageView.image = image;
            [UIView animateWithDuration:0.25
                             animations:^{
                imageView.alpha = 1.0;
            }];
            break;
        }

        case PPImageTransitionStyleCrossDissolve: {
            [UIView transitionWithView:imageView
                              duration:0.3
                               options:UIViewAnimationOptionTransitionCrossDissolve
                            animations:^{
                imageView.image = image;
            } completion:nil];
            break;
        }

        default:
            imageView.image = image;
            break;
    }
}


- (void)setImageOnImageView:(UIImageView *)imageView url:(NSString *_Nullable)urlString{
    [self setImageOnImageView:imageView url:urlString placeholder:PPImage(@"placeholder") complation:nil];
}


- (void)setImageOnImageView:(UIImageView *)imageView url:(NSString *_Nullable)urlString complation:(nullable PPImageLoaderManagerComplation)complation {
    [self setImageOnImageView:imageView url:urlString placeholder:PPImage(@"placeholder") complation:complation];
}

- (void)setImageOnImageView:(UIImageView *)imageView
                         url:(NSString *_Nullable)urlString
                 placeholder:(UIImage *_Nullable)placeholder
                 complation:(nullable PPImageLoaderManagerComplation)complation{

    [self setImageOnImageView:imageView url:urlString placeholder:placeholder transitionStyle:PPImageTransitionStyleCrossDissolve  complation:complation];
}


- (void)backfillBlurHashIfNeededForImage:(UIImage *)image
                                 itemID:(NSString *)itemID
                            blurHashKey:(NSString *)blurHashKey
                             collection:(NSString *)collectionName
{
    if (!image || itemID.length == 0) return;

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
        NSString *blurHash = [PPBlurHashGenerator generateFrom:image];
        if (blurHash.length == 0) return;

        // Firestore update (ONE TIME)
        [[[[FIRFirestore firestore] collectionWithPath:collectionName] documentWithPath:itemID] updateData:@{ blurHashKey : blurHash }];
    });
}
@end
