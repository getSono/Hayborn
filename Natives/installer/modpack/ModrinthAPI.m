#import "MinecraftResourceDownloadTask.h"
#import "ModrinthAPI.h"
#import "PLProfiles.h"

@implementation ModrinthAPI

- (instancetype)init {
    return [super initWithURL:@"https://api.modrinth.com/v2"];
}

- (NSMutableArray *)searchModWithFilters:(NSDictionary<NSString *, NSString *> *)searchFilters previousPageResult:(NSMutableArray *)modrinthSearchResult {
    int limit = 50;

    NSMutableString *facetString = [NSMutableString new];
    [facetString appendString:@"["];
    [facetString appendFormat:@"[\"project_type:%@\"]", searchFilters[@"isModpack"].boolValue ? @"modpack" : @"mod"];
    if (searchFilters[@"mcVersion"].length > 0) {
        [facetString appendFormat:@",[\"versions:%@\"]", searchFilters[@"mcVersion"]];
    }
    [facetString appendString:@"]"];

    NSString *query = searchFilters[@"name"] ?: @"";
    if ([query isKindOfClass:NSNull.class]) {
        query = @"";
    }
    // AFNetworking encodes the parameters, so pass the query as it is
    NSDictionary *params = @{
        @"facets": facetString,
        @"query": query,
        @"limit": @(limit),
        @"index": @"relevance",
        @"offset": @(modrinthSearchResult.count)
    };
    NSDictionary *response = [self getEndpoint:@"search" params:params];
    if (!response) {
        return nil;
    }

    NSMutableArray *result = modrinthSearchResult ?: [NSMutableArray new];
    for (NSDictionary *hit in response[@"hits"]) {
        BOOL isModpack = [hit[@"project_type"] isEqualToString:@"modpack"];
        [result addObject:@{
            @"apiSource": @(1), // Constant MODRINTH
            @"isModpack": @(isModpack),
            @"id": hit[@"project_id"],
            @"title": hit[@"title"],
            @"description": hit[@"description"],
            @"imageUrl": hit[@"icon_url"]
        }.mutableCopy];
    }
    self.reachedLastPage = result.count >= [response[@"total_hits"] unsignedLongValue];
    return result;
}

- (void)loadDetailsOfMod:(NSMutableDictionary *)item {
    NSArray *response = [self getEndpoint:[NSString stringWithFormat:@"project/%@/version", item[@"id"]] params:nil];
    if (![response isKindOfClass:NSArray.class]) {
        return;
    }
    NSMutableArray<NSString *> *names = [NSMutableArray new];
    NSMutableArray<NSString *> *mcNames = [NSMutableArray new];
    NSMutableArray<NSString *> *urls = [NSMutableArray new];
    NSMutableArray<NSString *> *hashes = [NSMutableArray new];
    NSMutableArray<NSNumber *> *sizes = [NSMutableArray new];
    NSMutableArray<NSString *> *filenames = [NSMutableArray new];
    NSMutableArray<NSString *> *ids = [NSMutableArray new];
    NSMutableArray<NSArray<NSString *> *> *loadersList = [NSMutableArray new];
    [response enumerateObjectsUsingBlock:
  ^(NSDictionary *version, NSUInteger i, BOOL *stop) {
        if (![version isKindOfClass:NSDictionary.class]) {
            return;
        }
        NSDictionary *file = [version[@"files"] firstObject];
        if (![file isKindOfClass:NSDictionary.class]) {
            return;
        }
        [names addObject:version[@"name"] ?: @""];
        [mcNames addObject:[version[@"game_versions"] firstObject] ?: @""];
        [sizes addObject:file[@"size"] ?: @(0)];
        [urls addObject:file[@"url"] ?: @""];
        NSDictionary *hashesMap = file[@"hashes"];
        [hashes addObject:hashesMap[@"sha1"] ?: @""];
        [filenames addObject:file[@"filename"] ?: [file[@"url"] lastPathComponent] ?: @""];
        [ids addObject:version[@"id"] ?: @""];
        [loadersList addObject:version[@"loaders"] ?: @[]];
    }];
    item[@"versionNames"] = names;
    item[@"mcVersionNames"] = mcNames;
    item[@"versionSizes"] = sizes;
    item[@"versionUrls"] = urls;
    item[@"versionHashes"] = hashes;
    item[@"versionFilenames"] = filenames;
    item[@"versionIds"] = ids;
    item[@"versionLoaders"] = loadersList;
    item[@"versionDetailsLoaded"] = @(YES);
}

#pragma mark - Mod installation

- (NSArray<NSDictionary *> *)resolveModFilesFromDetail:(NSDictionary *)detail atIndex:(NSUInteger)selectedVersion {
    NSArray<NSString *> *versionIds = detail[@"versionIds"];
    if (selectedVersion >= versionIds.count) {
        return [super resolveModFilesFromDetail:detail atIndex:selectedVersion];
    }
    NSMutableArray<NSDictionary *> *files = [NSMutableArray new];
    NSMutableSet<NSString *> *visitedProjects = [NSMutableSet new];
    NSMutableSet<NSString *> *visitedVersions = [NSMutableSet new];
    [self collectFilesForVersionID:versionIds[selectedVersion]
                   visitedProjects:visitedProjects
                   visitedVersions:visitedVersions
                              into:files];
    if (files.count == 0) {
        // Fall back to the file listed in the version details
        return [super resolveModFilesFromDetail:detail atIndex:selectedVersion];
    }
    return files;
}

- (void)collectFilesForVersionID:(NSString *)versionId
                 visitedProjects:(NSMutableSet<NSString *> *)visitedProjects
                 visitedVersions:(NSMutableSet<NSString *> *)visitedVersions
                            into:(NSMutableArray<NSDictionary *> *)files {
    if (versionId.length == 0 || [visitedVersions containsObject:versionId]) {
        return;
    }
    [visitedVersions addObject:versionId];
    NSDictionary *version = [self getEndpoint:[NSString stringWithFormat:@"version/%@", versionId] params:nil];
    if (![version isKindOfClass:NSDictionary.class]) {
        return;
    }
    [self collectFilesForVersion:version
                 visitedProjects:visitedProjects
                 visitedVersions:visitedVersions
                            into:files];
}

- (void)collectFilesForVersion:(NSDictionary *)version
               visitedProjects:(NSMutableSet<NSString *> *)visitedProjects
               visitedVersions:(NSMutableSet<NSString *> *)visitedVersions
                          into:(NSMutableArray<NSDictionary *> *)files {
    NSString *projectId = version[@"project_id"];
    if ([projectId isKindOfClass:NSString.class] && projectId.length > 0) {
        [visitedProjects addObject:projectId];
    }

    NSDictionary *file = [version[@"files"] firstObject];
    if ([file isKindOfClass:NSDictionary.class] && [file[@"url"] isKindOfClass:NSString.class]) {
        [files addObject:@{
            @"url": file[@"url"],
            @"sha1": file[@"hashes"][@"sha1"] ?: @"",
            @"size": file[@"size"] ?: @(0),
            @"filename": file[@"filename"] ?: [file[@"url"] lastPathComponent] ?: @"",
            @"title": version[@"name"] ?: @""
        }];
    }

    NSArray<NSString *> *gameVersions = version[@"game_versions"] ?: @[];
    NSArray<NSString *> *loaders = version[@"loaders"] ?: @[];
    for (NSDictionary *dep in version[@"dependencies"] ?: @[]) {
        if (![dep isKindOfClass:NSDictionary.class]) {
            continue;
        }
        if (![dep[@"dependency_type"] isEqualToString:@"required"]) {
            continue;
        }
        NSString *depVersionId = dep[@"version_id"];
        if ([depVersionId isKindOfClass:NSString.class] && depVersionId.length > 0) {
            [self collectFilesForVersionID:depVersionId
                           visitedProjects:visitedProjects
                           visitedVersions:visitedVersions
                                      into:files];
            continue;
        }
        NSString *depProject = dep[@"project_id"];
        if (![depProject isKindOfClass:NSString.class] || depProject.length == 0) {
            continue;
        }
        if ([visitedProjects containsObject:depProject]) {
            continue;
        }
        NSDictionary *depVersion = [self bestVersionForProject:depProject
                                                  gameVersions:gameVersions
                                                       loaders:loaders
                                              visitedProjects:visitedProjects];
        if (!depVersion) {
            continue;
        }
        [self collectFilesForVersion:depVersion
                     visitedProjects:visitedProjects
                     visitedVersions:visitedVersions
                                into:files];
    }
}

// Find the newest version of a project that matches the game version and loader.
- (NSDictionary *)bestVersionForProject:(NSString *)projectId
                           gameVersions:(NSArray<NSString *> *)gameVersions
                                loaders:(NSArray<NSString *> *)loaders
                        visitedProjects:(NSMutableSet<NSString *> *)visitedProjects {
    if ([visitedProjects containsObject:projectId]) {
        return nil;
    }
    NSMutableDictionary *params = [NSMutableDictionary new];
    if (gameVersions.count > 0) {
        params[@"game_versions"] = [self JSONStringFromArray:gameVersions];
    }
    if (loaders.count > 0) {
        params[@"loaders"] = [self JSONStringFromArray:loaders];
    }
    NSArray *versions = [self getEndpoint:[NSString stringWithFormat:@"project/%@/version", projectId]
                                   params:params.count > 0 ? params : nil];
    if (![versions isKindOfClass:NSArray.class]) {
        return nil;
    }
    for (NSDictionary *version in versions) {
        if (![version isKindOfClass:NSDictionary.class]) {
            continue;
        }
        if ([version[@"files"] count] == 0) {
            continue;
        }
        NSArray *versionGames = version[@"game_versions"] ?: @[];
        NSArray *versionLoaders = version[@"loaders"] ?: @[];
        BOOL gameMatches = gameVersions.count == 0 || [versionGames firstObjectCommonWithArray:gameVersions] != nil;
        BOOL loaderMatches = loaders.count == 0 || [versionLoaders firstObjectCommonWithArray:loaders] != nil;
        if (gameMatches && loaderMatches) {
            return version;
        }
    }
    return nil;
}

- (NSString *)JSONStringFromArray:(NSArray *)array {
    NSData *data = [NSJSONSerialization dataWithJSONObject:array options:0 error:nil];
    if (!data) {
        return nil;
    }
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

#pragma mark - Modpack installation

- (void)downloader:(MinecraftResourceDownloadTask *)downloader submitDownloadTasksFromPackage:(NSString *)packagePath toPath:(NSString *)destPath {
    NSError *error;
    UZKArchive *archive = [[UZKArchive alloc] initWithPath:packagePath error:&error];
    if (error) {
        [downloader finishDownloadWithErrorString:[NSString stringWithFormat:@"Failed to open modpack package: %@", error.localizedDescription]];
        return;
    }

    NSData *indexData = [archive extractDataFromFile:@"modrinth.index.json" error:&error];
    NSDictionary* indexDict = [NSJSONSerialization JSONObjectWithData:indexData options:kNilOptions error:&error];
    if (error) {
        [downloader finishDownloadWithErrorString:[NSString stringWithFormat:@"Failed to parse modrinth.index.json: %@", error.localizedDescription]];
        return;
    }

    downloader.progress.totalUnitCount = [indexDict[@"files"] count];
    for (NSDictionary *indexFile in indexDict[@"files"]) {
/*
        if ([indexFile[@"downloads"] count] > 1) {
            [downloader finishDownloadWithErrorString:[NSString stringWithFormat:@"Unhandled multiple files download %@", indexFile[@"downloads"]]];
            return;
        }
*/
        NSString *url = [indexFile[@"downloads"] firstObject];
        NSString *sha = indexFile[@"hashes"][@"sha1"];
        NSString *path = [destPath stringByAppendingPathComponent:indexFile[@"path"]];
        NSUInteger size = [indexFile[@"fileSize"] unsignedLongLongValue];
        NSURLSessionDownloadTask *task = [downloader createDownloadTask:url size:size sha:sha altName:nil toPath:path];
        if (task) {
            [downloader.fileList addObject:indexFile[@"path"]];
            [task resume];
        } else if (!downloader.progress.cancelled) {
            downloader.progress.completedUnitCount++;
        } else {
            return; // cancelled
        }
    }

    [ModpackUtils archive:archive extractDirectory:@"overrides" toPath:destPath error:&error];
    if (error) {
        [downloader finishDownloadWithErrorString:[NSString stringWithFormat:@"Failed to extract overrides from modpack package: %@", error.localizedDescription]];
        return;
    }

    [ModpackUtils archive:archive extractDirectory:@"client-overrides" toPath:destPath error:&error];
    if (error) {
        [downloader finishDownloadWithErrorString:[NSString stringWithFormat:@"Failed to extract client-overrides from modpack package: %@", error.localizedDescription]];
        return;
    }

    // Delete package cache
    [NSFileManager.defaultManager removeItemAtPath:packagePath error:nil];

    // Download dependency client json (if available)
    NSDictionary<NSString *, NSString *> *depInfo = [ModpackUtils infoForDependencies:indexDict[@"dependencies"]];
    if (depInfo[@"json"]) {
        NSString *jsonPath = [NSString stringWithFormat:@"%1$s/versions/%2$@/%2$@.json", getenv("GAME_DIR"), depInfo[@"id"]];
        NSURLSessionDownloadTask *task = [downloader createDownloadTask:depInfo[@"json"] size:0 sha:nil altName:nil toPath:jsonPath];
        [task resume];
    }
    // TODO: automation for Forge

    // Create profile
    NSString *tmpIconPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"icon.png"];
    PLProfiles.current.profiles[indexDict[@"name"]] = @{
        @"gameDir": [NSString stringWithFormat:@"./custom_gamedir/%@", destPath.lastPathComponent],
        @"name": indexDict[@"name"],
        @"lastVersionId": depInfo[@"id"],
        @"icon": [NSString stringWithFormat:@"data:image/png;base64,%@",
            [[NSData dataWithContentsOfFile:tmpIconPath]
            base64EncodedStringWithOptions:0]]
    }.mutableCopy;
    PLProfiles.current.selectedProfileName = indexDict[@"name"];
}

@end
