//
//  CYLJSBridgeMacro.swift
//  CYLJSBridge
//
//  Created by karos li on 2020/5/27.
//  Copyright © 2020 karosli. All rights reserved.
//

import Foundation

// [EN] `CYLJS_LOCK(lock)` / `CYLJS_UNLOCK(lock)` have no Swift form: call `lock.wait()` / `lock.signal()` on the same
//      `DispatchSemaphore` inline.
// [CN] `CYLJS_LOCK(lock)` / `CYLJS_UNLOCK(lock)` 在 Swift 中没有对应的宏：直接对同一个 `DispatchSemaphore` 调用
//      `lock.wait()` / `lock.signal()`。

// [EN] `CYLJS_SAFE_DISPATCH_ASYNC_MAIN(block)`: runs the block inline when already on the main thread, otherwise
//      dispatches it asynchronously to the main queue.
// [CN] `CYLJS_SAFE_DISPATCH_ASYNC_MAIN(block)`：已在主线程时直接执行 block，否则异步派发到主队列。
func cylSafeDispatchAsyncMain(_ block: @escaping () -> Void) {
    if Thread.isMainThread {
        block()
    } else {
        DispatchQueue.main.async(execute: block)
    }
}
