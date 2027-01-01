#import "AFNetworking.h"
#import "LauncherNavigationController.h"
#import "ModpackInstallViewController.h"
#import "NewProfileViewController.h"
#import "ModUtils.h"
#import "PLProfiles.h"
#import "UIKit+AFNetworking.h"
#import "UIKit+hook.h"
#import "WFWorkflowProgressView.h"
#import "modpack/ModrinthAPI.h"
#import "config.h"
#import "ios_uikit_bridge.h"
#import "utils.h"
#include <dlfcn.h>

#define kCurseForgeGameIDMinecraft 432
#define kCurseForgeClassIDModpack 4471
#define kCurseForgeClassIDMod 6

@interface ModpackInstallViewController()<UIContextMenuInteractionDelegate>
@property(nonatomic) UISearchController *searchController;
@property(nonatomic) UISegmentedControl *modeControl;
@property(nonatomic) UIMenu *currentMenu;
@property(nonatomic) NSMutableArray *list;
@property(nonatomic) NSMutableDictionary *filters;
@property ModrinthAPI *modrinth;
@end

@implementation ModpackInstallViewController

- (void)viewDidLoad {
    [super viewDidLoad];

    //NSString *curseforgeAPIKey = CONFIG_CURSEFORGE_API_KEY;
    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.navigationItem.searchController = self.searchController;

    // Switch between modpacks and single mods from Modrinth
    self.modeControl = [[UISegmentedControl alloc] initWithItems:@[@"Modpacks", @"Mods"]];
    self.modeControl.selectedSegmentIndex = 0;
    [self.modeControl addTarget:self action:@selector(modeChanged:) forControlEvents:UIControlEventValueChanged];
    self.navigationItem.titleView = self.modeControl;

    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"line.3.horizontal.decrease.circle"]
        style:UIBarButtonItemStylePlain target:self action:@selector(actionShowFilters)];

    self.modrinth = [ModrinthAPI new];
    self.filters = @{
        @"isModpack": @(YES),
        @"name": @" "
    }.mutableCopy;
    // Use the selected profile's Minecraft version and loader by default
    [self applyProfileDefaultFilters];
    [self updateSearchResults];
}

#pragma mark - Search filters

- (void)applyProfileDefaultFilters {
    [PLProfiles updateCurrent];
    NSDictionary *profile = PLProfiles.current.profiles[PLProfiles.current.selectedProfileName];
    NSString *mcVersion = nil;
    NSString *loader = nil;
    PLDetectGameVersion(profile[@"lastVersionId"], &mcVersion, &loader);
    if ([mcVersion isKindOfClass:NSString.class] && mcVersion.length > 0) {
        self.filters[@"mcVersion"] = mcVersion;
    } else {
        [self.filters removeObjectForKey:@"mcVersion"];
    }
    if ([loader isKindOfClass:NSString.class] && loader.length > 0) {
        self.filters[@"loader"] = loader.lowercaseString;
    } else {
        [self.filters removeObjectForKey:@"loader"];
    }
}

- (NSString *)filterSummary {
    NSString *mc = [self.filters[@"mcVersion"] isKindOfClass:NSString.class] ? self.filters[@"mcVersion"] : nil;
    NSString *loader = [self.filters[@"loader"] isKindOfClass:NSString.class] ? self.filters[@"loader"] : nil;
    return [NSString stringWithFormat:@"Minecraft: %@, Loader: %@",
        mc.length > 0 ? mc : @"Any",
        loader.length > 0 ? loader.capitalizedString : @"Any"];
}

- (void)applyFilters {
    [self.filters removeObjectForKey:@"name"];
    self.list = nil;
    [self.tableView reloadData];
    [self loadSearchResultsWithPrevList:NO];
}

- (void)actionShowFilters {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Search filters"
        message:[self filterSummary] preferredStyle:UIAlertControllerStyleActionSheet];
    NSString *mc = [self.filters[@"mcVersion"] isKindOfClass:NSString.class] ? self.filters[@"mcVersion"] : nil;
    NSString *loader = [self.filters[@"loader"] isKindOfClass:NSString.class] ? self.filters[@"loader"] : nil;
    [sheet addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"Minecraft version: %@", mc.length > 0 ? mc : @"Any"]
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self promptMcVersionFilter];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"Loader: %@", loader.length > 0 ? loader.capitalizedString : @"Any"]
        style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self promptLoaderFilter];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Use selected profile's version" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *action) {
        [self applyProfileDefaultFilters];
        [self applyFilters];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Reset filters" style:UIAlertActionStyleDestructive
        handler:^(UIAlertAction *action) {
        [self.filters removeObjectForKey:@"mcVersion"];
        [self.filters removeObjectForKey:@"loader"];
        [self applyFilters];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:localize(@"Cancel", nil) style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.barButtonItem = self.navigationItem.leftBarButtonItem;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)promptMcVersionFilter {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Minecraft version"
        message:@"Enter a version like 1.21.1, or leave it empty for any version."
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
        textField.placeholder = @"e.g. 1.21.1";
        textField.text = self.filters[@"mcVersion"];
        textField.autocapitalizationType = UITextAutocapitalizationTypeNone;
        textField.autocorrectionType = UITextAutocorrectionTypeNo;
        textField.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:localize(@"Cancel", nil) style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Apply" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *value = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (value.length > 0) {
            self.filters[@"mcVersion"] = value;
        } else {
            [self.filters removeObjectForKey:@"mcVersion"];
        }
        [self applyFilters];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)promptLoaderFilter {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Loader" message:nil
        preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray<NSString *> *loaders = @[@"Any", @"Fabric", @"Quilt", @"Forge", @"NeoForge"];
    for (NSString *loader in loaders) {
        BOOL isAny = [loader isEqualToString:@"Any"];
        NSString *key = isAny ? nil : loader.lowercaseString;
        NSString *current = self.filters[@"loader"];
        NSString *title = [key isEqualToString:current] || (isAny && current == nil) ?
            [NSString stringWithFormat:@"%@ (selected)", loader] : loader;
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            if (isAny) {
                [self.filters removeObjectForKey:@"loader"];
            } else {
                self.filters[@"loader"] = key;
            }
            [self applyFilters];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:localize(@"Cancel", nil) style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.barButtonItem = self.navigationItem.leftBarButtonItem;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)modeChanged:(UISegmentedControl *)sender {
    self.filters[@"isModpack"] = @(sender.selectedSegmentIndex == 0);
    // Force a new search for the selected mode
    [self.filters removeObjectForKey:@"name"];
    self.list = nil;
    [self.tableView reloadData];
    [self loadSearchResultsWithPrevList:NO];
}

- (void)loadSearchResultsWithPrevList:(BOOL)prevList {
    NSString *name = self.searchController.searchBar.text;
    if (!prevList && name != nil && [self.filters[@"name"] isEqualToString:name]) {
        return;
    }

    [self switchToLoadingState];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        if (name) {
            self.filters[@"name"] = name;
        } else {
            [self.filters removeObjectForKey:@"name"];
        }
        self.list = [self.modrinth searchModWithFilters:self.filters previousPageResult:prevList ? self.list : nil];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.list) {
                [self switchToReadyState];
                [self.tableView reloadData];
            } else {
                showDialog(localize(@"Error", nil), self.modrinth.lastError.localizedDescription);
                [self actionClose];
            }
        });
    });
}

- (void)updateSearchResults {
    [self loadSearchResultsWithPrevList:NO];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(updateSearchResults) object:nil];
    [self performSelector:@selector(updateSearchResults) withObject:nil afterDelay:0.5];
}

- (void)actionClose {
    [self.navigationController dismissViewControllerAnimated:YES completion:nil];
}

- (void)switchToLoadingState {
    UIActivityIndicatorView *indicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:indicator];
    [indicator startAnimating];
    self.navigationController.modalInPresentation = YES;
    self.tableView.allowsSelection = NO;
}

- (void)switchToReadyState {
    UIActivityIndicatorView *indicator = (id)self.navigationItem.rightBarButtonItem.customView;
    [indicator stopAnimating];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(actionClose)];
    self.navigationController.modalInPresentation = NO;
    self.tableView.allowsSelection = YES;
}

#pragma mark UIContextMenu

- (UIContextMenuConfiguration *)contextMenuInteraction:(UIContextMenuInteraction *)interaction configurationForMenuAtLocation:(CGPoint)location
{
    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu * _Nullable(NSArray<UIMenuElement *> * _Nonnull suggestedActions) {
        return self.currentMenu;
    }];
}

- (_UIContextMenuStyle *)_contextMenuInteraction:(UIContextMenuInteraction *)interaction styleForMenuWithConfiguration:(UIContextMenuConfiguration *)configuration
{
    _UIContextMenuStyle *style = [_UIContextMenuStyle defaultStyle];
    style.preferredLayout = 3; // _UIContextMenuLayoutCompactMenu
    return style;
}

#pragma mark UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.list.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"cell"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"cell"];
        cell.imageView.contentMode = UIViewContentModeScaleToFill;
        cell.imageView.clipsToBounds = YES;
    }

    NSDictionary *item = self.list[indexPath.row];
    cell.textLabel.text = item[@"title"];
    cell.detailTextLabel.text = item[@"description"];
    UIImage *fallbackImage = [UIImage imageNamed:@"DefaultProfile"];
    [cell.imageView setImageWithURL:[NSURL URLWithString:item[@"imageUrl"]] placeholderImage:fallbackImage];

    if (!self.modrinth.reachedLastPage && indexPath.row == self.list.count-1) {
        [self loadSearchResultsWithPrevList:YES];
    }

    return cell;
}

- (void)showDetails:(NSDictionary *)details atIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:indexPath];
    NSDictionary *item = self.list[indexPath.row];
    NSArray *mcNames = details[@"mcVersionNames"];
    NSArray *loadersList = details[@"versionLoaders"];
    NSString *filterMc = [self.filters[@"mcVersion"] isKindOfClass:NSString.class] ? self.filters[@"mcVersion"] : nil;
    NSString *filterLoader = [self.filters[@"loader"] isKindOfClass:NSString.class] ? self.filters[@"loader"] : nil;

    NSMutableArray<UIAction *> *menuItems = [[NSMutableArray alloc] init];
    [details[@"versionNames"] enumerateObjectsUsingBlock:
    ^(NSString *name, NSUInteger i, BOOL *stop) {
        if (filterMc.length > 0) {
            NSString *mcVersion = i < mcNames.count ? mcNames[i] : nil;
            if (![mcVersion isKindOfClass:NSString.class] || ![mcVersion isEqualToString:filterMc]) {
                return;
            }
        }
        if (filterLoader.length > 0) {
            id versionLoaders = i < loadersList.count ? loadersList[i] : nil;
            BOOL matches = NO;
            if ([versionLoaders isKindOfClass:NSArray.class]) {
                for (NSString *item in (NSArray *)versionLoaders) {
                    if ([item isKindOfClass:NSString.class] && [item.lowercaseString isEqualToString:filterLoader.lowercaseString]) {
                        matches = YES;
                        break;
                    }
                }
            }
            if (!matches) {
                return;
            }
        }
        NSString *nameWithVersion = name;
        NSString *mcVersion = i < mcNames.count ? mcNames[i] : nil;
        if (mcVersion.length > 0 && ![name hasSuffix:mcVersion]) {
            nameWithVersion = [NSString stringWithFormat:@"%@ - %@", name, mcVersion];
        }
        id loaders = i < loadersList.count ? loadersList[i] : nil;
        if ([loaders isKindOfClass:NSArray.class] && [(NSArray *)loaders count] > 0) {
            nameWithVersion = [NSString stringWithFormat:@"%@ [%@]", nameWithVersion,
                [(NSArray *)loaders componentsJoinedByString:@"/"]];
        }
        [menuItems addObject:[UIAction
            actionWithTitle:nameWithVersion
            image:nil identifier:nil
            handler:^(UIAction *action) {
            if (!self.filters[@"isModpack"].boolValue) {
                // Pick the profile that should receive the mod
                [self chooseProfileForMod:item atIndex:i fromView:cell];
                return;
            }
            [self actionClose];
            NSString *tmpIconPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"icon.png"];
            [UIImagePNGRepresentation([cell.imageView.image _imageWithSize:CGSizeMake(40, 40)]) writeToFile:tmpIconPath atomically:YES];
            [self.modrinth installModpackFromDetail:item atIndex:i];
        }]];
    }];

    if (menuItems.count == 0) {
        showDialog(@"No matching versions", @"No version matches the current version and loader filters. Change or reset the filters and try again.");
        return;
    }

    self.currentMenu = [UIMenu menuWithTitle:@"" children:menuItems];
    UIContextMenuInteraction *interaction = [[UIContextMenuInteraction alloc] initWithDelegate:self];
    cell.detailTextLabel.interactions = @[interaction];
    [interaction _presentMenuAtLocation:CGPointZero];
}

- (void)chooseProfileForMod:(NSDictionary *)item atIndex:(NSUInteger)index fromView:(UIView *)sourceView {
    [PLProfiles updateCurrent];
    NSDictionary *profiles = PLProfiles.current.profiles;
    NSArray<NSString *> *profileNames = [profiles.allKeys sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    NSString *selectedName = PLProfiles.current.selectedProfileName;
    UIAlertController *sheet = [UIAlertController
        alertControllerWithTitle:@"Install mod to profile"
        message:item[@"title"]
        preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSString *profileName in profileNames) {
        NSString *title = [profileName isEqualToString:selectedName]
            ? [NSString stringWithFormat:@"%@ (selected)", profileName]
            : profileName;
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [self.modrinth installModFromDetail:item atIndex:index toProfile:profileName];
            [self actionClose];
        }]];
    }
    __weak ModpackInstallViewController *weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"New Fabric profile\u2026" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NewProfileViewController *vc = [NewProfileViewController new];
        vc.suggestedName = item[@"title"];
        vc.whenProfileCreated = ^(NSString *profileName) {
            [weakSelf.modrinth installModFromDetail:item atIndex:index toProfile:profileName];
            [weakSelf actionClose];
        };
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
        [weakSelf presentViewController:nav animated:YES completion:nil];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:localize(@"Cancel", nil) style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = sourceView ?: self.view;
    sheet.popoverPresentationController.sourceRect = sourceView ? sourceView.bounds : self.view.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *item = self.list[indexPath.row];
    if ([item[@"versionDetailsLoaded"] boolValue]) {
        [self showDetails:item atIndexPath:indexPath];
        return;
    }
    [tableView deselectRowAtIndexPath:indexPath animated:NO];
    [self switchToLoadingState];
dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        [self.modrinth loadDetailsOfMod:self.list[indexPath.row]];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self switchToReadyState];
            if ([item[@"versionDetailsLoaded"] boolValue]) {
                [self showDetails:item atIndexPath:indexPath];
            } else {
                showDialog(localize(@"Error", nil), self.modrinth.lastError.localizedDescription);
            }
        });
    });
}

@end
