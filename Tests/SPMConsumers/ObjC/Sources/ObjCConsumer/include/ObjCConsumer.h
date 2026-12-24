#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
@interface ObjCConsumer : NSObject
+ (BOOL)deallocBlockRuns;
+ (BOOL)weakObjectApiCompiles:(NSObject *)owner;
@end
NS_ASSUME_NONNULL_END
