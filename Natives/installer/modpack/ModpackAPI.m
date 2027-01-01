#import "AFNetworking.h"
#import "MinecraftResourceDownloadTask.h"
#import "ModpackAPI.h"
#import "utils.h"

@implementation ModpackAPI

#pragma mark Interface methods

- (instancetype)initWithURL:(NSString *)url {
    self = [super init];
    self.baseURL = url;
    return self;
}

- (void)loadDetailsOfMod:(NSMutableDictionary *)item {
    [self doesNotRecognizeSelector:_cmd];
}

- (NSMutableArray *)searchModWithFilters:(NSDictionary<NSString *, NSString *> *)searchFilters previousPageResult:(NSMutableArray *)prevResult {
    [self doesNotRecognizeSelector:_cmd];
    return nil;
}

- (void)downloader:(MinecraftResourceDownloadTask *)downloader submitDownloadTasksFromPackage:(NSString *)packagePath toPath:(NSString *)destPath {
    [self doesNotRecognizeSelector:_cmd];
}

- (id)getEndpoint:(NSString *)endpoint params:(NSDictionary *)params {
    __block id result;
    dispatch_group_t group = dispatch_group_create();
    dispatch_group_enter(group);
    NSString *url = [self.baseURL stringByAppendingPathComponent:endpoint];
    AFHTTPSessionManager *manager = [AFHTTPSessionManager manager];
    NSDictionary *headers = @{@"User-Agent": @"Hayborn-Launcher (https://github.com/getSono/Hayborn)"};
    [manager GET:url parameters:params headers:headers progress:nil
    success:^(NSURLSessionTask *task, id obj) {
        result = obj;
        dispatch_group_leave(group);
    } failure:^(NSURLSessionTask *operation, NSError *error) {
        self.lastError = error;
        dispatch_group_leave(group);
    }];
    dispatch_group_wait(group, DISPATCH_TIME_FOREVER);
    //NSLog(@"%@", result);
    return result;
}

- (void)installModpackFromDetail:(NSDictionary *)modDetail atIndex:(NSUInteger)selectedVersion {
    // Pass details to LauncherNavigationController
    NSDictionary* userInfo = @{
        @"detail": modDetail,
        @"index": @(selectedVersion)
    };
    [NSNotificationCenter.defaultCenter 
        postNotificationName:@"InstallModpack" 
        object:self userInfo:userInfo];
}

- (void)installModFromDetail:(NSDictionary *)modDetail atIndex:(NSUInteger)selectedVersion toProfile:(NSString *)profileName {
    [self installModFromDetail:modDetail atIndex:selectedVersion toProfile:profileName replacingPath:nil];
}

- (void)installModFromDetail:(NSDictionary *)modDetail atIndex:(NSUInteger)selectedVersion toProfile:(NSString *)profileName replacingPath:(NSString *)replacePath {
    // Pass details to LauncherNavigationController
    NSMutableDictionary *userInfo = @{
        @"detail": modDetail,
        @"index": @(selectedVersion),
        @"profile": profileName ?: @""
    }.mutableCopy;
    if (replacePath.length > 0) {
        userInfo[@"replacePath"] = replacePath;
    }
    [NSNotificationCenter.defaultCenter
        postNotificationName:@"InstallMod"
        object:self userInfo:userInfo];
}

// Returns the files to download for the selected mod version.
// Subclasses can override this to add required dependencies.
- (NSArray<NSDictionary *> *)resolveModFilesFromDetail:(NSDictionary *)detail atIndex:(NSUInteger)selectedVersion {
    NSArray<NSString *> *urls = detail[@"versionUrls"];
    if (selectedVersion >= urls.count) {
        return @[];
    }
    NSString *url = urls[selectedVersion];
    id filename = detail[@"versionFilenames"][selectedVersion];
    id sha = detail[@"versionHashes"][selectedVersion];
    id size = detail[@"versionSizes"][selectedVersion];
    return @[@{
        @"url": url ?: @"",
        @"sha1": [sha isKindOfClass:NSString.class] ? sha : @"",
        @"size": [size isKindOfClass:NSNumber.class] ? size : @(0),
        @"filename": [filename isKindOfClass:NSString.class] ? filename : url.lastPathComponent,
        @"title": detail[@"title"] ?: @""
    }];
}

@end
