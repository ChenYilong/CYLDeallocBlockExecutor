//
//  NSObject+CYLDeallocBlockExecutor.swift
//  v1.2.0
//  Created by 微博@iOS程序犭袁 ( http://weibo.com/luohanchenyilong/ ) on 15/12/27.
//  Copyright © 2015年 https://github.com/ChenYilong . All rights reserved.
//

import Foundation
import ObjectiveC

/// Dealloc task block definition.
///
/// - Parameters:
///   - owner: the object being deallocated (unretained — the original `__unsafe_unretained id`).
///            Do not store it or let it escape the callback.
///   - identifier: task identifier
public typealias CYLDeallocSelfCallback = (_ owner: Unmanaged<AnyObject>, _ identifier: UInt) -> Void

/// Dealloc block aligned with the lifecycle blocks: owner, identifier and info (`info.isDealloc` is true,
/// `info.timing` is `.end`). The owner is unretained for the same reason as in `CYLDeallocSelfCallback`.
public typealias CYLDeallocCallback = (_ owner: Unmanaged<AnyObject>, _ identifier: UInt, _ info: CYLLifecycleInfo) -> Void

/// The identifier no callback ever gets (`0`).
public let cylDeallocCallbackIllegalIdentifier: UInt = 0

/// Illegal identifier (1.3.0 name).
@available(*, deprecated, renamed: "cylDeallocCallbackIllegalIdentifier")
public let CYLDeallocCallbackIllegalIdentifier: UInt = cylDeallocCallbackIllegalIdentifier

/// Gives Objective-C the 1.3.0 constant `CYLDeallocCallbackIllegalIdentifier`: Swift cannot export a global, but an
/// enum case can carry that exact name. Swift code uses `cylDeallocCallbackIllegalIdentifier`.
@available(swift, obsoleted: 1.0, message: "Use cylDeallocCallbackIllegalIdentifier")
@objc public enum CYLDeallocCallbackLegacyConstant: UInt {
    @objc(CYLDeallocCallbackIllegalIdentifier) case illegal = 0
}

private var executorsKey: UInt8 = 0

// MARK: - NSObject extension

extension NSObject {

    /// Add dealloc callback to object.
    ///
    /// - Returns: The task identifier.
    @discardableResult
    public func cylWillDealloc(selfCallback: @escaping CYLDeallocSelfCallback) -> UInt {
        cylWillDealloc(callback: { owner, identifier, _ in selfCallback(owner, identifier) })
    }

    /// Add a dealloc callback with the same parameters as the lifecycle callbacks (owner, identifier, info).
    /// Shares the identifier sequence, the lock and the cancel API of `cylWillDealloc(selfCallback:)`.
    /// A block that is added while the object is being deallocated never runs. The same holds for a block added while
    /// `objc_removeAssociatedObjects` runs on the object.
    ///
    /// Limit: on an object whose references Core Foundation or libdispatch counts (a `CGImage`, `Timer`, `NSURL`,
    /// `InputStream`, many `NSString` and `NSNumber` objects, a `DispatchQueue`) the block must not use its owner:
    /// `takeUnretainedValue()` retains it, and retaining such an object while it is disposed of ends the process.
    /// Exception: a `CGDataProvider` goes away without the runtime removing its associated objects, so its blocks never run;
    /// put nothing on one.
    ///
    /// - Returns: The task identifier.
    @discardableResult
    public func cylWillDealloc(callback: @escaping CYLDeallocCallback) -> UInt {
        let (identifier, model) = cylMakeCallbackIdentifierAndModel()
        return model.addDeallocCallback(callback, identifier: identifier)
    }

    /// Add a dealloc callback that replaces the one added before under the same key, so a setter that runs many times
    /// (a theme property, an observer added when a value arrives) keeps exactly one block.
    ///
    /// - Returns: The task identifier.
    @discardableResult
    public func cylWillDealloc(key: String, callback: @escaping CYLDeallocCallback) -> UInt {
        let (identifier, model) = cylMakeCallbackIdentifierAndModel()
        return model.addDeallocCallback(callback, identifier: identifier, key: key)
    }

    /// Remove callback by identifier.
    ///
    /// - Returns: Remove success or not.
    @objc(cyl_cancelDeallocCallbackWithIdentifier:)
    @discardableResult
    public func cylCancelDeallocCallback(identifier: UInt) -> Bool {
        guard let model = cylCallbackModel(create: false) else { return false }
        return model.removeDeallocCallback(identifier: identifier)
    }

    /// Remove the dealloc callback added under `key`.
    ///
    /// - Returns: Whether a callback had this key.
    @discardableResult
    public func cylCancelDeallocCallback(key: String) -> Bool {
        guard let model = cylCallbackModel(create: false), let identifier = model.deallocIdentifier(key: key) else { return false }
        return model.removeDeallocCallback(identifier: identifier)
    }

    /// Remove all dealloc callbacks added without a key (every 1.3.0 callback); keyed callbacks belong to whoever holds
    /// the key (`cylCancelDeallocCallback(key:)`).
    @objc(cyl_cancelAllDeallocCallbacks)
    public func cylCancelAllDeallocCallbacks() {
        cylCallbackModel(create: false)?.removeAllDeallocCallbacks()
    }

    // MARK: 1.3.0 names

    /// 1.3.0 name of `cylWillDealloc(selfCallback:)`.
    @available(*, deprecated, renamed: "cylWillDealloc(selfCallback:)")
    @discardableResult
    public func cyl_willDealloc(selfCallback: @escaping CYLDeallocSelfCallback) -> UInt {
        cylWillDealloc(selfCallback: selfCallback)
    }

    /// 1.3.0 name of `cylCancelDeallocCallback(identifier:)`.
    @available(*, deprecated, renamed: "cylCancelDeallocCallback(identifier:)")
    @discardableResult
    public func cyl_cancelDeallocCallback(identifier: UInt) -> Bool {
        cylCancelDeallocCallback(identifier: identifier)
    }

    /// 1.3.0 name of `cylCancelAllDeallocCallbacks()`.
    @available(*, deprecated, renamed: "cylCancelAllDeallocCallbacks()")
    public func cyl_cancelAllDeallocCallbacks() {
        cylCancelAllDeallocCallbacks()
    }

    /// Limit: what such a block adds to its dying owner still stays at the address when the owner has only executors (and,
    /// with `cylWillDealloc` blocks too, in some launches), as does what an app's own associated object adds in its `deinit`
    /// after the library's cleanup.
    @available(*, deprecated, message: "Deprecated in 1.2.0. Use `cylWillDealloc(selfCallback:)` instead.")
    public func cyl_executeAtDealloc(_ block: @escaping CYLDeallocExecutorBlock) {
        cylAddDeallocExecutor(block)
    }

    fileprivate func cylAddDeallocExecutor(_ block: @escaping CYLDeallocExecutorBlock) {
        let executor = CYLDeallocExecutor(block: block)
        cylDeallocCallbackLock.lock(); defer { cylDeallocCallbackLock.unlock() }
        let executors: NSMutableArray
        if let existing = objc_getAssociatedObject(self, &executorsKey) as? NSMutableArray {
            executors = existing
        } else {
            executors = NSMutableArray()
            objc_setAssociatedObject(self, &executorsKey, executors, .OBJC_ASSOCIATION_RETAIN)
        }
        executors.add(executor)
    }
}

extension CYLDyingOwner {

    /// Drops the executors stored on the owner without running their blocks; only for the ones added during its teardown.
    /// True when there were any.
    func discardDeallocExecutors() -> Bool {
        guard let executors = associatedObject(&executorsKey) as? NSMutableArray else { return false }
        removeAssociatedObject(&executorsKey, .OBJC_ASSOCIATION_RETAIN)
        executors.forEach { ($0 as? CYLDeallocExecutor)?.discard() }
        return true
    }
}

// MARK: - Objective-C entry points (1.3.0 selectors)

/// The blocks of these selectors cannot use the Swift signatures (`Unmanaged` has no Objective-C form), and Objective-C
/// may pass `nil`, which 1.3.0 accepted. Swift callers use the members above.
extension NSObject {

    /// `-cyl_willDeallocWithSelfCallback:`. `owner` is being deallocated: do not keep it. A `nil` block returns `0`.
    /// Declare the parameter `__unsafe_unretained` when the owner can be of a type whose references Core Foundation or
    /// libdispatch counts (see `cylWillDealloc(callback:)`).
    @available(swift, obsoleted: 1.0, message: "Use cylWillDealloc(selfCallback:)")
    @objc(cyl_willDeallocWithSelfCallback:)
    @discardableResult
    public func cylObjCWillDealloc(selfCallback: (@convention(block) (AnyObject, UInt) -> Void)?) -> UInt {
        guard let selfCallback else { return cylDeallocCallbackIllegalIdentifier }
        // The block gets the owner as the pointer it is: handing it over as `AnyObject` would retain it (see `CYLDyingOwner`).
        typealias PointerBlock = @convention(block) (UnsafeRawPointer, UInt) -> Void
        let block = unsafeBitCast(selfCallback, to: PointerBlock.self)
        return cylWillDealloc(callback: { owner, identifier, _ in block(UnsafeRawPointer(owner.toOpaque()), identifier) })
    }

    /// `-cyl_executeAtDealloc:`. A `nil` block is ignored.
    @available(swift, obsoleted: 1.0, message: "Use cylWillDealloc(selfCallback:)")
    @objc(cyl_executeAtDealloc:)
    public func cylObjCExecuteAtDealloc(_ block: (() -> Void)?) {
        guard let block else { return }
        cylAddDeallocExecutor(block)
    }
}
