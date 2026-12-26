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
+ (BOOL)weakObjectApiCompiles:(NSObject *)owner {
    CYLWeakObjectContainer *box = [[CYLWeakObjectContainer alloc] initWithTarget:owner];
    [owner cyl_setWeakObject:owner forKey:@"self"];
    return box.isAlive && [box refersToObject:[owner cyl_weakObjectForKey:@"self"]] && box.target == owner;
}
@end
