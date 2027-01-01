#import <UIKit/UIKit.h>

#import "ModUtils.h"
#import "PLProfiles.h"
#import "ProfileExport.h"
#import "utils.h"

#include <stdint.h>

// Small ZIP writer (stored entries, no compression) used for backups and .mrpack files

static uint32_t PLCRC32Table[256];
static dispatch_once_t PLCRC32Once;

static void PLCRC32Init(void) {
    dispatch_once(&PLCRC32Once, ^{
        for (uint32_t i = 0; i < 256; i++) {
            uint32_t c = i;
            for (int k = 0; k < 8; k++) {
                c = (c & 1) ? (0xEDB88320u ^ (c >> 1)) : (c >> 1);
            }
            PLCRC32Table[i] = c;
        }
    });
}

static uint32_t PLCRC32Update(uint32_t crc, const uint8_t *buffer, NSUInteger length) {
    crc = ~crc;
    for (NSUInteger i = 0; i < length; i++) {
        crc = PLCRC32Table[(crc ^ buffer[i]) & 0xFF] ^ (crc >> 8);
    }
    return ~crc;
}

static void PLAppendU16(NSMutableData *data, uint16_t value) {
    uint8_t bytes[2] = { (uint8_t)(value & 0xFF), (uint8_t)((value >> 8) & 0xFF) };
    [data appendBytes:bytes length:sizeof(bytes)];
}

static void PLAppendU32(NSMutableData *data, uint32_t value) {
    uint8_t bytes[4] = {
        (uint8_t)(value & 0xFF),
        (uint8_t)((value >> 8) & 0xFF),
        (uint8_t)((value >> 16) & 0xFF),
        (uint8_t)((value >> 24) & 0xFF)
    };
    [data appendBytes:bytes length:sizeof(bytes)];
}

static NSError *PLExportError(NSString *message) {
    return [NSError errorWithDomain:@"ProfileExport" code:1
        userInfo:@{NSLocalizedDescriptionKey: message ?: @"Unknown error"}];
}

@interface PLZipWriter : NSObject
- (instancetype)initWithPath:(NSString *)path;
- (BOOL)addData:(NSData *)data entryName:(NSString *)entryName error:(NSError **)error;
- (BOOL)addFileAtPath:(NSString *)filePath entryName:(NSString *)entryName error:(NSError **)error;
- (BOOL)finishWithError:(NSError **)error;
@end

@implementation PLZipWriter {
    NSFileHandle *_handle;
    NSMutableData *_central;
    uint32_t _offset;
    NSUInteger _count;
}

- (instancetype)initWithPath:(NSString *)path {
    self = [super init];
    if (!self) return nil;
    [NSFileManager.defaultManager removeItemAtPath:path error:nil];
    if (![NSFileManager.defaultManager createFileAtPath:path contents:nil attributes:nil]) {
        return nil;
    }
    _handle = [NSFileHandle fileHandleForWritingAtPath:path];
    if (!_handle) {
        return nil;
    }
    _central = [NSMutableData new];
    _offset = 0;
    _count = 0;
    return self;
}

- (void)addCentralRecordForName:(NSString *)name crc:(uint32_t)crc size:(uint32_t)size offset:(uint32_t)offset flags:(uint16_t)flags {
    NSData *nameData = [name dataUsingEncoding:NSUTF8StringEncoding];
    PLAppendU32(_central, 0x02014b50);
    PLAppendU16(_central, 20);
    PLAppendU16(_central, 20);
    PLAppendU16(_central, flags);
    PLAppendU16(_central, 0);
    PLAppendU16(_central, 0);
    PLAppendU16(_central, 0x21);
    PLAppendU32(_central, crc);
    PLAppendU32(_central, size);
    PLAppendU32(_central, size);
    PLAppendU16(_central, (uint16_t)nameData.length);
    PLAppendU16(_central, 0);
    PLAppendU16(_central, 0);
    PLAppendU16(_central, 0);
    PLAppendU16(_central, 0);
    PLAppendU32(_central, 0);
    PLAppendU32(_central, offset);
    [_central appendData:nameData];
    _count++;
}

- (NSMutableData *)localHeaderForName:(NSString *)name crc:(uint32_t)crc size:(uint32_t)size flags:(uint16_t)flags {
    NSData *nameData = [name dataUsingEncoding:NSUTF8StringEncoding];
    NSMutableData *header = [NSMutableData new];
    PLAppendU32(header, 0x04034b50);
    PLAppendU16(header, 20);
    PLAppendU16(header, flags);
    PLAppendU16(header, 0);
    PLAppendU16(header, 0);
    PLAppendU16(header, 0x21);
    PLAppendU32(header, crc);
    PLAppendU32(header, size);
    PLAppendU32(header, size);
    PLAppendU16(header, (uint16_t)nameData.length);
    PLAppendU16(header, 0);
    [header appendData:nameData];
    return header;
}

- (BOOL)addData:(NSData *)data entryName:(NSString *)entryName error:(NSError **)error {
    PLCRC32Init();
    uint32_t crc = PLCRC32Update(0, data.bytes, data.length);
    NSMutableData *header = [self localHeaderForName:entryName crc:crc size:(uint32_t)data.length flags:0x0800];
    uint32_t localOffset = _offset;
    [_handle writeData:header];
    [_handle writeData:data];
    _offset += (uint32_t)header.length + (uint32_t)data.length;
    [self addCentralRecordForName:entryName crc:crc size:(uint32_t)data.length offset:localOffset flags:0x0800];
    return YES;
}

- (BOOL)addFileAtPath:(NSString *)filePath entryName:(NSString *)entryName error:(NSError **)error {
    PLCRC32Init();
    NSError *readError = nil;
    NSFileHandle *reader = [NSFileHandle fileHandleForReadingAtPath:filePath];
    if (!reader) {
        if (error) *error = PLExportError([NSString stringWithFormat:@"Cannot read file: %@", filePath]);
        return NO;
    }
    uint32_t crc = 0;
    uint64_t total = 0;
    NSData *chunk;
    while ((chunk = [reader readDataOfLength:64 * 1024]).length > 0) {
        crc = PLCRC32Update(crc, chunk.bytes, chunk.length);
        total += chunk.length;
    }
    [reader closeFile];
    if (total > 0xFFFFFFFFull) {
        if (error) *error = PLExportError([NSString stringWithFormat:@"File is too large: %@", filePath]);
        return NO;
    }
    (void)readError;
    NSMutableData *header = [self localHeaderForName:entryName crc:crc size:(uint32_t)total flags:0x0800];
    uint32_t localOffset = _offset;
    [_handle writeData:header];
    NSFileHandle *reader2 = [NSFileHandle fileHandleForReadingAtPath:filePath];
    if (!reader2) {
        if (error) *error = PLExportError([NSString stringWithFormat:@"Cannot read file: %@", filePath]);
        return NO;
    }
    while ((chunk = [reader2 readDataOfLength:64 * 1024]).length > 0) {
        [_handle writeData:chunk];
    }
    [reader2 closeFile];
    _offset += (uint32_t)header.length + (uint32_t)total;
    [self addCentralRecordForName:entryName crc:crc size:(uint32_t)total offset:localOffset flags:0x0800];
    return YES;
}

- (BOOL)finishWithError:(NSError **)error {
    if (!_handle) {
        if (error) *error = PLExportError(@"The archive is already closed.");
        return NO;
    }
    uint32_t centralOffset = _offset;
    uint32_t centralSize = (uint32_t)_central.length;
    [_handle writeData:_central];
    NSMutableData *end = [NSMutableData new];
    PLAppendU32(end, 0x06054b50);
    PLAppendU16(end, 0);
    PLAppendU16(end, 0);
    PLAppendU16(end, (uint16_t)MIN(_count, 0xFFFF));
    PLAppendU16(end, (uint16_t)MIN(_count, 0xFFFF));
    PLAppendU32(end, centralSize);
    PLAppendU32(end, centralOffset);
    PLAppendU16(end, 0);
    [_handle writeData:end];
    [_handle closeFile];
    _handle = nil;
    return YES;
}

@end

@implementation ProfileExport

+ (NSString *)sanitizeName:(NSString *)name {
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:
        @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-"];
    NSMutableString *clean = [NSMutableString new];
    for (NSUInteger i = 0; i < name.length; i++) {
        unichar c = [name characterAtIndex:i];
        if ([allowed characterIsMember:c]) {
            [clean appendFormat:@"%C", c];
        } else if (clean.length > 0 && ![clean hasSuffix:@"-"]) {
            [clean appendString:@"-"];
        }
    }
    while ([clean hasSuffix:@"-"]) {
        [clean deleteCharactersInRange:NSMakeRange(clean.length - 1, 1)];
    }
    return clean.length > 0 ? clean : @"profile";
}

+ (NSString *)suggestedModpackFileNameForProfile:(NSString *)profileName {
    return [NSString stringWithFormat:@"%@-%@.mrpack", [self sanitizeName:profileName], PLShortDateString()];
}

+ (NSString *)suggestedBackupFileNameForProfile:(NSString *)profileName {
    return [NSString stringWithFormat:@"%@-backup-%@.zip", [self sanitizeName:profileName], PLShortDateString()];
}

+ (BOOL)addDirectory:(NSString *)dir toWriter:(PLZipWriter *)writer prefix:(NSString *)prefix error:(NSError **)error {
    NSFileManager *fm = NSFileManager.defaultManager;
    BOOL isDir = NO;
    if (![fm fileExistsAtPath:dir isDirectory:&isDir] || !isDir) {
        return YES;
    }
    NSArray<NSString *> *items = [fm contentsOfDirectoryAtPath:dir error:nil];
    for (NSString *item in items) {
        if ([item hasPrefix:@"."]) {
            continue;
        }
        NSString *fullPath = [dir stringByAppendingPathComponent:item];
        NSString *entryName = [prefix stringByAppendingPathComponent:item];
        BOOL itemIsDir = NO;
        [fm fileExistsAtPath:fullPath isDirectory:&itemIsDir];
        if (itemIsDir) {
            if (![self addDirectory:fullPath toWriter:writer prefix:entryName error:error]) {
                return NO;
            }
        } else {
            if (![writer addFileAtPath:fullPath entryName:entryName error:error]) {
                return NO;
            }
        }
    }
    return YES;
}

+ (NSString *)minecraftVersionForProfile:(NSMutableDictionary *)profile {
    NSString *lastVersionId = profile[@"lastVersionId"];
    NSString *mcVersion = nil;
    PLDetectGameVersion(lastVersionId, &mcVersion, NULL);
    if (mcVersion.length > 0) {
        return mcVersion;
    }
    // Try the inherited version from the version json
    NSString *jsonPath = [NSString stringWithFormat:@"%s/versions/%2$@/%2$@.json", getenv("GAME_DIR"), lastVersionId ?: @""];
    NSDictionary *json = parseJSONFromFile(jsonPath);
    if ([json isKindOfClass:NSDictionary.class] && json[@"inheritsFrom"]) {
        PLDetectGameVersion(json[@"inheritsFrom"], &mcVersion, NULL);
    }
    return mcVersion.length > 0 ? mcVersion : @"1.21.1";
}

+ (BOOL)exportModpackForProfile:(NSString *)profileName toPath:(NSString *)zipPath error:(NSError **)error {
    [PLProfiles updateCurrent];
    NSMutableDictionary *profile = [PLProfiles current].profiles[profileName];
    if (!profile) {
        if (error) *error = PLExportError([NSString stringWithFormat:@"Profile \"%@\" does not exist.", profileName]);
        return NO;
    }
    NSString *instancePath = PLInstancePathForProfile(profileName);
    if (!instancePath) {
        if (error) *error = PLExportError(@"Cannot find the instance folder.");
        return NO;
    }

    NSString *lastVersionId = profile[@"lastVersionId"] ?: @"";
    NSString *mcVersion = nil;
    NSString *loader = nil;
    PLDetectGameVersion(lastVersionId, &mcVersion, &loader);
    if (mcVersion.length == 0) {
        mcVersion = [self minecraftVersionForProfile:profile];
    }

    NSArray<NSString *> *parts = [lastVersionId componentsSeparatedByString:@"-"];
    NSString *loaderVersion = nil;
    if ([loader isEqualToString:@"fabric"] || [loader isEqualToString:@"quilt"]) {
        if (parts.count >= 4) loaderVersion = parts[2];
    } else if ([loader isEqualToString:@"forge"]) {
        if (parts.count >= 3) loaderVersion = parts[2];
    } else if ([loader isEqualToString:@"neoforge"]) {
        if (parts.count >= 2) loaderVersion = parts[1];
    }

    NSMutableDictionary *dependencies = [NSMutableDictionary new];
    dependencies[@"minecraft"] = mcVersion;
    if (loaderVersion.length > 0) {
        NSString *loaderKey = nil;
        if ([loader isEqualToString:@"fabric"]) loaderKey = @"fabric-loader";
        else if ([loader isEqualToString:@"quilt"]) loaderKey = @"quilt-loader";
        else if ([loader isEqualToString:@"forge"]) loaderKey = @"forge";
        else if ([loader isEqualToString:@"neoforge"]) loaderKey = @"neoforge";
        if (loaderKey) dependencies[loaderKey] = loaderVersion;
    }

    NSString *versionId = [self sanitizeName:[NSString stringWithFormat:@"%@-%@", profileName, PLShortDateString()]];
    NSDictionary *index = @{
        @"formatVersion": @(1),
        @"game": @"minecraft",
        @"versionId": versionId,
        @"name": profileName ?: @"Modpack",
        @"files": @[],
        @"dependencies": dependencies
    };
    NSError *jsonError = nil;
    NSData *indexData = [NSJSONSerialization dataWithJSONObject:index options:NSJSONWritingPrettyPrinted error:&jsonError];
    if (!indexData) {
        if (error) *error = jsonError;
        return NO;
    }

    PLZipWriter *writer = [[PLZipWriter alloc] initWithPath:zipPath];
    if (!writer) {
        if (error) *error = PLExportError([NSString stringWithFormat:@"Cannot write file: %@", zipPath]);
        return NO;
    }
    if (![writer addData:indexData entryName:@"modrinth.index.json" error:error]) {
        return NO;
    }

    NSFileManager *fm = NSFileManager.defaultManager;
    NSArray<NSString *> *dirs = @[@"mods", @"config", @"resourcepacks", @"shaderpacks"];
    for (NSString *dir in dirs) {
        NSString *source = [instancePath stringByAppendingPathComponent:dir];
        NSString *prefix = [@"overrides" stringByAppendingPathComponent:dir];
        if (![self addDirectory:source toWriter:writer prefix:prefix error:error]) {
            return NO;
        }
    }
    NSString *optionsPath = [instancePath stringByAppendingPathComponent:@"options.txt"];
    if ([fm fileExistsAtPath:optionsPath]) {
        if (![writer addFileAtPath:optionsPath entryName:@"overrides/options.txt" error:error]) {
            return NO;
        }
    }

    return [writer finishWithError:error];
}

+ (BOOL)backupProfile:(NSString *)profileName toPath:(NSString *)zipPath error:(NSError **)error {
    [PLProfiles updateCurrent];
    if (![PLProfiles current].profiles[profileName]) {
        if (error) *error = PLExportError([NSString stringWithFormat:@"Profile \"%@\" does not exist.", profileName]);
        return NO;
    }
    NSString *instancePath = PLInstancePathForProfile(profileName);
    if (!instancePath) {
        if (error) *error = PLExportError(@"Cannot find the instance folder.");
        return NO;
    }
    PLZipWriter *writer = [[PLZipWriter alloc] initWithPath:zipPath];
    if (!writer) {
        if (error) *error = PLExportError([NSString stringWithFormat:@"Cannot write file: %@", zipPath]);
        return NO;
    }

    NSFileManager *fm = NSFileManager.defaultManager;
    NSArray<NSString *> *dirs = @[@"mods", @"config", @"saves", @"resourcepacks", @"shaderpacks",
        @"screenshots", @"schematics", @"journeymap", @"xaero"];
    for (NSString *dir in dirs) {
        NSString *source = [instancePath stringByAppendingPathComponent:dir];
        if (![self addDirectory:source toWriter:writer prefix:dir error:error]) {
            return NO;
        }
    }
    NSArray<NSString *> *files = @[@"options.txt", @"servers.dat", @"servers.dat_old", @"realms_persistence.json"];
    for (NSString *file in files) {
        NSString *source = [instancePath stringByAppendingPathComponent:file];
        if ([fm fileExistsAtPath:source]) {
            if (![writer addFileAtPath:source entryName:file error:error]) {
                return NO;
            }
        }
    }
    return [writer finishWithError:error];
}

@end
