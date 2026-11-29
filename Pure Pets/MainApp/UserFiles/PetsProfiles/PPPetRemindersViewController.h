//
//  PPPetRemindersViewController.h
//  Pure Pets
//
//  Created by Mohammed Ahmed on 4/7/26.
//


#import <UIKit/UIKit.h>

@interface PPPetRemindersViewController : UIViewController
@property (nonatomic, copy, nullable) NSString *scopedPetID;
- (void)pp_addReminder;
@end
