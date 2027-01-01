#import "ModListViewController.h"
#import "ModUtils.h"
#import "PLProfiles.h"
#import "ios_uikit_bridge.h"
#import "modpack/ModrinthAPI.h"
#import "utils.h"

@interface ModListViewController ()
@property(nonatomic) ModrinthAPI *modrinth;
@property(nonatomic) NSMutableArray<NSMutableDictionary *> *mods;
@property(nonatomic) NSString *mcVersion, *loader;
@property(nonatomic) BOOL busy, checkingUpdates;
@property(nonatomic) UIBarButtonItem *updateButton;
@property(nonatomic) UIActivityIndicatorView *spinner;
@end

@implementation ModListViewController

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Mods";
    self.modrinth = [ModrinthAPI new];
    self.mods = [NSMutableArray new];

    self.updateButton = [[UIBarButtonItem alloc] initWithTitle:@"Check updates"
        style:UIBarButtonItemStylePlain target:self action:@selector(actionCheckUpdates)];
    self.navigationItem.rightBarButtonItem = self.updateButton;
    if (self.presentModally) {
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose
            target:self action:@selector(actionClose)];
    }

    [PLProfiles updateCurrent];
    NSDictionary *profile = PLProfiles.current.profiles[self.profileName];
    PLDetectGameVersion(profile[@"lastVersionId"], &_mcVersion, &_loader);
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadMods];
}

- (void)actionClose {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)setSpinnerVisible:(BOOL)visible {
    if (visible) {
        if (!self.spinner) {
            self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
            [self.spinner startAnimating];
        }
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:self.spinner];
    } else {
        [self.spinner stopAnimating];
        self.navigationItem.rightBarButtonItem = self.updateButton;
    }
}

- (void)reloadMods {
    if (self.busy || self.checkingUpdates) {
        return;
    }
    self.busy = YES;
    self.mods = [NSMutableArray new];
    NSString *modsPath = PLModsPathForProfile(self.profileName);
    NSFileManager *fm = NSFileManager.defaultManager;
    NSArray<NSString *> *files = [[fm contentsOfDirectoryAtPath:modsPath error:nil]
        sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    NSMutableArray<NSMutableDictionary *> *mods = [NSMutableArray new];
    for (NSString *file in files) {
        if (![file.pathExtension.lowercaseString isEqualToString:@"jar"]) {
            continue;
        }
        NSString *path = [modsPath stringByAppendingPathComponent:file];
        NSNumber *size = [fm attributesOfItemAtPath:path error:nil][NSFileSize] ?: @(0);
        [mods addObject:@{
            @"filename": file,
            @"path": path,
            @"size": size,
            @"known": @NO
        }.mutableCopy];
    }
    self.mods = mods;
    [self.tableView reloadData];
    [self updateEmptyState];

    if (mods.count == 0) {
        self.busy = NO;
        return;
    }

    ModrinthAPI *api = [ModrinthAPI new];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        for (NSMutableDictionary *mod in mods) {
            NSString *sha1 = PLSHA1OfFile(mod[@"path"]);
            if (sha1.length == 0) {
                continue;
            }
            NSDictionary *fileInfo = [api getVersionFileBySHA1:sha1];
            NSString *projectId = fileInfo[@"project_id"];
            if (![projectId isKindOfClass:NSString.class] || projectId.length == 0) {
                continue;
            }
            NSDictionary *project = [api getProjectById:projectId];
            NSDictionary *version = [api getVersionById:fileInfo[@"version_id"]];
            mod[@"known"] = @YES;
            mod[@"projectId"] = projectId;
            mod[@"versionId"] = fileInfo[@"version_id"] ?: @"";
            mod[@"projectTitle"] = project[@"title"] ?: mod[@"filename"];
            mod[@"versionName"] = version[@"version_number"] ?: version[@"name"] ?: @"";
            NSUInteger row = [mods indexOfObjectIdenticalTo:mod];
            if (row == NSNotFound) {
                continue;
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                if (row < [self.tableView numberOfRowsInSection:0]) {
                    [self.tableView reloadRowsAtIndexPaths:@[[NSIndexPath indexPathForRow:row inSection:0]]
                        withRowAnimation:UITableViewRowAnimationNone];
                }
            });
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self.busy = NO;
        });
    });
}

- (void)updateEmptyState {
    if (self.mods.count > 0) {
        self.tableView.backgroundView = nil;
        return;
    }
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.text = @"No mods installed\nAdd mods from Modrinth or put .jar files in the mods folder.";
    label.textAlignment = NSTextAlignmentCenter;
    label.textColor = UIColor.secondaryLabelColor;
    label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    label.numberOfLines = 0;
    self.tableView.backgroundView = label;
}

#pragma mark - Table view

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.mods.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @"Tap a mod, or swipe left on it, to update or remove it. Use Check updates to look for new versions.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"cell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"cell"];
        cell.detailTextLabel.numberOfLines = 0;
        cell.detailTextLabel.lineBreakMode = NSLineBreakByWordWrapping;
    }
    NSDictionary *mod = self.mods[indexPath.row];
    BOOL known = [mod[@"known"] boolValue];
    NSDictionary *update = mod[@"updateVersion"];
    cell.textLabel.text = known ? mod[@"projectTitle"] : mod[@"filename"];
    NSMutableString *detail = [NSMutableString new];
    if (known) {
        if ([mod[@"versionName"] length] > 0) {
            [detail appendFormat:@"%@\n", mod[@"versionName"]];
        }
        [detail appendString:mod[@"filename"]];
    } else {
        [detail appendString:mod[@"filename"]];
    }
    if (update) {
        NSString *newName = update[@"version_number"] ?: update[@"name"] ?: @"new version";
        [detail appendFormat:@"\nUpdate available: %@", newName];
    }
    cell.detailTextLabel.text = detail;
    cell.accessoryType = update ? UITableViewCellAccessoryDetailDisclosureButton : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:NO];
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    NSDictionary *mod = self.mods[indexPath.row];
    UIAlertController *menu = [UIAlertController alertControllerWithTitle:(mod[@"projectTitle"] ?: mod[@"filename"])
        message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    if (mod[@"updateVersion"]) {
        [menu addAction:[UIAlertAction actionWithTitle:@"Update mod" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [self installUpdateForMod:mod];
        }]];
    }
    [menu addAction:[UIAlertAction actionWithTitle:localize(@"Delete", nil) style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [self removeMod:mod];
    }]];
    [menu addAction:[UIAlertAction actionWithTitle:localize(@"Cancel", nil) style:UIAlertActionStyleCancel handler:nil]];
    menu.popoverPresentationController.sourceView = cell;
    menu.popoverPresentationController.sourceRect = cell.bounds;
    [self presentViewController:menu animated:YES completion:nil];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *mod = self.mods[indexPath.row];
    NSMutableArray<UIContextualAction *> *actions = [NSMutableArray new];
    if (mod[@"updateVersion"]) {
        UIContextualAction *update = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal
            title:@"Update" handler:^(UIContextualAction *action, UIView *sourceView, void (^completionHandler)(BOOL)) {
            [self installUpdateForMod:mod];
            completionHandler(YES);
        }];
        update.backgroundColor = UIColor.systemBlueColor;
        [actions addObject:update];
    }
    UIContextualAction *delete = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
        title:localize(@"Delete", nil) handler:^(UIContextualAction *action, UIView *sourceView, void (^completionHandler)(BOOL)) {
        [self removeMod:mod];
        completionHandler(YES);
    }];
    [actions addObject:delete];
    UISwipeActionsConfiguration *config = [UISwipeActionsConfiguration configurationWithActions:actions];
    config.performsFirstActionWithFullSwipe = NO;
    return config;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete) {
        [self removeMod:self.mods[indexPath.row]];
    }
}

- (void)removeMod:(NSMutableDictionary *)mod {
    NSError *error = nil;
    if (![NSFileManager.defaultManager removeItemAtPath:mod[@"path"] error:&error]) {
        showDialog(localize(@"Error", nil), error.localizedDescription);
        return;
    }
    NSUInteger row = [self.mods indexOfObjectIdenticalTo:mod];
    if (row != NSNotFound) {
        [self.mods removeObjectAtIndex:row];
        [self.tableView deleteRowsAtIndexPaths:@[[NSIndexPath indexPathForRow:row inSection:0]]
            withRowAnimation:UITableViewRowAnimationAutomatic];
        [self updateEmptyState];
    }
}

#pragma mark - Updates

- (BOOL)version:(NSDictionary *)version matchesMC:(NSString *)mcVersion loader:(NSString *)loader {
    NSArray *games = version[@"game_versions"] ?: @[];
    NSArray *loaders = version[@"loaders"] ?: @[];
    if (mcVersion.length > 0 && ![games containsObject:mcVersion]) {
        return NO;
    }
    if (loader.length > 0) {
        BOOL found = NO;
        for (NSString *item in loaders) {
            if ([item.lowercaseString isEqualToString:loader.lowercaseString]) {
                found = YES;
                break;
            }
        }
        if (!found) {
            return NO;
        }
    }
    return YES;
}

- (void)actionCheckUpdates {
    if (self.checkingUpdates || self.busy) {
        return;
    }
    self.checkingUpdates = YES;
    [self setSpinnerVisible:YES];
    NSArray<NSMutableDictionary *> *snapshot = [self.mods copy];
    NSString *mcVersion = self.mcVersion;
    NSString *loader = self.loader;
    ModrinthAPI *api = [ModrinthAPI new];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSInteger updateCount = 0;
        for (NSMutableDictionary *mod in snapshot) {
            [mod removeObjectForKey:@"updateVersion"];
            if (![mod[@"known"] boolValue]) {
                continue;
            }
            NSDictionary *candidate = nil;
            NSArray<NSDictionary *> *versions = [api versionsForProject:mod[@"projectId"] mcVersion:mcVersion loader:loader];
            if (versions.count > 0) {
                if (![versions[0][@"id"] isEqual:mod[@"versionId"]]) {
                    candidate = versions[0];
                }
            } else {
                NSArray<NSDictionary *> *all = [api versionsForProject:mod[@"projectId"] mcVersion:nil loader:nil];
                NSUInteger current = NSNotFound;
                for (NSUInteger i = 0; i < all.count; i++) {
                    if ([all[i][@"id"] isEqual:mod[@"versionId"]]) {
                        current = i;
                        break;
                    }
                }
                if (current != NSNotFound && current > 0) {
                    for (NSUInteger i = 0; i < current; i++) {
                        if ([self version:all[i] matchesMC:mcVersion loader:loader]) {
                            candidate = all[i];
                            break;
                        }
                    }
                }
            }
            if (candidate) {
                mod[@"updateVersion"] = candidate;
                updateCount++;
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self.checkingUpdates = NO;
            [self setSpinnerVisible:NO];
            [self.tableView reloadData];
            showDialog(@"Mod updates", updateCount > 0
                ? [NSString stringWithFormat:@"%ld update(s) are available. Swipe a mod to update it.", (long)updateCount]
                : @"All mods are up to date.");
        });
    });
}

- (void)installUpdateForMod:(NSMutableDictionary *)mod {
    NSDictionary *version = mod[@"updateVersion"];
    NSDictionary *file = [version[@"files"] firstObject];
    if (![file isKindOfClass:NSDictionary.class]) {
        showDialog(localize(@"Error", nil), @"This update has no downloadable file.");
        return;
    }
    NSString *filename = file[@"filename"] ?: [file[@"url"] lastPathComponent] ?: @"mod.jar";
    NSDictionary *detail = @{
        @"id": mod[@"projectId"] ?: @"",
        @"title": mod[@"projectTitle"] ?: mod[@"filename"],
        @"isModpack": @NO,
        @"versionNames": @[version[@"name"] ?: version[@"version_number"] ?: @""],
        @"mcVersionNames": @[[version[@"game_versions"] firstObject] ?: @""],
        @"versionLoaders": @[version[@"loaders"] ?: @[]],
        @"versionSizes": @[file[@"size"] ?: @(0)],
        @"versionUrls": @[file[@"url"] ?: @""],
        @"versionHashes": @[file[@"hashes"][@"sha1"] ?: @""],
        @"versionFilenames": @[filename],
        @"versionIds": @[version[@"id"] ?: @""],
        @"versionDetailsLoaded": @YES
    }.mutableCopy;
    // Only remove the old file when the new version uses a different filename.
    // With the same filename the download overwrites the old file directly.
    NSString *replacePath = nil;
    if (![filename isEqualToString:mod[@"filename"]]) {
        replacePath = mod[@"path"];
    }
    [[ModrinthAPI new] installModFromDetail:detail atIndex:0 toProfile:self.profileName replacingPath:replacePath];
    // Close this screen so the download progress is visible
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
