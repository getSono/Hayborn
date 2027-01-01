#import <UIKit/UIKit.h>
#import "PLPrefTableViewController.h"

@interface NewProfileViewController : PLPrefTableViewController

@property(nonatomic, copy) void (^whenProfileCreated)(NSString *profileName);
@property(nonatomic) NSString *suggestedName;

@end
