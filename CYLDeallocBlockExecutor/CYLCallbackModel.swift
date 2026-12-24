//
//  CYLCallbackModel.swift
//  CYLDeallocBlockExecutor
//
//  Copyright © 2026 https://github.com/ChenYilong . All rights reserved.
//

import Foundation
import ObjectiveC

/**
 * The lock of the dealloc API, shared by the lifecycle API: it guards creating an object's callback model and handing out
 * its identifiers, so dealloc blocks and lifecycle blocks of one object share one identifier sequence.
 */
let cylDeallocCallbackLock = NSRecursiveLock()

private var cylCallbackModelKey: UInt8 = 0
private var cylGlobalIdentifierKey: UInt8 = 0

// MARK: - An owner that is going away

/**
 * The owner while it is being deallocated, only ever as a raw pointer. Swift retains what it handles as an object, and Core
 * Foundation and libdispatch end the process when one of their objects (a `Timer`, `NSURL`, `CGImage`, `DispatchQueue`) is
 * retained while it is disposed of. The functions are the public ones of the runtime, typed to take the pointer.
 */
struct CYLDyingOwner {
    let pointer: UnsafeRawPointer

    private typealias Get = @convention(c) (UnsafeRawPointer, UnsafeRawPointer) -> Unmanaged<AnyObject>?
    private typealias Set = @convention(c) (UnsafeRawPointer, UnsafeRawPointer, UnsafeRawPointer?, objc_AssociationPolicy) -> Void
    private typealias ClassOfObject = @convention(c) (UnsafeRawPointer) -> AnyClass
    private typealias ClassMessage = @convention(c) (UnsafeRawPointer, Selector) -> AnyClass

    private static let get: Get = {
        let function: @convention(c) (Any, UnsafeRawPointer) -> Any? = objc_getAssociatedObject
        return unsafeBitCast(function, to: Get.self)
    }()
    private static let set: Set = {
        let function: @convention(c) (Any, UnsafeRawPointer, Any?, objc_AssociationPolicy) -> Void = objc_setAssociatedObject
        return unsafeBitCast(function, to: Set.self)
    }()
    private static let classOfObject: ClassOfObject = {
        let function: @convention(c) (Any?) -> AnyClass? = object_getClass
        return unsafeBitCast(function, to: ClassOfObject.self)
    }()

    init(_ owner: Unmanaged<AnyObject>) { pointer = UnsafeRawPointer(owner.toOpaque()) }

    func associatedObject(_ key: UnsafeRawPointer) -> AnyObject? {
        Self.get(pointer, key)?.takeUnretainedValue()
    }

    func removeAssociatedObject(_ key: UnsafeRawPointer, _ policy: objc_AssociationPolicy) {
        Self.set(pointer, key, nil, policy)
    }

    /// The text of `CYLLifecycleLog.describe` for this owner: its `-class` (which KVO keeps as the original one) and the hash of
    /// its `ObjectIdentifier`, which is the address and nothing else, so it can be made from the pointer.
    var description: String {
        let message = NSSelectorFromString("class")
        let implementation = class_getMethodImplementation(Self.classOfObject(pointer), message)
        let name: AnyClass = implementation.map { unsafeBitCast($0, to: ClassMessage.self)(pointer, message) } ?? Self.classOfObject(pointer)
        let identifier = unsafeBitCast(pointer, to: ObjectIdentifier.self)
        return "\(name)@\(String(UInt(bitPattern: identifier.hashValue), radix: 16))"
    }

    /// The owner's associations are already being removed when its blocks run, so what one of them adds to the owner is
    /// stored anew and nothing would ever remove it: an object allocated at this address later would find it. Such blocks
    /// never run; they and the identifier sequence are dropped here.
    fileprivate func discardAdditionsOfTeardown() {
        // Releasing what was added can add again (a captured object's `deinit`), so look until nothing is left.
        while true {
            let anchor = associatedObject(&cylCallbackModelKey) as? CYLCallbackAnchor
            let hasExecutors = discardDeallocExecutors()
            guard anchor != nil || hasExecutors else { break }
            anchor?.discard()
            removeAssociatedObject(&cylCallbackModelKey, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
        removeAssociatedObject(&cylGlobalIdentifierKey, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }
}

/**
 * A lifecycle block with its owner type erased; the typed wrapper casts the owner back.
 */
typealias CYLLifecycleErasedCallback = (_ owner: AnyObject, _ identifier: UInt, _ info: CYLLifecycleInfo) -> Void

/**
 * The blocks of one object: its dealloc blocks (run when the model is released with its owner) and its lifecycle blocks.
 * Every mutation and every read happens under `lock`; blocks always run outside it, so a block can add or cancel blocks.
 * A removed block is also released outside it (`dropped`): what the block captured can call back into the model in its `deinit`.
 */
final class CYLCallbackModel {

    private struct LifecycleEntry {
        let event: CYLLifecycleEvent?
        let custom: String?
        let timing: CYLLifecycleTiming
        let invokeOnce: Bool
        let key: String?
        var fired: Bool
        let callback: CYLLifecycleErasedCallback
    }

    private struct DispatchPoint: Hashable {
        let event: CYLLifecycleEvent
        let timing: CYLLifecycleTiming
    }

    private let lock = NSLock()
    private let owner: Unmanaged<AnyObject>
    private var deallocCallbacks: [UInt: CYLDeallocCallback] = [:]
    private var deallocKeys: [String: UInt] = [:]
    private var lifecycleEntries: [UInt: LifecycleEntry] = [:]
    private var lifecycleKeys: [String: UInt] = [:]
    private var manualPoints: Set<DispatchPoint> = []
    private var performingCounts: [CYLLifecycleEvent: Int] = [:]
    private var tornDown = false
    private var weakObjects: [String: CYLWeakObjectContainer<AnyObject>] = [:]
    private var forwards: [(target: Weak, events: Set<CYLLifecycleEvent>?)] = []

    private final class Weak {
        weak var object: NSObject?
        init(_ object: NSObject) { self.object = object }
    }

    init(owner: AnyObject) {
        self.owner = Unmanaged.passUnretained(owner)
    }

    /// The owner is going away. Called once, by the anchor the owner holds, while the owner can still be used: someone else
    /// can hold this model longer than the owner lives, so nothing here may wait for the model's own `deinit`.
    func tearDown() {
        lock.lock()
        tornDown = true
        let pending = deallocCallbacks
        let unused = lifecycleEntries
        deallocCallbacks = [:]
        deallocKeys = [:]
        lifecycleEntries = [:]
        lifecycleKeys = [:]
        lock.unlock()
        defer { withExtendedLifetime(unused) {} }
        // Run in the order the callbacks were added.
        let info = CYLLifecycleInfo.dealloc
        let dying = CYLDyingOwner(owner)
        CYLLifecycleLog.log("teardown \(dying.description): \(pending.count) block(s)")
        for key in pending.keys.sorted() {
            pending[key]?(owner, key, info)
        }
        CYLLifecycleCenter.dispatchDealloc(description: dying.description)
        removeAllWeakObjects()
    }

    /// True from the owner's teardown on.
    var isTornDown: Bool {
        lock.lock(); defer { lock.unlock() }
        return tornDown
    }

    /// Called after `tearDown`: see `CYLDyingOwner.discardAdditionsOfTeardown`.
    fileprivate func discardAdditionsOfTeardown() {
        CYLDyingOwner(owner).discardAdditionsOfTeardown()
    }

    /// True while something waits for lifecycle events: a lifecycle or custom event block, or a forward. A dealloc block
    /// or a weak key alone does not.
    var hasLifecycleInterest: Bool {
        lock.lock()
        defer { lock.unlock() }
        return !lifecycleEntries.isEmpty || !forwards.isEmpty
    }

    // MARK: - Weak objects

    /// Stores the box under `key`; nil removes the key. The box was built before the lock, and the one it replaces is
    /// released after it.
    func setWeakObject(_ box: CYLWeakObjectContainer<AnyObject>?, key: String) {
        var dropped: [Any] = []
        defer { withExtendedLifetime(dropped) { /* held until after the unlock */ } }
        lock.lock(); defer { lock.unlock() }
        dropped.append(weakObjects[key] as Any)
        weakObjects[key] = box
    }

    /// The object under `key`. It is loaded after the lock is released: a strong reference to it must never be let go of
    /// under the lock. A box whose object is gone is removed.
    func weakObject(key: String) -> AnyObject? {
        lock.lock()
        let box = weakObjects[key]
        lock.unlock()
        guard let box else { return nil }
        // The box must not be let go of under the lock below either.
        defer { withExtendedLifetime(box) { /* held until after the unlock */ } }
        if let target = box.target { return target }
        lock.lock(); defer { lock.unlock() }
        if weakObjects[key] === box { weakObjects[key] = nil }
        return nil
    }

    private func removeAllWeakObjects() {
        lock.lock()
        let dropped = weakObjects
        weakObjects = [:]
        lock.unlock()
        withExtendedLifetime(dropped) { /* released here, outside the lock */ }
    }

    // MARK: - Dealloc

    /**
     * Adds a dealloc block; with a key, the block added before under the same key is removed in the same step.
     */
    @discardableResult
    func addDeallocCallback(_ callback: @escaping CYLDeallocCallback, identifier: UInt, key: String? = nil) -> UInt {
        guard identifier > 0 else { return cylDeallocCallbackIllegalIdentifier }
        var dropped: [Any] = []
        defer { withExtendedLifetime(dropped) {} }
        lock.lock(); defer { lock.unlock() }
        if let key {
            if let previous = deallocKeys[key] {
                dropped.append(deallocCallbacks.removeValue(forKey: previous) as Any)
            }
            deallocKeys[key] = identifier
        }
        deallocCallbacks[identifier] = callback
        return identifier
    }

    /**
     * Returns true when a block with this identifier was removed, false when there is none (never added, already
     * cancelled, or the illegal identifier 0).
     */
    func removeDeallocCallback(identifier: UInt) -> Bool {
        guard identifier != cylDeallocCallbackIllegalIdentifier else { return false }
        var dropped: [Any] = []
        defer { withExtendedLifetime(dropped) {} }
        lock.lock(); defer { lock.unlock() }
        let removed = deallocCallbacks.removeValue(forKey: identifier)
        dropped.append(removed as Any)
        deallocKeys = deallocKeys.filter { $0.value != identifier }
        return removed != nil
    }

    /**
     * Removes the dealloc blocks added without a key; keyed blocks belong to whoever holds the key.
     */
    func removeAllDeallocCallbacks() {
        var dropped: [Any] = []
        defer { withExtendedLifetime(dropped) {} }
        lock.lock(); defer { lock.unlock() }
        dropped.append(deallocCallbacks)
        let keyed = Set(deallocKeys.values)
        deallocCallbacks = deallocCallbacks.filter { keyed.contains($0.key) }
    }

    /// How many dealloc blocks wait.
    var deallocCallbackCount: Int {
        lock.lock(); defer { lock.unlock() }
        return deallocCallbacks.count
    }

    /**
     * Runs the dealloc blocks now, once, for an object whose life ends before its dealloc (a web page that was left). A block
     * added while they run waits for the real dealloc.
     */
    func runDeallocCallbacksNow() {
        lock.lock()
        let pending = deallocCallbacks
        deallocCallbacks = [:]
        deallocKeys = [:]
        lock.unlock()
        let info = CYLLifecycleInfo.dealloc
        for key in pending.keys.sorted() {
            pending[key]?(owner, key, info)
        }
        removeAllWeakObjects()
    }

    // MARK: - Lifecycle blocks

    /**
     * Adds a lifecycle block; with a key, the block added before under the same key is removed in the same step (the new
     * block starts unfired, so replacing an invoke-once block also re-arms it).
     */
    func addLifecycleCallback(_ callback: @escaping CYLLifecycleErasedCallback, identifier: UInt, event: CYLLifecycleEvent,
                              timing: CYLLifecycleTiming, invokeOnce: Bool, key: String?) {
        var dropped: [Any] = []
        defer { withExtendedLifetime(dropped) {} }
        lock.lock(); defer { lock.unlock() }
        if let key {
            if let previous = lifecycleKeys[key] {
                dropped.append(lifecycleEntries.removeValue(forKey: previous) as Any)
            }
            lifecycleKeys[key] = identifier
        }
        lifecycleEntries[identifier] = LifecycleEntry(event: event, custom: nil, timing: timing, invokeOnce: invokeOnce, key: key, fired: false,
                                                      callback: callback)
    }

    /**
     * Adds a custom event block; keys replace within the lifecycle blocks, as for the built-in events.
     */
    func addCustomCallback(_ callback: @escaping CYLLifecycleErasedCallback, identifier: UInt, custom: String, invokeOnce: Bool,
                           key: String?) {
        var dropped: [Any] = []
        defer { withExtendedLifetime(dropped) {} }
        lock.lock(); defer { lock.unlock() }
        if let key {
            if let previous = lifecycleKeys[key] {
                dropped.append(lifecycleEntries.removeValue(forKey: previous) as Any)
            }
            lifecycleKeys[key] = identifier
        }
        lifecycleEntries[identifier] = LifecycleEntry(event: nil, custom: custom, timing: .afterSuper, invokeOnce: invokeOnce, key: key,
                                                      fired: false, callback: callback)
    }

    /**
     * The custom event blocks to run now for `name`, in the order they were added; invoke-once blocks are marked fired here.
     */
    func takeCustomCallbacks(name: String) -> [(UInt, CYLLifecycleErasedCallback)] {
        lock.lock(); defer { lock.unlock() }
        var result: [(UInt, CYLLifecycleErasedCallback)] = []
        for identifier in lifecycleEntries.keys.sorted() {
            guard let entry = lifecycleEntries[identifier], entry.custom == name, !(entry.invokeOnce && entry.fired) else { continue }
            if entry.invokeOnce {
                lifecycleEntries[identifier]?.fired = true
            }
            result.append((identifier, entry.callback))
        }
        return result
    }

    // MARK: - Forwarding

    /// Returns true when the forward is new or changed, so a repeated identical call (every layout pass) costs nothing.
    @discardableResult
    func setForward(to target: NSObject, events: Set<CYLLifecycleEvent>?) -> Bool {
        var loaded: [NSObject] = []
        defer { withExtendedLifetime(loaded) {} }
        lock.lock(); defer { lock.unlock() }
        loaded = forwards.compactMap { $0.target.object }
        if let existing = forwards.first(where: { $0.target.object === target }), existing.events == events { return false }
        forwards.removeAll { $0.target.object == nil || $0.target.object === target }
        forwards.append((Weak(target), events))
        return true
    }

    /**
     * The live targets that receive `event` (nil: a posted custom event, which every forward receives).
     */
    func forwardTargets(for event: CYLLifecycleEvent?) -> [NSObject] {
        var loaded: [NSObject] = []
        defer { withExtendedLifetime(loaded) {} }
        lock.lock(); defer { lock.unlock() }
        loaded = forwards.compactMap { $0.target.object }
        forwards.removeAll { $0.target.object == nil }
        return forwards.compactMap { entry in
            guard let target = entry.target.object else { return nil }
            if let event, let events = entry.events, !events.contains(event) { return nil }
            return target
        }
    }

    /**
     * Whether a block waits for `event` (at any timing), for the lazy sources.
     */
    func hasLifecycleBlocks(for event: CYLLifecycleEvent) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return lifecycleEntries.values.contains { $0.event == event } || forwards.contains { $0.events?.contains(event) ?? true }
    }

    func removeLifecycleCallback(identifier: UInt) -> Bool {
        var dropped: [Any] = []
        defer { withExtendedLifetime(dropped) {} }
        lock.lock(); defer { lock.unlock() }
        guard let entry = lifecycleEntries.removeValue(forKey: identifier) else { return false }
        dropped.append(entry)
        if let key = entry.key, lifecycleKeys[key] == identifier {
            lifecycleKeys.removeValue(forKey: key)
        }
        return true
    }

    /**
     * Removes the blocks of `event` added without a key; keyed blocks belong to whoever holds the key.
     */
    func removeAllLifecycleCallbacks(event: CYLLifecycleEvent, timing: CYLLifecycleTiming?) {
        var dropped: [Any] = []
        defer { withExtendedLifetime(dropped) {} }
        lock.lock(); defer { lock.unlock() }
        dropped.append(lifecycleEntries)
        lifecycleEntries = lifecycleEntries.filter { $0.value.key != nil || !Self.matches($0.value, event, timing) }
    }

    /**
     * Re-arms the invoke-once blocks of `event` added without a key; keyed blocks are re-armed by their key.
     */
    func rearmLifecycleCallbacks(event: CYLLifecycleEvent, timing: CYLLifecycleTiming?) {
        lock.lock(); defer { lock.unlock() }
        for (identifier, entry) in lifecycleEntries where entry.key == nil && entry.invokeOnce && Self.matches(entry, event, timing) {
            lifecycleEntries[identifier]?.fired = false
        }
    }

    func lifecycleIdentifier(key: String) -> UInt? {
        lock.lock(); defer { lock.unlock() }
        return lifecycleKeys[key]
    }

    func deallocIdentifier(key: String) -> UInt? {
        lock.lock(); defer { lock.unlock() }
        return deallocKeys[key]
    }

    func rearmLifecycleCallback(identifier: UInt) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard lifecycleEntries[identifier] != nil else { return false }
        lifecycleEntries[identifier]?.fired = false
        return true
    }

    func containsLifecycleCallback(identifier: UInt) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return lifecycleEntries[identifier] != nil
    }

    /**
     * The blocks to run now for `event` at `timing`, in the order they were added. Invoke-once blocks are marked fired
     * here, under the lock, so two dispatches never run one of them twice.
     */
    func takeLifecycleCallbacks(event: CYLLifecycleEvent, timing: CYLLifecycleTiming) -> [(UInt, CYLLifecycleErasedCallback)] {
        lock.lock(); defer { lock.unlock() }
        var result: [(UInt, CYLLifecycleErasedCallback)] = []
        for identifier in lifecycleEntries.keys.sorted() {
            guard let entry = lifecycleEntries[identifier], entry.event == event, entry.timing == timing,
                  !(entry.invokeOnce && entry.fired) else { continue }
            if entry.invokeOnce {
                lifecycleEntries[identifier]?.fired = true
            }
            result.append((identifier, entry.callback))
        }
        return result
    }

    // MARK: - Dispatch state

    func setManualDispatch(_ manual: Bool, events: Set<CYLLifecycleEvent>, timings: Set<CYLLifecycleTiming>) {
        let points = events.flatMap { event in timings.map { DispatchPoint(event: event, timing: $0) } }
        lock.lock(); defer { lock.unlock() }
        if manual {
            manualPoints.formUnion(points)
        } else {
            manualPoints.subtract(points)
        }
    }

    func isManualDispatch(_ event: CYLLifecycleEvent, timing: CYLLifecycleTiming) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return manualPoints.contains(DispatchPoint(event: event, timing: timing))
    }

    func beginPerforming(_ event: CYLLifecycleEvent) {
        lock.lock(); defer { lock.unlock() }
        performingCounts[event, default: 0] += 1
    }

    func endPerforming(_ event: CYLLifecycleEvent) {
        lock.lock(); defer { lock.unlock() }
        let count = (performingCounts[event] ?? 1) - 1
        performingCounts[event] = count > 0 ? count : nil
    }

    func isPerforming(_ event: CYLLifecycleEvent) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return performingCounts[event] != nil
    }

    /**
     * Whether the automatic hook dispatches `event` at `timing`: some block waits for it and the owner did not declare that
     * point manual; `.end` also waits while the owner runs `cylPerformLifecycle` for the event.
     */
    func dispatchesAutomatically(_ event: CYLLifecycleEvent, timing: CYLLifecycleTiming) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard !manualPoints.contains(DispatchPoint(event: event, timing: timing)) else { return false }
        // While an override runs cylPerformLifecycle, it fires .end itself at its outermost level.
        guard timing != .end || performingCounts[event] == nil else { return false }
        return lifecycleEntries.values.contains { $0.event == event && $0.timing == timing }
    }

    /**
     * Whether the automatic hook has to dispatch `event` for the forwards alone: a forward takes the event, the owner has no
     * block of its own for it (with one, the forwards hear it at the block's timing), no point of it is manual, and no override
     * is running `cylPerformLifecycle` (its `.end` reaches the forwards).
     */
    func forwardsNeedDispatch(_ event: CYLLifecycleEvent) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return performingCounts[event] == nil
            && !manualPoints.contains { $0.event == event }
            && !lifecycleEntries.values.contains { $0.event == event }
            && forwards.contains { $0.events?.contains(event) ?? true }
    }

    private static func matches(_ entry: LifecycleEntry, _ event: CYLLifecycleEvent, _ timing: CYLLifecycleTiming?) -> Bool {
        entry.event == event && (timing == nil || entry.timing == timing)
    }
}

// MARK: - Storage on the owner

/// What the owner holds: the model's blocks run when the owner lets go of it, even while someone else still holds the model.
private final class CYLCallbackAnchor {
    let model: CYLCallbackModel
    private var isDiscarded = false
    init(_ model: CYLCallbackModel) { self.model = model }
    deinit {
        guard !isDiscarded else { return }
        model.tearDown()
        model.discardAdditionsOfTeardown()
    }

    /// Its blocks were added while the owner was being torn down: they never run.
    func discard() { isDiscarded = true }
}

extension NSObject {

    /**
     * The next identifier of this object and its model, created when missing; both under the dealloc lock, as in 1.3.0.
     */
    func cylMakeCallbackIdentifierAndModel() -> (UInt, CYLCallbackModel) {
        cylDeallocCallbackLock.lock(); defer { cylDeallocCallbackLock.unlock() }
        let previous = (objc_getAssociatedObject(self, &cylGlobalIdentifierKey) as? NSNumber)?.uintValue ?? 0
        let identifier = previous + 1
        objc_setAssociatedObject(self, &cylGlobalIdentifierKey, NSNumber(value: identifier), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return (identifier, cylCallbackModelLocked(create: true)!)
    }

    /**
     * The model of this object; created when `create` is true and it is missing.
     */
    func cylCallbackModel(create: Bool) -> CYLCallbackModel? {
        if let anchor = objc_getAssociatedObject(self, &cylCallbackModelKey) as? CYLCallbackAnchor {
            return anchor.model
        }
        guard create else { return nil }
        cylDeallocCallbackLock.lock(); defer { cylDeallocCallbackLock.unlock() }
        return cylCallbackModelLocked(create: true)
    }

    private func cylCallbackModelLocked(create: Bool) -> CYLCallbackModel? {
        if let anchor = objc_getAssociatedObject(self, &cylCallbackModelKey) as? CYLCallbackAnchor {
            return anchor.model
        }
        guard create else { return nil }
        let model = CYLCallbackModel(owner: self)
        objc_setAssociatedObject(self, &cylCallbackModelKey, CYLCallbackAnchor(model), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return model
    }
}
