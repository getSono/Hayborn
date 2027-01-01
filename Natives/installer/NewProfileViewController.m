#import "AFNetworking.h"
#import "FabricUtils.h"
#import "LauncherPreferences.h"
#import "NewProfileViewController.h"
#import "PLProfiles.h"
#import "ios_uikit_bridge.h"
#import "utils.h"

@interface NewProfileViewController ()
@property(nonatomic) NSDictionary *endpoints;
@property(nonatomic) NSMutableDictionary *localKVO;
@property(nonatomic) NSArray<NSDictionary *> *versionMetadata;
@property(nonatomic) NSMutableArray<NSString *> *versionList;
@property(nonatomic) NSArray<NSDictionary *> *loaderMetadata;
@property(nonatomic) NSMutableArray<NSString *> *loaderList;
@end

@implementation NewProfileViewController

- (void)viewDidLoad {
    self.title = @"New modded profile";
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonItemStyleDone
        target:self action:@selector(actionDone:)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose
        target:self action:@selector(actionClose)];
    self.prefSectionsVisible = YES;

    self.versionList = [NSMutableArray new];
    self.loaderList = [NSMutableArray new];
    self.endpoints = FabricUtils.endpoints;

    NSString *defaultName = self.suggestedName.length > 0 ? self.suggestedName : @"Modded profile";
    self.localKVO = @{
        @"name": defaultName,
        @"loaderVendor": @"Fabric",
        @"gameVersion": @"",
        @"loaderVersion": @""
    }.mutableCopy;

    __weak NewProfileViewController *weakSelf = self;
    self.getPreference = ^id(NSString *section, NSString *key) {
        return weakSelf.localKVO[key];
    };
    self.setPreference = ^(NSString *section, NSString *key, id value) {
        if (value) {
            weakSelf.localKVO[key] = value;
        }
    };

    self.prefContents = @[
        @[
            @{@"key": @"name",
              @"icon": @"tag",
              @"title": @"Profile name",
              @"type": self.typeTextField,
              @"placeholder": @"Modded profile"
            },
            @{@"key": @"loaderVendor",
              @"icon": @"shippingbox",
              @"title": @"Loader",
              @"type": self.typePickField,
              @"pickKeys": @[@"Fabric", @"Quilt"],
              @"pickList": @[@"Fabric", @"Quilt"],
              @"action": ^(NSString *vendor) {
                  [weakSelf fetchVersionEndpoints];
              }
            },
            @{@"key": @"gameVersion",
              @"icon": @"archivebox",
              @"title": @"Minecraft version",
              @"type": self.typePickField,
              @"pickKeys": self.versionList,
              @"pickList": self.versionList
            },
            @{@"key": @"loaderVersion",
              @"icon": @"doc.badge.gearshape",
              @"title": @"Loader version",
              @"type": self.typePickField,
              @"pickKeys": self.loaderList,
              @"pickList": self.loaderList
            }
        ]
    ];

    [super viewDidLoad];
    [self fetchVersionEndpoints];
}

- (void)actionClose {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)reloadRow:(NSInteger)row {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (row < [self.tableView numberOfRowsInSection:0]) {
            [self.tableView reloadRowsAtIndexPaths:@[[NSIndexPath indexPathForRow:row inSection:0]]
                withRowAnimation:UITableViewRowAnimationNone];
        }
    });
}

- (void)fetchVersionEndpoints {
    NSString *vendor = self.localKVO[@"loaderVendor"] ?: @"Fabric";
    NSDictionary *endpoint = self.endpoints[vendor];
    if (!endpoint) return;
    [self.versionList removeAllObjects];
    [self.loaderList removeAllObjects];
    self.localKVO[@"gameVersion"] = @"";
    self.localKVO[@"loaderVersion"] = @"";
    [self reloadRow:2];
    [self reloadRow:3];

    __weak NewProfileViewController *weakSelf = self;
    AFHTTPSessionManager *manager = [AFHTTPSessionManager manager];
    [manager GET:endpoint[@"game"] parameters:nil headers:nil progress:nil success:^(NSURLSessionTask *task, NSArray *response) {
        if (![weakSelf.localKVO[@"loaderVendor"] isEqualToString:vendor]) return;
        weakSelf.versionMetadata = [response isKindOfClass:NSArray.class] ? response : @[];
        [weakSelf rebuildGameVersions];
    } failure:^(NSURLSessionTask *operation, NSError *error) {
        showDialog(localize(@"Error", nil), error.localizedDescription);
    }];
    [manager GET:endpoint[@"loader"] parameters:nil headers:nil progress:nil success:^(NSURLSessionTask *task, NSArray *response) {
        if (![weakSelf.localKVO[@"loaderVendor"] isEqualToString:vendor]) return;
        weakSelf.loaderMetadata = [response isKindOfClass:NSArray.class] ? response : @[];
        [weakSelf rebuildLoaderVersions];
    } failure:^(NSURLSessionTask *operation, NSError *error) {
        showDialog(localize(@"Error", nil), error.localizedDescription);
    }];
}

- (void)rebuildGameVersions {
    [self.versionList removeAllObjects];
    for (NSDictionary *item in self.versionMetadata) {
        if (![item isKindOfClass:NSDictionary.class]) continue;
        NSString *version = item[@"version"];
        if (![version isKindOfClass:NSString.class] || version.length == 0) continue;
        if (item[@"stable"] != nil && ![item[@"stable"] boolValue]) continue;
        if (item[@"stable"] == nil && [version containsString:@"beta"]) continue;
        [self.versionList addObject:version];
    }
    if (self.versionList.count == 0) {
        for (NSDictionary *item in self.versionMetadata) {
            NSString *version = item[@"version"];
            if ([version isKindOfClass:NSString.class] && version.length > 0) {
                [self.versionList addObject:version];
            }
        }
    }
    self.localKVO[@"gameVersion"] = self.versionList.firstObject ?: @"";
    [self reloadRow:2];
}

- (void)rebuildLoaderVersions {
    [self.loaderList removeAllObjects];
    for (NSDictionary *item in self.loaderMetadata) {
        if (![item isKindOfClass:NSDictionary.class]) continue;
        NSString *version = item[@"version"];
        if (![version isKindOfClass:NSString.class] || version.length == 0) continue;
        if (item[@"stable"] != nil && ![item[@"stable"] boolValue]) continue;
        if (item[@"stable"] == nil && [version containsString:@"beta"]) continue;
        [self.loaderList addObject:version];
    }
    if (self.loaderList.count == 0) {
        for (NSDictionary *item in self.loaderMetadata) {
            NSString *version = item[@"version"];
            if ([version isKindOfClass:NSString.class] && version.length > 0) {
                [self.loaderList addObject:version];
            }
        }
    }
    self.localKVO[@"loaderVersion"] = self.loaderList.firstObject ?: @"";
    [self reloadRow:3];
}

- (void)actionDone:(UIBarButtonItem *)sender {
    NSString *name = [self.localKVO[@"name"] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if (name.length == 0) {
        showDialog(@"Profile name", @"Enter a profile name.");
        return;
    }
    if (PLProfiles.current.profiles[name] != nil) {
        showDialog(localize(@"Error", nil), localize(@"profile.error.name_exists", nil));
        return;
    }
    NSString *vendor = self.localKVO[@"loaderVendor"];
    NSDictionary *endpoint = self.endpoints[vendor];
    NSString *mcVersion = self.localKVO[@"gameVersion"];
    NSString *loaderVersion = self.localKVO[@"loaderVersion"];
    if (mcVersion.length == 0 || loaderVersion.length == 0) {
        showDialog(@"Version missing", @"Pick a Minecraft version and a loader version first.");
        return;
    }

    sender.enabled = NO;
    NSString *url = [NSString stringWithFormat:endpoint[@"json"], mcVersion, loaderVersion];
    AFHTTPSessionManager *manager = [AFHTTPSessionManager manager];
    [manager GET:url parameters:nil headers:nil progress:nil success:^(NSURLSessionTask *task, NSDictionary *response) {
        sender.enabled = YES;
        NSString *versionId = [response isKindOfClass:NSDictionary.class] ? response[@"id"] : nil;
        if (![versionId isKindOfClass:NSString.class] || versionId.length == 0) {
            showDialog(localize(@"Error", nil), @"The loader server sent an invalid response.");
            return;
        }
        NSString *jsonPath = [NSString stringWithFormat:@"%1$s/versions/%2$@/%2$@.json", getenv("GAME_DIR"), versionId];
        [NSFileManager.defaultManager createDirectoryAtPath:jsonPath.stringByDeletingLastPathComponent
            withIntermediateDirectories:YES attributes:nil error:nil];
        NSError *error = saveJSONToFile(response, jsonPath);
        if (error) {
            showDialog(localize(@"Error", nil), error.localizedDescription);
            return;
        }

        [PLProfiles updateCurrent];
        PLProfiles.current.profiles[name] = @{
            @"icon": endpoint[@"icon"] ?: @"",
            @"name": name,
            @"lastVersionId": versionId
        }.mutableCopy;
        PLProfiles.current.selectedProfileName = name;
        [PLProfiles.current save];
        [NSNotificationCenter.defaultCenter postNotificationName:@"ReloadProfiles" object:nil];

        void (^callback)(NSString *) = self.whenProfileCreated;
        [self dismissViewControllerAnimated:YES completion:^{
            if (callback) callback(name);
        }];
    } failure:^(NSURLSessionTask *operation, NSError *error) {
        sender.enabled = YES;
        showDialog(localize(@"Error", nil), error.localizedDescription);
    }];
}

@end
