//
//  PPReminderEditorViewController.h
//  Pure Pets
//
//  Created by Mohammed Ahmed on 4/7/26.
//


#import <UIKit/UIKit.h>
#import "PPPetReminder.h"
@class PPPetReminder;

@interface PPReminderEditorViewController : UIViewController
- (instancetype)initWithNewReminderType:(PPPetReminderType)type;
- (instancetype)initWithReminder:(PPPetReminder * _Nullable)reminder;
@end