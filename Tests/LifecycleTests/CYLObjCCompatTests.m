//  An Objective-C caller of the 1.3.0 API, so that CI fails when a selector disappears again.
//  Copyright © 2026 https://github.com/ChenYilong . All rights reserved.

#import "CYLObjCCompatTests.h"
#import "CYLDeallocBlockExecutor-Swift.h"

/// Holds a box in a `copy` property, as an app may.
@interface CYLBoxHolder : NSObject
@property (nonatomic, copy) CYLWeakObjectContainer *box;
@end
@implementation CYLBoxHolder
@end

NSDictionary<NSString *, NSNumber *> *CYLRunObjCCompatChecks(void) {
    NSMutableDictionary<NSString *, NSNumber *> *results = [NSMutableDictionary dictionary];
    __block NSUInteger runs = 0, cancelledRuns = 0, executeRuns = 0, executorRuns = 0, seenIdentifier = 0;
    __block uintptr_t seenOwner = 0;
    uintptr_t address = 0;
    NSUInteger first = 0, second = 0;
    BOOL cancelled = NO, cancelledZero = YES;
    @autoreleasepool {
        NSObject *object = [NSObject new];
        address = (uintptr_t)(__bridge void *)object;
        first = [object cyl_willDeallocWithSelfCallback:^(__unsafe_unretained id owner, NSUInteger identifier) {
            runs += 1;
            seenIdentifier = identifier;
            seenOwner = (uintptr_t)(__bridge void *)owner;
        }];
        second = [object cyl_willDeallocWithSelfCallback:^(__unsafe_unretained id owner, NSUInteger identifier) {
            cancelledRuns += 1;
        }];
        cancelled = [object cyl_cancelDeallocCallbackWithIdentifier:second];
        cancelledZero = [object cyl_cancelDeallocCallbackWithIdentifier:0];
        [object cyl_executeAtDealloc:^{ executeRuns += 1; }];
    }
    results[@"objc: willDealloc returns identifiers 1 and 2"] = @(first == 1 && second == 2);
    results[@"objc: dealloc block runs once with its identifier and owner"] = @(runs == 1 && seenIdentifier == first && seenOwner == address);
    results[@"objc: cancel by identifier, and identifier 0 is refused"] = @(cancelled && !cancelledZero && cancelledRuns == 0);
    results[@"objc: executeAtDealloc runs once"] = @(executeRuns == 1);

    // Without the 1.3.0 typedef a caller may write a strong `owner`: ARC then retains and releases the dying object.
    __block NSUInteger strongRuns = 0;
    __block BOOL strongOwnerUsable = NO;
    @autoreleasepool {
        NSObject *object = [NSObject new];
        uintptr_t strongAddress = (uintptr_t)(__bridge void *)object;
        [object cyl_willDeallocWithSelfCallback:^(id owner, NSUInteger identifier) {
            id kept = owner;
            strongRuns += 1;
            strongOwnerUsable = [kept class] == [NSObject class] && (uintptr_t)(__bridge void *)kept == strongAddress;
        }];
    }
    results[@"objc: a block with a strong owner runs once and can use it"] = @(strongRuns == 1 && strongOwnerUsable);
    results[@"objc: CYLDeallocCallbackIllegalIdentifier is 0"] = @(CYLDeallocCallbackIllegalIdentifier == 0);

    __block NSUInteger afterCancelAll = 0;
    @autoreleasepool {
        NSObject *object = [NSObject new];
        [object cyl_willDeallocWithSelfCallback:^(id owner, NSUInteger identifier) { afterCancelAll += 1; }];
        [object cyl_cancelAllDeallocCallbacks];
    }
    results[@"objc: cancelAll"] = @(afterCancelAll == 0);

    NSUInteger nilIdentifier = 1;
    @autoreleasepool {
        NSObject *object = [NSObject new];
        id nothing = nil;
        nilIdentifier = [object cyl_willDeallocWithSelfCallback:nothing];
        [object cyl_executeAtDealloc:nothing];
        CYLDeallocExecutor *empty = [[CYLDeallocExecutor alloc] initWithBlock:nothing];
        (void)empty;
    }
    results[@"objc: nil blocks are ignored"] = @(nilIdentifier == CYLDeallocCallbackIllegalIdentifier);

    @autoreleasepool {
        CYLDeallocExecutor *executor = [[CYLDeallocExecutor alloc] initWithBlock:^{ executorRuns += 1; }];
        (void)executor;
    }
    results[@"objc: CYLDeallocExecutor initWithBlock"] = @(executorRuns == 1);
    CYLWeakObjectContainer *box = nil;
    BOOL held = NO, byKey = NO;
    NSObject *holder = [NSObject new];
    @autoreleasepool {
        NSObject *target = [NSObject new];
        box = [[CYLWeakObjectContainer alloc] initWithTarget:target];
        [holder cyl_setWeakObject:target forKey:@"delegate"];
        held = box.target == target && box.isAlive && [box refersToObject:target] && ![box refersToObject:nil];
        byKey = [holder cyl_weakObjectForKey:@"delegate"] == target;
        target = nil;
    }
    results[@"objc: CYLWeakObjectContainer holds its target"] = @(held);
    results[@"objc: weak object by key"] = @(byKey);
    BOOL keyed = NO, copied = NO;
    @try {
        NSMutableDictionary *map = [NSMutableDictionary dictionary];
        map[box] = @1;
        keyed = [map[box] isEqual:@1];
        CYLBoxHolder *keeper = [CYLBoxHolder new];
        keeper.box = box;
        copied = keeper.box == box;
    } @catch (NSException *exception) {
        NSLog(@"%@", exception);
    }
    results[@"objc: CYLWeakObjectContainer is a dictionary key, also after its target is gone"] = @(keyed);
    results[@"objc: a copy property keeps the same container"] = @(copied);
    results[@"objc: both are empty once the target is gone"] =
        @(box.target == nil && !box.isAlive && ![box refersToObject:nil] && [holder cyl_weakObjectForKey:@"delegate"] == nil);
    return results;
}

void CYLAddCountedOwnerObjCBlocks(NSObject *owner, void (^ran)(void)) {
    [owner cyl_willDeallocWithSelfCallback:^(__unsafe_unretained id dying, NSUInteger identifier) {
        ran();
    }];
    [owner cyl_executeAtDealloc:^{ ran(); }];
}
