#import <Foundation/Foundation.h>

NSString *PLInstancePathForProfile(NSString *profileName);
NSString *PLModsPathForProfile(NSString *profileName);
void PLDetectGameVersion(NSString *lastVersionId, NSString **outMcVersion, NSString **outLoader);
NSString *PLSHA1OfFile(NSString *path);
BOOL PLIsUsingCellular(void);
NSString *PLShortDateString(void);
NSString *PLBuildCrashLogReport(void);
