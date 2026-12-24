//
//  CYLWeakObjectContainer.swift
//  CYLDeallocBlockExecutor
//
//  Copyright © 2026 https://github.com/ChenYilong . All rights reserved.
//

import Foundation

/**
 * Holds one object weakly inside a box that can be stored strongly: in a property, an array, a dictionary, a block.
 *
 * `target` is the object, or nil once its deallocation began, as for any `weak` reference. That includes the dealloc blocks
 * that run during that deallocation. As with `weak`, the runtime traps when a container is made for an `NSObject` that is
 * already being deallocated, or for an object that refuses weak references (a `CGColorSpace` does); for an object of any
 * other Swift class that is being deallocated the container is empty.
 *
 * The box forwards nothing to the object. It is equal only to itself and its hash does not change, so it stays usable as a
 * set member or a dictionary key after the object is gone.
 */
public final class CYLWeakObjectContainer<T: AnyObject>: Hashable {

    /// The object, or nil once it is gone.
    public private(set) weak var target: T?

    public init(_ target: T) {
        self.target = target
    }

    /// True while `target` is an object.
    public var isAlive: Bool { target != nil }

    /// True when the box holds `other` (by identity); false once the object is gone, and for nil.
    public func refersTo(_ other: AnyObject?) -> Bool {
        guard let other else { return false }
        return target === other
    }

    public static func == (lhs: CYLWeakObjectContainer, rhs: CYLWeakObjectContainer) -> Bool {
        lhs === rhs
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(ObjectIdentifier(self))
    }
}

/// `CYLWeakObjectContainer` for Objective-C, which cannot use a generic class. Equality and hash are those of `NSObject`:
/// by identity. A copy is the box itself, so it can be a dictionary key and the value of a `copy` property.
@available(swift, deprecated: 5.0, message: "Use CYLWeakObjectContainer<T>")
@objc(CYLWeakObjectContainer)
public final class CYLObjCWeakObjectContainer: NSObject, NSCopying {

    @objc public private(set) weak var target: AnyObject?

    @objc(initWithTarget:)
    public init(target: AnyObject) {
        self.target = target
        super.init()
    }

    @objc public var isAlive: Bool { target != nil }

    public func copy(with _: NSZone? = nil) -> Any { self }

    @objc(refersToObject:)
    public func refersTo(_ other: AnyObject?) -> Bool {
        guard let other else { return false }
        return target === other
    }
}

extension NSObject {

    /// Stores `object` under `key` without keeping it alive (a delegate, a parent, a partner object); nil removes the key.
    /// The keys of an object are its own, and they are forgotten when it is deallocated, after its dealloc blocks (a web
    /// page also forgets them when it is left). `object` must not be in deallocation, as for any `weak` reference.
    ///
    /// Limit: a key can stay at the address when a `cyl_executeAtDealloc` block or an app's own associated object in its
    /// `deinit` sets it on its dying owner, or the `deinit` of a stored property does while the owner has no associated
    /// object yet. A later object there reads it, and its own dealloc blocks may never run.
    ///
    /// Limit: put no weak key, block or forward on an object whose references Core Foundation or libdispatch counts: a
    /// `CGImage`, but also a `Timer`, `NSURL`, `InputStream`, many `NSString` and `NSNumber` objects, or a
    /// `DispatchQueue`. The process ends when that object is released, also after the key or block was removed.
    @objc(cyl_setWeakObject:forKey:)
    public func cylSetWeakObject(_ object: AnyObject?, forKey key: String) {
        guard let object else {
            cylCallbackModel(create: false)?.setWeakObject(nil, key: key)
            return
        }
        cylCallbackModel(create: true)?.setWeakObject(CYLWeakObjectContainer<AnyObject>(object), key: key)
    }

    /// The object stored under `key`; nil when there is none or it is gone. Inside the dealloc blocks that run while the
    /// receiver is being deallocated it is nil: its associated objects are being removed then. The blocks of a web page or
    /// scope that is left run while it is alive and do read its keys.
    @objc(cyl_weakObjectForKey:)
    public func cylWeakObject(forKey key: String) -> AnyObject? {
        cylCallbackModel(create: false)?.weakObject(key: key)
    }
}
