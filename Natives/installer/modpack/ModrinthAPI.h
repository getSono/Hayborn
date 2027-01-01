#import <Foundation/Foundation.h>
#import "ModpackAPI.h"

@interface ModrinthAPI : ModpackAPI

- (NSDictionary *)getProjectById:(NSString *)projectId;
- (NSDictionary *)getVersionById:(NSString *)versionId;
- (NSDictionary *)getVersionFileBySHA1:(NSString *)sha1;
- (NSArray<NSDictionary *> *)versionsForProject:(NSString *)projectId mcVersion:(NSString *)mcVersion loader:(NSString *)loader;

@end
