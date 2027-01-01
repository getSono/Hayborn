#import "AccountListViewController.h"
#import "LauncherNavigationController.h"
#import "LauncherPreferences.h"
#import "LauncherPrefManageJREViewController.h"
#import "PLProfiles.h"
#import "SetupGuideViewController.h"
#import "authenticator/BaseAuthenticator.h"
#import "ios_uikit_bridge.h"
#import "utils.h"

@interface SetupGuideViewController ()
@end

@implementation SetupGuideViewController

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Setup guide";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
        target:self action:@selector(actionFinish)];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

- (void)actionFinish {
    setPrefBool(@"internal.setup_done", YES);
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (NSString *)accountStatus {
    NSDictionary *authData = BaseAuthenticator.current.authData;
    NSString *username = authData[@"username"];
    if (username.length == 0) {
        return @"Not signed in";
    }
    if ([username hasPrefix:@"Demo."]) {
        return [NSString stringWithFormat:@"Demo account: %@", [username substringFromIndex:5]];
    }
    if (authData[@"xboxGamertag"] != nil) {
        return [NSString stringWithFormat:@"%@ (%@)", username, authData[@"xboxGamertag"]];
    }
    return [NSString stringWithFormat:@"Local account: %@", username];
}

- (NSString *)javaStatus {
    NSString *java17 = getSelectedJavaHome(@"1_17_newer", 17);
    NSString *java8 = getSelectedJavaHome(@"1_16_5_older", 8);
    if (java17 && java8) {
        return @"Java 8 and Java 17 are ready";
    }
    if (java17) {
        return @"Java 17 is ready, Java 8 is missing";
    }
    if (java8) {
        return @"Java 8 is ready, Java 17 is missing";
    }
    return @"No Java runtime found";
}

- (NSString *)jitStatus {
    if (isJITEnabled(false) || isJailbroken) {
        return @"JIT is enabled";
    }
    return @"JIT is not enabled yet";
}

- (LauncherNavigationController *)findLauncherNav {
    UIViewController *vc = self.presentingViewController;
    while (vc) {
        if ([vc isKindOfClass:LauncherNavigationController.class]) {
            return (LauncherNavigationController *)vc;
        }
        if ([vc isKindOfClass:UISplitViewController.class]) {
            for (UIViewController *child in ((UISplitViewController *)vc).viewControllers) {
                if ([child isKindOfClass:LauncherNavigationController.class]) {
                    return (LauncherNavigationController *)child;
                }
            }
        }
        vc = vc.presentingViewController;
    }
    return nil;
}

#pragma mark - Table view

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 4;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    switch (section) {
        case 0: return @"Sign in with a Microsoft account, or use a local or demo account. Online accounts are needed to download game files.";
        case 1: return @"Install Java 8 for old Minecraft versions and Java 17 for new versions.";
        case 2: return @"JIT lets Java code run on iOS. Tap to enable it with your sideloading tool.";
        case 3: return @"You can open this guide again from the menu at any time.";
    }
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"cell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"cell"];
        cell.detailTextLabel.numberOfLines = 0;
        cell.detailTextLabel.lineBreakMode = NSLineBreakByWordWrapping;
    }
    cell.textLabel.textColor = nil;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.detailTextLabel.text = nil;
    switch (indexPath.section) {
        case 0:
            cell.textLabel.text = @"Account";
            cell.detailTextLabel.text = [self accountStatus];
            break;
        case 1:
            cell.textLabel.text = @"Java runtime";
            cell.detailTextLabel.text = [self javaStatus];
            break;
        case 2:
            cell.textLabel.text = @"JIT";
            cell.detailTextLabel.text = [self jitStatus];
            break;
        case 3:
            cell.textLabel.text = @"Finish setup";
            cell.textLabel.textColor = self.view.tintColor;
            cell.detailTextLabel.text = @"Save and close this guide";
            cell.accessoryType = UITableViewCellAccessoryNone;
            break;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:NO];
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    switch (indexPath.section) {
        case 0: {
            AccountListViewController *vc = [[AccountListViewController alloc] init];
            __weak SetupGuideViewController *weakSelf = self;
            vc.whenDelete = ^void(NSString *name) {
                if ([name isEqualToString:getPrefObject(@"internal.selected_account")]) {
                    BaseAuthenticator.current = nil;
                    setPrefObject(@"internal.selected_account", @"");
                }
            };
            vc.whenItemSelected = ^void() {
                setPrefObject(@"internal.selected_account", BaseAuthenticator.current.authData[@"username"]);
                [weakSelf.tableView reloadData];
            };
            vc.modalPresentationStyle = UIModalPresentationPopover;
            vc.preferredContentSize = CGSizeMake(350, 250);
            vc.popoverPresentationController.sourceView = cell;
            vc.popoverPresentationController.sourceRect = cell.bounds;
            vc.popoverPresentationController.permittedArrowDirections = UIPopoverArrowDirectionAny;
            vc.popoverPresentationController.delegate = vc;
            [self presentViewController:vc animated:YES completion:nil];
            break;
        }
        case 1: {
            LauncherPrefManageJREViewController *vc = [LauncherPrefManageJREViewController new];
            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
            [self presentViewController:nav animated:YES completion:nil];
            break;
        }
        case 2: {
            LauncherNavigationController *nav = [self findLauncherNav];
            if (!nav) {
                showDialog(@"JIT", @"Open the main launcher screen and try again.");
                return;
            }
            __weak SetupGuideViewController *weakSelf = self;
            [nav requestJITWithCompletion:^{
                dispatch_async(dispatch_get_main_queue(), ^{
                    [weakSelf.tableView reloadData];
                });
            }];
            break;
        }
        case 3:
            [self actionFinish];
            break;
    }
}

@end
