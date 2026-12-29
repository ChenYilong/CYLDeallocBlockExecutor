//
//  CYLJSBridgeSwizzle.swift
//  CYLJSBridge
//
//  Created by karos li on 2020/6/22.
//  Copyright © 2020 karosli. All rights reserved.
//

import Foundation
import ObjectiveC

func cylJSBridgeSwizzleMethod(_ originalCls: AnyClass, _ originalSelector: Selector, _ swizzledCls: AnyClass, _ swizzledSelector: Selector) {
    let originalMethod = class_getInstanceMethod(originalCls, originalSelector)
    // [EN] Without the swizzled method the Objective-C code did nothing: `class_addMethod` fails on a NULL IMP and
    //      `method_exchangeImplementations` ignores a NULL method.
    // [CN] 找不到 swizzled 方法时 Objective-C 代码什么也不做：`class_addMethod` 对 NULL IMP 失败，
    //      `method_exchangeImplementations` 忽略 NULL 方法。
    guard let swizzledMethod = class_getInstanceMethod(swizzledCls, swizzledSelector) else {
        return
    }

    let didAddMethod = class_addMethod(originalCls,
                                       originalSelector,
                                       method_getImplementation(swizzledMethod),
                                       method_getTypeEncoding(swizzledMethod))

    if didAddMethod {
        if let originalMethod = originalMethod {
            class_replaceMethod(originalCls,
                                swizzledSelector,
                                method_getImplementation(originalMethod),
                                method_getTypeEncoding(originalMethod))
        }
    } else if let originalMethod = originalMethod {
        method_exchangeImplementations(originalMethod, swizzledMethod)
    }
}
