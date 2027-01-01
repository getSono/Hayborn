#import <Foundation/Foundation.h>

@interface ProfileExport : NSObject

+ (BOOL)exportModpackForProfile:(NSString *)profileName toPath:(NSString *)zipPath error:(NSError **)error;
+ (BOOL)backupProfile:(NSString *)profileName toPath:(NSString *)zipPath error:(NSError **)error;
+ (NSString *)suggestedModpackFileNameForProfile:(NSString *)profileName;
+ (NSString *)suggestedBackupFileNameForProfile:(NSString *)profileName;

@end
