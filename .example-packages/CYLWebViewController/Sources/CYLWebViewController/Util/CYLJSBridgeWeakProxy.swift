//
//  CYLJSBridgeWeakProxy.swift
//  CYLJSBridge
//
//  Created by karos li on 2019/7/25.
//  Copyright © 2019 karosli. All rights reserved.
//

import Foundation

/// A proxy used to hold a weak object.
///
/// [EN] Swift cannot subclass `NSProxy` or override `forwardInvocation:` / `methodSignatureForSelector:`, so this is an
/// `NSObject` subclass that forwards through `responds(to:)` and `forwardingTarget(for:)`. Two differences from the
/// Objective-C proxy: `-class` cannot be overridden in Swift (it returns `CYLJSBridgeWeakProxy`), and a message that
/// the proxy itself does not implement, sent after the target is gone, is not swallowed (callers check
/// `responds(to:)` first, which is false by then). `isKind(of:)`, `isMember(of:)` and `conforms(to:)` answer for the
/// target and also for the proxy itself: Swift's `as?` asks `isKind(of:)`, so a proxy that only answered for its target
/// could not be cast back to `CYLJSBridgeWeakProxy` (WKWebView.cylEngine reads it from an associated object that way).
/// [CN] Swift 不能继承 `NSProxy`，也不能重写 `forwardInvocation:` / `methodSignatureForSelector:`，因此这里是一个
/// `NSObject` 子类，通过 `responds(to:)` 与 `forwardingTarget(for:)` 转发。与 Objective-C 版本有一点不同：Swift 无法重写
/// `-class`（返回 `CYLJSBridgeWeakProxy`）。target 释放后收到的消息仍会被吞掉（见 `forwardingTarget(for:)`）。`isKind(of:)`、`isMember(of:)`、`conforms(to:)` 既按 target 回答，也按代理自身回答：
/// Swift 的 `as?` 会调用 `isKind(of:)`，只按 target 回答的代理无法再转换回 `CYLJSBridgeWeakProxy`
/// （WKWebView.cylEngine 正是这样从关联对象中读取它）。
@objc(CYLJSBridgeWeakProxy)
public class CYLJSBridgeWeakProxy: NSObject {

    @objc public private(set) weak var target: AnyObject?

    @objc(initWithTarget:)
    public init(target: AnyObject?) {
        self.target = target
        super.init()
    }

    @objc(proxyWithTarget:)
    public class func proxy(withTarget target: AnyObject?) -> CYLJSBridgeWeakProxy {
        return CYLJSBridgeWeakProxy(target: target)
    }

    // [EN] The target seen as an `NSObject`-protocol object, for the forwarded `NSObject` protocol methods below.
    // [CN] 以 `NSObject` 协议对象看待的 target，供下面转发的 `NSObject` 协议方法使用。
    private var object: NSObjectProtocol? {
        return target as? NSObjectProtocol
    }

    public override func forwardingTarget(for aSelector: Selector!) -> Any? {
        // [EN] The Objective-C proxy swallowed a message sent after the target was released (`forwardInvocation:` set a
        //      nil return value). URLSession asks `responds(to:)` once and may deliver a callback later, so the message
        //      goes to a sink that answers every selector with nil instead of raising "unrecognized selector".
        // [CN] Objective-C 版本会吞掉 target 释放后收到的消息（`forwardInvocation:` 设置 nil 返回值）。URLSession 只询问一次
        //      `responds(to:)`，之后仍可能回调，因此消息交给一个对任何 selector 都返回 nil 的接收者，而不是抛出
        //      "unrecognized selector"。
        return target ?? CYLJSBridgeMessageSink.shared
    }

    public override func responds(to aSelector: Selector!) -> Bool {
        return object?.responds(to: aSelector) ?? false
    }

    public override func isEqual(_ object: Any?) -> Bool {
        return self.object?.isEqual(object) ?? false
    }

    public override var hash: Int {
        return object?.hash ?? 0
    }

    public override var superclass: AnyClass? {
        return object?.superclass
    }

    public override func isKind(of aClass: AnyClass) -> Bool {
        return super.isKind(of: aClass) || (object?.isKind(of: aClass) ?? false)
    }

    public override func isMember(of aClass: AnyClass) -> Bool {
        return super.isMember(of: aClass) || (object?.isMember(of: aClass) ?? false)
    }

    public override func conforms(to aProtocol: Protocol) -> Bool {
        return super.conforms(to: aProtocol) || (object?.conforms(to: aProtocol) ?? false)
    }

    public override func isProxy() -> Bool {
        return true
    }

    public override var description: String {
        return object?.description ?? "(null)"
    }

    public override var debugDescription: String {
        return object?.debugDescription ?? object?.description ?? "(null)"
    }
}

/// [EN] Receives the messages a `CYLJSBridgeWeakProxy` gets after its target was released: every selector is
/// resolved to a method that does nothing and returns nil.
/// [CN] 接收 `CYLJSBridgeWeakProxy` 在 target 释放后收到的消息：任何 selector 都被解析为一个什么都不做并返回 nil 的方法。
final class CYLJSBridgeMessageSink: NSObject {
    static let shared = CYLJSBridgeMessageSink()

    override class func resolveInstanceMethod(_ sel: Selector!) -> Bool {
        guard let sel else { return false }
        let block: @convention(block) (AnyObject) -> AnyObject? = { _ in nil }
        return class_addMethod(self, sel, imp_implementationWithBlock(block), "@@:")
    }
}
