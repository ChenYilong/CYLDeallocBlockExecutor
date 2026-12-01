#import "ObjCConsumer.h"
@import CYLDeallocBlockExecutor;
@implementation ObjCConsumer
+ (BOOL)deallocBlockRuns {
    __block BOOL ran = NO;
    @autoreleasepool {
        NSObject *o = [NSObject new];
        [o cyl_willDeallocWithSelfCallback:^(__unsafe_unretained id owner, NSUInteger identifier) { ran = identifier != 0; }];
    }
    return ran;
}
@end
