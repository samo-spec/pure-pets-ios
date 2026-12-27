#import <UIKit/UIKit.h>
#import <PhotosUI/PhotosUI.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, PPAvatarPhotoSubject) {
    PPAvatarPhotoSubjectUser,
    PPAvatarPhotoSubjectPet
};

/// Each editor owns its draft, crop result and removal confirmation.
@protocol PPAvatarPhotoActionDelegate <UIImagePickerControllerDelegate, UINavigationControllerDelegate, PHPickerViewControllerDelegate>
- (BOOL)pp_canChooseAvatarPhoto;
- (void)pp_confirmAvatarRemoval;
@optional
- (void)pp_chooseUserAvatar;
@end

@interface PPAvatarPhotoActionSheet : NSObject
+ (void)presentFrom:(UIViewController<PPAvatarPhotoActionDelegate> *)presenter
            subject:(PPAvatarPhotoSubject)subject
       previewImage:(nullable UIImage *)image
    placeholderName:(NSString *)name
           hasPhoto:(BOOL)hasPhoto;
@end

NS_ASSUME_NONNULL_END
