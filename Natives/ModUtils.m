#import <UIKit/UIKit.h>
#import <SystemConfiguration/SystemConfiguration.h>
#import <TargetConditionals.h>

#import <CommonCrypto/CommonDigest.h>
#include <stdint.h>

#import "LauncherPreferences.h"
#import "ModUtils.h"
#import "PLProfiles.h"
#import "utils.h"

NSString *PLInstancePathForProfile(NSString *profileName) {
    if (![profileName isKindOfClass:NSString.class] || profileName.length == 0) {
        return nil;
    }
    NSMutableDictionary *profile = [PLProfiles current].profiles[profileName];
    if (!profile) {
        return nil;
    }
    id gameDir = [PLProfiles profile:profile resolveKey:@"gameDir"];
    if (![gameDir isKindOfClass:NSString.class] || [(NSString *)gameDir length] == 0) {
        gameDir = @".";
    }
    NSString *path = [NSString stringWithFormat:@"%s/instances/%@/%@",
        getenv("AME_HOME"), getPrefObject(@"general.game_directory"), gameDir];
    return path.stringByStandardizingPath;
}

NSString *PLModsPathForProfile(NSString *profileName) {
    NSString *instancePath = PLInstancePathForProfile(profileName);
    return instancePath ? [instancePath stringByAppendingPathComponent:@"mods"] : nil;
}

void PLDetectGameVersion(NSString *lastVersionId, NSString **outMcVersion, NSString **outLoader) {
    NSString *s = [lastVersionId isKindOfClass:NSString.class] ? lastVersionId : @"";
    NSString *lower = s.lowercaseString;
    NSString *loader = nil;
    NSString *mc = nil;
    NSArray<NSString *> *parts = [s componentsSeparatedByString:@"-"];

    if ([lower containsString:@"fabric"]) {
        loader = @"fabric";
        if (parts.count >= 4) {
            mc = parts.lastObject;
        }
    } else if ([lower containsString:@"quilt"]) {
        loader = @"quilt";
        if (parts.count >= 4) {
            mc = parts.lastObject;
        }
    } else if ([lower containsString:@"neoforge"]) {
        loader = @"neoforge";
        if (parts.count >= 2) {
            NSArray<NSString *> *nums = [parts[1] componentsSeparatedByString:@"."];
            if (nums.count >= 2) {
                // NeoForge uses the Minecraft minor version in its own version,
                // for example 21.1.66 for Minecraft 1.21.1.
                if (nums[0].integerValue <= 21) {
                    mc = [NSString stringWithFormat:@"1.%@.%@", nums[0], nums[1]];
                } else {
                    mc = [NSString stringWithFormat:@"%@.%@", nums[0], nums[1]];
                }
            }
        }
    } else if ([lower containsString:@"forge"]) {
        loader = @"forge";
        if (parts.count >= 1) {
            mc = parts.firstObject;
        }
    } else {
        mc = s;
    }

    if ([mc isKindOfClass:NSString.class] && ([mc rangeOfString:@"."].location == NSNotFound)) {
        mc = nil;
    }
    if (outMcVersion) *outMcVersion = mc;
    if (outLoader) *outLoader = loader;
}

NSString *PLSHA1OfFile(NSString *path) {
    NSInputStream *stream = [NSInputStream inputStreamWithFileAtPath:path];
    if (!stream) {
        return nil;
    }
    [stream open];
    CC_SHA1_CTX ctx;
    CC_SHA1_Init(&ctx);
    uint8_t buffer[64 * 1024];
    NSInteger bytesRead;
    while ((bytesRead = [stream read:buffer maxLength:sizeof(buffer)]) > 0) {
        CC_SHA1_Update(&ctx, buffer, (CC_LONG)bytesRead);
    }
    BOOL failed = bytesRead < 0;
    [stream close];
    if (failed) {
        return nil;
    }
    unsigned char digest[CC_SHA1_DIGEST_LENGTH];
    CC_SHA1_Final(digest, &ctx);
    NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA1_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_SHA1_DIGEST_LENGTH; i++) {
        [hex appendFormat:@"%02x", digest[i]];
    }
    return hex;
}

BOOL PLIsUsingCellular(void) {
#if TARGET_OS_IOS
    SCNetworkReachabilityRef reachability = SCNetworkReachabilityCreateWithName(NULL, "api.modrinth.com");
    if (!reachability) {
        return NO;
    }
    SCNetworkReachabilityFlags flags = 0;
    BOOL gotFlags = SCNetworkReachabilityGetFlags(reachability, &flags);
    CFRelease(reachability);
    if (!gotFlags) {
        return NO;
    }
    return (flags & kSCNetworkReachabilityFlagsIsWWAN) != 0 && (flags & kSCNetworkReachabilityFlagsReachable) != 0;
#else
    return NO;
#endif
}

NSString *PLShortDateString(void) {
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.dateFormat = @"yyyy-MM-dd-HHmm";
    return [formatter stringFromDate:NSDate.date];
}

NSString *PLBuildCrashLogReport(void) {
    NSMutableString *report = [NSMutableString new];
    NSDictionary *info = NSBundle.mainBundle.infoDictionary;
    [report appendFormat:@"Hayborn %@ (%@)\n",
        info[@"CFBundleShortVersionString"] ?: @"?",
        info[@"CFBundleVersion"] ?: @"?"];
    UIDevice *device = UIDevice.currentDevice;
    [report appendFormat:@"Device: %@\n", device.model];
    [report appendFormat:@"System: %@ %@\n", device.systemName, device.systemVersion];
    [report appendFormat:@"Renderer: %@\n", getPrefObject(@"video.renderer") ?: @"?"];
    [report appendFormat:@"Profile: %@\n", [PLProfiles current].selectedProfileName ?: @"?"];

    NSString *home = @(getenv("AME_HOME"));
    NSString *logPath = [home stringByAppendingPathComponent:@"latestlog.txt"];
    NSString *log = [NSString stringWithContentsOfFile:logPath encoding:NSUTF8StringEncoding error:nil];
    if (log.length == 0) {
        logPath = [home stringByAppendingPathComponent:@"latestlog.old.txt"];
        log = [NSString stringWithContentsOfFile:logPath encoding:NSUTF8StringEncoding error:nil];
    }
    if (log.length == 0) {
        [report appendString:@"\nNo log file was found.\n"];
        return report;
    }

    NSArray<NSString *> *lines = [log componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet];
    NSUInteger maxLines = 200;
    NSUInteger start = lines.count > maxLines ? lines.count - maxLines : 0;
    [report appendFormat:@"\n----- %@ (last %lu lines) -----\n", logPath.lastPathComponent, (unsigned long)MIN(lines.count, maxLines)];
    for (NSUInteger i = start; i < lines.count; i++) {
        [report appendFormat:@"%@\n", lines[i]];
    }
    return report;
}
