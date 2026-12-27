//
//  UserChatsViewController.h
//  Pure Pets
//
//  Created by Mohammed Ahmed on 28/07/2025.
//


// UserChatsViewController.h
// Pure Pets
//
// Created by Mohamed Ahmed on 26/07/2025.
//

#import <UIKit/UIKit.h>
#import "selectUserVC.h"


typedef NS_ENUM(NSInteger, UserChatsState) {
    UserChatsStateLoading,
    UserChatsStateEmpty,
    UserChatsStateLoaded,
    UserChatsStateError
};

@interface UserChatsViewController : UIViewController <UITableViewDelegate, UITableViewDataSource>

@property (nonatomic, strong) NSMutableArray<UserModel *> *availableUsers; // header animation (150)
@property (nonatomic, strong) UserModel *selectedUser;
@property (nonatomic, assign) BOOL shouldHideStories;
@property (nonatomic, copy, nullable) NSString *inboxSearchText;
@property (nonatomic, copy, nullable) void (^inboxAvailabilityChanged)(BOOL available);
- (void)startNewChat;
@end
