//  Copyright © 2026 https://github.com/ChenYilong . All rights reserved.

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Calls the 1.3.0 Objective-C API. Each key is a check name; the value is whether it passed.
NSDictionary<NSString *, NSNumber *> *CYLRunObjCCompatChecks(void);

NS_ASSUME_NONNULL_END
